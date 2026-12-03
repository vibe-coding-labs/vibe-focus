import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerSARecoverySeamTests.swift — 覆盖率轮（2026-12-02）：
// SA 恢复编排的 CLI 可测半区（SpaceController+Recovery / +SARecoveryState）。
//
// B380 契约注记：本域对 `didAttemptScriptingAdditionRecovery` /
// `scriptingAdditionRecoverySucceeded` 的直摸依赖「双旗标 @MainActor 限域」
// 约定（生产访问点全部在 @MainActor extension 方法内，见 SpaceController.swift
// 声明处注记）；直摸点均在 Runner 主线程 = MainActor 语义成立。
//
// 红线：**绝不触发任何提权交互**。本域只走 `--load-sa` 的静默直载路径
// （VIBEFOCUS_YABAI_PATH 替身，零真实 yabai/零 osascript/零 NSAppleScript），
// 因而不会弹出管理员授权框；`adminWaitsForUser=true` 的前台提权与
// `scheduleBackgroundAdminRecovery` 的后台 osascript 仍归 C2/C3（见豁免台账）。
//
// 覆盖目标（此前只有真机偶发命中）：
// - attemptScriptingAdditionRecovery 的进程内早退 / 状态机闸门 / direct 成功；
// - attemptSilentSARecovery 的成功落账与 blockedBySIP 持久化；
// - 状态机拦截时不发生任何 fork（argv 日志取证）。
//
// 安全边界：偏好键存原始值 defer 还原；替身只回显固定文本/退出码。

extension RunnerHarness {

    func runSARecoverySeamTests() {
        print("\n=== SARecoverySeam (cover-33) ===")
        let sc = SpaceController.shared
        let verdictKey = "saRecoveryVerdict"
        let atKey = "saRecoveryVerdictAt"
        let legacyKey = "scriptingAdditionRecoveryFailedAt"
        let d = UserDefaults.standard
        let saved = (d.string(forKey: verdictKey), d.double(forKey: atKey), d.double(forKey: legacyKey))
        let savedEnv = ProcessInfo.processInfo.environment["VIBEFOCUS_YABAI_PATH"]
        let savedDidAttempt = sc.didAttemptScriptingAdditionRecovery
        let savedSucceeded = sc.scriptingAdditionRecoverySucceeded
        let savedCanControl = sc.canControlSpaces
        let savedMessage = sc.lastErrorMessage
        let savedEnabled = sc.isEnabled

        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("vibefocus-sa-recovery-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let modeFile = dir.appendingPathComponent("mode")
        let argvLog = dir.appendingPathComponent("argv.log")
        let stubPath = dir.appendingPathComponent("yabai")
        func setMode(_ mode: String) {
            try? mode.write(to: modeFile, atomically: true, encoding: .utf8)
        }
        func argvContents() -> String {
            (try? String(contentsOf: argvLog, encoding: .utf8)) ?? ""
        }
        func clearRecoveryState() {
            for k in [verdictKey, atKey, legacyKey] { d.removeObject(forKey: k) }
        }

        defer {
            if let savedEnv {
                setenv("VIBEFOCUS_YABAI_PATH", savedEnv, 1)
            } else {
                unsetenv("VIBEFOCUS_YABAI_PATH")
            }
            try? FileManager.default.removeItem(at: dir)
            if let v = saved.0 { d.set(v, forKey: verdictKey) } else { d.removeObject(forKey: verdictKey) }
            if saved.1 > 0 { d.set(saved.1, forKey: atKey) } else { d.removeObject(forKey: atKey) }
            if saved.2 > 0 { d.set(saved.2, forKey: legacyKey) } else { d.removeObject(forKey: legacyKey) }
            sc.didAttemptScriptingAdditionRecovery = savedDidAttempt
            sc.scriptingAdditionRecoverySucceeded = savedSucceeded
            sc.canControlSpaces = savedCanControl
            sc.lastErrorMessage = savedMessage
            sc.isEnabled = savedEnabled
            sc.clearQueryCache()
        }

        let script = """
        #!/bin/bash
        printf '%s\\n' "$*" >> "\(argvLog.path)"
        MODE=$(cat "\(modeFile.path)" 2>/dev/null || echo load-sa-ok)
        case "$*" in
          *"--load-sa"*)
            if [ "$MODE" = "sip-blocked" ]; then
              echo "System Integrity Protection: cannot load scripting addition" >&2
              exit 1
            fi
            if [ "$MODE" = "load-sa-fail-other" ]; then
              echo "sudo: a password is required" >&2
              exit 1
            fi
            exit 0;;
          *"-m query --spaces --space"*) echo '{"id":11,"index":1,"display":1,"is-visible":true}'; exit 0;;
          *"-m query --spaces"*) echo '[{"id":11,"index":1,"display":1,"is-visible":true},{"id":12,"index":2,"display":1,"is-visible":false}]'; exit 0;;
          *"-m space --focus"*) exit 0;;
        esac
        exit 3
        """
        try? script.write(to: stubPath, atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: stubPath.path)
        setenv("VIBEFOCUS_YABAI_PATH", stubPath.path, 1)
        setMode("load-sa-ok")

        // ---- A. 编排早退：进程内已尝试过 → 直接返回上次结局，零 fork ----
        clearRecoveryState()
        try? FileManager.default.removeItem(at: argvLog)
        sc.didAttemptScriptingAdditionRecovery = true
        sc.scriptingAdditionRecoverySucceeded = false
        check("saRecovery: 已尝试过 → 早退 false 且零 fork",
              sc.attemptScriptingAdditionRecovery(trigger: "auto") == false
              && !argvContents().contains("--load-sa"))
        sc.scriptingAdditionRecoverySucceeded = true
        check("saRecovery: 已尝试过且上次成功 → 早退 true",
              sc.attemptScriptingAdditionRecovery(trigger: "auto") == true)

        // ---- B. 状态机闸门：blockedBySIP 永久拦截自动恢复（零 fork） ----
        d.set(SpaceController.SARecoveryVerdict.blockedBySIP.rawValue, forKey: verdictKey)
        d.set(Date().timeIntervalSince1970, forKey: atKey)
        try? FileManager.default.removeItem(at: argvLog)
        sc.didAttemptScriptingAdditionRecovery = false
        sc.scriptingAdditionRecoverySucceeded = false
        check("saRecovery: blockedBySIP 状态机拦截自动恢复（零 fork）",
              sc.attemptScriptingAdditionRecovery(trigger: "auto") == false
              && sc.didAttemptScriptingAdditionRecovery
              && !argvContents().contains("--load-sa"))

        // ---- C. direct --load-sa 成功：结局落账 + 持久化 ----
        clearRecoveryState()
        try? FileManager.default.removeItem(at: argvLog)
        setMode("load-sa-ok")
        sc.didAttemptScriptingAdditionRecovery = false
        sc.scriptingAdditionRecoverySucceeded = false
        check("saRecovery: 自动恢复 direct --load-sa 成功",
              sc.attemptScriptingAdditionRecovery(trigger: "auto") == true
              && sc.scriptingAdditionRecoverySucceeded)
        check("saRecovery: 成功结局已持久化", d.string(forKey: verdictKey) == "succeeded")
        check("saRecovery: 成功路径恰好一次 --load-sa",
              argvContents().components(separatedBy: "--load-sa").count == 2)

        // ---- D. 静默恢复成功：标记、控制权与持久化一并更新 ----
        clearRecoveryState()
        sc.scriptingAdditionRecoverySucceeded = false
        sc.canControlSpaces = false
        setMode("load-sa-ok")
        sc.attemptSilentSARecovery(yabaiPath: stubPath.path)
        check("saRecovery: 静默恢复成功 → 标记/控制权/持久化",
              sc.scriptingAdditionRecoverySucceeded && sc.canControlSpaces
              && d.string(forKey: verdictKey) == "succeeded")

        // ---- E. 静默恢复被 SIP 阻止：立即持久化 blockedBySIP（永不自动重试） ----
        clearRecoveryState()
        sc.scriptingAdditionRecoverySucceeded = true
        setMode("sip-blocked")
        sc.attemptSilentSARecovery(yabaiPath: stubPath.path)
        check("saRecovery: 静默恢复 SIP 阻止 → blockedBySIP 持久化",
              d.string(forKey: verdictKey) == "blockedBySIP"
              && !sc.scriptingAdditionRecoverySucceeded
              && (sc.lastErrorMessage ?? "").contains("SIP"))

        // ---- F. 静默恢复的状态机闸门：blockedBySIP 时零 fork ----
        clearRecoveryState()
        d.set(SpaceController.SARecoveryVerdict.blockedBySIP.rawValue, forKey: verdictKey)
        d.set(Date().timeIntervalSince1970, forKey: atKey)
        try? FileManager.default.removeItem(at: argvLog)
        sc.attemptSilentSARecovery(yabaiPath: stubPath.path)
        check("saRecovery: 静默恢复被 blockedBySIP 闸门拦截（零 fork）",
              !argvContents().contains("--load-sa"))

        // ---- G. 非 SIP 弱失败：不落持久化、不覆盖上次结局 ----
        // 设计契约（+Recovery.swift 134-139）：只有 blockedBySIP 是确定性永久失败，
        // 其余失败（未配 sudoers 等）不写 verdict——弱信号不得把永久静默洗回 24h 窗口。
        clearRecoveryState()
        sc.scriptingAdditionRecoverySucceeded = true
        setMode("load-sa-fail-other")
        sc.attemptSilentSARecovery(yabaiPath: stubPath.path)
        check("saRecovery: 非 SIP 弱失败不落持久化且不改写上次结局",
              d.string(forKey: verdictKey) == nil
              && sc.scriptingAdditionRecoverySucceeded)
        setMode("load-sa-ok")
    }
}
