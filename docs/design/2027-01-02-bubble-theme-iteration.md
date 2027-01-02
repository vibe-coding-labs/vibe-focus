# 主题设计与内置样式迭代实录（T1–T3）

> 日期：2027-01-02 · 落盘：2027-01-03
> 相关文档：
> [设计准则与全量审计](2027-01-02-bubble-theme-design-guidelines.md) ·
> [对比度审计报告](2027-01-02-bubble-theme-contrast-audit.md) ·
> [内置主题/样式扩充](2027-01-02-bubble-builtin-themes-styles-expansion.md) ·
> [能力覆盖矩阵](2027-01-02-capability-coverage-matrix.md)

本文记录 2027-01-02 这轮主题/样式迭代中三项实质性改进（T1 低对比治理、T2 面板几何分化、
T3 `roleFonts` 补全）的**改进前后实测对比**，并按 [设计准则](2027-01-02-bubble-theme-design-guidelines.md)
的八条准则 G1~G8 做一次复检，确认内置 10 套主题 / 6 套样式审计全部通过、无回归。

---

## 1. 三项迭代速览

| 编号 | 主题 | commit | 改动面 | 核心结果 |
|---|---|---|---|---|
| T1 | 旧 5 套主题低对比治理 | `6f5f26d` | `Sources/Bubble/InputBubbleThemeCatalog.swift`（31 行变更） | 旧 5 套 `lowCount` 4+4+3+2+2=15 → 0；10 套合计 0；buttonText 成对 |
| T2 | compact/relaxed 面板几何分化 | `c5f552d` | `Sources/Bubble/InputBubbleStyleCatalog.swift`（44 行变更） | 6 套样式 7 维严格链 `dense < compact < standard < relaxed < wide` 成立，compact/relaxed 不再等于 standard |
| T3 | roleFonts 覆盖 10 套 title+hint | `353c474` | `Sources/Bubble/InputBubbleThemeCatalog.swift`（48 行变更） | 10/10 主题 `roleFonts` 含 `title` + `hint`，`resolvedFont(role:)` 全非空 |

---

## 2. T1 低对比治理（改进前后实测）

治理原则：只动 `dim.light`、`draftBadge.light` 与 `buttonText`（成对配置），
**不动 `background` / `text` / `accent` / `accentPeach` / `hint`**，旧 5 套主色与背景零漂移。
低对比口径同 [对比度审计 §3](2027-01-02-bubble-theme-contrast-audit.md)：`lowCount` 含
`buttonLabel`，任一「槽:项」对比度 < 3.0 即计入。

### 2.1 dim.light / draftBadge.light 色值与对比度

| 主题 | 项 | 改进前 | 改进后 |
|---|---|---|---|
| cream | `dim.light` | `0xB9A98E` · 2.04 | `0x968872` · 3.08 |
| cream | `draftBadge.light` | `0xC77E17` · 2.90 | `0xC17A16` · 3.08 |
| sakura | `dim.light` | `0xB8949A` · 2.43 | `0xA38387` · 3.06 |
| sakura | `draftBadge.light` | `0xC7832B` · 2.81 | `0xBD7C29` · 3.10 |
| midnight | `dim.light` | `0x8896A6` · 2.76 | `0x818D9C` · 3.09 |
| midnight | `draftBadge.light` | `0xC77E17` · 2.99 | `0xC47C17` · 3.08 |
| terminal | `dim` / `draftBadge` | 3.11 / 8.55（已达标） | 不变（3.11 / 8.55） |
| mono | `dim.light` | `0x8E949A` · 2.73 | `0x868B90` · 3.07 |
| mono | `draftBadge.light` | `0xB5832C` · 3.00 | `0xB2812B` · 3.09 |

### 2.2 buttonText 成对配置（原两槽纯白撞浅 accent）

| 主题 | 改进前 | 改进后（light / dark） | 按钮文案对比度（亮 / 暗槽） |
|---|---|---|---|
| cream | 纯白两槽（亮槽 2.19） | `0x211C18` / `0x211C18` | 4.33 / 6.94 |
| sakura | 纯白两槽 | `0x2A1D20` / `0x2A1D20` | 3.62 / 7.51 |
| midnight | 纯白两槽 | `0xFFFFFF` / `0x0E141B` | 3.96 / 9.92 |
| terminal | 纯白两槽（暗槽 1.34） | `0x101410` / `0x050805` | 7.62 / 15.03 |
| mono | 纯白两槽 | `0xFFFFFF` / `0x1F2124` | 7.60 / 8.62 |

> paper 为 outline 按钮形，按钮文案规则取 accent/background（18.06 不低），保持默认纯白两槽。

### 2.3 汇总：`lowCount` 与 grade 分布

| 指标 | 改进前 | 改进后 |
|---|---|---|
| cream / sakura / midnight / terminal / mono `lowCount` | 4 / 4 / 3 / 2 / 2 | 0 / 0 / 0 / 0 / 0 |
| 10 套内置 `lowCount` 合计 | 15 | 0 |
| `buttonLabel` 最低对比度 | < 3.0（未进 lowPairs 告警口径） | 3.62（sakura 亮槽；10 套亮暗槽均 ≥ 3.62） |
| grade 分布 | 偏低 4（cream/sakura/midnight/mono）/ AA大字 1（terminal）/ AA 4（paper/sunwarm/forest/morandi）/ AAA 1（contrast） | 偏低 0 / AA大字 6（cream/sakura/midnight/terminal/paper/mono）/ AA 3（sunwarm/forest/morandi）/ AAA 1（contrast） |

改进后 10 套 `text` 亮暗均 ≥ 4.5（最低 morandi 亮 10.10），`minCoreRatio` 3.06~8.77 全 ≥ 3.0；
锁定于 `t5TriChannelAuditTests`（`lowCount` 实测表全 0、`auditAll` 合计 0）、`t6DesignAuditTests`
（G3 低对比为空集）与 Runner `RunnerBubbleThemeTests` / `RunnerBubbleAuthoringTests`。

---

## 3. T2 面板几何分化（改进前后实测）

改进前 `compact` 与 `relaxed` 只改了留白/底栏/行距/显隐开关，**面板与行几何共 7 维全部沿用
standard 默认值**（`InputBubbleStyleSpec` 的默认 460 / 1.15 / 300 / 56 / 56 / 230 / 6），
导致两者在历史面板尺寸、头高、行高上与 standard 无差别。T2 为两套补齐整套面板/头/行几何。

### 3.1 7 维前后对比

| 维度 | standard（参照） | compact 改前 | compact 改后 | relaxed 改前 | relaxed 改后 |
|---|---|---|---|---|---|
| `panelWidth` | 460 | 460 | **440** | 460 | **500** |
| `panelHeightRatio` | 1.15 | 1.15 | **1.12** | 1.15 | **1.2** |
| `panelHeightMin` | 300 | 300 | **280** | 300 | **330** |
| `headerHeight` | 56 | 56 | **52** | 56 | **60** |
| `rowCollapsedHeight` | 56 | 56 | **50** | 56 | **62** |
| `rowExpandedExtraHeight` | 230 | 230 | **215** | 230 | **245** |
| `rowSpacing` | 6 | 6 | **4** | 6 | **8** |

### 3.2 5 档单调链实测

| 档位 | panelWidth | ratio | min | header | collapsed | extra | spacing |
|---|---|---|---|---|---|---|---|
| dense | 420 | 1.1 | 260 | 48 | 44 | 200 | 2 |
| compact | 440 | 1.12 | 280 | 52 | 50 | 215 | 4 |
| standard / minimal | 460 | 1.15 | 300 | 56 | 56 | 230 | 6 |
| relaxed | 500 | 1.2 | 330 | 60 | 62 | 245 | 8 |
| wide | 560 | 1.25 | 360 | 64 | 68 | 260 | 10 |

7 维均为严格链 `dense < compact < standard < relaxed < wide`；配套留白链
`dense 6 < compact 8 < standard 12 < relaxed 16 < wide 20` 严格、行距链
`dense 0.95 < compact 1.0 == standard 1.0 == minimal 1.0 < relaxed 1.2 < wide 1.3`
（compact/standard/minimal 均为 1.0，按 `<=` 链断言）。极端跨度：面板宽差 140、收起行高差 24、
留白差 14、底栏差 12。

### 3.3 配套几何（头/滚动区/行内）

| 字段 | compact 改前→改后 | relaxed 改前→改后 |
|---|---|---|
| `panelVerticalMargin` | 40 → 34 | 40（不变） |
| `scrollX` / `scrollY` / `scrollBottomGap` | 8/30/6 → 7/26/5 | 8/30/6 → 8/32/7 |
| header 标题/分段/计数/搜索 x | 沿用 standard → 13 / 13 / 145 / 232（searchTrailing 13） | 沿用 standard → 15 / 15 / 164 / 262（searchTrailing 15） |
| 行内徽标/时间/操作 | 沿用 standard → badgeX 9、badgeHeight 13、timeWidth 68 等随行高收敛 | 沿用 standard → badgeX 11、badgeHeight 15、timeWidth 80 等随行高放大 |

不变量（G7）全通过：`searchX + searchTrailing < panelWidth`（compact 232+13<440、
relaxed 262+15<500）、`segmentedX + segmentedWidth <= searchX - 4`、`countX + countWidth <= searchX`、
`scrollY + headerHeight + scrollBottomGap < panelHeightMin`；320~720 面板宽 stride 40 全扫下
`hintW >= 0`、`scrollW > 0`、`gripMinX >= buttonMinX` 恒真。

锁定层：`t6DesignAuditTests`（7 维严格链 + 不再等于 standard + G7 算术不变量）、
`RunnerBubbleStyleTests`（6 套 × 7 维单调序 66 行断言）、`RunnerBubbleAuthoringTests`。

---

## 4. T3 roleFonts 补全（改进前后实测）

目标：10 套内置主题的 `roleFonts` 全部显式覆盖 `title` 与 `hint`，且 family 全可用、
`resolvedFont(role:)` 非空、字号落 `fontSizeClamp 8...32`。

| 主题 | 改进前 roleFonts | 改进后新增/补齐 |
|---|---|---|
| cream | 无 | `title` 13.5 / 600、`hint` 10 / 450 |
| sakura | 无 | `title` 13.5 / 600、`hint` 10.5 / 450 |
| midnight | 无 | `title` 13 / 600、`hint` 10 / 450 |
| terminal | 无 | `title` 12.5 / 600、`hint` 10 / 450（随等宽基准） |
| paper | 无（全局 `font` 系统字 400） | `title` 13 / 600、`hint` 10 / 500 |
| mono | 无 | `title` 13 / 600、`hint` 10 / 450 |
| contrast | `button` 12/700、`hint` 11/500，缺 title | + `title` 14 / 600 |
| sunwarm | `title` 14/600、`preview` 12/400、`meta` 10/500，缺 hint | + `hint` 10 / 450 |
| forest | `body` 13/400 Helvetica Neue、`hint` 10.5/500，缺 title | + `title` Helvetica Neue 14 / 600 |
| morandi | `title` 14/500、`preview` 11.5/400，缺 hint | + `hint` 10 / 450 |

结果：10/10 主题 `roleFonts` 覆盖 `title` + `hint`；family 取值仅 `nil`（系统字）/ `Menlo`
（terminal）/ `Helvetica Neue`（forest），均在 `isAvailableFontFamily` 系统名单内；
`resolvedFont(role:)` 对 title/hint 均非空且字号落 `8...32`。
锁定层：`t6DesignAuditTests` G5 段（覆盖 10 套 + title/hint 非空两条断言、字重分档
`<350 regular / <550 medium / <650 semibold / <750 bold / 其余 heavy`）、
`RunnerBubbleAuthoringTests`、`RunnerBubbleThemeTests`；纯逻辑 `t12` 段逐套 roleFonts 等值断言。

---

## 5. G1~G8 准则复检

按 [设计准则 §2](2027-01-02-bubble-theme-design-guidelines.md) 八条逐条复检（结论与
`t6DesignAuditTests` 实测一致）：

| 准则 | 复检结论 | 依据（T1–T3 后） |
|---|---|---|
| G1 亮暗双槽齐全 | 通过 | 10 套 × 12 色槽 = 120 对亮/暗非空 `#RRGGBB`；10 套背景亮暗 hex 全不同（terminal `#101410/#050805` 刻意近黑双槽）；除 terminal 外 9 套背景相对亮度差 > 0.1 |
| G2 正文对比度 ≥ 4.5 | 通过 | 10 套 `text` 亮暗均 ≥ 4.5，最低 morandi 亮 10.10；`minTextRatio` 最低 10.10 |
| G3 五件套面分级透明 | 通过 | `lowCount` 含 `buttonLabel` 且 10 套全 0（T1 治理前 15）；`lowPairs.count == lowCount`；`minCoreRatio` 与 `grade` 一致（偏低 0 / AA大字 6 / AA 3 / AAA 1） |
| G4 按钮形四选一 | 通过 | `buttonStyle` 并集 = 4 种（gradientPill 3 / solidRounded 3 / outline 2 / square 2）；`buttonLabel` 双槽 ratio 按规则分流（gradientPill 双端最小、solidRounded·square 用 buttonText/accent、outline 用 accent/background）且 10 套均 ≥ 3.0（T1 buttonText 成对后） |
| G5 字体家族克制 | 通过 | 命名全局字体仅 forest（Helvetica Neue）与 terminal（Menlo），其余 8 套系统字；`roleFonts` 覆盖 10 套 `title` + `hint`（T3 补齐），family 全可用、`resolvedFont(role:)` 非空、字号落 8...32；等宽统一 Menlo |
| G6 字号合法域 + 标题 1~6 级 | 通过 | 显式全局字号仅 midnight 13 / terminal 12.5 / contrast 15，落 8...32；`headingFontSizes` 6 级递减（默认 20/17/15/14/13/12；sunwarm 22/18/16/14.5/13.5/12.5）且落 10...40 |
| G7 几何 token 落域 + 算术不变量 | 通过 | 6 套样式 21 项关键 clamp 全命中；header 控件不越界（compact 232+13<440、relaxed 262+15<500）；320~720 面板宽 stride 40 扫描 `hintW >= 0`、`scrollW > 0`、`gripMinX >= buttonMinX` 恒真（T2 新增几何全部通过） |
| G8 版式家族单调序 | 通过 | 7 维严格链 `dense < compact < standard < relaxed < wide`（T2 后 compact/relaxed 不再等于 standard）；留白链严格；行距链按 `<=` 成立 |

结论：**八条准则全部通过**，无「偏低」等级主题、无越界几何、无缺失角色字体。

---

## 6. 内置资产审计全通过（10 主题 / 6 样式）

- 10 套内置主题：`Contrast.audit` 实测 `lowCount` 全 0、warnings 空、`text` 双槽 ≥ 4.5、
  `buttonStyle` 并集 4 种、`roleFonts` 10 套覆盖 title+hint（详见
  [设计准则 §3](2027-01-02-bubble-theme-design-guidelines.md) 与
  [对比度审计 §3](2027-01-02-bubble-theme-contrast-audit.md) 实测表）。
- 6 套内置样式：`standard / compact / relaxed / minimal / wide / dense` 核心字段表、
  clamp 域、header/底栏/滚动区不变量、7 维单调链全通过（详见
  [设计准则 §4](2027-01-02-bubble-theme-design-guidelines.md)）；显隐开关意图：
  `showHint` 关闭集 = compact/dense/minimal，`showHistory`/`showGrip` 仅 minimal 关闭，
  `hasShadow` 关闭集 = minimal/dense，`borderWidth` 仅 minimal 为 0。
- 三通道（CLI / HTTP API / MCP）对上述 10 主题 + 6 样式 + 模板的 list/validate/export/report
  可达性由 [能力覆盖矩阵](2027-01-02-capability-coverage-matrix.md) 与三通道一致性断言锁定。

---

## 7. 测试落点与门禁实测

| 层 | 位置 | 本轮新增/更新 |
|---|---|---|
| Linux 纯逻辑 | `Tests/Linux/PureLogicTests.swift` | `t2ThemeContrastTests`（T1 低对比样例改自构造 + 10 套合计 0）、`t5TriChannelAuditTests`（`lowCount` 表全 0）、`t6DesignAuditTests`（G1~G8，T2 加 7 维严格链、T3 加 title/hint 非空）、`t12`（T1 buttonText 逐套表、T3 roleFonts 逐套断言） |
| Runner | `Tests/Runner/RunnerBubbleThemeTests.swift`、`RunnerBubbleStyleTests.swift`、`RunnerBubbleAuthoringTests.swift` | T1 buttonText/低对比断言、T2 6 套 7 维单调序、T3 roleFonts 覆盖 |
| 一致性 | `Tests/Linux/ConsistencyMain.swift` + `scripts/linux_cli_harness_tests.sh` | T1 `lowCount` 表同步 |
| 文档 | 本文件 + `docs/README.md` 索引 + 准则/审计/扩充/一致性四份文档同步 | T1/T2/T3 数值表与链接 |

T5 落盘时五件套（串行）实测：

- `python3 -m unittest discover -s scripts -p 'test_*.py'` → `Ran 37 tests` `OK`
- `python3 scripts/check_runner_registration.py --root .` → `Runner domains: 390 defined, 430 call sites` / `All run*Tests definitions are registered.`
- `bash scripts/linux_pure_logic_tests.sh` → `LinuxPureLogic: 1422 checks, 1422 passed, 0 failed`
- `bash scripts/linux_cli_harness_tests.sh` → `linux_cli_harness_tests: 108 checks, 108 passed, 0 failed`
- `bash scripts/linux_cli_api_e2e_tests.sh` → `linux_cli_api_e2e_tests: 63 checks, 63 passed, 0 failed`
- 附加：`bash scripts/linux_cli_harness.sh --consistency` → `LinuxConsistency: 52 checks, 52 passed, 0 failed`

---

## 8. 残余与后续

- T1–T3 已清零 [设计准则 §5](2027-01-02-bubble-theme-design-guidelines.md) 列出的三项待优化项。
- 本轮迭代不改 macOS 原生渲染（`InputBubbleLayout` / 主题控制器零改动），全部为数据资产与
  纯逻辑/断言/文档层面变更；Swift 编译门禁（`swift build`、`swift run VibeFocusTestRunner`）
  需在 macOS 会话按 AGENTS.md 复核（Linux 会话无 Swift 工具链）。
- 三通道暴露面（含 T4 新增的 `POST /api/v1/bubble/{theme,style}/template`、MCP 两个模板工具、
  CLI `--remote` 模板转发）见 [能力覆盖矩阵](2027-01-02-capability-coverage-matrix.md)。
