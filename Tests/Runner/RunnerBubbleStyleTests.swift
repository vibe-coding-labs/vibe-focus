import AppKit
import Foundation
import SwiftUI
@testable import VibeFocusKit

// Tests/Runner/RunnerBubbleStyleTests.swift — 输入气泡版式样式（B385，2026-12-22）直测：
// 值模型（默认字段 = B175 起沿用的版式数值）、样式解析合并（继承/钳制/告警/布尔覆盖）、
// 用户样式文件解析（形态宽容/坏条目/重复/环/缺 parent）、目录（内置六套 + 生效样式回退）、
// 偏好 styleID（读写/归一/广播）、布局 contentFrames 随样式变化、卡片热刷、Agent 通道
// （settings 白名单 bubble.style + CLI 解析 + 本地直读清单 + SKILL 说明）、示例模板自检。

extension RunnerHarness {

    func runBubbleStyleTests() {
        print("\n=== InputBubble Style (B385) ===")

        let standard = InputBubbleStyleCatalog.builtinsByID["standard"]!
        let compact = InputBubbleStyleCatalog.builtinsByID["compact"]!
        let relaxed = InputBubbleStyleCatalog.builtinsByID["relaxed"]!
        let minimal = InputBubbleStyleCatalog.builtinsByID["minimal"]!

        // ===== A. 值模型默认值 = 旧版式数值（观感零漂移契约） =====
        do {
            let def = InputBubbleStyleSpec(id: "x", name: "x", summary: "", baseID: "standard", isBuiltin: false)
            check("styleModel: 默认留白 12 / 顶距 14 / 底栏 26",
                  def.contentInsetX == 12 && def.contentTopGap == 14 && def.barHeight == 26)
            check("styleModel: 默认控件全显 + 1px 描边 + 投影",
                  def.showHint && def.showHistoryButton && def.showResizeGrip
                  && def.borderWidth == 1.0 && def.hasShadow)
            check("styleModel: 默认行距 1.0（不建段落样式）", def.paragraphStyle() == nil)
            check("styleModel: 行距 1.2 → 段落样式存在且倍率正确",
                  InputBubbleStyleSpec(id: "y", name: "", summary: "", baseID: "standard",
                                       isBuiltin: false, lineHeightMultiple: 1.2)
                  .paragraphStyle()?.lineHeightMultiple == 1.2)
            check("styleCatalog: standard 内置 = 全默认值",
                  standard.contentInsetX == 12 && standard.barHeight == 26
                  && standard.showHint && standard.borderWidth == 1.0 && standard.hasShadow)
        }

        // ===== B. 解析合并：继承 / 逐字段覆盖 / 钳制告警 / 布尔覆盖 =====
        do {
            var warnings: [String] = []
            var doc = BubbleStyleDocument()
            doc.parent = "compact"
            doc.contentInsetX = 99          // 越界 → 40
            doc.barHeight = 40              // 合法
            doc.showHint = true             // 覆盖 compact 的 false
            doc.lineHeightMultiple = 0.3    // 越界 → 0.8
            let merged = InputBubbleStyleResolver.merge(
                document: doc, parent: InputBubbleStyleCatalog.builtinsByID["compact"]!,
                id: "my-dense", warnings: &warnings)
            check("styleMerge: 越界值被钳制（inset 99→40，行距 0.3→0.8）",
                  merged.contentInsetX == 40 && merged.lineHeightMultiple == 0.8)
            check("styleMerge: 合法值照用、布尔覆盖 parent", merged.barHeight == 40 && merged.showHint)
            check("styleMerge: 未给字段继承 parent（握把仍显）", merged.showResizeGrip)
            check("styleMerge: 越界告警两条", warnings.count == 2)
            check("styleMerge: id/baseID 落地", merged.id == "my-dense" && merged.baseID == "compact"
                  && merged.isBuiltin == false)

            // 空文档 = parent 原样（只换身份）：逐字段相等，且零告警
            var emptyWarnings: [String] = []
            let clone = InputBubbleStyleResolver.merge(
                document: BubbleStyleDocument(), parent: standard, id: "clone", warnings: &emptyWarnings)
            check("styleMerge: 空文档全字段继承 parent",
                  clone.contentInsetX == standard.contentInsetX
                  && clone.contentTopGap == standard.contentTopGap
                  && clone.barHeight == standard.barHeight
                  && clone.barInsetX == standard.barInsetX
                  && clone.controlGap == standard.controlGap
                  && clone.showHint == standard.showHint
                  && clone.showHistoryButton == standard.showHistoryButton
                  && clone.showResizeGrip == standard.showResizeGrip
                  && clone.textInsetX == standard.textInsetX
                  && clone.textInsetY == standard.textInsetY
                  && clone.lineFragmentPadding == standard.lineFragmentPadding
                  && clone.lineHeightMultiple == standard.lineHeightMultiple
                  && clone.borderWidth == standard.borderWidth
                  && clone.hasShadow == standard.hasShadow)
            check("styleMerge: 空文档零告警且身份改写", emptyWarnings.isEmpty
                  && clone.id == "clone" && clone.baseID == "standard"
                  && clone.summary == standard.summary && !clone.isBuiltin)
        }

        // ===== C. 内置样式差异契约（紧凑/宽松/极简的真实差异） =====
        do {
            check("styleBuiltin: 紧凑 < 标准（留白/底栏都小）",
                  compact.contentInsetX < standard.contentInsetX && compact.barHeight < standard.barHeight)
            check("styleBuiltin: 紧凑关提示、极简关历史钮与握把",
                  !compact.showHint && !minimal.showHistoryButton && !minimal.showResizeGrip)
            check("styleBuiltin: 宽松行距 > 1、留白 > 标准",
                  relaxed.lineHeightMultiple > 1.0 && relaxed.contentInsetX > standard.contentInsetX)
            check("styleBuiltin: 极简无描边无阴影", minimal.borderWidth == 0 && !minimal.hasShadow)
            check("styleBuiltin: 六套 id 齐备且唯一",
                  InputBubbleStyleCatalog.knownStyleIDs == ["standard", "compact", "relaxed", "minimal", "wide", "dense"])
            // 越界契约自健：内置样式自身全部落在合法域
            var outOfRange = false
            for builtin in InputBubbleStyleCatalog.builtins {
                if !InputBubbleStyleSpec.contentInsetXClamp.contains(builtin.contentInsetX)
                    || !InputBubbleStyleSpec.barHeightClamp.contains(builtin.barHeight)
                    || !InputBubbleStyleSpec.lineHeightMultipleClamp.contains(builtin.lineHeightMultiple)
                    || !InputBubbleStyleSpec.borderWidthClamp.contains(builtin.borderWidth) {
                    outOfRange = true
                }
            }
            check("styleBuiltin: 全部内置值在合法域内", !outOfRange)
        }

        // ===== D. 布局：contentFrames 随样式变化（尺寸不变量仍守住） =====
        do {
            let size = CGSize(width: 480, height: 150)
            let std = InputBubbleLayout.contentFrames(for: size, style: standard)
            let legacy = InputBubbleLayout.contentFrames(for: size)
            check("styleLayout: 无参入口 = standard 样式（逐字段一致）", std == legacy)
            // 与 B175 硬编码契约逐项对齐（防回归）
            check("styleLayout: standard 数值 = 旧硬编码（scroll x=12 y=26 w=456 h=110）",
                  std.scroll == CGRect(x: 12, y: 26, width: 456, height: 110))
            check("styleLayout: standard 历史钮贴左 (x=10)", std.history.origin.x == 10)
            // 320×100 最小档逐像素（与 coordGeom 域同值，防两处漂移）
            let tiny = InputBubbleLayout.contentFrames(
                for: CGSize(width: 320, height: 100), style: standard)
            check("styleLayout: 最小档提示宽 185 / 滚动区 (12,26,296,60) / 关闭钮 (299,79)",
                  tiny.hint.width == 185
                  && tiny.scroll == CGRect(x: 12, y: 26, width: 296, height: 60)
                  && tiny.close == CGRect(x: 299, y: 79, width: 16, height: 16))
            check("styleLayout: standard 握把在 (w-20, 7)", std.grip.origin == CGPoint(x: 460, y: 7))
            let compactFrames = InputBubbleLayout.contentFrames(for: size, style: compact)
            check("styleLayout: 紧凑 scroll 起于更小的 barHeight 且更宽",
                  compactFrames.scroll.origin.y == compact.barHeight
                  && compactFrames.scroll.width > std.scroll.width)
            check("styleLayout: 紧凑关闭提示 → 提示区仍保留零宽（不越界）",
                  compactFrames.hint.maxX <= compactFrames.button.minX)
            let minimalFrames = InputBubbleLayout.contentFrames(for: size, style: minimal)
            check("styleLayout: 极简关历史钮 → 历史区零宽", minimalFrames.history.width == 0)
            check("styleLayout: 极简提示让位到最左", minimalFrames.hint.origin.x == minimal.barInsetX)
            // 极小尺寸不产负高度（样式任意组合都守）
            var negative = false
            for w in stride(from: 320, through: 720, by: 40) {
                for h in stride(from: 100, through: 300, by: 20) {
                    for style in InputBubbleStyleCatalog.builtins {
                        let f = InputBubbleLayout.contentFrames(
                            for: CGSize(width: CGFloat(w), height: CGFloat(h)), style: style)
                        if f.scroll.height <= 0 || f.scroll.width <= 0 || f.hint.width < 0 {
                            negative = true
                        }
                    }
                }
            }
            check("styleLayout: 全尺寸×全样式扫描无负/零高度", !negative)
        }

        // ===== E. 偏好 styleID：读写 / 归一 / 广播 =====
        do {
            let defaults = UserDefaults.standard
            let savedStyle = defaults.object(forKey: "inputBubbleStyle")
            defer {
                if let savedStyle { defaults.set(savedStyle, forKey: "inputBubbleStyle") }
                else { defaults.removeObject(forKey: "inputBubbleStyle") }
            }
            defaults.removeObject(forKey: "inputBubbleStyle")
            check("stylePref: 未设置回落 standard", InputBubblePreferences.styleID == "standard")

            final class StyleProbe: NSObject {
                var count = 0
                @objc func hit(_ note: Notification) { count += 1 }
            }
            let probe = StyleProbe()
            NotificationCenter.default.addObserver(
                probe, selector: #selector(StyleProbe.hit(_:)),
                name: InputBubblePreferences.styleDidChangeNotification, object: nil)
            defer { NotificationCenter.default.removeObserver(probe) }

            InputBubblePreferences.styleID = "compact"
            InputBubblePreferences.styleID = "compact"
            check("stylePref: 写读回环且同值不广播",
                  InputBubblePreferences.styleID == "compact" && probe.count == 1)
            InputBubblePreferences.styleID = "   "
            check("stylePref: 空白归一 standard 且广播",
                  InputBubblePreferences.styleID == "standard" && probe.count == 2)
        }

        // ===== F. 用户样式文件解析（纯函数，不碰文件系统） =====
        do {
            let json = """
            {"styles":[
              {"id":"a","parent":"compact","barHeight":20},
              {"id":"b","parent":"a","showHint":false},
              {"id":"c","parent":"nonexistent","contentInsetX":999},
              {"id":"d","parent":"d"}
            ]}
            """
            let result = InputBubbleStyleCatalog.parseUserStyles(data: Data(json.utf8))
            // d 自环：告警后 parent 回落 standard 仍产出结果（与主题口径一致：不弃整条）
            check("styleParse: 四条样式全部解析成功（含自环兜底）", result.styles.count == 4
                  && result.styles["d"]?.baseID == "standard")
            check("styleParse: parent 链 a→b 继承生效",
                  result.styles["b"]?.baseID == "a"
                  && result.styles["b"]?.barHeight == 20
                  && result.styles["b"]?.showHint == false)
            check("styleParse: 缺失 parent 回落 standard 并钳制",
                  result.styles["c"]?.baseID == "standard"
                  && result.styles["c"]?.contentInsetX == 40)
            check("styleParse: 缺失 parent / 自环各有告警",
                  result.warnings.contains { $0.contains("nonexistent") }
                  && result.warnings.contains { $0.contains("成环") })
            // 形态：数组 / 单对象 / 坏 JSON
            let arrayForm = InputBubbleStyleCatalog.parseUserStyles(
                data: Data(#"[{"id":"solo","parent":"relaxed"}]"#.utf8))
            check("styleParse: 顶层数组形态", arrayForm.styles["solo"]?.baseID == "relaxed")
            let singleForm = InputBubbleStyleCatalog.parseUserStyles(
                data: Data(#"{"id":"one","barHeight":30}"#.utf8))
            check("styleParse: 单对象形态", singleForm.styles["one"]?.barHeight == 30)
            let badForm = InputBubbleStyleCatalog.parseUserStyles(data: Data("not json".utf8))
            check("styleParse: 坏 JSON → 空集 + 告警",
                  badForm.styles.isEmpty && badForm.warnings.count == 1)
            // 重复 id 后一条胜、缺 id 跳过
            let dup = InputBubbleStyleCatalog.parseUserStyles(data: Data("""
            [{"id":"dup","barHeight":20},{"id":"dup","barHeight":32},{"barHeight":25}]
            """.utf8))
            check("styleParse: 重复 id 后一条胜、缺 id 跳过并告警",
                  dup.styles.count == 1 && dup.styles["dup"]?.barHeight == 32
                  && dup.warnings.contains { $0.contains("重复") }
                  && dup.warnings.contains { $0.contains("缺少 id") })
            // T3 未覆盖行补齐（2026-12-25）：顶层非数组/对象/坏条目/IO 读路径。
            // （顶层标量如 "42" 在 JSONSerialization 默认选项下解析失败 → 走
            // 「不是合法 JSON」告警；真正的「顶层必须是数组或对象」要对象/数组
            // 形态解码失败才命中，如 {"id":42} 字段类型错。）
            let (scalarStyles, scalarWarnings) = InputBubbleStyleCatalog.parseUserStyles(data: Data("42".utf8))
            check("styleParse: 顶层标量 → 空集 + 告警",
                  scalarStyles.isEmpty && !scalarWarnings.isEmpty)
            let (badObjStyles, badObjWarnings) = InputBubbleStyleCatalog.parseUserStyles(
                data: Data(#"{"id":42}"#.utf8))
            check("styleParse: 顶层对象解码失败 → 空集 + 顶层类型告警",
                  badObjStyles.isEmpty && badObjWarnings.contains { $0.contains("顶层必须是数组或对象") })
            let badEntry = InputBubbleStyleCatalog.parseUserStyles(
                data: Data(#"[{"id":"ok","barHeight":22}, 7]"#.utf8))
            check("styleParse: 坏条目跳过保留好条目并告警",
                  badEntry.styles["ok"]?.barHeight == 22
                  && badEntry.warnings.contains { $0.contains("无法解析的条目") })
            // 解析中断：pending 剩余（成环的环内成员全部解析失败后进入中断告警）
            let cycleOnly = InputBubbleStyleCatalog.parseUserStyles(data: Data("""
            [{"id":"x","parent":"y"},{"id":"y","parent":"x"}]
            """.utf8))
            check("styleParse: 环内成员告警（成环/中断）",
                  cycleOnly.warnings.contains { $0.contains("成环") || $0.contains("解析中断") })

            // IO 读路径：reloadUserStyles(home:) 从文件读并写缓存 + userStyles/userStyleWarnings
            let isoHome = NSTemporaryDirectory() + "vf-style-io-\(UUID().uuidString)"
            try? FileManager.default.createDirectory(atPath: isoHome + "/.vibefocus", withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(atPath: isoHome) }
            try? "{\"styles\":[{\"id\":\"io-style\",\"parent\":\"standard\",\"barHeight\":30}]}"
                .write(toFile: isoHome + "/.vibefocus/bubble-styles.json", atomically: true, encoding: .utf8)
            let savedHomeOverride = InputBubbleStyleFiles.homeOverride
            defer {
                InputBubbleStyleFiles.homeOverride = savedHomeOverride
                _ = InputBubbleStyleCatalog.reloadUserStyles(
                    home: NSTemporaryDirectory() + "vf-style-io-clean-\(UUID().uuidString)")
            }
            let ioWarnings = InputBubbleStyleCatalog.reloadUserStyles(home: isoHome)
            check("styleIO: reloadUserStyles 读入文件并更新缓存",
                  ioWarnings.isEmpty
                  && InputBubbleStyleCatalog.userStyles["io-style"]?.barHeight == 30
                  && InputBubbleStyleCatalog.userStyleWarnings.isEmpty)
            check("styleIO: 文件存在时落盘示例模板",
                  FileManager.default.fileExists(atPath: isoHome + "/.vibefocus/bubble-styles.example.json"))
        }

        // ===== G. 生效样式查询 =====
        do {
            check("styleActive: 未知 id 回落 standard",
                  InputBubbleStyleCatalog.activeStyle(id: "no-such-style").id == "standard")
            check("styleActive: 内置 id 命中",
                  InputBubbleStyleCatalog.activeStyle(id: "relaxed").id == "relaxed")
            check("styleActive: 显式传入优先于偏好",
                  InputBubbleStyleCatalog.activeStyle(id: "minimal").showHistoryButton == false)
        }

        // ===== H. 卡片视图：样式热切换 =====
        do {
            let card = BubbleCardView(frame: NSRect(x: 0, y: 0, width: 480, height: 150))
            card.hintLabel = NSTextField(labelWithString: "hint")
            card.historyButton = BubbleHistoryButton(frame: .zero)
            card.resizeHandle = BubbleResizeHandleView(frame: .zero)
            card.addSubview(card.hintLabel!)
            card.addSubview(card.historyButton!)
            card.addSubview(card.resizeHandle!)
            card.applyStyle(minimal)
            check("styleView: 极简 → 提示/历史/握把全隐",
                  card.hintLabel?.isHidden == true && card.historyButton?.isHidden == true
                  && card.resizeHandle?.isHidden == true)
            card.applyStyle(standard)
            check("styleView: 切回标准 → 三件恢复可见",
                  card.hintLabel?.isHidden == false && card.historyButton?.isHidden == false
                  && card.resizeHandle?.isHidden == false)
            card.applyStyle(compact)
            check("styleView: 紧凑 → 提示隐、历史/握把显",
                  card.hintLabel?.isHidden == true && card.historyButton?.isHidden == false
                  && card.resizeHandle?.isHidden == false)
            card.applyStyle(standard)
            // 样式参与 applyLayout：给卡挂一个假滚动视图，切紧凑后再布局，scroll 应被重摆到新底栏高度
            let fakeScroll = NSScrollView(frame: .zero)
            fakeScroll.documentView = NSTextView(frame: NSRect(x: 0, y: 0, width: 200, height: 80))
            card.scrollView = fakeScroll
            card.addSubview(fakeScroll)
            card.applyStyle(compact)
            card.applyLayout(size: NSSize(width: 480, height: 150))
            check("styleView: applyLayout 取样式重摆滚动区（紧凑 y = barHeight）",
                  fakeScroll.frame.origin.y == compact.barHeight
                  && fakeScroll.frame.width == 480 - compact.contentInsetX * 2)
            card.applyStyle(standard)
            card.applyLayout(size: NSSize(width: 480, height: 150))
            check("styleView: 切回标准滚动区回 y=26 宽=456",
                  fakeScroll.frame.origin.y == 26 && fakeScroll.frame.width == 456)
        }

        // ===== I. 文本度量（文本内边距/行首缩进/行距） =====
        do {
            let tv = MarkdownBubbleTextView(frame: NSRect(x: 0, y: 0, width: 300, height: 80))
            let style = InputBubbleStyleCatalog.builtinsByID["relaxed"]!
            tv.textContainerInset = NSSize(width: style.textInsetX, height: style.textInsetY)
            tv.textContainer?.lineFragmentPadding = style.lineFragmentPadding
            check("styleText: 文本内边距取样式（宽松 6/6）",
                  tv.textContainerInset == NSSize(width: 6, height: 6))
            check("styleText: 行首缩进取样式（宽松 5→6）",
                  tv.textContainer?.lineFragmentPadding == 6)
            // 渲染后段落样式注入（行距 1.2 落到渲染属性上）：显式把偏好设为 relaxed，
            // 让视图内部现查的生效样式与本地 style 一致（不依赖环境里的旧偏好）
            defer {
                let saved = UserDefaults.standard.object(forKey: "inputBubbleStyle")
                if let saved { UserDefaults.standard.set(saved, forKey: "inputBubbleStyle") }
                else { UserDefaults.standard.removeObject(forKey: "inputBubbleStyle") }
                InputBubblePreferences.styleID = (saved as? String) ?? "standard"
            }
            InputBubblePreferences.styleID = "relaxed"
            tv.string = "第一行\n第二行"
            tv.applyLiveRender()
            let para = tv.textStorage?.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle
            check("styleText: Markdown 渲染注入行距段落样式",
                  abs((para?.lineHeightMultiple ?? 0) - 1.2) < 1e-6)
            // 标准样式行距 1.0 不额外注入（旧行为零漂移）
            let plain = MarkdownBubbleTextView(frame: NSRect(x: 0, y: 0, width: 300, height: 80))
            let savedStylePref = UserDefaults.standard.object(forKey: "inputBubbleStyle")
            UserDefaults.standard.removeObject(forKey: "inputBubbleStyle")
            defer {
                if let savedStylePref { UserDefaults.standard.set(savedStylePref, forKey: "inputBubbleStyle") }
                else { UserDefaults.standard.removeObject(forKey: "inputBubbleStyle") }
            }
            plain.string = "正文"
            plain.applyLiveRender()
            let plainPara = plain.textStorage?.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle
            check("styleText: standard 不注入行距样式（nil 或 1.0）",
                  plainPara == nil || abs(plainPara!.lineHeightMultiple - 1.0) < 1e-6)
        }

        // ===== J. Agent 通道：settings 白名单 / CLI / 读取面 =====
        do {
            let savedPref = InputBubblePreferences.styleID
            defer { InputBubblePreferences.styleID = savedPref }
            check("styleAgent: 白名单含 bubble.style",
                  AgentSettingsCatalog.writable["bubble.style"] != nil)
            check("styleAgent: 目录样值 compact 可 apply 且读回",
                  AgentSettingsCatalog.apply(key: "bubble.style", raw: "compact") == nil
                  && InputBubblePreferences.styleID == "compact")
            check("styleAgent: 未知样式 id 拒绝",
                  AgentSettingsCatalog.apply(key: "bubble.style", raw: "no-such-style")
                  == "settings_value_invalid")
            // T2 回归锁（2026-12-25）：Agent 先写 bubble-styles.json 再设 bubble.style
            // 的常见时序，写前必须 reload 目录缓存——此前只 parse 不 reload，
            // activeStyle() 命中不到新样式（回退 standard）。
            // 用隔离 home 的临时文件 + 事后清理缓存，不读真实 ~/.vibefocus。
            let isolatedStyleHome = NSTemporaryDirectory() + "vf-style-agent-\(UUID().uuidString)"
            try? FileManager.default.createDirectory(
                atPath: isolatedStyleHome + "/.vibefocus", withIntermediateDirectories: true)
            let customStyleJSON = #"{"styles":[{"id":"ai-made-style","parent":"compact","barHeight":28}]}"#
            try? customStyleJSON.write(
                toFile: isolatedStyleHome + "/.vibefocus/bubble-styles.json",
                atomically: true, encoding: .utf8)
            let savedStyleHome = InputBubbleStyleFiles.homeOverride
            defer {
                InputBubbleStyleFiles.homeOverride = savedStyleHome
                InputBubblePreferences.styleID = "standard"
                // 清掉自定义样式缓存，防止泄漏到后续域
                _ = InputBubbleStyleCatalog.reloadUserStyles(
                    home: NSTemporaryDirectory() + "vf-style-clean-\(UUID().uuidString)")
            }
            // 不手动 reload：走 AgentSettingsCatalog.apply 内置的「写前重读」
            // 生产路径（homeOverride 把它指向隔离目录，零真实 ~/.vibefocus 触碰）。
            InputBubbleStyleFiles.homeOverride = isolatedStyleHome
            _ = InputBubbleStyleCatalog.reloadUserStyles(home: NSTemporaryDirectory() + "vf-style-empty-\(UUID().uuidString)")
            check("styleAgent: 缓存为空时 apply bubble.style 会自动重读并命中自定义样式",
                  AgentSettingsCatalog.apply(key: "bubble.style", raw: "ai-made-style") == nil
                  && InputBubblePreferences.styleID == "ai-made-style"
                  && InputBubbleStyleCatalog.activeStyle().barHeight == 28)
            try? FileManager.default.removeItem(atPath: isolatedStyleHome)
            InputBubblePreferences.styleID = "standard"
            check("styleCLI: bubble style list 解析",
                  AgentCLIRouter.parse(["bubble", "style", "list"]) == .command(.bubbleStyleList))
            check("styleCLI: bubble style set --id 解析",
                  AgentCLIRouter.parse(["bubble", "style", "set", "--id", "compact"])
                  == .command(.bubbleStyleSet(id: "compact")))
            if case .invalid = AgentCLIRouter.parse(["bubble", "style", "set"]) {
                check("styleCLI: 缺 --id 报用法", true)
            } else { check("styleCLI: 缺 --id 报用法", false) }
            check("styleCLI: list 为本地直读",
                  AgentCLICommand.bubbleStyleList.apiEndpoint == nil)
            check("styleCLI: list --remote 解析且映射 GET /api/v1/bubble/styles",
                  AgentCLIRouter.parse(["bubble", "style", "list", "--remote"]) == .command(.remoteBubbleStyleList)
                      && AgentCLICommand.remoteBubbleStyleList.apiEndpoint
                          == AgentApiEndpoint.match(method: "GET", path: "/api/v1/bubble/styles"))
            check("styleCLI: --remote validate/export/create 映射对应 bubble/style 端点",
                  AgentCLIRouter.parse(["bubble", "style", "validate", "--remote", "--stdin"])
                      == .command(.remoteBubbleStyleValidate(file: nil, stdin: true))
                  && AgentCLICommand.remoteBubbleStyleValidate(file: nil, stdin: true).apiEndpoint
                      == AgentApiEndpoint.match(method: "POST", path: "/api/v1/bubble/style/validate")
                  && AgentCLICommand.remoteBubbleStyleExport(id: "compact", file: nil, stdin: false).apiEndpoint
                      == AgentApiEndpoint.match(method: "POST", path: "/api/v1/bubble/style/export")
                  && AgentCLICommand.remoteBubbleStyleCreate(id: "x", name: nil, from: "compact", sets: ["barHeight=24"],
                                                             file: nil, stdin: false).apiEndpoint
                      == AgentApiEndpoint.match(method: "POST", path: "/api/v1/bubble/style/create"))
            check("styleCLI: set 转发 POST /settings 且 body key=bubble.style",
                  AgentCLICommand.bubbleStyleSet(id: "x").apiEndpoint
                      == AgentApiEndpoint.match(method: "POST", path: "/api/v1/settings")
                  && (AgentCLICommand.bubbleStyleSet(id: "x").apiBody["key"] as? String) == "bubble.style"
                  && (AgentCLICommand.bubbleStyleSet(id: "x").apiBody["value"] as? String) == "x")
            // 读全量是分域结构：样式字段在 data["bubble"] 下（与主题同节）
            let bubbleData = AgentSettingsCatalog.readAll()["bubble"] as? [String: Any]
            let readStyle = bubbleData?["style"] as? String
            let readStyles = bubbleData?["availableStyles"] as? [[String: Any]]
            let readThemes = bubbleData?["availableThemes"] as? [[String: Any]]
            check("styleAgent: 读全量 bubble 段含 style/availableStyles",
                  readStyle == InputBubblePreferences.styleID
                  && (readStyles?.count ?? 0) >= 4
                  && (readThemes?.count ?? 0) >= 6)
            // SKILL 正文含版式定制说明
            let skill = AgentOnboarding.generateSKILLMarkdown(port: 1, token: "t")
            check("styleAgent: SKILL 文含 bubble-styles.json 与 style set",
                  skill.contains("bubble-styles.json") && skill.contains("bubble style set --id")
                  && skill.contains("lineHeightMultiple"))
        }

        // ===== K1. 粗斜体变体契约（B385：derive 优先，正文字体也能加粗） =====
        // 注：MDVIEW/LISTMD 两条客户端红断言正是「正文字体加粗后拿不到 .bold」——
        // 这里锁纯函数契约（与视图域独立），视图行为仍由 mdView/listMd 断言复验。
        do {
            let base = InputBubbleThemeCatalog.builtinsByID["cream"]!.font(role: .body)
            let bold = MarkdownLiveRenderPlan.boldFont(of: base)
            let italic = MarkdownLiveRenderPlan.italicFont(of: base)
            check("styleFont: 正文字体加粗后带 bold 符号特征",
                  bold.fontDescriptor.symbolicTraits.contains(.bold))
            check("styleFont: 正文字体倾斜后带 italic 符号特征",
                  italic.fontDescriptor.symbolicTraits.contains(.italic))
            check("styleFont: 加粗不改字号", bold.pointSize == base.pointSize)
            // 终值兜底契约：任意输入（含 weight API 系统字体/命名字体）都拿得到带
            // bold 的字形——macOS 26 上 .AppleSystemUIFont* 的 traits 恒不含 bold，
            // 实现按字体类别分流（系统 UI 字体 → boldSystemFont）
            var alwaysBold = true
            for size in [8, 11, 13, 20, 32] as [CGFloat] {
                for weight in [NSFont.Weight.regular, .medium, .semibold] {
                    let probe = NSFont.systemFont(ofSize: size, weight: weight)
                    if !MarkdownLiveRenderPlan.boldFont(of: probe)
                        .fontDescriptor.symbolicTraits.contains(.bold) {
                        alwaysBold = false
                    }
                }
            }
            check("styleFont: 各字号×字重加粗都带 bold 特征（分流兜底）", alwaysBold)
            // 命名字体族同样成立（terminal=Menlo）
            let named = InputBubbleThemeCatalog.builtinsByID["terminal"]!.font(role: .body)
            check("styleFont: Menlo 正文加粗带 bold 特征",
                  MarkdownLiveRenderPlan.boldFont(of: named)
                      .fontDescriptor.symbolicTraits.contains(.bold))
        }

        // ===== K2. 控制器开面板期间热重排 =====
        do {
            let controller = InputBubbleController.shared
            let savedStyle = InputBubblePreferences.styleID
            defer {
                InputBubblePreferences.styleID = savedStyle
                // 还原后如仍开面板，热刷一次让指纹与现场一致
                controller.applyStyleToOpenPanel()
            }
            // 强制重建：清指纹，避免复用前序域遗留的面板（快照样式可能来自旧偏好）
            controller.panelBuiltFor = nil
            let (panel, textView) = controller.builtPanel()
            // 测试环境无真窗口；phase 不是 open 时热重排直接返回（零动作契约）
            controller.applyStyleToOpenPanel()
            check("styleLive: 未开面板热刷零动作（不崩）", true)
            // 面板已建：卡片快照样式与当前生效一致
            let card = panel.contentView as? BubbleCardView
            check("styleLive: 建面板时卡片快照样式 = 生效样式",
                  card?.styleSpec?.id == InputBubbleStyleCatalog.activeStyle().id)
            // 直接走卡片热刷（等价于 phase=open 时的控制器路径）
            card?.applyStyle(compact)
            check("styleLive: 卡片热刷紧凑 → 提示隐藏", card?.hintLabel?.isHidden == true)
            card?.applyStyle(standard)
            check("styleLive: 卡片切回标准 → 提示恢复", card?.hintLabel?.isHidden == false)
            // 文本度量随样式
            textView.textContainerInset = NSSize(width: relaxed.textInsetX, height: relaxed.textInsetY)
            check("styleLive: 文本内边距可随样式写入",
                  textView.textContainerInset == NSSize(width: 6, height: 6))
            // 真正走控制器热重排路径：phase=open + 切偏好 → 卡片刻度/文本度量/指纹同步
            let savedPhase = controller.phase
            controller.phase = .open
            InputBubblePreferences.styleID = "compact"
            controller.applyStyleToOpenPanel()
            check("styleLive: 控制器热重排 → 卡片切到紧凑（提示隐藏）",
                  card?.hintLabel?.isHidden == true
                  && card?.styleSpec?.id == "compact")
            check("styleLive: 控制器热重排 → 文本内边距同步紧凑（3/3）",
                  textView.textContainerInset == NSSize(width: 3, height: 3)
                  && textView.textContainer?.lineFragmentPadding == 3)
            check("styleLive: 控制器热重排 → 面板指纹记下紧凑",
                  controller.panelBuiltFor?.styleID == "compact")
            InputBubblePreferences.styleID = "standard"
            controller.applyStyleToOpenPanel()
            check("styleLive: 切回标准 → 指纹回 standard 且度量复原",
                  controller.panelBuiltFor?.styleID == "standard"
                  && textView.textContainerInset == NSSize(width: 5, height: 5))
            // T2 回归锁（2026-12-25）：relaxed → standard 热切回时 defaultParagraphStyle
            // 必须清回 nil（此前 lineHeightOverride 返回 nil 就不再写回，1.2 行距残留）。
            InputBubblePreferences.styleID = "relaxed"
            controller.applyStyleToOpenPanel()
            let relaxedPara = textView.defaultParagraphStyle
            check("styleLive: 热切 relaxed 写入 1.2 行距",
                  abs((relaxedPara?.lineHeightMultiple ?? 0) - 1.2) < 1e-6)
            InputBubblePreferences.styleID = "standard"
            controller.applyStyleToOpenPanel()
            let resetPara = textView.defaultParagraphStyle
            check("styleLive: 切回 standard 清掉行距覆盖（不残留 1.2）",
                  resetPara == nil || abs(resetPara!.lineHeightMultiple - 1.0) < 1e-6)
            controller.phase = savedPhase
            // 释放共享控制器状态，不污染其他域（B178/B195 家法）
            panel.orderOut(nil)
            controller.panel = nil
            controller.textView = nil
            controller.panelBuiltFor = nil
        }

        // ===== K3. 设置页版式预览行：真实 SwiftUI 视图求值（主题×样式组合） =====
        do {
            let view = SettingsView()
            let saved = InputBubblePreferences.styleID
            defer { InputBubblePreferences.styleID = saved }
            for id in InputBubbleStyleCatalog.knownStyleIDs {
                InputBubblePreferences.styleID = id
                let renderer = ImageRenderer(content: view.inputBubbleSection)
                check("stylePreview: 版式 \(id) 设置区渲染出图", renderer.nsImage != nil)
            }
        }

        // ===== K. 示例模板自检（Agent 照着写不会被降级） =====
        do {
            let example = InputBubbleStyleCatalog.exampleJSON()
            check("styleExample: 模板可被 JSON 解析",
                  (try? JSONSerialization.jsonObject(with: Data(example.utf8))) != nil)
            let (themes, warnings) = InputBubbleStyleCatalog.parseUserStyles(data: Data(example.utf8))
            check("styleExample: 模板含两套示例样式", themes.count == 2)
            check("styleExample: 模板自身零告警", warnings.isEmpty)
            check("styleExample: 模板 dense-hint 继承 compact 且开提示",
                  themes["dense-hint"]?.baseID == "compact" && themes["dense-hint"]?.showHint == true)
            check("styleExample: 模板 wide-relaxed 行距 1.3",
                  abs((themes["wide-relaxed"]?.lineHeightMultiple ?? 0) - 1.3) < 1e-9)
            check("styleExample: _readme 条目齐备", example.contains("_readme")
                  && example.contains("lineHeightMultiple"))
        }

        // ===== T1（第四十九轮）纯逻辑层抽离后的新断言 =====
        do {
            let std = InputBubbleStyleSpec.standard
            check("stylePure: needsLineHeightOverride 纯值判定",
                  !std.needsLineHeightOverride
                  && !InputBubbleStyleSpec(
                      id: "x", name: "X", summary: "s", baseID: "x", isBuiltin: false,
                      lineHeightMultiple: 1.0 + 5e-7).needsLineHeightOverride
                  && InputBubbleStyleSpec(
                      id: "x", name: "X", summary: "s", baseID: "x", isBuiltin: false,
                      lineHeightMultiple: 1.2).needsLineHeightOverride)
            check("stylePure: paragraphStyle 1.0 不建对象 / 1.2 带倍率",
                  std.paragraphStyle() == nil
                  && abs((InputBubbleStyleSpec(
                      id: "x", name: "X", summary: "s", baseID: "x", isBuiltin: false,
                      lineHeightMultiple: 1.2).paragraphStyle()?.lineHeightMultiple ?? 0) - 1.2) < 1e-9)
            let relaxed = InputBubbleStyleCatalog.builtinsByID["relaxed"]!
            let base = NSParagraphStyle.default.mutableCopy() as! NSMutableParagraphStyle
            base.lineHeightMultiple = 1.5
            let merged = relaxed.lineHeightOverride(basedOn: base)
            check("stylePure: lineHeightOverride 叠到既有段落样式且不改入参",
                  abs((merged?.lineHeightMultiple ?? 0) - 1.2) < 1e-9
                  && abs(base.lineHeightMultiple - 1.5) < 1e-9)
            check("stylePure: lineHeightOverride 1.0 → nil（不注入）",
                  std.lineHeightOverride(basedOn: base) == nil
                  && relaxed.lineHeightOverride(basedOn: nil) != nil)
        }

        // ===== T2 全链路 token 化：standard 几何默认值锁死 + contentFrames 逐项 + 新字段解析/夹取 =====
        do {
            let std = InputBubbleStyleSpec.standard
            let builtinStd = InputBubbleStyleCatalog.builtinsByID["standard"]!
            // 1) standard 新几何默认值 = 旧硬编码（面板/行/底栏逐项）
            check("styleToken: standard 底栏几何默认值",
                  std.gripSide == 14 && std.gripTrailing == 6 && std.gripYOffset == 1
                  && std.buttonWidth == 58 && std.buttonHeight == 18 && std.buttonY == 5
                  && std.buttonGripGap == 6 && std.historyY == 6 && std.historyWidth == 30
                  && std.historyHeight == 14 && std.hintY == 8 && std.hintHeight == 14
                  && std.hintRightGap == 6 && std.scrollMinHeight == 14
                  && std.closeSide == 16 && std.closeMargin == 5)
            check("styleToken: standard 历史面板几何默认值",
                  std.panelWidth == 460 && std.panelHeightRatio == 1.15
                  && std.panelHeightMin == 300 && std.panelVerticalMargin == 40
                  && std.scrollX == 8 && std.scrollY == 30 && std.scrollBottomGap == 6
                  && std.headerHeight == 56 && std.headerTitleX == 14
                  && std.headerTitleWidth == 90 && std.headerTitleHeight == 18
                  && std.headerTitleYInset == 28 && std.toastX == 108
                  && std.toastYInset == 26 && std.toastWidthInset == 188 && std.toastHeight == 14
                  && std.closeTrailing == 32 && std.closeButtonWidth == 20
                  && std.clearTrailing == 96 && std.clearButtonWidth == 60
                  && std.headerButtonHeight == 18 && std.segmentedX == 14
                  && std.segmentedYInset == 54 && std.segmentedWidth == 130
                  && std.segmentedHeight == 22 && std.countX == 152
                  && std.countYInset == 50 && std.countWidth == 84 && std.countHeight == 14
                  && std.searchX == 242 && std.searchTrailing == 14 && std.searchHeight == 22)
            check("styleToken: standard 历史行几何默认值",
                  std.rowCollapsedHeight == 56 && std.rowExpandedExtraHeight == 230
                  && std.rowSpacing == 6 && std.rowX == 2 && std.rowYOffset == 3
                  && std.rowWidthInset == 4 && std.rowListPad == 4
                  && std.rowHeaderTopInset == 22 && std.rowLineHeight == 14
                  && std.badgeX == 10 && std.badgeYOffset == 1 && std.badgeHeight == 14
                  && std.draftBadgeWidth == 34 && std.submittedBadgeWidth == 46
                  && std.timeGap == 8 && std.timeWidth == 74 && std.timeHeight == 14
                  && std.deleteTrailing == 26 && std.smallButtonY == 0
                  && std.smallButtonSize == 16 && std.rowActionWidth == 32
                  && std.rowActionGap == 4 && std.titleGap == 6 && std.titleMargin == 12
                  && std.previewX == 10 && std.previewY == 8 && std.previewHeight == 15
                  && std.expandedX == 10 && std.expandedY == 28 && std.expandedBottomPad == 14
                  && std.textInsetWidth == 24 && std.panelOriginMargin == 8)
            check("styleToken: 六套内置样式全部新几何落在合法夹取域",
                  InputBubbleStyleCatalog.builtins.allSatisfy { s in
                      InputBubbleStyleSpec.panelWidthClamp.contains(s.panelWidth)
                      && InputBubbleStyleSpec.geometryClamp.contains(s.headerHeight)
                      && InputBubbleStyleSpec.rowCollapsedClamp.contains(s.rowCollapsedHeight)
                      && InputBubbleStyleSpec.rowExpandedClamp.contains(s.rowExpandedExtraHeight)
                      && InputBubbleStyleSpec.rowSpacingClamp.contains(s.rowSpacing)
                      && InputBubbleStyleSpec.gripSideClamp.contains(s.gripSide)
                      && InputBubbleStyleSpec.closeSideClamp.contains(s.closeSide)
                      && InputBubbleStyleSpec.buttonWidthClamp.contains(s.buttonWidth)
                  })
            let wideStyle = InputBubbleStyleCatalog.builtinsByID["wide"]!
            let denseStyle = InputBubbleStyleCatalog.builtinsByID["dense"]!
            check("styleBuiltin: wide 宽松宽屏（20px 留白/1.3 行距/32px 底栏/560px 面板）",
                  wideStyle.name == "宽松宽屏" && wideStyle.isBuiltin
                  && wideStyle.contentInsetX == 20 && wideStyle.contentTopGap == 20
                  && wideStyle.barHeight == 32 && wideStyle.barInsetX == 14 && wideStyle.controlGap == 8
                  && wideStyle.textInsetX == 7 && wideStyle.lineFragmentPadding == 7
                  && wideStyle.lineHeightMultiple == 1.3 && wideStyle.hasShadow
                  && wideStyle.panelWidth == 560 && wideStyle.panelHeightRatio == 1.25
                  && wideStyle.panelHeightMin == 360 && wideStyle.headerHeight == 64
                  && wideStyle.rowCollapsedHeight == 68 && wideStyle.rowExpandedExtraHeight == 260
                  && wideStyle.rowSpacing == 10 && wideStyle.showHint && wideStyle.showHistoryButton
                  && wideStyle.showResizeGrip)
            check("styleBuiltin: dense 紧凑密集（6px 留白/0.95 行距/20px 底栏/无提示）",
                  denseStyle.name == "紧凑密集" && denseStyle.isBuiltin
                  && denseStyle.contentInsetX == 6 && denseStyle.contentTopGap == 8
                  && denseStyle.barHeight == 20 && denseStyle.barInsetX == 6 && denseStyle.controlGap == 3
                  && denseStyle.textInsetX == 2 && denseStyle.lineFragmentPadding == 2
                  && denseStyle.lineHeightMultiple == 0.95 && !denseStyle.hasShadow
                  && denseStyle.panelWidth == 420 && denseStyle.panelHeightRatio == 1.1
                  && denseStyle.panelHeightMin == 260 && denseStyle.headerHeight == 48
                  && denseStyle.rowCollapsedHeight == 44 && denseStyle.rowExpandedExtraHeight == 200
                  && denseStyle.rowSpacing == 2 && !denseStyle.showHint && denseStyle.showHistoryButton
                  && denseStyle.showResizeGrip)
            check("styleBuiltin: wide 比 relaxed 更舒展；dense 比 compact 更紧凑",
                  wideStyle.contentInsetX > relaxed.contentInsetX
                  && wideStyle.lineHeightMultiple > relaxed.lineHeightMultiple
                  && wideStyle.barHeight > relaxed.barHeight
                  && wideStyle.panelWidth > relaxed.panelWidth
                  && denseStyle.contentInsetX < compact.contentInsetX
                  && denseStyle.lineHeightMultiple < compact.lineHeightMultiple
                  && denseStyle.barHeight < compact.barHeight
                  && denseStyle.panelWidth < compact.panelWidth)
            check("styleBuiltin: 紧凑/宽松已分化出各自面板与行几何（不再等于 standard）",
                  compact.panelWidth == 440 && compact.panelHeightRatio == 1.12
                  && compact.panelHeightMin == 280 && compact.headerHeight == 52
                  && compact.rowCollapsedHeight == 50 && compact.rowExpandedExtraHeight == 215
                  && compact.rowSpacing == 4 && compact.panelVerticalMargin == 34
                  && compact.searchX == 232 && compact.closeTrailing == 30 && compact.closeButtonWidth == 19
                  && compact.scrollY == 26 && compact.expandedY == 26 && compact.expandedBottomPad == 12
                  && compact.panelWidth != standard.panelWidth
                  && compact.panelHeightRatio != standard.panelHeightRatio
                  && compact.panelHeightMin != standard.panelHeightMin
                  && compact.headerHeight != standard.headerHeight
                  && compact.rowCollapsedHeight != standard.rowCollapsedHeight
                  && compact.rowExpandedExtraHeight != standard.rowExpandedExtraHeight
                  && compact.rowSpacing != standard.rowSpacing
                  && relaxed.panelWidth == 500 && relaxed.panelHeightRatio == 1.2
                  && relaxed.panelHeightMin == 330 && relaxed.headerHeight == 60
                  && relaxed.rowCollapsedHeight == 62 && relaxed.rowExpandedExtraHeight == 245
                  && relaxed.rowSpacing == 8 && relaxed.panelVerticalMargin == 40
                  && relaxed.searchX == 262 && relaxed.closeTrailing == 34 && relaxed.closeButtonWidth == 21
                  && relaxed.scrollY == 32 && relaxed.expandedY == 30 && relaxed.expandedBottomPad == 16
                  && relaxed.panelWidth != standard.panelWidth
                  && relaxed.panelHeightRatio != standard.panelHeightRatio
                  && relaxed.panelHeightMin != standard.panelHeightMin
                  && relaxed.headerHeight != standard.headerHeight
                  && relaxed.rowCollapsedHeight != standard.rowCollapsedHeight
                  && relaxed.rowExpandedExtraHeight != standard.rowExpandedExtraHeight
                  && relaxed.rowSpacing != standard.rowSpacing)
            check("styleBuiltin: 7 维链 dense < compact < standard < relaxed < wide 严格成立",
                  denseStyle.panelWidth < compact.panelWidth && compact.panelWidth < standard.panelWidth
                  && standard.panelWidth < relaxed.panelWidth && relaxed.panelWidth < wideStyle.panelWidth
                  && denseStyle.panelHeightRatio < compact.panelHeightRatio
                  && compact.panelHeightRatio < standard.panelHeightRatio
                  && standard.panelHeightRatio < relaxed.panelHeightRatio
                  && relaxed.panelHeightRatio < wideStyle.panelHeightRatio
                  && denseStyle.panelHeightMin < compact.panelHeightMin
                  && compact.panelHeightMin < standard.panelHeightMin
                  && standard.panelHeightMin < relaxed.panelHeightMin
                  && relaxed.panelHeightMin < wideStyle.panelHeightMin
                  && denseStyle.headerHeight < compact.headerHeight
                  && compact.headerHeight < standard.headerHeight
                  && standard.headerHeight < relaxed.headerHeight
                  && relaxed.headerHeight < wideStyle.headerHeight
                  && denseStyle.rowCollapsedHeight < compact.rowCollapsedHeight
                  && compact.rowCollapsedHeight < standard.rowCollapsedHeight
                  && standard.rowCollapsedHeight < relaxed.rowCollapsedHeight
                  && relaxed.rowCollapsedHeight < wideStyle.rowCollapsedHeight
                  && denseStyle.rowExpandedExtraHeight < compact.rowExpandedExtraHeight
                  && compact.rowExpandedExtraHeight < standard.rowExpandedExtraHeight
                  && standard.rowExpandedExtraHeight < relaxed.rowExpandedExtraHeight
                  && relaxed.rowExpandedExtraHeight < wideStyle.rowExpandedExtraHeight
                  && denseStyle.rowSpacing < compact.rowSpacing && compact.rowSpacing < standard.rowSpacing
                  && standard.rowSpacing < relaxed.rowSpacing && relaxed.rowSpacing < wideStyle.rowSpacing)
            check("styleBuiltin: 六套样式 header 控件不越界且全几何可解析（含 compact/relaxed）",
                  InputBubbleStyleCatalog.builtins.allSatisfy { s in
                      s.searchX + s.searchTrailing < s.panelWidth
                      && s.segmentedX + s.segmentedWidth <= s.searchX - 4
                      && s.countX + s.countWidth <= s.searchX
                      && s.closeTrailing >= s.closeButtonWidth
                      && s.clearTrailing >= s.clearButtonWidth
                      && s.segmentedYInset + s.segmentedHeight <= s.panelHeightMin
                      && s.countYInset + s.countHeight <= s.panelHeightMin
                      && s.scrollY + s.headerHeight + s.scrollBottomGap < s.panelHeightMin
                      && s.expandedBottomPad < s.rowExpandedExtraHeight
                      && s.expandedY < s.rowExpandedExtraHeight - s.expandedBottomPad
                      && InputBubbleStyleCatalog.activeStyle(id: s.id).id == s.id
                  })
            check("styleBuiltin: 新样式 contentFrames 在 320×100 至极端正无负宽（wide/dense）",
                  stride(from: 320, through: 720, by: 40).allSatisfy { w in
                      stride(from: 100, through: 300, by: 20).allSatisfy { h in
                          let size = CGSize(width: CGFloat(w), height: CGFloat(h))
                          return [wideStyle, denseStyle].allSatisfy { s in
                              let f = InputBubbleLayout.contentFrames(for: size, style: s)
                              return f.scroll.height > 0 && f.scroll.width > 0
                                  && f.hint.width >= 0 && f.button.width > 0 && f.grip.width > 0
                                  && f.history.width > 0 && f.close.width > 0
                          }
                      }
                  })
            check("styleBuiltin: 新样式 header 控件不越界且全几何可解析",
                  [wideStyle, denseStyle].allSatisfy { s in
                      s.searchX + s.searchTrailing < s.panelWidth
                      && s.segmentedX + s.segmentedWidth <= s.searchX - 4
                      && s.countX + s.countWidth <= s.searchX
                      && s.closeTrailing >= s.closeButtonWidth
                      && s.clearTrailing >= s.clearButtonWidth
                      && s.segmentedYInset + s.segmentedHeight <= s.panelHeightMin
                      && s.scrollY + s.headerHeight + s.scrollBottomGap < s.panelHeightMin
                      && InputBubbleStyleCatalog.activeStyle(id: s.id).id == s.id
                  })
            check("styleToken: rowHeight / rowHeaderY helper 默认值",
                  std.rowHeight(isExpanded: false) == 56 && std.rowHeight(isExpanded: true) == 286
                  && std.rowHeaderY(rowHeight: 56) == 34 && std.rowHeaderY(rowHeight: 286) == 264)
            // 2) contentFrames 逐像素锁定旧值（standard，480×150 与 320×100）
            let frames = InputBubbleLayout.contentFrames(
                for: CGSize(width: 480, height: 150), style: std)
            // barBottom = barHeight(26)+contentTopGap(14)=40; barTop=26
            // grip: (480-14-6, (40-14)/2+1, 14, 14) = (460, 14, 14, 14)
            check("styleToken: contentFrames grip 逐像素 (460,14,14,14)",
                  frames.grip == CGRect(x: 460, y: 14, width: 14, height: 14))
            // button: (460-6-58, 5, 58, 18) = (396, 5, 58, 18)
            check("styleToken: contentFrames button 逐像素 (396,5,58,18)",
                  frames.button == CGRect(x: 396, y: 5, width: 58, height: 18))
            // history: (10, 6, 30, 14)
            check("styleToken: contentFrames history 逐像素 (10,6,30,14)",
                  frames.history == CGRect(x: 10, y: 6, width: 30, height: 14))
            // hint: x=30+5=35, y=8, w=396-35-6=355, h=14
            check("styleToken: contentFrames hint 逐像素 (35,8,355,14)",
                  frames.hint == CGRect(x: 35, y: 8, width: 355, height: 14))
            // scroll: (12, 40, 456, 150-40-14=96)
            check("styleToken: contentFrames scroll 逐像素 (12,40,456,96)",
                  frames.scroll == CGRect(x: 12, y: 40, width: 456, height: 96))
            // close: (480-16-5, 150-16-5, 16, 16) = (459, 129, 16, 16)
            check("styleToken: contentFrames close 逐像素 (459,129,16,16)",
                  frames.close == CGRect(x: 459, y: 129, width: 16, height: 16))
            // 逐像素同旧硬编码 = 新字段组装等价
            check("styleToken: 内置 standard 与纯 .standard 帧逐字段相等",
                  frames == InputBubbleLayout.contentFrames(for: CGSize(width: 480, height: 150), style: builtinStd))
            // 3) 文档解析/夹取：新几何字段全量覆盖 + 越界夹取告警
            var sd = BubbleStyleDocument()
            sd.id = "tok-style"; sd.parent = "standard"
            sd.panelWidth = 480; sd.panelOriginMargin = 10; sd.gripSide = 16
            sd.rowCollapsedHeight = 60; sd.rowExpandedExtraHeight = 200; sd.rowSpacing = 8
            sd.headerHeight = 60; sd.closeMargin = 6; sd.buttonWidth = 60
            var wm: [String] = []
            let ms = InputBubbleStyleResolver.merge(
                document: sd, parent: builtinStd, id: "tok-style", warnings: &wm)
            check("styleToken: 新几何 merge 覆盖零告警",
                  wm.isEmpty && ms.panelWidth == 480 && ms.panelOriginMargin == 10
                  && ms.gripSide == 16 && ms.rowCollapsedHeight == 60
                  && ms.rowExpandedExtraHeight == 200 && ms.rowSpacing == 8
                  && ms.headerHeight == 60 && ms.closeMargin == 6 && ms.buttonWidth == 60
                  && ms.rowHeight(isExpanded: true) == 260)
            var bad = BubbleStyleDocument()
            bad.panelWidth = 100; bad.panelHeightRatio = 9; bad.rowSpacing = 99
            bad.gripSide = 1; bad.closeSide = 99; bad.buttonWidth = 1
            bad.textInsetWidth = 999; bad.panelOriginMargin = 999; bad.rowCollapsedHeight = 1
            var wb: [String] = []
            let mb = InputBubbleStyleResolver.merge(
                document: bad, parent: builtinStd, id: "tok-bad", warnings: &wb)
            check("styleToken: 新几何夹取落点",
                  mb.panelWidth == 240 && mb.panelHeightRatio == 2.0 && mb.rowSpacing == 20
                  && mb.gripSide == 6 && mb.closeSide == 40 && mb.buttonWidth == 24
                  && mb.textInsetWidth == 80 && mb.panelOriginMargin == 40
                  && mb.rowCollapsedHeight == 24)
            check("styleToken: 新几何夹取告警逐条存在",
                  wb == ["gripSide 1.0 越界，夹到 6.0",
                         "buttonWidth 1.0 越界，夹到 24.0",
                         "closeSide 99.0 越界，夹到 40.0",
                         "panelWidth 100.0 越界，夹到 240.0",
                         "panelHeightRatio 9.0 越界，夹到 2.0",
                         "rowCollapsedHeight 1.0 越界，夹到 24.0",
                         "rowSpacing 99.0 越界，夹到 20.0",
                         "textInsetWidth 999.0 越界，夹到 80.0",
                         "panelOriginMargin 999.0 越界，夹到 40.0"])
        }

        // ===== L. T3 可配置、可传播的主题样式框架（样式侧） =====
        // 覆盖：共享解析器经 parseUserStyles 的多 parent 回退/成环/version、热重载广播与
        // refreshUserStylesIfChanged、组合 profile 下 effectiveStyle/effectiveStyleVersion、
        // styleVersion 指纹重建判定、控制器相位 open 时主题内联绑定与样式文件热重载的
        // 实时刷新（不重启、不重建面板）。
        do {
            // ① 共享解析器（样式端）
            let multiStyle = InputBubbleStyleCatalog.parseUserStyles(
                data: Data(#"[{"id":"ms","parent":"ghost","parents":["relaxed","compact"]}]"#.utf8))
            check("styleFramework: 多 parent 回退链命中首个可用且零告警",
                  multiStyle.warnings.isEmpty
                  && multiStyle.styles["ms"]?.baseID == "relaxed")
            let cycleStyle = InputBubbleStyleCatalog.parseUserStyles(
                data: Data(#"[{"id":"x","parent":"y"},{"id":"y","parent":"x"}]"#.utf8))
            check("styleFramework: 成环告警且回落 standard",
                  cycleStyle.styles.keys.sorted() == ["x", "y"]
                  && cycleStyle.warnings.contains { $0.contains("parent 成环") }
                  && cycleStyle.styles["x"]?.baseID == "standard")
            let verStyle = InputBubbleStyleCatalog.parseUserStyles(
                data: Data(#"[{"id":"vs","parent":"standard","version":2}]"#.utf8))
            check("styleFramework: version 不受支持告警并按当前格式解析",
                  verStyle.warnings.contains { $0.contains("version（2）不受支持") }
                  && verStyle.styles["vs"]?.baseID == "standard")

            // ② 热重载广播：reloadUserStyles + refreshUserStylesIfChanged
            final class StyleReloadProbe: NSObject {
                var count = 0
                @objc func hit(_ note: Notification) { count += 1 }
            }
            let probe = StyleReloadProbe()
            NotificationCenter.default.addObserver(
                probe, selector: #selector(StyleReloadProbe.hit(_:)),
                name: .inputBubbleUserFilesDidReload, object: nil)
            defer { NotificationCenter.default.removeObserver(probe) }

            let controller = InputBubbleController.shared
            let savedPhase = controller.phase
            let savedTheme = InputBubblePreferences.themeID
            let savedStyle = InputBubblePreferences.styleID
            let savedThemeHome = InputBubbleThemeFiles.homeOverride
            let savedStyleHome = InputBubbleStyleFiles.homeOverride
            let home = NSTemporaryDirectory() + "vf-style-framework-\(UUID().uuidString)"
            let cleanHome = NSTemporaryDirectory() + "vf-style-framework-clean-\(UUID().uuidString)"
            try? FileManager.default.createDirectory(
                atPath: home + "/.vibefocus", withIntermediateDirectories: true)
            defer {
                controller.phase = savedPhase
                controller.panel?.orderOut(nil)
                controller.panel = nil
                controller.textView = nil
                controller.panelBuiltFor = nil
                InputBubblePreferences.themeID = savedTheme
                InputBubblePreferences.styleID = savedStyle
                InputBubbleThemeFiles.homeOverride = savedThemeHome
                InputBubbleStyleFiles.homeOverride = savedStyleHome
                _ = InputBubbleThemeCatalog.reloadUserThemes(home: cleanHome)
                _ = InputBubbleStyleCatalog.reloadUserStyles(home: cleanHome)
                try? FileManager.default.removeItem(atPath: home)
            }
            let styleFile = InputBubbleStyleFiles.stylesPath(home: home)
            let themeFile = InputBubbleThemeFiles.themesPath(home: home)
            _ = InputBubbleStyleCatalog.reloadUserStyles(home: home)
            check("styleFramework: 首次 reload 不广播，refresh 未变化返回 false",
                  probe.count == 0
                  && InputBubbleStyleCatalog.refreshUserStylesIfChanged(home: home) == false)
            let stylesV1 = #"[{"id":"s-live","parent":"compact","textInsetX":7,"textInsetY":7,"lineFragmentPadding":7}]"#
            try? stylesV1.write(toFile: styleFile, atomically: true, encoding: .utf8)
            check("styleFramework: 文件变更 → refresh 返回 true 并广播 1 次",
                  InputBubbleStyleCatalog.refreshUserStylesIfChanged(home: home) == true
                  && probe.count == 1
                  && InputBubbleStyleCatalog.userStyles["s-live"]?.textInsetX == 7)
            check("styleFramework: 文件未变 → refresh false 不重复广播",
                  InputBubbleStyleCatalog.refreshUserStylesIfChanged(home: home) == false
                  && probe.count == 1)

            // ③ 组合 profile：目录层 effectiveStyle / effectiveStyleVersion + 指纹重建判定
            let themesJSON = #"""
            [{"id":"comboInline","parent":"cream","style":{"showHint":false,"textInsetX":4,"textInsetY":4,"lineFragmentPadding":4,"lineHeightMultiple":1.3}},
             {"id":"comboRef","parent":"sakura","styleRef":"s-live"}]
            """#
            try? themesJSON.write(toFile: themeFile, atomically: true, encoding: .utf8)
            InputBubbleThemeFiles.homeOverride = home
            InputBubbleStyleFiles.homeOverride = home
            _ = InputBubbleThemeCatalog.reloadUserThemes(home: home)
            _ = InputBubbleStyleCatalog.reloadUserStyles(home: home)
            check("styleFramework: 组合 profile 用户文件加载零告警",
                  InputBubbleThemeCatalog.userThemes.count == 2
                  && InputBubbleStyleCatalog.userStyles.count == 1)
            let inlineEff = InputBubbleStyleCatalog.effectiveStyle(
                themeID: "comboInline", styleID: "standard")
            check("styleFramework: 主题内联 style 绑定在默认样式下生效",
                  inlineEff.id == "comboInline#style"
                  && inlineEff.showHint == false && inlineEff.textInsetX == 4
                  && inlineEff.lineHeightMultiple == 1.3)
            let refEff = InputBubbleStyleCatalog.effectiveStyle(
                themeID: "comboRef", styleID: "standard")
            check("styleFramework: 主题 styleRef 命中用户样式",
                  refEff.id == "s-live" && refEff.baseID == "compact"
                  && refEff.textInsetX == 7)
            let explicitEff = InputBubbleStyleCatalog.effectiveStyle(
                themeID: "comboInline", styleID: "relaxed")
            check("styleFramework: 显式非默认样式优先于主题绑定",
                  explicitEff.id == "relaxed"
                  && explicitEff.showHint == InputBubbleStyleCatalog.builtinsByID["relaxed"]!.showHint)
            let vInline1 = InputBubbleStyleCatalog.effectiveStyleVersion(
                themeID: "comboInline", styleID: "standard")
            let vInline2 = InputBubbleStyleCatalog.effectiveStyleVersion(
                themeID: "comboInline", styleID: "standard")
            let vRef = InputBubbleStyleCatalog.effectiveStyleVersion(
                themeID: "comboRef", styleID: "standard")
            check("styleFramework: effectiveStyleVersion 同内容恒定且不同绑定不同",
                  vInline1 == vInline2 && vInline1 != vRef
                  && vInline1 != InputBubbleStyleCatalog.userStyleContentVersion)
            let size = NSSize(width: 480, height: 150)
            let fp = InputBubblePanelBuildPlan.Fingerprint(
                size: size, submitOnEnter: false, editorKind: .plain,
                theme: InputBubbleThemeFingerprint(themeID: "comboInline", appearance: .system),
                styleID: inlineEff.id, styleVersion: vInline1)
            check("styleFramework: 指纹 styleVersion 变化 → 下次唤起重建",
                  InputBubblePanelBuildPlan.needsRebuild(
                      built: fp, size: size, submitOnEnter: false,
                      editorKind: .plain,
                      theme: InputBubbleThemeFingerprint(themeID: "comboInline", appearance: .system),
                      styleID: inlineEff.id, styleVersion: vInline1 + 1)
                  && !InputBubblePanelBuildPlan.needsRebuild(
                      built: fp, size: size, submitOnEnter: false,
                      editorKind: .plain,
                      theme: InputBubbleThemeFingerprint(themeID: "comboInline", appearance: .system),
                      styleID: inlineEff.id, styleVersion: vInline1))

            // ④ 控制器相位 open：主题内联绑定生效 + 主题文件热重载实时刷新（不重建面板）
            controller.phase = savedPhase
            InputBubblePreferences.themeID = "comboInline"
            InputBubblePreferences.styleID = "standard"
            controller.panelBuiltFor = nil
            let (panel, textView) = controller.builtPanel()
            controller.phase = .open
            let card = panel.contentView as? BubbleCardView
            check("styleFramework: 打开面板时卡片刻度取主题内联绑定（提示隐藏/内边距 4）",
                  card?.styleSpec?.id == "comboInline#style"
                  && card?.hintLabel?.isHidden == true
                  && textView.textContainerInset == NSSize(width: 4, height: 4)
                  && textView.textContainer?.lineFragmentPadding == 4)
            let builtVersion = controller.panelBuiltFor?.styleVersion
            let builtThemeVersion = controller.panelBuiltFor?.theme.contentVersion
            check("styleFramework: 面板指纹记下组合 styleID 与内容版本",
                  controller.panelBuiltFor?.styleID == "comboInline#style"
                  && builtVersion == InputBubbleStyleCatalog.effectiveStyleVersion()
                  && builtThemeVersion == InputBubbleThemeCatalog.userThemeContentVersion)
            // 主题文件改写：内联 style 换成 6/6/6 + showHint true，reload 广播 → 控制器热刷
            let themesV2 = #"""
            [{"id":"comboInline","parent":"cream","style":{"showHint":true,"textInsetX":6,"textInsetY":6,"lineFragmentPadding":6,"lineHeightMultiple":1.5}},
             {"id":"comboRef","parent":"sakura","styleRef":"s-live"}]
            """#
            try? themesV2.write(toFile: themeFile, atomically: true, encoding: .utf8)
            _ = InputBubbleThemeCatalog.reloadUserThemes(home: home)
            check("styleFramework: 主题文件热重载 → 控制器不重建面板即刷新刻度与文本度量",
                  panel.contentView === card
                  && card?.styleSpec?.id == "comboInline#style"
                  && card?.hintLabel?.isHidden == false
                  && textView.textContainerInset == NSSize(width: 6, height: 6)
                  && textView.textContainer?.lineFragmentPadding == 6
                  && controller.panelBuiltFor?.styleVersion != builtVersion
                  && controller.panelBuiltFor?.theme.contentVersion
                     == InputBubbleThemeCatalog.userThemeContentVersion)
            // 样式文件改写（用户显式选择非默认样式 s-live → styleRef 主题下生效）：
            let stylesV2 = #"[{"id":"s-live","parent":"compact","textInsetX":8,"textInsetY":8,"lineFragmentPadding":8}]"#
            try? stylesV2.write(toFile: styleFile, atomically: true, encoding: .utf8)
            InputBubblePreferences.themeID = "comboRef"
            InputBubblePreferences.styleID = "s-live"
            controller.applyStyleToOpenPanel()
            let versionBeforeStyleReload = controller.panelBuiltFor?.styleVersion
            check("styleFramework: 显式选择用户样式 → 卡片刻度与文本度量按 s-live",
                  controller.panelBuiltFor?.styleID == "s-live"
                  && card?.styleSpec?.id == "s-live"
                  && textView.textContainerInset == NSSize(width: 7, height: 7))
            _ = InputBubbleStyleCatalog.reloadUserStyles(home: home)
            check("styleFramework: 样式文件热重载 → 控制器不重建面板即刷新（7→8）",
                  card?.styleSpec?.id == "s-live"
                  && textView.textContainerInset == NSSize(width: 8, height: 8)
                  && controller.panelBuiltFor?.styleVersion != versionBeforeStyleReload
                  && controller.panelBuiltFor?.styleVersion
                     == InputBubbleStyleCatalog.userStyleContentVersion)
        }
    }
}
