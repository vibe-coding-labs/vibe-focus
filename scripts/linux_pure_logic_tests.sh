#!/bin/bash
# Linux 纯逻辑直测通道（T1，2026-12-25）
#
# 背景：开发会话运行在 Linux 主机（无 swift 命令在 PATH、工程依赖 AppKit）。
# 本脚本用可选的 Linux Swift 工具链（/opt/swift/usr/bin/swiftc 或 PATH 里的 swiftc）
# 直接编译「无 AppKit 依赖」的 Sources 真身 + Tests/Linux/LogStub.swift +
# Tests/Linux/PureLogicTests.swift，秒级跑完纯逻辑断言。
#
# 与 Tests/Runner 的关系：互补不替代。Runner 是 macOS 门禁主断言基线；本通道是
# Linux 会话改完即可验证的快速反馈层（同一份 Sources，不是镜像副本）。
#
# 用法：bash scripts/linux_pure_logic_tests.sh
# 环境变量：SWIFTC（显式指定编译器路径，默认自动探测 /opt/swift/usr/bin/swiftc 或 PATH）
# 退出码：0=全过；1=有断言失败；2=无 Swift 工具链（跳过）；3=清单文件缺失或编译失败

set -euo pipefail
cd "$(dirname "$0")/.."

SWIFTC="${SWIFTC:-}"
if [ -z "$SWIFTC" ]; then
  for candidate in /opt/swift/usr/bin/swiftc "$(command -v swiftc 2>/dev/null || true)"; do
    if [ -n "$candidate" ] && [ -x "$candidate" ]; then SWIFTC="$candidate"; break; fi
  done
fi
if [ -z "$SWIFTC" ]; then
  echo "linux_pure_logic_tests: 未找到 swiftc（设置 SWIFTC 或安装 Swift 工具链后重试）" >&2
  exit 2
fi

LIST_FILE="Tests/Linux/pure_logic_files.txt"
if [ ! -f "$LIST_FILE" ]; then
  echo "linux_pure_logic_tests: 缺少 $LIST_FILE" >&2
  exit 3
fi

SOURCES=()
while IFS= read -r line; do
  case "$line" in
    ''|'#'*) continue ;;
  esac
  if [ ! -f "$line" ]; then
    echo "linux_pure_logic_tests: 清单里的源文件不存在：$line" >&2
    exit 3
  fi
  SOURCES+=("$line")
done < "$LIST_FILE"

OUT_DIR=".build-linux-pure"
mkdir -p "$OUT_DIR"
BIN="$OUT_DIR/linux_pure_logic_tests"

echo "==> 编译（${#SOURCES[@]} 个纯逻辑源文件 + Linux 测试驱动）"
if ! "$SWIFTC" -o "$BIN" "${SOURCES[@]}" Tests/Linux/LogStub.swift Tests/Linux/PureLogicTests.swift Tests/Linux/main.swift 2>"$OUT_DIR/build.log"; then
  echo "linux_pure_logic_tests: 编译失败" >&2
  grep -E "error:" "$OUT_DIR/build.log" | head -20 >&2 || cat "$OUT_DIR/build.log" >&2
  exit 3
fi

echo "==> 运行"
"$BIN"
