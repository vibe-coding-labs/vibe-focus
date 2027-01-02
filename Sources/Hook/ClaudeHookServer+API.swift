import AppKit
import Foundation
@preconcurrency import GCDWebServer

// Agent 命令 API（design-agent-access.md 通道②）：与 /claude/hook 并列挂在同一
// GCDWebServer 上，复用同一 token 门与绑定面（恒 127.0.0.1，不随 LAN 模式开放）。
// 判定全部在 AgentApiCore 纯函数层；本文件只做 HTTP 壳编排：
// token 门 → 端点匹配 → 分级授权门 → 参数解码 → 能力层调用 → 信封响应。
// 归因：所有写操作走 triggerSource="agent" / reason=.agentCommand，落既有审计链。

@MainActor
extension ClaudeHookServer {

    /// 注册全部 /api/v1/* 端点（静态路径，逐条 addHandler——无路径变量）。
    func registerAgentAPIRoutes(on webServer: GCDWebServer) {
        for endpoint in AgentApiEndpoint.all {
            webServer.addHandler(
                forMethod: endpoint.method,
                path: endpoint.path,
                request: GCDWebServerDataRequest.self,
                asyncProcessBlock: { [weak self] request, completionBlock in
                    Task { @MainActor in
                        guard let self else {
                            let r = GCDWebServerDataResponse(
                                data: AgentApiResponseBuilder.body(ok: false, code: "server_error", message: "server gone"),
                                contentType: "application/json"
                            )
                            r.statusCode = 500
                            completionBlock(r)
                            return
                        }
                        let bodyData = (request as? GCDWebServerDataRequest)?.data
                        let result = await self.handleAgentAPIRequest(
                            method: (request.method as NSString) as String,
                            path: request.path,
                            body: bodyData,
                            query: request.query ?? [:],
                            headers: request.headers,
                            peerAddress: request.remoteAddressString as String?
                        )
                        let response = GCDWebServerDataResponse(data: result.body, contentType: "application/json")
                        response.statusCode = result.statusCode
                        completionBlock(response)
                    }
                }
            )
        }
    }

    /// Agent API 总分发。返回 (HTTP 状态码, JSON body)。
    func handleAgentAPIRequest(
        method: String,
        path: String,
        body: Data?,
        query: [String: String],
        headers: [String: String],
        peerAddress: String? = nil
    ) async -> (statusCode: Int, body: Data) {
        // 命令面仅限本机回环（2026-09-26 安全批）：LAN 模式为远程 hook 事件把监听面
        // 开到 0.0.0.0，但 /api/v1 是主动控制面（动窗/建窗/改设置），绝不随 LAN 暴露
        // ——远程 Agent 走 SSH 隧道（design §5）。对端非回环一律 403（nil=进程内回环
        // 测试通道，放行）。
        if let peer = peerAddress, !Self.isLoopbackAddress(peer) {
            return (403, AgentApiResponseBuilder.body(
                ok: false, code: "loopback_only",
                message: "命令 API 仅限本机访问（远程请走 SSH 隧道）"))
        }
        // 与 hook 同一门：query token 或 X-VibeFocus-Token header。
        if Self.tokenGateRejected(query: query, headers: headers, expectedToken: configuredToken) {
            return (401, AgentApiResponseBuilder.body(ok: false, code: "unauthorized", message: "Missing or invalid API token"))
        }
        guard let endpoint = AgentApiEndpoint.match(method: method, path: path) else {
            return (404, AgentApiResponseBuilder.body(ok: false, code: "not_found", message: "Unknown API endpoint"))
        }
        let prefs = AgentAccessPreferences.snapshot()
        guard AgentAccessGate.isTierAllowed(endpoint.tier, prefs: prefs) else {
            return (403, AgentApiResponseBuilder.body(ok: false, code: AgentAccessGate.denialCode(prefs: prefs), message: "Agent access tier not enabled"))
        }
        // 写操作限流（审计收官台账核销项）：60s 滑动窗 30 次，防 token 泄露/失控
        // 循环把窗口折腾到天荒地老。放在分级授权之后——未授权的请求不消耗配额。
        if endpoint.method == "POST" {
            guard AgentWriteRateLimiter.registerWrite() else {
                return (429, AgentApiResponseBuilder.body(
                    ok: false, code: "rate_limited",
                    message: "写操作过于频繁（60 秒窗口内上限 \(AgentWriteRateLimiter.maxWrites) 次），稍后重试"))
            }
        }
        let json = AgentApiRequestDecoder.parseJSONObject(body) ?? [:]

        switch endpoint.path {
        case "\(AgentApiEndpoint.apiPrefix)/status":
            return (200, Self.buildStatusBody(prefs: prefs))
        case "\(AgentApiEndpoint.apiPrefix)/settings" where method == "GET":
            return (200, AgentApiResponseBuilder.body(ok: true, code: "ok", message: "",
                                                     data: AgentSettingsCatalog.readAll()))
        case "\(AgentApiEndpoint.apiPrefix)/settings" where method == "POST":
            return Self.handleSettingsWrite(json: json)
        case "\(AgentApiEndpoint.apiPrefix)/windows":
            return (200, Self.buildWindowsBody())
        case "\(AgentApiEndpoint.apiPrefix)/sessions":
            return (200, Self.buildSessionsBody())
        case "\(AgentApiEndpoint.apiPrefix)/snapshots":
            return (200, Self.buildSnapshotsBody())
        case "\(AgentApiEndpoint.apiPrefix)/windows/move-main":
            return await handleMoveMain(json: json)
        case "\(AgentApiEndpoint.apiPrefix)/windows/float":
            return handleFloat(json: json)
        case "\(AgentApiEndpoint.apiPrefix)/windows/focus":
            return handleFocus(json: json)
        case "\(AgentApiEndpoint.apiPrefix)/windows/layout":
            return handleLayout(json: json)
        case "\(AgentApiEndpoint.apiPrefix)/notify":
            return await handleNotify(json: json)
        case "\(AgentApiEndpoint.apiPrefix)/space/switch":
            return handleSpaceSwitch(json: json)
        case "\(AgentApiEndpoint.apiPrefix)/snapshots/capture":
            return await handleSnapshotCapture(json: json)
        case "\(AgentApiEndpoint.apiPrefix)/grid/create":
            return await handleGridCreate(json: json)
        case "\(AgentApiEndpoint.apiPrefix)/snapshots/restore":
            return await handleSnapshotRestore(json: json)
        // MARK: 气泡主题/样式自建·校验·导出·模板·列表（T3/T4，与 CLI/MCP 三通道共用 AgentBubbleApi）
        case "\(AgentApiEndpoint.apiPrefix)/bubble/themes" where method == "GET":
            return (200, AgentApiResponseBuilder.body(
                ok: true, code: "ok", message: "",
                data: AgentBubbleApi.listThemes(home: Self.bubbleHome())))
        case "\(AgentApiEndpoint.apiPrefix)/bubble/styles" where method == "GET":
            return (200, AgentApiResponseBuilder.body(
                ok: true, code: "ok", message: "",
                data: AgentBubbleApi.listStyles(home: Self.bubbleHome())))
        case "\(AgentApiEndpoint.apiPrefix)/bubble/theme/template" where method == "POST":
            return Self.handleBubbleTemplate(kind: .theme, json: json)
        case "\(AgentApiEndpoint.apiPrefix)/bubble/style/template" where method == "POST":
            return Self.handleBubbleTemplate(kind: .style, json: json)
        case "\(AgentApiEndpoint.apiPrefix)/bubble/theme/validate" where method == "POST":
            return Self.handleBubbleValidate(kind: .theme, json: json)
        case "\(AgentApiEndpoint.apiPrefix)/bubble/style/validate" where method == "POST":
            return Self.handleBubbleValidate(kind: .style, json: json)
        case "\(AgentApiEndpoint.apiPrefix)/bubble/theme/export" where method == "POST":
            return Self.handleBubbleExport(kind: .theme, json: json)
        case "\(AgentApiEndpoint.apiPrefix)/bubble/style/export" where method == "POST":
            return Self.handleBubbleExport(kind: .style, json: json)
        case "\(AgentApiEndpoint.apiPrefix)/bubble/theme/create" where method == "POST":
            return Self.handleBubbleCreate(kind: .theme, json: json)
        case "\(AgentApiEndpoint.apiPrefix)/bubble/style/create" where method == "POST":
            return Self.handleBubbleCreate(kind: .style, json: json)
        default:
            return (404, AgentApiResponseBuilder.body(ok: false, code: "not_found", message: "Unknown API endpoint"))
        }
    }

    // MARK: - L0 读 + 设置写

    /// GET 全量读已上收 AgentSettingsCatalog.readAll()（目录=唯一事实源）。

    /// POST /api/v1/settings —— 白名单设置写（独立授权 agentAllowSettingsWrite，默认关）。
    /// body：{"key":"...","value":...} 或 {"updates":[{...}, ...]}（1...50 项）。
    /// 每项独立成败：目录外键 400 settings_key_unknown、人属键 403 settings_key_readonly、
    /// 值非法 400 settings_value_invalid、未授权 403 settings_write_disabled。
    /// 应用统一走 AgentSettingsCatalog.apply（复用既有 update 链 + agent 归因日志）。
    static func handleSettingsWrite(json: [String: Any]) -> (statusCode: Int, body: Data) {
        guard AgentAccessPreferences.allowSettingsWrite else {
            return (403, AgentApiResponseBuilder.body(
                ok: false, code: "settings_write_disabled",
                message: "「允许 Agent 修改设置」开关未开启（设置页 Agent 接入）"))
        }
        var items: [[String: Any]] = []
        if let updates = json["updates"] as? [[String: Any]] {
            items = updates
        } else if let key = json["key"] as? String, let value = json["value"] {
            items = [["key": key, "value": value]]
        } else {
            return (400, AgentApiResponseBuilder.body(
                ok: false, code: "bad_request", message: "需要 key/value 或 updates 数组"))
        }
        guard !items.isEmpty, items.count <= 50 else {
            return (400, AgentApiResponseBuilder.body(
                ok: false, code: "bad_request", message: "updates 需 1...50 项"))
        }
        var results: [[String: Any]] = []
        var allOK = true
        var sawReadonly = false
        for item in items {
            guard let key = item["key"] as? String, item["value"] != nil else {
                allOK = false
                results.append(["key": "?", "ok": false, "error": "bad_request"])
                continue
            }
            var row: [String: Any] = ["key": key]
            if let error = AgentSettingsCatalog.apply(key: key, raw: item["value"]!) {
                allOK = false
                if error == "settings_key_readonly" { sawReadonly = true }
                row["ok"] = false
                row["error"] = error
            } else {
                row["ok"] = true
            }
            results.append(row)
        }
        let status = allOK ? 200 : (sawReadonly ? 403 : 400)
        let data: [String: Any] = ["results": results]
        return (status, AgentApiResponseBuilder.body(ok: allOK, code: allOK ? "applied" : "rejected",
                                                     message: "", data: data))
    }

    static func buildStatusBody(prefs: AgentAccessPreferences.Snapshot) -> Data {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
        let sessions = SessionActivityTracker.shared.activities.count
        let data: [String: Any] = [
            "version": version ?? "unknown",
            "agentAccess": [
                "enabled": prefs.enabled,
                "allowWindowOps": prefs.allowWindowOps,
                "allowCreateWindows": prefs.allowCreateWindows
            ],
            "hookServer": [
                "running": ClaudeHookServer.shared.isRunning,
                "port": ClaudeHookServer.shared.activePort ?? 0
            ],
            "accessibilityGranted": WindowManager.shared.hasAccessibilityPermission(),
            "sessionCount": sessions
        ]
        return AgentApiResponseBuilder.body(ok: true, code: "ok", message: "", data: data)
    }

    static func buildWindowsBody() -> Data {
        // 主屏唯一事实源（origin .zero 契约）；不再用 NSScreen.main（焦点屏）兜底。
        let mainScreen = CoordinateKit.primaryScreen?.frame
        let summaries = AgentWindowListing.summaries(
            from: cgWindowListAll(),
            mainScreenFrame: mainScreen,
            sessionLookup: { windowID in SessionWindowRegistry.shared.findState(windowID: windowID)?.sessionID }
        )
        let data: [String: Any] = [
            "count": summaries.count,
            "windows": summaries.map(AgentWindowListing.dictionary)
        ]
        return AgentApiResponseBuilder.body(ok: true, code: "ok", message: "", data: data)
    }

    static func buildSessionsBody() -> Data {
        let activities = SessionActivityTracker.shared.activities
        let rows: [[String: Any]] = activities
            .map { sessionID, activity -> [String: Any] in
                var row: [String: Any] = [
                    "sessionId": sessionID,
                    "lastEvent": activity.lastEvent.rawValue,
                    "lastAt": ISO8601DateFormatter().string(from: activity.at)
                ]
                if let state = SessionWindowRegistry.shared.binding(for: sessionID) {
                    row["windowId"] = state.windowID
                    if let app = state.appName { row["app"] = app }
                    if let title = state.title { row["title"] = title }
                    row["completed"] = state.isCompleted
                }
                return row
            }
            .sorted { ($0["lastAt"] as? String ?? "") > ($1["lastAt"] as? String ?? "") }
        let data: [String: Any] = ["count": rows.count, "sessions": rows]
        return AgentApiResponseBuilder.body(ok: true, code: "ok", message: "", data: data)
    }

    static func buildSnapshotsBody() -> Data {
        buildSnapshotsBody(snapshots: SessionRestoreController.shared.snapshotsForRefresh())
    }

    /// 快照列表信封（B351 测试缝）：列表来源参数化，生产包装取共享控制器；
    /// 注入假快照直测行字段与 ISO8601 时间格式，零存储写。
    static func buildSnapshotsBody(snapshots: [SessionRestoreSnapshot]) -> Data {
        let rows: [[String: Any]] = snapshots.map { snap in
            [
                "id": snap.id,
                "name": snap.name,
                "capturedAt": ISO8601DateFormatter().string(from: snap.capturedAt),
                "windowCount": snap.windows.count
            ]
        }
        let data: [String: Any] = ["count": rows.count, "snapshots": rows]
        return AgentApiResponseBuilder.body(ok: true, code: "ok", message: "", data: data)
    }

    // MARK: - L1 布局写

    func handleMoveMain(json: [String: Any]) async -> (Int, Data) {
        guard let windowID = AgentApiRequestDecoder.decodeWindowID(json) else {
            return (400, AgentApiResponseBuilder.body(ok: false, code: "bad_request", message: "windowId required"))
        }
        guard let identity = WindowManager.shared.findWindowByCGWindowID(windowID) else {
            return (404, AgentApiResponseBuilder.body(ok: false, code: "window_not_found", message: "No window with id \(windowID)"))
        }
        // 0.1.5 预算熔断：nil=作业超预算被熔断（挂死类），按移动失败诚实应答。
        let moved = (await WindowWorkExecutor.run {
            WindowManager.shared.moveWindowToMainScreen(
                identity: identity,
                reason: .agentCommand,
                sessionID: nil
            )
        }) ?? false
        if moved {
            return (200, AgentApiResponseBuilder.body(ok: true, code: "moved", message: "Window moved to main screen", data: ["windowId": windowID]))
        }
        return (409, AgentApiResponseBuilder.body(ok: false, code: "window_move_failed", message: "Failed to move window to main screen"))
    }

    func handleFloat(json: [String: Any]) -> (Int, Data) {
        guard let (windowID, on) = AgentApiRequestDecoder.decodeFloat(json) else {
            return (400, AgentApiResponseBuilder.body(ok: false, code: "bad_request", message: "windowId and boolean on required"))
        }
        // 显式 on/off 语义：query 当前态，已一致则 no-op；否则 toggle 一次。
        let info = SpaceController.shared.queryWindow(windowID: windowID)
        let currentlyFloating = info?.isFloating ?? false
        if currentlyFloating == on {
            return (200, AgentApiResponseBuilder.body(ok: true, code: "no_op", message: "Window already \(on ? "floating" : "tiled")", data: ["windowId": windowID, "floating": on]))
        }
        let outcome = SpaceController.shared.setWindowFloat(windowID, operationID: "agent-float-\(windowID)", knownWindowInfo: info)
        if outcome == .toggled {
            return (200, AgentApiResponseBuilder.body(ok: true, code: "toggled", message: "Window float \(on ? "on" : "off")", data: ["windowId": windowID, "floating": on]))
        }
        return (409, AgentApiResponseBuilder.body(ok: false, code: "float_failed", message: "Window not manageable by yabai (no AX reference or query failed)"))
    }

    func handleFocus(json: [String: Any]) -> (Int, Data) {
        guard let windowID = AgentApiRequestDecoder.decodeWindowID(json) else {
            return (400, AgentApiResponseBuilder.body(ok: false, code: "bad_request", message: "windowId required"))
        }
        let focused = SpaceController.shared.focusWindow(windowID, operationID: "agent-focus-\(windowID)")
        if focused {
            return (200, AgentApiResponseBuilder.body(ok: true, code: "focused", message: "Window focused", data: ["windowId": windowID]))
        }
        return (409, AgentApiResponseBuilder.body(ok: false, code: "focus_failed", message: "Failed to focus window"))
    }

    func handleLayout(json: [String: Any]) -> (Int, Data) {
        guard let action = AgentApiRequestDecoder.decodeLayout(json) else {
            let valid = LayoutAction.allCases.map(\.rawValue).joined(separator: ",")
            return (400, AgentApiResponseBuilder.body(ok: false, code: "bad_request", message: "preset must be one of: \(valid)"))
        }
        // 摆位语义作用于前台焦点窗（Rectangle 惯例，与热键/菜单一致）。
        let ok = WindowManager.shared.applyLayoutAction(action, triggerSource: "agent")
        if ok {
            return (200, AgentApiResponseBuilder.body(ok: true, code: "applied", message: "Layout \(action.rawValue) applied to focused window"))
        }
        return (409, AgentApiResponseBuilder.body(ok: false, code: "layout_failed", message: "Failed to apply layout (no focusable window or accessibility not granted)"))
    }

    func handleNotify(json: [String: Any]) async -> (Int, Data) {
        guard let (text, title) = AgentApiRequestDecoder.decodeNotify(json) else {
            return (400, AgentApiResponseBuilder.body(ok: false, code: "bad_request", message: "non-empty text (≤2000 chars) required"))
        }
        let content = HookNotificationContent(
            identifier: "agent-notify-\(UUID().uuidString.prefix(8))",
            title: title ?? "VibeFocus Agent",
            body: text
        )
        let posted = await UserNotificationPoster.shared.post(content)
        if posted {
            return (200, AgentApiResponseBuilder.body(ok: true, code: "posted", message: "Notification delivered"))
        }
        return (409, AgentApiResponseBuilder.body(ok: false, code: "notify_failed", message: "Notification not delivered (center unavailable or denied)"))
    }

    func handleSpaceSwitch(json: [String: Any]) -> (Int, Data) {
        guard let space = AgentApiRequestDecoder.decodeSpaceSwitch(json) else {
            return (400, AgentApiResponseBuilder.body(ok: false, code: "bad_request", message: "space (yabai index, 1-based int) required"))
        }
        let result = SpaceController.shared.switchToSpace(space, operationID: "agent-space-\(space)")
        switch result.outcome {
        case .noDrift:
            // 视角本就未被拖走 = 目标 space 已在前台（或查询失败保守放行）。
            return (200, AgentApiResponseBuilder.body(ok: true, code: "switched", message: "Space switch done", data: ["space": space]))
        case .refocused:
            return (200, AgentApiResponseBuilder.body(ok: true, code: "switched", message: "Space switched", data: ["space": space]))
        case .failed:
            return (409, AgentApiResponseBuilder.body(ok: false, code: "space_switch_failed", message: "Space switch failed (yabai unavailable or space not found)"))
        }
    }

    // MARK: - L2 建窗改局（capture 归 L1，restore 归 L2）

    func handleSnapshotCapture(json: [String: Any]) async -> (Int, Data) {
        // 2026-12-28 审查修复：name 存在但非法（非字符串/空串）时 decodeSnapshotCapture 返回 nil，
        // 旧实现当「未传 name」继续捕获默认名快照（agent 传错类型照样落库）。
        // 显式传了 name 字段却不合法 → 400 bad_request；完全省略 name 才用默认名。
        let name: String?
        if json["name"] != nil {
            guard let decoded = AgentApiRequestDecoder.decodeSnapshotCapture(json) else {
                return (400, AgentApiResponseBuilder.body(
                    ok: false, code: "bad_request",
                    message: "name must be a non-empty string"))
            }
            name = decoded
        } else {
            name = nil
        }
        let result = await SessionRestoreController.shared.captureCurrentLayout(name: name)
        if result.ok {
            return (200, AgentApiResponseBuilder.body(ok: true, code: "captured", message: result.message))
        }
        return (409, AgentApiResponseBuilder.body(ok: false, code: "capture_failed", message: result.message))
    }

    func handleGridCreate(json: [String: Any]) async -> (Int, Data) {
        // 2026-12-28 审查修复：非法 rows/cols（如 rows:0/9/非整数）decodeGridCreate 返回 nil，
        // 旧实现 `?? (nil, nil)` 把非法参数静默吞成「用默认网格偏好」并真建窗（agent 传错参数
        // 反而创建默认网格）。非法参数应 400 bad_request，不执行任何建窗。
        guard let params = AgentApiRequestDecoder.decodeGridCreate(json) else {
            return (400, AgentApiResponseBuilder.body(
                ok: false, code: "bad_request",
                message: "rows/cols must be integers in 1...8"))
        }
        let result = await TerminalGridController.shared.createGrid(rowsOverride: params.rows, colsOverride: params.cols)
        if result.ok {
            return (200, AgentApiResponseBuilder.body(ok: true, code: "grid_created", message: result.message))
        }
        return (409, AgentApiResponseBuilder.body(ok: false, code: "grid_create_failed", message: result.message))
    }

    func handleSnapshotRestore(json: [String: Any]) async -> (Int, Data) {
        // 同上：显式传了 id 字段但非法（空串/非字符串）→ 400，不落入「缺省=恢复最近一份」歧义路径。
        let id: String?
        if json["id"] != nil {
            guard let decoded = AgentApiRequestDecoder.decodeSnapshotRestore(json) else {
                return (400, AgentApiResponseBuilder.body(
                    ok: false, code: "bad_request",
                    message: "id must be a non-empty string"))
            }
            id = decoded
        } else {
            id = nil
        }
        let result = await SessionRestoreController.shared.restoreLayout(snapshotID: id)
        if result.ok {
            return (200, AgentApiResponseBuilder.body(ok: true, code: "restored", message: result.message))
        }
        return (409, AgentApiResponseBuilder.body(ok: false, code: "restore_failed", message: result.message))
    }

    // MARK: - 气泡主题/样式 HTTP 壳（T3）

    /// 气泡用户文件根目录：测试接缝 homeOverride 优先（主题/样式任一设置即生效）。
    static func bubbleHome() -> String {
        InputBubbleThemeFiles.homeOverride ?? InputBubbleStyleFiles.homeOverride ?? NSHomeDirectory()
    }

    /// 写类端点共用授权门（与 handleSettingsWrite 同文案同 code）。
    static func bubbleWriteDisabledResponse() -> (Int, Data) {
        (403, AgentApiResponseBuilder.body(
            ok: false, code: "settings_write_disabled",
            message: "「允许 Agent 修改设置」开关未开启（设置页 Agent 接入）"))
    }

    /// 能力层 payload 的业务成败 → HTTP 状态码（errors 非空或 ok=false 回 400 validation_failed）。
    static func bubblePayloadResponse(status: Int, payload: [String: Any]) -> (Int, Data) {
        let errors = payload["errors"] as? [String] ?? []
        let okFlag = payload["ok"] as? Bool ?? true
        if status >= 400 || !okFlag || !errors.isEmpty {
            return (status >= 400 ? status : 400, AgentApiResponseBuilder.body(
                ok: false, code: "validation_failed",
                message: errors.first ?? "气泡文档校验未通过", data: payload))
        }
        return (200, AgentApiResponseBuilder.body(
            ok: true, code: "ok", message: "", data: payload))
    }

    /// POST /api/v1/bubble/theme|style/template —— 输出可照抄的完整模板 JSON（3 套主题 / 2 套样式示例）。
    /// 与 validate/export/create 同受 allowSettingsWrite 门控（T4 三通道一致）；body 忽略。
    static func handleBubbleTemplate(
        kind: InputBubbleSpecAuthoring.Kind,
        json _: [String: Any]
    ) -> (Int, Data) {
        guard AgentAccessPreferences.allowSettingsWrite else { return bubbleWriteDisabledResponse() }
        return bubblePayloadResponse(status: 200, payload: AgentBubbleApi.template(kind: kind))
    }

    /// POST /api/v1/bubble/theme|style/validate
    static func handleBubbleValidate(
        kind: InputBubbleSpecAuthoring.Kind,
        json: [String: Any]
    ) -> (Int, Data) {
        guard AgentAccessPreferences.allowSettingsWrite else { return bubbleWriteDisabledResponse() }
        let home = bubbleHome()
        let decoded = AgentBubbleRequestDecoder.validateRecordData(json)
        guard decoded.ok else {
            return (400, AgentApiResponseBuilder.body(
                ok: false, code: "bad_request",
                message: "record/document 必须是 JSON 对象或数组"))
        }
        let payload: [String: Any]
        if decoded.present, let data = decoded.data {
            payload = AgentBubbleApi.validate(kind: kind, source: "api", data: data, home: home)
        } else {
            payload = AgentBubbleApi.validateUserFile(kind: kind, source: "api", home: home)
        }
        return bubblePayloadResponse(status: 200, payload: payload)
    }

    /// POST /api/v1/bubble/theme|style/export
    static func handleBubbleExport(
        kind: InputBubbleSpecAuthoring.Kind,
        json: [String: Any]
    ) -> (Int, Data) {
        guard AgentAccessPreferences.allowSettingsWrite else { return bubbleWriteDisabledResponse() }
        let home = bubbleHome()
        let idDecoded = AgentBubbleRequestDecoder.string(json, "id")
        let reportDecoded = AgentBubbleRequestDecoder.bool(json, "report", defaultValue: false)
        let recordDecoded = AgentBubbleRequestDecoder.exportRecordData(json)
        guard idDecoded.ok, reportDecoded.ok, recordDecoded.ok else {
            return (400, AgentApiResponseBuilder.body(
                ok: false, code: "bad_request",
                message: "参数形态非法：id 需为非空字符串、report 需为布尔、record 需为对象或数组"))
        }
        let payload = AgentBubbleApi.export(
            kind: kind, id: idDecoded.value, recordData: recordDecoded.data,
            report: reportDecoded.value, home: home)
        return bubblePayloadResponse(status: 200, payload: payload)
    }

    /// POST /api/v1/bubble/theme|style/create
    static func handleBubbleCreate(
        kind: InputBubbleSpecAuthoring.Kind,
        json: [String: Any]
    ) -> (Int, Data) {
        guard AgentAccessPreferences.allowSettingsWrite else { return bubbleWriteDisabledResponse() }
        let home = bubbleHome()
        let idDecoded = AgentBubbleRequestDecoder.string(json, "id")
        let nameDecoded = AgentBubbleRequestDecoder.string(json, "name")
        let fromDecoded = AgentBubbleRequestDecoder.string(json, "from")
        let setsDecoded = AgentBubbleRequestDecoder.sets(json)
        let recordDecoded = AgentBubbleRequestDecoder.createRecordData(json)
        guard idDecoded.ok, nameDecoded.ok, fromDecoded.ok, setsDecoded.ok, recordDecoded.ok else {
            return (400, AgentApiResponseBuilder.body(
                ok: false, code: "bad_request",
                message: "参数形态非法：id/name/from 需为字符串、sets 需为字符串数组、record 需为对象或数组"))
        }
        let result = AgentBubbleApi.create(
            kind: kind, id: idDecoded.value, name: nameDecoded.value,
            from: fromDecoded.value, sets: setsDecoded.value,
            recordData: recordDecoded.data, home: home)
        return bubblePayloadResponse(status: result.statusCode, payload: result.payload)
    }
}
