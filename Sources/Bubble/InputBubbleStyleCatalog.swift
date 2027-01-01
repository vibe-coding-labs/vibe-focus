import Foundation
import CoreGraphics
#if canImport(AppKit)
import AppKit
#endif

// Sources/Bubble/InputBubbleStyleCatalog.swift — 气泡版式样式目录（B385，2026-12-22）
//
// 职责边界：
// - 内置样式（standard / compact / relaxed / minimal）的逐字段完整定义；
// - 用户样式文件 ~/.vibefocus/bubble-styles.json 的读写与合并（InputBubbleStyleResolver）；
// - 生效样式查询（受 InputBubblePreferences.styleID 驱动）；
// - 设置页与 Agent 通道共用的「可用样式清单 / JSON 模板」。
//
// 线程模型与缓存策略同 InputBubbleThemeCatalog：@MainActor；文件在
// 设置页打开 / 样式切换 / 显式 reloadUserStyles 时重读，渲染期只读缓存。

// MARK: - 用户样式文件路径

enum InputBubbleStyleFiles {
    static func directory(home: String = NSHomeDirectory()) -> String {
        (home as NSString).appendingPathComponent(".vibefocus")
    }

    static func stylesPath(home: String = NSHomeDirectory()) -> String {
        (directory(home: home) as NSString).appendingPathComponent("bubble-styles.json")
    }

    static func examplePath(home: String = NSHomeDirectory()) -> String {
        (directory(home: home) as NSString).appendingPathComponent("bubble-styles.example.json")
    }

    /// 测试接缝：`reloadUserStyles()` 省略 home 时的覆盖目录（Runner 隔离真实
    /// ~/.vibefocus；生产恒 nil）。T2（2026-12-25）：AgentSettingsCatalog 的
    /// bubble.style 写前重读是生产语义，但单测无法改 NSHomeDirectory，故留此缝。
    nonisolated(unsafe) static var homeOverride: String?

    /// 每次读取时（若目录存在）落盘一份示例文件（不是用户数据，可安全覆写）。
    static func writeExampleIfDirectoryExists(home: String = NSHomeDirectory()) {
        let dir = directory(home: home)
        guard FileManager.default.fileExists(atPath: dir) else { return }
        try? InputBubbleStyleCatalog.exampleJSON().write(
            toFile: examplePath(home: home), atomically: true, encoding: .utf8
        )
    }
}

// MARK: - 目录

@MainActor
enum InputBubbleStyleCatalog {

    // MARK: 内置样式

    static let builtins: [InputBubbleStyleSpec] = [
        // 标准版式：B175 起沿用的全部边距数值（默认观感零漂移）
        InputBubbleStyleSpec.standard,
        // 紧凑：缩底栏、缩留白、关提示（小屏/多窗并排时多显示几行）
        InputBubbleStyleSpec(
            id: "compact", name: "紧凑", summary: "窄留白 + 细底栏，只留历史/提交/握把，多放几行文字",
            baseID: "compact", isBuiltin: true,
            contentInsetX: 8, contentTopGap: 10, barHeight: 22,
            barInsetX: 8, controlGap: 4,
            showHint: false, showHistoryButton: true, showResizeGrip: true,
            textInsetX: 3, textInsetY: 3, lineFragmentPadding: 3,
            lineHeightMultiple: 1.0, borderWidth: 1.0, hasShadow: true
        ),
        // 宽松：加大留白与行距，适合长文阅读与高 DPI 屏
        InputBubbleStyleSpec(
            id: "relaxed", name: "宽松", summary: "16px 留白 + 1.2 行距 + 30px 底栏，长文更透气",
            baseID: "relaxed", isBuiltin: true,
            contentInsetX: 16, contentTopGap: 18, barHeight: 30,
            barInsetX: 12, controlGap: 6,
            showHint: true, showHistoryButton: true, showResizeGrip: true,
            textInsetX: 6, textInsetY: 6, lineFragmentPadding: 6,
            lineHeightMultiple: 1.2, borderWidth: 1.0, hasShadow: true
        ),
        // 极简：无提示、无描边、无阴影，只留输入区与提交钮
        InputBubbleStyleSpec(
            id: "minimal", name: "极简", summary: "无提示/无描边/无阴影，仅输入区与提交钮",
            baseID: "minimal", isBuiltin: true,
            contentInsetX: 10, contentTopGap: 12, barHeight: 24,
            barInsetX: 10, controlGap: 5,
            showHint: false, showHistoryButton: false, showResizeGrip: false,
            textInsetX: 4, textInsetY: 4, lineFragmentPadding: 4,
            lineHeightMultiple: 1.0, borderWidth: 0, hasShadow: false
        )
    ]

    static var knownStyleIDs: [String] { builtins.map(\.id) }

    static let builtinsByID: [String: InputBubbleStyleSpec] =
        Dictionary(uniqueKeysWithValues: builtins.map { ($0.id, $0) })

    /// 默认样式（偏好未设置/未知 id 的兜底）
    static let defaultStyleID = "standard"

    // MARK: 用户样式缓存

    private static var cachedUserStyles: [String: InputBubbleStyleSpec] = [:]
    private static var cachedUserWarnings: [String] = []

    static var userStyles: [String: InputBubbleStyleSpec] { cachedUserStyles }
    static var userStyleWarnings: [String] { cachedUserWarnings }

    // MARK: 重读用户样式

    /// 从文件重读用户样式；文件不存在 = 空集（不是错误）。home 参数供 Runner 隔离测试。
    @discardableResult
    static func reloadUserStyles(home: String? = nil) -> [String] {
        let effectiveHome = home ?? InputBubbleStyleFiles.homeOverride ?? NSHomeDirectory()
        InputBubbleStyleFiles.writeExampleIfDirectoryExists(home: effectiveHome)
        let path = InputBubbleStyleFiles.stylesPath(home: effectiveHome)
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else {
            cachedUserStyles = [:]
            cachedUserWarnings = []
            return []
        }
        let result = parseUserStyles(data: data)
        cachedUserStyles = result.styles
        cachedUserWarnings = result.warnings
        return result.warnings
    }

    /// 从 home 目录读取 bubble-styles.json 并解析（缺失 = 空集零告警；损坏 = 告警）。
    /// CLI bubble style list 专用（第四十八轮 T1：同主题侧修复）。
    static func parseUserStylesFile(home: String = NSHomeDirectory())
        -> (styles: [String: InputBubbleStyleSpec], warnings: [String]) {
        let path = InputBubbleStyleFiles.stylesPath(home: home)
        guard FileManager.default.fileExists(atPath: path) else { return ([:], []) }
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else {
            return ([:], ["bubble-styles.json 无法读取，已忽略全部自定义样式"])
        }
        return parseUserStyles(data: data)
    }

    /// 把用户样式 JSON 解析成样式表（纯函数主力；Runner 直测不碰文件系统）。
    /// 形态宽容：数组 / {"styles": [...]} / 单个对象。parent 链解析：内置 →
    /// 已知用户样式 → 缺失/循环 → standard 兜底并告警。
    static func parseUserStyles(data: Data) -> (styles: [String: InputBubbleStyleSpec], warnings: [String]) {
        var warnings: [String] = []
        guard let raw = try? JSONSerialization.jsonObject(with: data) else {
            return ([:], ["bubble-styles.json 不是合法 JSON，已忽略全部自定义样式"])
        }
        let documents: [BubbleStyleDocument]
        if let dict = raw as? [String: Any], let array = dict["styles"] as? [Any] {
            documents = Self.decodeDocuments(array: array, warnings: &warnings)
        } else if let array = raw as? [Any] {
            documents = Self.decodeDocuments(array: array, warnings: &warnings)
        } else if let dict = raw as? [String: Any],
                  let docData = try? JSONSerialization.data(withJSONObject: dict),
                  let doc = try? JSONDecoder().decode(BubbleStyleDocument.self, from: docData) {
            documents = [doc]
        } else {
            return ([:], ["bubble-styles.json 顶层必须是数组或对象，已忽略全部自定义样式"])
        }

        var byID: [String: BubbleStyleDocument] = [:]
        for doc in documents {
            guard let rawID = doc.id, !rawID.isEmpty else {
                warnings.append("用户样式缺少 id，已跳过")
                continue
            }
            if byID[rawID] != nil {
                warnings.append("用户样式 id 重复（\(rawID)），后一条生效")
            }
            byID[rawID] = doc
        }

        var resolved: [String: InputBubbleStyleSpec] = [:]
        var pending = Set(byID.keys)

        func resolve(_ id: String, stack: [String]) -> InputBubbleStyleSpec? {
            if let done = resolved[id] { return done }
            guard let doc = byID[id] else { return nil }
            guard !stack.contains(id) else {
                warnings.append("用户样式 parent 成环（\(stack.joined(separator: " -> ")) -> \(id)），其 parent 回落 standard")
                return nil
            }
            let parent: InputBubbleStyleSpec
            if let parentID = doc.parent, !parentID.isEmpty {
                if let builtin = builtinsByID[parentID] {
                    parent = builtin
                } else if let inherited = resolve(parentID, stack: stack + [id]) {
                    parent = inherited
                } else {
                    warnings.append("用户样式 \(id) 的 parent（\(parentID)）不存在，回落 standard")
                    parent = builtinsByID[defaultStyleID]!
                }
            } else {
                parent = builtinsByID[defaultStyleID]!
            }
            var localWarnings: [String] = []
            let merged = InputBubbleStyleResolver.merge(
                document: doc, parent: parent, id: id, warnings: &localWarnings)
            warnings.append(contentsOf: localWarnings.map { "\(id): \($0)" })
            resolved[id] = merged
            pending.remove(id)
            return merged
        }

        var progressed = true
        while progressed && !pending.isEmpty {
            progressed = false
            for id in Array(pending) {
                if resolve(id, stack: []) != nil { progressed = true }
            }
        }
        for id in pending {
            warnings.append("用户样式 \(id) 解析中断（parent 链不可达），已跳过")
        }
        return (resolved, warnings)
    }

    private static func decodeDocuments(array: [Any], warnings: inout [String]) -> [BubbleStyleDocument] {
        array.compactMap { element in
            guard let dict = element as? [String: Any],
                  let docData = try? JSONSerialization.data(withJSONObject: dict),
                  let doc = try? JSONDecoder().decode(BubbleStyleDocument.self, from: docData) else {
                warnings.append("bubble-styles.json 中有一条无法解析的条目，已跳过")
                return nil
            }
            return doc
        }
    }

    // MARK: 生效样式

    /// 全部可选样式（内置 + 用户），内置在前、用户按 id 排序。
    static var allStyles: [InputBubbleStyleSpec] {
        builtins + cachedUserStyles.keys.sorted().compactMap { cachedUserStyles[$0] }
    }

    /// 生效样式：偏好 id 命中用户样式 → 用户；命中内置 → 内置；
    /// 都未命中 → standard。
    static func activeStyle(id: String = InputBubblePreferences.styleID) -> InputBubbleStyleSpec {
        if let user = cachedUserStyles[id] { return user }
        if let builtin = builtinsByID[id] { return builtin }
        return builtinsByID[defaultStyleID]!
    }

    // MARK: 设置页/Agent 用的 JSON 模板

    nonisolated static func exampleJSON() -> String {
        let readme = [
            "VibeFocus 输入气泡自定义版式样式示例。改完复制为 bubble-styles.json。",
            "styles 数组每项一套样式；除 id 外字段全可省略（省略=从 parent 继承）。",
            "parent 填内置 id（standard/compact/relaxed/minimal）或另一套自定义样式 id。",
            "数值类字段越界会被夹到合法域并给出告警；布尔字段控制提示/历史钮/握把/阴影。",
            "保存后在「设置 > 输入气泡 > 版式样式」点「刷新自定义样式」即生效。"
        ]
        let readmeJSON: String
        if let data = try? JSONSerialization.data(
            withJSONObject: readme, options: [.prettyPrinted, .withoutEscapingSlashes]
        ), let text = String(data: data, encoding: .utf8) {
            readmeJSON = text
        } else {
            readmeJSON = "[]"
        }
        let bodyStyles = """
        [
          {
            "id": "dense-hint",
            "name": "紧凑带提示",
            "parent": "compact",
            "showHint": true,
            "barHeight": 24,
            "rowSpacing": 4
          },
          {
            "id": "wide-relaxed",
            "name": "宽行距",
            "parent": "relaxed",
            "contentInsetX": 20,
            "lineHeightMultiple": 1.3,
            "panelWidth": 480,
            "headerHeight": 60
          }
        ]
        """
        return """
        {
          "_readme": \(readmeJSON),
          "styles": \(indented(bodyStyles))
        }
        """
    }

    nonisolated private static func indented(_ raw: String) -> String {
        raw.split(separator: "\n", omittingEmptySubsequences: false)
            .map { line in line.isEmpty ? "" : "  " + line }
            .joined(separator: "\n")
    }
}
