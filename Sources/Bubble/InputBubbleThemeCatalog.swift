import AppKit
import Foundation

// Sources/Bubble/InputBubbleThemeCatalog.swift — 气泡主题目录（B384，2026-12-22）
//
// 职责边界：
// - 内置主题（cream/sakura/midnight/terminal/paper/mono）的逐字段完整定义；
// - 用户主题文件 ~/.vibefocus/bubble-themes.json 的读写与合并（InputBubbleThemeResolver）；
// - 生效主题查询（受 InputBubblePreferences.themeID / appearanceOverride 驱动）；
// - 设置页与 Agent 通道共用的「可用主题清单/JSON 模板」。
//
// 线程模型：全部 @MainActor（NSFont 家族名单与 UserDefaults 交互都在主线程；
// 视图构造固定主线程）。文件读取是毫秒级的同步读（≤ 几十 KB），与
// ScreenIndexPreferences 的同步读惯例一致。
//
// 缓存策略：用户主题文件在每次「设置页打开/主题切换/显式 reloadUserThemes」时重读；
// 运行期渲染只读缓存，绝不在 draw 里碰文件系统。

// MARK: - 内置主题值助手（hex 字面量 → 主题色值，模块内共用）
// 注：不写成 ThemeColorPair 的扩展——枚举 InputBubbleThemeCatalog 里的静态
// 属性初始化器不能裸调「兄弟类型的静态成员」（CI emit-module 实测
// "cannot find 'pair' in scope"），必须走枚举内部私有助手（见 builtins 段）。

enum ThemeHexLiterals {
    static func hex(_ value: UInt32) -> ThemeHexColor {
        ThemeHexColor(red: UInt8((value >> 16) & 0xFF),
                      green: UInt8((value >> 8) & 0xFF),
                      blue: UInt8(value & 0xFF))
    }
}

// MARK: - 用户主题文件路径

enum InputBubbleThemeFiles {
    /// 安装目录（与 hook-config.json 同域）
    static func directory(home: String = NSHomeDirectory()) -> String {
        (home as NSString).appendingPathComponent(".vibefocus")
    }

    static func themesPath(home: String = NSHomeDirectory()) -> String {
        (directory(home: home) as NSString).appendingPathComponent("bubble-themes.json")
    }

    static func examplePath(home: String = NSHomeDirectory()) -> String {
        (directory(home: home) as NSString).appendingPathComponent("bubble-themes.example.json")
    }

    /// 测试接缝（同 InputBubbleStyleFiles.homeOverride）：reloadUserThemes()
    /// 省略 home 时的覆盖目录，生产恒 nil。
    nonisolated(unsafe) static var homeOverride: String?

    /// 每次读取时（若目录存在）落盘一份示例文件——Agent/用户照着写即可，
    /// 内容每次覆盖为最新模板（不是用户数据，可安全覆写）。
    static func writeExampleIfDirectoryExists(home: String = NSHomeDirectory()) {
        let dir = directory(home: home)
        guard FileManager.default.fileExists(atPath: dir) else { return }
        try? InputBubbleThemeCatalog.exampleJSON().write(
            toFile: examplePath(home: home), atomically: true, encoding: .utf8
        )
    }
}

// MARK: - 目录

@MainActor
enum InputBubbleThemeCatalog {

    // MARK: 内置主题

    /// 枚举内构造期使用的值助手（静态属性初始化器里不能裸调兄弟类型的成员，
    /// 这里给出同文件内的显式入口）。
    private static func hex(_ value: UInt32) -> ThemeHexColor { ThemeHexLiterals.hex(value) }
    private static func pair(dark: UInt32, light: UInt32) -> ThemeColorPair {
        ThemeColorPair(light: hex(light), dark: hex(dark))
    }

    /// 已知品牌白的半透明描边（border 在暗色下刻意是白 12%）
    private static let whiteBorderDark = ThemeColorPair(
        light: hex(0xE8DDCB),
        dark: ThemeHexColor(red: 255, green: 255, blue: 255, alpha: 30)
    )

    private static let whiteRowBorderDark = ThemeColorPair(
        light: hex(0xE8DDCB),
        dark: ThemeHexColor(red: 255, green: 255, blue: 255, alpha: 20)
    )

    /// 历史行底色：亮色白 55%，暗色白 5%
    private static let translucentRowFill = ThemeColorPair(
        light: ThemeHexColor(red: 255, green: 255, blue: 255, alpha: 140),
        dark: ThemeHexColor(red: 255, green: 255, blue: 255, alpha: 13)
    )

    static let builtins: [InputBubbleThemeSpec] = [
        // 奶油暖底 + 珊瑚（B175 起沿用至今的默认语系；旧硬编码色原样成为值）
        InputBubbleThemeSpec(
            id: "cream", name: "奶油暖底", summary: "默认主题：奶油米底 + 珊瑚朱红 + 暖棕墨色",
            baseID: "cream", isBuiltin: true,
            background: pair(dark: 0x211C18, light: 0xF6F1E7),
            backgroundAlpha: 0.97,
            border: whiteBorderDark,
            accent: pair(dark: 0xFF8266, light: 0xE64A33),
            accentPeach: pair(dark: 0xFFB07A, light: 0xF49A4A),
            text: pair(dark: 0xF1E9DE, light: 0x40362B),
            dim: pair(dark: 0x8A7B68, light: 0xB9A98E),
            hint: pair(dark: 0xA29380, light: 0x8A7B68),
            codeBackground: pair(dark: 0x342B23, light: 0xEFE7D8),
            draftBadge: pair(dark: 0xE8B04A, light: 0xC77E17),
            rowFill: translucentRowFill,
            rowBorder: whiteRowBorderDark,
            cornerRadius: 14,
            buttonStyle: .gradientPill,
            font: .system()
        ),
        // 樱花淡粉
        InputBubbleThemeSpec(
            id: "sakura", name: "樱花淡粉", summary: "樱粉底 + 桃红强调，柔和日系",
            baseID: "sakura", isBuiltin: true,
            background: pair(dark: 0x2A1D20, light: 0xFBF0F1),
            backgroundAlpha: 0.97,
            border: pair(dark: 0x5A4147, light: 0xF0D7DB),
            accent: pair(dark: 0xFF8FA6, light: 0xD9366B),
            accentPeach: pair(dark: 0xFFB7A6, light: 0xF07A93),
            text: pair(dark: 0xF6E4E6, light: 0x4A2E35),
            dim: pair(dark: 0x8C7076, light: 0xB8949A),
            hint: pair(dark: 0xA8898F, light: 0x9A6F77),
            codeBackground: pair(dark: 0x3A282C, light: 0xF7E4E6),
            draftBadge: pair(dark: 0xE8C06A, light: 0xC7832B),
            rowFill: ThemeColorPair(light: hex(0xFFFFFF).withAlpha(0x8C), dark: hex(0xFFFFFF).withAlpha(0x0D)),
            rowBorder: pair(dark: 0x5A4147, light: 0xF0D7DB),
            cornerRadius: 16,
            buttonStyle: .gradientPill,
            font: .system(weight: 400)
        ),
        // 深夜蓝调
        InputBubbleThemeSpec(
            id: "midnight", name: "深夜蓝调", summary: "深海军蓝 + 电光青，夜间低刺激",
            baseID: "midnight", isBuiltin: true,
            background: pair(dark: 0x0E141B, light: 0xF2F5F9),
            backgroundAlpha: 0.96,
            border: pair(dark: 0x243040, light: 0xD3DCE8),
            accent: pair(dark: 0x4FD1C5, light: 0x0E8F87),
            accentPeach: pair(dark: 0x63B3ED, light: 0x2F79C4),
            text: pair(dark: 0xE2E8F0, light: 0x1F2933),
            dim: pair(dark: 0x64748B, light: 0x8896A6),
            hint: pair(dark: 0x8194A8, light: 0x64748B),
            codeBackground: pair(dark: 0x1A2330, light: 0xE3EAF2),
            draftBadge: pair(dark: 0xF6C453, light: 0xC77E17),
            rowFill: ThemeColorPair(light: hex(0xFFFFFF).withAlpha(0x8C), dark: hex(0xFFFFFF).withAlpha(0x0D)),
            rowBorder: pair(dark: 0x243040, light: 0xD3DCE8),
            cornerRadius: 10,
            buttonStyle: .solidRounded,
            font: ThemeFontSpec(family: nil, size: 13, weight: 450)
        ),
        // 终端绿字（复古终端感）
        InputBubbleThemeSpec(
            id: "terminal", name: "终端绿字", summary: "近黑底 + 磷光绿等宽字，黑客终端风",
            baseID: "terminal", isBuiltin: true,
            background: pair(dark: 0x050805, light: 0x101410),
            backgroundAlpha: 0.97,
            border: pair(dark: 0x1E3D22, light: 0x1E3D22),
            accent: pair(dark: 0x39FF6A, light: 0x1FBF4A),
            accentPeach: pair(dark: 0x9BFFB0, light: 0x57D97A),
            text: pair(dark: 0x8BFF9E, light: 0xA5F5B4),
            dim: pair(dark: 0x3F8A4E, light: 0x2E7040),
            hint: pair(dark: 0x4F9A5E, light: 0x3C8050),
            codeBackground: pair(dark: 0x0B140C, light: 0x142016),
            draftBadge: pair(dark: 0xD7FF5C, light: 0x8FBF2E),
            rowFill: ThemeColorPair(
                light: ThemeHexColor(red: 57, green: 255, blue: 106, alpha: 22),
                dark: ThemeHexColor(red: 57, green: 255, blue: 106, alpha: 16)
            ),
            rowBorder: pair(dark: 0x1E3D22, light: 0x1E3D22),
            cornerRadius: 4,
            buttonStyle: .square,
            font: ThemeFontSpec(family: "Menlo", size: 12.5, weight: 400)
        ),
        // 纸墨黑白
        InputBubbleThemeSpec(
            id: "paper", name: "纸墨黑白", summary: "纯黑白极简，无障碍高对比",
            baseID: "paper", isBuiltin: true,
            background: pair(dark: 0x161616, light: 0xFAFAF7),
            backgroundAlpha: 1.0,
            border: pair(dark: 0x4A4A4A, light: 0xC9C9C2),
            accent: pair(dark: 0xFFFFFF, light: 0x111111),
            accentPeach: pair(dark: 0xD9D9D9, light: 0x3A3A3A),
            text: pair(dark: 0xF5F5F2, light: 0x151515),
            dim: pair(dark: 0x8F8F8F, light: 0x7A7A7A),
            hint: pair(dark: 0x9C9C9C, light: 0x6B6B6B),
            codeBackground: pair(dark: 0x232323, light: 0xEFEFEA),
            draftBadge: pair(dark: 0xE0E0E0, light: 0x4D4D4D),
            rowFill: ThemeColorPair(
                light: hex(0x000000).withAlpha(0x0A),
                dark: hex(0xFFFFFF).withAlpha(0x0D)
            ),
            rowBorder: pair(dark: 0x4A4A4A, light: 0xD4D4CE),
            cornerRadius: 6,
            buttonStyle: .outline,
            font: .system(weight: 400)
        ),
        // 单色极简（低饱和中性灰）
        InputBubbleThemeSpec(
            id: "mono", name: "中性灰调", summary: "中性灰底 + 单色强调，不抢视线",
            baseID: "mono", isBuiltin: true,
            background: pair(dark: 0x1F2124, light: 0xF1F2F3),
            backgroundAlpha: 0.97,
            border: pair(dark: 0x36393D, light: 0xDCDEE0),
            accent: pair(dark: 0xB8BEC6, light: 0x4A5561),
            accentPeach: pair(dark: 0xD2D7DC, light: 0x6C7783),
            text: pair(dark: 0xE4E7EA, light: 0x2B2E32),
            dim: pair(dark: 0x858A90, light: 0x8E949A),
            hint: pair(dark: 0x9AA0A6, light: 0x7D8389),
            codeBackground: pair(dark: 0x2A2D31, light: 0xE7E9EC),
            draftBadge: pair(dark: 0xD9A64F, light: 0xB5832C),
            rowFill: ThemeColorPair(light: hex(0xFFFFFF).withAlpha(0x80), dark: hex(0xFFFFFF).withAlpha(0x0C)),
            rowBorder: pair(dark: 0x36393D, light: 0xDCDEE0),
            cornerRadius: 9,
            buttonStyle: .solidRounded,
            font: .system(weight: 400)
        )
    ]

    /// 全部已知主题 id（设置页排序/Agent 校验共用；自定义 id 另由 userThemes 提供）
    static var knownThemeIDs: [String] { builtins.map(\.id) }

    static let builtinsByID: [String: InputBubbleThemeSpec] =
        Dictionary(uniqueKeysWithValues: builtins.map { ($0.id, $0) })

    // MARK: 用户主题缓存

    private static var cachedUserThemes: [String: InputBubbleThemeSpec] = [:]
    private static var cachedUserWarnings: [String] = []

    /// 用户主题文件当前解析出的主题（按 id 索引）；未调用 reload 时为空。
    static var userThemes: [String: InputBubbleThemeSpec] { cachedUserThemes }
    /// 最近一次重读的告警（设置页与 Agent 通道回显；空 = 文件干净或不存在）
    static var userThemeWarnings: [String] { cachedUserWarnings }

    // MARK: 字体家族可用性（Resolver 也调，做成目录级静态入口）

    /// 系统可用字体家族名单（首查缓存；NSFontManager 主线程访问）。
    /// nonisolated(unsafe)：只被 nonisolated 字体可用性检查读/写，实际调用都在
    /// 主线程（视图构造/主题解析），并发风险面为零（仓库既有模式）。
    nonisolated(unsafe) private static var fontFamilyCache: Set<String>?

    nonisolated static func isAvailableFontFamily(_ family: String) -> Bool {
        if let cached = fontFamilyCache { return cached.contains(family) }
        let families = Set(NSFontManager.shared.availableFontFamilies)
        fontFamilyCache = families
        return families.contains(family)
    }

    /// JSON 数组元素 → 主题文档（坏条目跳过并告警，不弃整文件）。
    private static func decodeDocuments(
        array: [Any], warnings: inout [String]
    ) -> [BubbleThemeDocument] {
        array.compactMap { element in
            guard let dict = element as? [String: Any],
                  let docData = try? JSONSerialization.data(withJSONObject: dict),
                  let doc = try? JSONDecoder().decode(BubbleThemeDocument.self, from: docData) else {
                warnings.append("bubble-themes.json 中有一条无法解析的条目，已跳过")
                return nil
            }
            return doc
        }
    }

    /// 生效主题 + 强制外观已记录时，主题自绘视图不再跟随系统外观（draw 里改解析槽）。
    static var forcedDarkAppearance: Bool? {
        InputBubblePreferences.appearanceOverride.forcedDark()
    }

    /// 视图层统一入口：主题 + 解析外观（按 view.effectiveAppearance + 强制策略）。
    static func resolvedTheme(for appearance: NSAppearance) -> (theme: InputBubbleThemeSpec, dark: Bool) {
        let theme = activeTheme()
        let dark = isDark(appearance: appearance)
        return (theme, dark)
    }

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

    /// 解析外观（视图层调用）：强制外观优先，否则跟随传入 appearance。
    static func isDark(
        appearance: NSAppearance,
        override: ThemeAppearanceOverride = InputBubblePreferences.appearanceOverride
    ) -> Bool {
        if let forced = override.forcedDark() { return forced }
        return appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    }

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
            "background": { "light": "#EEF4FA", "dark": "#10202E" }
          },
          {
            "id": "my-paper",
            "name": "我的纸墨",
            "parent": "paper",
            "cornerRadius": 2,
            "buttonStyle": "outline",
            "font": { "family": "Menlo", "size": 12.5, "weight": 500 }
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
    nonisolated private static func indented(_ raw: String) -> String {
        raw.split(separator: "\n", omittingEmptySubsequences: false)
            .map { line in line.isEmpty ? "" : "  " + line }
            .joined(separator: "\n")
    }
}
