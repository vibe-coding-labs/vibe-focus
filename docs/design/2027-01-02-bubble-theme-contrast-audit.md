# 主题对比度审计与设计质量报告（T2）

日期：2027-01-02 · 任务：T2 新增 WCAG 对比度审计，并接入 export / report / validate / list

## 背景

主题与样式（T3/T4）已可配置可传播，内置主题也扩到了 10 套（T1），但「配得好不好」缺乏可
量化的设计质量指标：AI 或用户新建主题时，文本与底色对比度可能低到看不清；此前既没有
WCAG 相对亮度计算，也没有任何结构化告警。本任务补上纯逻辑审计层，让 CLI / 导出 / 校验
都能给出可复核的对比度报告，同时不把既有内置主题判红（只对五件套面低于 3.0 给出 warnings，
不阻止写入）。

## 1. 纯逻辑实现（无 AppKit）

文件：`Sources/Bubble/InputBubbleThemeContrast.swift`（纳入 Linux 纯逻辑通道，见
`Tests/Linux/pure_logic_files.txt`）。

- **WCAG 2.x 相对亮度**：
  - `linearize(channel) = s/12.92 if s <= 0.03928 else ((s+0.055)/1.055)^2.4`（s = 通道/255）；
  - `relativeLuminance = 0.2126·R + 0.7152·G + 0.0722·B`（黑 = 0，白 = 1）；
  - `contrastRatio = (L_hi + 0.05) / (L_lo + 0.05)`（黑/白 = 21，同色 = 1）。
- **alpha 混合** `over(fg, on: bg, alpha:)`：按 alpha 夹取 [0,1]，8bit 通道 `.rounded()` 合成。
- **分级** `Grade`：`AAA ≥ 7.0`、`AA ≥ 4.5`、`AA大字 ≥ 3.0`、`偏低 < 3.0`，中文标签
  `AAA / AA / AA大字 / 偏低`。

## 2. 审计口径

- **五件套面**（`corePairNames`）：`text / dim / hint / accent / draftBadge` 对 `background`
  的亮/暗双槽对比度；这是「禁全绿」与低对比告警的判定集合。
- **buttonLabel**：按 `buttonStyle` 取按钮文字对按钮底/描边的对比度
  （gradientPill 取 buttonText 对 accent 与 accentPeach 的较小值；solidRounded / square
  取 buttonText 对 accent；outline 取 accent 对 background）。它计入 `minRatio`、`summary`
  与 `lowPairs` 告警集；T1 低对比治理后 10 套内置主题 `lowCount` 全 0，buttonLabel 亮暗槽
  均 ≥ 3.42（最低 cream 亮 4.33 / sakura 亮 3.62，暗槽 ≥ 6.94）。
- **告警口径**：`lowPairs` 收集五件套面与 buttonLabel 中 ratio < 3.0 的项；`lowContrastWarnings(for:)`
  生成 `对比度偏低：<id> <亮|暗>槽 <name> 对比度 X.XX 低于 3.0（分级偏低）`。经
  `InputBubbleSpecAuthoring.classify` 归入 warnings（而非 errors），不阻止写入、exitCode 0。

### audit payload 结构

```
{
  "id", "name", "parent", "light", "dark",
  "minRatio", "minTextRatio", "minCoreRatio", "lowPairs", "lowCount",
  "grade", "gradeLabel",
  "summary": { "aaa", "aa", "aaLarge", "low" },
  "summaryText": "AAA … AA … AA大字 … 偏低 …"
}
slot = {
  "pairs": { name: { ratio, grade, gradeLabel, fg, bg } },
  "buttonLabel": { ratio, grade, gradeLabel, fg, bg, bgAlt?, rule }
}
```

## 3. 内置主题实测（亮/暗槽）

下表为 `text / dim / hint / accent / draftBadge` 对 background 的对比度（亮 / 暗）：

| 主题 | text | dim | hint | accent | draftBadge | lowPairs |
|---|---|---|---|---|---|---|
| `cream` | 10.48 / 14.03 | 3.08 / 4.11 | 3.65 / 5.64 | 3.46 / 6.94 | 3.08 / 8.63 | 0 |
| `sakura` | 10.87 / 13.25 | 3.06 / 3.62 | 3.83 / 5.13 | 4.02 / 7.51 | 3.10 / 9.40 | 0 |
| `midnight` | 13.49 / 15.01 | 3.09 / 3.89 | 4.35 / 5.94 | 3.63 / 9.92 | 3.08 / 11.40 | 0 |
| `terminal` | 14.45 / 16.19 | 3.11 / 4.75 | 3.89 / 5.86 | 7.62 / 15.03 | 8.55 / 17.59 | 0 |
| `paper` | 17.46 / 16.57 | 4.10 / 5.60 | 5.10 / 6.59 | 18.06 / 18.10 | 8.08 / 13.71 | 0 |
| `mono` | 12.17 / 13.00 | 3.07 / 4.64 | 3.42 / 6.11 | 6.78 / 8.62 | 3.09 / 7.31 | 0 |
| `contrast` | 21.00 / 21.00 | 16.48 / 14.88 | 14.35 / 13.48 | 8.95 / 14.88 | 8.77 / 14.88 | 0 |
| `sunwarm` | 12.36 / 14.79 | 6.27 / 8.20 | 5.37 / 9.41 | 4.51 / 10.67 | 5.68 / 10.67 | 0 |
| `forest` | 12.70 / 15.13 | 6.02 / 8.14 | 6.17 / 9.56 | 4.78 / 9.39 | 5.95 / 10.61 | 0 |
| `morandi` | 10.10 / 13.14 | 4.70 / 6.10 | 4.92 / 7.03 | 4.59 / 7.37 | 5.10 / 8.39 | 0 |

- **全部 10 套内置主题亮/暗槽 text 对比度 ≥ 4.5**（最低 cream 亮 10.48）。
- T1 低对比治理后 10 套 `lowPairs` 全 0（治理前旧 5 套合计 15 条，含 buttonLabel 口径见
  [`2027-01-02-bubble-theme-iteration.md`](2027-01-02-bubble-theme-iteration.md)）。
- **模板三套覆写**：`sources/Bubble/InputBubbleThemeCatalog+UserFiles.swift` 的 `exampleJSON()`
  中，ocean 覆写 accent / accentPeach / background / dim / hint / draftBadge / buttonText，
  ink-frame（parent mono，styleRef dense-hint）覆写 dim / hint / draftBadge / buttonText，
  使三套模板亮/暗五件套面全部 ≥ 3.0（ocean 最低 3.89、ink-frame 最低 4.85、my-paper 最低 4.10），
  模板自校验零 warnings、零 lowPairs。

## 4. CLI 接入

| 命令 | contrast 行为 |
|---|---|
| `bubble theme export [--id]` | `resolved` 后自动追加 `contrast` 段；低对比时 `warnings` 追加「对比度偏低：…」，exitCode 0 |
| `bubble theme report [--id] [--file\|--stdin]` | 本地子命令（apiEndpoint nil）；输出 `report: true` + `contrast` 段 + 低对比 warnings；`--file` 仅收单条条目（多条模板退 6 报「恰好包含 1 条条目」），`--stdin` 收 `{themes:[…]}` |
| `bubble theme validate [--file\|--stdin]` | payload 追加 `contrast` 数组（auditAll）与 `contrastWarnings`；classify 把对比度告警归 warnings |
| `bubble theme list` | 每行（内置 + 用户）追加 `quality`：`id / minTextRatio / minCoreRatio / minRatio / grade / gradeLabel / lowCount` |
| `bubble style export` | 不含 `contrast` 段（样式无颜色对比度审计） |

`AgentOnboarding.swift` 的 SKILL 正文增加 `bubble theme report` 命令与对比度审计说明（WCAG 分级、
五件套面 warnings 不阻止、新建主题建议阈值），SKILL.md 与提示词同源更新。

## 5. 测试与验收

- **纯逻辑**：`Tests/Linux/PureLogicTests.swift` 新增 `t2ThemeContrastTests()`（A 黑白=21/同色=1、
  relativeLuminance 0..1、linearize 端点；B `over` alpha=1/0/0.5 取整、越界夹取；C 分级边界
  7.0/4.5/3.0/2.99；D 10 套内置 text 亮暗 ≥4.5 与 audit 结构；E cream lowPairs / warnings 前缀 /
  classify 归 warnings / morandi 0 / qualityRow 7 键（低对比样例为自构造主题，内置 10 套全 0）；F `audit(themeEntry:)` 与 `audit(spec)` 一致、
  坏字典返 nil、exportPayload theme 带 contrast 而 style 不带；G 模板三套低对比为 0、auditAll 按
  id 升序）。`linux_pure_logic_tests.sh` 1276 checks 全过（T1 治理后 1414 checks 全过）。
- **CLI harness**：`scripts/linux_cli_harness_tests.sh` D1 断言每行 `quality`，E8b 新增 export
  contrast / report --id / report --file / report 多条目退 6 / report --stdin 低对比 / validate
  contrast 数组等 11 条用例，E9 新增 report 非法组合退 2 等 3 条。87 checks 全过。
- **Runner**：`Tests/Runner/RunnerBubbleAuthoringTests.swift` 增加 t4-1 `bubble theme report`
  解析矩阵与 usage / apiEndpoint nil 断言，t4-2 contrast/report/quality/模板 validate 断言，
  t4-3 SKILL 文案断言（Runner 需 macOS 门禁执行：`caffeinate -d swift run VibeFocusTestRunner`）。
- **验收标准对照**：
  1. 纯逻辑文件 + 边界单测（黑/白=21、同色=1、alpha 混合）✅；
  2. `bubble theme export/report` 输出 contrast 段 ✅；
  3. 全部内置主题暗/亮槽 text 对比度 ≥ 4.5 ✅（实测表见上）；
  4. 五件套面禁全绿（全部低对比项均有 warnings，`lowPairs` 覆盖）✅。
