import AppKit
import SwiftUI
import Foundation

// MARK: - App Delegate
@MainActor
public class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem?
    var toggleMenuItem: NSMenuItem?
    var layoutSubmenuItem: NSMenuItem?
    /// 共存探测发现的对决品摘要（设置页/菜单展示用；nil = 无冲突）
    var layoutConflictDetected: String?
    let openSettingsDistributedNotification = Notification.Name("com.vibefocus.app.open-settings")

    struct ExistingInstanceInfo {
        let app: NSRunningApplication
        let version: String?
        let path: String?
    }

    public func applicationDidFinishLaunching(_ notification: Notification) {
        // P-INST-113: 启动总耗时（crash/atexit handler 安装 + logDiagnostics + CrashContextRecorder.bootstrap P-INST-80 + findExistingInstance 单实例 + 菜单/hotkey/hook server/overlay 初始化全序列；启动延迟顶层归因，最关键的启动性能指标）。
        #if PERF_INSTRUMENT
        let adflStart = Date()
        defer {
            log("[AppDelegate] applicationDidFinishLaunching finished", level: .debug, fields: [
                "durationMs": String(elapsedMilliseconds(since: adflStart))
            ])
        }
        #endif
        // B359: 前置编排（崩溃处理器安装/启动审计/单实例复用与接管/AX 竞态自愈/
        // 排他锁重试/安装位置校验）已搬入 AppDelegate+LaunchPreflight.swift 的
        // performLaunchPreflight(environment:)。生产默认 nil → 真实实现逐行等价；
        // Runner 注入假闭包即可穷尽全部早退分支（零信号安装、零进程终止、零睡眠）。
        guard performLaunchPreflight() else {
            return
        }
        applyApplicationIcon()
        setupMenuBar()
        // 切换零动画：启动即把 yabai 的窗口动画总闸拉到 0（30s 节流的前后双断言接在
        // 所有写命令的咽喉点 SpaceController.runYabai）。用户 2026-11-22 明确要求
        // 「切换窗口不要动画」；yabai 的写窗口命令（--move/--resize/--toggle float 的
        // 重摆/--zoom-fullscreen…）没有 per-call 旁路，只能关全局配置。
        // 后台队列执行：不占启动主线程（一次 fork ~40ms）。
        DispatchQueue.global(qos: .utility).async {
            YabaiAnimationGuard.shared.assertDisabledOnLaunch()
        }
        HotKeyManager.shared.setup()
        ClaudeHookServer.shared.applyPreferences()
        // FIX(2026-08-31): 启动路径弃用 refreshOverlays()（hideOverlays+showOverlays = 全量
        // close+重建，即 2026-08-10 SIGSEGV 循环中"启动即崩"的执行者——keepalive 拉起时坏
        // 屏幕配置还在，全量窗口操作与 WindowServer 重排竞争）。改用 updateOverlaysInPlace()
        // 就地创建：无 close 风暴，仅对新屏幕逐个创建窗口。
        ScreenOverlayManager.shared.updateOverlaysInPlace()
        promptAccessibilityIfNeeded()
        // 共存检测：同类摆位窗口管理器（Rectangle 等）运行中且用户未显式选择时，
        // 自动停用摆位热键（不弹窗；提示在设置页与菜单，见 design-rectangle-integration §3）。
        // 必须经 setLayoutActionsEnabled 重注册——setup() 已把默认 11 个摆位热键注册进
        // Carbon/EventTap，只改偏好会留下"死注册"吞掉对方窗口管理器的按键。
        let layoutConflictProfile = WindowLayoutManagerProbe.probe()
        if WindowLayoutManagerProbe.applyCoexistencePolicy(profile: layoutConflictProfile) {
            layoutConflictDetected = layoutConflictProfile.conflictSummary
            HotKeyManager.shared.setLayoutActionsEnabled(false)
        }
        Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { _ in
            Task { @MainActor in
                SessionWindowRegistry.shared.purgeClosedWindows()
            }
        }
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(refreshMenuLabels),
            name: .hotKeyConfigurationDidChange,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(refreshMenuLabels),
            name: .layoutHotKeyTableDidChange,
            object: nil
        )
        // Terminal 网格自动恢复（勾选后重启/登录自动还原布局+目录+claude 会话）。
        // 延迟数秒：等桌面/终端环境稳定，避免与登录时的系统窗口恢复互相踩。
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) {
            SessionRestoreController.shared.runAutoRestoreIfEnabled()
        }
        // 终端使用量追踪（「自动：最近常用」编排目标的数据源）
        TerminalUsageTracker.shared.start()
        // B160 输入气泡「聚焦会话自动弹出」观察器（激活通知 + 1s 同 app 窗口切换兜底轮询）
        InputBubbleAutoShow.shared.start()
        // B196：草稿防抖落盘镜像进历史（草稿态）——强杀场景历史面板也有最近草稿可捞。
        // 只在 app 启动接线，Runner 的隔离 DraftStore 实例不受影响。
        // 窗标题从气泡当前目标补齐（镜像路径拿不到 AX 元素；目标不匹配时标题留空）。
        // B209：走快照折叠——同窗线性输入链原位刷新一条滚动草稿，不再每个停顿
        // 堆一条中间态快照刷屏历史面板与 ↑↓ 翻阅。
        InputBubbleDraftStore.shared.onFlushNonBlank = { text, windowID in
            let target = InputBubbleController.shared.target
            let title = target?.windowID == windowID ? target?.title : nil
            InputBubbleHistoryStore.shared.recordDraftSnapshot(text, windowID: windowID, windowTitle: title)
        }
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleAppBecameActive),
            name: NSApplication.didBecomeActiveNotification,
            object: nil
        )
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(handleOpenSettingsRequest(_:)),
            name: openSettingsDistributedNotification,
            object: nil
        )
        // B182 性能证据链自测通道：post 此通知 → 主线程人为阻塞 1.5s → 看门狗
        // 全链路出证（STALL 行 + journal 轨迹 + ≥1s 调用栈采样）。触发：
        // DistributedNotificationCenter post "com.vibefocus.app.perf-stall-test"。
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(handlePerfStallTestRequest(_:)),
            name: Notification.Name("com.vibefocus.app.perf-stall-test"),
            object: nil
        )
        showSettingsWindowOnLaunch()
    }

    public func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        log("applicationShouldHandleReopen hasVisibleWindows=\(flag)")
        SettingsWindowController.shared.show()
        return true
    }

    public func applicationWillTerminate(_ notification: Notification) {
        ScreenOverlayManager.shared.flushPendingPreferenceSave(reason: "application_will_terminate")
        CrashContextRecorder.shared.markCleanExit()
    }

    /// B182 性能证据链自测：人为阻塞主线程 1.5s，验证看门狗全链路出证
    /// （STALL 归因行 + journal 轨迹 + ≥1s 停顿调用栈采样）。仅诊断用途。
    @objc func handlePerfStallTestRequest(_ notification: Notification) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            log("[PerfMonitor] stall-test: blocking main thread 1.5s")
            Thread.sleep(forTimeInterval: 1.5)
            log("[PerfMonitor] stall-test: main thread unblocked")
        }
    }

    @objc func handleOpenSettingsRequest(_ notification: Notification) {
        // P-INST-263: 分布式打开设置请求入口（frontmostAppDescriptor P-INST-210 + DispatchQueue 调度 show；分布式通知跨实例触发设置唤起，归因入口）。
        #if PERF_INSTRUMENT
        let hosStart = Date()
        defer {
            log("[App] handleOpenSettingsRequest finished", level: .debug, fields: ["durationMs": String(elapsedMilliseconds(since: hosStart))])
        }
        #endif
        log(
            "Received distributed open-settings request",
            fields: [
                "frontmost": frontmostAppDescriptor()
            ]
        )
        DispatchQueue.main.async {
            SettingsWindowController.shared.show(shouldFocus: true)
        }
    }

    func showSettingsWindowOnLaunch() {
        // P-INST-264: 启动时显示设置窗口入口（DispatchQueue 0.15s 后调度 show；首次启动调用，归因启动设置唤起时机）。
        #if PERF_INSTRUMENT
        let sswStart = Date()
        defer {
            log("[App] showSettingsWindowOnLaunch finished", level: .debug, fields: ["durationMs": String(elapsedMilliseconds(since: sswStart))])
        }
        #endif
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            log("Showing settings window on launch")
            SettingsWindowController.shared.show(shouldFocus: false)
        }
    }

    func requestExistingInstanceOpenSettings() {
        DistributedNotificationCenter.default().post(
            name: openSettingsDistributedNotification,
            object: nil,
            userInfo: nil
        )
    }

    // MARK: - Single Instance Check

    // 文件锁路径，用于防止竞态条件（存储属性必须留类体；检查函数族在 +Instance.swift）。
    // var：默认值即 VFConstants.appLockFilePath（行为不变），测试经临时目录注入锁路径。
    var lockFilePath = VFConstants.appLockFilePath

}
