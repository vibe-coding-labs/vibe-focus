import AppKit
import ApplicationServices.HIServices
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerHookTestAndAXReadTests.swift — 覆盖率批次 26（B257）：
// ①HookTest 静态纯函数（makeTestHookPayload/buildHookRequest/hookResponseVerdict）；
// ②AXRead 失败分支补齐（windowHandle/windowNumber/title/isAttributeSettable 无授权→nil/false）；
// ③locateYabai 转发（YabaiClient.yabaiPath 缓存主路径）。

extension RunnerHarness {
    func runHookTestAndAXReadTests() {
        // MARK: A. makeTestHookPayload：三字段契约
        let payload = SettingsView.makeTestHookPayload(event: "Stop", sessionID: "b257-s")
        check("hookTest: payload 三字段（event/session_id/source=test-ui）",
              payload == ["event": "Stop", "session_id": "b257-s", "source": "test-ui"])

        // MARK: B. buildHookRequest：URL/方法/头/body 构造
        do {
            let request = try SettingsView.buildHookRequest(
                port: 39277, endpoint: "/hook",
                payload: ["event": "Stop"], token: "b257-token")
            check("hookTest: buildHookRequest URL/方法/Content-Type",
                  request.url?.absoluteString == "http://127.0.0.1:39277/hook"
                  && request.httpMethod == "POST"
                  && request.value(forHTTPHeaderField: "Content-Type") == "application/json")
            check("hookTest: token 头透传",
                  request.value(forHTTPHeaderField: "X-VibeFocus-Token") == "b257-token")
        } catch {
            check("hookTest: buildHookRequest 合法输入不抛错", false)
        }

        // MARK: C. hookResponseVerdict：三态裁决
        let okResponse = HTTPURLResponse(url: URL(string: "http://127.0.0.1/hook")!,
                                         statusCode: 200, httpVersion: nil, headerFields: nil)
        let failResponse = HTTPURLResponse(url: URL(string: "http://127.0.0.1/hook")!,
                                           statusCode: 401, httpVersion: nil, headerFields: nil)
        if case .success = SettingsView.hookResponseVerdict(response: okResponse, data: nil) {
            check("hookTest: 200 → success", true)
        } else {
            check("hookTest: 200 → success", false)
        }
        if case .failure(let err) = SettingsView.hookResponseVerdict(response: failResponse,
                                                                     data: Data("unauthorized".utf8)) {
            check("hookTest: 401 → failure 携带状态码与响应体",
                  (err as NSError).code == 401
                  && err.localizedDescription.contains("401")
                  && err.localizedDescription.contains("unauthorized"))
        } else {
            check("hookTest: 401 → failure 携带状态码与响应体", false)
        }
        if case .failure = SettingsView.hookResponseVerdict(response: nil, data: nil) {
            check("hookTest: 非 HTTP response → failure", true)
        } else {
            check("hookTest: 非 HTTP response → failure", false)
        }

        // MARK: C2. sendHookRequest 传输失败臂：无监听端口 → URLSession 报错 →
        // completion(.failure)。只连 127.0.0.1:1，不触真实 hook server。
        final class FailureFlag: @unchecked Sendable { var value = false }
        let failureFlag = FailureFlag()
        let sem = DispatchSemaphore(value: 0)
        SettingsView.sendHookRequest(
            port: 1, endpoint: "/hook",
            payload: ["event": "Stop"], token: nil
        ) { result in
            if case .failure = result { failureFlag.value = true }
            sem.signal()
        }
        _ = sem.wait(timeout: .now() + 10)
        check("hookTest: 连接失败走 completion(.failure)", failureFlag.value)

        // MARK: C3. 非法 URL 臂：负端口 → URL(string:) 返回 nil →
        // buildHookRequest 抛 Invalid URL（SettingsView+HookTest.swift:140）→
        // sendHookRequest 在 dataTask 之前同步走 catch 的 completion(.failure)（:101-102）。
        // 全程不发网络：请求在构造阶段即失败。
        // 实测（macos-latest，Swift 6 Foundation）：路径里的空格/裸 %/控制字符都会被
        // 百分号编码成合法 URL，只有 authority 的非数字端口（如 :−1）才令 URL 构造失败。
        // 仍保留少量候选逐个尝试，避免未来 Foundation 版本收紧/放宽后单点失配。
        do {
            var invalidPort: Int?
            var buildError: NSError?
            for candidate in [-1, -2, 39_277] {
                let endpoint = candidate < 0 ? "/hook" : "/hook%"
                do {
                    _ = try SettingsView.buildHookRequest(
                        port: candidate, endpoint: endpoint, payload: [:], token: nil)
                } catch {
                    invalidPort = candidate
                    buildError = error as NSError
                    break
                }
            }
            check("hookTest: 非法端口 → buildHookRequest 抛 Invalid URL",
                  buildError?.domain == "VibeFocus" && buildError?.code == -1)

            if let port = invalidPort {
                final class InvalidURLFlag: @unchecked Sendable { var error: Error? }
                let invalidFlag = InvalidURLFlag()
                SettingsView.sendHookRequest(
                    port: port, endpoint: port < 0 ? "/hook" : "/hook%",
                    payload: [:], token: nil
                ) { result in
                    if case .failure(let error) = result { invalidFlag.error = error }
                }
                check("hookTest: 非法 URL → sendHookRequest 同步失败回调",
                      (invalidFlag.error as NSError?)?.code == -1)
            } else {
                check("hookTest: 非法 URL → sendHookRequest 同步失败回调", false)
            }
        }

        // MARK: D. AXRead 失败分支补齐（无授权 CLI 进程，systemWide 元素恒 nil/false）
        let wm = WindowManager.shared
        let systemWide = AXUIElementCreateSystemWide()
        check("axRead: windowHandle 无授权 → nil", wm.windowHandle(for: systemWide) == nil)
        check("axRead: windowNumber 无授权 → nil", wm.windowNumber(for: systemWide) == nil)
        check("axRead: title 无授权 → nil", wm.title(of: systemWide) == nil)
        check("axRead: isAttributeSettable 无授权 → false",
              wm.isAttributeSettable(systemWide, attribute: kAXTitleAttribute as String) == false)

        // MARK: E. locateYabai：YabaiClient.yabaiPath 缓存主路径转发
        if let path = SpaceController.shared.locateYabai() {
            check("locateYabai: 返回绝对路径", path.hasPrefix("/") && path.hasSuffix("yabai"))
        } else {
            check("locateYabai: 无 yabai 环境合法 nil", true)
        }
    }
}
