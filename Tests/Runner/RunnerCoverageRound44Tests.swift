import AppKit
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerCoverageRound44Tests.swift — 第四十四轮覆盖审计（T4）：
// CI 全量覆盖率未覆盖行中可测/半可测点的补测（Linux 通道无法编译的 AppKit 主线程面）。
//
// 覆盖对象（均为零真机/零真实授权/零模态）：
// 1) InputBubbleThemeCatalog.parseUserThemes：pending 剩余（环外不可达链）解析中断告警；
//    InputBubbleStyleCatalog.parseUserStyles 同族；ThemeFontSpec 默认 memberwise 初始化；
// 2) MarkdownLiveRenderPlan：ThemeContext.scale 默认字号与自定义字号、headingFont 各级、
//    codeFont(theme:) 与 boldFont/italicFont 已粗体/斜体幂等路径；
// 3) AgentCLI：windowsListRows 可见性/尺寸门槛/字段拼装（--all 与默认口径）、
//    本地直读 sessions list（session-activity.json 合法/损坏/缺失）。
//
// 纪律：不构造真实 NSAlert 模态、不写生产 UserDefaults/文件（session-activity 用隔离 home 路径）。

extension RunnerHarness {
    func runCoverageRound44Tests() {
        // MARK: A. 主题/样式「解析中断」告警 + ThemeFontSpec 默认值
        do {
            // 3 条链 a→b→c 互相成环：resolve 全失败，pending 剩余进入「解析中断」告警。
            let cycle = #"[{"id":"a","parent":"b"},{"id":"b","parent":"c"},{"id":"c","parent":"a"}]"#
            let (themes, warnings) = InputBubbleThemeCatalog.parseUserThemes(data: Data(cycle.utf8))
            check("round44 themes: 环内成员最终产生解析中断告警（pending 剩余）",
                  warnings.contains { $0.contains("解析中断") })
            // 同一份 JSON 走样式目录：样式 resolver 也走「解析中断」分支。
            let (styles, styleWarnings) = InputBubbleStyleCatalog.parseUserStyles(data: Data(cycle.utf8))
            check("round44 styles: 环内成员最终产生解析中断告警（pending 剩余）",
                  styleWarnings.contains { $0.contains("解析中断") })
            // 主题合成默认字段（全 nil）等价于空文档
            let emptySpec = ThemeFontSpec()
            let emptyRoundTrip = try? JSONDecoder().decode(
                ThemeFontSpec.self, from: JSONEncoder().encode(emptySpec))
            check("round44 ThemeFontSpec: 默认全 nil 且 Codable 往返保真",
                  emptySpec.family == nil && emptySpec.size == nil && emptySpec.weight == nil
                  && emptyRoundTrip == emptySpec)
            _ = themes
            _ = styles
        }

        // MARK: B. MarkdownLiveRenderPlan：ThemeContext.scale / headingFont / codeFont / bold/italic
        do {
            let base = InputBubbleThemeCatalog.builtinsByID["cream"]!
            let defaultTheme = MarkdownLiveRenderPlan.ThemeContext(theme: base, isDark: false)
            check("round44 markdown: ThemeContext.scale 默认字号=1.0",
                  abs(defaultTheme.scale - 1.0) < 0.001)
            var big = base
            big.font.size = 26
            let bigTheme = MarkdownLiveRenderPlan.ThemeContext(theme: big, isDark: true)
            check("round44 markdown: ThemeContext.scale 随主题字号缩放（26/13=2）",
                  abs(bigTheme.scale - 2.0) < 0.001)
            let h1 = MarkdownLiveRenderPlan.headingFont(level: 1, theme: defaultTheme)
            let h6 = MarkdownLiveRenderPlan.headingFont(level: 6, theme: defaultTheme)
            let hUnknown = MarkdownLiveRenderPlan.headingFont(level: 9, theme: defaultTheme)
            check("round44 markdown: headingFont 各级字号（h1=20 / h6=12 / 未知级别回落 13）",
                  abs(h1.pointSize - 20) < 0.01
                  && abs(h6.pointSize - 12) < 0.01
                  && abs(hUnknown.pointSize - 13) < 0.01)
            let code = MarkdownLiveRenderPlan.codeFont(theme: defaultTheme)
            check("round44 markdown: codeFont(theme:) 返回 Menlo 字族",
                  code.fontName.lowercased().contains("menlo"))
            // boldFont：已是 .bold 原样返回；斜体继续派生/转换
            let bold = NSFont.boldSystemFont(ofSize: 13)
            let boldAgain = MarkdownLiveRenderPlan.boldFont(of: bold)
            check("round44 markdown: boldFont 已粗体原样返回（幂等）",
                  boldAgain.fontDescriptor.symbolicTraits.contains(.bold))
            let italic = NSFontManager.shared.convert(
                NSFont.systemFont(ofSize: 13), toHaveTrait: .italicFontMask)
            let italicAgain = MarkdownLiveRenderPlan.italicFont(of: italic)
            check("round44 markdown: italicFont 已斜体原样返回（幂等）",
                  italicAgain.fontDescriptor.symbolicTraits.contains(.italic))
            // 系统图标 UI 字体走系统粗体/斜体兜底
            let system = NSFont.systemFont(ofSize: 13)
            let boldSystem = MarkdownLiveRenderPlan.boldFont(of: system)
            let italicSystem = MarkdownLiveRenderPlan.italicFont(of: system)
            check("round44 markdown: 系统字体 boldFont/italicFont 带 trait",
                  boldSystem.fontDescriptor.symbolicTraits.contains(.bold)
                  && italicSystem.fontDescriptor.symbolicTraits.contains(.italic))
        }

        // MARK: B2. InputBubbleTheme 字体/主题解析补口（ThemeFontSpec/systemWeight/font(role:)）
        do {
            let sys = ThemeFontSpec.system(weight: 700)
            check("round44 theme: ThemeFontSpec.system 默认 family/size nil + weight",
                  sys.family == nil && sys.size == nil && sys.weight == 700)
            check("round44 theme: systemWeight 五档边界",
                  ThemeFontSpec.systemWeight(for: 349) == .regular
                  && ThemeFontSpec.systemWeight(for: 350) == .medium
                  && ThemeFontSpec.systemWeight(for: 549) == .medium
                  && ThemeFontSpec.systemWeight(for: 650) == .bold
                  && ThemeFontSpec.systemWeight(for: 750) == .heavy)
            // ThemeHexColor.withAlpha / ThemeColorPair.both 边界
            let hex = ThemeHexColor.parse("#1E7FC2")!
            check("round44 theme: ThemeHexColor.parse/withAlpha",
                  hex.alpha == 255 && hex.withAlpha(128).alpha == 128
                  && hex.withAlpha(128).red == hex.red
                  && ThemeHexColor.parse("#abc")?.red == 0xAA
                  && ThemeHexColor.parse("#11223344")?.alpha == 0x44
                  && ThemeHexColor.parse("+FFFFF") == nil
                  && ThemeHexColor.parse("") == nil)
            check("round44 theme: ThemeColorPair.both 双槽同色 + nsColor 亮暗槽",
                  ThemeColorPair.both(hex).light == hex && ThemeColorPair.both(hex).dark == hex
                  && ThemeColorPair(light: hex, dark: hex).nsColor(forAppearance: true) != nil)
            // BubbleButtonStyle.label 四态
            check("round44 theme: BubbleButtonStyle.label 四态全覆盖",
                  BubbleButtonStyle.allCases.map(\.label) == ["渐变胶囊", "实心圆角", "描边", "方角"])
            // ThemeFontRole.defaultSize 六角色
            check("round44 theme: ThemeFontRole 六角色默认字号",
                  ThemeFontRole.allCases.map(\.defaultSize) == [13, 10, 11, 13, 11.5, 9.5])
            // ThemeAppearanceOverride.label/forcedDark 三态
            check("round44 theme: ThemeAppearanceOverride 三态标签与强制外观",
                  ThemeAppearanceOverride.system.label == "跟随系统"
                  && ThemeAppearanceOverride.light.label == "始终亮色"
                  && ThemeAppearanceOverride.dark.label == "始终暗色"
                  && ThemeAppearanceOverride.system.forcedDark() == nil
                  && ThemeAppearanceOverride.light.forcedDark() == false
                  && ThemeAppearanceOverride.dark.forcedDark() == true)
            // BubbleThemeDocument / ThemeColorDocument 编解码往返
            let docJSON = ##"{"id":"custom","name":"自定义","parent":"cream","background":{"light":"#112233","dark":"#445566"},"accent":"#abcdef","cornerRadius":99,"backgroundAlpha":-1,"buttonStyle":"bogus","font":{"family":"NoSuchFontXYZ","size":100,"weight":999}}"##
            let doc = try? JSONDecoder().decode(BubbleThemeDocument.self, from: Data(docJSON.utf8))
            check("round44 theme: BubbleThemeDocument 解码保留字段",
                  doc?.id == "custom" && doc?.background?.light == "#112233"
                  && doc?.accent?.light == "#abcdef" && doc?.buttonStyle == "bogus"
                  && doc?.font?.weight == 999)
            let docRoundTrip = try? JSONDecoder().decode(
                BubbleThemeDocument.self, from: JSONEncoder().encode(doc))
            check("round44 theme: BubbleThemeDocument encode→decode 往返",
                  docRoundTrip == doc)
            // ThemeColorDocument 单值编码（light==dark 走 singleValueContainer）
            let single = ThemeColorDocument(light: "#123456", dark: "#123456")
            let singleEncoded = try? JSONEncoder().encode(single)
            let singleText = singleEncoded.map { String(data: $0, encoding: .utf8) ?? "" } ?? ""
            check("round44 theme: ThemeColorDocument 亮暗同值编码为单字符串",
                  singleText.hasPrefix("\"#123456"))
            let diffEncoded = try? JSONDecoder().decode(
                ThemeColorDocument.self, from: JSONEncoder().encode(ThemeColorDocument(light: "#111111", dark: "#222222")))
            check("round44 theme: ThemeColorDocument 双值往返",
                  diffEncoded?.light == "#111111" && diffEncoded?.dark == "#222222")
            // merge 钳制/告警：cornerRadius/backgroundAlpha/字号/字重越界 + 非法色 + 未知字体
            let base = InputBubbleThemeCatalog.builtinsByID["cream"]!
            var mergeWarnings: [String] = []
            let doc2 = BubbleThemeDocument()
            var badDoc = BubbleThemeDocument()
            badDoc.cornerRadius = 99
            badDoc.backgroundAlpha = -1
            badDoc.buttonStyle = "bogus"
            badDoc.font = ThemeFontDocument(family: "NoSuchFontXYZ", size: 100, weight: 999)
            badDoc.accent = ThemeColorDocument(light: "not-a-color", dark: "also-bad")
            let merged = InputBubbleThemeResolver.merge(document: badDoc, parent: base, id: "x", warnings: &mergeWarnings)
            check("round44 theme: merge 越界钳制 + 告警",
                  merged.cornerRadius == InputBubbleThemeSpec.cornerRadiusClamp.upperBound
                  && merged.backgroundAlpha == InputBubbleThemeSpec.backgroundAlphaClamp.lowerBound
                  && merged.buttonStyle == base.buttonStyle
                  && merged.accent == base.accent
                  && merged.font.weight == 900
                  && merged.font.family == base.font.family
                  && mergeWarnings.contains { $0.contains("cornerRadius") }
                  && mergeWarnings.contains { $0.contains("字体家族不可用") }
                  && mergeWarnings.contains { $0.contains("buttonStyle") }
                  && mergeWarnings.contains { $0.contains("accent") })
            // 空文档 merge → 全继承 parent
            var noWarnings: [String] = []
            let inherited = InputBubbleThemeResolver.merge(document: doc2, parent: base, id: "inherited", warnings: &noWarnings)
            check("round44 theme: 空文档 merge 继承 parent 全部字段",
                  inherited.id == "inherited" && inherited.name == "inherited"
                  && inherited.baseID == base.id && !inherited.isBuiltin
                  && inherited.accent == base.accent && noWarnings.isEmpty)
            // ThemeFontSpec.system(weight:) 用于 font(role:)
            var fontTheme = base
            let f = fontTheme.font(role: .body)
            check("round44 theme: font(role:) 默认系统字体落点", f.pointSize > 0)
            _ = f
        }

        // MARK: C. AgentCLI：windowsListRows 过滤/字段 + sessions list 本地直读
        do {
            func cgEntry(id: UInt32, pid: Int32, owner: String?, layer: Int,
                         bounds: [String: CGFloat]?, name: String?, onScreen: Bool) -> CGWindowEntry? {
                var dict: [String: Any] = [
                    kCGWindowNumber as String: id,
                    kCGWindowOwnerPID as String: pid,
                    kCGWindowLayer as String: layer,
                    kCGWindowIsOnscreen as String: onScreen,
                ]
                if let owner { dict[kCGWindowOwnerName as String] = owner }
                if let bounds { dict[kCGWindowBounds as String] = bounds }
                if let name { dict["kCGWindowName"] = name }
                return CGWindowEntry(from: dict)
            }
            let entries: [CGWindowEntry] = [
                cgEntry(id: 1, pid: 100, owner: "Terminal", layer: 0,
                        bounds: ["X": 10, "Y": 20, "Width": 800, "Height": 600], name: "t1", onScreen: true)!,
                cgEntry(id: 2, pid: 101, owner: nil, layer: 0,
                        bounds: nil, name: nil, onScreen: true)!,
                cgEntry(id: 3, pid: 102, owner: "Small", layer: 0,
                        bounds: ["X": 0, "Y": 0, "Width": 79, "Height": 100], name: "tiny", onScreen: true)!,
                cgEntry(id: 4, pid: 103, owner: "Off", layer: 0,
                        bounds: ["X": 0, "Y": 0, "Width": 500, "Height": 500], name: "off", onScreen: false)!,
                cgEntry(id: 5, pid: 104, owner: "Menu", layer: 25,
                        bounds: ["X": 0, "Y": 0, "Width": 800, "Height": 30], name: "menu", onScreen: true)!,
            ]
            let defaultRows = AgentCLI.windowsListRows(entries: entries, includeAll: false)
            let allRows = AgentCLI.windowsListRows(entries: entries, includeAll: true)
            check("round44 agentCLI: windowsListRows 默认只留 layer==0/在屏/≥80px",
                  defaultRows.count == 1
                  && (defaultRows[0]["windowId"] as? UInt32) == 1
                  && (defaultRows[0]["app"] as? String) == "Terminal"
                  && (defaultRows[0]["title"] as? String) == "t1"
                  && (defaultRows[0]["width"] as? CGFloat) == 800)
            check("round44 agentCLI: windowsListRows --all 保留无 bounds/离屏但滤非 0 层",
                  allRows.count == 4
                  && !allRows.contains { ($0["windowId"] as? UInt32) == 5 }
                  && allRows.contains { ($0["windowId"] as? UInt32) == 2 && $0["width"] == nil })
            // sessions list：隔离 home 写入 session-activity.json 后用真实读取路径
            let isoHome = NSTemporaryDirectory() + "vf-round44-sessions-\(UUID().uuidString)"
            try? FileManager.default.createDirectory(atPath: isoHome + "/.vibefocus", withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(atPath: isoHome) }
            let isoSnapshot: [String: SessionActivity] = [
                "sess-a": SessionActivity(lastEvent: .stop, at: Date(timeIntervalSince1970: 1_700_000_000), lastCode: "moved")
            ]
            if let data = SessionActivityTracker.encodeActivities(activities: isoSnapshot) {
                try? data.write(to: URL(fileURLWithPath: isoHome + "/.vibefocus/session-activity.json"))
            }
            check("round44 agentCLI: sessions list 本地直读文件返回 0",
                  AgentCLI.run(.sessionsList, home: isoHome, preferCFPreferences: false) == AgentCLIExitCode.ok)
            // 损坏文件走空表兜底仍返回 0
            try? Data("not-json".utf8).write(to: URL(fileURLWithPath: isoHome + "/.vibefocus/session-activity.json"))
            check("round44 agentCLI: sessions list 损坏文件空表兜底返回 0",
                  AgentCLI.run(.sessionsList, home: isoHome, preferCFPreferences: false) == AgentCLIExitCode.ok)
            // 本地直读 bubble theme/style list（原 CI 未覆盖：runBubbleThemeList/StyleList 主线程分支）
            let themeHome = NSTemporaryDirectory() + "vf-round44-theme-\(UUID().uuidString)"
            try? FileManager.default.createDirectory(atPath: themeHome + "/.vibefocus", withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(atPath: themeHome) }
            check("round44 agentCLI: bubble theme list 本地直读返回 0",
                  AgentCLI.run(.bubbleThemeList, home: themeHome, preferCFPreferences: false) == AgentCLIExitCode.ok)
            check("round44 agentCLI: bubble style list 本地直读返回 0",
                  AgentCLI.run(.bubbleStyleList, home: themeHome, preferCFPreferences: false) == AgentCLIExitCode.ok)
            // 用户主题/样式文件存在且合法（走 parseUserThemes/parseUserStyles 的 IO 读臂）
            try? #"{"themes":[{"id":"ocean","name":"海盐蓝","parent":"cream"}]}"#.write(
                toFile: themeHome + "/.vibefocus/bubble-themes.json", atomically: true, encoding: .utf8)
            try? #"{"styles":[{"id":"dense","name":"紧凑","parent":"compact"}]}"#.write(
                toFile: themeHome + "/.vibefocus/bubble-styles.json", atomically: true, encoding: .utf8)
            check("round44 agentCLI: bubble theme/style list 解析用户文件返回 0",
                  AgentCLI.run(.bubbleThemeList, home: themeHome, preferCFPreferences: false) == AgentCLIExitCode.ok
                  && AgentCLI.run(.bubbleStyleList, home: themeHome, preferCFPreferences: false) == AgentCLIExitCode.ok)
        }
    }
}
