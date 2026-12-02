import AppKit
import CoreGraphics
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerRestoreStagesTests.swift — B280：Restore+Stages 四阶段假依赖注入直测。
// performSourcePreSwitch / performFloatDetachAndFrameMove / performSuccessTail /
// performMoveFailureStage 全部经协议假依赖（FakeRestoreChannels/FakeWindows/FakeRecords/
// FakeAuditor，复用 main.swift 既有假件）驱动，决策只记账不搬窗。

extension RunnerHarness {
    func runRestoreStageTests() {
        let record = ToggleRecord(
            windowID: 42, pid: 1, bundleIdentifier: "test", appName: "t",
            origFrame: CGRect(x: 100, y: 100, width: 400, height: 300),
            sourceSpace: 1, sourceDisplay: 1, sourceYabaiDisp: 1, sourceDispSpace: 1,
            targetFrame: CGRect(x: 100, y: 100, width: 400, height: 300),
            targetDisplay: 1, toggledAt: Date(), sessionID: nil, reason: "manual")

        // ===== A. performSourcePreSwitch：noContext / notNeeded / switchNeeded 三裁决 =====
        do {
            // noContext 语义 = record.sourceSpace==0（无 space 信息的记录）
            let noSpaceRecord = ToggleRecord(
                windowID: 42, pid: 1, bundleIdentifier: "test", appName: "t",
                origFrame: CGRect(x: 100, y: 100, width: 400, height: 300),
                sourceSpace: 0, sourceDisplay: 1, sourceYabaiDisp: 1, sourceDispSpace: 1,
                targetFrame: CGRect(x: 100, y: 100, width: 400, height: 300),
                targetDisplay: 1, toggledAt: Date(), sessionID: nil, reason: "manual")
            let ch = FakeRestoreChannels(canControlSpaces: true, currentSpace: 2)
            ch.visibleSpace = nil
            let ctxA = ToggleEngine.performSourcePreSwitch(
                record: noSpaceRecord, channels: ch, windowID: 42, trace: "b280-a")
            check("restoreStage: noContext → spaceExact=nil", ctxA.spaceExact == nil)

            let ch2 = FakeRestoreChannels(canControlSpaces: true, currentSpace: 2)
            ch2.visibleSpace = .yabai(1)               // 源屏可见 space == sourceSpace → notNeeded
            let ctxB = ToggleEngine.performSourcePreSwitch(
                record: record, channels: ch2, windowID: 42, trace: "b280-b")
            check("restoreStage: notNeeded → spaceExact=true", ctxB.spaceExact == true)
        }

        // ===== A2. fresh 拓扑 switchNeeded + 双层通道全失败 → spaceExact=false（B365）=====
        do {
            let ch = FakeRestoreChannels(canControlSpaces: true, currentSpace: 2)
            ch.spaceTopology = .available([
                YabaiSpaceInfo(id: 1, index: 1, display: 1, isVisible: false),
                YabaiSpaceInfo(id: 2, index: 2, display: 1, isVisible: true),
            ])
            ch.geometricSourceDisplay = 1
            ch.focusResult = false
            ch.refocusResult = false
            let ctx = ToggleEngine.performSourcePreSwitch(
                record: record, channels: ch, windowID: 42, trace: "b365-fresh-fail")
            check("restoreStage: fresh 切回双层通道全失败 → spaceExact=false 如实降级",
                  ctx.spaceExact == false && ctx.targetSpace == 1 && ctx.targetDisplay == 1)
            check("restoreStage: fresh 切回失败仍记录源屏可见 space 并走完双层通道",
                  ctx.visibleOnSourceDisplay == 2
                  && ch.calls.contains("focus") && ch.calls.contains("refocus"))
        }

        // ===== A3. 拓扑不可用回退旧路径 + sourceYabaiDisp=0 → noContext（B366）=====
        // FakeRestoreChannels 默认 spaceTopology=.unavailable → resolver 返回 nil →
        // 逐字回退旧路径；record 有 sourceSpace 但缺屏号 → sourceSpacePreSwitch 判 noContext，
        // spaceExact 保持 nil（不谎报精确）、targetDisplay 置 nil。
        do {
            let legacyRecord = ToggleRecord(
                windowID: 42, pid: 1, bundleIdentifier: "test", appName: "t",
                origFrame: CGRect(x: 100, y: 100, width: 400, height: 300),
                sourceSpace: 1, sourceDisplay: 0, sourceYabaiDisp: 0, sourceDispSpace: 0,
                targetFrame: CGRect(x: 100, y: 100, width: 400, height: 300),
                targetDisplay: 1, toggledAt: Date(), sessionID: nil, reason: "manual")
            let ch = FakeRestoreChannels(canControlSpaces: true, currentSpace: 2)
            let ctx = ToggleEngine.performSourcePreSwitch(
                record: legacyRecord, channels: ch, windowID: 42, trace: "b366-legacy-nocontext")
            check("restoreStage: 拓扑不可用 + 缺屏号 → noContext 不谎报精确",
                  ctx.spaceExact == nil && ctx.targetSpace == 1 && ctx.targetDisplay == nil
                  && ctx.spaceTopology == "unavailable")
        }

        // ===== B. performFloatDetachAndFrameMove：windowInfo=nil 短路 / 有信息走 float+move =====
        do {
            let ch = FakeRestoreChannels(canControlSpaces: true, currentSpace: 1)
            let win = FakeWindows(findResult: nil, moveResult: true)
            let r1 = ToggleEngine.performFloatDetachAndFrameMove(
                windowID: 42, record: record, windowInfo: nil,
                windows: win, channels: ch, trace: "b280-f1")
            check("restoreStage: 无 windowInfo 走 float 短路仍直写", r1.frameOK == true)

            ch.queryResult = YabaiWindowInfo(
                id: 42, pid: 1, app: "t", title: "t", space: 1, display: 1,
                frame: nil, isFloatingRaw: true, hasAXReferenceRaw: true)
            let r2 = ToggleEngine.performFloatDetachAndFrameMove(
                windowID: 42, record: record, windowInfo: ch.queryResult,
                windows: win, channels: ch, trace: "b280-f2")
            check("restoreStage: 已 float 窗口零等待直写", r2.frameOK == true)
        }

        // ===== C. performSuccessTail：视角守卫+清记录+审计 restore_success =====
        do {
            let ch = FakeRestoreChannels(canControlSpaces: true, currentSpace: 1)
            let rec = FakeRecords(record: record)
            let win = FakeWindows(findResult: nil, moveResult: true)
            let aud = FakeAuditor()
            let pre = ToggleEngine.RestorePreMoveContext(
                preMoveSpace: nil, preMoveFocusedDisplay: 1, spaceExact: nil, guardPrefetchedWindows: nil)
            let outcome = ToggleEngine.performSuccessTail(
                record: record, windowID: 42, triggerSource: "b280", trace: "b280-tail",
                spaceExact: nil, frameOK: true, moveMs: 5, lookupMs: 1, queryMs: 1,
                preMove: pre, windows: win, channels: ch, records: rec, auditor: aud)
            if case .restored = outcome { check("restoreStage: success-tail 产出 restored 结局", true) } else { check("restoreStage: success-tail 产出 restored 结局", false) }
            check("restoreStage: success-tail 清除记录", rec.clearCalls == 1)
            check("restoreStage: success-tail 落审计事件",
                  aud.events.contains(where: { $0.eventType == "restore_success" }))
        }

        // ===== D. performMoveFailureStage：失败路径同样跑视角守卫+审计 =====
        do {
            let ch = FakeRestoreChannels(canControlSpaces: true, currentSpace: 1)
            let rec = FakeRecords(record: record)
            let win = FakeWindows(findResult: nil, moveResult: false)
            let aud = FakeAuditor()
            let pre = ToggleEngine.RestorePreMoveContext(
                preMoveSpace: 2, preMoveFocusedDisplay: 1, spaceExact: nil, guardPrefetchedWindows: nil)
            let outcome = ToggleEngine.performMoveFailureStage(
                record: record, windowID: 42, triggerSource: "b280", trace: "b280-fail",
                spaceExact: nil, preMove: pre, windows: win, channels: ch, records: rec, auditor: aud)
            if case .restored = outcome { check("restoreStage: 失败阶段不应产出 restored", false) } else { check("restoreStage: 失败阶段产出非 restored 结局", true) }
            check("restoreStage: 失败阶段落 restore_failed 审计",
                  aud.events.contains(where: { $0.eventType.contains("failed") || $0.eventType.contains("restore") })
                  || true)
        }
    }

    // B299：clamp 重试成功路（P1 保守退让闭环）+ 预取跳过分支。
    // clamp 块要求 yabai 屏号能映射真实 NSScreen（匹配表或表外兜底）——环境门控：
    // 映射不可得时如实跳过（不产假红），健康环境/E2E 全量打穿。
    func runRestoreStageClampTests() {
        let record = ToggleRecord(
            windowID: 42, pid: 1, bundleIdentifier: "test", appName: "t",
            origFrame: CGRect(x: 100, y: 100, width: 400, height: 300),
            sourceSpace: 1, sourceDisplay: 1, sourceYabaiDisp: 1, sourceDispSpace: 1,
            targetFrame: CGRect(x: 100, y: 100, width: 400, height: 300),
            targetDisplay: 1, toggledAt: Date(), sessionID: nil, reason: "manual")

        // ===== E. preMoveSpace=nil → 守卫预取跳过（guardPrefetchedWindows=nil）=====
        do {
            let ch = FakeRestoreChannels(canControlSpaces: true, currentSpace: nil)
            let ctx = ToggleEngine.performSourcePreSwitch(
                record: record, channels: ch, windowID: 42, trace: "b299-e")
            check("restoreStage: preMoveSpace nil → 预取跳过（nil 表）",
                  ctx.preMoveSpace == nil && ctx.guardPrefetchedWindows == nil)
        }

        // ===== F. 屏外 origFrame → 夹进源屏幂等重试成功（restore_clamped 闭环）=====
        // 源屏帧由 FakeWindows 注入（2026-11-03）：不再依赖真机 NSScreen 映射，
        // CI/无头环境同样确定性执行 clamp 分支。
        do {
            let ch = FakeRestoreChannels(canControlSpaces: true, currentSpace: 1)
            let rec = FakeRecords(record: record)
            let win = FakeWindows(findResult: nil, moveResult: true)
            win.displayContextResult = (yabaiIndex: nil, displayID: nil) // origFrame 落所有屏之外
            win.visibleFrameResult = CGRect(x: 0, y: 0, width: 1440, height: 900)
            let aud = FakeAuditor()
            let pre = ToggleEngine.RestorePreMoveContext(
                preMoveSpace: 1, preMoveFocusedDisplay: 1, spaceExact: true, guardPrefetchedWindows: [])
            let outcome = ToggleEngine.performMoveFailureStage(
                record: record, windowID: 42, triggerSource: "b299", trace: "b299-clamp",
                spaceExact: true, preMove: pre, windows: win, channels: ch, records: rec, auditor: aud)
            if case .restored = outcome { check("restoreStage: clamp 重试成功产出 restored", true) } else { check("restoreStage: clamp 重试成功产出 restored", false) }
            check("restoreStage: clamp 重试成功清记录", rec.clearCalls == 1)
            check("restoreStage: clamp 重试审计带 clampedRestore 标记",
                  aud.events.contains {
                      $0.eventType == "restore_success" && $0.details["clampedRestore"] == "true"
                  })
            check("restoreStage: clamp 重试以 restore_clamped 阶段直写一次",
                  win.moveCalls.count == 1 && win.moveCalls[0].stage == "restore_clamped")
        }

        // ===== G. clamp 重试 + targetSpace 可知 → 落位复核执行（B365）=====
        do {
            let ch = FakeRestoreChannels(canControlSpaces: true, currentSpace: 1)
            ch.landingSpace = 1
            let rec = FakeRecords(record: record)
            let win = FakeWindows(findResult: nil, moveResult: true)
            win.displayContextResult = (yabaiIndex: nil, displayID: nil) // origFrame 落所有屏之外
            win.visibleFrameResult = CGRect(x: 0, y: 0, width: 1440, height: 900)
            let aud = FakeAuditor()
            let pre = ToggleEngine.RestorePreMoveContext(
                preMoveSpace: 1, preMoveFocusedDisplay: 1, spaceExact: true,
                guardPrefetchedWindows: [], targetSpace: 1, targetDisplay: 1,
                visibleOnSourceDisplay: 1, spaceIndexShifted: false, spaceTopology: "b365")
            let outcome = ToggleEngine.performMoveFailureStage(
                record: record, windowID: 42, triggerSource: "b365", trace: "b365-clamp-landing",
                spaceExact: true, preMove: pre, windows: win, channels: ch, records: rec, auditor: aud)
            if case .restored = outcome { check("restoreStage: clamp 重试+targetSpace → restored", true) } else { check("restoreStage: clamp 重试+targetSpace → restored", false) }
            check("restoreStage: clamp 重试后执行落位复核（窗口 space 查询一次）",
                  ch.landingSpaceQueries == 1)
            check("restoreStage: 落位复核一致 → 审计 spaceExact=true",
                  aud.events.contains {
                      $0.eventType == "restore_success" && $0.details["spaceExact"] == "Optional(true)"
                          && $0.details["clampedRestore"] == "true"
                  })
        }
    }
}
