import AppKit
import Combine
import Foundation

// 类型定义已移至 SpaceController+Types.swift
// Yabai 执行逻辑已移至 SpaceController+Yabai.swift

final class SpaceController: ObservableObject, @unchecked Sendable {
    static let shared = SpaceController()

    @Published var availability: SpaceAvailability = .unknown
    @Published var lastErrorMessage: String?
    /// B256：set 放开为 internal——Settings 视图区 E2E/渲染测试以真实可用性探针
    /// （waitForSpaceAvailability）置位后才能渲染 yabai 分支深层行（生产零变更：
    /// 仍由 refreshAvailability/updateEnabledState 写入）。
    @Published var isEnabled: Bool = false
    @Published var canControlSpaces: Bool = false

    private var lastCheckAt: Date?
    // B380 锁面审计注记：SA 恢复双旗标为 @MainActor 限域状态——全部生产访问点在
    // +Recovery.swift 的 @MainActor extension 方法内（方法边界有编译器强制），
    // 属性本体 nonisolated、本类 @unchecked Sendable：从 nonisolated 上下文直接
    // 摸这两个属性不会有任何告警。**新增读写必须走 @MainActor extension 方法**，
    // 不得在 nonisolated 路径直摸（RunnerSARecoverySeamTests 的直摸依赖同一约定）。
    // 竞态后果（若违反）= SA 恢复重复尝试/双弹提权框，与 B374 promptGate 同构。
    var didAttemptScriptingAdditionRecovery = false
    var scriptingAdditionRecoverySucceeded = false
    private let checkInterval: TimeInterval = 20
    /// 周期 health check timer — 从启动 fork 竞争等瞬态失败自动恢复 isEnabled
    private var healthCheckTimer: Timer?

    // MARK: - Query Cache (per-toggle lifecycle)

    /// 查询缓存 TTL — 短到不会错过 yabai 状态变化，长到覆盖一次 toggle 操作
    private static let queryCacheTTL: TimeInterval = 2.0

    /// B327：缓存守护锁。本类是 @unchecked Sendable 无锁普通类，缓存历史上靠「主线程
    /// 独占」约定保证安全；B313/B314 把 grid 链 queryWindow/querySpaces/exact* 下放
    /// WindowWorkExecutor 专用队列后，主线程 toggle/restore 热路径与 executor 线程并发
    /// 读写同一缓存（spacesQueryCache / windowQueryCache / displayMatchTable）——无锁
    /// 字典并发写实锤崩溃（红演示 crash：Dictionary._Variant.setValue →
    /// doesNotRecognizeSelector → SIGABRT，B323 同族）。
    /// 收锁面 = **纯容器**（上述三缓存 + clear* 清扫）。@Published 值面
    /// （lastErrorMessage/canControlSpaces/isEnabled/availability）**显式不收锁**：
    /// @Published setter 同步 send objectWillChange，后台线程持锁写会在锁内触发 SwiftUI
    /// 图失效 → Update.syncMain 同步等主线程——若主线程被同步阻塞即成三环死锁
    /// （2026-11-26 Runner 轰炸实测卡死：sample 栈 withStateLock → PublishedSubject.send
    /// → AttributeInvalidatingSubscriber → _MovableLockSyncMain → psynch_cvwait）。
    /// 值面为原子写，竞态最坏=陈旧值非崩溃，显式留白。
    /// 临界区纪律：**锁内禁止 fork/IO/回调/@Published 写**——yabai fork 留锁外
    /// （先锁内快照 → 锁外 fork → 锁内写回），临界区保持 µs 级，stateLock 为叶子锁。
    private let stateLock = NSLock()

    /// stateLock 临界区跑短纯内存段；锁内禁调任何会 fork/IO 的方法（见 stateLock 注记）
    func withStateLock<T>(_ body: () -> T) -> T {
        stateLock.lock()
        defer { stateLock.unlock() }
        return body()
    }

    /// B374 并发审计：displayMatchTable 写回代际。exact* 的 rebuild 在锁外 fork 数百 ms，
    /// 期间 `invalidateDisplayMatchTable()`（didChangeScreenParameters 拓扑变化）可把表置
    /// nil——无代际校验时 rebuild 完成后的锁内写回会**复活已被失效的陈旧表**（最长 1s
    /// TTL 内插拔屏窗口的 display 映射错位）。invalidate 递增代际；写回前校验代际未变，
    /// 被跳过的写回由下一个读者的过期判定自愈（多一次 fork，有界）。
    /// internal：读写点在 +Query.swift extension（跨文件访问放宽惯例）。
    var displayMatchEpoch = 0

    /// 缓存 queryWindow 结果 — key 是 windowID
    /// （internal 仅为 Runner 测试注入保留；生产读写一律经 withStateLock）
    var windowQueryCache: [UInt32: (result: YabaiWindowInfo?, cachedAt: Date)] = [:]
    /// 缓存 querySpaces 结果（同上：生产读写经 withStateLock）
    var spacesQueryCache: (result: [YabaiSpaceInfo]?, cachedAt: Date)?

    /// B327 测试注入缝：非 nil 时 runProcess 直接返回该闭包结果（零 fork）。
    /// 生产恒为 nil（走真实 ShellRunner fork）；仅 Runner 并发回归锁注入即时假结果，
    /// 使轰炸只打缓存/状态临界区而非进程 fork。
    var processRunnerOverride: ((String, [String]) -> ShellResult?)?

    /// 清除所有查询缓存 — 每次 toggle 操作结束后调用
    func clearQueryCache() {
        withStateLock {
            windowQueryCache.removeAll()
            spacesQueryCache = nil
        }
    }

    /// 仅清除 queryWindow 缓存，保留 spacesQueryCache。
    /// 用于 moveWindowToMainScreen（yabai space move focus=false）：只改窗口 space/display，
    /// 不切任何 display 的 visible space（visible/index/display 映射不变），spacesQueryCache 保留
    /// 供连续 toggle 的 captureSpaceContext 命中省 querySpaces fork（整机卡时 ~54ms→~0ms）。
    /// 安全性：spacesQueryCache 的 has-focus 字段在 SpaceController 侧无消费方（仅 overlay 层
    /// SpaceSnapshot 读 has-focus，用独立查询不读此缓存），toggle 后 has-focus 陈旧不影响任何
    /// SpaceController 调用方（captureSpaceContext/displayLocalSpaceIndex/nativeSpaceID/visibleSpaceIndex
    /// 只用 index/display/is-visible/id，focus=false 下均不变）。restore 路径仍用 clearQueryCache。
    func clearWindowQueryCache() {
        withStateLock {
            windowQueryCache.removeAll()
        }
    }

    /// 检查缓存是否过期
    func isCacheExpired(_ cachedAt: Date) -> Bool {
        return Date().timeIntervalSince(cachedAt) > Self.queryCacheTTL
    }

    /// 几何匹配表缓存（1s TTL：move/restore/grid 投递热路径每窗查询，fork 成本必须摊销；
    /// 显示器拓扑变化由 didChangeScreenParametersNotification 即时失效）。
    struct DisplayMatchTable {
        let mappedAt: Date
        let yabaiIndexByCGDisplayID: [CGDirectDisplayID: Int]
        let cgDisplayIDByYabaiIndex: [Int: CGDirectDisplayID]
    }
    // 模块内可见（extension 跨文件读写；单 target 无外泄面）
    var displayMatchTable: DisplayMatchTable?

    private init() {
        // 启动后多次重试 refreshAvailability，覆盖启动 fork 竞争窗口。
        // 启动时 overlay refresh / hook check / querySpaces 并发 fork yabai，可能某次
        // query --spaces Process.launch 失败 → isEnabled=false。moveWindow/setWindowFloat
        // 都 gate on isEnabled，卡 false 会阻断所有 toggle。多次重试确保从瞬态失败恢复。
        for delay in [0.5, 4.0, 12.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.refreshAvailability(force: true)
            }
        }
        // 周期 health check：运行中 fork 失败或 yabai 重启后自动恢复 isEnabled。
        // 每 60s force 重查一次（~30ms fork），确保 isEnabled 不长期卡 false。
        let timer = Timer(timeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshAvailability(force: true) }
        }
        timer.tolerance = 15
        RunLoop.main.add(timer, forMode: .common)
        healthCheckTimer = timer
        // 显示器拓扑变化即失效几何匹配表（exactYabaiDisplayIndex/exactNSScreen 的 1s
        // TTL 缓存）：插拔/合盖后旧映射立即可错，不能等 TTL 自然过期。
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.invalidateDisplayMatchTable() }
        }
    }

    deinit {}

    func updateEnabledState() {
        // B327 注记：isEnabled 是 @Published——写不收 stateLock。@Published setter 同步
        // send objectWillChange，后台线程持锁写会在锁内触发 SwiftUI 图失效 → Update.syncMain
        // 同步等主线程；若主线程恰被同步阻塞（测试 concurrentPerform / 生产主线程持同类
        // 等待）即成三环死锁（2026-11-26 Runner 实测卡死，sample 栈：withStateLock →
        // PublishedSubject.send → AttributeInvalidatingSubscriber → _MovableLockSyncMain
        // → psynch_cvwait）。值面竞态最坏=陈旧值（原子写不崩），显式留白。
        let newValue = SpacePreferences.integrationEnabled && availability == .available
        if isEnabled != newValue {
            isEnabled = newValue
            log("[SpaceController] isEnabled changed", fields: ["newValue": String(newValue)])
        }
    }

    func refreshAvailabilityIfNeeded() {
        refreshAvailability(force: false)
    }

    /// B180：availability 刷新完全后台化。原实现在调用线程（主线程）同步跑两次
    /// yabai fork（query --spaces + SA 探针），yabai 忙时实测 1~3s/次、每 20s 节流窗
    /// 口一次——真机看门狗首个战果（[PERF][STALL] 1.39s/2.44s 归因）。现结构：
    /// 节流判定与路径解析即时返回；两个 fork 在后台 utility 线程执行（区间
    /// availability.refresh 落在后台线程，主线程停顿日志不再出现它）；结果经
    /// MainActor.run 应用（@Published 状态保持在主线程变更，SwiftUI 语义不变）。
    /// 探测期间 availability 保持旧值——调用方（设置页/编排热路径）拿到的仍是
    /// 最近一次探测结果，与原节流语义一致。
    func refreshAvailability(force: Bool) {
        let raStart = Date()
        var raResult = "throttled"
        defer {
            log("[SpaceController] refreshAvailability finished", level: .debug, fields: [
                "force": String(force),
                "result": raResult,
                "durationMs": String(elapsedMilliseconds(since: raStart))
            ])
        }
        // B327 注记：lastCheckAt/lastErrorMessage 不收 stateLock——lastErrorMessage 是
        // @Published（锁内写=syncMain 死锁面，见 updateEnabledState 注记）；lastCheckAt
        // 节流误判最坏=多派发一次后台探测，非崩溃面。节流判定保持原形态。
        if !force, let lastCheckAt, Date().timeIntervalSince(lastCheckAt) < checkInterval {
            return
        }

        lastCheckAt = Date()
        lastErrorMessage = nil

        guard let yabaiPath = locateYabai() else {
            availability = .notInstalled
            canControlSpaces = false
            raResult = "not_installed"
            updateEnabledState()
            return
        }

        raResult = "dispatched"

        Task.detached(priority: .utility) { [weak self] in
            guard let self else { return }
            PerfMonitor.shared.beginSection("availability.refresh", fields: ["force": String(force)])
            let spacesResult = YabaiClient.run(arguments: ["-m", "query", "--spaces"])
            let saLoaded: Bool = (spacesResult?.exitCode == 0)
                ? self.checkScriptingAdditionLoaded(yabaiPath: yabaiPath)
                : false
            let probe = AvailabilityProbe(spacesResult: spacesResult, saLoaded: saLoaded, yabaiPath: yabaiPath)
            PerfMonitor.shared.endSection()

            await MainActor.run {
                self.applyAvailability(probe: probe)
            }
        }
    }

    /// B180：后台探测结果载体（跨隔离域传递，全值类型）。
    struct AvailabilityProbe {
        let spacesResult: ShellResult?
        let saLoaded: Bool
        let yabaiPath: String
    }

    /// 后台探测结果 → 主线程状态应用（原 refreshAvailability 的状态变更段原样搬移）。
    @MainActor
    // 覆盖批次 43：private → internal，供 Runner 直测四态状态应用（launch 失败 / SA 已载 /
    // SA 缺失 / 非零退出）；生产入口仍是 refreshAvailability 的后台回调，行为不变。
    func applyAvailability(probe: AvailabilityProbe) {
        let yabaiPath = probe.yabaiPath
        var raResult = "applied"
        defer {
            log("[SpaceController] applyAvailability finished", level: .debug, fields: [
                "result": raResult
            ])
        }
        guard let result = probe.spacesResult else {
            availability = .unavailable
            canControlSpaces = false
            lastErrorMessage = "Unable to launch yabai"
            raResult = "unavailable_launch"
            updateEnabledState()
            return
        }

        if result.exitCode == 0 {
            availability = .available
            if probe.saLoaded {
                canControlSpaces = true
                lastErrorMessage = nil
                raResult = "available_sa_loaded"
            } else {
                canControlSpaces = false
                lastErrorMessage = "yabai scripting-addition 未加载，跨工作区恢复功能受限。请在设置中加载 scripting-addition。"
                raResult = "available_sa_missing"
                attemptSilentSARecovery(yabaiPath: yabaiPath)
            }
            updateEnabledState()
        } else {
            availability = .unavailable
            canControlSpaces = false
            lastErrorMessage = Self.formatErrorMessage(stdout: result.stdout, stderr: result.stderr)
            raResult = "unavailable_exitcode"
            updateEnabledState()
        }
    }
}
