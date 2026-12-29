#!/bin/bash
# Linux CLI 端到端行为测试（第四十八轮 T4）
#
# 用 scripts/linux_cli_harness.sh 构建真实 Sources 的 Linux CLI 可执行文件，
# 在隔离 VIBEFOCUS_CLI_HOME（临时目录）下跑整条链路并断言输出/文件/权限：
#   help / skill list|install|uninstall [--host] / mcp status|register|unregister [--host]
#   bubble theme list / bubble style list（缺失/损坏/合法用户 JSON）
#   invalid 参数退 2、未知动词 notOurs、sessions list 空表
# 退出码：0 全部断言通过；1 断言失败；2 构建失败；3/4 环境不可用。

set -euo pipefail
cd "$(dirname "$0")/.."

if [ "$(uname -s)" != "Linux" ]; then
  echo "linux_cli_harness_tests: 仅 Linux 宿主可运行（当前 $(uname -s)），跳过" >&2
  exit 4
fi
[ -x /opt/swift/usr/bin/swiftc ] || command -v swiftc >/dev/null 2>&1 || {
  echo "linux_cli_harness_tests: 无 Swift 工具链，跳过" >&2; exit 3; }

bash scripts/linux_cli_harness.sh --build-only >/dev/null
BIN=".build-linux-pure/linux_cli_harness"
[ -x "$BIN" ] || { echo "linux_cli_harness_tests: 未产出 $BIN" >&2; exit 2; }

PASS=0; FAIL=0
check() { # check <name> <condition-exit-code>
  if [ "$2" -eq 0 ]; then PASS=$((PASS+1)); echo "  PASS  $1"; else FAIL=$((FAIL+1)); echo "  FAIL  $1"; fi
}

TH=$(mktemp -d)
trap 'rm -rf "$TH"' EXIT
mkdir -p "$TH/.vibefocus"
run() { VIBEFOCUS_CLI_HOME="$TH" "$BIN" "$@"; }

# ---- A. help / usage / invalid / notOurs ----
run help | grep -q "用法: VibeFocusHotkeys" && check "A1 help 打印用法退 0" 0 || check "A1 help 打印用法退 0" 1
run help >/dev/null 2>&1; [ $? -eq 0 ] && check "A2 help 退出码 0" 0 || check "A2 help 退出码 0" 1
set +e; run skill list --host evil >/dev/null 2>"$TH/err.txt"; RC=$?; set -e
[ "$RC" -eq 2 ] && grep -q "host 须为 claude|codex|both" "$TH/err.txt" && check "A3 非法 --host 退 2 + 用法提示" 0 || check "A3 非法 --host 退 2 + 用法提示" 1
set +e; OUT=$("$BIN" bogus); RC=$?; set -e
[ "$RC" -eq 0 ] && [ "$OUT" = "notOurs" ] && check "A4 未知动词 → notOurs 退 0" 0 || check "A4 未知动词 → notOurs 退 0" 1
run sessions list | python3 -c 'import json,sys; d=json.load(sys.stdin); sys.exit(0 if d["count"]==0 else 1)' && check "A5 sessions list 空表 JSON" 0 || check "A5 sessions list 空表 JSON" 1

# ---- B. skill 全链路（双宿主） ----
run skill list --host both | python3 -c 'import json,sys; d=json.load(sys.stdin)["skills"]; sys.exit(0 if len(d)==2 and all(not r["installed"] for r in d) else 1)' && check "B1 初始两宿主未装" 0 || check "B1 初始两宿主未装" 1
run skill install --host both >/dev/null 2>&1 && check "B2 skill install --host both 退 0" 0 || check "B2 skill install --host both 退 0" 1
[ -f "$TH/.claude/skills/vibefocus/SKILL.md" ] && [ -f "$TH/.codex/skills/vibefocus/SKILL.md" ] && check "B3 两宿主 SKILL.md 落盘" 0 || check "B3 两宿主 SKILL.md 落盘" 1
[ "$(stat -c '%a' "$TH/.claude/skills/vibefocus/SKILL.md")" = "600" ] && [ "$(stat -c '%a' "$TH/.codex/skills/vibefocus/SKILL.md")" = "600" ] && check "B4 技能文件 0600 权限" 0 || check "B4 技能文件 0600 权限" 1
grep -q "name: vibefocus" "$TH/.codex/skills/vibefocus/SKILL.md" && grep -q "skill install" "$TH/.codex/skills/vibefocus/SKILL.md" && check "B5 SKILL 含 frontmatter 与新命令" 0 || check "B5 SKILL 含 frontmatter 与新命令" 1
run skill list --host both | python3 -c 'import json,sys; d=json.load(sys.stdin)["skills"]; sys.exit(0 if all(r["installed"] for r in d) else 1)' && check "B6 list 两宿主 installed=true" 0 || check "B6 list 两宿主 installed=true" 1
run skill install --host both | python3 -c 'import json,sys; d=json.load(sys.stdin)["results"]; sys.exit(0 if all(r["ok"] and not r["changed"] for r in d) else 1)' && check "B7 重装幂等 changed=false" 0 || check "B7 重装幂等 changed=false" 1
run skill uninstall --host both >/dev/null 2>&1 && [ ! -e "$TH/.claude/skills/vibefocus" ] && [ ! -e "$TH/.codex/skills/vibefocus" ] && check "B8 卸载清空两宿主目录" 0 || check "B8 卸载清空两宿主目录" 1
run skill uninstall --host both >/dev/null 2>&1 && check "B9 未装卸载幂等退 0" 0 || check "B9 未装卸载幂等退 0" 1

# ---- C. mcp 全链路（桥路径注入缝） ----
touch "$TH/VibeFocusMCP"; chmod +x "$TH/VibeFocusMCP"
mrun() { VIBEFOCUS_CLI_HOME="$TH" VIBEFOCUS_MCP_BINARY="$TH/VibeFocusMCP" "$BIN" "$@"; }
mrun mcp register --host both >/dev/null 2>&1 && check "C1 mcp register --host both 退 0" 0 || check "C1 mcp register --host both 退 0" 1
TH="$TH" python3 -c 'import json,sys,os; h=os.environ["TH"]; d=json.load(open(h+"/.claude.json")); sys.exit(0 if d["mcpServers"]["vibefocus"]["command"]==h+"/VibeFocusMCP" else 1)' 2>/dev/null && check "C2 .claude.json 含 mcpServers.vibefocus.command" 0 || check "C2 .claude.json 含 mcpServers.vibefocus.command" 1
grep -q "# BEGIN vibe-focus managed (mcp)" "$TH/.codex/config.toml" && grep -q "command = \"$TH/VibeFocusMCP\"" "$TH/.codex/config.toml" && check "C3 codex config.toml 写入标记块" 0 || check "C3 codex config.toml 写入标记块" 1
mrun mcp status --host both | python3 -c 'import json,sys; d=json.load(sys.stdin)["mcp"]; sys.exit(0 if all(r["registered"] for r in d) else 1)' && check "C4 mcp status 两宿主 registered=true" 0 || check "C4 mcp status 两宿主 registered=true" 1
mrun mcp register --host both | python3 -c 'import json,sys; d=json.load(sys.stdin)["results"]; sys.exit(0 if all(r["ok"] and not r["changed"] for r in d) else 1)' && check "C5 重复 register 幂等 changed=false" 0 || check "C5 重复 register 幂等 changed=false" 1
mrun mcp unregister --host both >/dev/null 2>&1 && ! grep -q "vibefocus" "$TH/.codex/config.toml" && check "C6 unregister 摘除 codex 标记块" 0 || check "C6 unregister 摘除 codex 标记块" 1
TH="$TH" python3 -c 'import json,os,sys; d=json.load(open(os.environ["TH"]+"/.claude.json")); sys.exit(0 if "vibefocus" not in d.get("mcpServers",{}) else 1)' 2>/dev/null && check "C7 unregister 移除 claude mcpServers.vibefocus" 0 || check "C7 unregister 移除 claude mcpServers.vibefocus" 1

# ---- D. 气泡主题/样式 list（缺失/合法/损坏三态） ----
run bubble theme list | python3 -c 'import json,sys; d=json.load(sys.stdin); sys.exit(0 if d["count"]==6 and "warnings" not in d else 1)' && check "D1 缺失主题文件 → 6 内置零告警" 0 || check "D1 缺失主题文件 → 6 内置零告警" 1
run bubble style list | python3 -c 'import json,sys; d=json.load(sys.stdin); sys.exit(0 if d["count"]==4 and "warnings" not in d else 1)' && check "D2 缺失样式文件 → 4 内置零告警" 0 || check "D2 缺失样式文件 → 4 内置零告警" 1
echo '{"themes":[{"id":"e2e-ocean","name":"海盐蓝","parent":"cream","accent":"#1E7FC2"}]}' > "$TH/.vibefocus/bubble-themes.json"
echo '{"styles":[{"id":"e2e-dense","parent":"compact","barHeight":24}]}' > "$TH/.vibefocus/bubble-styles.json"
run bubble theme list | python3 -c 'import json,sys; d=json.load(sys.stdin); c=[t for t in d["themes"] if not t["builtin"]]; sys.exit(0 if d["count"]==7 and len(c)==1 and c[0]["id"]=="e2e-ocean" and "warnings" not in d else 1)' && check "D3 合法自定义主题解析命中" 0 || check "D3 合法自定义主题解析命中" 1
run bubble style list | python3 -c 'import json,sys; d=json.load(sys.stdin); c=[s for s in d["styles"] if not s["builtin"]]; sys.exit(0 if d["count"]==5 and len(c)==1 and c[0]["id"]=="e2e-dense" and "warnings" not in d else 1)' && check "D4 合法自定义样式解析命中" 0 || check "D4 合法自定义样式解析命中" 1
echo 'not-json' > "$TH/.vibefocus/bubble-themes.json"
echo '{"id":42}' > "$TH/.vibefocus/bubble-styles.json"
run bubble theme list | python3 -c 'import json,sys; d=json.load(sys.stdin); sys.exit(0 if any("不是合法 JSON" in w for w in d.get("warnings",[])) else 1)' && check "D5 损坏主题文件仍告警" 0 || check "D5 损坏主题文件仍告警" 1
run bubble style list | python3 -c 'import json,sys; d=json.load(sys.stdin); sys.exit(0 if any("顶层必须是数组或对象" in w for w in d.get("warnings",[])) else 1)' && check "D6 损坏样式文件仍告警" 0 || check "D6 损坏样式文件仍告警" 1

echo ""
echo "linux_cli_harness_tests: $((PASS+FAIL)) checks, $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ] || exit 1
exit 0
