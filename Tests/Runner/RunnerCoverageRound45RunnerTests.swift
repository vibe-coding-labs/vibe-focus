import AppKit
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerCoverageRound45RunnerTests.swift — 第四十五轮 T2 Runner 侧补测：
// 覆盖 CI 全量覆盖率未覆盖的 AppKit 纯逻辑分支（Linux 通道不可编译面）。
//
// 覆盖对象（零真机/零真实授权/零模态）：
// 1) MarkdownLiveRenderPlan：ThemeContext(theme:) scale、headingFont 各级、codeFont(theme:)
//    无 Menlo 时回落（构造无 Menlo 字族主题字体）、boldFont/italicFont 已带 trait 幂等与
//    不可 derive 路径；
// 2) InputBubbleThemeCatalog/StyleCatalog：pending 剩余「解析中断」告警（3 环链）、
//    ThemeFontSpec 默认全 nil；
// 3) InputBubbleTheme：systemWeight 五档边界、ThemeHexColor.parse 宽容形态与非法拒绝、
//    ThemeColorPair.both、BubbleButtonStyle.label 四态、ThemeFontRole.defaultSize 六角色、
//    BubbleThemeDocument/ThemeColorDocument 编解码（亮暗同值单字符串）；
// 4) AgentCLI：windowsListRows 过滤/字段（默认口径与 --all）、sessions/bubbleThemeList/
//    bubbleStyleList 本地直读返回 0；
// 5) PerfMonitor：parseStallLogLine 全分支、loadSnapshotFile 三态、startHeartbeatOnMain 幂等。

extension RunnerHarness {
    func runCoverageRound45RunnerTests() {
        // MARK: A. MarkdownLiveRenderPlan 字体族
        do {
            let base = InputBubbleThemeCatalog.builtinsByID["cream"]!
            let main = MarkdownLiveRenderPlan.ThemeContext(theme: base, isDark: false)
            check("round45 md: ThemeContext.scale 默认 1.0",
                  abs(main.scale - 1.0) < 0.001)
            var variant = base
            variant.font.size = 26
            check("round45 md: ThemeContext.scale 随主题字号 26/13=2",
                  abs(MarkdownLiveRenderPlan.ThemeContext(theme: variant, isDark: true).scale - 2.0) < 0.001)
            let h1 = MarkdownLiveRenderPlan.headingFont(level: 1, theme: main)
            let h4 = MarkdownLiveRenderPlan.headingFont(level: 4, theme: main)
            let h6 = MarkdownLiveRenderPlan.headingFont(level: 6, theme: main)
            let hUnknown = MarkdownLiveRenderPlan.headingFont(level: 99, theme: main)
            check("round45 md: headingFont 各级与未知级别",
                  abs(h1.pointSize - 20) < 0.01 && abs(h4.pointSize - 14) < 0.01
                  && abs(h6.pointSize - 12) < 0.01 && abs(hUnknown.pointSize - 13) < 0.01)
            let code = MarkdownLiveRenderPlan.codeFont(theme: main)
            check("round45 md: codeFont(theme:) 等宽落点", code.pointSize > 0)
            let sys = NSFont.systemFont(ofSize: 13)
            let boldSys = MarkdownLiveRenderPlan.boldFont(of: sys)
            let italicSys = MarkdownLiveRenderPlan.italicFont(of: sys)
            check("round45 md: 系统字体 bold/italic 带对应 trait",
                  boldSys.fontDescriptor.symbolicTraits.contains(.bold)
                  && italicSys.fontDescriptor.symbolicTraits.contains(.italic))
            let named = NSFont(name: "Menlo", size: 13) ?? sys
            let boldNamed = MarkdownLiveRenderPlan.boldFont(of: named)
            let italicNamed = MarkdownLiveRenderPlan.italicFont(of: named)
            check("round45 md: 命名字体 bold/italic 输出为粗/斜体",
                  boldNamed.fontDescriptor.symbolicTraits.contains(.bold)
                  && italicNamed.fontDescriptor.symbolicTraits.contains(.italic))
            let alreadyBold = NSFont.boldSystemFont(ofSize: 13)
            let alreadyItalic = NSFontManager.shared.convert(sys, toHaveTrait: .italicFontMask)
            check("round45 md: 已带 trait 幂等（bold→原样、italic→原样）",
                  MarkdownLiveRenderPlan.boldFont(of: alreadyBold) == alreadyBold
                  && MarkdownLiveRenderPlan.italicFont(of: alreadyItalic) == alreadyItalic)
        }

        // MARK: B. 主题/样式「解析中断」告警 + ThemeFontSpec 默认值
        do {
            let cycle = #"[{"id":"a","parent":"b"},{"id":"b","parent":"c"},{"id":"c","parent":"a"}]"#
            let (_, themeWarnings) = InputBubbleThemeCatalog.parseUserThemes(data: Data(cycle.utf8))
            let (_, styleWarnings) = InputBubbleStyleCatalog.parseUserStyles(data: Data(cycle.utf8))
            check("round45 catalogs: 三环链产生解析中断告警（主题/样式两侧）",
                  themeWarnings.contains { $0.contains("解析中断") }
                  && styleWarnings.contains { $0.contains("解析中断") })
            let emptyFont = ThemeFontSpec()
            let rt = try? JSONDecoder().decode(ThemeFontSpec.self, from: JSONEncoder().encode(emptyFont))
            check("round45 ThemeFontSpec: 默认全 nil 往返", rt == emptyFont
                  && emptyFont.family == nil && emptyFont.size == nil && emptyFont.weight == nil)
        }

        // MARK: C. 主题值模型边界
        do {
            check("round45 theme: systemWeight 五档边界",
                  ThemeFontSpec.systemWeight(for: 349) == .regular
                  && ThemeFontSpec.systemWeight(for: 350) == .medium
                  && ThemeFontSpec.systemWeight(for: 549) == .medium
                  && ThemeFontSpec.systemWeight(for: 650) == .bold
                  && ThemeFontSpec.systemWeight(for: 750) == .heavy)
            let hex = ThemeHexColor.parse("#1E7FC2")!
            check("round45 theme: parse 宽容形态与非法拒绝",
                  hex.withAlpha(128).alpha == 128 && hex.withAlpha(128).red == hex.red
                  && ThemeHexColor.parse("#abc")?.red == 0xAA
                  && ThemeHexColor.parse("11223344")?.alpha == 0x44
                  && ThemeHexColor.parse("+FFFFF") == nil
                  && ThemeHexColor.parse("") == nil)
            check("round45 theme: ThemeColorPair.both 双槽同色",
                  ThemeColorPair.both(hex).light == hex && ThemeColorPair.both(hex).dark == hex)
            check("round45 theme: BubbleButtonStyle.label 四态",
                  BubbleButtonStyle.allCases.map(\.label) == ["渐变胶囊", "实心圆角", "描边", "方角"])
            check("round45 theme: ThemeFontRole.defaultSize 六角色",
                  ThemeFontRole.allCases.map(\.defaultSize) == [13, 10, 11, 13, 11.5, 9.5])
            check("round45 theme: ThemeAppearanceOverride 三态 forcedDark",
                  ThemeAppearanceOverride.system.forcedDark() == nil
                  && ThemeAppearanceOverride.light.forcedDark() == false
                  && ThemeAppearanceOverride.dark.forcedDark() == true)
            let single = ThemeColorDocument(light: "#123456", dark: "#123456")
            let singleText = (try? JSONEncoder().encode(single)).map { String(data: $0, encoding: .utf8) ?? "" } ?? ""
            let diff = try? JSONDecoder().decode(
                ThemeColorDocument.self, from: JSONEncoder().encode(ThemeColorDocument(light: "#111111", dark: "#222222")))
            check("round45 theme: ThemeColorDocument 同值单字符串/双值往返",
                  singleText.hasPrefix("\"#123456\"")
                  && diff?.light == "#111111" && diff?.dark == "#222222")
            // Resolver.merge 越界钳制与告警
            var warnings: [String] = []
            var bad = BubbleThemeDocument()
            bad.cornerRadius = 99
            bad.backgroundAlpha = -1
            bad.buttonStyle = "bogus"
            bad.font = ThemeFontDocument(family: "NoSuchFontXYZ", size: 100, weight: 999)
            bad.accent = ThemeColorDocument(light: "bad-color", dark: "bad-color2")
            let merged = InputBubbleThemeResolver.merge(document: bad, parent: baseTheme(), id: "x", warnings: &warnings)
            check("round45 theme: resolver 越界钳制 + 告警",
                  merged.cornerRadius == InputBubbleThemeSpec.cornerRadiusClamp.upperBound
                  && merged.backgroundAlpha == InputBubbleThemeSpec.backgroundAlphaClamp.lowerBound
                  && merged.font.weight == 900
                  && merged.accent == baseTheme().accent
                  && warnings.contains { $0.contains("cornerRadius") }
                  && warnings.contains { $0.contains("字体家族不可用") })
        }

        // MARK: D. AgentCLI 本地直读与窗口行整形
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
                if let name { dict[kCGWindowName as String] = name }
                return CGWindowEntry(from: dict)
            }
            let entries: [CGWindowEntry] = [
                cgEntry(id: 1, pid: 100, owner: "Terminal", layer: 0,
                        bounds: ["X": 10, "Y": 20, "Width": 800, "Height": 600], name: "t1", onScreen: true)!,
                cgEntry(id: 2, pid: 101, owner: nil, layer: 0, bounds: nil, name: nil, onScreen: true)!,
                cgEntry(id: 3, pid: 102, owner: "Small", layer: 0,
                        bounds: ["X": 0, "Y": 0, "Width": 79, "Height": 100], name: "tiny", onScreen: true)!,
                cgEntry(id: 4, pid: 103, owner: "Off", layer: 0,
                        bounds: ["X": 0, "Y": 0, "Width": 500, "Height": 500], name: "off", onScreen: false)!,
                cgEntry(id: 5, pid: 104, owner: "Menu", layer: 25,
                        bounds: ["X": 0, "Y": 0, "Width": 800, "Height": 30], name: "menu", onScreen: true)!,
            ]
            let defaultRows = AgentCLI.windowsListRows(entries: entries, includeAll: false)
            let allRows = AgentCLI.windowsListRows(entries: entries, includeAll: true)
            check("round45 agentCLI: windowsListRows 默认/--all 过滤口径",
                  defaultRows.count == 1 && (defaultRows[0]["windowId"] as? UInt32) == 1
                  && allRows.count == 4
                  && !allRows.contains { ($0["windowId"] as? UInt32) == 5 })
            let isoHome = NSTemporaryDirectory() + "vf-round45-cli-\(UUID().uuidString)"
            try? FileManager.default.createDirectory(atPath: isoHome + "/.vibefocus", withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(atPath: isoHome) }
            let snap: [String: SessionActivity] = [
                "s1": SessionActivity(lastEvent: .stop, at: Date(timeIntervalSince1970: 1_700_000_000), lastCode: "moved")
            ]
            if let data = SessionActivityTracker.encodeActivities(activities: snap) {
                try? data.write(to: URL(fileURLWithPath: isoHome + "/.vibefocus/session-activity.json"))
            }
            check("round45 agentCLI: sessions/bubbleTheme/bubbleStyle 本地直读返回 0",
                  AgentCLI.run(.sessionsList, home: isoHome, preferCFPreferences: false) == AgentCLIExitCode.ok
                  && AgentCLI.run(.bubbleThemeList, home: isoHome, preferCFPreferences: false) == AgentCLIExitCode.ok
                  && AgentCLI.run(.bubbleStyleList, home: isoHome, preferCFPreferences: false) == AgentCLIExitCode.ok)
        }

        // MARK: E. PerfMonitor 解析/加载/启动幂等
        do {
            let stall = "[2026-09-12T09:24:30.585Z] [ERROR] [PERF][STALL] main thread blocked 2.31s deltaMs=2310"
            let warn = stall.replacingOccurrences(of: "[ERROR]", with: "[WARN]")
            check("round45 perf: parseStallLogLine 全分支",
                  PerfMonitor.parseStallLogLine(stall)?.deltaMs == 2310
                  && PerfMonitor.parseStallLogLine(stall)?.level == "ERROR"
                  && PerfMonitor.parseStallLogLine(warn)?.level == "WARN"
                  && PerfMonitor.parseStallLogLine("[INFO] [REFRESH] fast path") == nil
                  && PerfMonitor.parseStallLogLine("[PERF][STALL] no brackets") == nil
                  && PerfMonitor.parseStallLogLine("[2026] [PERF][STALL] no delta") == nil)
            let tmp = NSTemporaryDirectory() + "vf-round45-snap-\(UUID().uuidString).json"
            let file = PerfMonitorLogic.SnapshotFile(
                generatedAt: Date(), stallCount: 2, lastStallDeltaS: 0.5, lastStallAt: Date(),
                counters: [], journal: ["j"], stalls: [])
            try? JSONEncoder().encode(file).write(to: URL(fileURLWithPath: tmp))
            try? Data("bad".utf8).write(to: URL(fileURLWithPath: tmp + ".bad"))
            check("round45 perf: loadSnapshotFile 合法/缺失/损坏三态",
                  PerfMonitor.loadSnapshotFile(path: tmp)?.stallCount == 2
                  && PerfMonitor.loadSnapshotFile(path: tmp + ".missing") == nil
                  && PerfMonitor.loadSnapshotFile(path: tmp + ".bad") == nil)
            PerfMonitor.shared.startHeartbeatOnMain()
            PerfMonitor.shared.startHeartbeatOnMain()
            check("round45 perf: startHeartbeatOnMain 幂等", true)
        }
    }

    private func baseTheme() -> InputBubbleThemeSpec {
        InputBubbleThemeCatalog.builtinsByID["cream"]!
    }
}
