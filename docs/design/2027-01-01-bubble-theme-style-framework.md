# 输入框主题 / 版式样式：可配置、可传播框架（T3）

> 日期：2027-01-01
> 关联：`Sources/Bubble/InputBubbleSpecChain.swift`、`Sources/Bubble/InputBubbleStyleCatalog.swift`、
> `Sources/Bubble/InputBubbleThemeCatalog+UserFiles.swift`、`Resources/schema/*.schema.json`
> 测试：`Tests/Linux/PureLogicTests.swift`（`t13BubbleFrameworkTests`）、
> `Tests/Runner/RunnerBubbleThemeTests.swift` / `RunnerBubbleStyleTests.swift`（L 段）、
> `Tests/Runner/RunnerBubbleHistoryPanelControllerTests.swift`（T3 历史面板热刷段）

## 1. 分层与单一事实源

- **主题（Theme）**：配色、圆角/形状、字体角色（body/hint/button/title/preview/meta）。
  纯逻辑定义在 `Sources/Bubble/InputBubbleThemeDocument.swift` / `InputBubbleTheme.swift`，
  JSON 文档 `BubbleThemeDocument` 经 `InputBubbleThemeResolver.merge(document:parent:)` 解析为 `InputBubbleThemeSpec`。
- **版式样式（Style）**：留白/内边距/显隐/行距/面板几何，90+ token 全部收在
  `BubbleStyleDocument`（`Sources/Bubble/InputBubbleStyle.swift:384`），经
  `InputBubbleStyleResolver.merge(document:parent:id:warnings:)`（`:502`）解析为 `InputBubbleStyleSpec`。
- 两层正交：主题决定“长什么样”，样式决定“排多宽/留多少/显不显示”。旧行为默认值 =
  历史硬编码值（零漂移），用户不配置时与 T2 之前完全一致。

## 2. 共享 parent 链解析器（重复代码消除）

`Sources/Bubble/InputBubbleSpecChain.swift` 把原先主题/样式各写一份的“多候选 parent、
成环检测、version 校验、重复 id、缺失父级回退、局部覆盖合并”抽成泛型
`InputBubbleSpecChainResolver<Document, Spec>`：

| 组成 | 作用 |
| --- | --- |
| `InputBubbleSpecChainTexts` | 两类文档的告警文案（`.bubbleTheme` / `.bubbleStyle`） |
| `InputBubbleSpecChainResolver.Config` | 每类文档注入：`topKey`、`decodeElement`、`idOf`、`parentCandidates`、`versionOf`、`merge` |
| `parse(data:builtinsByID:defaultSpec:config:)` | 单入口：解码数组 → 去重 → 逐条按 `parent` + `parents` 候选链解析 → 成环/缺失/版本告警 → 失败回落默认 spec |
| `parse` 外层回退修复 | 多 parent 绕环（候选 1 成环、候选 2 可用）时，把被成环候选污染的 tentative 条目清退重解析 |

- 主题侧：`InputBubbleThemeCatalog.parseUserThemes(data:)`（`InputBubbleThemeCatalog+UserFiles.swift:69`）
  委托共享 resolver。
- 样式侧：`InputBubbleStyleCatalog.parseUserStyles(data:)`（`InputBubbleStyleCatalog.swift:167`）委托同一 resolver。
- 支持字段：`parent`（首选）、`parents`（多候选链，前序不可用顺延）、`version`（缺省 1；非 1 告警并按当前格式解析）。

## 3. 组合 profile（主题携带样式）

`InputBubbleThemeStyleBinding`（`Sources/Bubble/InputBubbleTheme.swift:171`）三种形态：

- `.none`：主题不绑定样式；
- `.ref(String)`：文档字段 `styleRef`（`BubbleThemeDocument.styleRef`）；
- `.inline(style: BubbleStyleDocument, parent: String?)`：文档字段内联 `style` + 可选
  `styleParent`（或 `style.parent`）。

生效规则（`InputBubbleStyleCatalog.effectiveStyle(themeID:styleID:)`，`InputBubbleStyleCatalog.swift:214`）：

1. 用户显式选了非默认样式（`styleID != "standard"`）→ 直接 `activeStyle(id:)`，主题绑定不覆盖用户显式选择；
2. 否则看当前主题的 `styleBinding`：
   - `.none` → 原 `activeStyle(id:)`；
   - `.ref(ref)` → 用户样式命中优先，其次内置样式，缺失回落 `standard`；
   - `.inline(doc, parentID)` → 以 `parentID` 命中用户/内置样式为基底（缺省 `standard`），
     用 `InputBubbleStyleResolver.merge` 合并，合并 id 固定为 `"\(theme.id)#style"`（同主题内联样式改写 → 身份/版本变化）。
3. `effectiveStyleVersion(themeID:styleID:)`（`:256`）把主题绑定哈希（none=0、ref=`fnv1a("ref:…")`、
   inline=`fnv1a("parent:…"+JSONEncoder(doc))`）与用户样式文件内容哈希
   `userStyleContentVersion` 混合；显式非默认样式则直接取 `userStyleContentVersion`。
4. 面板指纹 `InputBubblePanelBuildPlan.Fingerprint`（`Sources/Bubble/InputBubbleLogic+Plans.swift:220`）
   增加 `styleVersion`，`needsRebuild`（`:232`）把它纳入比较；`InputBubbleThemeFingerprint.contentVersion`（`:204`）
   带入 `userThemeContentVersion`。组合内联样式或用户文件改写后，下次唤起必然重建面板。

## 4. 用户文件热重载（免重启）

- 快照与指纹：`InputBubbleFileSnapshot(exists, mtime, size, contentHash)` + `InputBubbleFileWatch.fnv1a`（FNV-1a 64 位）
  （`Sources/Bubble/InputBubbleSpecChain.swift`）。
- 目录层：`InputBubbleThemeCatalog.reloadUserThemes(home:)`（`InputBubbleThemeCatalog+UserFiles.swift:22`）/
  `reloadUserStyles(home:)`（`InputBubbleStyleCatalog.swift:114`）每次读盘并与上次快照比对；
  首次加载（无 previous）只建快照不广播；快照变化才发布
  `Notification.Name.inputBubbleUserFilesDidReload`。
- 轮询入口：`refreshUserThemesIfChanged(home:)` / `refreshUserStylesIfChanged(home:)`
  仅当“无首次快照或快照变化”时内部触发 reload 并返回 true，否则 false。
- 控制器（`Sources/Bubble/InputBubbleController.swift:760-771`）：
  - init 注册 selector 观察者 `bubbleUserFilesDidReload(_:)` 并预热两次 reload；
  - aux `userFilesWatchTimer`（2s Timer）调 `InputBubbleController.shared.tickUserFilesWatch()`
    → 两个 `refresh*IfChanged()`；有变化时通过 reload 的广播回到观察者；
  - `bubbleUserFilesDidReload` → `applyThemeToOpenPanel()` + `applyStyleToOpenPanel()` +
    `InputBubbleHistoryPanelController.shared.applyThemeLive()` + `.applyStyleLive()`
    ——气泡面板与历史面板都开着就就地刷新（不重建 panel 实例，只重设 card.styleSpec /
    hint 显隐 / textContainerInset / lineFragmentPadding / paragraph style；历史面板按新几何重设 frame）。
- 设置页（`Sources/Settings/SettingsView+InputBubbleSection.swift`）：`.onReceive(NotificationCenter…inputBubbleUserFilesDidReload…)`
  刷新主题/样式告警与候选项，并把已失效的 `themeID`/`styleID` 回落 cream/standard。

## 5. JSON Schema 与字段清单

- `Resources/schema/bubble-theme.schema.json`（47 properties）与
  `Resources/schema/bubble-style.schema.json`（100 properties），draft 2020-12，
  `required: ["id"]`、`additionalProperties: true`（未知键保留）、`x-framework` 元数据。
- 字段来源单一事实源：`InputBubbleSpecFieldCatalog.themeFields` / `.styleFields`
  （`Sources/Bubble/InputBubbleSpecChain.swift`）用 Mirror 读文档存储属性；Linux 纯逻辑
  通道与 Runner 都有断言「schema properties 集合 == Mirror 字段集合」。
- `InputBubbleSpecFieldCatalog.schemaProperties(name:root:)` 只在测试中使用（默认 root 为
  当前工作目录，Linux 脚本会 cd 到仓库根；Runner 由 `#filePath` 上溯三级仓库根显式传入）。
- `Package.swift` 以 `.copy("../Resources/schema")` 把 schema 打进资源 bundle。

## 6. 传播链路（一致解析结果）

```
用户 JSON（~/.vibefocus/…） ──► reload*/parseUser*（共享 SpecChainResolver）
      │                                   │
      │                                   ├─► InputBubbleThemeCatalog / StyleCatalog 缓存
      │                                   ├─► effectiveStyle / effectiveStyleVersion（运行时唯一生效源）
      │                                   └─► .inputBubbleUserFilesDidReload
      │                                              ├─ 控制器：applyTheme/StyleToOpenPanel（气泡面板）
      │                                              ├─ 历史面板：applyThemeLive / applyStyleLive
      │                                              └─ 设置页：warnings + 候选刷新 + 失效回落
      └─ 2s Timer refresh*IfChanged（mtime/size/hash 快照变化才 reload）
```

- 运行时面板（`InputBubbleController+Panel.swift` 的 `builtPanel`/`applyStyleToOpenPanel`/`applyThemeToOpenPanel`）
  与设置页预览（`SettingsView+InputBubbleSection.swift` 的 `stylePreview`）共用
  `InputBubbleStyleCatalog.effectiveStyle(themeID:styleID:)` 与 `InputBubbleThemeCatalog.activeTheme(id:)`。

## 7. 验证

- Linux 纯逻辑通道（`bash scripts/linux_pure_logic_tests.sh`）新增 `t13BubbleFrameworkTests`
  （`Tests/Linux/PureLogicTests.swift`）六段：A 共享解析器多 parent/成环/绕环回退/version；
  B 组合 profile 解析；C 目录层 effectiveStyle / effectiveStyleVersion / 失效回落 / 改写版本变化；
  D `InputBubbleFileWatch.fnv1a` 向量；E 热重载快照变化才广播（block 版观察者，Linux 无 ObjC 互操作）；
  F schema 字段与 Mirror 字段一致性。全通道 `LinuxPureLogic: 1154 checks, 1154 passed, 0 failed`。
- Runner 断言：
  - `Tests/Runner/RunnerBubbleThemeTests.swift` L 段（主题侧）：共享解析、组合 profile、reload 广播计数、
    内容版本 / FNV-1a、指纹重建、控制器关态零动作与定时器存在、schema ↔ 字段清单 47/100；
  - `Tests/Runner/RunnerBubbleStyleTests.swift` L 段（样式侧）：共享解析、样式 reload 广播、
    组合 inline/ref 的 effectiveStyle / effectiveStyleVersion / 显式优先、面板相位 open 下
    builtPanel 取内联绑定 → 主题文件热重载（不重建面板即刷新刻度/文本度量）→ 样式文件热重载（7→8）；
  - `Tests/Runner/RunnerBubbleHistoryPanelControllerTests.swift` T3 段：已开历史面板随用户样式
    选择与样式文件热重载更新 `panelWidth` 与关闭钮位置。
  - 说明：本仓库开发机为 Linux，Runner 依赖 AppKit 只能在 macOS 门禁（Verify workflow
    `VIBEFOCUS_UI_E2E=1` 等）上真跑；Linux 侧仅做 `swiftc -parse` 语法检查。
- 脚本门禁：`python3 -m unittest discover -s scripts -p 'test_*.py'`、
  `python3 scripts/check_runner_registration.py --root .`。

## 8. 边界与已知约束

- 未知 JSON 键：`additionalProperties: true`，文档解码忽略未知键但字段清单/schema 用于校验与
  Agent 引导（T4 提供 CLI validate）。
- 成环/缺失 parent：不抛错，告警并回落默认 spec（cream / standard）；单条失败不阻断其余条目。
- 多候选绕环：候选 1 成环时被污染的 tentative 条目会清退并按后续候选重解析。
- 热重载轮询周期 2s（Timer 在控制器 init 创建；Linux 测试不依赖 Timer 直接调 refresh*IfChanged）。
- 显式用户样式选择（非 standard）始终优先于主题绑定，避免主题切换“锁死”用户手工选择。
