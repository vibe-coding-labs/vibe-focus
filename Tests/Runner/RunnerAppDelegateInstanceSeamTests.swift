import AppKit
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerAppDelegateInstanceSeamTests.swift
// B348：AppDelegate+Instance 三处注入缝直测（零弹窗、零 NSWorkspace.open、
// 零 terminate、零系统设置打开）：
// ①findExistingInstance(bundleID:runningApps:currentPID:)：无 bundle / 无匹配 /
//   同 bundle 他进程命中（路径与版本链透传）/ 当前进程自排除；
// ②applyApplicationIcon(icon:apply:)：无图标早退 / 有图标走落地闭包；
// ③enforceExpectedInstallLocation(environment:)：非 .app、开发白名单、预期路径
//   三臂合法早退；异常位置下「有候选→open 首个存在项」「无候选→不 open」，
//   两臂均弹框 + 诊断；
// ④promptAccessibilityIfNeeded(isGranted:)：已授权返回 false / 未授权返回 true。

final class InstallLocationSeamRecorder: @unchecked Sendable {
    var opened: [URL] = []
    var alerts: [(actual: String, expected: [String])] = []
    var diagnostics: [String] = []
}

extension RunnerHarness {
    func runAppDelegateInstanceSeamTests() {
        let ad = AppDelegate()

        // ===== ① findExistingInstance 匹配链 =====
        let current = NSRunningApplication.current
        let currentPID = ProcessInfo.processInfo.processIdentifier

        check("instanceSeam: 无 bundleID 返回 nil",
              ad.findExistingInstance(
                  bundleID: nil, runningApps: [current], currentPID: currentPID) == nil)
        check("instanceSeam: bundleID 无匹配返回 nil",
              ad.findExistingInstance(
                  bundleID: "com.example.vf-no-such-app",
                  runningApps: [current], currentPID: currentPID) == nil)

        // 用真实运行进程做候选（Runner 裸二进制无 bundle，无法自造 NSRunningApplication）。
        if let candidate = NSWorkspace.shared.runningApplications.first(where: {
            $0.bundleIdentifier != nil
                && $0.processIdentifier != currentPID
                && $0.bundleURL != nil
        }) {
            let info = ad.findExistingInstance(
                bundleID: candidate.bundleIdentifier,
                runningApps: [current, candidate],
                currentPID: currentPID)
            check("instanceSeam: 同 bundle 他进程命中且路径透传",
                  info?.app.processIdentifier == candidate.processIdentifier
                  && info?.path == candidate.bundleURL?.path)
            check("instanceSeam: 命中版本与 installedVersion 一致",
                  info?.version == ad.installedVersion(for: candidate))
            check("instanceSeam: 当前进程自身被排除",
                  ad.findExistingInstance(
                      bundleID: candidate.bundleIdentifier,
                      runningApps: [candidate],
                      currentPID: candidate.processIdentifier) == nil)
        } else {
            check("instanceSeam: 环境无他属运行进程（匹配臂留白）", true)
        }

        // ===== ② applyApplicationIcon 双态 =====
        var appliedIcons: [NSImage] = []
        ad.applyApplicationIcon(icon: nil, apply: { appliedIcons.append($0) })
        check("instanceSeam: 无图标早退不落地", appliedIcons.isEmpty)
        let icon = NSImage(size: NSSize(width: 8, height: 8))
        ad.applyApplicationIcon(icon: icon, apply: { appliedIcons.append($0) })
        check("instanceSeam: 有图标走落地闭包",
              appliedIcons.count == 1 && appliedIcons[0] === icon)

        // ===== ③ enforceExpectedInstallLocation 判定链 =====
        let rec = InstallLocationSeamRecorder()
        func makeEnv(
            path: String,
            expected: [String],
            devAllowed: Bool = false,
            existing: Set<String> = []
        ) -> InstallLocationEnvironment {
            InstallLocationEnvironment(
                bundleURL: URL(fileURLWithPath: path),
                expectedPaths: expected,
                isAllowedDevelopmentPath: { _ in devAllowed },
                fileExists: { existing.contains($0) },
                open: { rec.opened.append($0) },
                showAlert: { rec.alerts.append((actual: $0, expected: $1)) },
                diagnostics: { rec.diagnostics.append($0) }
            )
        }

        check("instanceSeam: 非 .app 位置合法",
              ad.enforceExpectedInstallLocation(environment: makeEnv(
                  path: "/tmp/VibeFocus",
                  expected: ["/Applications/VibeFocus.app"])) == true)
        check("instanceSeam: 开发白名单位置合法",
              ad.enforceExpectedInstallLocation(environment: makeEnv(
                  path: "/tmp/repo/dist/VibeFocus.app",
                  expected: ["/Applications/VibeFocus.app"],
                  devAllowed: true)) == true)
        check("instanceSeam: 预期路径命中合法",
              ad.enforceExpectedInstallLocation(environment: makeEnv(
                  path: "/Applications/VibeFocus.app",
                  expected: ["/Applications/VibeFocus.app"])) == true)
        check("instanceSeam: 三个合法分支零副作用",
              rec.opened.isEmpty && rec.alerts.isEmpty
                  && rec.diagnostics.isEmpty)

        // 异常位置 + 首个候选存在：open 首个存在项 + 弹框 + 诊断。
        check("instanceSeam: 异常位置拒绝启动",
              ad.enforceExpectedInstallLocation(environment: makeEnv(
                  path: "/tmp/elsewhere/VibeFocus.app",
                  expected: [
                      "/Users/x/Applications/VibeFocus.app",
                      "/Applications/VibeFocus.app"
                  ],
                  existing: ["/Applications/VibeFocus.app"])) == false)
        check("instanceSeam: 异常位置重定位首个存在候选",
              rec.opened.map(\.path) == ["/Applications/VibeFocus.app"])
        check("instanceSeam: 异常位置弹框并留诊断",
              rec.alerts.count == 1
                  && rec.alerts[0].actual == "/tmp/elsewhere/VibeFocus.app"
                  && rec.diagnostics == ["unexpected_location"])

        // 异常位置 + 无候选存在：不 open，仍弹框。
        rec.opened.removeAll()
        rec.alerts.removeAll()
        rec.diagnostics.removeAll()
        check("instanceSeam: 异常位置无候选仍拒绝",
              ad.enforceExpectedInstallLocation(environment: makeEnv(
                  path: "/tmp/elsewhere/VibeFocus.app",
                  expected: ["/Applications/VibeFocus.app"])) == false)
        check("instanceSeam: 无候选不触发重定位",
              rec.opened.isEmpty && rec.alerts.count == 1
                  && rec.diagnostics == ["unexpected_location"])

        // ===== ④ promptAccessibilityIfNeeded(isGranted:) 双态 =====
        check("instanceSeam: 已授权不提示",
              ad.promptAccessibilityIfNeeded(isGranted: true) == false)
        check("instanceSeam: 未授权返回需要提示",
              ad.promptAccessibilityIfNeeded(isGranted: false) == true)
    }
}
