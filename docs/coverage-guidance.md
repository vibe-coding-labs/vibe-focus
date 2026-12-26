# 单元测试与覆盖率指引（2026-12-02）

> 结论先说：**仓库已经有完整的单测执行框架和覆盖率采集框架，不需要再引入第三方框架。**
> 缺的不是「框架」，而是把覆盖率数字变成**可执行指引**（哪里最该补）和**防倒退闸门**（不许往下掉）
> 的那一层。本文档说明现状、为什么不再引框架、以及新指引工具的用法。

## 1. 现有测试框架盘点

| 层 | 位置 | 规模 | 运行方式 | 在 CLT-only 环境可用 |
|---|---|---|---|---|
| 自研 Runner（主断言基线） | `Tests/Runner/` | `Tests/Runner/main.swift` 注册约 350 个域，按域拆到 `RunnerXxxTests.swift`；台账记录 3185+ checks | `swift run VibeFocusTestRunner` | ✅ |
| Standalone 脚本测试 | `Tests/Standalone/` | 9 个可执行脚本 | `bash Tests/run_all_tests.sh` | ✅ |
| Swift Testing 套件 | `Tests/XCTest/` | 72 个文件（`import Testing` / `@Suite` / `@Test` / `#expect`） | `swift test`（需 Xcode 的 Testing 运行时） | ❌（CLT 无 Testing 模块） |
| 覆盖率采集 | `scripts/coverage_test_runner.sh` | 插桩构建 Runner → profraw → `llvm-profdata` → `llvm-cov` → `coverage.lcov` | `bash scripts/coverage_test_runner.sh` | 仅 macOS |

为什么 Runner 是主基线：本机与 CI 的 Command Line Tools 环境没有 Swift Testing / XCTest 运行时
（`docs/code-quality-playbook.md` 2.10 有完整诊断：72 个 Swift Testing 文件里 71 个可编译，唯一死因是
`import Testing` 一行）。2026-09-02 用户已裁决**不做 70 文件迁移**——迁移收益只是换一个跑不起来的
入口，成本是逐文件修过期 API + 与并行会话抢同一批文件。Runner 用 `@testable import VibeFocusKit`
直测真实实现，配合 llvm-cov 已经能产出逐文件真实覆盖率，因此保留现状。

## 2. 为什么不再引入新框架

候选方案与不采纳理由：

- **XCTest / Swift Testing 迁移**：CLT 无运行时（同上），且已有 72 个文件保留原样，装 Xcode 后
  `swift test` 即可用，不需要新框架。
- **Quick / Nimble**：只改断言写法，不解决「跑不起来」的环境问题，还引入外部依赖。
- **第三方覆盖率服务（Codecov/Coveralls）**：需要把内网仓库的覆盖率数据外发；本仓库的
  `coverage.lcov` 已经能本地/CI 内消费，没必要。
- **`swift test --enable-code-coverage`**：依赖 XCTest 通道，当前不可用；Runner + llvm-cov 已等价。

所以本次只补「指引层」，不动测试执行框架，也不改任何 Swift 源码。

## 3. 新增：覆盖率指引工具

`scripts/coverage_report.py`（纯标准库，Linux/macOS 均可跑）读取 `coverage.lcov`，输出：

1. **总量**：`Sources/` 的行 / 函数覆盖率；
2. **按模块**：哪个模块漏得最多（按未覆盖行数降序）；
3. **文件排行**：未覆盖行数最多的文件 Top N；
4. **零覆盖文件清单**：一行都没跑到的文件；
5. **可选闸门**：`--fail-under`（总量下限）与 `--baseline`（逐文件防倒退）。

```bash
# 1) 采集（macOS，必须压住显示器休眠，否则 yabai 全局查询截断导致假红）
caffeinate -d bash scripts/coverage_test_runner.sh

# 2) 出指引报告
python3 scripts/coverage_report.py coverage.lcov --root . --top 30

# 3) 记录当前水位（ratchet 基线）
python3 scripts/coverage_report.py coverage.lcov --root . --write-baseline docs/coverage-baseline.tsv

# 4) 之后每次采集都和基线比，任何文件覆盖行下降即失败
python3 scripts/coverage_report.py coverage.lcov --root . --baseline docs/coverage-baseline.tsv
```

退出码：`0` 报告正常/闸门通过，`1` `--fail-under` 或基线倒退，`2` 输入错误（LCOV 缺失、无
`Sources/` 记录）。

设计要点：

- 只统计 `Sources/`，`Tests/` 不计入，避免自测代码把数字抬高；
- 同一文件的重复 LCOV 记录按「每行取最大命中数」合并，合并 profraw 后不会重复计数；
- 基线只对**仍然存在的文件**比较，删文件不算倒退，新增文件由总量闸门兜住；
- `--exclude 'Sources/App/*'`（可重复）可把豁免台账里已归因的文件移出所有榜单，避免
  C1–C7 的大文件长期霸占第一名、掩盖真正可补的洼地；
- `--min-lines` 可把只有一两行的胶水文件从排行里滤掉，让指引聚焦大文件。

自测：`python3 -m unittest discover -s scripts -p 'test_*.py'`（15 个用例，覆盖解析、路径归一化、
重复记录合并、模块聚合、排除规则、退出码、基线写入/比较，以及 Runner 注册检查）。该用例集与
注册检查都已接入 `Tests/run_all_tests.sh`，随常规门禁一起跑。

## 3.1 死测试检查：定义了但从未注册的域

Runner 只执行 `Tests/Runner/main.swift` 里登记过的域。一个 `func runXxxTests()` 如果没人调用，
它的断言从来没跑过，它想贡献的覆盖率也从未存在——这属于「数字看不出来的覆盖率漏洞」。

```bash
python3 scripts/check_runner_registration.py --root .
```

输出 `All run*Tests definitions are registered.` 即通过；否则逐行列出「文件 + 函数名」并以 1
退出。首次运行发现并清掉了 1 个孤儿域（`runSessionListsRenderTests`，与 B266 的
`runWorkspaceAndSessionRenderTests` 重复且从未注册）。该检查已随 `Tests/run_all_tests.sh`
进入门禁，新增域忘登记会直接挡下。

## 3.2 Linux 纯逻辑子集覆盖率通道（2026-12-27 新增）

`scripts/linux_pure_logic_coverage.sh` 给 Linux 快速反馈通道插桩（`-profile-generate
-profile-coverage-mapping`），导出 `.build-linux-pure/coverage.lcov`（与 macOS
`scripts/coverage_test_runner.sh` 同 LCOV 格式）。`coverage_report.py` 与 `missed_lines.py`
可直接消费：

```bash
bash scripts/linux_pure_logic_coverage.sh                     # 产出 + 顺带打印报告
python3 scripts/missed_lines.py .build-linux-pure/coverage.lcov --root . --lines
```

口径边界：只覆盖 `Tests/Linux/pure_logic_files.txt` 内 62 个可独立编译的纯逻辑源文件
（叠加 `Tests/Linux/PlatformShims.swift` 与 `shims/{CoreGraphics,Darwin}Shim.swift` 最小
垫片），**不是**全仓覆盖率，与 macOS Runner 口径不可互相 ratchet；用途是 Linux 会话秒级
看「这批纯逻辑文件哪些行还没走」，据此安排补测优先级。

当前水位（2026-12-27 T3 后）：59 个文件行 **4532 / 4570 = 99.17%**，剩余 38 行全部按
「防御不可达 / Linux 平台差」逐行归因（见 `docs/coverage-exemption-ledger.md` 第四十三轮
T3 节）；`Tests/Linux/PureLogicTests.swift` 442 checks。

## 4. CI 接入

`.github/workflows/coverage-verify.yml` 在覆盖率采集之后新增 **Coverage guidance** 步骤：
把报告写进 GitHub Step Summary，并保留 artifact。默认 `VIBEFOCUS_COVERAGE_MIN=0`（只报告不拦）；
在仓库 Variables 里设 `VIBEFOCUS_COVERAGE_MIN`（设为当前水位的整数下限，如 92）即可变成防倒退闸门。

注意该工作流当前只由 `test/coverage-sprint` 分支 push 或手动 `workflow_dispatch` 触发——全量
Runner 在 CI 上实测约 15–20 分钟（2026-12-03/04 两轮：19m43s / 14m4s；更早的 60–80 分钟
口径已过时），不适合每次 push 都跑。需要数字时手动 dispatch（可传 `domains` 输入定向采集）。

## 5. 当前水位与口径

- 最近一次可消费的 CI artifact（run `47181661269`，2026-12-04，`main@7cecd3c`）：
  行 **92.22%**（30047/32583）、函数 **82.66%**（3880/4694），241 个 `Sources/` 文件、
  0 个零覆盖文件。CI 托管 runner 口径（无 yabai + `VIBEFOCUS_HOTKEY_E2E=1`），
  相对第 40 轮 92.18% 同口径 +0.04pp。
- **本机口径**（2026-12-04 起，长跑会话第 41 轮确立新基线）：行 **90.89%**
  （29614/32583）。与 CI 口径差 1.33pp，三分账归因（用户在场门控域 / HotKey E2E
  家族 / yabai 降级分支）见 `docs/coverage-exemption-ledger.md` 第 41.5 轮——两
  口径不可互相 ratchet，各自口径内棘轮。轮次流水与逐文件归因以
  `docs/ui-testing-guidance.md` §9 与豁免台账为准（本节只留起点快照，逐轮数字
  不在此重复）。
- 发布验收口径不是字面 100%，而是 `docs/coverage-exemption-ledger.md` 的三条：
  ① CLI 可提缝面单测 100%；② 真机域 E2E 全绿；③ 物理不可达行逐项归因。
- 因此本指引工具的定位是**优先级排序器**：先看「按模块」找大块洼地，再看「文件排行」挑
  单文件收益最高的，最后对照豁免台账确认该文件不是已归因的 C 档。**不要**为了百分比去测
  C1–C7 里的弹窗/发声/信号/渲染树代码——那些有明确的替代验证通道。
- **UI 逻辑怎么测**（纯函数提取、环境缝、可控窗口服务器、模块级组合）单独成文：
  `docs/ui-testing-guidance.md`。

## 6. 推荐工作流

1. 改完一批代码，跑 Runner + Standalone 门禁（`caffeinate -d` 前缀）；
2. 跑覆盖率脚本，再用本工具出报告；
3. 若总量或某文件倒退，先修测试再合入；若新增豁免，更新 `docs/coverage-exemption-ledger.md`；
4. 水位上升后刷新基线 TSV 一并提交，形成棘轮。
