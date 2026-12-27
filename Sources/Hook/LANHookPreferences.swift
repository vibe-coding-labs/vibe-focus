import Foundation

/// Manages LAN hook remote machine binding preferences and persistence.
enum LANHookPreferences {
    static let lanModeKey = "claudeHookLanMode"
    private static let remoteBindingsKey = "claudeHookRemoteBindings"

    static let defaultLanMode = false

    static var lanMode: Bool {
        get {
            // P-INST-144: lanMode UserDefaults 读耗时（CFPreferences 同步读；hook server 启动 ClaudeHookServer:105 bindToLocalHost 决策 + HookScriptGenerator/HookInstaller config 生成 + 设置 UI 读取；首次访问可能阻塞）。
            let lmgStart = Date()
            let value = UserDefaults.standard.object(forKey: lanModeKey) as? Bool ?? defaultLanMode
            log("[LANHookPreferences] lanMode get finished", level: .debug, fields: [
                "durationMs": String(elapsedMilliseconds(since: lmgStart)),
                "value": String(value)
            ])
            return value
        }
        set {
            // P-INST-144: lanMode UserDefaults 写耗时（CFPreferences 同步写；LANSettingsView Toggle didSet 写）。
            let lmsStart = Date()
            UserDefaults.standard.set(newValue, forKey: lanModeKey)
            log("[LANHookPreferences] lanMode set finished", level: .debug, fields: [
                "durationMs": String(elapsedMilliseconds(since: lmsStart))
            ])
        }
    }

    /// 持久化 active 映射为 JSON string 到 UserDefaults（getter 迁移写回与 setter 共用）。
    private static func persistBindings(_ active: [String: UInt32]) {
        if let data = try? JSONEncoder().encode(active),
           let jsonStr = String(data: data, encoding: .utf8) {
            UserDefaults.standard.set(jsonStr, forKey: remoteBindingsKey)
        }
    }

    /// 旧格式（UserDefaults dictionary，Int/UInt32 混态）→ 绑定映射解析。
    /// B83 测试缝提纯：逻辑原内联在 remoteBindings getter 的迁移分支；非数值垃圾值跳过。
    /// 2026-12-27 T2 修复：负 Int / 超 UInt32 范围的 Int 此前直接 UInt32(id) —— Swift
    /// 整数转换触发 Fatal error（SIGILL，legacy UserDefaults 被垃圾值写坏即整进程崩）。
    /// 现在越界值按「非数值垃圾值跳过」同口径丢弃（窗口 ID 恒非负）。
    static func parseLegacyBindings(from raw: [String: Any]) -> [String: UInt32?] {
        var result: [String: UInt32?] = [:]
        for (key, value) in raw {
            if let id = value as? UInt32 {
                result[key] = id
            } else if let id = value as? Int, id >= 0, id <= Int(UInt32.max) {
                result[key] = UInt32(id)
            }
        }
        return result
    }

    /// 「添加机器」按钮的纯语义：新 label 不存在时写入「已添加未选窗」占位
    ///（Optional.none 槽位必须用 updateValue(nil) 落槽；字典下标赋 nil 是删键，
    /// 旧实现因此添加按钮点了列表不长行）。已存在 label 时原样返回（去重）。
    /// 2026-12-27 T2 修复（真缺陷）：旧 UI 用 `updated[trimmed] = nil` 永远无效。
    static func addingPlaceholder(label: String, to existing: [String: UInt32?]) -> [String: UInt32?] {
        var updated = existing
        if updated[label] == nil {
            updated.updateValue(nil, forKey: label)
        }
        return updated
    }

    /// 远程机器 → 窗口ID 映射, 格式: ["machine-label": windowID]
    /// windowID 为 nil 表示已添加但尚未选择窗口
    /// 序列化为 JSON string 存入 UserDefaults
    static var remoteBindings: [String: UInt32?] {
        get {
            // T2（2026-12-27）注：持久化口径 active 映射（nil 占位不落盘，既有 Runner
            // 断言「set 后 nil 条目不落盘」锁定）——设置页「已添加未选窗」占位只活在
            // 当前会话；映射当前窗口后即写入真实 windowID 并持久化。
            // P-INST-145: remoteBindings UserDefaults 读耗时（string(forKey:) + JSONDecoder.decode / dictionary(forKey:) 旧格式迁移 + 可能触发写回 set；hook remote 事件路径 HookEventHandler+Remote:19 activeRemoteBindings 委托 + 设置 UI 读取）。
            #if PERF_INSTRUMENT
            let rbgStart = Date()
            defer {
                log("[LANHookPreferences] remoteBindings get finished", level: .debug, fields: [
                    "durationMs": String(elapsedMilliseconds(since: rbgStart))
                ])
            }
            #endif
            if let jsonStr = UserDefaults.standard.string(forKey: remoteBindingsKey),
               let data = jsonStr.data(using: .utf8),
               let decoded = try? JSONDecoder().decode([String: UInt32].self, from: data) {
                return decoded.mapValues { Optional($0) }
            }
            guard let raw = UserDefaults.standard.dictionary(forKey: remoteBindingsKey) else { return [:] }
            // 旧格式迁移写回（经辅助函数直接持久化，避免 getter 内访问自身）
            let result = parseLegacyBindings(from: raw)
            if !result.isEmpty {
                persistBindings(result.compactMapValues { $0 })
            }
            return result
        }
        set {
            // P-INST-145: remoteBindings UserDefaults 写耗时（JSONEncoder.encode + CFPreferences 同步写；设置 UI bind/unbind/remap 写）。
            #if PERF_INSTRUMENT
            let rbsStart = Date()
            defer {
                log("[LANHookPreferences] remoteBindings set finished", level: .debug, fields: [
                    "durationMs": String(elapsedMilliseconds(since: rbsStart))
                ])
            }
            #endif
            persistBindings(newValue.compactMapValues { $0 })
        }
    }

    /// 获取所有已映射窗口的绑定（过滤掉 nil 值）
    static var activeRemoteBindings: [String: UInt32] {
        remoteBindings.compactMapValues { $0 }
    }

    /// 获取本机对外可直达的 LAN IPv4 地址。
    /// 选择规则（B73）：优先 en0，其次其它物理网卡族 enX；排除 loopback 与
    /// utun/awdl 等 VPN/虚拟口（那些地址局域网对端不可达）；无合格候选 → 127.0.0.1。
    /// 旧行为硬编码只认 en0——Wi-Fi 不在 en0 的机器会拿到 127.0.0.1，
    /// 设置页显示与远程安装脚本随之失效。
    static func currentLANIP() -> String {
        // P-INST-146: 本机 en0 IPv4 地址查询耗时（getifaddrs 链表遍历 + getnameinfo 反向解析 syscall + freeifaddrs；LANSettingsView 显示调用）。
        #if PERF_INSTRUMENT
        let clipStart = Date()
        defer {
            log("[LANHookPreferences] currentLANIP finished", level: .debug, fields: [
                "durationMs": String(elapsedMilliseconds(since: clipStart))
            ])
        }
        #endif
        return selectLANIP(from: collectIPv4Candidates()) ?? "127.0.0.1"
    }

    /// 本机全部 IPv4 候选（interface, ip）——getifaddrs 遍历的 IO 薄壳，
    /// currentLANIP 与 orderedAddressCandidates 共用。
    static func collectIPv4Candidates() -> [(interface: String, ip: String)] {
        var candidates: [(interface: String, ip: String)] = []
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr else { return [] }
        defer { freeifaddrs(ifaddr) }
        for ptr in sequence(first: firstAddr, next: { $0.pointee.ifa_next }) {
            let interface = ptr.pointee
            guard interface.ifa_addr != nil,
                  interface.ifa_addr.pointee.sa_family == UInt8(AF_INET) else { continue }
            let name = String(cString: interface.ifa_name)
            var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(interface.ifa_addr, socklen_t(interface.ifa_addr.pointee.sa_len),
                              &hostname, socklen_t(hostname.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
            candidates.append((name, String(cString: hostname)))
        }
        return candidates
    }

    /// 本机对外可达地址候选序（B170）：物理网卡族（en0 → 其余 enX）在前，
    /// VPN/虚拟口（utun/bridge 等）殿后；排除 loopback/链路本地/198.18 fake-IP
    /// 段/未指定地址，按 IP 去重保序。
    /// 背景：Mac 换网段后 en0 地址对远程机不可达、VPN 隧道地址反而可达——
    /// 单一 host 字段无法同时覆盖两种拓扑，远程转发器按候选序逐个试连。
    static func orderedAddressCandidates(from candidates: [(interface: String, ip: String)]) -> [String] {
        let physical = candidates.filter { $0.interface.hasPrefix("en") }
        let orderedCandidates = physical.filter { $0.interface == "en0" }
            + physical.filter { $0.interface != "en0" }
            + candidates.filter { !$0.interface.hasPrefix("en") }
        var seen = Set<String>()
        var result: [String] = []
        for candidate in orderedCandidates {
            let ip = candidate.ip
            let excluded = ip.hasPrefix("127.") || ip.hasPrefix("169.254.")
                || ip.hasPrefix("198.18.") || ip.hasPrefix("0.")
            if excluded { continue }
            if seen.insert(ip).inserted { result.append(ip) }
        }
        return result
    }

    /// 生产入口：实时枚举本机地址并给出候选序。
    static func orderedAddressCandidates() -> [String] {
        orderedAddressCandidates(from: collectIPv4Candidates())
    }

    /// 从 IPv4 候选（interface, ip）中选出对外 LAN IP 的纯判定：
    /// en0 最优先 → 其它 enX → 无合格候选返回 nil（调用方回退 127.0.0.1）。
    /// loopback 与非 en 前缀（utun/awdl/llw/bridge 等虚拟口）不参与。
    static func selectLANIP(from candidates: [(interface: String, ip: String)]) -> String? {
        let lan = candidates.filter { $0.interface.hasPrefix("en") && !$0.ip.hasPrefix("127.") }
        if let en0 = lan.first(where: { $0.interface == "en0" }) {
            return en0.ip
        }
        return lan.first?.ip
    }
}
