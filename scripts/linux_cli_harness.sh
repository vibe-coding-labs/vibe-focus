#!/bin/bash
# Linux CLI 端到端实测通道（第四十八轮 T4）
#
# 用 Linux Swift 工具链（/opt/swift/usr/bin/swiftc）把真实 Sources 的 Agent CLI 子集
# （AgentCLI/Router/Execution、AgentApiCore、AgentOnboarding、MCPRegistration、
# CGWindowEntry、LayoutAction、HotKeyConfiguration、主题/样式目录 + 纯逻辑清单）
# 编译为可执行文件，从而在 Linux 本机跑与 macOS 同构的命令链路：
#   help / skill list|install|uninstall [--host] / mcp status|register|unregister [--host]
#   bubble theme list / bubble style list（缺失/损坏/合法用户 JSON）
# AppKit/Carbon/CoreGraphics 符号由 Tests/Linux/CliStubs.swift 最小桩提供。
#
# 用法：bash scripts/linux_cli_harness.sh [--build-only] [--mcp] [--consistency] [-- <CLI 参数...>]
# 退出码：0 ok；1 --consistency 校验失败；2 编译失败；3 缺工具链；4 环境非 Linux

set -euo pipefail
cd "$(dirname "$0")/.."

if [ "$(uname -s)" != "Linux" ]; then
  echo "linux_cli_harness: 仅 Linux 宿主可运行（当前 $(uname -s)），跳过" >&2
  exit 4
fi

SWIFTC="${SWIFTC:-}"
if [ -z "$SWIFTC" ]; then
  for candidate in /opt/swift/usr/bin/swiftc "$(command -v swiftc 2>/dev/null || true)"; do
    if [ -n "$candidate" ] && [ -x "$candidate" ]; then SWIFTC="$candidate"; break; fi
  done
fi
if [ -z "$SWIFTC" ]; then
  echo "linux_cli_harness: 未找到 swiftc（设置 SWIFTC 或安装 Swift 工具链后重试）" >&2
  exit 3
fi

OUT_DIR=".build-linux-pure"
SHIMS_DIR="$OUT_DIR/shims"
BIN="$OUT_DIR/linux_cli_harness"
mkdir -p "$OUT_DIR" "$SHIMS_DIR"

# 模块垫片（CoreGraphics/Darwin/AppKit/ApplicationServices/Carbon）
for mod in CoreGraphics Darwin AppKit ApplicationServices Carbon; do
  shim_src="Tests/Linux/shims/${mod}Shim.swift"
  if [ ! -f "$shim_src" ]; then
    echo "linux_cli_harness: 缺少垫片源文件 $shim_src" >&2
    exit 2
  fi
  if ! "$SWIFTC" -emit-module -module-name "$mod" \
      -emit-module-path "$SHIMS_DIR/${mod}.swiftmodule" "$shim_src" 2>"$OUT_DIR/shim-${mod}-cli.log"; then
    echo "linux_cli_harness: ${mod} 垫片编译失败" >&2
    grep -E "error:" "$OUT_DIR/shim-${mod}-cli.log" | head -10 >&2
    exit 2
  fi
done

# 纯逻辑清单 + CLI/主题/样式真身源文件（不重复清单项）
SOURCES=()
while IFS= read -r line; do
  case "$line" in ''|'#'*) continue ;; esac
  [ -f "$line" ] || { echo "linux_cli_harness: 清单里的源文件不存在：$line" >&2; exit 2; }
  SOURCES+=("$line")
done < Tests/Linux/pure_logic_files.txt
EXTRA=(
  Sources/Api/AgentApiCore.swift
  Sources/Support/AgentCLI.swift
  Sources/Support/AgentCLI+Router.swift
  Sources/Support/AgentCLI+Execution.swift
  Sources/Support/CGWindowEntry.swift
  Sources/Layout/LayoutAction.swift
  Sources/HotKey/HotKeyConfiguration.swift
  Sources/Bubble/InputBubbleTheme.swift
  Sources/Bubble/InputBubbleThemeDocument.swift
  Sources/Bubble/InputBubbleThemeCatalog.swift
  Sources/Bubble/InputBubbleThemeCatalog+UserFiles.swift
  Sources/Bubble/InputBubbleStyle.swift
  Sources/Bubble/InputBubbleStyleCatalog.swift
  Sources/Bubble/InputBubbleSpecAuthoring.swift
  Sources/Bubble/InputBubbleSpecReport.swift
)
for f in "${EXTRA[@]}"; do
  case " ${SOURCES[*]} " in
    *" $f "*) ;;
    *) SOURCES+=("$f") ;;
  esac
done

echo "==> 编译 Linux CLI harness（${#SOURCES[@]} 个真身源文件 + 桩）"
if ! "$SWIFTC" -parse-as-library -D VIBEFOCUS_CLI_HARNESS -I "$SHIMS_DIR" -o "$BIN" \
    "${SOURCES[@]}" \
    Tests/Linux/PlatformShims.swift Tests/Linux/AppKitStubs.swift Tests/Linux/HostStubs.swift \
    Tests/Linux/CliStubs.swift Tests/Linux/LogStub.swift \
    Tests/Linux/CliMain.swift 2>"$OUT_DIR/cli-harness-build.log"; then
  echo "linux_cli_harness: 编译失败" >&2
  grep -E "error:" "$OUT_DIR/cli-harness-build.log" | head -20 >&2 || cat "$OUT_DIR/cli-harness-build.log" >&2
  exit 2
fi

# --mcp 模式：编译真实 MCPProtocol 的 Linux stdio 桥（镜像 Sources/MCPBridge/main.swift）
MCP_BIN="$OUT_DIR/linux_mcp_harness"
if [ "${1:-}" = "--mcp" ]; then
  echo "==> 编译 Linux MCP stdio 桥（真实 MCPProtocol + MCPBridge 同构壳）"
  if ! "$SWIFTC" -parse-as-library -D VIBEFOCUS_CLI_HARNESS -I "$SHIMS_DIR" -o "$MCP_BIN" \
      "${SOURCES[@]}" \
      Tests/Linux/PlatformShims.swift Tests/Linux/AppKitStubs.swift Tests/Linux/HostStubs.swift \
    Tests/Linux/CliStubs.swift Tests/Linux/LogStub.swift \
      Tests/Linux/McpBridgeHarnessMain.swift 2>"$OUT_DIR/mcp-harness-build.log"; then
    echo "linux_cli_harness: MCP 桥编译失败" >&2
    grep -E "error:" "$OUT_DIR/mcp-harness-build.log" | head -20 >&2 || cat "$OUT_DIR/mcp-harness-build.log" >&2
    exit 2
  fi
  echo "linux_cli_harness: MCP 桥构建完成 → $MCP_BIN"
  exit 0
fi
# --consistency 模式：三通道映射（AgentApiEndpoint.all / MCPProtocol.tools / CLI）+ 全量对比度审计（T5）
CONS_BIN="$OUT_DIR/linux_consistency"
if [ "${1:-}" = "--consistency" ]; then
  echo "==> 编译 Linux 三通道一致性 + 全量对比度审计（真实三通道源文件 + ConsistencyMain）"
  if ! "$SWIFTC" -parse-as-library -D VIBEFOCUS_CLI_HARNESS -I "$SHIMS_DIR" -o "$CONS_BIN" \
      "${SOURCES[@]}" \
      Tests/Linux/PlatformShims.swift Tests/Linux/AppKitStubs.swift Tests/Linux/HostStubs.swift \
      Tests/Linux/CliStubs.swift Tests/Linux/LogStub.swift \
      Tests/Linux/ConsistencyMain.swift 2>"$OUT_DIR/consistency-build.log"; then
    echo "linux_cli_harness: 一致性校验编译失败" >&2
    grep -E "error:" "$OUT_DIR/consistency-build.log" | head -20 >&2 || cat "$OUT_DIR/consistency-build.log" >&2
    exit 2
  fi
  echo "linux_cli_harness: 一致性校验构建完成 → $CONS_BIN"
  exec "$CONS_BIN"
fi
if [ "${1:-}" = "--build-only" ]; then
  echo "linux_cli_harness: 仅构建完成 → $BIN"
  exit 0
fi

if [ "${1:-}" = "--" ]; then
  shift
fi
if [ "$#" -eq 0 ]; then
  echo "linux_cli_harness: 构建完成 → $BIN（用 -- <CLI 参数...> 运行）"
  exit 0
fi
exec "$BIN" "$@"
