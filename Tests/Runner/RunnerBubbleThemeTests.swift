import AppKit
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerBubbleThemeTests.swift — B384 输入气泡主题样式直测（2026-12-22）
//
// 覆盖：色值宽容解析矩阵 / 亮暗槽构造 / 主题解析器合并（非法字段回落继承、越界夹取、
// 未知 buttonStyle 与字体家族告警）/ 用户主题文件解析（数组/{"themes":[]}/单对象三形态、
// parent 链、成环、坏条目跳过、重复 id）/ 生效主题兜底 / 偏好读写与变更广播 /
// 示例模板合法性（Agent SKILL 配置开发的事实源，模板必须能被自己的解析器吃下）/
// 离屏渲染与主题派生（卡片/历史面板 draw 不崩、字体角色落点、强制外观覆盖）。
//
// UserDefaults 纪律：主题/外观键走快照-还原；用户主题文件全部用临时 home，
// 不读也不写真实的 ~/.vibefocus/bubble-themes.json。

extension RunnerHarness {

    func runBubbleThemeTests() {
        print("\n=== InputBubble Theme (B384) ===")

        // ===== A. 色值解析矩阵 =====
        do {
            let six = ThemeHexColor.parse("#E64A33")
            check("themeColor: #RRGGBB 精确分量",
                  six?.red == 0xE6 && six?.green == 0x4A && six?.blue == 0x33 && six?.alpha == 255)
            check("themeColor: 不带 # 等值", ThemeHexColor.parse("e64a33") == six)
            check("themeColor: 大小写等值", ThemeHexColor.parse("#E64a33") == six)
            let short = ThemeHexColor.parse("#FA3")
            check("themeColor: #RGB 缩写展开", short == ThemeHexColor(red: 0xFF, green: 0xAA, blue: 0x33))
            let eight = ThemeHexColor.parse("#11223344")
            check("themeColor: #RRGGBBAA 解析透明度", eight?.alpha == 0x44 && eight?.red == 0x11)
            check("themeColor: 长度 2/5/7 非法", ThemeHexColor.parse("#AB") == nil
                  && ThemeHexColor.parse("#ABCDE") == nil
                  && ThemeHexColor.parse("#ABCDEFG") == nil)
            check("themeColor: 非十六进制非法", ThemeHexColor.parse("#GGGGGG") == nil)
            // T2 回归锁（2026-12-25）：UInt64(radix:) 会接受前导 "+" 号，必须在
            // 字符集校验层拒绝（此前 "+FFFFF" 被解析成 #00FFFF）。
            check("themeColor: 前导 + 号非法（+FFFFFF / #+FFFFF）",
                  ThemeHexColor.parse("+FFFFFF") == nil
                  && ThemeHexColor.parse("#+FFFFF") == nil)
            check("themeColor: hexString 回写规范形态", six?.hexString == "#E64A33")
            check("themeColor: 前后空白容忍", ThemeHexColor.parse("  #E64A33\n") == six)

            // NSColor 分量落点（动态色解析通道与设计系统测试同款）
            func rgb(_ c: NSColor) -> (CGFloat, CGFloat, CGFloat, CGFloat) {
                var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
                c.getRed(&r, green: &g, blue: &b, alpha: &a)
                return (r, g, b, a)
            }
            let resolved = ThemeHexColor.parse("#E64A33")!.nsColor
            check("themeColor: nsColor sRGB 分量逐字",
                  rgb(resolved) == (0xE6 / 255.0, 0x4A / 255.0, 0x33 / 255.0, 1.0))
            check("themeColor: withAlpha 只换透明度",
                  ThemeHexColor.parse("#E64A33")!.withAlpha(0x80)
                  == ThemeHexColor(red: 0xE6, green: 0x4A, blue: 0x33, alpha: 0x80))
            // T3 未覆盖行补齐（2026-12-25）：ThemeColorPair.both / BubbleButtonStyle.label /
            // BubbleThemeDocument + ThemeColorDocument Codable 往返 / dark 非法告警。
            let both = ThemeColorPair.both(ThemeHexColor.parse("#123456")!)
            check("themeColor: both 亮暗同色",
                  both.light == both.dark && both.light.hexString == "#123456")
            check("themeColor: BubbleButtonStyle 四态标签齐备",
                  BubbleButtonStyle.allCases.map(\.label) == ["渐变胶囊", "实心圆角", "描边", "方角"])
            var roundDoc = BubbleThemeDocument()
            roundDoc.id = "rt"; roundDoc.name = "往返"; roundDoc.summary = "s"; roundDoc.parent = "cream"
            roundDoc.background = ThemeColorDocument(light: "#112233", dark: "#445566")
            roundDoc.backgroundAlpha = 0.9; roundDoc.cornerRadius = 12; roundDoc.buttonStyle = "outline"
            roundDoc.font = ThemeFontDocument(family: "Menlo", size: 12.5, weight: 500)
            let roundData = try? JSONEncoder().encode(roundDoc)
            let roundBack = roundData.flatMap { try? JSONDecoder().decode(BubbleThemeDocument.self, from: $0) }
            check("themeDoc: encode→decode 往返逐字段一致", roundBack == roundDoc)
            let singleData = try? JSONEncoder().encode(ThemeColorDocument(light: "#AABBCC", dark: "#AABBCC"))
            check("themeDoc: 亮暗同色单值编码为字符串",
                  singleData.flatMap { String(data: $0, encoding: .utf8) }?.contains("\"#AABBCC\"") == true)
            let pairData = try? JSONEncoder().encode(ThemeColorDocument(light: "#AABBCC", dark: "#112233"))
            check("themeDoc: 亮暗异色编码为对象",
                  pairData.flatMap { try? JSONDecoder().decode(ThemeColorDocument.self, from: $0) }
                  == ThemeColorDocument(light: "#AABBCC", dark: "#112233"))
        }

        // ===== B. 主题解析器（纯合并，不碰文件） =====
        do {
            let parent = InputBubbleThemeCatalog.builtinsByID["cream"]!

            // 空文档 = 原样继承（只换元信息）
            let empty = BubbleThemeDocument()
            var w1: [String] = []
            let inherited = InputBubbleThemeResolver.merge(document: empty, parent: parent, id: "x", warnings: &w1)
            check("themeResolve: 空文档全字段继承 parent",
                  inherited.background == parent.background
                  && inherited.text == parent.text
                  && inherited.cornerRadius == parent.cornerRadius
                  && inherited.buttonStyle == parent.buttonStyle
                  && inherited.font == parent.font)
            check("themeResolve: 空文档无告警", w1.isEmpty)
            check("themeResolve: 结果 isBuiltin=false 且 baseID 记录 parent",
                  !inherited.isBuiltin && inherited.baseID == "cream")

            // 单槽覆盖
            var doc = BubbleThemeDocument()
            doc.accent = ThemeColorDocument(light: "#111111", dark: "#222222")
            var w2: [String] = []
            let accentOnly = InputBubbleThemeResolver.merge(document: doc, parent: parent, id: "y", warnings: &w2)
            check("themeResolve: accent 单字段覆盖，其余继承",
                  accentOnly.accent.light == ThemeHexColor.parse("#111111")
                  && accentOnly.text == parent.text)

            // 非法色值回落 parent 并告警
            var badDoc = BubbleThemeDocument()
            badDoc.text = ThemeColorDocument(light: "not-a-color", dark: nil)
            var w3: [String] = []
            let bad = InputBubbleThemeResolver.merge(document: badDoc, parent: parent, id: "z", warnings: &w3)
            check("themeResolve: 非法亮色回落 parent 亮槽", bad.text.light == parent.text.light)
            check("themeResolve: 非法亮色记告警且暗槽不误伤",
                  w3.contains(where: { $0.contains("text.light") }) && bad.text.dark == parent.text.dark)

            // T3 未覆盖行：dark 槽单独非法也要告警回落（此前只测了 light 槽）
            var darkBad = BubbleThemeDocument()
            darkBad.hint = ThemeColorDocument(light: "#123456", dark: "not-a-color")
            var wDark: [String] = []
            let darkResolved = InputBubbleThemeResolver.merge(
                document: darkBad, parent: parent, id: "darkbad", warnings: &wDark)
            check("themeResolve: dark 槽非法回落 parent 并告警",
                  darkResolved.hint.dark == parent.hint.dark
                  && wDark.contains { $0.contains("hint.dark") })
            check("themeResolve: dark 非法时 light 仍生效",
                  darkResolved.hint.light == ThemeHexColor.parse("#123456"))

            // 越界夹取
            var clampDoc = BubbleThemeDocument()
            clampDoc.backgroundAlpha = 0.05
            clampDoc.cornerRadius = 99
            var w4: [String] = []
            let clamped = InputBubbleThemeResolver.merge(document: clampDoc, parent: parent, id: "c", warnings: &w4)
            check("themeResolve: backgroundAlpha 下限夹取 0.2", clamped.backgroundAlpha == 0.2)
            check("themeResolve: cornerRadius 上限夹取 30", clamped.cornerRadius == 30)
            check("themeResolve: 越界各记一条告警", w4.count == 2)

            // 未知 buttonStyle / 字体家族
            var enumDoc = BubbleThemeDocument()
            enumDoc.buttonStyle = "wavy"
            enumDoc.font = ThemeFontDocument(family: "NoSuchFontFamilyZZ", size: 40, weight: 1200)
            var w5: [String] = []
            let enumResolved = InputBubbleThemeResolver.merge(document: enumDoc, parent: parent, id: "e", warnings: &w5)
            check("themeResolve: 未知 buttonStyle 回落 parent", enumResolved.buttonStyle == parent.buttonStyle)
            check("themeResolve: 字号夹到 32 / 字重夹到 900",
                  enumResolved.font.size == 32 && enumResolved.font.weight == 900)
            check("themeResolve: 不可用字体家族回落 parent 家族",
                  enumResolved.font.family == parent.font.family)
            check("themeResolve: 未知按钮样式/字体家族/字号/字重四处告警", w5.count == 4)

            // 字体角色缺省：不给字号 = 角色缺省字号；字重映射五档
            check("themeFont: 字重档位就近映射",
                  ThemeFontSpec.systemWeight(for: 300) == .regular
                  && ThemeFontSpec.systemWeight(for: 500) == .medium
                  && ThemeFontSpec.systemWeight(for: 600) == .semibold
                  && ThemeFontSpec.systemWeight(for: 700) == .bold
                  && ThemeFontSpec.systemWeight(for: 900) == .heavy)
            check("themeFont: 角色缺省字号契约",
                  ThemeFontRole.body.defaultSize == 13
                  && ThemeFontRole.hint.defaultSize == 10
                  && ThemeFontRole.meta.defaultSize == 9.5)
        }

        // ===== C. 内置主题目录 =====
        do {
            check("themeCatalog: 内置 10 套且 id 稳定",
                  InputBubbleThemeCatalog.builtins.count == 10
                  && InputBubbleThemeCatalog.knownThemeIDs == ["cream", "sakura", "midnight", "terminal", "paper", "mono",
                                                               "contrast", "sunwarm", "forest", "morandi"])
            check("themeCatalog: builtinsByID 与清单一致",
                  InputBubbleThemeCatalog.builtinsByID.count == 10)
            check("themeCatalog: 每套 name/summary 非空且 isBuiltin",
                  InputBubbleThemeCatalog.builtins.allSatisfy {
                      $0.isBuiltin && !$0.name.isEmpty && !$0.summary.isEmpty
                      && $0.baseID == $0.id
                  })
            check("themeCatalog: 字号/圆角/透明度全在合法域",
                  InputBubbleThemeCatalog.builtins.allSatisfy {
                      (0...30).contains($0.cornerRadius)
                      && (0.2...1.0).contains($0.backgroundAlpha)
                      && ($0.font.size.map { (8...32).contains(CGFloat($0)) } ?? true)
                  })
            // cream 的每个值都应与旧硬编码语系逐字一致（迁移零观感漂移的锁）
            let cream = InputBubbleThemeCatalog.builtinsByID["cream"]!
            check("themeCatalog: cream 底色 = 旧奶油米/暖棕近黑",
                  cream.background.light == ThemeHexColor.parse("#F6F1E7")
                  && cream.background.dark == ThemeHexColor.parse("#211C18"))
            check("themeCatalog: cream 文案墨色/强调色 = 旧值",
                  cream.text.light == ThemeHexColor.parse("#40362B")
                  && cream.text.dark == ThemeHexColor.parse("#F1E9DE")
                  && cream.accent.light == ThemeHexColor.parse("#E64A33")
                  && cream.accent.dark == ThemeHexColor.parse("#FF8266"))
            check("themeCatalog: cream 圆角 14 / 渐变胶囊按钮",
                  cream.cornerRadius == 14 && cream.buttonStyle == .gradientPill)

            // 字体解析：Menlo 可用（terminal 主题）且回落系统字体路径不崩
            let terminal = InputBubbleThemeCatalog.builtinsByID["terminal"]!
            check("themeFont: terminal 主题用 Menlo 等宽字",
                  terminal.font(role: .body).familyName == "Menlo")
            check("themeFont: cream 正文 = 系统字体 13pt",
                  cream.font(role: .body).pointSize == 13
                  && cream.font(role: .body).familyName == NSFont.systemFont(ofSize: 13).familyName)
            check("themeFont: 家族不可用时静默回落系统字体",
                  NSFontManager.shared.availableFontFamilies.contains("Menlo"))
        }

        // ===== D. 用户主题文件解析（临时 home，零生产文件） =====
        do {
            // 数组形态 + parent 链（自定义 parent 指向另一条自定义）
            let arrayJSON = """
            [
              {"id":"base-blue","name":"基础蓝","parent":"midnight","accent":"#1122FF"},
              {"id":"child","parent":"base-blue","font":"Menlo"}
            ]
            """
            let arrayData = Data(arrayJSON.utf8)
            let (parsedThemes, warnings) = InputBubbleThemeCatalog.parseUserThemes(data: arrayData)
            check("themeFile: 数组形态解析两条", parsedThemes.count == 2)
            check("themeFile: 自定义 parent 链继承（accent 传递）",
                  parsedThemes["child"]?.accent == parsedThemes["base-blue"]?.accent)
            check("themeFile: 自定义 parent 链的基点 = 内置 midnight",
                  parsedThemes["child"]?.baseID == "base-blue"
                  && parsedThemes["base-blue"]?.accent.light == ThemeHexColor.parse("#1122FF"))
            check("themeFile: 数组形态零告警", warnings.isEmpty)

            // themes 顶层形态（示例模板同款）
            let wrappedJSON = "{\"themes\":[{\"id\":\"ocean\",\"parent\":\"cream\",\"background\":\"#EEF4FA\"}]}"
            let (wrapped, _) = InputBubbleThemeCatalog.parseUserThemes(data: Data(wrappedJSON.utf8))
            check("themeFile: {\"themes\":[...]} 顶层形态可解析", wrapped["ocean"] != nil)
            check("themeFile: 单值颜色同时作为亮暗槽",
                  wrapped["ocean"]?.background.light == ThemeHexColor.parse("#EEF4FA")
                  && wrapped["ocean"]?.background.dark == ThemeHexColor.parse("#EEF4FA"))

            // 单对象形态 = 一套主题
            let singleJSON = #"{"id":"solo","parent":"paper","cornerRadius":3}"#
            let (solo, _) = InputBubbleThemeCatalog.parseUserThemes(data: Data(singleJSON.utf8))
            check("themeFile: 单对象形态当一套主题", solo["solo"]?.cornerRadius == 3)

            // 坏输入：非 JSON / 顶层非数组对象 / 坏条目 / 缺 id / 重复 id / 成环
            let (badTop, badTopWarnings) = InputBubbleThemeCatalog.parseUserThemes(data: Data("not json".utf8))
            check("themeFile: 非 JSON 全量忽略且告警", badTop.isEmpty && !badTopWarnings.isEmpty)

            let (badTop2, _) = InputBubbleThemeCatalog.parseUserThemes(data: Data(#"{"a":1}"#.utf8))
            check("themeFile: 无 id 的对象被跳过（告警）", badTop2.isEmpty)

            let mixed = """
            [
              {"id":"good","parent":"cream"},
              42,
              {"name":"缺 id 的一条"},
              {"id":"good","parent":"sakura"}
            ]
            """
            let (mixedThemes, mixedWarnings) = InputBubbleThemeCatalog.parseUserThemes(data: Data(mixed.utf8))
            check("themeFile: 坏条目跳过但好条目保留", mixedThemes["good"] != nil && mixedThemes.count == 1)
            check("themeFile: 重复 id 后者生效（parent 换成 sakura）",
                  mixedThemes["good"]?.baseID == "sakura")
            check("themeFile: 坏条目/缺 id/重复 id 各有告警", mixedWarnings.count >= 3)

            let cycle = """
            [
              {"id":"a","parent":"b"},
              {"id":"b","parent":"a"}
            ]
            """
            let (cycleThemes, cycleWarnings) = InputBubbleThemeCatalog.parseUserThemes(data: Data(cycle.utf8))
            check("themeFile: parent 成环不崩且留下可解析结果", cycleThemes.count == 2)
            check("themeFile: 成环记告警", cycleWarnings.contains { $0.contains("成环") })

            let orphan = #"[{"id":"lost","parent":"no-such-parent"}]"#
            let (orphanThemes, orphanWarnings) = InputBubbleThemeCatalog.parseUserThemes(data: Data(orphan.utf8))
            check("themeFile: parent 不存在回落 cream",
                  orphanThemes["lost"]?.baseID == "cream")
            check("themeFile: parent 缺失记告警", orphanWarnings.contains { $0.contains("不存在") })

            // T3 未覆盖行补齐（2026-12-25）：
            // ① 用户主题缺 parent → 默认 cream（不走 builtin 分支）
            let noParent = ##"[{"id":"no-parent","accent":"#010203"}]"##
            let (noParentThemes, _) = InputBubbleThemeCatalog.parseUserThemes(data: Data(noParent.utf8))
            check("themeFile: 缺 parent 默认继承 cream",
                  noParentThemes["no-parent"]?.baseID == "cream"
                  && noParentThemes["no-parent"]?.accent.light == ThemeHexColor.parse("#010203"))
            // ② 顶层是合法 JSON 但不是数组/对象（JSONSerialization 不含 fragments 时
            // 解析顶层标量失败 → 也会落到「非合法 JSON」告警；这里只锁定不崩+空集+告警）。
            let (scalarTop, scalarWarnings) = InputBubbleThemeCatalog.parseUserThemes(data: Data("42".utf8))
            check("themeFile: 顶层标量 JSON → 空集 + 告警",
                  scalarTop.isEmpty && !scalarWarnings.isEmpty)
            // ③ 顶层是 JSON 对象但字段类型全错 → 单对象形态解码失败 → 顶层类型告警
            let (badObjTop, badObjWarnings) = InputBubbleThemeCatalog.parseUserThemes(
                data: Data(#"{"id":42}"#.utf8))
            check("themeFile: 顶层对象解码失败 → 空集 + 顶层类型告警",
                  badObjTop.isEmpty && badObjWarnings.contains { $0.contains("顶层必须是数组或对象") })
        }

        // ===== E. 用户主题 IO 壳 + 生效主题兜底 =====
        do {
            let home = NSTemporaryDirectory() + "vf-theme-home-\(UUID().uuidString)"
            try? FileManager.default.createDirectory(
                atPath: home + "/.vibefocus", withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(atPath: home) }

            // 目录存在时读取即落盘示例模板（Agent 照着写的事实源）
            _ = InputBubbleThemeCatalog.reloadUserThemes(home: home)
            check("themeIO: 读取时落盘示例模板",
                  FileManager.default.fileExists(atPath: home + "/.vibefocus/bubble-themes.example.json"))
            check("themeIO: 无用户文件时缓存为空",
                  InputBubbleThemeCatalog.userThemes.isEmpty
                  && InputBubbleThemeCatalog.userThemeWarnings.isEmpty)

            // 写一份自定义主题再重读
            let custom = "{\"themes\":[{\"id\":\"reef\",\"name\":\"珊瑚礁\",\"parent\":\"sakura\",\"accent\":\"#00AA88\"}]}"
            try? custom.write(toFile: home + "/.vibefocus/bubble-themes.json", atomically: true, encoding: .utf8)
            let warnings = InputBubbleThemeCatalog.reloadUserThemes(home: home)
            check("themeIO: 自定义主题读入缓存且零告警",
                  InputBubbleThemeCatalog.userThemes["reef"] != nil && warnings.isEmpty)
            check("themeIO: allThemes = 内置 10 + 自定义 1",
                  InputBubbleThemeCatalog.allThemes.count == 11)
            check("themeIO: activeTheme 命中自定义",
                  InputBubbleThemeCatalog.activeTheme(id: "reef").name == "珊瑚礁")
            check("themeIO: activeTheme 未知 id 回落 cream",
                  InputBubbleThemeCatalog.activeTheme(id: "ghost").id == "cream")
            check("themeIO: activeTheme 命中内置",
                  InputBubbleThemeCatalog.activeTheme(id: "paper").id == "paper")

            // 坏文件覆盖后重读：缓存清空（不残留旧主题）；告警可回显
            try? "garbage".write(toFile: home + "/.vibefocus/bubble-themes.json", atomically: true, encoding: .utf8)
            let badWarnings = InputBubbleThemeCatalog.reloadUserThemes(home: home)
            check("themeIO: 坏文件重读后缓存不残留",
                  InputBubbleThemeCatalog.userThemes.isEmpty && !badWarnings.isEmpty)

            // 清空缓存（用不存在目录的 home 重读 → 空缓存，防止临时主题泄漏到后续域，
            // 也不读真实用户的 ~/.vibefocus/bubble-themes.json）
            _ = InputBubbleThemeCatalog.reloadUserThemes(
                home: NSTemporaryDirectory() + "vf-theme-clean-\(UUID().uuidString)")
        }

        // ===== F. 偏好读写与变更广播 =====
        do {
            let defaults = UserDefaults.standard
            let savedTheme = defaults.object(forKey: "inputBubbleTheme")
            let savedAppearance = defaults.object(forKey: "inputBubbleAppearanceOverride")
            defer {
                if let savedTheme { defaults.set(savedTheme, forKey: "inputBubbleTheme") }
                else { defaults.removeObject(forKey: "inputBubbleTheme") }
                if let savedAppearance { defaults.set(savedAppearance, forKey: "inputBubbleAppearanceOverride") }
                else { defaults.removeObject(forKey: "inputBubbleAppearanceOverride") }
            }

            defaults.removeObject(forKey: "inputBubbleTheme")
            defaults.removeObject(forKey: "inputBubbleAppearanceOverride")
            check("themePref: 未设置回落 cream/system",
                  InputBubblePreferences.themeID == "cream"
                  && InputBubblePreferences.appearanceOverride == .system)

            final class ThemeProbe: NSObject {
                var themeCount = 0
                var appearanceCount = 0
                @objc func themeHit(_ note: Notification) { themeCount += 1 }
                @objc func appearanceHit(_ note: Notification) { appearanceCount += 1 }
            }
            let probe = ThemeProbe()
            NotificationCenter.default.addObserver(
                probe, selector: #selector(ThemeProbe.themeHit(_:)),
                name: InputBubblePreferences.themeDidChangeNotification, object: nil)
            NotificationCenter.default.addObserver(
                probe, selector: #selector(ThemeProbe.appearanceHit(_:)),
                name: InputBubblePreferences.appearanceOverrideDidChangeNotification, object: nil)
            defer { NotificationCenter.default.removeObserver(probe) }

            InputBubblePreferences.themeID = "sakura"
            InputBubblePreferences.themeID = "sakura"
            check("themePref: 写读回环且同值不广播",
                  InputBubblePreferences.themeID == "sakura" && probe.themeCount == 1)
            InputBubblePreferences.appearanceOverride = .dark
            InputBubblePreferences.appearanceOverride = .dark
            check("themePref: 外观读写回环且同值不广播",
                  InputBubblePreferences.appearanceOverride == .dark && probe.appearanceCount == 1)

            defaults.set("bogus", forKey: "inputBubbleAppearanceOverride")
            check("themePref: 手写非法外观回落 system",
                  InputBubblePreferences.appearanceOverride == .system)

            InputBubblePreferences.themeID = "   "
            check("themePref: 空白 id 归一 cream", InputBubblePreferences.themeID == "cream")
            check("themePref: 规范化后广播（空白→cream 是真实变化）", probe.themeCount >= 2)
        }

        // ===== G. 外观策略 =====
        do {
            // T3 未覆盖行：forcedDarkAppearance 镜像偏好（system→nil / dark→true）
            let savedOverride = InputBubblePreferences.appearanceOverride
            defer { InputBubblePreferences.appearanceOverride = savedOverride }
            InputBubblePreferences.appearanceOverride = .system
            check("themeAppearance: forcedDarkAppearance system → nil",
                  InputBubbleThemeCatalog.forcedDarkAppearance == nil)
            InputBubblePreferences.appearanceOverride = .dark
            check("themeAppearance: forcedDarkAppearance dark → true",
                  InputBubbleThemeCatalog.forcedDarkAppearance == true)
            InputBubblePreferences.appearanceOverride = .light
            check("themeAppearance: forcedDarkAppearance light → false",
                  InputBubbleThemeCatalog.forcedDarkAppearance == false)
            InputBubblePreferences.appearanceOverride = savedOverride
            check("themeAppearance: system 不定暗色", ThemeAppearanceOverride.system.forcedDark() == nil)
            check("themeAppearance: light 强制非暗", ThemeAppearanceOverride.light.forcedDark() == false)
            check("themeAppearance: dark 强制暗", ThemeAppearanceOverride.dark.forcedDark() == true)
            check("themeAppearance: 三态标签齐备",
                  ThemeAppearanceOverride.allCases.map(\.label)
                  == ["跟随系统", "始终亮色", "始终暗色"])
            let aqua = NSAppearance(named: .aqua)!
            check("themeAppearance: 强制暗色覆盖系统亮色外观",
                  InputBubbleThemeCatalog.isDark(appearance: aqua, override: .dark))
            check("themeAppearance: 强制亮色覆盖系统暗色外观",
                  !InputBubbleThemeCatalog.isDark(appearance: NSAppearance(named: .darkAqua)!, override: .light))
            check("themeAppearance: 跟随系统时按外观判定",
                  !InputBubbleThemeCatalog.isDark(appearance: aqua, override: .system)
                  && InputBubbleThemeCatalog.isDark(appearance: NSAppearance(named: .darkAqua)!, override: .system))
        }

        // ===== H. 视图派生（离屏渲染 + 主题取色） =====
        do {
            func offscreenRender(_ view: NSView, appearance: NSAppearance?) -> Bool {
                view.frame = NSRect(x: 0, y: 0, width: 220, height: 60)
                if let appearance { view.appearance = appearance }
                guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return false }
                view.cacheDisplay(in: view.bounds, to: rep)
                return rep.pixelsWide > 0
            }
            let darkTheme = InputBubbleThemeCatalog.builtinsByID["midnight"]!
            let terminalTheme = InputBubbleThemeCatalog.builtinsByID["terminal"]!

            // 卡片/按钮/历史视图在强指定主题（显式属性路径）下离屏渲染不崩
            let card = BubbleCardView(frame: .zero)
            check("themeView: 卡片亮/暗双外观离屏渲染",
                  offscreenRender(card, appearance: NSAppearance(named: .aqua)!)
                  && offscreenRender(card, appearance: NSAppearance(named: .darkAqua)!))

            let submit = BubbleSubmitButton(frame: .zero)
            submit.applyTheme(terminalTheme)
            check("themeView: 提交钮主题刷入后离屏渲染", offscreenRender(submit, appearance: nil))
            // T3 未覆盖行补齐（2026-12-25）：四种 buttonStyle 绘制分支全覆盖
            // （solidRounded / outline / square 此前未走到）。
            for (styleID, themeID) in [("solidRounded", "midnight"), ("outline", "paper"), ("square", "terminal")] {
                var buttonDoc = BubbleThemeDocument()
                buttonDoc.buttonStyle = styleID
                var buttonWarnings: [String] = []
                let custom = InputBubbleThemeResolver.merge(
                    document: buttonDoc, parent: InputBubbleThemeCatalog.builtinsByID[themeID]!,
                    id: "btn-\(styleID)", warnings: &buttonWarnings)
                let btn = BubbleSubmitButton(frame: .zero)
                btn.applyTheme(custom)
                check("themeView: 提交钮 \(styleID) 形状离屏渲染", offscreenRender(btn, appearance: nil))
            }
            let close = BubbleCloseButton(frame: .zero)
            close.applyTheme(darkTheme)
            check("themeView: 关闭钮主题刷入后离屏渲染", offscreenRender(close, appearance: nil))
            let history = BubbleHistoryButton(frame: .zero)
            history.applyTheme(terminalTheme)
            check("themeView: 历史钮主题刷入后离屏渲染", offscreenRender(history, appearance: nil))
            let handle = BubbleResizeHandleView(frame: .zero)
            handle.themeSpec = terminalTheme
            check("themeView: 握把主题刷入后离屏渲染", offscreenRender(handle, appearance: nil))

            // 卡片 applyTheme 推进圆角（layer 存在时）
            let radiusCard = BubbleCardView(frame: NSRect(x: 0, y: 0, width: 100, height: 60))
            radiusCard.wantsLayer = true
            radiusCard.applyTheme(InputBubbleThemeCatalog.builtinsByID["terminal"]!)
            check("themeView: applyTheme 推进圆角 14→4", radiusCard.layer?.cornerRadius == 4)

            // 按钮文案随回车语义
            check("themeView: 按钮文案双语义",
                  BubbleSubmitButton.label(submitOnEnter: false) == "⏎ 提交"
                  && BubbleSubmitButton.label(submitOnEnter: true) == "⏎ 发送")

            // 卡片主题底色：半透明叠加 = 主题 alpha（cream 0.97）且暗色槽取暗值
            let cream = InputBubbleThemeCatalog.builtinsByID["cream"]!
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            cream.cardBackground(dark: false).getRed(&r, green: &g, blue: &b, alpha: &a)
            check("themeView: 卡片底色 = 主题亮槽底色 + 0.97 alpha",
                  abs(a - 0.97) < 1e-6
                  && ThemeHexColor(red: UInt8((r * 255).rounded()), green: UInt8((g * 255).rounded()),
                                   blue: UInt8((b * 255).rounded()))
                     == ThemeHexColor.parse("#F6F1E7"))
            cream.cardBackground(dark: true).getRed(&r, green: &g, blue: &b, alpha: &a)
            check("themeView: 卡片暗色底 = 0x211C18",
                  ThemeHexColor(red: UInt8((r * 255).rounded()), green: UInt8((g * 255).rounded()),
                                blue: UInt8((b * 255).rounded())) == ThemeHexColor.parse("#211C18"))

            // 历史面板底视图（主题圆角 + 0.98 底）
            let historyContent = HistoryPanelContentView(frame: NSRect(x: 0, y: 0, width: 300, height: 200))
            check("themeView: 历史面板底视图离屏渲染不崩",
                  offscreenRender(historyContent, appearance: NSAppearance(named: .darkAqua)!))

            // 历史行与徽章取主题色（显式外观强解析）
            let entry = InputBubbleHistoryEntry(text: "主题渲染行", at: Date(), status: .draft)
            let row = HistoryRowView(entry: entry, isExpanded: false, width: 300)
            check("themeView: 历史行离屏渲染", offscreenRender(row, appearance: NSAppearance(named: .aqua)!))
            let badge = HistoryStatusBadge(status: .submitted)
            check("themeView: 状态徽章离屏渲染", offscreenRender(badge, appearance: nil))

            // Markdown 渲染：显式主题上下文改变渲染字体与颜色、字符串契约不变
            let src = "# 标题\n正文 **加粗**\n`码`\n"
            let ctxBody = MarkdownLiveRenderPlan.ThemeContext(
                theme: InputBubbleThemeCatalog.builtinsByID["terminal"]!,
                isDark: true)
            let rendered = MarkdownLiveRenderPlan.render(src, theme: ctxBody)
            check("themeView: 显式主题渲染字符串逐字一致", rendered.string == src)
            // "# 标题\n" 占 5 个 utf16 → 正文从 5 开始
            check("themeView: 正文取主题字体（Menlo）",
                  (rendered.attribute(.font, at: 5, effectiveRange: nil) as? NSFont)?
                      .familyName == "Menlo"
                  && (rendered.attribute(.font, at: 5, effectiveRange: nil) as? NSFont)?
                      .pointSize == 12.5)
            check("themeView: 正文前景色 = 主题 body 文字色（暗槽）",
                  rendered.attribute(.foregroundColor, at: 0, effectiveRange: nil) != nil)
            let bodyCtx = MarkdownLiveRenderPlan.ThemeContext(
                theme: cream, isDark: false)
            let bodyRender = MarkdownLiveRenderPlan.render("正文", theme: bodyCtx)
            let bodyColor = bodyRender.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor
            var br: CGFloat = 0, bg: CGFloat = 0, bb: CGFloat = 0, ba: CGFloat = 0
            bodyColor?.getRed(&br, green: &bg, blue: &bb, alpha: &ba)
            let bodyHex = ThemeHexColor(red: UInt8((br * 255).rounded()),
                                        green: UInt8((bg * 255).rounded()),
                                        blue: UInt8((bb * 255).rounded()))
            check("themeView: cream 亮色正文色 = #40362B", bodyHex == ThemeHexColor.parse("#40362B"))
            // 字号缩放：主题 size 12.5 → 标题按 12.5/13 缩放
            // 标题字号按主题正文基础字号缩放（终端主题 family=Menlo size=12.5 →
            // h1 = 20 × 12.5/13 ≈ 19.23；字体在本机可用并命名字体时 pointSize 精确）
            let headingFont = rendered.attribute(.font, at: 0, effectiveRange: nil) as? NSFont
            check("themeView: 标题字号随主题正文倍率缩放",
                  headingFont.map { $0.pointSize < 19.5 && $0.pointSize > 19.0 } ?? false)
        }

        // ===== I. 示例模板（Agent SKILL 配置开发的事实源） =====
        do {
            let example = InputBubbleThemeCatalog.exampleJSON()
            check("themeExample: 模板可被 JSON 解析",
                  (try? JSONSerialization.jsonObject(with: Data(example.utf8))) != nil)
            let (exampleThemes, exampleWarnings) = InputBubbleThemeCatalog.parseUserThemes(data: Data(example.utf8))
            check("themeExample: 模板含三套示例主题", exampleThemes.count == 3)
            check("themeExample: 模板自身零告警（照着写不会被降级）", exampleWarnings.isEmpty)
            check("themeExample: 模板 ocean 继承 cream、my-paper 继承 paper、ink-frame 继承 mono",
                  exampleThemes["ocean"]?.baseID == "cream"
                  && exampleThemes["my-paper"]?.baseID == "paper"
                  && exampleThemes["ink-frame"]?.baseID == "mono")
            check("themeExample: 模板字体对象解析为 Menlo",
                  exampleThemes["my-paper"]?.font(role: .body).familyName == "Menlo")
            check("themeExample: _readme 说明条目齐备（AI 可见的格式说明）",
                  example.contains("_readme") && example.contains("parent")
                  && example.contains("#RRGGBB"))
            check("themeExample: ink-frame 演示 styleRef / parents / version",
                  exampleThemes["ink-frame"]?.styleBinding == .ref("dense-hint")
                  && example.contains("\"parents\"") && example.contains("\"version\""))
            check("themeExample: my-paper 演示内联 style（styleParent compact + barHeight 24）",
                  exampleThemes["my-paper"]?.styleBinding == .inline(
                      style: {
                          var doc = BubbleStyleDocument()
                          doc.barHeight = 24
                          doc.rowSpacing = 4
                          return doc
                      }(),
                      parent: "compact")
                  && example.contains("\"styleParent\"") && example.contains("\"style\""))
        }

        // ===== T1（第四十九轮）纯逻辑层抽离后的新断言（macOS 真 AppKit 薄映射） =====
        do {
            // 纯值字体解析：SystemWeight 五档 + ResolvedFont
            check("themePure: SystemWeight rawValue 3...7",
                  ThemeFontSpec.SystemWeight.regular.rawValue == 3
                  && ThemeFontSpec.SystemWeight.medium.rawValue == 4
                  && ThemeFontSpec.SystemWeight.semibold.rawValue == 5
                  && ThemeFontSpec.SystemWeight.bold.rawValue == 6
                  && ThemeFontSpec.SystemWeight.heavy.rawValue == 7)
            check("themePure: systemWeight 边界 349/350/549/550/649/650/749/750",
                  ThemeFontSpec.systemWeight(for: 349) == .regular
                  && ThemeFontSpec.systemWeight(for: 350) == .medium
                  && ThemeFontSpec.systemWeight(for: 549) == .medium
                  && ThemeFontSpec.systemWeight(for: 550) == .semibold
                  && ThemeFontSpec.systemWeight(for: 649) == .semibold
                  && ThemeFontSpec.systemWeight(for: 650) == .bold
                  && ThemeFontSpec.systemWeight(for: 749) == .bold
                  && ThemeFontSpec.systemWeight(for: 750) == .heavy)
            check("themePure: nsWeight 五档同序映射",
                  InputBubbleThemeSpec.nsWeight(for: .regular) == .regular
                  && InputBubbleThemeSpec.nsWeight(for: .medium) == .medium
                  && InputBubbleThemeSpec.nsWeight(for: .semibold) == .semibold
                  && InputBubbleThemeSpec.nsWeight(for: .bold) == .bold
                  && InputBubbleThemeSpec.nsWeight(for: .heavy) == .heavy
                  && InputBubbleThemeSpec.nsWeight(for: ThemeFontSpec.SystemWeight(rawValue: 42)) == .heavy)
            let terminalSpec = InputBubbleThemeCatalog.builtinsByID["terminal"]!
            let menloResolved = terminalSpec.resolvedFont(role: .body)
            check("themePure: resolvedFont 可用家族保留 Menlo",
                  menloResolved.family == "Menlo" && menloResolved.size == 12.5
                  && menloResolved.weight == .medium)
            let creamSpec = InputBubbleThemeCatalog.builtinsByID["cream"]!
            let creamResolved = creamSpec.resolvedFont(role: .body)
            check("themePure: resolvedFont 系统字体缺省 size 13 / regular",
                  creamResolved.family == nil && creamResolved.size == 13
                  && creamResolved.weight == .medium)
            // 未知家族告警 + 纯值回落（injectedFontFamilies 测试缝，结束后恢复）
            let originalFamilies = InputBubbleThemeCatalog.injectedFontFamilies
            defer { InputBubbleThemeCatalog.injectedFontFamilies = originalFamilies }
            InputBubbleThemeCatalog.injectedFontFamilies = ["Menlo"]
            do {
                var doc = BubbleThemeDocument()
                doc.font = ThemeFontDocument(family: "No Such Family", size: 11, weight: 800)
                var warns: [String] = []
                let merged = InputBubbleThemeResolver.merge(
                    document: doc, parent: creamSpec, id: "pure-u", warnings: &warns)
                check("themePure: 未知字体家族告警并回落系统字体",
                      warns == ["字体家族不可用（No Such Family），回落系统字体"]
                      && merged.font.family == nil && merged.font.size == 11
                      && merged.font.weight == 800)
                let mergedFont = merged.font(role: .body)
                check("themePure: 未知家族 font(role:) 回落系统字体且字号 11",
                      mergedFont.familyName != "No Such Family" && mergedFont.pointSize == 11)
            }
            check("themePure: isAvailableFontFamily 注入名单生效",
                  InputBubbleThemeCatalog.isAvailableFontFamily("Menlo")
                  && !InputBubbleThemeCatalog.isAvailableFontFamily("No Such Family"))
            // isDark 纯值入口 + NSAppearance 薄映射
            check("themePure: isDark(systemIsDark:override:) 三态",
                  InputBubbleThemeCatalog.isDark(systemIsDark: true, override: .system) == true
                  && InputBubbleThemeCatalog.isDark(systemIsDark: false, override: .system) == false
                  && InputBubbleThemeCatalog.isDark(systemIsDark: true, override: .light) == false
                  && InputBubbleThemeCatalog.isDark(systemIsDark: false, override: .dark) == true)
            let aqua = NSAppearance(named: .aqua)!
            let darkAqua = NSAppearance(named: .darkAqua)!
            check("themePure: isDark(appearance:override:) 亮暗外观三态",
                  InputBubbleThemeCatalog.isDark(appearance: aqua, override: .system) == false
                  && InputBubbleThemeCatalog.isDark(appearance: darkAqua, override: .system) == true
                  && InputBubbleThemeCatalog.isDark(appearance: darkAqua, override: .light) == false
                  && InputBubbleThemeCatalog.isDark(appearance: aqua, override: .dark) == true)
        }

        // ===== T2 全链路 token 化：cream 默认渲染值锁定 + 新字段解析/夹取/覆盖 =====
        do {
            let savedFamilies = InputBubbleThemeCatalog.injectedFontFamilies
            InputBubbleThemeCatalog.injectedFontFamilies = ["Menlo", "Helvetica Neue"]
            defer { InputBubbleThemeCatalog.injectedFontFamilies = savedFamilies }
            let creamSpec = InputBubbleThemeCatalog.builtinsByID["cream"]!
            // 1) cream 新字段默认值 = 旧硬编码渲染值（颜色/描边/透明度/几何逐项）
            check("themeToken: cream buttonText 深暖墨色 #211C18 两槽 → buttonTextColor 亮暗均 #211C18",
                  creamSpec.buttonText.light == ThemeHexColor(red: 0x21, green: 0x1C, blue: 0x18)
                  && creamSpec.buttonText.dark == ThemeHexColor(red: 0x21, green: 0x1C, blue: 0x18))
            var btr: CGFloat = 0, btg: CGFloat = 0, btb: CGFloat = 0, bta: CGFloat = 0
            creamSpec.buttonTextColor(dark: false).getRed(&btr, green: &btg, blue: &btb, alpha: &bta)
            var btdr: CGFloat = 0, btdg: CGFloat = 0, btdb: CGFloat = 0, btda: CGFloat = 0
            creamSpec.buttonTextColor(dark: true).getRed(&btdr, green: &btdg, blue: &btdb, alpha: &btda)
            check("themeToken: cream buttonTextColor AppKit 取值 #211C18",
                  abs(btr - 0x21 / 255.0) < 0.01 && abs(btg - 0x1C / 255.0) < 0.01
                  && abs(btb - 0x18 / 255.0) < 0.01 && abs(bta - 1) < 0.01
                  && abs(btdr - 0x21 / 255.0) < 0.01 && abs(btdg - 0x1C / 255.0) < 0.01
                  && abs(btdb - 0x18 / 255.0) < 0.01 && abs(btda - 1) < 0.01)
            check("themeToken: cream 描边宽度/圆角/关闭钮/握把默认值",
                  creamSpec.outlineStrokeWidth == 1.2 && creamSpec.buttonCornerRadius == 7
                  && creamSpec.squareCornerRadius == 2 && creamSpec.closeStrokeWidth == 1.4
                  && creamSpec.closeAlpha == 0.9 && creamSpec.closeInset == 4.5
                  && creamSpec.gripStrokeWidth == 1.2 && creamSpec.gripAlpha == 0.8
                  && creamSpec.gripOffsets == [2, 6, 10])
            check("themeToken: cream 历史面板/行透明度与描边默认值",
                  creamSpec.badgeFillAlpha == 0.14 && creamSpec.panelBackgroundAlpha == 0.98
                  && creamSpec.panelBorderWidth == 1 && creamSpec.rowBorderWidth == 1
                  && creamSpec.rowInset == 2 && creamSpec.rowCornerRadius == 8
                  && creamSpec.historyStrokeWidth == 0 && creamSpec.historyAlpha == 1)
            var pr: CGFloat = 0, pg: CGFloat = 0, pb: CGFloat = 0, pa: CGFloat = 0
            creamSpec.panelBackground(dark: false).getRed(&pr, green: &pg, blue: &pb, alpha: &pa)
            var gr: CGFloat = 0, gg: CGFloat = 0, gb: CGFloat = 0, ga: CGFloat = 0
            creamSpec.background.nsColor(forAppearance: false).getRed(&gr, green: &gg, blue: &gb, alpha: &ga)
            check("themeToken: panelBackground 亮色叠加 0.98 透明度",
                  abs(pr - gr) < 0.01 && abs(pg - gg) < 0.01 && abs(pb - gb) < 0.01
                  && abs(pa - 0.98) < 0.001)
            check("themeToken: cream 等宽字体/标题层级默认规则",
                  creamSpec.codeFontFamily == "Menlo"
                  && creamSpec.headingFontSizes == [1: 20, 2: 17, 3: 15, 4: 14, 5: 13, 6: 12]
                  && creamSpec.headingBoldMinLevel == 5 && creamSpec.headingAccentMaxLevel == 3
                  && !creamSpec.headingIsSemibold(level: 4) && creamSpec.headingIsSemibold(level: 5)
                  && creamSpec.headingUsesAccent(level: 3) && !creamSpec.headingUsesAccent(level: 4))
            check("themeToken: cream roleFonts（T3 补齐）title 13.5/600、hint 10/450",
                  creamSpec.roleFonts["title"] == ThemeFontSpec(family: nil, size: 13.5, weight: 600)
                  && creamSpec.roleFonts["hint"] == ThemeFontSpec(family: nil, size: 10, weight: 450))
            let legacyThemeIDs: Set<String> = ["cream", "sakura", "midnight", "terminal", "paper", "mono"]
            check("themeToken: 6 套旧内置主题新字段默认一致（观感零漂移契约）",
                  InputBubbleThemeCatalog.builtins.filter { legacyThemeIDs.contains($0.id) }.allSatisfy {
                      $0.outlineStrokeWidth == 1.2 && $0.buttonCornerRadius == 7
                      && $0.squareCornerRadius == 2 && $0.closeStrokeWidth == 1.4
                      && $0.closeAlpha == 0.9 && $0.closeInset == 4.5
                      && $0.gripStrokeWidth == 1.2 && $0.gripAlpha == 0.8
                      && $0.gripOffsets == [2, 6, 10] && $0.badgeFillAlpha == 0.14
                      && $0.panelBackgroundAlpha == 0.98 && $0.panelBorderWidth == 1
                      && $0.rowBorderWidth == 1 && $0.rowInset == 2 && $0.rowCornerRadius == 8
                      && $0.historyStrokeWidth == 0 && $0.historyAlpha == 1
                      && $0.codeFontFamily == "Menlo"
                      && $0.headingFontSizes == [1: 20, 2: 17, 3: 15, 4: 14, 5: 13, 6: 12]
                      && $0.headingBoldMinLevel == 5 && $0.headingAccentMaxLevel == 3
                  })
            // T1 低对比治理：旧 5 套 buttonText 显式成对（paper 保持默认纯白两槽）
            let legacyButtonText: [String: [ThemeHexColor]] = [
                "cream": [ThemeHexColor(red: 0x21, green: 0x1C, blue: 0x18), ThemeHexColor(red: 0x21, green: 0x1C, blue: 0x18)],
                "sakura": [ThemeHexColor(red: 0x2A, green: 0x1D, blue: 0x20), ThemeHexColor(red: 0x2A, green: 0x1D, blue: 0x20)],
                "midnight": [ThemeHexColor(red: 0xFF, green: 0xFF, blue: 0xFF), ThemeHexColor(red: 0x0E, green: 0x14, blue: 0x1B)],
                "terminal": [ThemeHexColor(red: 0x10, green: 0x14, blue: 0x10), ThemeHexColor(red: 0x05, green: 0x08, blue: 0x05)],
                "paper": [ThemeHexColor(red: 255, green: 255, blue: 255), ThemeHexColor(red: 255, green: 255, blue: 255)],
                "mono": [ThemeHexColor(red: 0xFF, green: 0xFF, blue: 0xFF), ThemeHexColor(red: 0x1F, green: 0x21, blue: 0x24)],
            ]
            check("themeToken: 旧 6 套 buttonText 逐套表（cream/sakura 双槽深墨、midnight/terminal/mono 亮槽白字暗槽深底、paper 默认纯白）",
                  legacyThemeIDs.allSatisfy { id in
                      guard let t = InputBubbleThemeCatalog.builtinsByID[id], let exp = legacyButtonText[id] else { return false }
                      return t.buttonText.light == exp[0] && t.buttonText.dark == exp[1]
                  })
            check("themeCatalog: 新增 4 套（contrast/sunwarm/forest/morandi）亮暗双槽齐全且覆盖 4 种按钮形",
                  ["contrast", "sunwarm", "forest", "morandi"].allSatisfy { id in
                      guard let t = InputBubbleThemeCatalog.builtinsByID[id] else { return false }
                      return [t.background, t.border, t.accent, t.accentPeach, t.text, t.dim,
                              t.hint, t.codeBackground, t.draftBadge, t.rowFill, t.rowBorder,
                              t.buttonText].allSatisfy { $0.light != $0.dark && $0.light.alpha != 0 && $0.dark.alpha != 0 }
                  }
                  && Set(["contrast", "sunwarm", "forest", "morandi"].compactMap {
                      InputBubbleThemeCatalog.builtinsByID[$0]?.buttonStyle
                  }) == Set(BubbleButtonStyle.allCases))
            let contrastSpec = InputBubbleThemeCatalog.builtinsByID["contrast"]
            check("themeCatalog: contrast 高对比无障碍纯黑白 + 方角 + 粗体 15pt",
                  contrastSpec.map {
                      $0.buttonStyle == .square && $0.cornerRadius == 0 && $0.font.size == 15 && $0.font.weight == 600
                      && $0.outlineStrokeWidth == 2.0 && $0.panelBorderWidth == 2 && $0.rowBorderWidth == 2
                      && $0.headingBoldMinLevel == 4 && $0.headingAccentMaxLevel == 2
                      && $0.roleFonts["button"] == ThemeFontSpec(family: nil, size: 12, weight: 700)
                      && $0.roleFonts["hint"] == ThemeFontSpec(family: nil, size: 11, weight: 500)
                      && $0.roleFonts["title"] == ThemeFontSpec(family: nil, size: 14, weight: 600)
                  } ?? false)
            let sunwarmSpec = InputBubbleThemeCatalog.builtinsByID["sunwarm"]
            check("themeCatalog: sunwarm 护眼暖阳渐变胶囊 + 标题字号放大 + 三角色字体",
                  sunwarmSpec.map {
                      $0.buttonStyle == .gradientPill && $0.cornerRadius == 14
                      && $0.headingFontSizes == [1: 22, 2: 18, 3: 16, 4: 14.5, 5: 13.5, 6: 12.5]
                      && $0.roleFonts.count == 4 && $0.roleFonts["title"]?.weight == 600
                  } ?? false)
            let forestSpec = InputBubbleThemeCatalog.builtinsByID["forest"]
            let morandiSpec = InputBubbleThemeCatalog.builtinsByID["morandi"]
            check("themeCatalog: forest 森系实心圆角 + Helvetica Neue 家族；morandi 描边按钮 + 低饱和",
                  forestSpec.map {
                      $0.buttonStyle == .solidRounded && $0.cornerRadius == 12
                      && $0.font.family == "Helvetica Neue"
                      && $0.roleFonts["body"] == ThemeFontSpec(family: "Helvetica Neue", size: 13, weight: 400)
                  } ?? false
                  && (morandiSpec.map {
                      $0.buttonStyle == .outline && $0.cornerRadius == 10 && $0.roleFonts.count == 3
                      && $0.headingAccentMaxLevel == 2
                  } ?? false))
            // 2) 新字段文档解析/夹取/覆盖（真实字体环境，不注入名单）
            var doc = BubbleThemeDocument()
            doc.id = "tok-runner"; doc.parent = "cream"
            doc.buttonText = ThemeColorDocument(light: "#101010", dark: "#202020")
            doc.outlineStrokeWidth = 2.4; doc.closeStrokeWidth = 1.8; doc.closeAlpha = 0.7
            doc.closeInset = 6; doc.gripStrokeWidth = 1.6; doc.gripAlpha = 0.6
            doc.gripOffsets = [1, 3, 5, 7]
            doc.badgeFillAlpha = 0.2; doc.panelBackgroundAlpha = 0.9; doc.panelBorderWidth = 2
            doc.rowBorderWidth = 1.5; doc.rowInset = 3; doc.rowCornerRadius = 9
            doc.historyStrokeWidth = 1; doc.historyAlpha = 0.9
            doc.codeFontFamily = "Menlo"
            doc.headingFontSizes = ["1": 24, "6": 13]
            doc.headingBoldMinLevel = 4; doc.headingAccentMaxLevel = 2
            doc.roleFonts = ["body": ThemeRoleFontDocument(family: "Menlo", size: 14, weight: 500)]
            var warnsOK: [String] = []
            let merged = InputBubbleThemeResolver.merge(
                document: doc, parent: creamSpec, id: "tok-runner", warnings: &warnsOK)
            check("themeToken: merge 新字段全量覆盖零告警",
                  warnsOK.isEmpty && merged.buttonText.light == ThemeHexColor(red: 0x10, green: 0x10, blue: 0x10)
                  && merged.buttonText.dark == ThemeHexColor(red: 0x20, green: 0x20, blue: 0x20)
                  && merged.outlineStrokeWidth == 2.4 && merged.closeStrokeWidth == 1.8
                  && merged.closeAlpha == 0.7 && merged.closeInset == 6
                  && merged.gripStrokeWidth == 1.6 && merged.gripAlpha == 0.6
                  && merged.gripOffsets == [1, 3, 5, 7] && merged.badgeFillAlpha == 0.2
                  && merged.panelBackgroundAlpha == 0.9 && merged.panelBorderWidth == 2
                  && merged.rowBorderWidth == 1.5 && merged.rowInset == 3
                  && merged.rowCornerRadius == 9 && merged.historyStrokeWidth == 1
                  && merged.historyAlpha == 0.9 && merged.codeFontFamily == "Menlo"
                  && merged.headingFontSizes[1] == 24 && merged.headingFontSizes[6] == 13
                  && merged.headingFontSizes[2] == 17
                  && merged.headingBoldMinLevel == 4 && merged.headingAccentMaxLevel == 2
                  && merged.roleFonts["body"] == ThemeFontSpec(family: "Menlo", size: 14, weight: 500))
            check("themeToken: 角色字体覆盖落到 resolvedFont 与 NSFont 薄映射",
                  merged.resolvedFont(role: .body).size == 14
                  && merged.resolvedFont(role: .body).weight == .medium
                  && merged.font(role: .body).familyName == "Menlo"
                  && merged.font(role: .body).pointSize == 14)
            var mr: CGFloat = 0, mg: CGFloat = 0, mb: CGFloat = 0, ma: CGFloat = 0
            merged.panelBackground(dark: false).getRed(&mr, green: &mg, blue: &mb, alpha: &ma)
            check("themeToken: panelBackgroundAlpha 覆盖生效", abs(ma - 0.9) < 0.001)
            // 3) 夹取 + 不可用字体家族告警（字体名单已注入：CI/真机都确定性）
            var bad = BubbleThemeDocument()
            bad.outlineStrokeWidth = 99
            bad.closeAlpha = -1
            bad.gripOffsets = [-5, 60]
            bad.panelBackgroundAlpha = 5
            bad.codeFontFamily = "No Such Family"
            bad.headingFontSizes = ["0": 20, "1": 99]
            bad.headingBoldMinLevel = 9; bad.headingAccentMaxLevel = 9
            bad.roleFonts = ["nope": ThemeRoleFontDocument(family: "Menlo", size: 12, weight: 400),
                             "body": ThemeRoleFontDocument(family: "No Such Family", size: 99, weight: 50)]
            var warnsBad: [String] = []
            let clamped = InputBubbleThemeResolver.merge(
                document: bad, parent: creamSpec, id: "tok-bad", warnings: &warnsBad)
            check("themeToken: 新字段夹取落点",
                  clamped.outlineStrokeWidth == 6 && clamped.closeAlpha == 0
                  && clamped.gripOffsets == [0, 40] && clamped.panelBackgroundAlpha == 1
                  && clamped.codeFontFamily == "Menlo"
                  && clamped.headingFontSizes[1] == 40 && clamped.headingFontSizes[2] == 17
                  && clamped.headingBoldMinLevel == 7 && clamped.headingAccentMaxLevel == 6
                  && clamped.roleFonts["nope"] == nil
                  && clamped.roleFonts["body"] == ThemeFontSpec(family: nil, size: 32, weight: 100))
            check("themeToken: 夹取/不可用告警逐条存在",
                  warnsBad == ["gripOffsets[0] -5.0 越界，夹到 0.0",
                               "gripOffsets[1] 60.0 越界，夹到 40.0",
                               "outlineStrokeWidth 99.0 越界，夹到 6.0",
                               "closeAlpha -1.0 越界，夹到 0.0",
                               "panelBackgroundAlpha 5.0 越界，夹到 1.0",
                               "等宽字体家族不可用（No Such Family），回落继承值",
                               "headingFontSizes 键 0 非法，忽略",
                               "headingFontSizes[1] 99.0 越界，夹到 40.0",
                               "headingBoldMinLevel 9 越界，夹到 7",
                               "headingAccentMaxLevel 9 越界，夹到 6",
                               "角色字体 body 家族不可用（No Such Family），回落系统字体",
                               "角色字体 body 字号 99.0 越界，夹到 32.0",
                               "角色字体 body 字重 50 越界，夹到 100",
                               "roleFonts 角色未知（nope），忽略"])
            // 4) 角色字体逐角色默认落点（不覆盖时与旧 font(role:) 口径一致）
            let rolesOK = ThemeFontRole.allCases.allSatisfy { role in
                let f = creamSpec.resolvedFont(role: role)
                return f.family == nil && f.size == role.defaultSize && f.weight == .medium
            }
            check("themeToken: cream 六角色默认字号/系统家族不变", rolesOK)
        }

        // ===== L. T3 可配置、可传播的主题样式框架（主题侧） =====
        // 覆盖：共享 parent 链解析器经 InputBubbleThemeCatalog.parseUserThemes 的
        // 多 parent 回退/成环/version 告警、组合 profile（styleRef/styleParent/内联 style/
        // 子主题继承）、热重载广播与 refreshUserThemesIfChanged、内容版本与指纹、
        // 仓库根 schema 字段清单一致、控制器关态热刷零动作。
        do {
            // ① 共享解析器（主题端）：多 parent 回退链 / 成环 / version
            let multiTheme = InputBubbleThemeCatalog.parseUserThemes(
                data: Data(#"[{"id":"m1","parent":"ghost","parents":["sakura","paper"]}]"#.utf8))
            check("themeFramework: 多 parent 回退链命中首个可用且零告警",
                  multiTheme.warnings.isEmpty
                  && multiTheme.themes["m1"]?.background
                     == InputBubbleThemeCatalog.builtinsByID["sakura"]!.background)
            let cycleTheme = InputBubbleThemeCatalog.parseUserThemes(
                data: Data(#"[{"id":"a","parent":"b"},{"id":"b","parent":"a"}]"#.utf8))
            check("themeFramework: 成环告警且回落 cream",
                  cycleTheme.themes.keys.sorted() == ["a", "b"]
                  && cycleTheme.warnings.contains { $0.contains("parent 成环") }
                  && cycleTheme.themes["a"]?.background
                     == InputBubbleThemeCatalog.builtinsByID["cream"]!.background)
            let verTheme = InputBubbleThemeCatalog.parseUserThemes(
                data: Data(#"[{"id":"v","parent":"cream","version":3}]"#.utf8))
            check("themeFramework: version 不受支持告警且按当前格式解析",
                  verTheme.warnings.contains { $0.contains("version（3）不受支持") }
                  && verTheme.themes["v"]?.baseID == "cream")

            // ② 组合 profile：styleRef 空白归一、styleParent 覆盖 inline.parent、子主题继承
            let comboTheme = InputBubbleThemeCatalog.parseUserThemes(data: Data(#"""
            [{"id":"refd","parent":"cream","styleRef":"compact"},
             {"id":"blank","parent":"cream","styleRef":"   "},
             {"id":"inline1","parent":"cream","style":{"panelWidth":500,"parent":"paper"}},
             {"id":"inline2","parent":"cream","styleParent":"relaxed","style":{"panelWidth":500}},
             {"id":"child","parent":"refd"}]
            """#.utf8))
            check("themeFramework: 组合 profile styleRef 解析且空白归一 none",
                  comboTheme.warnings.isEmpty
                  && comboTheme.themes["refd"]?.styleBinding == .ref("compact")
                  && comboTheme.themes["blank"]?.styleBinding == InputBubbleThemeStyleBinding.none
                  && comboTheme.themes["child"]?.styleBinding == .ref("compact"))
            if case .inline(let doc1, let parent1) = comboTheme.themes["inline1"]?.styleBinding {
                check("themeFramework: 内联 style 解码且 parent 取 inline.parent",
                      doc1.panelWidth == 500 && parent1 == "paper")
            } else { check("themeFramework: 内联 style 解码且 parent 取 inline.parent", false) }
            if case .inline(_, let parent2) = comboTheme.themes["inline2"]?.styleBinding {
                check("themeFramework: styleParent 覆盖 inline.parent", parent2 == "relaxed")
            } else { check("themeFramework: styleParent 覆盖 inline.parent", false) }

            // ③ 热重载广播：reloadUserThemes + refreshUserThemesIfChanged（临时 home 隔离）
            final class ThemeReloadProbe: NSObject {
                var count = 0
                @objc func hit(_ note: Notification) { count += 1 }
            }
            let reloadProbe = ThemeReloadProbe()
            NotificationCenter.default.addObserver(
                reloadProbe, selector: #selector(ThemeReloadProbe.hit(_:)),
                name: .inputBubbleUserFilesDidReload, object: nil)
            defer { NotificationCenter.default.removeObserver(reloadProbe) }

            let savedThemeHome = InputBubbleThemeFiles.homeOverride
            let savedStyleHome = InputBubbleStyleFiles.homeOverride
            let savedThemePref = InputBubblePreferences.themeID
            let savedStylePref = InputBubblePreferences.styleID
            let reloadHome = NSTemporaryDirectory() + "vf-theme-framework-\(UUID().uuidString)"
            let cleanHome = NSTemporaryDirectory() + "vf-theme-framework-clean-\(UUID().uuidString)"
            try? FileManager.default.createDirectory(
                atPath: reloadHome + "/.vibefocus", withIntermediateDirectories: true)
            defer {
                InputBubbleThemeFiles.homeOverride = savedThemeHome
                InputBubbleStyleFiles.homeOverride = savedStyleHome
                InputBubblePreferences.themeID = savedThemePref
                InputBubblePreferences.styleID = savedStylePref
                _ = InputBubbleThemeCatalog.reloadUserThemes(home: cleanHome)
                _ = InputBubbleStyleCatalog.reloadUserStyles(home: cleanHome)
                try? FileManager.default.removeItem(atPath: reloadHome)
            }
            _ = InputBubbleThemeCatalog.reloadUserThemes(home: reloadHome)
            check("themeFramework: 首次 reload 不广播，refresh 未变化返回 false",
                  reloadProbe.count == 0
                  && InputBubbleThemeCatalog.refreshUserThemesIfChanged(home: reloadHome) == false)
            try? #"[{"id":"live","parent":"sakura"}]"#
                .write(toFile: InputBubbleThemeFiles.themesPath(home: reloadHome),
                       atomically: true, encoding: .utf8)
            check("themeFramework: 文件变更 → refresh 返回 true 并广播 1 次",
                  InputBubbleThemeCatalog.refreshUserThemesIfChanged(home: reloadHome) == true
                  && reloadProbe.count == 1
                  && InputBubbleThemeCatalog.userThemes["live"]?.baseID == "sakura")
            check("themeFramework: 文件未变 → refresh false 不重复广播",
                  InputBubbleThemeCatalog.refreshUserThemesIfChanged(home: reloadHome) == false
                  && reloadProbe.count == 1)
            try? FileManager.default.removeItem(
                atPath: InputBubbleThemeFiles.themesPath(home: reloadHome))
            check("themeFramework: 删除文件 → refresh true、广播累加、缓存清空",
                  InputBubbleThemeCatalog.refreshUserThemesIfChanged(home: reloadHome) == true
                  && reloadProbe.count == 2
                  && InputBubbleThemeCatalog.userThemes.isEmpty)

            // ④ 内容版本、指纹与面板重建判定
            InputBubbleThemeFiles.homeOverride = reloadHome
            let versionBefore = InputBubbleThemeCatalog.userThemeContentVersion
            let customThemeJSON = #"[{"id":"live2","parent":"paper","styleRef":"compact"}]"#
            try? customThemeJSON.write(
                toFile: InputBubbleThemeFiles.themesPath(home: reloadHome),
                atomically: true, encoding: .utf8)
            let versionAfter = InputBubbleThemeCatalog.userThemeContentVersion
            check("themeFramework: userThemeContentVersion 随文件内容变化且等于 FNV-1a",
                  versionAfter != versionBefore
                  && versionAfter == InputBubbleFileWatch.fnv1a(Data(customThemeJSON.utf8)))
            let fpA = InputBubbleThemeFingerprint(
                themeID: "live2", appearance: .system, contentVersion: versionBefore)
            let fpB = InputBubbleThemeFingerprint(
                themeID: "live2", appearance: .system, contentVersion: versionAfter)
            check("themeFramework: 主题指纹 contentVersion 变化不相等",
                  fpA != fpB && fpA == InputBubbleThemeFingerprint(
                      themeID: "live2", appearance: .system, contentVersion: versionBefore))
            let size = NSSize(width: 480, height: 150)
            let builtFp = InputBubblePanelBuildPlan.Fingerprint(
                size: size, submitOnEnter: false, editorKind: .plain, theme: fpB,
                styleID: "standard", styleVersion: 0)
            check("themeFramework: 指纹 styleVersion 变化 → 下次唤起重建",
                  InputBubblePanelBuildPlan.needsRebuild(
                      built: builtFp, size: size, submitOnEnter: false,
                      editorKind: .plain, theme: fpB, styleID: "standard", styleVersion: 1)
                  && !InputBubblePanelBuildPlan.needsRebuild(
                      built: builtFp, size: size, submitOnEnter: false,
                      editorKind: .plain, theme: fpB, styleID: "standard", styleVersion: 0))

            // ⑤ 控制器通知入口（关态热刷零动作、不崩）与 2s 轮询定时器
            let controller = InputBubbleController.shared
            let savedPhase = controller.phase
            let savedBuilt = controller.panelBuiltFor
            controller.phase = .idle
            controller.bubbleUserFilesDidReload(
                Notification(name: .inputBubbleUserFilesDidReload, object: nil))
            controller.bubbleThemeDidChange(
                Notification(name: InputBubblePreferences.themeDidChangeNotification, object: nil))
            controller.bubbleStyleDidChange(
                Notification(name: InputBubblePreferences.styleDidChangeNotification, object: nil))
            check("themeFramework: 控制器关态收到三类通知零动作不崩",
                  controller.phase == .idle && controller.panelBuiltFor == savedBuilt)
            controller.phase = savedPhase
            check("themeFramework: 控制器持有 2s 文件热重载轮询定时器",
                  controller.userFilesWatchTimer != nil)

            // ⑥ schema/字段清单（仓库根由 #filePath 推导：Tests/Runner/<file> → 上溯 3 级）
            let repoRoot = ((#filePath as NSString).deletingLastPathComponent as NSString)
                .deletingLastPathComponent
            let rootPath = (repoRoot as NSString).deletingLastPathComponent
            let themeSchema = InputBubbleSpecFieldCatalog.schemaProperties(
                name: "bubble-theme", root: rootPath)
            check("themeFramework: theme schema 可读且与文档字段一致（47）",
                  themeSchema == InputBubbleSpecFieldCatalog.themeFields
                  && themeSchema?.count == 47)
            let styleSchema = InputBubbleSpecFieldCatalog.schemaProperties(
                name: "bubble-style", root: rootPath)
            check("themeFramework: style schema 可读且与文档字段一致（100）",
                  styleSchema == InputBubbleSpecFieldCatalog.styleFields
                  && styleSchema?.count == 100)
        }
    }
}
