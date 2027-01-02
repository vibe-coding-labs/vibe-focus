import Foundation
import CoreGraphics
#if canImport(AppKit)
import AppKit
#endif

// MARK: - 用户主题文件解析/重载/生效主题/示例模板（从 InputBubbleThemeCatalog.swift 机械拆出，第四十八轮 T3）
// parseUserThemes 于 T3 委托共享 InputBubbleSpecChainResolver；indented 由 internal 供本文件使用。

extension InputBubbleThemeCatalog {

    // MARK: 重读用户主题

    /// 每个文件路径的最近一次快照（按 path 隔离，供热重载判定；Runner 用临时 home 互不污染）。
    private static var themeFileSnapshots: [String: InputBubbleFileSnapshot] = [:]

    /// 从文件重读用户主题（设置页打开/主题切换/显式刷新时调用）。
    /// 返回告警；文件不存在 = 空数组（不是错误）。home 参数供 Runner 隔离测试。
    /// 文件快照与上次不同（内容/存在性/mtime/大小变化）时广播
    /// `.inputBubbleUserFilesDidReload`——设置页/控制器/历史面板据此热刷新。
    @discardableResult
    static func reloadUserThemes(home: String? = nil) -> [String] {
        let effectiveHome = home ?? InputBubbleThemeFiles.homeOverride ?? NSHomeDirectory()
        InputBubbleThemeFiles.writeExampleIfDirectoryExists(home: effectiveHome)
        let path = InputBubbleThemeFiles.themesPath(home: effectiveHome)
        let snapshot = InputBubbleFileWatch.snapshot(of: path)
        let previous = themeFileSnapshots[path]
        themeFileSnapshots[path] = snapshot
        let result: (themes: [String: InputBubbleThemeSpec], warnings: [String])
        if let data = try? Data(contentsOf: URL(fileURLWithPath: path)) {
            result = parseUserThemes(data: data, home: effectiveHome)
        } else {
            result = ([:], [])
        }
        cachedUserThemes = result.themes
        cachedUserWarnings = result.warnings
        if let previous, InputBubbleFileWatch.needsReload(previous: previous, current: snapshot) {
            NotificationCenter.default.post(name: .inputBubbleUserFilesDidReload, object: nil)
        }
        return result.warnings
    }

    /// 轮询入口：用户主题文件快照有变化（或该路径尚未加载过）才重新加载。
    /// 返回 true = 本次发生了重载。文件不变时零文件解析开销（只做快照比对）。
    @discardableResult
    static func refreshUserThemesIfChanged(home: String? = nil) -> Bool {
        let effectiveHome = home ?? InputBubbleThemeFiles.homeOverride ?? NSHomeDirectory()
        let path = InputBubbleThemeFiles.themesPath(home: effectiveHome)
        let current = InputBubbleFileWatch.snapshot(of: path)
        if let previous = themeFileSnapshots[path],
           !InputBubbleFileWatch.needsReload(previous: previous, current: current) {
            return false
        }
        _ = reloadUserThemes(home: effectiveHome)
        return true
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
    /// 统一委托 InputBubbleSpecChainResolver（T3）：三形态宽容解码、id 索引、
    /// 多 parent 回退链（parent 优先、parents 顺延）、成环/缺失回落 cream 并告警、
    /// version 校验；既有告警文案/顺序由 InputBubbleSpecChainTexts 逐字保持。
    static func parseUserThemes(
        data: Data,
        home: String = NSHomeDirectory()
    ) -> (themes: [String: InputBubbleThemeSpec], warnings: [String]) {
        let config = InputBubbleSpecChainResolver.Config<BubbleThemeDocument, InputBubbleThemeSpec>(
            texts: .bubbleTheme,
            topKey: "themes",
            decodeElement: { InputBubbleSpecChainResolver.decode(BubbleThemeDocument.self, from: $0) },
            idOf: { $0.id ?? "" },
            parentCandidates: {
                InputBubbleSpecChainResolver.normalizedCandidates(primary: $0.parent, extra: $0.parents)
            },
            versionOf: { $0.version },
            merge: { doc, parent, id, warnings in
                InputBubbleThemeResolver.merge(document: doc, parent: parent, id: id, warnings: &warnings)
            }
        )
        let result = InputBubbleSpecChainResolver.parse(
            data: data,
            builtinsByID: builtinsByID,
            defaultSpec: builtinsByID["cream"]!,
            config: config
        )
        return (themes: result.specs, warnings: result.warnings)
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
            "parent 填内置 id（cream/sakura/midnight/terminal/paper/mono/contrast/sunwarm/forest/morandi）或另一套自定义主题 id；parents 为多 parent 回退链（parent 优先，parents 顺延），version 缺省 1。",
            "组合 profile：styleRef 引用一套样式 id（内置或 bubble-styles.json 用户样式）；styleParent 指定内联 style 的基底（缺省 standard）；内联 style 对象写样式字段（如 barHeight/rowSpacing）。",
            "完整字段规范见 bubble theme list（fields/spec）、bubble theme export 与 Resources/schema/bubble-theme.schema.json；也可用 bubble theme template/create/validate/report 命令行自建。",
            "bubble theme report 会对每套主题做 WCAG 对比度审计（亮/暗双槽 text/dim/hint/accent/draftBadge 对 background 与按钮标签），低于 3.0 给结构化 warnings 但不阻止保存；示例三套已调到五件套面亮暗全过 3.0。",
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
            "version": 1,
            "parent": "cream",
            "parents": ["cream", "paper"],
            "accent": { "light": "#1E7FC2", "dark": "#63B3ED" },
            "accentPeach": { "light": "#B45309", "dark": "#FFB07A" },
            "background": { "light": "#EEF4FA", "dark": "#10202E" },
            "dim": { "light": "#666C72", "dark": "#8A7B68" },
            "hint": { "light": "#7A6C5B", "dark": "#A29380" },
            "draftBadge": { "light": "#A0560D", "dark": "#E8B04A" },
            "buttonText": { "light": "#FFFFFF", "dark": "#0B1A26" },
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
            "headingFontSizes": { "1": 22, "2": 18 },
            "styleParent": "compact",
            "style": { "barHeight": 24, "rowSpacing": 4 }
          },
          {
            "id": "ink-frame",
            "name": "墨框",
            "parent": "mono",
            "dim": { "light": "#646A70", "dark": "#858A90" },
            "hint": { "light": "#62686E", "dark": "#9AA0A6" },
            "draftBadge": { "light": "#925F10", "dark": "#D9A64F" },
            "buttonText": { "dark": "#1F2124" },
            "styleRef": "dense-hint"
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
