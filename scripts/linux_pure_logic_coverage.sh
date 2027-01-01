#!/bin/bash
# Linux 纯逻辑通道覆盖率采集（T1，2026-12-27）
#
# 用途：给 tests/Linux 纯逻辑通道加 -profile-generate + -profile-coverage-mapping
# 插桩，跑 Tests/Linux/PureLogicTests.swift 产出的 profraw，经 llvm-profdata /
# llvm-cov 导出 coverage.lcov（与 macOS scripts/coverage_test_runner.sh 同口径格式，
# scripts/coverage_report.py 与 scripts/missed_lines.py 可直接消费）。
#
# 与 macOS 覆盖率管线的关系：macOS 的 VibeFocusTestRunner 断言是全量基线；本脚本
# 只覆盖「Linux 可编译纯逻辑子集」，是 Linux 会话秒级出数、定位未覆盖行的快速反馈层。
# 产物写到 .build-linux-pure/，不污染仓库根的 coverage.lcov。
#
# 用法：bash scripts/linux_pure_logic_coverage.sh [输出 lcov 路径]
#   默认输出：.build-linux-pure/coverage.lcov
# 环境变量：SWIFTC / LLVM_PROFDATA / LLVM_COV 覆盖自动探测
# 退出码：0=产出覆盖率；1=断言失败（profraw 仍产出）；2=工具链缺失；3=编译/合并/导出失败

set -euo pipefail
cd "$(dirname "$0")/.."

if [ "$(uname -s)" != "Linux" ]; then
  echo "linux_pure_logic_coverage: 仅 Linux 宿主可运行（当前 $(uname -s)），跳过" >&2
  exit 2
fi

SWIFTC="${SWIFTC:-}"
if [ -z "$SWIFTC" ]; then
  for candidate in /opt/swift/usr/bin/swiftc "$(command -v swiftc 2>/dev/null || true)"; do
    if [ -n "$candidate" ] && [ -x "$candidate" ]; then SWIFTC="$candidate"; break; fi
  done
fi
if [ -z "$SWIFTC" ]; then
  echo "linux_pure_logic_coverage: 未找到 swiftc（设置 SWIFTC 后重试）" >&2
  exit 2
fi

find_llvm_tool() {
  local name="$1" explicit="${2:-}"
  if [ -n "$explicit" ] && [ -x "$explicit" ]; then echo "$explicit"; return 0; fi
  local candidate
  # 优先取与 swiftc 同目录的 llvm 工具：系统 PATH 里的 llvm-profdata 可能版本
  # 偏旧（实测 Ubuntu LLVM 18 读不了 Swift 6.1 产出的 raw profile v10）。
  local swifts_dir
  swifts_dir="$(dirname "$SWIFTC")"
  for candidate in "$swifts_dir/$name" "$(command -v "$name" 2>/dev/null || true)" "/opt/swift/usr/bin/$name"; do
    if [ -n "$candidate" ] && [ -x "$candidate" ]; then echo "$candidate"; return 0; fi
  done
  return 1
}
LLVM_PROFDATA_BIN="$(find_llvm_tool llvm-profdata "${LLVM_PROFDATA:-}" || true)"
LLVM_COV_BIN="$(find_llvm_tool llvm-cov "${LLVM_COV:-}" || true)"
if [ -z "$LLVM_PROFDATA_BIN" ] || [ -z "$LLVM_COV_BIN" ]; then
  echo "linux_pure_logic_coverage: 找不到 llvm-profdata / llvm-cov" >&2
  exit 2
fi

LIST_FILE="Tests/Linux/pure_logic_files.txt"
if [ ! -f "$LIST_FILE" ]; then
  echo "linux_pure_logic_coverage: 缺少 $LIST_FILE" >&2
  exit 3
fi

SOURCES=()
while IFS= read -r line; do
  case "$line" in
    ''|'#'*) continue ;;
  esac
  if [ ! -f "$line" ]; then
    echo "linux_pure_logic_coverage: 清单里的源文件不存在：$line" >&2
    exit 3
  fi
  SOURCES+=("$line")
done < "$LIST_FILE"

OUT_LCOV="${1:-.build-linux-pure/coverage.lcov}"
OUT_DIR=".build-linux-pure"
SHIMS_DIR="$OUT_DIR/shims"
PROF_DIR="$OUT_DIR/profraw"
mkdir -p "$OUT_DIR" "$SHIMS_DIR" "$PROF_DIR"
BIN="$OUT_DIR/linux_pure_logic_coverage"
PROFRAW="$PROF_DIR/default.profraw"
PROFDATA="$OUT_DIR/coverage.profdata"

rm -f "$PROFRAW" "$PROFDATA"

for mod in CoreGraphics Darwin AppKit; do
  shim_src="Tests/Linux/shims/${mod}Shim.swift"
  if [ ! -f "$shim_src" ]; then
    echo "linux_pure_logic_coverage: 缺少垫片源文件 $shim_src" >&2
    exit 3
  fi
  if ! "$SWIFTC" -emit-module -module-name "$mod" \
      -emit-module-path "$SHIMS_DIR/${mod}.swiftmodule" "$shim_src" 2>"$OUT_DIR/shim-${mod}.log"; then
    echo "linux_pure_logic_coverage: ${mod} 垫片编译失败" >&2
    exit 3
  fi
done

echo "==> 插桩编译（${#SOURCES[@]} 个纯逻辑源文件，profile-generate + coverage-mapping）"
if ! "$SWIFTC" -I "$SHIMS_DIR" \
    -profile-generate -profile-coverage-mapping \
    -o "$BIN" "${SOURCES[@]}" Tests/Linux/PlatformShims.swift Tests/Linux/AppKitStubs.swift \
    Tests/Linux/HostStubs.swift Tests/Linux/LogStub.swift Tests/Linux/PureLogicTests.swift Tests/Linux/main.swift \
    2>"$OUT_DIR/coverage-build.log"; then
  echo "linux_pure_logic_coverage: 插桩编译失败" >&2
  grep -E "error:" "$OUT_DIR/coverage-build.log" | head -20 >&2 || cat "$OUT_DIR/coverage-build.log" >&2
  exit 3
fi

echo "==> 运行"
RUN_STATUS=0
LLVM_PROFILE_FILE="$PROFRAW" "$BIN" || RUN_STATUS=$?

if [ ! -f "$PROFRAW" ]; then
  echo "linux_pure_logic_coverage: 未生成 profraw：$PROFRAW" >&2
  exit 3
fi

echo "==> 合并 profraw 并导出 LCOV"
if ! "$LLVM_PROFDATA_BIN" merge -o "$PROFDATA" "$PROFRAW" 2>"$OUT_DIR/profdata.log"; then
  echo "linux_pure_logic_coverage: llvm-profdata merge 失败" >&2
  cat "$OUT_DIR/profdata.log" >&2
  exit 3
fi
if ! "$LLVM_COV_BIN" export "$BIN" -instr-profile="$PROFDATA" -format=lcov > "$OUT_LCOV" 2>"$OUT_DIR/llvmcov.log"; then
  echo "linux_pure_logic_coverage: llvm-cov export 失败" >&2
  cat "$OUT_DIR/llvmcov.log" >&2
  exit 3
fi

echo "==> LCOV 已写出：$OUT_LCOV"
python3 scripts/coverage_report.py "$OUT_LCOV" --root . --top 20 || true
exit "$RUN_STATUS"
