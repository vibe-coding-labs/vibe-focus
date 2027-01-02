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
run help | grep -q -- "--remote" && run help | grep -q "bubble theme|style list --remote" && check "A6 help 含 --remote 远程转发说明" 0 || check "A6 help 含 --remote 远程转发说明" 1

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

# ---- D. 气泡主题/样式 list（缺失/合法/损坏三态） + T2 质量元数据 ----
run bubble theme list | python3 -c 'import json,sys; d=json.load(sys.stdin); sys.exit(0 if d["count"]==10 and "warnings" not in d and all(isinstance(t.get("quality"),dict) and t["quality"].get("minTextRatio",0)>=4.5 and "grade" in t["quality"] and "lowCount" in t["quality"] for t in d["themes"]) else 1)' && check "D1 缺失主题文件 → 10 内置零告警 + 每行 quality 元数据" 0 || check "D1 缺失主题文件 → 10 内置零告警 + 每行 quality 元数据" 1
run bubble style list | python3 -c 'import json,sys; d=json.load(sys.stdin); sys.exit(0 if d["count"]==6 and "warnings" not in d else 1)' && check "D2 缺失样式文件 → 6 内置零告警" 0 || check "D2 缺失样式文件 → 6 内置零告警" 1
echo '{"themes":[{"id":"e2e-ocean","name":"海盐蓝","parent":"cream","accent":"#1E7FC2"}]}' > "$TH/.vibefocus/bubble-themes.json"
echo '{"styles":[{"id":"e2e-dense","parent":"compact","barHeight":24}]}' > "$TH/.vibefocus/bubble-styles.json"
run bubble theme list | python3 -c 'import json,sys; d=json.load(sys.stdin); c=[t for t in d["themes"] if not t["builtin"]]; sys.exit(0 if d["count"]==11 and len(c)==1 and c[0]["id"]=="e2e-ocean" and "warnings" not in d else 1)' && check "D3 合法自定义主题解析命中" 0 || check "D3 合法自定义主题解析命中" 1
run bubble style list | python3 -c 'import json,sys; d=json.load(sys.stdin); c=[s for s in d["styles"] if not s["builtin"]]; sys.exit(0 if d["count"]==7 and len(c)==1 and c[0]["id"]=="e2e-dense" and "warnings" not in d else 1)' && check "D4 合法自定义样式解析命中" 0 || check "D4 合法自定义样式解析命中" 1
echo 'not-json' > "$TH/.vibefocus/bubble-themes.json"
echo '{"id":42}' > "$TH/.vibefocus/bubble-styles.json"
run bubble theme list | python3 -c 'import json,sys; d=json.load(sys.stdin); sys.exit(0 if any("不是合法 JSON" in w for w in d.get("warnings",[])) else 1)' && check "D5 损坏主题文件仍告警" 0 || check "D5 损坏主题文件仍告警" 1
run bubble style list | python3 -c 'import json,sys; d=json.load(sys.stdin); sys.exit(0 if any("顶层必须是数组或对象" in w for w in d.get("warnings",[])) else 1)' && check "D6 损坏样式文件仍告警" 0 || check "D6 损坏样式文件仍告警" 1

# ---- E. 气泡主题/样式自建 · 校验 · 导出（T4） ----
# D 段末把用户文件写成了损坏态（not-json / {"id":42}），先清掉回到「无用户文件」。
rm -f "$TH/.vibefocus/bubble-themes.json" "$TH/.vibefocus/bubble-styles.json"
# erun <out-file> <args...>：stdout→文件，回显退出码（不因 set -e 中断）。
erun() { local out="$1"; shift; set +e; run "$@" >"$out" 2>"$out.err"; local rc=$?; set -e; echo "$rc"; }
# echeck <name> <rc> <json-file> <python-expr> [want-rc]：退出码 + JSON 断言。
echeck() {
  local name="$1" rc="$2" file="$3" expr="$4" want="${5:-0}"
  if [ "$rc" -eq "$want" ] && python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if ('"$expr"') else 1)' "$file" 2>/dev/null; then
    check "$name" 0
  else
    check "$name" 1
  fi
}

# E1 模板可照抄：theme 3 套（ocean/my-paper/ink-frame，含 version/parents/styleRef/style/styleParent），style 2 套
RC=$(erun "$TH/e1t.json" bubble theme template)
echeck "E1 theme template 退 0 / 3 套示例 / 新字段齐全" "$RC" "$TH/e1t.json" \
  'd["_readme"] is not None and [t["id"] for t in d["themes"]] == ["ocean","my-paper","ink-frame"] and d["themes"][0].get("version")==1 and d["themes"][0].get("parents")==["cream","paper"] and d["themes"][1].get("styleParent")=="compact" and d["themes"][1].get("style",{}).get("barHeight")==24 and d["themes"][2].get("styleRef")=="dense-hint"'
RC=$(erun "$TH/e1s.json" bubble style template)
echeck "E1 style template 退 0 / 2 套示例 / 新字段齐全" "$RC" "$TH/e1s.json" \
  'd["_readme"] is not None and [s["id"] for s in d["styles"]] == ["dense-hint","wide-relaxed"] and d["styles"][0].get("version")==1 and d["styles"][0].get("parents")==["compact","standard"]'

# E2 list 输出完整字段规范：fields/spec 47（theme）/ 100（style）
RC=$(erun "$TH/e2t.json" bubble theme list)
echeck "E2 theme list 输出 fields(47)/spec(47)" "$RC" "$TH/e2t.json" 'len(d["fields"])==47 and len(d["spec"])==47 and "styleRef" in d["fields"]'
RC=$(erun "$TH/e2s.json" bubble style list)
echeck "E2 style list 输出 fields(100)/spec(100)" "$RC" "$TH/e2s.json" 'len(d["fields"])==100 and len(d["spec"])==100 and "version" in d["fields"]'

# E3 theme create：--from/--set 写盘 0600 + resolved 反映新值 + 同 id 再执行 updated
RC=$(erun "$TH/e3c.json" bubble theme create --id e2e-ink --from cream --set accent=#1E7FC2 --set background.light=#FFFFFF --set background.dark=#101418)
echeck "E3 theme create 退 0 / action=created / resolved 新值" "$RC" "$TH/e3c.json" \
  'd["ok"] is True and d["kind"]=="theme" and d["action"]=="created" and d["id"]=="e2e-ink" and d["exitCode"]==0 and d["resolved"]["id"]=="e2e-ink" and d["resolved"]["parent"]=="cream" and d["resolved"]["accent"]["light"]=="#1E7FC2" and d["resolved"]["accent"]["dark"]=="#1E7FC2" and d["resolved"]["background"]["light"]=="#FFFFFF" and d["resolved"]["background"]["dark"]=="#101418" and d["resolved"]["style"] is None'
[ "$(stat -c '%a' "$TH/.vibefocus/bubble-themes.json")" = "600" ] && check "E3 用户主题文件 0600 权限" 0 || check "E3 用户主题文件 0600 权限" 1
RC=$(erun "$TH/e3u.json" bubble theme create --id e2e-ink --from cream --set accent=#224466)
echeck "E3 theme create 同 id 再执行 → action=updated / resolved 更新" "$RC" "$TH/e3u.json" \
  'd["ok"] is True and d["action"]=="updated" and d["resolved"]["accent"]["light"]=="#224466"'
python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); ids=[t["id"] for t in d["themes"]]; sys.exit(0 if ids.count("e2e-ink")==1 else 1)' "$TH/.vibefocus/bubble-themes.json" \
  && check "E3 同 id 覆盖不产生重复条目" 0 || check "E3 同 id 覆盖不产生重复条目" 1

# E4 style create：--from/--set 写盘 0600 + list 命中
RC=$(erun "$TH/e4c.json" bubble style create --id e2e-dense2 --from compact --set barHeight=24 --set showHint=true)
echeck "E4 style create 退 0 / action=created / resolved 新值" "$RC" "$TH/e4c.json" \
  'd["ok"] is True and d["kind"]=="style" and d["action"]=="created" and d["id"]=="e2e-dense2" and d["resolved"]["id"]=="e2e-dense2" and d["resolved"]["parent"]=="compact" and d["resolved"]["barHeight"]==24 and d["resolved"]["showHint"] is True'
[ "$(stat -c '%a' "$TH/.vibefocus/bubble-styles.json")" = "600" ] && check "E4 用户样式文件 0600 权限" 0 || check "E4 用户样式文件 0600 权限" 1
RC=$(erun "$TH/e4l.json" bubble style list)
echeck "E4 style list 缺失/命中用户样式（count=7）" "$RC" "$TH/e4l.json" \
  'd["count"]==7 and any(s["id"]=="e2e-dense2" and not s["builtin"] for s in d["styles"]) and "warnings" not in d'

# E5 --file / --stdin 输入
printf '%s' '{"id":"e2e-file","parent":"sakura","accent":"#123456"}' > "$TH/in-theme.json"
RC=$(erun "$TH/e5f.json" bubble theme create --file "$TH/in-theme.json")
echeck "E5 theme create --file（id 与 parent 取自条目）" "$RC" "$TH/e5f.json" \
  'd["ok"] is True and d["id"]=="e2e-file" and d["resolved"]["parent"]=="sakura" and d["resolved"]["accent"]["light"]=="#123456"'
set +e; printf '%s' '{"styles":[{"id":"e2e-stdin","parent":"relaxed"}]}' | VIBEFOCUS_CLI_HOME="$TH" "$BIN" bubble style create --stdin > "$TH/e5s.json" 2>"$TH/e5s.err"; RC=$?; set -e
echeck "E5 style create --stdin（数组包装形态）" "$RC" "$TH/e5s.json" \
  'd["ok"] is True and d["id"]=="e2e-stdin" and d["resolved"]["parent"]=="relaxed"'

# E6 未知键保留（顶层/旧条目/新增 --set 自定义键）+ warning
printf '%s' '{"extraTop":{"k":1},"themes":[{"id":"keep-me","parent":"cream","myNote":"hi"}]}' > "$TH/.vibefocus/bubble-themes.json"
RC=$(erun "$TH/e6.json" bubble theme create --id e2e-keep --from cream --set myCustomKey=hello)
echeck "E6 create 遇自定义键 → warnings 含未知字段" "$RC" "$TH/e6.json" \
  'd["ok"] is True and any("未知字段（myCustomKey）" in w for w in d["warnings"]) and len(d["resolved"])==47'
python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); m={t["id"]:t for t in d["themes"]}; sys.exit(0 if d.get("extraTop",{}).get("k")==1 and m["keep-me"].get("myNote")=="hi" and m["e2e-keep"].get("myCustomKey")=="hello" else 1)' "$TH/.vibefocus/bubble-themes.json" \
  && check "E6 顶层未知键与旧条目未知键原样保留" 0 || check "E6 顶层未知键与旧条目未知键原样保留" 1

# E7 validate：合法/非法各态（--file / --stdin / 无参用户文件）
RC=$(erun "$TH/e7ok.json" bubble theme validate --file "$TH/e1t.json")
echeck "E7 validate 合法模板 → 退 0 / source=file / count=3 / entries 排序" "$RC" "$TH/e7ok.json" \
  'd["ok"] is True and d["source"]=="file" and d["count"]==3 and d["entries"]==["ink-frame","my-paper","ocean"] and d["errors"]==[] and d["warnings"]==[] and d["exitCode"]==0'
RC=$(erun "$TH/e7usr.json" bubble theme validate)
echeck "E7 validate 无参合法用户文件 → 退 0 / source=user / entries 含 keep-me" "$RC" "$TH/e7usr.json" \
  'd["ok"] is True and d["source"]=="user" and d["exitCode"]==0 and "keep-me" in d["entries"] and "e2e-keep" in d["entries"] and d["errors"]==[]'
printf '%s' 'not-json' > "$TH/bad-nj.json"
RC=$(erun "$TH/e7nj.json" bubble theme validate --file "$TH/bad-nj.json")
echeck "E7 validate 非法 JSON → 退 6 / 不是合法 JSON" "$RC" "$TH/e7nj.json" \
  'd["ok"] is False and d["exitCode"]==6 and any("不是合法 JSON" in e for e in d["errors"])' 6
printf '%s' '{"themes":[{"id":"bad","parent":"cream","accent":"zzz"}]}' > "$TH/bad-color.json"
RC=$(erun "$TH/e7bc.json" bubble theme validate --file "$TH/bad-color.json")
echeck "E7 validate 非法色 → 退 6 / 色值非法" "$RC" "$TH/e7bc.json" \
  'd["ok"] is False and d["exitCode"]==6 and any("色值非法" in e for e in d["errors"])' 6
printf '%s' '{"themes":[{"id":"big","parent":"cream","cornerRadius":999}]}' > "$TH/clamp.json"
RC=$(erun "$TH/e7cl.json" bubble theme validate --file "$TH/clamp.json")
echeck "E7 validate 越界 cornerRadius → 退 0 / warnings 含越界" "$RC" "$TH/e7cl.json" \
  'd["ok"] is True and d["exitCode"]==0 and any("越界" in w for w in d["warnings"]) and "big" in d["entries"] and d["errors"]==[]'
printf '%s' '{"themes":[{"id":"bb","parent":"cream","buttonStyle":"weird"}]}' > "$TH/bad-button.json"
RC=$(erun "$TH/e7bt.json" bubble theme validate --file "$TH/bad-button.json")
echeck "E7 validate 未知 buttonStyle → 退 6 / buttonStyle 未知" "$RC" "$TH/e7bt.json" \
  'd["ok"] is False and d["exitCode"]==6 and any("buttonStyle 未知" in e for e in d["errors"])' 6
printf '%s' '{"themes":[{"id":"m","parent":"ghost"}]}' > "$TH/ghost.json"
RC=$(erun "$TH/e7gp.json" bubble theme validate --file "$TH/ghost.json")
echeck "E7 validate parent 缺失 → 退 6 / 的 parent（ / entries 含 m" "$RC" "$TH/e7gp.json" \
  'd["ok"] is False and d["exitCode"]==6 and any("的 parent（" in e for e in d["errors"]) and "m" in d["entries"]' 6
printf '%s' '[{"id":"a","parent":"b"},{"id":"b","parent":"a"}]' > "$TH/cycle.json"
RC=$(erun "$TH/e7cy.json" bubble theme validate --file "$TH/cycle.json")
echeck "E7 validate parent 成环 → 退 6 / parent 成环" "$RC" "$TH/e7cy.json" \
  'd["ok"] is False and d["exitCode"]==6 and any("parent 成环" in e for e in d["errors"])' 6
set +e; printf '%s' '{"themes":[{"id":"bad","parent":"cream","accent":"zzz"}]}' | VIBEFOCUS_CLI_HOME="$TH" "$BIN" bubble theme validate --stdin > "$TH/e7st.json" 2>"$TH/e7st.err"; RC=$?; set -e
echeck "E7 validate --stdin 非法色 → 退 6 / source=stdin" "$RC" "$TH/e7st.json" \
  'd["source"]=="stdin" and d["exitCode"]==6 and any("色值非法" in e for e in d["errors"])' 6
RC=$(erun "$TH/e7miss.json" bubble theme validate --file "$TH/no-such-file.json")
echeck "E7 validate --file 不存在 → 退 6 / 文件不存在" "$RC" "$TH/e7miss.json" \
  'd["ok"] is False and d["exitCode"]==6 and any("文件不存在" in e for e in d["errors"])' 6
printf '%s' '{"styles":[{"id":"s","parent":"compact","barHeight":9999}]}' > "$TH/style-clamp.json"
RC=$(erun "$TH/e7sc.json" bubble style validate --file "$TH/style-clamp.json")
echeck "E7 style validate 越界 barHeight → 退 0 / warnings 含越界" "$RC" "$TH/e7sc.json" \
  'd["kind"]=="style" and d["ok"] is True and d["exitCode"]==0 and any("越界" in w for w in d["warnings"])'
printf '%s' '{oops' > "$TH/style-nj.json"
RC=$(erun "$TH/e7snj.json" bubble style validate --file "$TH/style-nj.json")
echeck "E7 style validate 非法 JSON → 退 6 / bubble-styles.json 前缀" "$RC" "$TH/e7snj.json" \
  'd["kind"]=="style" and d["exitCode"]==6 and any("bubble-styles.json 不是合法 JSON" in e for e in d["errors"])' 6
RC=$(erun "$TH/e7sus.json" bubble style validate)
echeck "E7 style validate 无参合法用户文件 → 退 0 / entries 含 e2e-dense2" "$RC" "$TH/e7sus.json" \
  'd["kind"]=="style" and d["ok"] is True and d["source"]=="user" and "e2e-dense2" in d["entries"] and "e2e-stdin" in d["entries"]'

# E8 export：完整 token 清单 + 当前解析结果（无参 / --id / --id 不存在 / --file）
RC=$(erun "$TH/e8t.json" bubble theme export)
echeck "E8 theme export 无参 → 退 0 / fields 47 / spec 47 / resolved / 无 effective" "$RC" "$TH/e8t.json" \
  'd["ok"] is True and d["exitCode"]==0 and len(d["fields"])==47 and len(d["spec"])==47 and isinstance(d["resolved"],dict) and "effective" not in d'
RC=$(erun "$TH/e8m.json" bubble theme export --id mono)
echeck "E8 theme export --id mono → resolved.id=mono" "$RC" "$TH/e8m.json" \
  'd["ok"] is True and d["resolved"]["id"]=="mono" and len(d["resolved"])==47'
RC=$(erun "$TH/e8g.json" bubble theme export --id ghost)
echeck "E8 theme export --id 不存在 → 退 0 + warnings 含不存在" "$RC" "$TH/e8g.json" \
  'd["ok"] is True and any("不存在" in w for w in d["warnings"]) and isinstance(d["resolved"],dict)'
RC=$(erun "$TH/e8f.json" bubble theme export --file "$TH/in-theme.json")
echeck "E8 theme export --file → resolved.id=e2e-file / accent 取自文件" "$RC" "$TH/e8f.json" \
  'd["ok"] is True and d["resolved"]["id"]=="e2e-file" and d["resolved"]["parent"]=="sakura" and d["resolved"]["accent"]["light"]=="#123456"'
RC=$(erun "$TH/e8s.json" bubble style export)
echeck "E8 style export 无参 → 退 0 / fields 100 / spec 100 / resolved + effective" "$RC" "$TH/e8s.json" \
  'd["ok"] is True and d["exitCode"]==0 and len(d["fields"])==100 and len(d["spec"])==100 and d["resolved"]["id"]=="standard" and isinstance(d["effective"],dict) and len(d["resolved"])==100'
printf '%s' '[{"id":"e2e-sfile","parent":"relaxed","rowSpacing":9}]' > "$TH/style-in.json"
RC=$(erun "$TH/e8sf.json" bubble style export --file "$TH/style-in.json")
echeck "E8 style export --file → resolved.id=e2e-sfile / rowSpacing=9" "$RC" "$TH/e8sf.json" \
  'd["ok"] is True and d["resolved"]["id"]=="e2e-sfile" and d["resolved"]["rowSpacing"]==9'

# E8b T2 contrast/report：export 带 contrast 段；report 本地子命令；低对比软 warnings 不阻止；模板零告警
RC=$(erun "$TH/e8ct.json" bubble theme export --id morandi)
echeck "E8b theme export --id morandi 带 contrast 段且 lowCount==0" "$RC" "$TH/e8ct.json" \
  'd["ok"] is True and isinstance(d.get("contrast"),dict) and d["contrast"]["id"]=="morandi" and d["contrast"]["lowCount"]==0 and d["contrast"]["minTextRatio"]>=4.5 and isinstance(d["contrast"]["light"]["pairs"],dict) and isinstance(d["contrast"]["dark"]["pairs"],dict) and "buttonLabel" in d["contrast"]["light"]'
RC=$(erun "$TH/e8cc.json" bubble theme export --id cream)
echeck "E8b theme export --id cream → contrast 段 lowCount==0 / warnings 空（退 0）" "$RC" "$TH/e8cc.json" \
  'd["ok"] is True and d["exitCode"]==0 and d["contrast"]["id"]=="cream" and d["contrast"]["lowCount"]==0 and d["warnings"]==[] and d["errors"]==[]'
RC=$(erun "$TH/e8cs.json" bubble style export --id compact)
echeck "E8b style export 不含 contrast 段" "$RC" "$TH/e8cs.json" \
  'd["ok"] is True and "contrast" not in d'
RC=$(erun "$TH/e8rp.json" bubble theme report --id morandi)
echeck "E8b theme report --id morandi → report=true / contrast 段 / warnings 空" "$RC" "$TH/e8rp.json" \
  'd["ok"] is True and d["report"] is True and d["contrast"]["id"]=="morandi" and d["contrast"]["lowCount"]==0 and d["warnings"]==[] and d["errors"]==[]'
RC=$(erun "$TH/e8rc.json" bubble theme report --id cream)
echeck "E8b theme report --id cream → contrast 段 lowCount==0 / warnings 空（退 0）" "$RC" "$TH/e8rc.json" \
  'd["ok"] is True and d["report"] is True and d["contrast"]["id"]=="cream" and d["contrast"]["lowCount"]==0 and d["warnings"]==[] and d["errors"]==[]'
printf '%s' '{"id":"e2e-rptok","parent":"morandi"}' > "$TH/rpt-in.json"
RC=$(erun "$TH/e8rt.json" bubble theme report --file "$TH/rpt-in.json")
echeck "E8b theme report --file 单条 morandi 子主题 → contrast.id / 零低对比 / warnings 空" "$RC" "$TH/e8rt.json" \
  'd["ok"] is True and d["report"] is True and isinstance(d.get("contrast"),dict) and d["contrast"]["id"]=="e2e-rptok" and d["contrast"]["lowCount"]==0 and d["contrast"]["minTextRatio"]>=4.5 and d["warnings"]==[] and d["errors"]==[]'
RC=$(erun "$TH/e8rtp.json" bubble theme report --file "$TH/e1t.json")
echeck "E8b theme report --file 模板多条目 → 退 6 / 报错恰好 1 条" "$RC" "$TH/e8rtp.json" \
  'd["ok"] is False and d["exitCode"]==6 and any("恰好包含 1 条" in e for e in d["errors"])' 6
set +e; printf '%s' '{"themes":[{"id":"e2e-rpt","parent":"sakura","dim":{"light":"#FFDDDD","dark":"#FFDDDD"}}]}' | VIBEFOCUS_CLI_HOME="$TH" "$BIN" bubble theme report --stdin > "$TH/e8rs.json" 2>"$TH/e8rs.err"; RC=$?; set -e
echeck "E8b theme report --stdin 低对比主题 → contrast.lowCount>0 / warnings 前缀" "$RC" "$TH/e8rs.json" \
  'd["ok"] is True and d["report"] is True and d["contrast"]["id"]=="e2e-rpt" and d["contrast"]["lowCount"]>0 and any(w.startswith("对比度偏低：") for w in d["warnings"])'
RC=$(erun "$TH/e8rv.json" bubble theme validate --file "$TH/e1t.json")
echeck "E8b theme validate 模板 → contrast 数组 3 套 / contrastWarnings 空 / warnings 空" "$RC" "$TH/e8rv.json" \
  'd["ok"] is True and len(d["contrast"])==3 and d["contrastWarnings"]==[] and d["warnings"]==[] and d["errors"]==[] and all(c["lowCount"]==0 for c in d["contrast"])'

# E9 用法错误退 2（invalid）
set +e
run bubble theme create >/dev/null 2>&1; RC=$?
set -e; [ "$RC" -eq 2 ] && check "E9 create 缺 --id/--file/--stdin 退 2" 0 || check "E9 create 缺 --id/--file/--stdin 退 2" 1
set +e
run bubble theme create --id x --set noeq >/dev/null 2>&1; RC=$?
set -e; [ "$RC" -eq 2 ] && check "E9 create --set 缺等号退 2" 0 || check "E9 create --set 缺等号退 2" 1
set +e
run bubble theme create --id x --set =v >/dev/null 2>&1; RC=$?
set -e; [ "$RC" -eq 2 ] && check "E9 create --set 空键退 2" 0 || check "E9 create --set 空键退 2" 1
set +e
run bubble theme create --id x --file a --stdin >/dev/null 2>&1; RC=$?
set -e; [ "$RC" -eq 2 ] && check "E9 create --file 与 --stdin 互斥退 2" 0 || check "E9 create --file 与 --stdin 互斥退 2" 1
set +e
run bubble theme create --id x --file >/dev/null 2>&1; RC=$?
set -e; [ "$RC" -eq 2 ] && check "E9 create --file 缺值退 2" 0 || check "E9 create --file 缺值退 2" 1
set +e
run bubble theme export --badflag >/dev/null 2>&1; RC=$?
set -e; [ "$RC" -eq 2 ] && check "E9 export 未知参数退 2" 0 || check "E9 export 未知参数退 2" 1
set +e
run bubble theme validate --file "$TH/e1t.json" --stdin >/dev/null 2>&1; RC=$?
set -e; [ "$RC" -eq 2 ] && check "E9 validate --file 与 --stdin 互斥退 2" 0 || check "E9 validate --file 与 --stdin 互斥退 2" 1
set +e
run bubble style validate --file >/dev/null 2>&1; RC=$?
set -e; [ "$RC" -eq 2 ] && check "E9 validate --file 缺值退 2" 0 || check "E9 validate --file 缺值退 2" 1
set +e
run bubble theme bogus >/dev/null 2>&1; RC=$?
set -e; [ "$RC" -eq 2 ] && check "E9 未知子命令退 2" 0 || check "E9 未知子命令退 2" 1
set +e
run bubble theme report --file "$TH/e1t.json" --stdin >/dev/null 2>&1; RC=$?
set -e; [ "$RC" -eq 2 ] && check "E9 report --file 与 --stdin 互斥退 2" 0 || check "E9 report --file 与 --stdin 互斥退 2" 1
set +e
run bubble theme report --badflag >/dev/null 2>&1; RC=$?
set -e; [ "$RC" -eq 2 ] && check "E9 report 未知参数退 2" 0 || check "E9 report 未知参数退 2" 1
set +e
run bubble style report --id compact >/dev/null 2>&1; RC=$?
set -e; [ "$RC" -eq 2 ] && check "E9 style report 不支持退 2" 0 || check "E9 style report 不支持退 2" 1
set +e
run bubble theme list --remote --bad >/dev/null 2>&1; RC=$?
set -e; [ "$RC" -eq 2 ] && check "E9 remote theme list 多余参数退 2" 0 || check "E9 remote theme list 多余参数退 2" 1
set +e
run bubble style list --remote --bad >/dev/null 2>&1; RC=$?
set -e; [ "$RC" -eq 2 ] && check "E9 remote style list 多余参数退 2" 0 || check "E9 remote style list 多余参数退 2" 1
set +e
run bubble theme list --remote --remote >/dev/null 2>&1; RC=$?
set -e; [ "$RC" -eq 2 ] && check "E9 remote theme list 重复 --remote 退 2" 0 || check "E9 remote theme list 重复 --remote 退 2" 1
# E9 远端转发模板：隔离端口无监听（App 不可达 → 退 3），并验证重复/多余参数退 2
PORT_DEAD=$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1]); s.close()')
THDEAD="$TH/dead-home-template"
mkdir -p "$THDEAD/.vibefocus"
printf '{"port":%s,"token":"t"}' "$PORT_DEAD" > "$THDEAD/.vibefocus/hook-config.json"
set +e
VIBEFOCUS_CLI_HOME="$THDEAD" "$BIN" bubble theme template --remote >/dev/null 2>&1; RC=$?
set -e; [ "$RC" -eq 3 ] && check "E9 template --remote 转发到 POST template（无 App 退 3）" 0 || check "E9 template --remote 转发到 POST template（无 App 退 3）" 1
set +e
VIBEFOCUS_CLI_HOME="$THDEAD" "$BIN" bubble style template --remote >/dev/null 2>&1; RC=$?
set -e; [ "$RC" -eq 3 ] && check "E9 style template --remote 转发到 POST template（无 App 退 3）" 0 || check "E9 style template --remote 转发到 POST template（无 App 退 3）" 1
set +e
run bubble theme template --remote --remote >/dev/null 2>&1; RC=$?
set -e; [ "$RC" -eq 2 ] && check "E9 template 重复 --remote 退 2" 0 || check "E9 template 重复 --remote 退 2" 1
set +e
run bubble style template --bad >/dev/null 2>&1; RC=$?
set -e; [ "$RC" -eq 2 ] && check "E9 style template 多余参数退 2" 0 || check "E9 style template 多余参数退 2" 1
set +e
run bubble theme validate --remote --remote >/dev/null 2>&1; RC=$?
set -e; [ "$RC" -eq 2 ] && check "E9 remote validate 重复 --remote 退 2" 0 || check "E9 remote validate 重复 --remote 退 2" 1
set +e
run bubble theme export --remote --remote >/dev/null 2>&1; RC=$?
set -e; [ "$RC" -eq 2 ] && check "E9 remote export 重复 --remote 退 2" 0 || check "E9 remote export 重复 --remote 退 2" 1
set +e
run bubble theme report --remote --bad >/dev/null 2>&1; RC=$?
set -e; [ "$RC" -eq 2 ] && check "E9 remote report 未知参数退 2" 0 || check "E9 remote report 未知参数退 2" 1
set +e
run bubble theme create --remote >/dev/null 2>&1; RC=$?
set -e; [ "$RC" -eq 2 ] && check "E9 remote create 缺 --id/--file/--stdin 退 2" 0 || check "E9 remote create 缺 --id/--file/--stdin 退 2" 1
set +e
run bubble style create --remote >/dev/null 2>&1; RC=$?
set -e; [ "$RC" -eq 2 ] && check "E9 remote style create 缺 --id/--file/--stdin 退 2" 0 || check "E9 remote style create 缺 --id/--file/--stdin 退 2" 1
set +e
run bubble theme create --remote --id x --remote >/dev/null 2>&1; RC=$?
set -e; [ "$RC" -eq 2 ] && check "E9 remote create 重复 --remote 退 2" 0 || check "E9 remote create 重复 --remote 退 2" 1

# E11 --remote 无运行中 App → 退 3（appUnreachable；隔离端口无监听）
set +e
VIBEFOCUS_CLI_HOME="$THDEAD" "$BIN" bubble theme list --remote >/dev/null 2>&1; RC=$?
set -e; [ "$RC" -eq 3 ] && check "E11 --remote 无运行中 App 退 3" 0 || check "E11 --remote 无运行中 App 退 3" 1

# E10 内置 id 冲突 + 坏用户文件拒绝覆盖（原文件不变）
BEFORE_HASH=$(sha256sum "$TH/.vibefocus/bubble-themes.json" | cut -d' ' -f1)
RC=$(erun "$TH/e10c.json" bubble theme create --id cream --from paper)
echeck "E10 theme create 内置 id 冲突 → 退 6 / 文件未变" "$RC" "$TH/e10c.json" \
  'd["ok"] is False and d["exitCode"]==6 and any("与内置主题冲突" in e for e in d["errors"])' 6
[ "$BEFORE_HASH" = "$(sha256sum "$TH/.vibefocus/bubble-themes.json" | cut -d' ' -f1)" ] && check "E10 冲突时用户主题文件未被改写" 0 || check "E10 冲突时用户主题文件未被改写" 1
RC=$(erun "$TH/e10s.json" bubble style create --id standard)
echeck "E10 style create 内置 id 冲突 → 退 6" "$RC" "$TH/e10s.json" \
  'd["ok"] is False and d["exitCode"]==6 and any("与内置样式冲突" in e for e in d["errors"])' 6
printf '%s' 'not-json' > "$TH/.vibefocus/bubble-themes.json"
RC=$(erun "$TH/e10b.json" bubble theme create --id x-1 --from cream)
echeck "E10 create 遇坏用户文件 → 退 6 / 拒绝覆盖" "$RC" "$TH/e10b.json" \
  'd["ok"] is False and d["exitCode"]==6 and any("拒绝覆盖" in e for e in d["errors"])' 6
[ "$(cat "$TH/.vibefocus/bubble-themes.json")" = "not-json" ] && check "E10 坏用户文件原样未动" 0 || check "E10 坏用户文件原样未动" 1

# ---- F. 三通道一致性 + 全量对比度审计（T5；独立二进制 .build-linux-pure/linux_consistency） ----
set +e
bash scripts/linux_cli_harness.sh --consistency >"$TH/consistency.out" 2>"$TH/consistency.err"
CONS_RC=$?
set -e
[ "$CONS_RC" -eq 0 ] && check "F1 --consistency 构建并运行退 0" 0 || check "F1 --consistency 构建并运行退 0" 1
grep -qE "LinuxConsistency: [0-9]+ checks, [0-9]+ passed, 0 failed" "$TH/consistency.out" \
  && check "F2 汇总行 LinuxConsistency: N checks, 0 failed" 0 || check "F2 汇总行 LinuxConsistency: N checks, 0 failed" 1
grep -q "  FAIL" "$TH/consistency.out" && check "F3 无 FAIL 断言" 1 || check "F3 无 FAIL 断言" 0
grep -q "AgentApiEndpoint" "$TH/consistency.out" && grep -q "MCPProtocol.tools" "$TH/consistency.out" \
  && grep -q "CLI" "$TH/consistency.out" && check "F4 覆盖三通道映射（端点/MCP/CLI）" 0 || check "F4 覆盖三通道映射（端点/MCP/CLI）" 1
grep -q "对比度审计" "$TH/consistency.out" && check "F5 覆盖内置 10 主题/6 样式对比度审计" 0 || check "F5 覆盖内置 10 主题/6 样式对比度审计" 1
grep -q "G1 settings get/set" "$TH/consistency.out" && grep -q "G9 docs/design/2027-01-02-capability-coverage-matrix.md" "$TH/consistency.out" \
  && check "F6 覆盖 T7 配置项/主题/样式能力矩阵（G1–G9 settings 写通道 + 矩阵文档）" 0 || check "F6 覆盖 T7 配置项/主题/样式能力矩阵（G1–G9 settings 写通道 + 矩阵文档）" 1

echo ""
echo "linux_cli_harness_tests: $((PASS+FAIL)) checks, $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ] || exit 1
exit 0
