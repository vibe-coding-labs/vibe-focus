// Tests/Runner/RunnerAgentAccessTests.swift — Agent 接入纯判定层直测（design-agent-access.md）
// 覆盖：AgentAccessGate 授权矩阵、AgentApiEndpoint 路由表与分级语义、
// AgentApiRequestDecoder 参数钳制、AgentWindowListing 感知列表构建、
// AgentCLIRouter 解析 / AgentCLIExitCode 退出码、MCPProtocol JSON-RPC 路由与工具调用。
// IO（HTTP 壳/curl/stdio 循环）归真机 E2E；渲染走 body 求值（B255 先例）。

import AppKit
import CoreGraphics
import Foundation
@testable import VibeFocusKit

extension RunnerHarness {
    func runAgentAccessTests() {

        // ===== A. 授权门矩阵（总开关 × 子开关 × 三级） =====
        do {
            let off = AgentAccessPreferences.Snapshot(enabled: false, allowWindowOps: false, allowCreateWindows: false)
            let l0 = AgentAccessPreferences.Snapshot(enabled: true, allowWindowOps: false, allowCreateWindows: false)
            let l1 = AgentAccessPreferences.Snapshot(enabled: true, allowWindowOps: true, allowCreateWindows: false)
            let l2 = AgentAccessPreferences.Snapshot(enabled: true, allowWindowOps: true, allowCreateWindows: true)

            check("gate: 总开关关→L0 读也拒", !AgentAccessGate.isTierAllowed(.read, prefs: off))
            check("gate: 总开关关→拒绝码 agent_access_disabled", AgentAccessGate.denialCode(prefs: off) == "agent_access_disabled")
            check("gate: 只开总开关→L0 放行", AgentAccessGate.isTierAllowed(.read, prefs: l0))
            check("gate: 只开总开关→L1 拒", !AgentAccessGate.isTierAllowed(.windowOps, prefs: l0))
            check("gate: 只开总开关→L2 拒", !AgentAccessGate.isTierAllowed(.createWindows, prefs: l0))
            check("gate: 只开总开关→拒绝码 agent_writes_disabled", AgentAccessGate.denialCode(prefs: l0) == "agent_writes_disabled")
            check("gate: 开 L1→L1 放行", AgentAccessGate.isTierAllowed(.windowOps, prefs: l1))
            check("gate: 开 L1→L2 仍拒", !AgentAccessGate.isTierAllowed(.createWindows, prefs: l1))
            check("gate: 开 L1 缺 L2→拒绝码 create_windows_disabled", AgentAccessGate.denialCode(prefs: l1) == "create_windows_disabled")
            check("gate: 开 L2 缺 L1→拒绝码 window_ops_disabled", AgentAccessGate.denialCode(prefs: AgentAccessPreferences.Snapshot(enabled: true, allowWindowOps: false, allowCreateWindows: true)) == "window_ops_disabled")
            check("gate: L1+L2 全开→L2 放行", AgentAccessGate.isTierAllowed(.createWindows, prefs: l2))
            check("gate: 子开关不越总开关（关总开+开 L2）", !AgentAccessGate.isTierAllowed(.read, prefs: AgentAccessPreferences.Snapshot(enabled: false, allowWindowOps: true, allowCreateWindows: true)))
        }

        // ===== B. 端点路由表与分级语义 =====
        do {
            check("routes: 共 25 端点", AgentApiEndpoint.all.count == 25)
            let combos = AgentApiEndpoint.all.map { "\($0.method) \($0.path)" }
            check("routes: 无重复 method+path", Set(combos).count == combos.count)
            check("routes: 全部走 /api/v1 前缀", AgentApiEndpoint.all.allSatisfy { $0.path.hasPrefix("/api/v1/") })
            let gets = AgentApiEndpoint.all.filter { $0.method == "GET" }
            check("routes: GET 全为 L0 读", gets.count == 7 && gets.allSatisfy { $0.tier == .read })
            let l2paths = AgentApiEndpoint.all.filter { $0.tier == .createWindows }.map(\.path)
            check("routes: L2 恰为 grid/create 与 snapshots/restore", Set(l2paths) == ["/api/v1/grid/create", "/api/v1/snapshots/restore"])
            check("routes: 其余 POST 全为 L1", AgentApiEndpoint.all.filter { $0.method == "POST" && $0.tier == .windowOps }.count == 7)
            check("routes: POST settings 独立授权（tier=read 走总开关门，写授权在 handler）",
                  AgentApiEndpoint.match(method: "POST", path: "/api/v1/settings")?.tier == .read)
            // T3/T4 气泡能力端点：GET 两列表为 L0 读；8 个 POST（模板/校验/导出/自建）tier=read（写授权在 handler）
            let bubbleGETs = ["/api/v1/bubble/themes", "/api/v1/bubble/styles"]
            let bubbleGETOK = bubbleGETs.allSatisfy {
                AgentApiEndpoint.match(method: "GET", path: $0)?.tier == .read
            }
            check("routes: bubble GET themes/styles 均入表且为 L0 读", bubbleGETOK)
            let bubblePOSTs = ["/api/v1/bubble/theme/template", "/api/v1/bubble/style/template",
                               "/api/v1/bubble/theme/validate", "/api/v1/bubble/style/validate",
                               "/api/v1/bubble/theme/export", "/api/v1/bubble/style/export",
                               "/api/v1/bubble/theme/create", "/api/v1/bubble/style/create"]
            let bubblePOSTOK = bubblePOSTs.allSatisfy { path in
                guard let ep = AgentApiEndpoint.match(method: "POST", path: path) else { return false }
                return ep.tier == .read
            }
            check("routes: 8 个 bubble POST 入表且 tier=read（allowSettingsWrite 由 handler 门控）", bubblePOSTOK)
            check("routes: bubble 端点方法不匹配不命中",
                  AgentApiEndpoint.match(method: "GET", path: "/api/v1/bubble/theme/validate") == nil
                  && AgentApiEndpoint.match(method: "POST", path: "/api/v1/bubble/themes") == nil)
            // Bug#1 回归锁：/settings 有 GET+POST 两条，suffix-first 曾恒匹配 GET
            // 致 CLI 改设置静默无效果（返回目录、退出码 0）
            check("routes: CLI settings set→POST（回归锁）",
                  AgentCLICommand.settingsSet(key: "sound.volume", value: "0.5").apiEndpoint?.method == "POST")
            check("routes: CLI settings get→GET（回归锁）",
                  AgentCLICommand.settingsGet.apiEndpoint?.method == "GET")

            check("routes: match 命中", AgentApiEndpoint.match(method: "POST", path: "/api/v1/windows/move-main")?.tier == .windowOps)
            check("routes: 方法不匹配不命中", AgentApiEndpoint.match(method: "GET", path: "/api/v1/windows/move-main") == nil)
            check("routes: hook 老端点不在 API 表内", AgentApiEndpoint.match(method: "POST", path: "/claude/hook") == nil)
        }

        // ===== C. 参数解码与钳制 =====
        do {
            check("decode: 缺 body → 空对象", AgentApiRequestDecoder.parseJSONObject(nil)?.isEmpty == true)
            check("decode: 非法 JSON → nil", AgentApiRequestDecoder.parseJSONObject(Data("not-json".utf8)) == nil)

            check("decode: windowId 合法", AgentApiRequestDecoder.decodeWindowID(["windowId": 3220]) == 3220)
            check("decode: windowId 零拒绝", AgentApiRequestDecoder.decodeWindowID(["windowId": 0]) == nil)
            check("decode: windowId 负数拒绝", AgentApiRequestDecoder.decodeWindowID(["windowId": -5]) == nil)
            check("decode: windowId 缺失拒绝", AgentApiRequestDecoder.decodeWindowID([:]) == nil)
            // NSNumber 桥接分支：JSON 小数/超大数/Bool 都是 agent 手误常见来源
            // 2026-12-28 审查修复：NSNumber 分支补整性检查，JSON 小数拒绝（与 .int 口径对齐）
            check("decode: windowId 小数拒绝（NSNumber 整性检查）",
                  AgentApiRequestDecoder.decodeWindowID(["windowId": 5.5]) == nil)
            check("decode: windowId 整数浮点（5.0）接受", AgentApiRequestDecoder.decodeWindowID(["windowId": 5.0]) == 5)
            check("decode: windowId 超 UInt32 拒绝", AgentApiRequestDecoder.decodeWindowID(["windowId": 5_000_000_000.0]) == nil)
            check("decode: windowId Bool 拒绝（防桥成 1）", AgentApiRequestDecoder.decodeWindowID(["windowId": true]) == nil)
            check("decode: windowId 字符串拒绝", AgentApiRequestDecoder.decodeWindowID(["windowId": "3220"]) == nil)
            check("decode: 空 body → 空对象", AgentApiRequestDecoder.parseJSONObject(Data())?.isEmpty == true)
            check("decode: 非对象 JSON → nil", AgentApiRequestDecoder.parseJSONObject(Data("[]".utf8)) == nil)

            check("decode: float 缺 on 拒绝", AgentApiRequestDecoder.decodeFloat(["windowId": 1]) == nil)
            check("decode: float 合法", AgentApiRequestDecoder.decodeFloat(["windowId": 7, "on": true])?.on == true)

            check("decode: layout 合法 preset", AgentApiRequestDecoder.decodeLayout(["preset": "leftHalf"]) == .leftHalf)
            check("decode: layout 非法 preset 拒绝", AgentApiRequestDecoder.decodeLayout(["preset": "evil"]) == nil)

            check("decode: notify 空文本拒绝", AgentApiRequestDecoder.decodeNotify(["text": "   "]) == nil)
            check("decode: notify 非文本拒绝", AgentApiRequestDecoder.decodeNotify(["text": 42]) == nil)
            check("decode: notify 去首尾空格", AgentApiRequestDecoder.decodeNotify(["text": " hi "])?.text == "hi")
            check("decode: notify 空标题归 nil", AgentApiRequestDecoder.decodeNotify(["text": "hi", "title": "  "])?.title == nil)
            check("decode: notify 超长拒绝", AgentApiRequestDecoder.decodeNotify(["text": String(repeating: "x", count: 2001)]) == nil)

            check("decode: space 0 拒绝", AgentApiRequestDecoder.decodeSpaceSwitch(["space": 0]) == nil)
            check("decode: space 65 拒绝", AgentApiRequestDecoder.decodeSpaceSwitch(["space": 65]) == nil)
            check("decode: space 合法", AgentApiRequestDecoder.decodeSpaceSwitch(["space": 3]) == 3)

            check("decode: grid 行列缺省放行", AgentApiRequestDecoder.decodeGridCreate([:])?.rows == nil && AgentApiRequestDecoder.decodeGridCreate([:])?.cols == nil)
            check("decode: grid 合法覆盖", AgentApiRequestDecoder.decodeGridCreate(["rows": 2, "cols": 3])?.rows == 2 && AgentApiRequestDecoder.decodeGridCreate(["rows": 2, "cols": 3])?.cols == 3)
            check("decode: grid 行 0 拒绝", AgentApiRequestDecoder.decodeGridCreate(["rows": 0]) == nil)
            check("decode: grid 行 9 拒绝", AgentApiRequestDecoder.decodeGridCreate(["rows": 9]) == nil)
            check("decode: grid 列 8 边界放行", AgentApiRequestDecoder.decodeGridCreate(["cols": 8])?.rows == nil && AgentApiRequestDecoder.decodeGridCreate(["cols": 8])?.cols == 8)

            check("decode: capture 空名归 nil", AgentApiRequestDecoder.decodeSnapshotCapture(["name": "  "]) == nil)
            check("decode: capture 长名截 80", AgentApiRequestDecoder.decodeSnapshotCapture(["name": String(repeating: "a", count: 100)])?.count == 80)
            check("decode: restore 空 id 归 nil", AgentApiRequestDecoder.decodeSnapshotRestore(["id": ""]) == nil)
        }

        // ===== D. 感知列表构建 =====
        do {
            func entry(id: UInt32, pid: Int32, layer: Int, name: String?, x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat, onScreen: Bool) -> CGWindowEntry {
                let dict: [String: Any] = [
                    "kCGWindowNumber": id,
                    "kCGWindowOwnerPID": pid,
                    "kCGWindowOwnerName": "Terminal",
                    "kCGWindowLayer": layer,
                    "kCGWindowBounds": ["X": x, "Y": y, "Width": w, "Height": h] as [String: CGFloat],
                    "kCGWindowIsOnscreen": onScreen,
                    "name": name as Any
                ]
                return CGWindowEntry(from: dict)!
            }
            let mainScreen = CGRect(x: 0, y: 0, width: 1728, height: 1117)
            let summaries = AgentWindowListing.summaries(
                from: [
                    entry(id: 1, pid: 100, layer: 0, name: "zed", x: 10, y: 10, w: 800, h: 600, onScreen: true),
                    entry(id: 2, pid: 100, layer: 25, name: "menu", x: 0, y: 0, w: 1728, h: 24, onScreen: true),
                    entry(id: 3, pid: 200, layer: 0, name: "offscreen", x: 5000, y: 5000, w: 800, h: 600, onScreen: false)
                ],
                mainScreenFrame: mainScreen,
                sessionLookup: { $0 == 1 ? "sess-abc" : nil }
            )
            check("listing: layer!=0 被滤", summaries.count == 2)
            check("listing: 绑定 join 命中", summaries.first { $0.windowID == 1 }?.sessionID == "sess-abc")
            check("listing: 无绑定为 nil", summaries.first { $0.windowID == 3 }?.sessionID == nil)
            check("listing: 中心点在主屏判定", summaries.first { $0.windowID == 1 }?.onMainScreen == true)
            check("listing: 副屏窗 onMain=false", summaries.first { $0.windowID == 3 }?.onMainScreen == false)
            check("listing: 无主屏框全部 false", AgentWindowListing.summaries(from: [entry(id: 9, pid: 1, layer: 0, name: nil, x: 1, y: 1, w: 100, h: 100, onScreen: true)], mainScreenFrame: nil, sessionLookup: { _ in nil }).allSatisfy { !$0.onMainScreen })
        }

        // ===== E. CLI 解析与退出码 =====
        do {
            check("cli: 空参数=notOurs", AgentCLIRouter.parse([]) == .notOurs)
            check("cli: 旧旗标=notOurs", AgentCLIRouter.parse(["--diagnose"]) == .notOurs)
            check("cli: 随机词=notOurs", AgentCLIRouter.parse(["bogus"]) == .notOurs)
            check("cli: status 合法", AgentCLIRouter.parse(["status"]) == .command(.status))
            check("cli: status 带参=invalid", AgentCLIRouter.parse(["status", "x"]) == .invalid("status 不接受参数"))
            check("cli: windows list 合法", AgentCLIRouter.parse(["windows", "list"]) == .command(.windowsList(includeAll: false)))
            check("cli: windows list --all", AgentCLIRouter.parse(["windows", "list", "--all"]) == .command(.windowsList(includeAll: true)))
            check("cli: move-main 合法", AgentCLIRouter.parse(["windows", "move-main", "--id", "3220"]) == .command(.moveMain(windowID: 3220)))
            check("cli: move-main 缺 id=invalid", AgentCLIRouter.parse(["windows", "move-main"]) != .command(.moveMain(windowID: 1)))
            check("cli: float on", AgentCLIRouter.parse(["windows", "float", "--id", "7", "--on"]) == .command(.float(windowID: 7, on: true)))
            check("cli: float 缺开关=invalid", AgentCLIRouter.parse(["windows", "float", "--id", "7"]) != .command(.float(windowID: 7, on: true)))
            check("cli: layout 合法", AgentCLIRouter.parse(["windows", "layout", "--preset", "leftHalf"]) == .command(.layout(preset: "leftHalf")))
            check("cli: sessions list", AgentCLIRouter.parse(["sessions", "list"]) == .command(.sessionsList))
            check("cli: snapshots capture", AgentCLIRouter.parse(["snapshots", "capture", "--name", "t"]) == .command(.snapshotCapture(name: "t")))
            check("cli: snapshots restore 缺省", AgentCLIRouter.parse(["snapshots", "restore"]) == .command(.snapshotRestore(id: nil)))
            check("cli: grid create 行列", AgentCLIRouter.parse(["grid", "create", "--rows", "2", "--cols", "3"]) == .command(.gridCreate(rows: 2, cols: 3)))
            check("cli: grid 行非整数=invalid", AgentCLIRouter.parse(["grid", "create", "--rows", "x"]) != .command(.gridCreate(rows: 1, cols: nil)))
            check("cli: notify 合法", AgentCLIRouter.parse(["notify", "--text", "hi", "--title", "t"]) == .command(.notify(text: "hi", title: "t")))
            check("cli: notify 缺文本=invalid", AgentCLIRouter.parse(["notify", "--title", "t"]) != .command(.notify(text: "x", title: nil)))
            check("cli: space switch", AgentCLIRouter.parse(["space", "switch", "--space", "2"]) == .command(.spaceSwitch(space: 2)))
            check("cli: space 0=invalid", AgentCLIRouter.parse(["space", "switch", "--space", "0"]) != .command(.spaceSwitch(space: 2)))

            // 写类命令带 API 端点；直读类不带
            check("cli: 直读命令无端点", AgentCLICommand.windowsList(includeAll: false).apiEndpoint == nil && AgentCLICommand.sessionsList.apiEndpoint == nil)
            check("cli: moveMain 端点指向 move-main", AgentCLICommand.moveMain(windowID: 1).apiEndpoint?.path == "/api/v1/windows/move-main")
            check("cli: moveMain body 带 windowId", AgentCLICommand.moveMain(windowID: 9).apiBody["windowId"] as? Int == 9)
            check("cli: float body 双参", AgentCLICommand.float(windowID: 9, on: false).apiBody["on"] as? Bool == false)

            check("exit: 200→0", AgentCLIExitCode.resolve(transportFailed: false, httpStatus: 200) == 0)
            check("exit: 传输失败→3", AgentCLIExitCode.resolve(transportFailed: true, httpStatus: 0) == 3)
            check("exit: 401→4", AgentCLIExitCode.resolve(transportFailed: false, httpStatus: 401) == 4)
            check("exit: 403→5", AgentCLIExitCode.resolve(transportFailed: false, httpStatus: 403) == 5)
            check("exit: 409→6", AgentCLIExitCode.resolve(transportFailed: false, httpStatus: 409) == 6)
        }

        // ===== F. MCP 协议路由与工具调用 =====
        do {
            func jsonDict(_ data: Data?) -> [String: Any] { (try? JSONSerialization.jsonObject(with: data ?? Data())) as? [String: Any] ?? [:] }
            func fakeAPI(method: String, path: String, body: Data?) -> (Int, Data) {
                (200, AgentApiResponseBuilder.body(ok: true, code: "ok", message: "", data: ["echo": path]))
            }

            check("mcp: 非法 JSON→parse error", jsonDict(MCPProtocol.handleMessage(Data("junk".utf8), performAPI: fakeAPI))["error"] != nil)
            let initResp = jsonDict(MCPProtocol.handleMessage(Data("{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"initialize\"}".utf8), performAPI: fakeAPI))
            check("mcp: initialize 回 serverInfo", (initResp["result"] as? [String: Any])?["serverInfo"] != nil)
            check("mcp: initialized 通知不回包", MCPProtocol.handleMessage(Data("{\"jsonrpc\":\"2.0\",\"method\":\"notifications/initialized\"}".utf8), performAPI: fakeAPI) == nil)
            let listResp = jsonDict(MCPProtocol.handleMessage(Data("{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"tools/list\"}".utf8), performAPI: fakeAPI))
            let tools = (listResp["result"] as? [String: Any])?["tools"] as? [[String: Any]] ?? []
            check("mcp: tools/list 25 个工具", tools.count == 25)
            let bubbleNames: [String] = [
                "vibefocus_bubble_themes_list", "vibefocus_bubble_styles_list",
                "vibefocus_bubble_theme_template", "vibefocus_bubble_style_template",
                "vibefocus_bubble_theme_validate", "vibefocus_bubble_style_validate",
                "vibefocus_bubble_theme_export", "vibefocus_bubble_style_export",
                "vibefocus_bubble_theme_create", "vibefocus_bubble_style_create",
            ]
            let listedNames = Set(tools.compactMap { $0["name"] as? String })
            check("mcp: 10 个 vibefocus_bubble_* 工具全部注册",
                  bubbleNames.allSatisfy { listedNames.contains($0) })
            let listedPaths = Set(MCPProtocol.tools.map { "\($0.method) \($0.path)" })
            let bubblePaths = Set([
                "GET /api/v1/bubble/themes", "GET /api/v1/bubble/styles",
                "POST /api/v1/bubble/theme/template", "POST /api/v1/bubble/style/template",
                "POST /api/v1/bubble/theme/validate", "POST /api/v1/bubble/style/validate",
                "POST /api/v1/bubble/theme/export", "POST /api/v1/bubble/style/export",
                "POST /api/v1/bubble/theme/create", "POST /api/v1/bubble/style/create",
            ])
            check("mcp: 10 个 bubble 工具 path 与 AgentApiEndpoint 1:1 映射",
                  bubblePaths.isSubset(of: listedPaths))
            check("mcp: bubble 工具无必填参数（record 等均可省略）",
                  MCPProtocol.tools.filter { $0.name.hasPrefix("vibefocus_bubble_") }
                      .allSatisfy { $0.required.isEmpty })
            check("mcp: 工具 schema 含 name/description/inputSchema", tools.allSatisfy { $0["name"] != nil && $0["description"] != nil && $0["inputSchema"] != nil })
            check("mcp: ping 回空 result", jsonDict(MCPProtocol.handleMessage(Data("{\"jsonrpc\":\"2.0\",\"id\":3,\"method\":\"ping\"}".utf8), performAPI: fakeAPI))["result"] != nil)
            check("mcp: 未知方法→methodNotFound", (jsonDict(MCPProtocol.handleMessage(Data("{\"jsonrpc\":\"2.0\",\"id\":4,\"method\":\"evil\"}".utf8), performAPI: fakeAPI))["error"] as? [String: Any])?["code"] as? Int == -32601)

            // tools/call 路由：handler 分支的 content/isError 包裹形状（host 按此渲染）
            let callResp = jsonDict(MCPProtocol.handleMessage(
                Data("{\"jsonrpc\":\"2.0\",\"id\":5,\"method\":\"tools/call\",\"params\":{\"name\":\"vibefocus_status\"}}".utf8),
                performAPI: fakeAPI))
            let callResult = callResp["result"] as? [String: Any] ?? [:]
            let callContent = callResult["content"] as? [[String: Any]] ?? []
            check("mcp: tools/call 路由回 content[text]+isError:false",
                  callResult["isError"] as? Bool == false
                  && callContent.count == 1
                  && callContent.first?["type"] as? String == "text"
                  && !((callContent.first?["text"] as? String) ?? "").isEmpty)
            let badCall = jsonDict(MCPProtocol.handleMessage(
                Data("{\"jsonrpc\":\"2.0\",\"id\":6,\"method\":\"tools/call\",\"params\":{\"name\":\"vibefocus_hack\"}}".utf8),
                performAPI: fakeAPI))
            check("mcp: tools/call 未知工具→JSON-RPC result 内 isError:true",
                  (badCall["result"] as? [String: Any])?["isError"] as? Bool == true)

            // tools/call：缺必填 / 未知工具 / 白名单 / 成功与失败
            var capturedPath = ""
            var capturedBody: Data?
            let spyAPI: (String, String, Data?) -> (Int, Data) = { _, path, body in
                capturedPath = path
                capturedBody = body
                return (200, AgentApiResponseBuilder.body(ok: true, code: "ok", message: ""))
            }
            let missing = MCPProtocol.handleToolCall(params: ["name": "vibefocus_window_move_main", "arguments": [:]], performAPI: spyAPI)
            check("mcp: 必填缺失→isError", missing.isError)
            let unknown = MCPProtocol.handleToolCall(params: ["name": "vibefocus_hack"], performAPI: spyAPI)
            check("mcp: 未知工具→isError", unknown.isError)
            let okCall = MCPProtocol.handleToolCall(params: ["name": "vibefocus_window_move_main", "arguments": ["windowId": 9, "extra": "x"]], performAPI: spyAPI)
            check("mcp: 合法调用指向正确端点", capturedPath == "/api/v1/windows/move-main" && !okCall.isError)
            check("mcp: 参数白名单透传（多余键被滤）", (jsonDict(capturedBody!)["windowId"] as? Int) == 9 && jsonDict(capturedBody!)["extra"] == nil)
            _ = MCPProtocol.handleToolCall(
                params: ["name": "vibefocus_bubble_theme_validate",
                         "arguments": ["record": ["id": "m", "parent": "cream"], "extra": 1]],
                performAPI: spyAPI)
            let bubbleCapBody = capturedBody.flatMap { jsonDict($0) }
            check("mcp: bubble theme_validate 白名单仅透传 record（滤掉 extra）",
                  capturedPath == "/api/v1/bubble/theme/validate"
                  && bubbleCapBody?["record"] != nil && bubbleCapBody?["extra"] == nil)
            _ = MCPProtocol.handleToolCall(
                params: ["name": "vibefocus_bubble_themes_list", "arguments": ["junk": 1]],
                performAPI: spyAPI)
            check("mcp: bubble themes_list → GET 无 body", capturedPath == "/api/v1/bubble/themes"
                  && capturedBody == nil)
            var deniedStatus = 0
            let deniedAPI: (String, String, Data?) -> (Int, Data) = { _, _, _ in
                deniedStatus += 1
                return (403, AgentApiResponseBuilder.body(ok: false, code: "agent_writes_disabled", message: ""))
            }
            let denied = MCPProtocol.handleToolCall(params: ["name": "vibefocus_notify", "arguments": ["text": "hi"]], performAPI: deniedAPI)
            check("mcp: 403 落工具错误（host 可感知授权关）", denied.isError && deniedStatus == 1)
        }

        // ===== G. 设置页 body 求值三态（B255 先例；defaults save/restore） =====
        do {
            let view = SettingsView()
            let savedEnabled = AgentAccessPreferences.isEnabled
            let savedWindowOps = AgentAccessPreferences.allowWindowOps
            let savedCreate = AgentAccessPreferences.allowCreateWindows
            defer {
                AgentAccessPreferences.isEnabled = savedEnabled
                AgentAccessPreferences.allowWindowOps = savedWindowOps
                AgentAccessPreferences.allowCreateWindows = savedCreate
            }

            AgentAccessPreferences.isEnabled = false
            _ = view.agentAccessSection
            check("renderAgent: 全关态 body 求值零崩溃", true)

            AgentAccessPreferences.isEnabled = true
            AgentAccessPreferences.allowWindowOps = true
            _ = view.agentAccessSection
            check("renderAgent: 总开关+L1 态 body 求值零崩溃", true)

            AgentAccessPreferences.allowCreateWindows = true
            _ = view.agentAccessSection
            check("renderAgent: 全开态 body 求值零崩溃", true)
        }

        // ===== J. 读侧 API body 构建（status/sessions/snapshots/windows 信封） =====
        // 四个 build*Body 是 GET 端点的唯一事实源；只锁信封与自洽性（count 与数组
        // 长度一致），不锁具体窗口/会话内容（CI 与真机环境不同）。
        do {
            func payload(_ data: Data) -> [String: Any] {
                (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
            }
            func dataOf(_ body: [String: Any]) -> [String: Any] {
                body["data"] as? [String: Any] ?? [:]
            }
            let prefs = AgentAccessPreferences.Snapshot(
                enabled: true, allowWindowOps: false, allowCreateWindows: false)
            let status = payload(ClaudeHookServer.buildStatusBody(prefs: prefs))
            let statusData = dataOf(status)
            let agentAccess = statusData["agentAccess"] as? [String: Any]
            check("apiBody: status 信封 ok/code + agentAccess 三开关回显",
                  status["ok"] as? Bool == true && status["code"] as? String == "ok"
                      && agentAccess?["enabled"] as? Bool == true
                      && agentAccess?["allowWindowOps"] as? Bool == false
                      && agentAccess?["allowCreateWindows"] as? Bool == false)
            check("apiBody: status 含 version/hookServer/sessionCount",
                  statusData["version"] != nil
                      && (statusData["hookServer"] as? [String: Any])?["running"] != nil
                      && (statusData["sessionCount"] as? Int) != nil)
            let sessions = dataOf(payload(ClaudeHookServer.buildSessionsBody()))
            check("apiBody: sessions 信封 count 与数组一致",
                  (sessions["count"] as? Int) == ((sessions["sessions"] as? [Any])?.count ?? -1))
            let snapshots = dataOf(payload(ClaudeHookServer.buildSnapshotsBody()))
            check("apiBody: snapshots 信封 count 与数组一致",
                  (snapshots["count"] as? Int) == ((snapshots["snapshots"] as? [Any])?.count ?? -1))
            let windows = dataOf(payload(ClaudeHookServer.buildWindowsBody()))
            check("apiBody: windows 信封 count 与数组一致",
                  (windows["count"] as? Int) == ((windows["windows"] as? [Any])?.count ?? -1))
        }

        // ===== I. MCP 响应信封形状（result/error 两构造器直测） =====
        // 信封字段名与 jsonrpc 版本是 MCP host 的解析契约；id 原样回显（数字/字符串/null）、
        // error 只带 code/message、result 内嵌对象不被重排。
        do {
            func obj(_ data: Data) -> [String: Any] {
                (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
            }
            let ok = obj(MCPProtocol.resultResponse(id: 7, result: ["tools": []]))
            check("mcpResp: result 信封 jsonrpc/id/result 齐备",
                  ok["jsonrpc"] as? String == "2.0" && ok["id"] as? Int == 7
                      && (ok["result"] as? [String: Any]) != nil && ok["error"] == nil)
            check("mcpResp: 字符串 id 原样回显",
                  obj(MCPProtocol.resultResponse(id: "abc", result: [:]))["id"] as? String == "abc")
            let err = obj(MCPProtocol.errorResponse(id: NSNull(), code: -32601, message: "method not found"))
            let errBody = err["error"] as? [String: Any]
            check("mcpResp: error 信封 code/message 且无 result",
                  err["jsonrpc"] as? String == "2.0"
                      && (err["id"] as? NSNull) != nil
                      && errBody?["code"] as? Int == -32601
                      && errBody?["message"] as? String == "method not found"
                      && err["result"] == nil)
        }

        // ===== H. CLI 解析分支穷尽（2026-11-03 覆盖率补强） =====
        // 只锁纯函数：参数解析每个 invalid 出口、flagValue 边界、apiBody/apiEndpoint
        // 全命令表、CLI 值字面量、连接配置兜底链（临时 home 注入，零生产 defaults 写）。
        do {
            func invalid(_ outcome: AgentCLIParseOutcome) -> Bool {
                if case .invalid = outcome { return true }
                return false
            }

            // windows 子命令族
            check("cliH: windows list 多余参数→invalid",
                  invalid(AgentCLIRouter.parse(["windows", "list", "--all", "x"])))
            check("cliH: windows 未知子命令→invalid",
                  invalid(AgentCLIRouter.parse(["windows", "evil"])))
            check("cliH: windows 无子命令→invalid",
                  invalid(AgentCLIRouter.parse(["windows"])))
            check("cliH: focus 合法",
                  AgentCLIRouter.parse(["windows", "focus", "--id", "12"]) == .command(.focus(windowID: 12)))
            check("cliH: focus 缺 id→invalid",
                  invalid(AgentCLIRouter.parse(["windows", "focus"])))
            check("cliH: move-main id=0→invalid",
                  invalid(AgentCLIRouter.parse(["windows", "move-main", "--id", "0"])))
            check("cliH: move-main id 非数字→invalid",
                  invalid(AgentCLIRouter.parse(["windows", "move-main", "--id", "abc"])))
            check("cliH: float --off",
                  AgentCLIRouter.parse(["windows", "float", "--id", "7", "--off"]) == .command(.float(windowID: 7, on: false)))
            check("cliH: float 同时给 --on/--off 时 --on 优先（顺序契约）",
                  AgentCLIRouter.parse(["windows", "float", "--id", "7", "--off", "--on"]) == .command(.float(windowID: 7, on: true)))
            check("cliH: float id=0→invalid",
                  invalid(AgentCLIRouter.parse(["windows", "float", "--id", "0", "--on"])))
            check("cliH: layout 缺 preset→invalid",
                  invalid(AgentCLIRouter.parse(["windows", "layout"])))

            // 其余顶层动词
            check("cliH: sessions 非 list→invalid", invalid(AgentCLIRouter.parse(["sessions", "list", "x"])))
            check("cliH: snapshots list 合法",
                  AgentCLIRouter.parse(["snapshots", "list"]) == .command(.snapshotsList))
            check("cliH: snapshots list 多余参数→invalid",
                  invalid(AgentCLIRouter.parse(["snapshots", "list", "x"])))
            check("cliH: snapshots 未知子命令→invalid",
                  invalid(AgentCLIRouter.parse(["snapshots", "evil"])))
            check("cliH: grid 非 create→invalid", invalid(AgentCLIRouter.parse(["grid", "list"])))
            check("cliH: grid 空参数→行列 nil",
                  AgentCLIRouter.parse(["grid", "create"]) == .command(.gridCreate(rows: nil, cols: nil)))
            check("cliH: grid --cols 非整数→invalid",
                  invalid(AgentCLIRouter.parse(["grid", "create", "--cols", "x"])))
            check("cliH: grid 只给 --cols",
                  AgentCLIRouter.parse(["grid", "create", "--cols", "4"]) == .command(.gridCreate(rows: nil, cols: 4)))
            check("cliH: notify 空文本→invalid",
                  invalid(AgentCLIRouter.parse(["notify", "--text", ""])))
            check("cliH: notify 无 title→title nil",
                  AgentCLIRouter.parse(["notify", "--text", "hi"]) == .command(.notify(text: "hi", title: nil)))
            check("cliH: space 非 switch→invalid", invalid(AgentCLIRouter.parse(["space", "focus"])))
            check("cliH: space switch 缺值→invalid", invalid(AgentCLIRouter.parse(["space", "switch"])))
            check("cliH: space switch 非数字→invalid",
                  invalid(AgentCLIRouter.parse(["space", "switch", "--space", "x"])))
            check("cliH: settings get 合法",
                  AgentCLIRouter.parse(["settings", "get"]) == .command(.settingsGet))
            check("cliH: settings get 多余参数→invalid",
                  invalid(AgentCLIRouter.parse(["settings", "get", "x"])))
            check("cliH: settings set 合法",
                  AgentCLIRouter.parse(["settings", "set", "--key", "sound.volume", "--value", "0.5"])
                  == .command(.settingsSet(key: "sound.volume", value: "0.5")))
            check("cliH: settings set 缺 value→invalid",
                  invalid(AgentCLIRouter.parse(["settings", "set", "--key", "k"])))
            check("cliH: settings 未知子命令→invalid",
                  invalid(AgentCLIRouter.parse(["settings", "evil"])))

            // flagValue 边界：末位无值 / 重复取首个 / 无该旗标
            check("cliH: flagValue 末位无值→nil", AgentCLIRouter.flagValue(["view", "--id"], "--id") == nil)
            check("cliH: flagValue 重复取首个", AgentCLIRouter.flagValue(["--id", "1", "--id", "2"], "--id") == "1")
            check("cliH: flagValue 无该旗标→nil", AgentCLIRouter.flagValue(["view"], "--id") == nil)

            // CLI 值字面量（settings set 的类型解析）
            check("cliH: parseCLIValue true→Bool",
                  AgentCLIRouter.parseCLIValue("true") as? Bool == true)
            check("cliH: parseCLIValue false→Bool",
                  AgentCLIRouter.parseCLIValue("false") as? Bool == false)
            check("cliH: parseCLIValue 整数→Int",
                  AgentCLIRouter.parseCLIValue("-12") as? Int == -12)
            check("cliH: parseCLIValue 小数→Double",
                  AgentCLIRouter.parseCLIValue("0.25") as? Double == 0.25)
            check("cliH: parseCLIValue 其余→String 原样",
                  AgentCLIRouter.parseCLIValue("leftHalf") as? String == "leftHalf")

            // apiBody 全分支
            check("cliH: notify 带 title body",
                  AgentCLICommand.notify(text: "hi", title: "T").apiBody["title"] as? String == "T")
            check("cliH: notify 无 title 不带键",
                  AgentCLICommand.notify(text: "hi", title: nil).apiBody["title"] == nil)
            check("cliH: grid 双 nil body 为空",
                  AgentCLICommand.gridCreate(rows: nil, cols: nil).apiBody.isEmpty)
            check("cliH: grid 只 rows body 仅一鍵",
                  AgentCLICommand.gridCreate(rows: 2, cols: nil).apiBody.count == 1
                  && AgentCLICommand.gridCreate(rows: 2, cols: nil).apiBody["rows"] as? Int == 2)
            check("cliH: snapshotCapture 无 name body 为空",
                  AgentCLICommand.snapshotCapture(name: nil).apiBody.isEmpty)
            check("cliH: snapshotRestore 带 id body",
                  AgentCLICommand.snapshotRestore(id: "abc").apiBody["id"] as? String == "abc")
            check("cliH: settingsSet body 值按类型解析",
                  AgentCLICommand.settingsSet(key: "k", value: "0.5").apiBody["value"] as? Double == 0.5)
            check("cliH: 直读命令 body 皆空",
                  AgentCLICommand.status.apiBody.isEmpty
                  && AgentCLICommand.snapshotsList.apiBody.isEmpty
                  && AgentCLICommand.settingsGet.apiBody.isEmpty)

            // apiEndpoint 全命令表（settings GET/POST 必须按方法精确命中）
            check("cliH: snapshotsList 端点",
                  AgentCLICommand.snapshotsList.apiEndpoint?.path == "/api/v1/snapshots")
            check("cliH: float 端点",
                  AgentCLICommand.float(windowID: 1, on: true).apiEndpoint?.path == "/api/v1/windows/float")
            check("cliH: focus 端点", AgentCLICommand.focus(windowID: 1).apiEndpoint?.path == "/api/v1/windows/focus")
            check("cliH: layout 端点", AgentCLICommand.layout(preset: "center").apiEndpoint?.path == "/api/v1/windows/layout")
            check("cliH: notify 端点", AgentCLICommand.notify(text: "x", title: nil).apiEndpoint?.path == "/api/v1/notify")
            check("cliH: space 端点", AgentCLICommand.spaceSwitch(space: 2).apiEndpoint?.path == "/api/v1/space/switch")
            check("cliH: grid 端点", AgentCLICommand.gridCreate(rows: nil, cols: nil).apiEndpoint?.path == "/api/v1/grid/create")
            check("cliH: snapshotCapture 端点",
                  AgentCLICommand.snapshotCapture(name: nil).apiEndpoint?.path == "/api/v1/snapshots/capture")
            check("cliH: snapshotRestore 端点",
                  AgentCLICommand.snapshotRestore(id: nil).apiEndpoint?.path == "/api/v1/snapshots/restore")
            check("cliH: settingsGet 精确 GET",
                  AgentCLICommand.settingsGet.apiEndpoint?.method == "GET"
                  && AgentCLICommand.settingsGet.apiEndpoint?.path == "/api/v1/settings")
            check("cliH: settingsSet 精确 POST",
                  AgentCLICommand.settingsSet(key: "k", value: "v").apiEndpoint?.method == "POST"
                  && AgentCLICommand.settingsSet(key: "k", value: "v").apiEndpoint?.path == "/api/v1/settings")

            // 退出码 default 分支
            check("cliH: exit 500→6（默认操作失败）",
                  AgentCLIExitCode.resolve(transportFailed: false, httpStatus: 500) == 6)
            check("cliH: exit 传输失败压过 HTTP 状态",
                  AgentCLIExitCode.resolve(transportFailed: true, httpStatus: 200) == 3)

            // 连接配置兜底链：临时 home 注入，零生产 defaults 写
            let home = NSTemporaryDirectory() + "vf-cli-\(UUID().uuidString)"
            let cfgDir = home + "/.vibefocus"
            try? FileManager.default.createDirectory(atPath: cfgDir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(atPath: home) }
            check("cliH: 无配置文件→默认端口+无 token",
                  AgentCLIConnection.load(home: home, preferCFPreferences: false)
                  == .init(port: ClaudeHookPreferences.defaultPort, token: nil))
            let jsonWithToken = #"{"port":39277,"token":"tk"}"#
            try? jsonWithToken.write(toFile: cfgDir + "/hook-config.json", atomically: true, encoding: .utf8)
            check("cliH: 配置文件端口+token 命中",
                  AgentCLIConnection.load(home: home, preferCFPreferences: false)
                  == .init(port: 39277, token: "tk"))
            let jsonEmptyToken = #"{"port":39277,"token":""}"#
            try? jsonEmptyToken.write(toFile: cfgDir + "/hook-config.json", atomically: true, encoding: .utf8)
            check("cliH: 空 token 归一为 nil",
                  AgentCLIConnection.load(home: home, preferCFPreferences: false)
                  == .init(port: 39277, token: nil))
            let jsonLowPort = #"{"port":80,"token":"tk"}"#
            try? jsonLowPort.write(toFile: cfgDir + "/hook-config.json", atomically: true, encoding: .utf8)
            check("cliH: 特权端口(<1024)丢弃→默认端口",
                  AgentCLIConnection.load(home: home, preferCFPreferences: false)
                  == .init(port: ClaudeHookPreferences.defaultPort, token: nil))
            try? "not json".write(toFile: cfgDir + "/hook-config.json", atomically: true, encoding: .utf8)
            check("cliH: 坏 JSON→默认端口",
                  AgentCLIConnection.load(home: home, preferCFPreferences: false)
                  == .init(port: ClaudeHookPreferences.defaultPort, token: nil))
        }
    }
}
