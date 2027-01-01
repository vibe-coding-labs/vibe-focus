import Foundation
import CoreGraphics
#if canImport(AppKit)
import AppKit
#endif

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

    // 第四十八轮 T4 修复：跨文件 extension（+UserFiles）读写 → 去 private 改 internal
    static var cachedUserThemes: [String: InputBubbleThemeSpec] = [:]
    static var cachedUserWarnings: [String] = []

    /// 用户主题文件当前解析出的主题（按 id 索引）；未调用 reload 时为空。
    static var userThemes: [String: InputBubbleThemeSpec] { cachedUserThemes }
    /// 最近一次重读的告警（设置页与 Agent 通道回显；空 = 文件干净或不存在）
    static var userThemeWarnings: [String] { cachedUserWarnings }

    // MARK: 字体家族可用性（Resolver 也调，做成目录级静态入口）

    /// 系统可用字体家族名单（首查缓存）。nonisolated(unsafe)：只被 nonisolated
    /// 字体可用性检查读/写，实际调用都在主线程（视图构造/主题解析），并发风险面为零。
    nonisolated(unsafe) private static var fontFamilyCache: Set<String>?

    /// 字体家族名单来源缝：生产走 NSFontManager（AppKit 薄映射）；Linux 直测与离线
    /// 校验可注入固定名单（`injectedFontFamilies`）或替换 provider，不依赖系统字体管理器。
    nonisolated(unsafe) static var fontFamiliesProvider: (() -> [String])? = {
        #if canImport(AppKit)
        return NSFontManager.shared.availableFontFamilies
        #else
        return ["Menlo", "Helvetica Neue", "SF Mono"]
        #endif
    }

    /// 测试接缝：直接给可用家族名单（nil = 恢复 provider 来源）；设置时同时清空缓存。
    nonisolated(unsafe) static var injectedFontFamilies: Set<String>? = nil {
        didSet {
            fontFamilyCache = injectedFontFamilies
        }
    }

    nonisolated static func isAvailableFontFamily(_ family: String) -> Bool {
        if let cached = fontFamilyCache { return cached.contains(family) }
        let families: Set<String>
        if let injected = injectedFontFamilies {
            families = injected
        } else {
            families = Set((fontFamiliesProvider ?? { [] })())
        }
        fontFamilyCache = families
        return families.contains(family)
    }

    /// JSON 数组元素 → 主题文档（坏条目跳过并告警，不弃整文件）。
    static func decodeDocuments(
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

    /// 解析外观（纯值入口，不依赖 NSAppearance）：强制外观优先，否则按系统是否暗色。
    static func isDark(systemIsDark: Bool, override: ThemeAppearanceOverride = InputBubblePreferences.appearanceOverride) -> Bool {
        if let forced = override.forcedDark() { return forced }
        return systemIsDark
    }

    #if canImport(AppKit)
    /// 视图层统一入口：主题 + 解析外观（按 view.effectiveAppearance + 强制策略）。
    static func resolvedTheme(for appearance: NSAppearance) -> (theme: InputBubbleThemeSpec, dark: Bool) {
        let theme = activeTheme()
        let dark = isDark(appearance: appearance)
        return (theme, dark)
    }
    #endif
}
