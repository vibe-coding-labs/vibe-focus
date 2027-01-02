# 气泡主题设计准则与内置资产全量审计（T6）

日期：2027-01-02 · 任务：T6（总纲）· 关联：T1 扩充（`2027-01-02-bubble-builtin-themes-styles-expansion.md`）、
T2 对比度审计（`2027-01-02-bubble-theme-contrast-audit.md`）、T5 三通道一致性
（`2027-01-02-bubble-three-channel-consistency.md`）

## 1. 目的

T1 把内置主题扩到 10 套、内置样式扩到 6 套，T2 建立了 WCAG 对比度审计，T5 把三通道映射锁死。
本文件把「什么样的主题/样式才算设计合格」写成可执行的设计准则，并用同一批实测数值对全部
内置资产（10 主题 × 47 字段、6 样式 × 100 字段）做一次全量审计；后面的 `t6DesignAuditTests`
把这些准则转成断言，主题/样式再改时由门禁兜底。

## 2. 设计准则（八条）

| # | 准则 | 理由 | 门禁方式 |
|---|---|---|---|
| G1 | **亮暗双槽齐全**：每个色槽都是 `ThemeColorPair`（亮/暗各一），背景亮暗反差明确；`contrast` 用极值纯黑白 | 默认跟随系统外观，不需两套主题 | 断言 12 个色槽亮暗均非空 `#RRGGBB`（10 套 × 12 = 120 对），且 10 套 `background.light != background.dark`、除 `terminal` 外 9 套背景亮暗相对亮度差 > 0.1 |
| G2 | **正文对比度 ≥ 4.5**：`text` 亮暗双槽 WCAG 对比度均过 AA 正文门槛；低对比只允许出现在 `dim`/`draftBadge`/`buttonLabel` 这类装饰或小面积元素上 | 正文是主阅读面，不能牺牲 | `minTextRatio ≥ 4.5`，`text` 双槽 ≥ 4.5 |
| G3 | **五件套面分级透明**：`text/dim/hint/accent/draftBadge` 的 `minCoreRatio` 给出整体分级（AAA ≥ 7、AA ≥ 4.5、AA 大字 ≥ 3、偏低 < 3）；`lowCount` 含 `buttonLabel` 且逐条可列 | 审计要报「哪一项低」，不要一个平均分糊弄 | `minCoreRatio` 与 `grade` 一致，`lowPairs.count == lowCount` |
| G4 | **按钮形四选一并集覆盖**：`gradientPill / solidRounded / outline / square` 全部有内置代表；`buttonText` 必须与按钮底色成对（实心类 = buttonText/accent，描边类 = accent/background，渐变胶囊另取 accentPeach 最小） | 按钮是最常点的地方，形状与文字色要成套设计 | `buttonStyle` 并集 == 4 种；`buttonLabel` 双槽 ratio 可计算且规则正确 |
| G5 | **字体家族克制**：默认系统字（`family=nil`）；命名家族只在系统名单内且不当全局字体滥用（目前仅 `forest` 的 Helvetica Neue、`terminal` 的 Menlo）；角色覆盖用 `roleFonts`，字段写部分即继承 | 任意字体名会把中文变豆腐块 | `resolvedFont(role:)` 解析非空；所有 family 在 `isAvailableFontFamily` 内 |
| G6 | **字号只用合法域、标题有 1~6 级刻度**：`font.size` 在 `fontSizeClamp 8...32`；`headingFontSizes` 覆盖 1~6 且 `headingFontSizeBase` 随级别递减；未知级别回落 13 | 标题层级是 Markdown 阅读骨架 | 每级 `headingFontSizes` 落在 `headingSizeClamp 10...40` 且 1>2>…>6 |
| G7 | **几何 token 全部落域**：样式 100 字段的数值落在对应 clamp 域；内置绕过 merge clamp 时也须满足 header 控件不越界、底栏 `hintW ≥ 0`、滚动区宽恒正（320~720 面板宽） | 用户手写越界靠 clamp；内置不能靠 clamp 兜底 | 6 套逐一检查 clamp 与算术不变量 |
| G8 | **版式家族有单调序**：`wide` 在留白/行距/底栏/面板宽/行高上严格大于 `relaxed`；`dense` 严格小于 `compact`；`minimal` 是显隐最少的极简端 | 让 Agent/用户可按意图选，而不是靠猜 | 断言单调链 `dense < compact < standard < relaxed < wide`（同维度） |

### 准则的边界

- **G1 的例外是刻意的**：`terminal` 的 `background.light/dark` 都是近黑底（`#101410/#050805`，hex 仍不同，
  只是同属低亮度区间），整套主题是「黑夜终端」单槽语义；亮暗背景相对亮度差 > 0.1 的断言对 terminal 豁免。
- **G2 之外的低对比已治理（T1）**：`cream/sakura/midnight/terminal/mono` 5 套旧主题原先
  `dim` 亮槽 2.04~2.76、`draftBadge` 亮槽 2.81~2.99、`buttonLabel` 亮暗槽 1.34~2.65 低于
  3.0（合计 15 条 `lowPairs`）。T1 只微调这 3 类色值（`background/text/accent/accentPeach/hint`
  不动，旧主题主色/背景观感零漂移），收紧 `dim.light` 到 3.06~3.09、`draftBadge.light` 到
  3.08~3.10，并给旧 5 套显式成对 `buttonText`（cream/sakura 双槽深墨、midnight/terminal/mono
  亮槽白字暗槽深底），10 套内置主题 `lowCount` 合计归 0（见
  [`2027-01-02-bubble-theme-iteration.md`](2027-01-02-bubble-theme-iteration.md)）。
- **G3 的口径**：`minRatio` 含 `buttonLabel`（五件套 + 按钮文案），`minCoreRatio` 仅五件套，
  `minTextRatio` 仅正文；T2 文档曾写 buttonLabel 不进 lowPairs，实现以 T5 为准已计入。

## 3. 内置主题全量审计（10 套）

审计数据由 `InputBubbleThemeContrast.audit(spec)` 在 Linux 纯逻辑通道实跑得出（2027-01-02，
`Tests/Linux/PureLogicTests.swift` 与 `ConsistencyMain.swift` 使用同一口径）。

### 3.1 配色与按钮/圆角/字体

| id | 名称 | 按钮形 | 圆角 | 亮底 / 暗底 | 正文字体 | roleFonts | heading 刻度 |
|---|---|---|---|---|---|---|---|
| `cream` | 奶油暖底 | gradientPill | 14 | `#F6F1E7` / `#211C18` | 系统默认 | title 13.5/600、hint 10/450 | 默认 20/17/15/14/13/12 |
| `sakura` | 樱花淡粉 | gradientPill | 16 | `#FBF0F1` / `#2A1D20` | 系统默认 | title 13.5/600、hint 10.5/450 | 默认 |
| `midnight` | 深夜蓝调 | solidRounded | 10 | `#F2F5F9` / `#0E141B` | 系统 13 / 450（medium） | title 13/600、hint 10/450 | 默认 |
| `terminal` | 终端绿字 | square | 4 | `#101410` / `#050805` | Menlo 12.5 / 400 | title 12.5/600、hint 10/450 | 默认 |
| `paper` | 纸墨黑白 | outline | 6 | `#FAFAF7` / `#161616` | 系统默认 | title 13/600、hint 10/500 | 默认 |
| `mono` | 中性灰调 | solidRounded | 9 | `#F1F2F3` / `#1F2124` | 系统默认 | title 13/600、hint 10/450 | 默认 |
| `contrast` | 高对比无障碍 | square | 0 | `#FFFFFF` / `#000000` | 系统 15 / 600（semibold） | button 12/700、hint 11/500、title 14/600 | 默认，boldMin 4 / accentMax 2，描边 2px |
| `sunwarm` | 护眼暖阳 | gradientPill | 14 | `#FBF2DE` / `#1C1710` | 系统默认 | title 14/600、preview 12/400、meta 10/500、hint 10/450 | 22/18/16/14.5/13.5/12.5，boldMin 4 / accentMax 2 |
| `forest` | 森系 | solidRounded | 12 | `#EEF4EC` / `#0F1A12` | Helvetica Neue 13 / 400 | body Helvetica Neue 13/400、hint 系统 10.5/500、title Helvetica Neue 14/600 | 默认，boldMin 4 / accentMax 3 |
| `morandi` | 莫兰迪大地 | outline | 10 | `#ECE7E0` / `#211F1E` | 系统默认 | title 14/500、preview 11.5/400、hint 10/450 | 默认，boldMin 5 / accentMax 2，描边 1.6、buttonCornerRadius 8 |

- `buttonStyle` 并集：`gradientPill`（cream/sakura/sunwarm）、`solidRounded`（midnight/mono/forest）、
  `outline`（paper/morandi）、`square`（terminal/contrast）——4 种齐全，分布 3/3/2/2。
- 字体家族只出现在需要表达语气的两套：`terminal` 的 Menlo 等宽（黑客终端）与 `forest` 的
  Helvetica Neue（印刷感）；其余 8 套保持系统字（中文安全、零依赖）。`roleFonts` 的 family
  同样只允许系统名单内（10 套实测全部为 nil 或 Menlo/Helvetica Neue，T3 补齐旧 6 套后无新增命名家族）。
- 圆角谱系从 0（contrast 直角）到 16（sakura 胶囊），覆盖 0/4/6/9/10/12/14/16 八个档位。

### 3.2 对比度实测（五件套面 + 按钮文案）

| id | text 亮/暗 | dim 亮/暗 | hint 亮/暗 | accent 亮/暗 | draftBadge 亮/暗 | buttonLabel 亮/暗 | minCore | minRatio | lowCount |
|---|---|---|---|---|---|---|---|---|---|
| cream | 10.48 / 14.03 | 3.08 / 4.11 | 3.65 / 5.64 | 3.46 / 6.94 | 3.08 / 8.63 | 4.33 / 6.94 | 3.08 | 3.08 | 0 |
| sakura | 10.87 / 13.25 | 3.06 / 3.62 | 3.83 / 5.13 | 4.02 / 7.51 | 3.10 / 9.40 | 3.62 / 7.51 | 3.06 | 3.06 | 0 |
| midnight | 13.49 / 15.01 | 3.09 / 3.89 | 4.35 / 5.94 | 3.63 / 9.92 | 3.08 / 11.40 | 3.96 / 9.92 | 3.08 | 3.08 | 0 |
| terminal | 14.45 / 16.19 | 3.11 / 4.75 | 3.89 / 5.86 | 7.62 / 15.03 | 8.55 / 17.59 | 7.62 / 15.03 | 3.11 | 3.11 | 0 |
| paper | 17.46 / 16.57 | 4.10 / 5.60 | 5.10 / 6.59 | 18.06 / 18.10 | 8.08 / 13.71 | 18.06 / 18.10 | 4.10 | 4.10 | 0 |
| mono | 12.17 / 13.00 | 3.07 / 4.64 | 3.42 / 6.11 | 6.78 / 8.62 | 3.09 / 7.31 | 7.60 / 8.62 | 3.07 | 3.07 | 0 |
| contrast | 21.00 / 21.00 | 16.48 / 14.88 | 14.35 / 13.48 | 8.95 / 14.88 | 8.77 / 14.88 | 8.95 / 14.88 | 8.77 | 8.77 | 0 |
| sunwarm | 12.36 / 14.79 | 6.27 / 8.20 | 5.37 / 9.41 | 4.51 / 10.67 | 5.68 / 10.67 | 5.02 / 8.29 | 4.51 | 4.51 | 0 |
| forest | 12.70 / 15.13 | 6.02 / 8.14 | 6.17 / 9.56 | 4.78 / 9.39 | 5.95 / 10.61 | 5.35 / 9.39 | 4.78 | 4.78 | 0 |
| morandi | 10.10 / 13.14 | 4.70 / 6.10 | 4.92 / 7.03 | 4.59 / 7.37 | 5.10 / 8.39 | 4.59 / 7.37 | 4.59 | 4.59 | 0 |

- **G2 全部通过**：10 套 `text` 亮暗双槽最低 10.10（morandi 亮），远高于 4.5；`minTextRatio`
  最低 10.10。
- **低对比合计 0 条（T1 治理后）**：10 套 `lowCount` 全 0，`grade` 分布为偏低 0 / AA大字 6
  （cream/sakura/midnight/terminal/paper/mono）/ AA 3（sunwarm/forest/morandi）/ AAA 1（contrast）。
  治理前旧 5 套的 15 条（cream 4 + sakura 4 + midnight 3 + terminal 2 + mono 2）已通过
  `dim.light` / `draftBadge.light` 微调和 `buttonText` 成对配置消除（`background/text/accent` 不改）。
- 按钮文案：旧 5 套原先 `buttonText` 两槽纯白撞上浅色 accent（cream 亮槽 2.19、terminal 暗槽
  1.34），T1 给 cream/sakura 配双槽深墨 `#211C18` / `#2A1D20`，给 midnight/terminal/mono 配
  `dark 深底 + light 白字`（`#0E141B/#FFFFFF`、`#050805/#101410`、`#1F2124/#FFFFFF`）；paper
  outline 规则沿用 accent/background（18.06 不低），paper 保持默认纯白两槽。

## 4. 内置样式全量审计（6 套）

### 4.1 核心字段实测

| 字段 | standard | compact | relaxed | minimal | wide | dense |
|---|---|---|---|---|---|---|
| contentInsetX / contentTopGap | 12 / 14 | 8 / 10 | 16 / 18 | 10 / 12 | 20 / 20 | 6 / 8 |
| barHeight / barInsetX / controlGap | 26 / 10 / 5 | 22 / 8 / 4 | 30 / 12 / 6 | 24 / 10 / 5 | 32 / 14 / 8 | 20 / 6 / 3 |
| showHint / showHistory / showGrip | 全 true | true/true/true | 全 true | 全 false | 全 true | 全 true |
| textInsetX/Y · lineFragmentPadding | 5/5/5 | 3/3/3 | 6/6/6 | 4/4/4 | 7/7/7 | 2/2/2 |
| lineHeightMultiple | 1.0 | 1.0 | 1.2 | 1.0 | 1.3 | 0.95 |
| borderWidth / hasShadow | 1.0 / true | 1.0 / true | 1.0 / true | 0 / false | 1.0 / true | 1.0 / false |
| panelWidth / panelHeightRatio / panelHeightMin | 460 / 1.15 / 300 | 440 / 1.12 / 280 | 500 / 1.2 / 330 | 460 / 1.15 / 300 | 560 / 1.25 / 360 | 420 / 1.1 / 260 |
| headerHeight | 56 | 52 | 60 | 56 | 64 | 48 |
| rowCollapsed / rowExpandedExtra / rowSpacing | 56 / 230 / 6 | 50 / 215 / 4 | 62 / 245 / 8 | 56 / 230 / 6 | 68 / 260 / 10 | 44 / 200 / 2 |

> 注：T2 起 `compact`/`relaxed` 已补齐面板/头/行几何，6 套各自成体系：compact 440/1.12/280 +
> header 52 + 行 50/215/4，relaxed 500/1.2/330 + header 60 + 行 62/245/8；7 维（panelWidth /
> panelHeightRatio / panelHeightMin / headerHeight / rowCollapsedHeight / rowExpandedExtraHeight /
> rowSpacing）严格链 `dense < compact < standard < relaxed < wide`。T1 文档 §2 曾记 compact 面板
> 420/1.1/260、relaxed 560/1.25/360，T2 实测以本表为准（前后对比见
> [`2027-01-02-bubble-theme-iteration.md`](2027-01-02-bubble-theme-iteration.md)）。

### 4.2 准则核验（逐条）

| 准则 | 结论 | 依据 |
|---|---|---|
| G5 字体家族 | 通过 | 10 套 `family` 为 nil 或系统名单内；`terminal` Menlo、`forest` Helvetica Neue 均可用；`roleFonts` 覆盖 10 套（T3 补齐旧 6 套），每套均含 `title` + `hint`、family 全部可用、`resolvedFont(role:)` 解析非空且字号落 `fontSizeClamp 8...32`；`systemWeight` 分档 `<350 regular / <550 medium / <650 semibold / <750 bold / 其余 heavy`（400/450→medium、600→semibold、700→bold） |
| G6 标题刻度 | 通过 | 默认 20/17/15/14/13/12（递减）；sunwarm 22/18/16/14.5/13.5/12.5（递减）；全部落 10...40 |
| G7 clamp 域 | 通过（6 套 21 项关键 clamp 全命中） | `contentInsetX` 6~20∈0...40、`barHeight` 20~32∈18...44、`lineHeightMultiple` 0.95~1.3∈0.8...2.0、`panelWidth` 420~560∈240...720、`headerHeight` 48~64∈0...120 … |
| G7 header 不越界 | 通过 | `searchX+searchTrailing < panelWidth`、`segmentedX+segmentedWidth <= searchX-4`、`countX+countWidth <= searchX`、`scrollY+headerHeight+scrollBottomGap < panelHeightMin`（6 套全真；compact 232+13<440、relaxed 262+15<500） |
| G7 底栏/滚动区不变量 | 通过 | 320~720 面板宽 stride 40 全扫：`hintW >= 0`、`scrollW > 0`、`gripMinX >= buttonMinX`（6 套全真） |
| G8 单调序 | 通过 | 7 维严格链 `dense < compact < standard < relaxed < wide`：panelWidth 420<440<460<500<560、panelHeightRatio 1.1<1.12<1.15<1.2<1.25、panelHeightMin 260<280<300<330<360、headerHeight 48<52<56<60<64、rowCollapsedHeight 44<50<56<62<68、rowExpandedExtraHeight 200<215<230<245<260、rowSpacing 2<4<6<8<10；留白/顶距/底栏链 `dense 6 < compact 8 < standard 12 < relaxed 16 < wide 20` 全严格；行距链 `dense 0.95 < compact 1.0 == standard 1.0 == minimal 1.0 < relaxed 1.2 < wide 1.3`（compact/standard/minimal 均为 1.0，按 `<=` 链断言）；compact/relaxed 7 维均不再等于 standard |

### 4.3 显隐三开关的设计意图

- `showHint`：底栏快捷键提示。`compact`/`dense`/`minimal` 关闭省空间；`standard`/`relaxed`/`wide` 开启。
- `showHistory`：历史钮。只有 `minimal` 关闭（极简只要输入区与提交钮）。
- `showGrip`：缩放手握把。只有 `minimal` 关闭。
- `hasShadow`：`minimal`/`dense` 关闭（贴合极简/密集的平面感），其余开启。
- `borderWidth`：只有 `minimal` 为 0（无描边），其余 1.0。

## 5. 待优化项（不阻塞本轮）

1. ~~**旧 5 套低对比 15 条**~~（**T1 已完成**）：`dim.light` 提到 3.06~3.09、`draftBadge.light`
   提到 3.08~3.10、`buttonText` 与 accent 成对；10 套 `lowCount` 合计 0，前后实测对比见
   [`2027-01-02-bubble-theme-iteration.md`](2027-01-02-bubble-theme-iteration.md)。
2. ~~**`compact`/`relaxed` 面板几何未分化**~~（**T2 已完成**）：两套已补齐 7 维面板/头/行几何——
   compact = 440/1.12/280 + header 52 + 行 50/215/4，relaxed = 500/1.2/330 + header 60 + 行 62/245/8，
   不再等于 standard（460/1.15/300 + 56 + 56/230/6）；7 维严格链 `dense < compact < standard < relaxed < wide`
   由 `t6` 与 `RunnerBubbleStyleTests` 双重锁定，前后对比见
   [`2027-01-02-bubble-theme-iteration.md`](2027-01-02-bubble-theme-iteration.md)。
3. ~~**roleFonts 覆盖不均**~~（**T3 已完成**）：旧 6 套（cream/sakura/midnight/terminal/paper/mono）
   已补齐 `title`（12.5~13.5pt / 600 semibold，terminal 随等宽基准 12.5）与 `hint`（10~10.5pt / 450~500）；
   原 4 套有 roleFonts 的主题补齐缺口：`contrast` 增 title 14/600、`sunwarm` 增 hint 10/450、
   `forest` 增 title Helvetica Neue 14/600、`morandi` 增 hint 10/450；
   10 套内置主题 `roleFonts` 均覆盖 title + hint、family 全部可用、`resolvedFont(role:)` 解析非空，
   由 `t6` G5 段（覆盖 10 套 + title/hint 非空两条断言）、`RunnerBubbleAuthoringTests` 与
   `RunnerBubbleThemeTests` 三重锁定；前后对比见
   [`2027-01-02-bubble-theme-iteration.md`](2027-01-02-bubble-theme-iteration.md)。

## 6. 测试与同步点

- Linux 纯逻辑：`Tests/Linux/PureLogicTests.swift` 新增 `t6DesignAuditTests()`（标签 `t6:`），
  断言 G1~G8 与 §3/§4 实测数字；登记在 `runAllLinuxPureLogicTests()` 末尾（`t5TriChannelAuditTests()` 之后）。
- Runner：`Tests/Runner/RunnerBubbleAuthoringTests.swift` 的 `runBubbleAuthoringTests` 末尾追加
  `// MARK: T6` 审计块（22 条断言，仅加块不新增函数，登记面不变）。
- 文档：本文件 + `docs/README.md` design/ 索引行。
- 实跑：`bash scripts/linux_pure_logic_tests.sh` → `LinuxPureLogic: 1418 checks, 1418 passed, 0 failed`
  （t6 50 条断言；T6 初版 47 条，T2 新增 7 维严格链 + 不再等于 standard 2 条，T3 新增
  roleFonts 覆盖 10 套 + title/hint 非空 1 条并改写覆盖断言）；五件套门禁全绿。
