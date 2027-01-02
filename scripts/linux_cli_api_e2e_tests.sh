#!/bin/bash
# Linux CLI + MCP stdio 端到端实测（第四十八轮 T4 第二轮）：起本地模拟 App 命令 API，
# 驱动真实 Sources 编译的 CLI harness 走 curl 转发（settings get / bubble theme set 等），
# 并驱动真实 MCPProtocol 源编译的 MCP stdio 桥跑 initialize / tools/list / tools/call。
# 只绑 127.0.0.1 临时端口，脚本退出即杀服务器；隔离 VIBEFOCUS_CLI_HOME。
# 退出码：0 全过；1 断言失败；2 构建/服务器失败。

set -euo pipefail
cd "$(dirname "$0")/.."

if [ "$(uname -s)" != "Linux" ]; then echo "linux_cli_api_e2e_tests: 仅 Linux 宿主"; exit 4; fi
[ -x /opt/swift/usr/bin/swiftc ] || command -v swiftc >/dev/null 2>&1 || { echo "无 Swift 工具链"; exit 3; }

bash scripts/linux_cli_harness.sh --build-only >/dev/null
bash scripts/linux_cli_harness.sh --mcp >/dev/null
CLI=".build-linux-pure/linux_cli_harness"
MCP=".build-linux-pure/linux_mcp_harness"
[ -x "$CLI" ] && [ -x "$MCP" ] || { echo "缺少可执行文件"; exit 2; }

PASS=0; FAIL=0
check() { if [ "$2" -eq 0 ]; then PASS=$((PASS+1)); echo "  PASS  $1"; else FAIL=$((FAIL+1)); echo "  FAIL  $1"; fi; }

TH=$(mktemp -d)
mkdir -p "$TH/.vibefocus"
TOKEN="e2e-token-r48"
PORT=$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1]); s.close()')
printf '{"port":%s,"token":"%s"}' "$PORT" "$TOKEN" > "$TH/.vibefocus/hook-config.json"

# ---- 本地模拟 App 命令 API（只绑 127.0.0.1；校验 token；记录收到的请求）----
cat > "$TH/mock_app.py" <<'PY'
import http.server, json, sys, os
PORT = int(sys.argv[1]); TOKEN = sys.argv[2]; LOG = sys.argv[3]
def _bubble_payload():
    theme_fields = ["id", "name", "version", "parents", "parent", "styleRef", "styleParent", "style"] + [f"t{i}" for i in range(39)]
    style_fields = ["id", "name", "version", "parents", "parent"] + [f"s{i}" for i in range(95)]
    resolved_theme = {"id": "cream", "name": "奶油", "version": 1, "parents": ["cream"], "parent": "cream", "styleRef": None, "styleParent": None, "style": None}
    resolved_theme.update({f"t{i}": i for i in range(39)})
    resolved_style = {"id": "standard", "name": "标准", "version": 1, "parents": ["standard"], "parent": "standard"}
    resolved_style.update({f"s{i}": i for i in range(95)})
    return {
        "writable": [{"key": "bubble.theme"}, {"key": "bubble.style"}],
        "bubble": {
            "theme": "cream", "style": "standard",
            "themeTokens": theme_fields, "styleTokens": style_fields,
            "themeSchema": {k: {"type": "string"} for k in theme_fields},
            "styleSchema": {k: {"type": "number"} for k in style_fields},
            "resolvedTheme": resolved_theme, "resolvedStyle": resolved_style,
            "effectiveStyle": resolved_style,
            "themeBinding": {"kind": "none"},
        },
    }

SETTINGS = _bubble_payload()
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def _send(self, code, obj):
        body = json.dumps(obj).encode()
        self.send_response(code); self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body))); self.end_headers()
        self.wfile.write(body)
    def do_GET(self):
        if self.headers.get("X-VibeFocus-Token") != TOKEN:
            return self._send(401, {"ok": False, "code": "unauthorized", "message": "bad token"})
        with open(LOG, "a") as f: f.write(f"GET {self.path}\n")
        if self.path == "/api/v1/settings":
            return self._send(200, {"ok": True, "code": "ok", "message": "settings", "data": SETTINGS})
        if self.path == "/api/v1/status":
            return self._send(200, {"ok": True, "code": "ok", "message": "status", "data": {"version": "0.1.5"}})
        return self._send(404, {"ok": False, "code": "not_found", "message": "unknown"})
    def do_POST(self):
        if self.headers.get("X-VibeFocus-Token") != TOKEN:
            return self._send(401, {"ok": False, "code": "unauthorized", "message": "bad token"})
        n = int(self.headers.get("Content-Length", "0")); raw = self.rfile.read(n)
        with open(LOG, "a") as f: f.write(f"POST {self.path} {raw.decode()}\n")
        if self.path == "/api/v1/settings":
            body = json.loads(raw)
            if body.get("key") == "bubble.theme":
                SETTINGS["bubble"]["theme"] = body.get("value")
                return self._send(200, {"ok": True, "code": "settings_updated", "message": ""})
            if body.get("key") == "bubble.style":
                SETTINGS["bubble"]["style"] = body.get("value")
                return self._send(200, {"ok": True, "code": "settings_updated", "message": ""})
            return self._send(400, {"ok": False, "code": "bad_request", "message": "unknown key"})
        if self.path == "/api/v1/notify":
            return self._send(200, {"ok": True, "code": "notified", "message": "ok"})
        return self._send(404, {"ok": False, "code": "not_found", "message": "unknown"})
http.server.ThreadingHTTPServer(("127.0.0.1", PORT), H).serve_forever()
PY
python3 "$TH/mock_app.py" "$PORT" "$TOKEN" "$TH/requests.log" &
SRV=$!
trap 'kill $SRV 2>/dev/null || true; rm -rf "$TH"' EXIT
sleep 0.5

run() { VIBEFOCUS_CLI_HOME="$TH" "$CLI" "$@"; }

# ---- A. CLI 转发链路（curl → 127.0.0.1 模拟 App）----
OUT=$(run settings get); RC=$?
echo "$OUT" | python3 -c 'import json,sys; d=json.load(sys.stdin); sys.exit(0 if d["ok"] and d["data"]["bubble"]["theme"]=="cream" else 1)' \
  && check "A1 settings get 转发 GET /api/v1/settings 并带 token" 0 || check "A1 settings get 转发 GET /api/v1/settings 并带 token" 1
[ "$RC" -eq 0 ] && check "A2 settings get 退出码 0" 0 || check "A2 settings get 退出码 0" 1
OUT=$(run bubble theme set --id sakura); RC=$?
[ "$RC" -eq 0 ] && echo "$OUT" | python3 -c 'import json,sys; sys.exit(0 if json.load(sys.stdin)["ok"] else 1)' \
  && check "A3 bubble theme set 转发 POST /settings 且成功" 0 || check "A3 bubble theme set 转发 POST /settings 且成功" 1
grep -q "POST /api/v1/settings" "$TH/requests.log" && grep "bubble.theme" "$TH/requests.log" | grep -q "sakura" \
  && check "A4 请求体含 bubble.theme=sakura" 0 || check "A4 请求体含 bubble.theme=sakura" 1
OUT=$(run settings get); echo "$OUT" | python3 -c 'import json,sys; d=json.load(sys.stdin); sys.exit(0 if d["data"]["bubble"]["theme"]=="sakura" else 1)' \
  && check "A5 设置已变（模拟 App 状态）" 0 || check "A5 设置已变（模拟 App 状态）" 1
OUT=$(run bubble style set --id compact); [ $? -eq 0 ] && check "A6 bubble style set 转发成功" 0 || check "A6 bubble style set 转发成功" 1
# 错误 token → 401 → 退出码 4
printf '{"port":%s,"token":"wrong"}' "$PORT" > "$TH/.vibefocus/hook-config.json"
set +e; OUT=$(run settings get); RC=$?; set -e
[ "$RC" -eq 4 ] && check "A7 错误 token → 401 → 退出码 4" 0 || check "A7 错误 token → 401 → 退出码 4" 1
printf '{"port":%s,"token":"%s"}' "$PORT" "$TOKEN" > "$TH/.vibefocus/hook-config.json"
# 无 App 在跑（关服务器端口）→ 退出码 3（appUnreachable）
DEADPORT=$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1]); s.close()')
printf '{"port":%s,"token":"x"}' "$DEADPORT" > "$TH/.vibefocus/hook-config.json"
set +e; run settings get >/dev/null 2>&1; RC=$?; set -e
[ "$RC" -eq 3 ] && check "A8 App 不可达 → 退出码 3" 0 || check "A8 App 不可达 → 退出码 3" 1
printf '{"port":%s,"token":"%s"}' "$PORT" "$TOKEN" > "$TH/.vibefocus/hook-config.json"

# ---- B. MCP stdio 桥端到端（真实 MCPProtocol + curl）----
mcp_call() { VIBEFOCUS_CLI_HOME="$TH" "$MCP" <<< "$1"; }
INIT=$(mcp_call '{"jsonrpc":"2.0","id":1,"method":"initialize"}')
echo "$INIT" | python3 -c 'import json,sys; d=json.load(sys.stdin)["result"]; sys.exit(0 if d["serverInfo"]["name"]=="vibefocus" else 1)' \
  && check "B1 MCP initialize 回 serverInfo" 0 || check "B1 MCP initialize 回 serverInfo" 1
TOOLS=$(mcp_call '{"jsonrpc":"2.0","id":2,"method":"tools/list"}')
echo "$TOOLS" | python3 -c 'import json,sys; d=json.load(sys.stdin)["result"]["tools"]; sys.exit(0 if len(d)==15 else 1)' \
  && check "B2 MCP tools/list 15 工具" 0 || check "B2 MCP tools/list 15 工具" 1
CALL=$(mcp_call '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"vibefocus_settings"}}')
echo "$CALL" | python3 -c 'import json,sys; r=json.load(sys.stdin)["result"]; t=r["content"][0]["text"]; d=json.loads(t); sys.exit(0 if (not r["isError"]) and d["ok"] and d["data"]["bubble"]["theme"]=="sakura" else 1)' \
  && check "B3 MCP tools/call vibefocus_settings 真打 curl 回读" 0 || check "B3 MCP tools/call vibefocus_settings 真打 curl 回读" 1
CALL2=$(mcp_call '{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"vibefocus_settings_set","arguments":{"key":"bubble.style","value":"relaxed"}}}')
echo "$CALL2" | python3 -c 'import json,sys; r=json.load(sys.stdin)["result"]; d=json.loads(r["content"][0]["text"]); sys.exit(0 if r["isError"]==False and d["ok"] else 1)' \
  && check "B4 MCP tools/call vibefocus_settings_set 写穿" 0 || check "B4 MCP tools/call vibefocus_settings_set 写穿" 1
CALL3=$(mcp_call '{"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"vibefocus_window_move_main","arguments":{}}}')
echo "$CALL3" | python3 -c 'import json,sys; r=json.load(sys.stdin)["result"]; sys.exit(0 if r["isError"]==True else 1)' \
  && check "B5 MCP 必填参数缺失 → isError true" 0 || check "B5 MCP 必填参数缺失 → isError true" 1

# ---- C. settings/MCP 通道暴露完整 token 清单与当前解析结果（T4）----
OUT=$(run settings get); RC=$?
[ "$RC" -eq 0 ] && echo "$OUT" | python3 -c 'import json,sys; b=json.load(sys.stdin)["data"]["bubble"]; sys.exit(0 if len(b["themeTokens"])==47 and len(b["styleTokens"])==100 and "styleRef" in b["themeTokens"] and "version" in b["styleTokens"] else 1)' \
  && check "C1 CLI settings get 暴露 themeTokens(47) / styleTokens(100)" 0 || check "C1 CLI settings get 暴露 themeTokens(47) / styleTokens(100)" 1
echo "$OUT" | python3 -c 'import json,sys; b=json.load(sys.stdin)["data"]["bubble"]; sys.exit(0 if len(b["themeSchema"])==47 and len(b["styleSchema"])==100 else 1)' \
  && check "C2 CLI settings get 暴露 themeSchema(47) / styleSchema(100)" 0 || check "C2 CLI settings get 暴露 themeSchema(47) / styleSchema(100)" 1
echo "$OUT" | python3 -c 'import json,sys; b=json.load(sys.stdin)["data"]["bubble"]; sys.exit(0 if b["resolvedTheme"]["id"]=="cream" and len(b["resolvedTheme"])==47 and b["resolvedStyle"]["id"]=="standard" and len(b["resolvedStyle"])==100 and len(b["effectiveStyle"])==100 and b["themeBinding"]["kind"]=="none" else 1)' \
  && check "C3 CLI settings get 暴露 resolvedTheme/resolvedStyle/effectiveStyle(100)/themeBinding" 0 || check "C3 CLI settings get 暴露 resolvedTheme/resolvedStyle/effectiveStyle(100)/themeBinding" 1
CALL4=$(mcp_call '{"jsonrpc":"2.0","id":6,"method":"tools/call","params":{"name":"vibefocus_settings"}}')
echo "$CALL4" | python3 -c 'import json,sys; r=json.load(sys.stdin)["result"]; d=json.loads(r["content"][0]["text"]); b=d["data"]["bubble"]; sys.exit(0 if (not r["isError"]) and d["ok"] and len(b["themeTokens"])==47 and len(b["styleTokens"])==100 and len(b["themeSchema"])==47 and len(b["styleSchema"])==100 and b["themeBinding"]["kind"]=="none" else 1)' \
  && check "C4 MCP vibefocus_settings 透传完整 token 清单与解析结果" 0 || check "C4 MCP vibefocus_settings 透传完整 token 清单与解析结果" 1
grep -q "GET /api/v1/settings" "$TH/requests.log" && check "C5 settings 通道走模拟 App HTTP API（非本地直读）" 0 || check "C5 settings 通道走模拟 App HTTP API（非本地直读）" 1

echo ""
echo "linux_cli_api_e2e_tests: $((PASS+FAIL)) checks, $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ] || exit 1
exit 0
