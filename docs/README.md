# docs 索引

本目录的长期文档按类别归档在子目录中，根目录只保留本索引（历史遗留的平铺文档暂不移动，
新文档请一律放类别目录并在下方补一行）。

## design/

- [2027-01-01 输入框主题 / 版式样式可配置可传播框架（T3）](design/2027-01-01-bubble-theme-style-framework.md)
  — 共享 parent 链解析器、组合 profile（styleRef/styleParent/内联 style）、热重载、
  JSON Schema/字段清单与控制器/历史面板/设置页传播链路。
- [2027-01-02 让 Claude Code 自建 / 校验 / 应用气泡主题与样式（T4）](design/2027-01-02-bubble-agent-cli-create-validate.md)
  — CLI 8 个子命令（create/validate/template/export × theme/style）、退出码与结构化 JSON 契约、
  SKILL/字段表/模板、settings/MCP token 清单与解析结果暴露。
- [2027-01-02 内置主题 10 套 / 内置样式 6 套扩充（T1）](design/2027-01-02-bubble-builtin-themes-styles-expansion.md)
  — 新增 contrast/sunwarm/forest/morandi 4 套主题与 wide/dense 2 套样式：亮暗双槽、4 种按钮形、
  字体家族/字重/字号组合、roleFonts/headingFontSizes 补全与旧 6 主题/standard 零漂移契约。
- [2027-01-02 主题对比度审计与设计质量报告（T2）](design/2027-01-02-bubble-theme-contrast-audit.md)
  — WCAG 2.x 相对亮度/对比度纯逻辑、五件套面分级与低对比 warnings（不阻止）、export/report
  contrast 段、validate contrast 数组、list quality 元数据、模板三套覆写与 10 套内置实测表。
- [2027-01-02 气泡主题/样式能力暴露为 HTTP API 与 MCP 工具（T3）](design/2027-01-02-bubble-http-api-mcp-tools.md)
  — AgentApiEndpoint.all 新增 8 个 bubble 端点（2 GET 列表 L0 + 6 POST 写类走 allowSettingsWrite 门控与写限流）、
  MCPProtocol.tools 1:1 新增 8 个 vibefocus_bubble_* 工具；纯逻辑 AgentBubbleApi（list/validate/export/create）、
  响应语义 200/400 validation_failed/400 bad_request/403 settings_write_disabled/429 rate_limited 与五件套面测试覆盖。
- [2027-01-02 CLI 与 HTTP API 能力对齐：`--remote` 转发全部 bubble 端点（T4）](design/2027-01-02-bubble-cli-http-alignment.md)
  — 给 CLI 的 `bubble theme|style list/validate/export/report/create` 增加 `--remote` 变体（9 个 remote case →
  8 个 `/api/v1/bubble/*` 端点，`runRemoteBubble` + `runViaAPI` body 重载，`--file/--stdin` 解析成 record 注入）；
  同步 AgentOnboarding SKILL 三通道文案、两份 schema 的 `x-channels`、Runner/纯逻辑/e2e(E1–E24) 断言。
- [2027-01-02 三通道一致性回归与收尾文档（T5）](design/2027-01-02-bubble-three-channel-consistency.md)
  — 自动化断言把 `AgentApiEndpoint.all`（23）/ `MCPProtocol.tools`（23）/ CLI 可达集（23）三张表
  做双向集合比较；10 套内置主题、6 套内置样式、三套主题模板与两套样式模板的全量对比度审计回归
  （含 buttonLabel 口径实测：10 套内置主题 `lowCount` 合计 0，T1 低对比治理后；治理前 15）；
  `--consistency` 独立入口 + harness F 段 + 纯逻辑 + Runner 四层测试与口径说明。

- [2027-01-02 气泡主题设计准则与内置资产全量审计（T6）](design/2027-01-02-bubble-theme-design-guidelines.md)
  — 八条设计准则 G1~G8（亮暗双槽 / 正文对比度 ≥4.5 / 五件套面分级透明 / 按钮形四选一 /
  字体家族克制 / 标题 1~6 级刻度 / 几何 token 落域与算术不变量 / 版式家族单调序）；
  10 套主题 × 47 字段与 6 套样式 × 100 字段实测表（T2 已补齐 compact/relaxed 面板几何：
  440/1.12/280 与 500/1.2/330，7 维严格链 dense < compact < standard < relaxed < wide）；
  `roleFonts` 覆盖 10 套（T3 补齐旧 6 套 title+hint）；`t6DesignAuditTests`（50 条断言）+ Runner T6 块。

- [2027-01-02 主题设计与内置样式迭代实录（T1–T3）](design/2027-01-02-bubble-theme-iteration.md)
  — T1 旧 5 套低对比治理（`lowCount` 15 → 0、`dim`/`draftBadge` 色值与对比度、`buttonText` 成对）、
  T2 compact/relaxed 面板几何分化（7 维 `dense < compact < standard < relaxed < wide` 严格链）、
  T3 `roleFonts` 覆盖 10 套 title+hint 的改进前后实测对比表；G1~G8 准则复检全通过、
  10 主题 / 6 样式审计全通过与五件套门禁实测输出。

- [2027-01-02 能力覆盖矩阵：主题/样式/配置项 × CLI/HTTP API/MCP（T4 模板三通道补齐）](design/2027-01-02-capability-coverage-matrix.md)
  — 主题 7 类 + 样式 7 类 + 可写配置项 32 项 + 只读配置项 26 项的三通道覆盖矩阵（每行标注
  CLI/HTTP/MCP 可达性与授权门/退出码/响应语义）；审计并补齐 `readAll()` 三处读回缺口
  （`grid.gap`、`overlayPosition`、`titleEditorEnabled`）；`test_capability_coverage_matrix.py`
  + 一致性 G 段 + `t7CapabilityCoverageTests` + Runner T7 块四层自动校验，结论无缺口遗留。


## bug-patterns/

- [restore-coordinate-validation](bug-patterns/restore-coordinate-validation.md)
- [user-prompt-submit-restore](bug-patterns/user-prompt-submit-restore.md)
- [tcc-permission-breakage](bug-patterns/tcc-permission-breakage.md)
- [yabai-float-and-space](bug-patterns/yabai-float-and-space.md)

## yabai-guide/

- [QUICKSTART](yabai-guide/QUICKSTART.md)
- [README](yabai-guide/README.md)

## superpowers/

（见目录内文件）

## 历史遗留（docs/ 根平铺，待后续归档）

- 质量/覆盖率：`coverage-guidance.md`、`coverage-ledger-2026-09-19.md`、`coverage-exemption-ledger.md`、
  `quality-audit-2026-09-07.md`、`quality-plan-2026-09.md`、`code-quality-playbook.md`、
  `2026-07-23-code-quality-improvement.md`、`2026-09-02-restore-thorough-fix-plan.md`、`release-readiness-audit.md`
- 架构/设计：`architecture-baseline.md`、`design-agent-access.md`、`design-rectangle-integration.md`、
  `window-restore-architecture.md`、`window-capability-matrix.md`、`robustness-roadmap.md`、
  `space-switch-regression-guard.md`、`ui-testing-guidance.md`
- 运维/排障：`performance-triage-runbook.md`、`troubleshooting-runbook.md`、
  `tcc-accessibility-permission-persistence.md`、`log-audit-2026-09-29.md`
