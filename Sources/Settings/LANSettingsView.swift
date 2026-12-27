import SwiftUI

/// Settings view for configuring LAN hook remote machine bindings.
struct LANSettingsView: View {
    @AppStorage(LANHookPreferences.lanModeKey) var lanMode = LANHookPreferences.defaultLanMode
    @State var remoteBindings: [String: UInt32?] = LANHookPreferences.remoteBindings
    @State var newMachineLabel = ""
    @State var remoteInstallMessage: String?
    @State var remoteInstallSucceeded = true
    // B171: spool 兜底拉取主机（VPN/单向网络下远程事件的唯一通道）
    @ObservedObject private var drainer = RemoteSpoolDrainer.shared
    @State var spoolHosts: [String] = RemoteSpoolHosts.loadHosts()
    @State var newSpoolHost = ""

    var body: some View {
        SettingsCard(
            title: "局域网 Hook",
            subtitle: "允许局域网内其他机器发送 Hook 事件到本机。",
            icon: "network"
        ) {
            SettingsRow(
                title: "局域网模式",
                detail: "开启后监听 0.0.0.0，允许局域网设备连接"
            ) {
                Toggle("", isOn: Binding(
                    get: { lanMode },
                    set: { newValue in
                        lanMode = newValue
                        LANHookPreferences.lanMode = newValue
                        if ClaudeHookPreferences.isEnabled {
                            ClaudeHookServer.shared.applyPreferences()
                        }
                    }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
            }

            if lanMode {
                lanDetailSection
            }

            Divider()

            spoolDrainSection
        }
    }

    /// B171: 远程主机兜底拉取（spool 通道）。直投不可达（VPN/单向 NAT）时远程
    /// 事件落盘服务器 ~/.vibefocus/spool/，本机定时 ssh 拉取回灌。主机清单来源：
    /// 直投事件自注册（LAN 时期自动记住）/ 此处手动添加 / 装机预置。
    private var spoolDrainSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("远程主机兜底拉取")
                    .font(.system(size: 13, weight: .medium))
                Spacer()
                Button("立即拉取") {
                    RemoteSpoolDrainer.shared.drainNow()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(spoolHosts.isEmpty)
            }

            HStack(spacing: 8) {
                Image(systemName: "arrow.down.circle")
                    .foregroundStyle(VibeColors.accent)
                    .font(.system(size: 12))
                Text("远程机器直投不可达（VPN、单向网络）时，事件暂存其 ~/.vibefocus/spool/，本机定时 SSH 拉取。添加运行 Claude Code 的远程机器（SSH 目标，如 user@host）。")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 4)

            if spoolHosts.isEmpty {
                Text("暂无远程主机（直投可达时会自动登记）")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            ForEach(spoolHosts, id: \.self) { host in
                HStack(spacing: 8) {
                    Image(systemName: "server.rack")
                        .foregroundStyle(.secondary)
                        .font(.system(size: 11))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(host)
                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                        spoolStatusText(for: host)
                    }

                    Spacer()

                    Button("删除") {
                        RemoteSpoolHosts.removeHost(host)
                        spoolHosts = RemoteSpoolHosts.loadHosts()
                        RemoteSpoolDrainer.shared.applyPreferences()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .foregroundStyle(VibeColors.danger)
                }
            }

            HStack {
                TextField("user@host", text: $newSpoolHost)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 220)
                    .font(.system(size: 12, design: .monospaced))
                Button("添加") {
                    if RemoteSpoolHosts.registerHost(newSpoolHost) {
                        spoolHosts = RemoteSpoolHosts.loadHosts()
                        RemoteSpoolDrainer.shared.applyPreferences()
                    }
                    newSpoolHost = ""
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(newSpoolHost.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(.top, 4)
        }
    }

    @ViewBuilder
    private func spoolStatusText(for host: String) -> some View {
        if let status = drainer.statuses[host] {
            if let error = status.lastError, !error.isEmpty {
                Text("拉取失败：\(error)")
                    .font(.system(size: 11))
                    .foregroundStyle(VibeColors.danger)
            } else if let at = status.lastDrainAt {
                let timeText = Self.drainTimeFormatter.string(from: at)
                Text(status.lastEventCount > 0
                     ? "上次拉取 \(timeText) · 取回 \(status.lastEventCount) 条"
                     : "上次拉取 \(timeText)")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private static let drainTimeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    private var lanDetailSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Divider()

            SettingsRow(
                title: "本机 LAN IP",
                detail: "远程机器的 hook-forwarder 需要指向此地址"
            ) {
                Text(LANHookPreferences.currentLANIP())
                    .font(.system(.body, design: .monospaced))
                    .foregroundColor(.secondary)
            }

            Divider()

            HStack {
                Text("远程机器映射")
                    .font(.system(size: 13, weight: .medium))
                Spacer()
                Button("刷新") {
                    remoteBindings = LANHookPreferences.remoteBindings
                }
                .buttonStyle(.borderless)
                .font(.system(size: 11))
            }

            remoteBindingsList

            addMachineRow

            Divider()

            remoteInstallSection

            Text("在远程机器的 ~/.vibefocus/hook-config.json 中添加 \"machine_label\": \"标签名\"")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var remoteBindingsList: some View {
        VStack(spacing: 8) {
            let sortedLabels = remoteBindings.keys.sorted()
            if sortedLabels.isEmpty {
                Text("暂无远程机器")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            ForEach(sortedLabels, id: \.self) { label in
                HStack(spacing: 8) {
                    Image(systemName: "desktopcomputer")
                        .foregroundStyle(.secondary)
                        .font(.system(size: 11))

                    Text(label)
                        .font(.system(size: 12, weight: .medium))

                    Spacer()

                    if let windowID = remoteBindings[label] ?? nil {
                        Text("窗口 \(windowID)")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                    } else {
                        Text("未映射")
                            .font(.system(size: 11))
                            .foregroundStyle(VibeColors.warning)
                    }

                    Button("映射当前窗口") {
                        mapCurrentWindow(for: label)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button("删除") {
                        var updated = remoteBindings
                        updated.removeValue(forKey: label)
                        remoteBindings = updated
                        LANHookPreferences.remoteBindings = updated
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .foregroundStyle(VibeColors.danger)
                }
            }
        }
    }

    private var addMachineRow: some View {
        HStack {
            TextField("machine_label", text: $newMachineLabel)
                .textFieldStyle(.roundedBorder)
                .frame(width: 180)
                .font(.system(size: 12))
            Button("添加") {
                let trimmed = newMachineLabel.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { return }
                let updated = LANHookPreferences.addingPlaceholder(label: trimmed, to: remoteBindings)
                if updated.index(forKey: trimmed) != nil, remoteBindings.index(forKey: trimmed) == nil {
                    remoteBindings = updated
                    LANHookPreferences.remoteBindings = updated
                }
                newMachineLabel = ""
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(newMachineLabel.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .padding(.top, 4)
    }

    private var remoteInstallSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("远程一键安装")
                    .font(.system(size: 13, weight: .medium))
                Spacer()
            }

            HStack(spacing: 8) {
                Image(systemName: "info.circle")
                    .foregroundStyle(VibeColors.accent)
                    .font(.system(size: 12))
                Text("复制以下命令，在运行 Claude Code / Codex 的远程机器终端执行即可（自动注册两家的 hooks）。")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 4)

            let lanIP = LANHookPreferences.currentLANIP()
            let installScript = ClaudeHookPreferences.generateRemoteInstallScript(host: lanIP)

            ScrollView {
                Text(installScript)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
            }
            .frame(maxHeight: 200)
            .background(
                RoundedRectangle(cornerRadius: VibeRadius.chip + 2, style: .continuous)
                    .fill(Color.primary.opacity(0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: VibeRadius.chip + 2, style: .continuous)
                    .strokeBorder(VibeColors.hairline, lineWidth: 1)
            )

            HStack(spacing: 12) {
                Button("复制安装命令") {
                    let lanIP = LANHookPreferences.currentLANIP()
                    let script = ClaudeHookPreferences.generateRemoteInstallScript(host: lanIP)
                    // P-INST-241: 复制远程安装命令到剪贴板耗时（NSPasteboard.clearContents + setString；设置 UI 按钮触发，currentLANIP P-INST-146/generateRemoteInstallScript 已单独计时；slow-op ≥5ms warn）。
                    let cisStart = Date()
                    let pb = NSPasteboard.general
                    pb.clearContents()
                    pb.setString(script, forType: .string)
                    let durMs = elapsedMilliseconds(since: cisStart)
                    if durMs >= 5 { log("[LANSettings] copy install cmd slow", level: .warn, fields: ["durationMs": String(durMs)]) }
                    remoteInstallMessage = "已复制到剪贴板（\(script.count) 字符）"
                    remoteInstallSucceeded = true
                }
                .buttonStyle(.vibeProminent)
                .controlSize(.small)

                Button("复制 curl 一行命令") {
                    let lanIP = LANHookPreferences.currentLANIP()
                    let script = ClaudeHookPreferences.generateRemoteInstallScript(host: lanIP)
                    let encoded = script.data(using: .utf8)?.base64EncodedString() ?? ""
                    let oneLiner = "echo '\(encoded)' | base64 -d | bash"
                    // P-INST-242: 复制 curl 一行命令到剪贴板耗时（NSPasteboard.clearContents + setString；设置 UI 按钮触发，base64 编码纯 CPU；slow-op ≥5ms warn）。
                    let clsStart = Date()
                    let pb = NSPasteboard.general
                    pb.clearContents()
                    pb.setString(oneLiner, forType: .string)
                    let durMs = elapsedMilliseconds(since: clsStart)
                    if durMs >= 5 { log("[LANSettings] copy oneliner slow", level: .warn, fields: ["durationMs": String(durMs)]) }
                    remoteInstallMessage = "已复制一行命令（\(oneLiner.count) 字符）"
                    remoteInstallSucceeded = true
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Spacer()
            }

            if let msg = remoteInstallMessage {
                Text(msg)
                    .font(.system(size: 12))
                    .foregroundStyle(remoteInstallSucceeded ? VibeColors.success : VibeColors.danger)
            }

            Text("注意：安装命令包含认证 Token，仅在可信网络中使用。卸载需在远程机器手动清理 ~/.vibefocus 及 ~/.claude/settings.json、~/.codex/hooks.json 中的 VibeFocus hook 条目。")
                .font(.system(size: 11))
                .foregroundStyle(VibeColors.warning)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func mapCurrentWindow(for label: String) {
        // P-INST-165: 远程绑定映射当前窗口耗时（captureFocusedWindowIdentity 4 AX P-INST-25 + LANHookPreferences.remoteBindings set CFPreferences 写 P-INST-145；设置 UI「映射当前窗口」按钮调用，AX 在副屏可阻塞）。
        #if PERF_INSTRUMENT
        let mcwStart = Date()
        defer {
            log("[LANSettings] mapCurrentWindow finished", level: .debug, fields: [
                "label": label,
                "durationMs": String(elapsedMilliseconds(since: mcwStart))
            ])
        }
        #endif
        guard let identity = WindowManager.shared.captureFocusedWindowIdentity() else {
            return
        }
        var updated = remoteBindings
        updated[label] = identity.windowID
        remoteBindings = updated
        LANHookPreferences.remoteBindings = updated
    }
}
