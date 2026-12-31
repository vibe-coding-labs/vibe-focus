// RemoteSpoolDrain.swift
// VibeFocus — 远程事件兜底通道（B171 建通道，B172 VPN 健壮性加固）：spool 落盘 + Mac 主动 SSH 拉取
//
// 背景：VPN/单向 NAT 场景下远程机器回程不可达——hook-config.json 里的 Mac 地址
// 从服务端路由不通（2026-09-12 真机实锤：001 的 config 指向 10.9.0.2，curl 三路
// 地址全 000），且 001/002 的 sshd hardening `AllowTcpForwarding no` 把 ssh -R
// 反向隧道也堵死。唯一不依赖网络拓扑、不依赖 sshd 转发策略、只依赖「Mac 能 SSH
// 到服务器」（用户跑 Claude Code 的前提本身）的通道 = 拉模式：
//   1. forwarder 直投失败 → 事件 JSON 落盘远程 ~/.vibefocus/spool/（原子改名）；
//   2. Mac 侧定时器逐主机 ssh exec 读走 spool（旧于阈值先删、批限量），
//      逐行回灌 ClaudeHookServer.handleHookRequest —— 与 HTTP 事件同一管线。
// 代价：事件延迟 ≤ 拉取间隔（秒级），换来 LAN/VPN/任何单向网络全场景可用。

import Foundation

// MARK: - 纯判定层（Runner 直测）

/// spool 拉取通道的纯函数族：主机规范化 / 对端地址解析 / 事件注册决策 /
/// 拉取命令构建 / 输出行解析 / ssh argv 构建。全部无 IO、无隔离，Runner 真身直测。
enum RemoteSpoolDrainLogic {

    /// ssh 目标规范化："user@host" 或 "host"。拒绝：空串、含空白、前导 `-`
    ///（防 ssh 选项注入——target 走 argv 不走 shell，但 `-oProxyCommand=...`
    /// 形态的注入必须在前端堵死）、多个 `@`、超长。
    static func normalizeHost(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              trimmed.count <= 255,
              !trimmed.hasPrefix("-"),
              !trimmed.contains(where: { $0.isWhitespace }),
              trimmed.filter({ $0 == "@" }).count <= 1
        else { return nil }
        return trimmed
    }

    /// GCDWebServer remoteAddressString → 对端 IP："ip:port" 取最后一个冒号前段，
    /// 裸 IP 原样返回（IPv6 形态 "::1:port" 同规则，够用于回环/局域网判定）。
    static func peerIP(fromRemoteAddress raw: String?) -> String? {
        guard let raw, !raw.isEmpty else { return nil }
        if let idx = raw.lastIndex(of: ":") {
            let ip = String(raw[raw.startIndex..<idx])
            return ip.isEmpty ? nil : ip
        }
        return raw
    }

    /// 主机不可达退避间隔（2026-09-28 审计批，纯函数）：
    /// 连续失败 streak 次后，下次拉取推迟 min(base·2^(streak-1), cap) 秒；
    /// streak=0（成功后/从未失败）返回 0（立即重试）。指数退避防「单主机持续
    /// 不可达时每 2s 轮询 × 10s ssh 超时 + 8s mux 重置空转四天 1.7 万次 fork」
    ///（192.168.1.90 实录，2026-09-25 起全程 timeout/spawn）。
    static func backoffDelay(failureStreak: Int, base: TimeInterval, cap: TimeInterval) -> TimeInterval {
        guard failureStreak > 0 else { return 0 }
        return min(base * pow(2.0, Double(failureStreak - 1)), cap)
    }

    /// 主机本次 tick 是否到期（纯函数）：无退避记录恒到期；退避到期时间已过即到期。
    static func isHostDue(nextAttemptAt: Date?, now: Date) -> Bool {
        guard let nextAttemptAt else { return true }
        return now >= nextAttemptAt
    }

    /// 直投事件顺路自注册 drain 主机的决策（纯函数）：
    /// 仅当「远程事件（有 machine_label）+ forwarder 上报的 ssh 用户与服务器 IP
    /// 齐全 + 事件 TCP 对端 == 上报的服务器 IP（防伪造/代理错位）」时，
    /// 注册 "\(sshUser)@\(sshServerIP)"。任一条件不满足返回 nil（不注册，无害）。
    static func registrationTarget(
        machineLabel: String?,
        sshUser: String?,
        sshServerIP: String?,
        peerIP peer: String?
    ) -> String? {
        guard let label = machineLabel, !label.isEmpty,
              let user = sshUser, !user.isEmpty,
              let serverIP = sshServerIP, !serverIP.isEmpty,
              let peer, !peer.isEmpty,
              peer == serverIP
        else { return nil }
        return normalizeHost("\(user)@\(serverIP)")
    }

    /// 远程侧拉取命令（用户登录 shell 执行；zsh/bash/sh 兼容，避免 glob 空匹配
    /// 差异用 find 而非 for）。行为：目录不存在建之；先删超龄文件（Mac 失联过久
    /// 的陈旧事件——恢复类事件过时已无意义）；按文件名（epoch 前缀=时间序）取
    /// 最旧一批，逐个 cat + 删（cat 失败不删，下轮重试），JSONL 输出。
    static func drainCommand(stalenessMinutes: Int, batchLimit: Int) -> String {
        """
        mkdir -p "$HOME/.vibefocus/spool" 2>/dev/null || exit 0
        cd "$HOME/.vibefocus/spool" || exit 0
        find . -maxdepth 1 -name '*.json' -mmin +\(stalenessMinutes) -delete 2>/dev/null
        find . -maxdepth 1 -name '*.json' 2>/dev/null | sort | head -n \(batchLimit) | while IFS= read -r f; do
          cat "$f" 2>/dev/null && printf '\\n' && rm -f "$f" 2>/dev/null
        done
        exit 0
        """
    }

    /// 拉取输出 → 事件载荷行。跳过空行（文件间分隔产生的双换行），只留首字符
    /// 为 `{` 的行——ssh 杂音/半截写入不进计数器（400 计数污染）。
    /// 行尾按空白+换行整体修剪（容忍 CRLF）。
    static func parseDrainedLines(_ stdout: String) -> [String] {
        stdout
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.hasPrefix("{") }
    }

    /// ssh argv（target 已过 normalizeHost；`--` 后置目标防选项注入双保险；
    /// BatchMode 免交互挂死；复用用户全局 ControlMaster mux——exec 毫秒级）。
    static func sshArguments(target: String, command: String) -> [String] {
        [
            "-o", "BatchMode=yes",
            "-o", "ConnectTimeout=6",
            "-o", "ServerAliveInterval=5",
            "-o", "ServerAliveCountMax=2",
            "--", target, command,
        ]
    }

    /// drain 超时后强制重置可疑 ControlMaster 的 argv（B172）。
    /// VPN 半开连接下死掉的 mux master 会让后续 exec 挂到 TCP keepalive
    ///（用户配置 15s×3≈45s）才自愈；`ssh -O exit` 立即清掉，下一 tick 走全新
    /// 连接。fire-and-forget：master 不存在/已死时该命令失败，无害。
    static func muxResetArguments(target: String) -> [String] {
        ["-o", "BatchMode=yes", "-o", "ConnectTimeout=5", "-O", "exit", "--", target]
    }
}

// MARK: - drain 主机注册表（UserDefaults 持久化）

/// drain 目标主机清单（"user@host" 数组，JSON 存 UserDefaults）。
/// 来源三通道：① 直投事件顺路自注册（registrationTarget，LAN 时期部署的主机
/// 永久记住）；② 设置页手动添加（VPN 先行部署场景的唯一入口）；③ 装机侧 defaults
/// 预置（自助闭环，不推给用户）。
enum RemoteSpoolHosts {
    static let hostsKey = "claudeHookRemoteHosts"

    static func loadHosts(defaults: UserDefaults = .standard) -> [String] {
        guard let raw = defaults.string(forKey: hostsKey),
              let data = raw.data(using: .utf8),
              let hosts = try? JSONDecoder().decode([String].self, from: data) else { return [] }
        return hosts.compactMap { RemoteSpoolDrainLogic.normalizeHost($0) }
    }

    static func saveHosts(_ hosts: [String], defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(hosts),
              let json = String(data: data, encoding: .utf8) else { return }
        defaults.set(json, forKey: hostsKey)
    }

    /// 注册（去重、保持插入序）。返回是否真的新增（供日志/去抖）。
    @discardableResult
    static func registerHost(_ raw: String, defaults: UserDefaults = .standard) -> Bool {
        guard let host = RemoteSpoolDrainLogic.normalizeHost(raw) else { return false }
        var hosts = loadHosts(defaults: defaults)
        guard !hosts.contains(host) else { return false }
        hosts.append(host)
        saveHosts(hosts, defaults: defaults)
        return true
    }

    static func removeHost(_ raw: String, defaults: UserDefaults = .standard) {
        var hosts = loadHosts(defaults: defaults)
        hosts.removeAll { $0 == raw }
        saveHosts(hosts, defaults: defaults)
    }
}

// MARK: - Mac 侧拉取器（定时 ssh exec 逐主机读 spool 回灌事件管线）

/// ssh 执行注入缝（B232）：默认真身 runProcess；Runner 测试注入假 runner
/// 零 fork 直驱 drain 生命周期（仓库 `runner:` 默认参数家法，与 ClaudeSessionLocator 同款）。
typealias SpoolProcessRunner = @Sendable (String, [String], TimeInterval) -> (exitCode: Int32, stdout: String, stderr: String)?

@MainActor
final class RemoteSpoolDrainer: ObservableObject {
    static let shared = RemoteSpoolDrainer()

    /// 进程执行缝：生产恒用默认真身；仅测试注入。
    var processRunner: SpoolProcessRunner = { executable, arguments, timeout in
        RemoteSpoolDrainer.runProcess(executable: executable, arguments: arguments, timeout: timeout)
    }

    struct HostStatus: Equatable {
        var lastDrainAt: Date?
        var lastEventCount: Int = 0
        var lastError: String?
        /// 连续失败连击（成功清零）——退避依据（2026-09-28 审计批）
        var failureStreak: Int = 0
        /// 退避到期时刻；nil = 立即可拉
        var nextAttemptAt: Date?
    }

    @Published private(set) var statuses: [String: HostStatus] = [:]

    static let pollInterval: TimeInterval = 2.0
    static let drainTimeout: TimeInterval = 10.0
    /// 退避参数（2026-09-28 审计批）：base=单次拉取的超时成本，cap=10 分钟。
    /// .90 类持续不可达主机稳态重试间隔收敛到 10 分钟（此前 ~12-20s 一轮 × 四天 1.7 万次）。
    static let backoffBaseSeconds: TimeInterval = drainTimeout
    static let backoffCapSeconds: TimeInterval = 600
    /// spool 陈旧阈值：容忍服务器时钟偏差与 Mac 离线数十分钚——事件仍有恢复
    /// 语义；再老（>1h）恢复目标大概率已失效，删。
    static let stalenessMinutes = 60
    static let batchLimit = 20
    /// B178：单 tick 回灌预算。回灌的每个事件都在主线程同步执行（UPS 归位实测
    /// 0.2~2.3s/个），一次回灌 20 个曾把主线程连占 31~66s（打字卡死实锤）——
    /// 分批回灌，剩余顺延到下个 tick（事件缓冲在内存 pendingReplay，不丢）。
    static let maxReplaysPerTick = 4

    private var timer: Timer?
    /// 测试观测缝（Linux 纯逻辑通道 / Runner）：轮询定时器是否在跑；不改生产行为。
    var isPolling: Bool { timer != nil }
    /// B232 internal 化（测试观测/复位；行为不变）
    var inFlight: Set<String> = []
    /// 已从远程 spool 取走、但超出本 tick 预算待回灌的事件（内存缓冲；app 退出即失，
    /// 与回灌中途崩溃的既有风险同级）。B232 internal 化（测试观测/复位；行为不变）。
    var pendingReplay: [String] = []

    /// 与 hook 服务同生命周期：启用且有注册主机才轮询；主机清单变化无需重启
    /// （tick 每轮现读注册表），仅启停边界需重调用。
    func applyPreferences() {
        let shouldRun = ClaudeHookPreferences.isEnabled && !RemoteSpoolHosts.loadHosts().isEmpty
        if shouldRun {
            guard timer == nil else { return }
            let t = Timer.scheduledTimer(withTimeInterval: Self.pollInterval, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in self?.tick() }
            }
            timer = t
            log("[RemoteSpoolDrainer] polling started", fields: [
                "hosts": RemoteSpoolHosts.loadHosts().joined(separator: ","),
                "intervalS": String(Self.pollInterval)
            ])
        } else {
            guard timer != nil else { return }
            timer?.invalidate()
            timer = nil
            log("[RemoteSpoolDrainer] polling stopped")
        }
    }

    /// 设置页「立即拉取」：确保在跑 + 立即 tick 一轮（force 绕过退避——用户显式
    /// 动作不该被后台退避挡住）。
    func drainNow() {
        applyPreferences()
        tick(force: true)
    }

    func tick(force: Bool = false) {
        // B178：上一批取回的事件还有积压时，本 tick 优先消化积压、不再发起新的
        // ssh 拉取——主线程每 tick 只背一份窗口作业，事件不丢（顺延处理）。
        if !pendingReplay.isEmpty {
            let budget = Array(pendingReplay.prefix(Self.maxReplaysPerTick))
            pendingReplay.removeFirst(min(Self.maxReplaysPerTick, pendingReplay.count))
            log("[RemoteSpoolDrainer] replaying deferred events", fields: [
                "count": String(budget.count),
                "stillPending": String(pendingReplay.count)
            ])
            Task { @MainActor [weak self] in
                await self?.replayDeferred(budget)
            }
            return
        }
        let now = Date()
        for host in RemoteSpoolHosts.loadHosts() where !inFlight.contains(host) {
            // 退避期主机跳过（force=设置页「立即拉取」旁路）；静默跳过不打日志
            // 噪音，退避进入/到期时刻已在 finishDrain 落账。
            guard force || RemoteSpoolDrainLogic.isHostDue(nextAttemptAt: statuses[host]?.nextAttemptAt, now: now) else { continue }
            startDrain(host: host)
        }
    }

    /// 积压回灌（与 finishDrain 同管线同 token 门；事件已离开远程 spool，只能
    /// 内存顺延不能丢弃）。
    func replayDeferred(_ lines: [String]) async {
        guard ClaudeHookPreferences.isEnabled else {
            log("[RemoteSpoolDrainer] deferred events dropped (hook disabled)", level: .warn, fields: [
                "count": String(lines.count)
            ])
            return
        }
        var headers: [String: String] = [:]
        if let token = ClaudeHookPreferences.authToken, !token.isEmpty {
            headers["X-VibeFocus-Token"] = token
        }
        PerfMonitor.shared.beginSection("spool.replay.deferred", fields: ["count": String(lines.count)])
        defer { PerfMonitor.shared.endSection() }
        for line in lines {
            _ = await ClaudeHookServer.shared.handleHookRequest(
                body: Data(line.utf8),
                query: [:],
                headers: headers,
                peerAddress: nil
            )
        }
    }

    func startDrain(host: String) {
        inFlight.insert(host)
        let command = RemoteSpoolDrainLogic.drainCommand(
            stalenessMinutes: Self.stalenessMinutes,
            batchLimit: Self.batchLimit
        )
        let arguments = RemoteSpoolDrainLogic.sshArguments(target: host, command: command)
        let timeout = Self.drainTimeout
        log("[RemoteSpoolDrainer] drain start", level: .debug, fields: ["host": host])
        // B232：主线程先捕获注入缝闭包值再下放后台（后台闭包不读 MainActor 隔离属性）
        let runner = processRunner
        DispatchQueue.global(qos: .utility).async {
            let result = runner("/usr/bin/ssh", arguments, timeout)
            if result == nil {
                // B172: 超时=连接疑似半开（VPN 撤销/切换常见）。强制重置共享
                // ControlMaster，防后续 exec 挂死等 TCP keepalive（~45s）。
                _ = runner(
                    "/usr/bin/ssh",
                    RemoteSpoolDrainLogic.muxResetArguments(target: host),
                    8.0
                )
            }
            Task { @MainActor [weak self] in
                await self?.finishDrain(host: host, result: result)
            }
        }
    }

    func finishDrain(host: String, result: (exitCode: Int32, stdout: String, stderr: String)?) async {
        inFlight.remove(host)
        var status = statuses[host] ?? HostStatus()
        defer { statuses[host] = status }

        guard let result else {
            status.lastDrainAt = Date()
            status.lastError = "ssh 超时或启动失败"
            status.failureStreak += 1
            let delay = RemoteSpoolDrainLogic.backoffDelay(
                failureStreak: status.failureStreak,
                base: Self.backoffBaseSeconds,
                cap: Self.backoffCapSeconds
            )
            status.nextAttemptAt = Date().addingTimeInterval(delay)
            log("[RemoteSpoolDrainer] drain failed (timeout/spawn)", level: .warn, fields: [
                "host": host,
                "failureStreak": String(status.failureStreak),
                "backoffSeconds": String(Int(delay))
            ])
            return
        }
        status.lastDrainAt = Date()
        // ssh 自身错误用 255；拉取命令恒 exit 0（空目录/无事件都正常）。
        if result.exitCode == 255 {
            status.lastError = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            if status.lastError?.isEmpty == true { status.lastError = "ssh exit 255" }
            status.failureStreak += 1
            let delay = RemoteSpoolDrainLogic.backoffDelay(
                failureStreak: status.failureStreak,
                base: Self.backoffBaseSeconds,
                cap: Self.backoffCapSeconds
            )
            status.nextAttemptAt = Date().addingTimeInterval(delay)
            log("[RemoteSpoolDrainer] drain unreachable", level: .debug, fields: [
                "host": host,
                "failureStreak": String(status.failureStreak),
                "backoffSeconds": String(Int(delay)),
                "stderr": String((status.lastError ?? "").prefix(200))
            ])
            return
        }
        status.lastError = nil
        status.failureStreak = 0
        status.nextAttemptAt = nil

        let events = RemoteSpoolDrainLogic.parseDrainedLines(result.stdout)
        status.lastEventCount = events.count
        guard !events.isEmpty else { return }
        log("[RemoteSpoolDrainer] drained events", fields: [
            "host": host,
            "count": String(events.count)
        ])

        // B172: 回灌前复核 hook 开关——关开关瞬间在途拉取的事件不再驱动
        // 窗口动作（事件已从 spool 取走，无法回滚；丢弃并在日志交代）。
        guard ClaudeHookPreferences.isEnabled else {
            log("[RemoteSpoolDrainer] drained events dropped (hook disabled mid-flight)", level: .warn, fields: [
                "host": host,
                "count": String(events.count)
            ])
            return
        }

        // B178：分批回灌——超预算部分顺延到 pendingReplay（下个 tick 优先消化）。
        // 单次回灌曾把主线程连占 31~66s（打字卡死实锤），预算制让主线程每 tick
        // 只背最多 maxReplaysPerTick 个事件的窗口作业。
        let budget = Array(events.prefix(Self.maxReplaysPerTick))
        let deferred = Array(events.dropFirst(Self.maxReplaysPerTick))
        if !deferred.isEmpty {
            pendingReplay.append(contentsOf: deferred)
            log("[RemoteSpoolDrainer] deferred events to next tick", level: .warn, fields: [
                "host": host,
                "deferred": String(deferred.count),
                "budget": String(budget.count)
            ])
        }

        var headers: [String: String] = [:]
        if let token = ClaudeHookPreferences.authToken, !token.isEmpty {
            headers["X-VibeFocus-Token"] = token
        }
        // 与 HTTP 事件同一管线（token 门/解码/分发/计数全同）；spool 通道
        // 已经过注册表信任边界（本机 ssh 凭据拉取），对端传 nil 走 local 分类，
        // 远程语义由 payload 自带 machine_label 驱动，与来源分类解耦。
        PerfMonitor.shared.beginSection("spool.replay", fields: ["host": host, "count": String(budget.count)])
        defer { PerfMonitor.shared.endSection() }
        for line in budget {
            _ = await ClaudeHookServer.shared.handleHookRequest(
                body: Data(line.utf8),
                query: [:],
                headers: headers,
                peerAddress: nil
            )
            // 让主队列插钥/UI 呼吸一拍——连续窗口作业之间主线程不再连续占用。
            await Task.yield()
        }
    }

    /// 管道 EOF grace（秒）；默认 1.0，仅测试注入缝。
    nonisolated(unsafe) static var drainGraceSeconds: TimeInterval = 1.0

    /// 管道排空判决：读线程在 grace 内全部 EOF（group 清空）→ true；超时 → false。
    /// 病态场景（孙进程继承写端不退）返回 false，调用方丢弃半截数据返回 nil。
    nonisolated static func drainWithinGrace(_ group: DispatchGroup, grace: TimeInterval) -> Bool {
        group.wait(timeout: .now() + grace) == .success
    }

    /// 退出后收尾判决 + 结果组装（runProcess 的尾段抽离，直测覆盖 grace 超时→nil
    /// 与正常组装两臂）。`drain` 注入：返回是否在 grace 内排空。
    nonisolated static func collectDrainedResult(
        grace: TimeInterval,
        drain: (TimeInterval) -> Bool,
        exitCode: Int32,
        outAccumulator: LockedDataAccumulator,
        errAccumulator: LockedDataAccumulator
    ) -> (exitCode: Int32, stdout: String, stderr: String)? {
        guard drain(grace) else { return nil }
        return (
            exitCode: exitCode,
            stdout: String(data: outAccumulator.value, encoding: .utf8) ?? "",
            stderr: String(data: errAccumulator.value, encoding: .utf8) ?? ""
        )
    }

    /// 进程执行：可读性边收边蓄（drain 输出可能超管道缓冲，exit 后再读会死锁
    /// 子进程），超时强杀返回 nil。
    nonisolated static func runProcess(
        executable: String,
        arguments: [String],
        timeout: TimeInterval
    ) -> (exitCode: Int32, stdout: String, stderr: String)? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments

        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe

        // 跨线程累积器（读线程写 / 本线程读）：锁守护，@unchecked Sendable 压掉闭包捕获告警。
        // 2026-12-30 第四十八轮修复（实锤 flaky）：旧实现用 readabilityHandler 攒块——
        // Linux corelibs 下大输出（70KB）12 连跑出现 count=24576（3×8KB 块后 handler
        // 不再回调）导致截断。改为 ShellRunner 同款并发 readDataToEndOfFile 读线程 +
        // DispatchGroup EOF 兜底：读与进程生命周期并发、无管道缓冲死锁、退出后 EOF
        // 立即到达；孙进程持写端的病理路径由 1s grace 兜底（语义与 ShellRunner 一致）。
        let outAccumulator = LockedDataAccumulator()
        let errAccumulator = LockedDataAccumulator()

        // 2026-12-29 修复（第四十七轮，与 ShellRunner 同族竞态）：terminationHandler 必须在
        // run() 之前安装，避免快命令在 run() 返回前退出导致 sem.wait 恒超时误 terminate。
        let sem = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in sem.signal() }
        do {
            try process.run()
        } catch {
            return nil
        }

        let drainGroup = DispatchGroup()
        for (pipe, acc) in [(outPipe, outAccumulator), (errPipe, errAccumulator)] {
            drainGroup.enter()
            DispatchQueue.global(qos: .utility).async {
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                acc.append(data)
                drainGroup.leave()
            }
        }

        if sem.wait(timeout: .now() + timeout) == .timedOut {
            process.terminate()
            return nil
        }
        // 退出后子进程写端关闭 → EOF 立即到达；grace 只为孙进程继承写端不退的
        // 病态场景兜底（超时语义与 ShellRunner 一致 = nil，不返回半截数据）。
        // 2026-12-31 第四十九轮：排空判决抽成 drainWithinGrace（可直测门控语义；
        // Linux corelibs Process 自身会等孙进程退出才回 terminationHandler，
        // 端到端造不出「已退出 + 管道仍被持写端」的组合，见 docs 说明）。
        return Self.collectDrainedResult(
            grace: drainGraceSeconds,
            drain: { drainGroup.wait(timeout: .now() + $0) == .success },
            exitCode: process.terminationStatus,
            outAccumulator: outAccumulator,
            errAccumulator: errAccumulator
        )
    }
}

/// 跨线程 Data 累积器（锁守护；runProcess 的 readabilityHandler 专用）。
final class LockedDataAccumulator: @unchecked Sendable {
    private let lock = NSLock()
    private var data = Data()

    func append(_ chunk: Data) {
        lock.lock()
        data.append(chunk)
        lock.unlock()
    }

    var value: Data {
        lock.lock()
        defer { lock.unlock() }
        return data
    }
}
