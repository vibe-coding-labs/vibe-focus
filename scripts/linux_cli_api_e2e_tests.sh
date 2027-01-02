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
        if self.path == "/api/v1/bubble/themes":
            return self._send(200, {"ok": True, "code": "ok", "message": "", "data": {
                "count": 10, "themes": [{"id": "cream", "name": "奶油", "builtin": True}],
                "fields": ["id"] + [f"tf{i}" for i in range(46)], "spec": {"id": {"type": "string"}}}})
        if self.path == "/api/v1/bubble/styles":
            return self._send(200, {"ok": True, "code": "ok", "message": "", "data": {
                "count": 6, "styles": [{"id": "standard", "name": "标准", "builtin": True}],
                "fields": ["id"] + [f"sf{i}" for i in range(99)], "spec": {"id": {"type": "string"}}}})
        return self._send(404, {"ok": False, "code": "not_found", "message": "unknown"})
    def _bubble_post(self, body):
        parts = self.path.split("/api/v1/", 1)[1].split("/")
        kind = parts[1] if len(parts) > 2 else ""
        action = parts[2] if len(parts) > 2 else ""
        if action == "template":
            if kind == "theme":
                data = {"_readme": ["模板：复制 themes 条目改 id 即可保存"],
                        "themes": [{"id": "ocean", "version": 1, "parents": ["ocean"]},
                                   {"id": "my-paper", "styleParent": "compact", "style": {"barHeight": 24}},
                                   {"id": "ink-frame", "styleRef": "dense-hint"}]}
            else:
                data = {"_readme": ["模板：复制 styles 条目改 id 即可保存"],
                        "styles": [{"id": "dense-hint", "version": 1, "parents": ["compact", "standard"]},
                                   {"id": "wide-relaxed", "version": 1, "parents": ["relaxed"]}]}
            return self._send(200, {"ok": True, "code": "ok", "message": "", "data": data})
        if action == "validate":
            rec = body.get("record", body.get("document", body))
            raw = json.dumps(rec)
            entry_id = rec.get("id", "") if isinstance(rec, dict) else ""
            if "zzz" in raw or (kind == "style" and isinstance(rec, dict) and rec.get("parent") == "ghost"):
                if "zzz" in raw:
                    msg = "accent.light 色值非法（zzz），回落继承值"
                else:
                    msg = f"用户样式 {entry_id} 的 parent（ghost）不存在，回落 standard"
                return self._send(400, {"ok": False, "code": "validation_failed", "message": msg,
                    "data": {"ok": False, "kind": kind, "source": "api", "count": 1, "entries": [entry_id],
                             "errors": [msg], "warnings": [], "exitCode": 6}})
            data = {"ok": True, "kind": kind, "source": "api", "count": 1 if entry_id else 0,
                    "entries": [entry_id] if entry_id else [], "errors": [], "warnings": [], "exitCode": 0}
            if kind == "theme":
                data["contrast"] = []
            return self._send(200, {"ok": True, "code": "ok", "message": "", "data": data})
        if action == "export":
            rid = body.get("id") or "cream"
            data = {"ok": True, "kind": kind, "fields": ["id"] * (47 if kind == "theme" else 100),
                    "resolved": {"id": rid}, "warnings": [], "errors": [], "exitCode": 0}
            if kind == "theme":
                data["contrast"] = {"lowCount": 0}
                if body.get("report") is True: data["report"] = True
            else:
                data["effective"] = {"id": rid}
                if body.get("report") is True:
                    data["report"] = True
                    data["notice"] = "bubble style report 仅支持 theme；样式无颜色对比度审计"
            return self._send(200, {"ok": True, "code": "ok", "message": "", "data": data})
        if action == "create":
            if body.get("id") == "locked":
                return self._send(403, {"ok": False, "code": "settings_write_disabled",
                    "message": "「允许 Agent 修改设置」开关未开启（设置页 Agent 接入）"})
            if not isinstance(body.get("sets", []), list):
                return self._send(400, {"ok": False, "code": "bad_request", "message": "参数形态非法：sets 需为字符串数组"})
            rid = body.get("id")
            rec = body.get("record")
            if not rid and isinstance(rec, dict):
                rid = rec.get("id")
            if not rid:
                msg = "缺少 id（用 id 参数指定，或在 record 条目内写 id）"
                return self._send(400, {"ok": False, "code": "validation_failed", "message": msg,
                    "data": {"ok": False, "errors": [msg], "warnings": [], "exitCode": 6}})
            if rid in ("cream", "standard", "compact", "morandi"):
                msg = f"id（{rid}）与内置{'主题' if kind == 'theme' else '样式'}冲突，请换一个 id"
                return self._send(400, {"ok": False, "code": "validation_failed", "message": msg,
                    "data": {"ok": False, "errors": [msg], "warnings": [], "exitCode": 6}})
            return self._send(200, {"ok": True, "code": "ok", "message": "", "data": {
                "ok": True, "kind": kind, "path": "/tmp/mock", "id": rid, "action": "created",
                "resolved": {"id": rid}, "warnings": [], "errors": [], "exitCode": 0}})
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
        if self.path.startswith("/api/v1/bubble/"):
            try:
                parsed = json.loads(raw) if raw else {}
            except Exception:
                parsed = {}
            return self._bubble_post(parsed if isinstance(parsed, dict) else {})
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
echo "$TOOLS" | python3 -c 'import json,sys; d=json.load(sys.stdin)["result"]["tools"]; sys.exit(0 if len(d)==25 else 1)' \
  && check "B2 MCP tools/list 25 工具" 0 || check "B2 MCP tools/list 25 工具" 1
echo "$TOOLS" | python3 -c 'import json,sys; names={t["name"] for t in json.load(sys.stdin)["result"]["tools"]}; want={"vibefocus_bubble_themes_list","vibefocus_bubble_styles_list","vibefocus_bubble_theme_template","vibefocus_bubble_style_template","vibefocus_bubble_theme_validate","vibefocus_bubble_style_validate","vibefocus_bubble_theme_export","vibefocus_bubble_style_export","vibefocus_bubble_theme_create","vibefocus_bubble_style_create"}; sys.exit(0 if want <= names else 1)' \
  && check "B6 MCP tools/list 含 10 个 vibefocus_bubble_*（T4）" 0 || check "B6 MCP tools/list 含 10 个 vibefocus_bubble_*（T4）" 1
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

# ---- D. 气泡主题/样式 HTTP API + MCP 工具端到端（T4：10 端点 1:1 工具）----
CALL=$(mcp_call '{"jsonrpc":"2.0","id":11,"method":"tools/call","params":{"name":"vibefocus_bubble_themes_list"}}')
echo "$CALL" | python3 -c 'import json,sys; r=json.load(sys.stdin)["result"]; d=json.loads(r["content"][0]["text"]); sys.exit(0 if (not r["isError"]) and d["ok"] and d["data"]["count"]==10 and len(d["data"]["fields"])==47 and d["data"]["themes"][0]["id"]=="cream" else 1)' \
  && check "D1 MCP bubble_themes_list 真打 GET /api/v1/bubble/themes（count 10 / fields 47）" 0 || check "D1 MCP bubble_themes_list 真打 GET /api/v1/bubble/themes（count 10 / fields 47）" 1
CALL=$(mcp_call '{"jsonrpc":"2.0","id":12,"method":"tools/call","params":{"name":"vibefocus_bubble_styles_list"}}')
echo "$CALL" | python3 -c 'import json,sys; r=json.load(sys.stdin)["result"]; d=json.loads(r["content"][0]["text"]); sys.exit(0 if (not r["isError"]) and d["ok"] and d["data"]["count"]==6 and len(d["data"]["fields"])==100 else 1)' \
  && check "D2 MCP bubble_styles_list 真打 GET /api/v1/bubble/styles（count 6 / fields 100）" 0 || check "D2 MCP bubble_styles_list 真打 GET /api/v1/bubble/styles（count 6 / fields 100）" 1
CALL=$(mcp_call '{"jsonrpc":"2.0","id":13,"method":"tools/call","params":{"name":"vibefocus_bubble_theme_validate","arguments":{"record":{"id":"x","parent":"cream","accent":"#1E7FC2"},"extra":1}}}')
echo "$CALL" | python3 -c 'import json,sys; r=json.load(sys.stdin)["result"]; d=json.loads(r["content"][0]["text"]); sys.exit(0 if (not r["isError"]) and d["ok"] and d["data"]["ok"] and "x" in d["data"]["entries"] else 1)' \
  && check "D3 MCP bubble_theme_validate 合法 record → 200 ok" 0 || check "D3 MCP bubble_theme_validate 合法 record → 200 ok" 1
CALL=$(mcp_call '{"jsonrpc":"2.0","id":14,"method":"tools/call","params":{"name":"vibefocus_bubble_theme_validate","arguments":{"record":{"id":"x","parent":"cream","accent":"zzz"}}}}')
echo "$CALL" | python3 -c 'import json,sys; r=json.load(sys.stdin)["result"]; d=json.loads(r["content"][0]["text"]); sys.exit(0 if r["isError"] and d["code"]=="validation_failed" and any("色值非法" in e for e in d["data"]["errors"]) else 1)' \
  && check "D4 MCP bubble_theme_validate 非法色 → 400 validation_failed → isError" 0 || check "D4 MCP bubble_theme_validate 非法色 → 400 validation_failed → isError" 1
CALL=$(mcp_call '{"jsonrpc":"2.0","id":15,"method":"tools/call","params":{"name":"vibefocus_bubble_style_validate","arguments":{"record":{"id":"s","parent":"ghost"}}}}')
echo "$CALL" | python3 -c 'import json,sys; r=json.load(sys.stdin)["result"]; sys.exit(0 if r["isError"] else 1)' \
  && check "D5 MCP bubble_style_validate parent 缺失 → 400 → isError" 0 || check "D5 MCP bubble_style_validate parent 缺失 → 400 → isError" 1
CALL=$(mcp_call '{"jsonrpc":"2.0","id":16,"method":"tools/call","params":{"name":"vibefocus_bubble_theme_export","arguments":{"id":"morandi","report":true}}}')
echo "$CALL" | python3 -c 'import json,sys; r=json.load(sys.stdin)["result"]; d=json.loads(r["content"][0]["text"]); sys.exit(0 if (not r["isError"]) and d["data"]["contrast"]["lowCount"]==0 and d["data"]["report"] and d["data"]["resolved"]["id"]=="morandi" else 1)' \
  && check "D6 MCP bubble_theme_export id+report → contrast.lowCount 0" 0 || check "D6 MCP bubble_theme_export id+report → contrast.lowCount 0" 1
CALL=$(mcp_call '{"jsonrpc":"2.0","id":17,"method":"tools/call","params":{"name":"vibefocus_bubble_style_export","arguments":{"id":"compact","report":true}}}')
echo "$CALL" | python3 -c 'import json,sys; r=json.load(sys.stdin)["result"]; d=json.loads(r["content"][0]["text"]); sys.exit(0 if (not r["isError"]) and "仅支持 theme" in d["data"]["notice"] and d["data"]["resolved"]["id"]=="compact" else 1)' \
  && check "D7 MCP bubble_style_export report → notice 仅支持 theme" 0 || check "D7 MCP bubble_style_export report → notice 仅支持 theme" 1
CALL=$(mcp_call '{"jsonrpc":"2.0","id":18,"method":"tools/call","params":{"name":"vibefocus_bubble_theme_create","arguments":{"id":"api-e2e","from":"cream","sets":["accent=#1E7FC2"]}}}')
echo "$CALL" | python3 -c 'import json,sys; r=json.load(sys.stdin)["result"]; d=json.loads(r["content"][0]["text"]); sys.exit(0 if (not r["isError"]) and d["ok"] and d["data"]["action"]=="created" and d["data"]["id"]=="api-e2e" else 1)' \
  && check "D8 MCP bubble_theme_create → action created" 0 || check "D8 MCP bubble_theme_create → action created" 1
CALL=$(mcp_call '{"jsonrpc":"2.0","id":19,"method":"tools/call","params":{"name":"vibefocus_bubble_style_create","arguments":{"id":"locked","from":"compact","sets":["barHeight=24"]}}}')
echo "$CALL" | python3 -c 'import json,sys; r=json.load(sys.stdin)["result"]; d=json.loads(r["content"][0]["text"]); sys.exit(0 if r["isError"] and d["code"]=="settings_write_disabled" else 1)' \
  && check "D9 MCP bubble_style_create 未授权（403）→ isError + settings_write_disabled" 0 || check "D9 MCP bubble_style_create 未授权（403）→ isError + settings_write_disabled" 1
CALL=$(mcp_call '{"jsonrpc":"2.0","id":20,"method":"tools/call","params":{"name":"vibefocus_bubble_theme_create","arguments":{"id":"cream"}}}')
echo "$CALL" | python3 -c 'import json,sys; r=json.load(sys.stdin)["result"]; sys.exit(0 if r["isError"] else 1)' \
  && check "D10 MCP bubble_theme_create 内置 id 冲突 → 400 → isError" 0 || check "D10 MCP bubble_theme_create 内置 id 冲突 → 400 → isError" 1
CALL=$(mcp_call '{"jsonrpc":"2.0","id":21,"method":"tools/call","params":{"name":"vibefocus_bubble_style_create","arguments":{"id":"api-style","sets":1}}}')
echo "$CALL" | python3 -c 'import json,sys; r=json.load(sys.stdin)["result"]; d=json.loads(r["content"][0]["text"]); sys.exit(0 if r["isError"] and d["code"]=="bad_request" else 1)' \
  && check "D11 MCP bubble_style_create 参数形态非法 → 400 bad_request" 0 || check "D11 MCP bubble_style_create 参数形态非法 → 400 bad_request" 1
CALL=$(mcp_call '{"jsonrpc":"2.0","id":22,"method":"tools/call","params":{"name":"vibefocus_bubble_theme_template"}}')
echo "$CALL" | python3 -c 'import json,sys; r=json.load(sys.stdin)["result"]; d=json.loads(r["content"][0]["text"]); sys.exit(0 if (not r["isError"]) and d["ok"] and d["data"]["_readme"] and [t["id"] for t in d["data"]["themes"]]==["ocean","my-paper","ink-frame"] else 1)' \
  && check "D15 MCP bubble_theme_template → POST /api/v1/bubble/theme/template（3 套示例）" 0 || check "D15 MCP bubble_theme_template → POST /api/v1/bubble/theme/template（3 套示例）" 1
CALL=$(mcp_call '{"jsonrpc":"2.0","id":23,"method":"tools/call","params":{"name":"vibefocus_bubble_style_template"}}')
echo "$CALL" | python3 -c 'import json,sys; r=json.load(sys.stdin)["result"]; d=json.loads(r["content"][0]["text"]); sys.exit(0 if (not r["isError"]) and d["ok"] and d["data"]["_readme"] and [s["id"] for s in d["data"]["styles"]]==["dense-hint","wide-relaxed"] else 1)' \
  && check "D16 MCP bubble_style_template → POST /api/v1/bubble/style/template（2 套示例）" 0 || check "D16 MCP bubble_style_template → POST /api/v1/bubble/style/template（2 套示例）" 1
# 10 个端点全部经真实 MCP 工具 → curl 打到模拟 App（请求日志逐条核对）
ALL10=1
for route in "GET /api/v1/bubble/themes" "GET /api/v1/bubble/styles" "POST /api/v1/bubble/theme/template" "POST /api/v1/bubble/style/template" "POST /api/v1/bubble/theme/validate" "POST /api/v1/bubble/style/validate" "POST /api/v1/bubble/theme/export" "POST /api/v1/bubble/style/export" "POST /api/v1/bubble/theme/create" "POST /api/v1/bubble/style/create"; do
  grep -q "^$route" "$TH/requests.log" || ALL10=0
done
[ "$ALL10" -eq 1 ] && check "D12 10 个 bubble 端点全被 MCP→curl 实际打到（requests.log）" 0 || check "D12 10 个 bubble 端点全被 MCP→curl 实际打到（requests.log）" 1
grep -qE "^POST /api/v1/bubble/theme/template[[:space:]]*$" "$TH/requests.log" \
  && grep -qE "^POST /api/v1/bubble/style/template[[:space:]]*$" "$TH/requests.log" \
  && check "D17 MCP bubble_*_template 无参数不发 body（requests.log 空体）" 0 || check "D17 MCP bubble_*_template 无参数不发 body（requests.log 空体）" 1
grep "^POST /api/v1/bubble/theme/validate" "$TH/requests.log" | grep -q '"record"' \
  && ! grep "^POST /api/v1/bubble/theme/validate" "$TH/requests.log" | grep -q '"extra"' \
  && check "D13 MCP 参数白名单透传：record 进 body、extra 被滤（requests.log）" 0 || check "D13 MCP 参数白名单透传：record 进 body、extra 被滤（requests.log）" 1
grep "^POST /api/v1/bubble/theme/create" "$TH/requests.log" | grep -q '"sets":\["accent=#1E7FC2"\]' \
  && check "D14 bubble_theme_create body 透传 id/from/sets（requests.log）" 0 || check "D14 bubble_theme_create body 透传 id/from/sets（requests.log）" 1

# ---- E. CLI --remote 转发全部 10 个 bubble 端点（T4：CLI ↔ HTTP 能力对齐）----
# 记录 E 段起点行号，收尾用「E 段新增请求日志」核对 10 条路由全部由 CLI→curl 实际打到。
E_START=$(wc -l < "$TH/requests.log")
e_reset() { : > "$TH/e_out.txt"; }
e_run() { set +e; VIBEFOCUS_CLI_HOME="$TH" "$CLI" "$@" > "$TH/e_out.txt" 2> "$TH/e_err.txt"; E_RC=$?; set -e; }

# E1 theme list --remote
e_run bubble theme list --remote
[ "$E_RC" -eq 0 ] && python3 -c 'import json,sys; d=json.load(open(sys.argv[1]))["data"]; sys.exit(0 if d["count"]==10 and len(d["fields"])==47 and d["themes"][0]["id"]=="cream" else 1)' "$TH/e_out.txt" \
  && check "E1 CLI bubble theme list --remote → GET /api/v1/bubble/themes（count 10 / fields 47）" 0 || check "E1 CLI bubble theme list --remote → GET /api/v1/bubble/themes（count 10 / fields 47）" 1

# E2 style list --remote
e_run bubble style list --remote
[ "$E_RC" -eq 0 ] && python3 -c 'import json,sys; d=json.load(open(sys.argv[1]))["data"]; sys.exit(0 if d["count"]==6 and len(d["fields"])==100 else 1)' "$TH/e_out.txt" \
  && check "E2 CLI bubble style list --remote → GET /api/v1/bubble/styles（count 6 / fields 100）" 0 || check "E2 CLI bubble style list --remote → GET /api/v1/bubble/styles（count 6 / fields 100）" 1

# E3 theme validate --remote --stdin（合法 record 注入 body）
printf '%s' '{"id":"x","parent":"cream","accent":"#1E7FC2"}' > "$TH/e_in.json"
{ set +e; VIBEFOCUS_CLI_HOME="$TH" "$CLI" bubble theme validate --remote --stdin < "$TH/e_in.json" > "$TH/e_out.txt" 2> "$TH/e_err.txt"; E_RC=$?; set -e; }
[ "$E_RC" -eq 0 ] && python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if d["ok"] and d["data"]["ok"] and "x" in d["data"]["entries"] else 1)' "$TH/e_out.txt" \
  && check "E3 CLI bubble theme validate --remote --stdin 合法 → 退 0 + data.ok" 0 || check "E3 CLI bubble theme validate --remote --stdin 合法 → 退 0 + data.ok" 1

# E4 style validate --remote --stdin（合法 record 注入 body）
printf '%s' '{"id":"s","parent":"standard"}' > "$TH/e_in.json"
{ set +e; VIBEFOCUS_CLI_HOME="$TH" "$CLI" bubble style validate --remote --stdin < "$TH/e_in.json" > "$TH/e_out.txt" 2> "$TH/e_err.txt"; E_RC=$?; set -e; }
[ "$E_RC" -eq 0 ] && python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if d["ok"] and d["data"]["ok"] and "s" in d["data"]["entries"] else 1)' "$TH/e_out.txt" \
  && check "E4 CLI bubble style validate --remote --stdin 合法 → 退 0 + data.ok" 0 || check "E4 CLI bubble style validate --remote --stdin 合法 → 退 0 + data.ok" 1

# E5 theme validate --remote --stdin 非法色 → 400 → 退 6 + validation_failed
printf '%s' '{"id":"x","parent":"cream","accent":"zzz"}' > "$TH/e_in.json"
{ set +e; VIBEFOCUS_CLI_HOME="$TH" "$CLI" bubble theme validate --remote --stdin < "$TH/e_in.json" > "$TH/e_out.txt" 2> "$TH/e_err.txt"; E_RC=$?; set -e; }
[ "$E_RC" -eq 6 ] && python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); errs="".join(d["data"]["errors"]); sys.exit(0 if (not d["ok"]) and d["code"]=="validation_failed" and "色值非法" in errs else 1)' "$TH/e_out.txt" \
  && check "E5 CLI theme validate --remote 非法色 → 400 validation_failed → 退 6" 0 || check "E5 CLI theme validate --remote 非法色 → 400 validation_failed → 退 6" 1

# E6 style validate --remote --stdin parent 缺失 → 400 → 退 6
printf '%s' '{"id":"s","parent":"ghost"}' > "$TH/e_in.json"
{ set +e; VIBEFOCUS_CLI_HOME="$TH" "$CLI" bubble style validate --remote --stdin < "$TH/e_in.json" > "$TH/e_out.txt" 2> "$TH/e_err.txt"; E_RC=$?; set -e; }
[ "$E_RC" -eq 6 ] && python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if (not d["ok"]) and d["code"]=="validation_failed" else 1)' "$TH/e_out.txt" \
  && check "E6 CLI style validate --remote parent 缺失 → 400 → 退 6" 0 || check "E6 CLI style validate --remote parent 缺失 → 400 → 退 6" 1

# E7 theme validate --remote 无 file/stdin → 空 body 发往端点（由 App 校验用户文件）
e_run bubble theme validate --remote
[ "$E_RC" -eq 0 ] && check "E7 CLI theme validate --remote 无输入 → 200 空 body 请求（App 校验用户文件）" 0 || check "E7 CLI theme validate --remote 无输入 → 200 空 body 请求（App 校验用户文件）" 1

# E8 theme export --remote --id morandi（id 控制键进 body）
e_run bubble theme export --remote --id morandi
[ "$E_RC" -eq 0 ] && python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if d["ok"] and d["data"]["resolved"]["id"]=="morandi" else 1)' "$TH/e_out.txt" \
  && check "E8 CLI theme export --remote --id morandi → resolved.id=morandi" 0 || check "E8 CLI theme export --remote --id morandi → resolved.id=morandi" 1

# E9 theme report --remote --id morandi（report:true 控制键）
e_run bubble theme report --remote --id morandi
[ "$E_RC" -eq 0 ] && python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if d["data"]["report"] and d["data"]["contrast"]["lowCount"]==0 and d["data"]["resolved"]["id"]=="morandi" else 1)' "$TH/e_out.txt" \
  && check "E9 CLI theme report --remote → data.report + contrast.lowCount 0" 0 || check "E9 CLI theme report --remote → data.report + contrast.lowCount 0" 1

# E10 style export --remote --id compact（report 变体走同端点且 style 提示仅支持 theme）
e_run bubble style export --remote --id compact
[ "$E_RC" -eq 0 ] && python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if d["ok"] and d["data"]["resolved"]["id"]=="compact" else 1)' "$TH/e_out.txt" \
  && check "E10 CLI style export --remote --id compact → resolved.id=compact" 0 || check "E10 CLI style export --remote --id compact → resolved.id=compact" 1

# E11 theme export --remote --stdin record 注入
printf '%s' '{"id":"r-r","parent":"morandi"}' > "$TH/e_in.json"
{ set +e; VIBEFOCUS_CLI_HOME="$TH" "$CLI" bubble theme export --remote --stdin < "$TH/e_in.json" > "$TH/e_out.txt" 2> "$TH/e_err.txt"; E_RC=$?; set -e; }
[ "$E_RC" -eq 0 ] && python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if d["ok"] and d["data"]["resolved"]["id"]=="cream" else 1)' "$TH/e_out.txt" \
  && check "E11 CLI theme export --remote --stdin → body 含 record 且 200" 0 || check "E11 CLI theme export --remote --stdin → body 含 record 且 200" 1

# E12 theme create --remote --id/--from/--set → action created
e_run bubble theme create --remote --id api-e2e --from cream --set accent=#1E7FC2
[ "$E_RC" -eq 0 ] && python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if d["ok"] and d["data"]["action"]=="created" and d["data"]["id"]=="api-e2e" else 1)' "$TH/e_out.txt" \
  && check "E12 CLI theme create --remote --id/--from/--set → action created" 0 || check "E12 CLI theme create --remote --id/--from/--set → action created" 1

# E13 style create --remote --id locked → 403 settings_write_disabled → 退 5
e_run bubble style create --remote --id locked --from compact --set barHeight=24
[ "$E_RC" -eq 5 ] && python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if (not d["ok"]) and d["code"]=="settings_write_disabled" else 1)' "$TH/e_out.txt" \
  && check "E13 CLI style create --remote 未授权 → 403 settings_write_disabled → 退 5" 0 || check "E13 CLI style create --remote 未授权 → 403 settings_write_disabled → 退 5" 1

# E14 theme create --remote --id cream 内置冲突 → 400 → 退 6
e_run bubble theme create --remote --id cream
[ "$E_RC" -eq 6 ] && python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if d["code"]=="validation_failed" else 1)' "$TH/e_out.txt" \
  && check "E14 CLI theme create --remote 内置 id 冲突 → 400 → 退 6" 0 || check "E14 CLI theme create --remote 内置 id 冲突 → 400 → 退 6" 1

# E15 theme create --remote --stdin 条目 record 内 id（无顶层 --id）
printf '%s' '{"id":"from-record","parent":"cream"}' > "$TH/e_in.json"
{ set +e; VIBEFOCUS_CLI_HOME="$TH" "$CLI" bubble theme create --remote --stdin < "$TH/e_in.json" > "$TH/e_out.txt" 2> "$TH/e_err.txt"; E_RC=$?; set -e; }
[ "$E_RC" -eq 0 ] && python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if d["ok"] and d["data"]["id"]=="from-record" else 1)' "$TH/e_out.txt" \
  && check "E15 CLI theme create --remote --stdin → record.id 生效 → created" 0 || check "E15 CLI theme create --remote --stdin → record.id 生效 → created" 1

# E16 --file 缺失：本地退 6 且不发请求
E_BEFORE=$(wc -l < "$TH/requests.log")
e_run bubble theme validate --remote --file "$TH/no-such-file.json"
E_AFTER=$(wc -l < "$TH/requests.log")
[ "$E_RC" -eq 6 ] && [ "$E_BEFORE" -eq "$E_AFTER" ] \
  && check "E16 CLI --remote --file 缺失 → 本地退 6 不发请求（requests.log 行数不变）" 0 || check "E16 CLI --remote --file 缺失 → 本地退 6 不发请求（requests.log 行数不变）" 1

# E17 --file 坏 JSON（export 条目模式）：本地退 6 且不发请求
printf '%s' 'not-json' > "$TH/bad-entry.json"
e_run bubble theme export --remote --file "$TH/bad-entry.json"
[ "$E_RC" -eq 6 ] && check "E17 CLI --remote --file 坏 JSON 条目 → 本地退 6" 0 || check "E17 CLI --remote --file 坏 JSON 条目 → 本地退 6" 1

# E25 theme template --remote → POST /api/v1/bubble/theme/template（3 套示例）
# （放在 E18 快照前，让 template 两条路由进入 e_requests.log）
e_run bubble theme template --remote
[ "$E_RC" -eq 0 ] && python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if d["ok"] and d["data"]["_readme"] and [t["id"] for t in d["data"]["themes"]]==["ocean","my-paper","ink-frame"] else 1)' "$TH/e_out.txt" \
  && check "E25 CLI bubble theme template --remote → 3 套示例模板" 0 || check "E25 CLI bubble theme template --remote → 3 套示例模板" 1

# E26 style template --remote → POST /api/v1/bubble/style/template（2 套示例）
e_run bubble style template --remote
[ "$E_RC" -eq 0 ] && python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if d["ok"] and d["data"]["_readme"] and [s["id"] for s in d["data"]["styles"]]==["dense-hint","wide-relaxed"] else 1)' "$TH/e_out.txt" \
  && check "E26 CLI bubble style template --remote → 2 套示例模板" 0 || check "E26 CLI bubble style template --remote → 2 套示例模板" 1

# E18 E 段新增请求日志核对：10 个端点全部由 CLI→curl 实际打到，且 method/path/body 精确匹配
tail -n +$((E_START+1)) "$TH/requests.log" > "$TH/e_requests.log"
ALL10E=1
for route in "GET /api/v1/bubble/themes" "GET /api/v1/bubble/styles" "POST /api/v1/bubble/theme/template" "POST /api/v1/bubble/style/template" "POST /api/v1/bubble/theme/validate" "POST /api/v1/bubble/style/validate" "POST /api/v1/bubble/theme/export" "POST /api/v1/bubble/style/export" "POST /api/v1/bubble/theme/create" "POST /api/v1/bubble/style/create"; do
  grep -q "^$route" "$TH/e_requests.log" || ALL10E=0
done
[ "$ALL10E" -eq 1 ] && check "E18 10 个 bubble 端点全被 CLI --remote → curl 实际打到（E 段 requests.log）" 0 || check "E18 10 个 bubble 端点全被 CLI --remote → curl 实际打到（E 段 requests.log）" 1
grep "^POST /api/v1/bubble/theme/validate" "$TH/e_requests.log" | head -1 | grep -q '"record"' \
  && grep "^POST /api/v1/bubble/style/validate" "$TH/e_requests.log" | head -1 | grep -q '"record"' \
  && grep "^POST /api/v1/bubble/theme/validate" "$TH/e_requests.log" | head -1 | grep -q '"parent":"cream"' \
  && check "E19 CLI --stdin 解析成 record 进 validate body（requests.log）" 0 || check "E19 CLI --stdin 解析成 record 进 validate body（requests.log）" 1
grep "^POST /api/v1/bubble/theme/export" "$TH/e_requests.log" | grep -q '"report":true' \
  && grep "^POST /api/v1/bubble/theme/export" "$TH/e_requests.log" | grep -q '"id":"morandi","report":true\|"report":true,"id":"morandi"' \
  && check "E20 theme report --remote body 透传 report:true 与 id（requests.log）" 0 || check "E20 theme report --remote body 透传 report:true 与 id（requests.log）" 1
grep "^POST /api/v1/bubble/theme/create" "$TH/e_requests.log" | head -1 | grep -q '"id":"api-e2e"' \
  && grep "^POST /api/v1/bubble/theme/create" "$TH/e_requests.log" | head -1 | grep -q '"from":"cream"' \
  && grep "^POST /api/v1/bubble/theme/create" "$TH/e_requests.log" | head -1 | grep -Fq '"sets":["accent=#1E7FC2"]' \
  && check "E21 theme create --remote body 透传 id/from/sets（requests.log）" 0 || check "E21 theme create --remote body 透传 id/from/sets（requests.log）" 1
E22_OK=$(python3 - "$TH/e_requests.log" <<'PYEOF'
import json, sys
ok = False
for line in open(sys.argv[1], encoding="utf-8", errors="replace"):
    if not line.startswith("POST /api/v1/bubble/theme/create"):
        continue
    raw = line[len("POST /api/v1/bubble/theme/create"):].strip()
    if not raw:
        continue
    body = json.loads(raw)
    if isinstance(body.get("record"), dict) and body["record"].get("id") == "from-record":
        ok = (body["record"].get("parent") == "cream") and ("id" not in body)
print("1" if ok else "0")
PYEOF
)
[ "$E22_OK" = "1" ] \
  && check "E22 theme create --remote --stdin body 含 record 且无顶层 id（requests.log）" 0 || check "E22 theme create --remote --stdin body 含 record 且无顶层 id（requests.log）" 1
grep -qE "^POST /api/v1/bubble/theme/validate[[:space:]]*$" "$TH/e_requests.log" \
  && check "E23 theme validate --remote 无输入 body 为空对象（requests.log）" 0 || check "E23 theme validate --remote 无输入 body 为空对象（requests.log）" 1
grep "^POST /api/v1/bubble/style/export" "$TH/e_requests.log" | grep -q '"id":"compact"' \
  && check "E24 style export --remote body 透传 id（requests.log）" 0 || check "E24 style export --remote body 透传 id（requests.log）" 1

# E27 template --remote 空 body（requests.log）
grep -qE "^POST /api/v1/bubble/theme/template[[:space:]]*$" "$TH/e_requests.log" \
  && grep -qE "^POST /api/v1/bubble/style/template[[:space:]]*$" "$TH/e_requests.log" \
  && check "E27 CLI template --remote 不发 body（requests.log 空体）" 0 || check "E27 CLI template --remote 不发 body（requests.log 空体）" 1

echo ""
echo "linux_cli_api_e2e_tests: $((PASS+FAIL)) checks, $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ] || exit 1
exit 0
