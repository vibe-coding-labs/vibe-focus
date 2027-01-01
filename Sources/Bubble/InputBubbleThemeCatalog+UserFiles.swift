import Foundation
import CoreGraphics
#if canImport(AppKit)
import AppKit
#endif

// MARK: - 用户主题文件解析/重载/生效主题/示例模板（从 InputBubbleThemeCatalog.swift 机械拆出，第四十八轮 T3）
// decodeDocuments/indented 由 private 改 internal 供 extension 跨文件使用；行为逐字不变。

extension InputBubbleThemeCatalog {

    // MARK: 重读用户主题

    /// 从文件重读用户主题（设置页打开/主题切换/显式刷新时调用）。
    /// 返回告警；文件不存在 = 空数组（不是错误）。home 参数供 Runner 隔离测试。
    @discardableResult
    static func reloadUserThemes(home: String? = nil) -> [String] {
        let effectiveHome = home ?? InputBubbleThemeFiles.homeOverride ?? NSHomeDirectory()
        InputBubbleThemeFiles.writeExampleIfDirectoryExists(home: effectiveHome)
        let path = InputBubbleThemeFiles.themesPath(home: effectiveHome)
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else {
            cachedUserThemes = [:]
            cachedUserWarnings = []
            return []
        }
        let result = parseUserThemes(data: data, home: effectiveHome)
        cachedUserThemes = result.themes
        cachedUserWarnings = result.warnings
        return result.warnings
    }

    /// 从 home 目录读取 bubble-themes.json 并解析（文件不存在 = 空集零告警；
    /// 存在但损坏 = 照常告警）。CLI bubble theme list 专用（第四十八轮 T1 修复：
    /// 旧实现把缺失文件当 Data() 传 parseUserThemes，误报「不是合法 JSON」）。
    static func parseUserThemesFile(home: String = NSHomeDirectory())
        -> (themes: [String: InputBubbleThemeSpec], warnings: [String]) {
        let path = InputBubbleThemeFiles.themesPath(home: home)
        guard FileManager.default.fileExists(atPath: path) else { return ([:], []) }
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else {
            return ([:], ["bubble-themes.json 无法读取，已忽略全部自定义主题"])
        }
        return parseUserThemes(data: data, home: home)
    }

    /// 把用户主题 JSON 解析成主题表（纯函数主力；Runner 直测不碰文件系统）。
    /// parent 链解析：内置 → 已知用户主题 → 缺失/循环 → cream 兜底并告警。
    static func parseUserThemes(
        data: Data,
        home: String = NSHomeDirectory()
    ) -> (themes: [String: InputBubbleThemeSpec], warnings: [String]) {
        var warnings: [String] = []
        guard let raw = try? JSONSerialization.jsonObject(with: data) else {
            return ([:], ["bubble-themes.json 不是合法 JSON，已忽略全部自定义主题"])
        }
        // 形态宽容：数组 = 主题列表；{"themes": [...]} = 列表；其它对象 = 一套主题
        let documents: [BubbleThemeDocument]
        if let dict = raw as? [String: Any], let array = dict["themes"] as? [Any] {
            documents = Self.decodeDocuments(array: array, warnings: &warnings)
        } else if let array = raw as? [Any] {
            documents = Self.decodeDocuments(array: array, warnings: &warnings)
        } else if let dict = raw as? [String: Any],
                  let docData = try? JSONSerialization.data(withJSONObject: dict),
                  let doc = try? JSONDecoder().decode(BubbleThemeDocument.self, from: docData) {
            documents = [doc]
        } else {
            return ([:], ["bubble-themes.json 顶层必须是数组或对象，已忽略全部自定义主题"])
        }

        // 先建「原始文档」索引，再按 parent 依赖顺序解析（最多 N 轮，防环）
        var byID: [String: BubbleThemeDocument] = [:]
        for doc in documents {
            guard let rawID = doc.id, !rawID.isEmpty else {
                warnings.append("用户主题缺少 id，已跳过")
                continue
            }
            if byID[rawID] != nil {
                warnings.append("用户主题 id 重复（\(rawID)），后一条生效")
            }
            byID[rawID] = doc
        }

        var resolved: [String: InputBubbleThemeSpec] = [:]
        var pending = Set(byID.keys)

        func resolve(_ id: String, stack: [String]) -> InputBubbleThemeSpec? {
            if let done = resolved[id] { return done }
            guard let doc = byID[id] else { return nil }
            guard !stack.contains(id) else {
                warnings.append("用户主题 parent 成环（\(stack.joined(separator: " -> ")) -> \(id)），其 parent 回落 cream")
                return nil
            }
            let parent: InputBubbleThemeSpec
            if let parentID = doc.parent, !parentID.isEmpty {
                if let builtin = builtinsByID[parentID] {
                    parent = builtin
                } else if let inherited = resolve(parentID, stack: stack + [id]) {
                    parent = inherited
                } else {
                    warnings.append("用户主题 \(id) 的 parent（\(parentID)）不存在，回落 cream")
                    parent = builtinsByID["cream"]!
                }
            } else {
                parent = builtinsByID["cream"]!
            }
            var localWarnings: [String] = []
            let merged = InputBubbleThemeResolver.merge(document: doc, parent: parent, id: id, warnings: &localWarnings)
            warnings.append(contentsOf: localWarnings.map { "\(id): \($0)" })
            resolved[id] = merged
            pending.remove(id)
            return merged
        }

        // 依赖拓扑未定向：反复尝试直到一轮无进展（剩余 = 环/坏 parent，兜底 cream）
        var progressed = true
        while progressed && !pending.isEmpty {
            progressed = false
            for id in Array(pending) {
                if resolve(id, stack: []) != nil { progressed = true }
            }
        }
        for id in pending {
            warnings.append("用户主题 \(id) 解析中断（parent 链不可达），已跳过")
        }
        return (resolved, warnings)
    }

    // MARK: 生效主题

    /// 全部可选主题（内置 + 用户），按「内置在前、用户按 id」排序。
    static var allThemes: [InputBubbleThemeSpec] {
        builtins + cachedUserThemes.keys.sorted().compactMap { cachedUserThemes[$0] }
    }

    /// 生效主题：偏好 id 命中用户主题 → 用户主题；命中内置 → 内置；
    /// 都未命中（含旧偏好/手写 defaults）→ cream。
    static func activeTheme(id: String = InputBubblePreferences.themeID) -> InputBubbleThemeSpec {
        if let user = cachedUserThemes[id] { return user }
        if let builtin = builtinsByID[id] { return builtin }
        return builtinsByID["cream"]!
    }

    #if canImport(AppKit)
    /// 解析外观（视图层调用）：强制外观优先，否则跟随传入 appearance。
    /// 薄映射：系统亮暗判定后委托纯值入口 `isDark(systemIsDark:override:)`。
    static func isDark(
        appearance: NSAppearance,
        override: ThemeAppearanceOverride = InputBubblePreferences.appearanceOverride
    ) -> Bool {
        let systemIsDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        return isDark(systemIsDark: systemIsDark, override: override)
    }
    #endif

    // MARK: 设置页/Agent 用的 JSON 模板

    /// 一条完整的 AI 可照抄示例（文件名 bubble-themes.example.json，每次读取时刷新）。
    nonisolated static func exampleJSON() -> String {
        // 注意：这是写进用户 home 目录的纯 JSON 文件内容；说明文字用 "_readme"
        // 数组内嵌（JSON 标准允许额外键，解析侧只看 themes）。
        let readme: [String] = [
            "VibeFocus 输入气泡自定义主题示例。改完复制为 bubble-themes.json。",
            "themes 数组每项一套主题；除 id 外字段全可省略（省略=从 parent 继承）。",
            "颜色写作 \"#RRGGBB\" 或 {\"light\": \"#……\", \"dark\": \"#……\"}；也接受 \"#RGB\"。",
            "parent 填内置 id（cream/sakura/midnight/terminal/paper/mono）或另一套自定义主题 id。",
            "保存后在「设置 > 输入气泡 > 主题」点「刷新自定义主题」即生效。"
        ]
        let readmeJSON: String
        if let data = try? JSONSerialization.data(
            withJSONObject: readme, options: [.prettyPrinted, .withoutEscapingSlashes]
        ), let text = String(data: data, encoding: .utf8) {
            readmeJSON = text
        } else {
            readmeJSON = "[]"
        }
        let bodyThemes = """
        [
          {
            "id": "ocean",
            "name": "海盐蓝",
            "parent": "cream",
            "accent": { "light": "#1E7FC2", "dark": "#63B3ED" },
            "background": { "light": "#EEF4FA", "dark": "#10202E" },
            "buttonText": "#FFFFFF",
            "closeAlpha": 0.9,
            "codeFontFamily": "Menlo",
            "headingBoldMinLevel": 5,
            "roleFonts": { "title": { "size": 15 } }
          },
          {
            "id": "my-paper",
            "name": "我的纸墨",
            "parent": "paper",
            "cornerRadius": 2,
            "buttonStyle": "outline",
            "font": { "family": "Menlo", "size": 12.5, "weight": 500 },
            "outlineStrokeWidth": 1.4,
            "gripAlpha": 0.8,
            "headingFontSizes": { "1": 22, "2": 18 }
          }
        ]
        """
        return """
        {
          \"_readme\": \(readmeJSON),
          \"themes\": \(indented(bodyThemes))
        }
        """
    }

    /// 多行字符串的第二行起按 JSON 展示需要缩进两格（多行字符串自身去掉了
    /// 代码缩进，这里按字符串行逐行加前缀）。纯计算 → nonisolated（供示例模板调用）。
    nonisolated static func indented(_ raw: String) -> String {
        raw.split(separator: "\n", omittingEmptySubsequences: false)
            .map { line in line.isEmpty ? "" : "  " + line }
            .joined(separator: "\n")
    }
}
