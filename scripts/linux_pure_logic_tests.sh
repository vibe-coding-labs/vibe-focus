#!/bin/bash
# Linux 纯逻辑直测通道（T1，2026-12-25；2026-12-27 第二轮扩展平台垫片）
#
# 背景：开发会话运行在 Linux 主机（无 swift 命令在 PATH、工程依赖 AppKit）。
# 本脚本用可选的 Linux Swift 工具链（/opt/swift/usr/bin/swiftc 或 PATH 里的 swiftc）
# 直接编译「无 AppKit 依赖」的 Sources 真身 + Tests/Linux 桩文件 +
# Tests/Linux/PureLogicTests.swift，秒级跑完纯逻辑断言。
#
# 平台垫片：Tests/Linux/PlatformShims.swift（Combine/@Published、sockaddr.sa_len、
# CFPreferences、ShellRunner 最小桩）与 Tests/Linux/shims/{CoreGraphics,Darwin}Shim.swift
# （re-export Foundation / Glibc 的模块垫片，编译到 $OUT_DIR/shims）。
#
# 与 Tests/Runner 的关系：互补不替代。Runner 是 macOS 门禁主断言基线；本通道是
# Linux 会话改完即可验证的快速反馈层（同一份 Sources，不是镜像副本）。
#
# 用法：bash scripts/linux_pure_logic_tests.sh
# 环境变量：SWIFTC（显式指定编译器路径，默认自动探测 /opt/swift/usr/bin/swiftc 或 PATH）
# 退出码：0=全过；1=有断言失败；2=无 Swift 工具链（跳过）；3=清单文件缺失或编译失败

set -euo pipefail
cd "$(dirname "$0")/.."

# 本通道依赖 Linux Swift 工具链 + PlatformShims（Combine/CoreFoundation/sa_len 桩）；
# macOS 上没有这些缺失符号，真实模块已存在，直接编译会重名冲突——非 Linux 宿主跳过。
if [ "$(uname -s)" != "Linux" ]; then
  echo "linux_pure_logic_tests: 仅 Linux 宿主可运行（当前 $(uname -s)），跳过" >&2
  exit 2
fi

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
SHIMS_DIR="$OUT_DIR/shims"
mkdir -p "$OUT_DIR" "$SHIMS_DIR"
BIN="$OUT_DIR/linux_pure_logic_tests"
SHIM_SOURCES=(Tests/Linux/PlatformShims.swift Tests/Linux/AppKitStubs.swift Tests/Linux/HostStubs.swift)
SHIM_FLAGS=(-I "$SHIMS_DIR")

# 模块垫片：CoreGraphics / Darwin / AppKit 仅在 Linux 缺系统模块时提供最小桩。
for mod in CoreGraphics Darwin AppKit; do
  shim_src="Tests/Linux/shims/${mod}Shim.swift"
  if [ ! -f "$shim_src" ]; then
    echo "linux_pure_logic_tests: 缺少垫片源文件 $shim_src" >&2
    exit 3
  fi
  if ! "$SWIFTC" -emit-module -module-name "$mod" \
      -emit-module-path "$SHIMS_DIR/${mod}.swiftmodule" "$shim_src" 2>"$OUT_DIR/shim-${mod}.log"; then
    echo "linux_pure_logic_tests: ${mod} 垫片编译失败" >&2
    grep -E "error:" "$OUT_DIR/shim-${mod}.log" | head -10 >&2 || cat "$OUT_DIR/shim-${mod}.log" >&2
    exit 3
  fi
done

echo "==> 编译（${#SOURCES[@]} 个纯逻辑源文件 + Linux 测试驱动）"
if ! "$SWIFTC" "${SHIM_FLAGS[@]}" -o "$BIN" \
    "${SOURCES[@]}" "${SHIM_SOURCES[@]}" Tests/Linux/LogStub.swift \
    Tests/Linux/PureLogicTests.swift Tests/Linux/main.swift 2>"$OUT_DIR/build.log"; then
  echo "linux_pure_logic_tests: 编译失败" >&2
  grep -E "error:" "$OUT_DIR/build.log" | head -20 >&2 || cat "$OUT_DIR/build.log" >&2
  exit 3
fi

echo "==> 运行"
"$BIN"
