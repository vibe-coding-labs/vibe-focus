# 内置主题 10 套 / 内置样式 6 套扩充（T1）

日期：2027-01-02 · 任务：T1 扩充内置主题与内置样式并打磨设计

## 背景

T3/T4 把主题/样式做成了可配置、可传播的框架，但内置目录只有 6 套主题、4 套样式，且全部
集中在「深色/浅色 × 圆润/直角」的同一语系里，缺少无障碍高对比、暖色护眼、自然森系、低饱和
莫兰迪这些常见审美与可访问性需求；版式侧也缺少「宽松宽屏」与「紧凑密集」两个常用极端。

## 新增 4 套内置主题

| id | 名称 | 按钮形 | 圆角 | 亮底 / 暗底 | 正文字体 | 设计要点 |
|---|---|---|---|---|---|---|
| `contrast` | 高对比无障碍 | `square` | 0 | `#FFFFFF` / `#000000` | 系统 15pt / 600 | 纯黑白双槽、2px 描边、headingBoldMinLevel 4 / headingAccentMaxLevel 2，按钮文字反色（亮底黑字/暗底白字） |
| `sunwarm` | 护眼暖阳 | `gradientPill` | 14 | `#FBF2DE` / `#1C1710` | 系统默认 | 低蓝光暖米色，alpha 0.97，完整 1~6 级 headingFontSizes（22/18/16/14.5/13.5/12.5），roleFonts 覆盖 title/preview/meta |
| `forest` | 森系 | `solidRounded` | 12 | 深绿米白 / 墨绿 | Helvetica Neue 13pt / 400（body 与全局字体同款） | hint 用 10.5pt / 500 系统字，headingBoldMinLevel 4 |
| `morandi` | 莫兰迪大地 | `outline` | 10 | 低饱和暖灰 | 系统默认 | outlineStrokeWidth 1.6、buttonCornerRadius 8、headingAccentMaxLevel 2，roleFonts 只覆盖 title(14/500) 与 preview(11.5/400) |

### 可访问性与覆盖

- 4 套新主题均具备亮/暗双槽（`ThemeColorPair`）与 `buttonText` 两槽显式值。
- 全 10 套内置主题的 `buttonStyle` 并集覆盖 `BubbleButtonStyle.allCases` 全部 4 种
  （gradientPill / solidRounded / outline / square）。
- 对比度审计（Linux 纯逻辑内联 WCAG 相对亮度计算，24 对 text/dim/hint × 亮暗）：
  contrast 21/21、sunwarm 14.79/12.36、forest 15.13/12.70、morandi 13.14/10.10，
  全部 ≥ 4.5（WCAG AA 正文门槛）。

### 零漂移契约

`cream / sakura / midnight / terminal / paper / mono` 六套旧主题的全部新字段值保持不变：
`buttonText` 两槽纯白、`outlineStrokeWidth 1.2`、`buttonCornerRadius 7`、
`squareCornerRadius 2`、`closeStrokeWidth 1.4`、`closeAlpha 0.9`、`closeInset 4.5`、
`gripStrokeWidth 1.2`、`gripAlpha 0.8`、`gripOffsets [2,6,10]`、`badgeFillAlpha 0.14`、
`panelBackgroundAlpha 0.98`、`panelBorderWidth 1`、`rowBorderWidth 1`、`rowInset 2`、
`rowCornerRadius 8`、`historyStrokeWidth 0`、`historyAlpha 1`、`codeFontFamily "Menlo"`、
`headingFontSizes [1:20,2:17,3:15,4:14,5:13,6:12]`、`headingBoldMinLevel 5`、
`headingAccentMaxLevel 3`（`roleFonts` 原为空，T3 已为旧 6 套补齐 title+hint，见 guidelines §3.1/§5 项 3）。测试用 `legacyThemeIDs` 过滤后逐字段断言。

## 新增 2 套内置样式

| 字段 | standard | compact | relaxed | minimal | **wide** 宽松宽屏 | **dense** 紧凑密集 |
|---|---|---|---|---|---|---|
| contentInsetX / contentTopGap | 12 / 14 | 6 / 8 | 20 / 20 | 8 / 8 | 20 / 20 | 6 / 8 |
| barHeight / barInsetX / controlGap | 26 / 10 / 5 | 20 / 6 / 3 | 32 / 14 / 8 | 22 / 8 / 4 | 32 / 14 / 8 | 20 / 6 / 3 |
| showHint | true | true | true | false | true | **false** |
| textInsetX/Y · lineFragmentPadding | 5 / 5 / 5 | 2 / 2 / 2 | 7 / 7 / 7 | 3 / 3 / 3 | 7 / 7 / 7 | 2 / 2 / 2 |
| lineHeightMultiple | 1.0 | 0.95 | 1.3 | 1.0 | 1.3 | 0.95 |
| borderWidth / hasShadow | 1.0 / true | 1.0 / false | 1.0 / true | 0 / false | 1.0 / true | 1.0 / **false** |
| panelWidth / panelHeightRatio / panelHeightMin | 460 / 1.15 / 300 | 420 / 1.1 / 260 | 560 / 1.25 / 360 | 460 / 1.15 / 300 | **560 / 1.25 / 360** | **420 / 1.1 / 260** |
| headerHeight | 56 | 48 | 64 | 56 | 64 | 48 |
| rowCollapsedHeight / rowExpandedExtraHeight / rowSpacing | 56 / 230 / 6 | 44 / 200 / 2 | 68 / 260 / 10 | 56 / 230 / 6 | 68 / 260 / 10 | 44 / 200 / 2 |

`wide` 在留白、行距、底栏高度、面板宽度与行高上严格大于 `relaxed`；`dense` 在同样维度严格
小于 `compact`（测试锁死单调关系）。其余 80+ 个几何 token 按同一比例放大/收缩，全部落在
对应 clamp 域内（`segmentedYInset/countYInset` 与 standard 默认值同理，内置绕过 merge
clamp，由控件不越界算术断言守护：`header 控件在 420~560 面板内`、`底栏 hint 宽度 ≥ 0 且
滚动区宽度恒正（320~720 面板宽）`）。

> 表注（T2 校准）：本表 `compact`/`relaxed` 两列是 T1 增补 wide/dense 时写下的**规划值**，
> 当时源码里这两套只覆盖了内容区（compact 留白 8/10、底栏 22/8/4、行距 1.0、面板/行几何
> 沿用 standard 460/1.15/300 + 56 + 56/230/6；relaxed 留白 16/18、底栏 30/12/6、行距 1.2）。
> T2 起两套已补齐面板/头/行几何，现行实测以
> [`2027-01-02-bubble-theme-design-guidelines.md`](2027-01-02-bubble-theme-design-guidelines.md) §4.1
> 为准（compact 440/1.12/280 + header 52 + 行 50/215/4；relaxed 500/1.2/330 + header 60 + 行
> 62/245/8），前后对比见 [`2027-01-02-bubble-theme-iteration.md`](2027-01-02-bubble-theme-iteration.md)。

## 测试与同步点

- Linux 纯逻辑：`Tests/Linux/PureLogicTests.swift` J 段 knownThemeIDs 10 项、L 段
  knownStyleIDs 6 项、t12 段新主题字段/对比度/buttonStyle 并集断言，新增
  `t1BuiltinStyleExpansionTests()`（wide/dense 逐字段、相对 relaxed/compact 单调、
  clamp 域、header 不越界、底栏/滚动区算术不变量、`activeStyle(id:)` 命中）。
- Runner：`RunnerBubbleThemeTests.swift`（10 套 count/knownIDs、legacy 零漂移、新 4 套细
  节）、`RunnerBubbleStyleTests.swift`（6 套 id/夹取域、wide/dense 字段、全尺寸
  `contentFrames` 无负、header 不越界）、`RunnerAgentCliConfigAndBubbleFixTests.swift`
  （CLI 主题数 10）。
- CLI harness：`scripts/linux_cli_harness_tests.sh` D1/D2/D3/D4/E4 计数与列表标题。
- 文档：`README.md` 内置主题/样式数量，`docs/release-readiness-audit.md` 能力矩阵与拆分行。
