# Changelog

All notable changes to VibeFocus will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- **Capability coverage matrix across CLI, HTTP API and MCP (T7).**
  `docs/design/2027-01-02-capability-coverage-matrix.md` maps 7 theme capabilities,
  7 style capabilities, 32 writable settings and 26 read-only settings against the
  three channels, with authorization gates (`allowSettingsWrite`), CLI exit codes
  and HTTP response semantics. The audit found three settings whose writes had no
  read-back field in `GET /api/v1/settings`; `AgentSettingsCatalog.readAll()` now
  exposes `grid.gap`, `overlayPosition` and `titleEditorEnabled` (keeping
  `overlayEnabled` for compatibility). Guarded by `scripts/test_capability_coverage_matrix.py`,
  the consistency G section, `t7CapabilityCoverageTests` and the Runner T7 block.

- **Bubble theme design guidelines and a full audit of the built-in assets.**
  `docs/design/2027-01-02-bubble-theme-design-guidelines.md` distills eight
  design guidelines (G1–G8: light/dark dual slots, body text contrast ≥ 4.5,
  graded transparency on the five surfaces, one of four button shapes,
  restrained font families, heading scale 1–6, geometry tokens within their
  clamps plus arithmetic invariants, and monotonic spacing/row families) and
  pins every built-in asset with measured tables (10 themes × 47 fields,
  6 styles × 100 fields). `t6DesignAuditTests` (47 assertions in the Linux
  pure-logic suite) and the matching `t6:` block in `RunnerBubbleAuthoringTests`
  lock those values so later iterations can't drift silently.

- **Bubble theming reaches agents through all three channels and is regression-guarded.**
  The built-in catalog now ships **10 themes** (`cream`, `sakura`, `midnight`,
  `terminal`, `paper`, `mono`, `contrast`, `sunwarm`, `forest`, `morandi`) and
  **6 layout styles** (`standard`, `compact`, `relaxed`, `minimal`, `wide`,
  `dense`). A WCAG contrast audit (`InputBubbleThemeContrast.audit`) grades the
  light/dark text, dim, hint, accent, draft-badge and button-label pairs —
  surfaced as `contrast` in `export` / `report`, as a `contrast[]` array with
  non-blocking `contrastWarnings` in `validate`, and as `quality` metadata in
  `list`. Themes and styles can now be configured by agents over **HTTP API**
  (`/api/v1/bubble/themes`, `/api/v1/bubble/styles`, plus `theme|style`
  `validate` / `export` / `create`; write endpoints go through the
  `allowSettingsWrite` gate and write rate limit), over **MCP**
  (`vibefocus_bubble_themes_list` … `vibefocus_bubble_style_create`, 1:1 with
  the 8 endpoints) and over the **CLI** (`bubble theme|style
  list/validate/export/report/create` with a `--remote` variant that forwards
  to the same endpoints; the local commands still read/write files without the
  app). All three channels are pinned to the same 23-endpoint table by
  automated tests, together with the full contrast audit of every built-in and
  template asset.

- **The input bubble is now themeable, with user- and AI-authored themes.** Six
  built-in themes ship in Settings → Input bubble → Theme: `cream` (the existing
  look, now expressed as theme values), `sakura`, `midnight`, `terminal`,
  `paper` and `mono`. Each defines background/border/accent/text/dim/hint/
  code/draft-badge/row colors (light + dark slots), corner radius, button
  style (gradient pill / solid rounded / outline / square) and font
  (family/size/weight). The card, submit/close/history buttons, resize grip,
  the whole history panel and live Markdown rendering all follow the theme;
  switching applies live to an open bubble without rebuilding it (text, selection
  and layout are preserved).
- **Custom themes are a file, not code.** Write `~/.vibefocus/bubble-themes.json`
  (JSON array or `{"themes": [...]}`); every field except `id` is optional and
  inherits from `parent` (a built-in id or another custom theme, default
  `cream`), so a one-color tweak is a three-line entry. Invalid colors, radii,
  button styles or font families fall back to the inherited value with a
  warning instead of breaking the whole theme. A ready-to-copy template is
  written next to it as `bubble-themes.example.json` on every read.
- **Appearance override**: follow the system, or force light/dark slots for the
  bubble (and history panel) only — handy for previewing a theme under any
  system appearance.
- **Agents can do it through the existing channels.** Settings whitelist gained
  `bubble.theme` and `bubble.appearance`; the CLI gained `bubble theme list`
  (local, works without the app) and `bubble theme set --id <id>`; and the
  installed Claude skill (`SKILL.md`) now documents the exact JSON fields and
  steps, so an AI session can design and enable a theme end-to-end.

- **Layout styles are a separate layer from themes, so any look × any density
  works.** Settings → Input bubble → Layout style ships four built-ins:
  `standard` (exactly the previous layout — 12 px side insets, 26 px footer),
  `compact` (tighter insets, thin footer, hint text hidden), `relaxed` (16 px
  insets, 1.2 line spacing, taller footer) and `minimal` (no hint, no history
  button, no resize grip, no border, no shadow). A style sets layout metrics,
  which footer controls are visible, text inset, line spacing, border width and
  shadow — never colors, so it combines freely with any theme. Switching while
  the bubble is open re-lays out in place without losing the text or selection.
- **Custom layout styles are a file too.** `~/.vibefocus/bubble-styles.json`
  (array, `{"styles": [...]}` or a single object) with every field optional and
  inherited from `parent` (`standard`/`compact`/`relaxed`/`minimal` or another
  custom style). Out-of-range numbers are clamped with a warning; a ready-to-copy
  `bubble-styles.example.json` is written next to it on every read.
- **Agents can set styles the same way they set themes**: `bubble.style` on the
  settings whitelist, `bubble style list` (local, no app needed) and
  `bubble style set --id <id>` on the CLI, and the installed skill documents the
  fields.

- **Hardening fixes from the pre-release coverage/architecture audit (2026-12-28/29).**
  Six real defects fixed with reproductions and regression assertions: yabai window/display
  ids outside `UInt32` range (`SessionPanelLogic.geoMap`, `SpaceController+Switch` three sites,
  `ScreenOverlayManager+SpaceQuery`) and corrupt SQLite `window_id` rows
  (`WindowStateStore+Parsing`) no longer crash the process with Swift fatal errors;
  `AgentApiRequestDecoder.decodeWindowID` rejects fractional `windowId` (5.5 was truncated to 5);
  agent API `grid/create` with invalid `rows`/`cols` and `snapshots/capture|restore` with an
  explicit invalid `name`/`id` now return 400 `bad_request` instead of silently falling back to
  defaults (and creating a default grid); `ShellRunner` installs `terminationHandler` before
  `run()` so fast commands cannot hit the race that turned them into spurious timeouts.
  Also: `ScriptEscaping` is now the single source of truth for shell/AppleScript escaping
  (enforced by `ArchitectureConformanceTests` rules R12/R13), and regression
  `RunnerCoverageRound45BugfixTests` / `RunnerCoverageRound45RunnerTests` domains were added.

- **Fourth-sixth/seventh-round code-quality pass (2026-12-29).** Mechanical,
  behavior-preserving splits of the largest source files: `InputBubbleHistoryStore`
  (313→223 lines, models/filter extracted to `InputBubbleHistoryModels.swift`),
  `HookScriptGenerator` (371→276, hooks JSON generation split out),
  `HookInstaller` (359→230, helper-file IO and the `ProjectHookInstaller` facade split
  out), `CodexHookInstaller` (327→234, pure document transforms split out),
  `ClaudeHookPreferences` (316→293, endpoint/port helpers split out), `Doctor`
  (539→286 + entry/reports extensions) and `AgentCLI` (570→106 + router/execution
  extensions) — 50 → 43 files over 300 lines. Repeated helpers were converged into
  `TextNormalization` (`nonEmpty`, `clampedUserPort`) with an R14 architecture guard;
  the Linux pure-logic channel grew to 89 sources / 581 checks and
  `ArchitectureConformanceTests` to 17 checks. Also fixed the same
  `terminationHandler`-after-`run()` race in `YabaiClient` and `RemoteSpoolDrain`
  that had caused sporadic fast-command timeouts.

- **AI self-configuration through the CLI (2026-12-30).** Agents can now discover
  and configure VibeFocus without the user clicking the settings page:
  `VibeFocusHotkeys help` prints the full command reference; `skill list|install|uninstall
  [--host claude|codex|both]` installs the bundled SKILL.md into `~/.claude/skills/vibefocus/`
  and/or `~/.codex/skills/vibefocus/` (credentials embedded, 0600); `mcp status|register|unregister
  [--host claude|codex|both]` manages the `vibefocus_*` MCP registration in `~/.claude.json` and
  `~/.codex/config.toml`; and `bubble theme list` / `bubble style list` no longer emit a false
  "not valid JSON" warning when the user theme/style file simply does not exist.

- **Mechanical split of the three remaining >300-line bubble files (2026-12-30).**
  `InputBubbleTheme` (477→209 + `InputBubbleThemeDocument` 274), `InputBubbleThemeCatalog`
  (474→279 + `+UserFiles` 203) and `InputBubbleLogic` (621→237 + `+Layout` 159 + `+Plans` 235) —
  zero behavior change, 43 → 41 files over 300 lines.

- **Linux CLI end-to-end harness (2026-12-30).** The real `AgentCLI`/`AgentOnboarding`/
  `MCPRegistration`/theme-style catalog sources now compile to a Linux executable via
  `scripts/linux_cli_harness.sh` (minimal AppKit/Carbon/CoreGraphics stubs only) and
  `scripts/linux_cli_harness_tests.sh` (27 checks) drives `help`, `skill` and `mcp`
  install/status/uninstall for both Claude Code and Codex, plus `bubble theme list` /
  `bubble style list` across missing/valid/corrupt user JSON files. This real compilation
  also caught and fixed the `private` cross-file visibility of `InputBubbleThemeCatalog`
  after the T3 split and the public visibility of `AgentSkillHost`/`AgentSkillHostSelection`;
  `VIBEFOCUS_MCP_BINARY` env seam was added to `MCPRegistration.mcpBinaryPath`.

- **Linux runnable surface verified (2026-12-30).** The MCP stdio bridge compiles on Linux
  from the real `MCPProtocol` source (`scripts/linux_cli_harness.sh --mcp`) and a local
  127.0.0.1 mock App API drives both the CLI curl-forwarding path and MCP
  `initialize`/`tools/list`/`tools/call` end to end (`scripts/linux_cli_api_e2e_tests.sh`,
  13 checks). No whole-package build on Linux: 124 of 268 Swift files (18,429 of 52,516 lines)
  are portable; the rest depend on AppKit/SwiftUI/ApplicationServices/Carbon/GCDWebServer.

- **Fifth-round Linux pure-logic closure (fifty-round audit, 2026-12-30 → 2027-01-01).**
  The AppKit-free channel now compiles **101 real source files** (up from 89) and asserts
  **853 checks** (`scripts/linux_pure_logic_tests.sh`, 853 passed / 0 failed) with
  **99.72% line coverage** (7443 / 7464) and **93.39% function coverage** (1144 / 1225)
  via `scripts/linux_pure_logic_coverage.sh`.
  - Six portable sources added to the channel: `TerminalAutomationScript`,
    `PaneEnumeration`, `SoundPreferencesModels`, `ProjectSoundResolver`, `TerminalGridStore`
    and `SessionRestoreStore` (+171 assertions; minimal `HostStubs`/`PlatformShims` only).
  - Residual reachable arms covered (+11 assertions in `t10ResidualCoverageArms`):
    `SessionActivityTracker` cold-start restore/prune/background persist, `YabaiClient`
    candidate/cache/`findViaBashWhich` hits and `Process.run` catch arms, `FloatSettle`
    default sleep closures, `AXSelfHeal.spawnRelaunchWatcher` catch, and the `PerfMonitor`
    periodic snapshot closure. The supporting test seams (`storeURLOverride`,
    `isPersistableOverride`, `makeForTesting()`, `candidatesOverride`, `bashPathOverride`,
    `resetPathCacheForTesting()`, `snapshotPathOverride`, `scheduleSnapshotForTesting`)
    default to production behavior (nil / 300 s / original literals).
  - The remaining **21 uncovered lines across 9 files** are all C5 defensive/exhaustive
    arms and are annotated next to the source (`// C5 不可达豁免（…第五十轮）`) and in
    `docs/coverage-exemption-ledger.md`; comment lines are themselves counted by llvm-cov,
    so the annotation is single-line (`// C5 …`) or trailing on the executable line.
  - Tooling regression: Linux CLI harness 27 checks, CLI API E2E + MCP 13 checks,
    `scripts/test_*.py` 30 tests OK, Runner 389 domains / 429 call sites registered,
    `ArchitectureConformanceTests` 17 checks (R1–R14).

### Changed

- Bubble, history-panel and Markdown-preview colors, fonts and corner radii
  now come from a single theme source (`InputBubbleTheme` /
  `InputBubbleThemeCatalog`) instead of per-view hex literals. The default
  `cream` theme reproduces the previous hardcoded values exactly, so existing
  installs look identical until a theme is chosen.
- Bubble layout metrics (insets, footer height, control visibility) now come from
  `InputBubbleStyleSpec` instead of literals inside the layout function. The
  default `standard` style reproduces the previous geometry exactly; history-panel
  label fonts now follow the theme's roles instead of hardcoded system sizes.

- **The input bubble now auto-numbers lists.** Press Return at the end of a list
  item and the next line is prefilled: `1. foo` → `2. `, `9. foo` → `10. `,
  `1) foo` → `2) `, `- foo` → `- ` (leading indentation is carried over).
- Boundary rules are honest and narrow: Return in the middle of a line (a split,
  not a continuation) and lines whose marker lacks the required space after it
  (`1.item`) are left to the plain newline; Return on an empty list item
  (`1. ` / `- ` with nothing typed) exits the list (deletes the marker).
- Works in both editor modes (plain and Markdown live preview) and on both
  Return paths (⏎ continuation and ⇧⏎ `insertNewline` delegate), while any submit
  semantics (⏎ in submit-on-Enter mode, ⌘⏎ paste-only, Esc) are untouched —
  submission never carries editor behavior. IME composition and selections are
  never rewritten.
- Logic lives in the pure, AppKit-free `BubbleListContinuationPlan`
  (`Sources/Bubble/BubbleListContinuationPlan.swift`); the same marker grammar
  as `MarkdownLiveRenderPlan`, so a line that continues also renders as a list.
  Runner coverage: `runInputBubbleMarkdownTests` K1–K5 (pure truth table,
  line-context math, real `NSTextView` edit path, Markdown view re-render,
  controller key arms).

### Fixed

- **Empty/whitespace `cwd` no longer leaks the process working directory into the
  notification title (`0c140b7`).** `HookEventHandler+Notification.makeNotificationContent`
  passed `cwd` straight to `URL(fileURLWithPath:).lastPathComponent`; for `""` that resolves
  to the current working directory (on Linux the check reported `"vibe-focus"`), so the title
  read "Claude 等待输入 · vibe-focus". `cwd` is now trimmed first and treated as absent when
  empty. Regression: Linux `t6NotificationTests` (6 assertions covering the three content
  variants plus the notification switch/delivery-failure arms).

- **`RemoteSpoolDrainer.runProcess` no longer truncates large output on Linux (`5122f06`).**
  The readability-handler path intermittently stopped after three 8 KB chunks (70 KB output
  over 12 consecutive runs captured `count=24576`), returning half the payload. Pipe reads now
  run on a concurrent `readDataToEndOfFile` queue into a locked accumulator with a
  `DispatchGroup` 1 s EOF fallback (same pattern as `ShellRunner`). Regression: Linux large
  output (70 KB + 12 consecutive runs) and Runner `R48-T2b` (2 assertions: full 70 KB and
  4 consecutive runs).

- **Bold and italic text in the Markdown preview no longer go silently flat.**
  The 2026-12 theme refactor made the body font a weighted system font
  (`systemFont(ofSize:weight:)`); on macOS 26 that font loses its `.bold` symbolic
  trait when converted via `NSFontManager.convert(toHaveTrait:)`, so `**bold**`
  in the body was rendered regular while headings (already bold) were fine.
  Bold/italic variants now dispatch by font kind: system UI faces (`.AppleSystem*`,
  whose symbolic traits never carry `.bold`) go to `boldSystemFont`, named families
  (e.g. Menlo in the terminal theme) keep their family via a descriptor derive, and
  anything already bold is returned as-is — so the trait is never silently lost.

- **Cross-display moves of iTerm2 windows are now a single frame — the two-step
  "jump then grow" (and its occasional reverse) is gone for iTerm2.**
  - New channel: for iTerm2 windows moving across displays, the final frame is written
    with **one Apple Event** (`tell application id "com.googlecode.iterm2" to set bounds
    of window id N to {x1, y1, x2, y2}` — `Sources/Support/AtomicBoundsChannel.swift`,
    wired in `attemptAtomicBoundsMove` before the two-phase executor). Real-machine
    verification: 4 ms frame sampling across both directions (main→secondary with
    negative-y coordinates included) captured **zero intermediate states** and a
    pixel-exact final frame (total drift 0), focus untouched, no app-internal resize
    animation.
  - Why the old path looked like "messy animations" on iTerm2 (probe-verified
    2026-11-23/24): iTerm2 runs a ~300 ms internal ease-out animation for **every** AX
    position/size write (even position-only); back-to-back AX position+size writes get
    the position **swallowed** (deferred, sometimes seconds later — this can also wedge
    iTerm2's window state machine into an unclosable state); yabai's `--move` triple
    write (`size→position→size` from its in-process cache) compounds the character-grid
    snap. Two sequential writes each triggering their own animation = the mess users saw.
  - Scope discipline (all-case adaptive, never a hard dependency): the atomic channel is
    **iTerm2-only** (Terminal.app's AppleScript `set bounds` uses per-screen-local
    coordinates and drifts across displays — repo finding 2026-09-04, re-confirmed),
    **cross-display-only** (same-display moves keep the fast AX path; grid placement
    keeps its no-fork latency), and **falls back** to the historical two-phase path on
    any send failure or non-convergence. Fallback verification budget: 800 ms.
  - Regression fix (2026-12-19, real-machine logs): the atomic attempt used to sit
    *after* the `MoveChannelPolicy` split, so a yabai-blind iTerm2 window
    (`has-ax-reference=false`) was handed straight to the AX-direct two-phase path and
    never reached it — each AX write triggering iTerm2's own ~300 ms animation = the
    transition animation came back. The atomic attempt now runs **before** the split
    (in `moveWindowToFrameViaYabai` and in the ⌃Q pipeline's `applyAX` entry), and its
    bundle gate falls back to the live CGWindowList owner pid when the yabai query
    yields none — the whitelist check no longer depends on yabai manageability.
  - Honesty amendment: the 2026-11-23 claim "one-step cross-display+resize is physically
    impossible" was wrong in scope — it held for the AX/yabai channels only. The
    AppleScript `set bounds` channel (never tried before) achieves it for iTerm2.
    The three-constraints analysis remains valid for Terminal.app and other apps.

### Changed

- Window switching is now **animation-free** — yabai's `window_animation_duration` is
  forced to `0.0` while VibeFocus runs (`Sources/Support/YabaiAnimationGuard.swift`)
  - yabai has no per-command bypass: the global `window_animation_duration` config is the
    only switch for `window_manager_animate_window` — and that function is reached from far
    more than the two frame primitives: `--move`/`--resize` (window_manager.c:342/359/403),
    the layout re-flow after `--toggle float` (`window_node_flush` → view.c:378, which is
    the **first** step of every toggle — that's the "window slides by itself" the user
    sees), `--toggle windowed-fullscreen` / `--zoom-fullscreen` (:2394/2399), and any
    command that re-flows a view.
  - `YabaiAnimationConfig.requiresAnimationOff(arguments:)` now gates on "is this a write"
    rather than "does it contain --move/--resize", so every write command is covered
    (reads — `query`, `config <key>` without a value, `signal`, bare `space`/`window`
    selectors, `--load-sa` — are skipped; unknown domains default to protected).
  - Asserted at launch (previous value logged) and re-asserted **before every** write in
    the single yabai choke point (`SpaceController.runYabai`), throttled to 30s. Frame
    writes (`--move` / `--resize` / `--toggle float` / `--zoom-fullscreen`) additionally
    re-assert **unconditionally after** the command returns, because those are the events
    users hook `yabai -m config --load-sa` onto — the moment the switch would come back.
  - The app never restores the user's value: the whole point is that a focus-switching
    tool should jump, not glide.

- All decorative UI animation removed — VibeFocus is an efficiency tool, not a showcase
  - Settings tab bar no longer slides its selection pill (`.matchedGeometryEffect` +
    `.spring` removed); hover effects on buttons, minimap tiles and the copy chip are now
    instant instead of 100–150ms ease-outs; the copy-success icon swap is no longer
    animated.
  - The space-index overlay disables CoreAnimation implicit actions
    (`CATransaction.setDisableActions(true)`) around its layer/window writes — a space
    switch that changed the "3-1" → "3-2" label used to fade/scale over ~0.25s because
    CALayer applies implicit animations to `frame`/`backgroundColor` writes.

- Window moves are now **atomic** (single yabai message) — fixes the "multi-step,
  move-then-grow" animation and the visible pause between segments
  - `window --move` and `window --resize` are sent in one `yabai -m` invocation
    (`Sources/Support/WindowFrameCommand.swift`). yabai runs chained commands from one
    message, so there is a single fork, no inter-segment polling, and no second
    independent animation.
  - Root cause: yabai animates **each** write primitive separately when
    `window_animation_duration` is set (`window_manager_animate_window` is called by both
    `window_manager_move_window_relative` and `window_manager_resize_window_relative`).
    Splitting them into two commands therefore produced two sequential proxy animations
    separated by a `waitForPhase` poll (up to 300ms).
  - `FrameWriteExecutor` gains an optional `applyCombined` path: when present, phase 1 is
    one write of the full frame with no inter-segment wait; retries that need both
    dimensions also go out combined. The two-segment path is unchanged when it is absent
    (AX direct-write channel), and `YabaiMoveEnvironment.useCombinedWrite` can force it
    for regression tests.
  - Same treatment applied to the two other raw move+resize pairs: session-restore
    delivery (`SessionRestoreExecutor`) and terminal-grid space delivery
    (`TerminalGridController+SpaceDelivery`).

### Fixed

- Frame writes: back to the one shape that holds up on real hardware
  - **Cross-display moves never go through a bare AX position write.** WindowServer clamps
    such writes back to the source display, so the attempt fails, the executor falls back to
    a yabai move, and the window visibly moves **twice** — reported on-device as "bouncing
    back and forth." The AX position channel has been removed entirely; position always goes
    through yabai (the only channel validated for cross-display), size through AX.
  - **Enlargements keep the historical `move → resize` order.** An earlier attempt tried the
    terminal size first ("clamp is observable, so we can retry") — on-device that meant the
    window grew *once on the source display* (clamped to 1055), then moved, then grew again.
    Observability guarantees the final value, not the absence of intermediate visible states.
  - **Two steps for cross-display + resize is a physical limit, not a defect.** Three
    constraints are mutually exclusive: yabai's `--move` rewrites size from its in-process
    frame cache; iTerm2 snaps to its character grid when position and size change together
    (640 → 664); and a bare AX cross-display position write is clamped back. Size must go
    first and through AX; position can only go through yabai.
  - Earlier attempts at "one step" (single combined yabai message, all-AX position, trying
    the terminal size first, AX resize without read-back) each traded one property for
    another and were reverted after on-device regressions. All that machinery is removed
    rather than left dormant, so nobody re-adopts it by accident.
  - `docs/performance-triage-runbook.md` gains a "why is switching slow / why two steps"
    section splitting the problem into two orthogonal axes — **visible animation** (yabai
    writes size→position→size from its frame cache) and **total duration** (6 yabai forks
    per restore, no longer on the main thread since B191). Mixing them up is what made
    earlier investigations chase the wrong layer.

- （已撤回）曾有一版让位置也走 AX 直接写，号称「跨屏单步」。真机实测该通道被
  WindowServer 钳回源屏、降级后又挪一次 —— 用户看到「来回跳来跳去」。已整体移除，
  详见上方「Frame writes: back to the one shape that holds up on real hardware」。

- Restoring a window to its original frame now lands on the **exact** size — an iTerm2
  window asked to restore to `640×525` no longer comes back `664×525` (24px wide)
  - Root cause: the atomic combined write (above) handed the *size* to yabai. With
    `window_animation_duration = 0`, both `--move` and `--resize` end up in
    `window_manager_set_window_frame()`, which writes `size → position → size` and takes
    the size from yabai's **in-process** window-frame cache. For windows that snap to a
    character grid (iTerm2, ~8px per column) that sequence settles on the snapped value.
    The app writing `kAXSizeAttribute` once gets the exact 640 — same window, same target,
    only the channel differs (`e16de7b` correct, `5e0b288` onward wrong).
  - Fix: `FramePhase1Plan` (new, in `Sources/Support/FrameWriteExecutor.swift`) decides
    phase 1 by channel: **AX size writable → AX resize + yabai move back to back**; AX
    unavailable or proven to swallow writes → yabai combined message (kept, it is still
    the cheapest channel when size has to go through yabai); combined explicitly disabled
    → the historical two-segment path. Size *retries* follow the same rule, so a snapped
    window no longer spins on yabai `--resize` returning 664 forever (`frameOK=false`).
  - The `--move` half can still rewrite the cached width, so after the move the executor
    reads the frame back once (CGWindowList, no fork) and re-issues the AX size write
    **immediately** if it was overwritten — still a single visual jump.
- Window switching is now a **single** visual step — the 300ms stall between "move" and
  "grow" is gone
  - The old AX path polled `waitForPhase` between the resize and the move (25ms tick,
    300ms budget) and measured 300–378ms on restores. The AX write primitive already
    verifies its own result (`resizeViaAX` → `writeSizeWithReadback`), so the poll was
    pure latency once yabai animations were forced to 0.
  - Now the two writes are back to back with only a fixed 25ms beat
    (`WindowSettle.axPhaseSettleMs`) between them to let yabai's frame cache catch up.
    The enlarge order (`move → resize`) still waits for the window to land on the target
    display before writing the AX size — but on a 150ms budget
    (`WindowSettle.axMoveThenResizeWaitBudgetMs`, early-exit), half the old 300ms, which
    preserves the source-screen clamp protection.

- Settings window visual overhaul — unified design system introduced in
  `Sources/Settings/DesignSystem.swift` and applied across all five tabs
  - Brand indigo accent (light/dark adaptive) injected via root `.tint`, replacing
    the mix of system blue and ad-hoc colors
  - Segmented tab bar with sliding selection thumb
  - Section icon chips on every settings card; hairline borders + soft shadows
  - Unified info banners replacing per-section yellow/orange boxes
  - Gradient primary buttons for each tab's core action
  - Screen minimap redrawn as a dot-grid canvas with elevated screen tiles
  - Consistent status colors (success/warning/danger/neutral) and radii tokens

- Major codebase refactoring for maintainability and open-source readiness
  - Split 12 large files (>300 lines) into focused single-responsibility modules
  - Extracted pure decision logic for testability (decideRestore, decideWindowMove, decideWindowResolution)
  - Centralized constants to `VibeFocusConstants.swift`
  - Eliminated all force unwrap patterns in production code
  - Added allowlist validation for AppleScript string interpolation (security hardening)
- Fixed 2 pre-existing test failures in `decideRestoreEligibility`
- All 992 tests now pass with zero failures

### Added

- `CONTRIBUTING.md` — contribution guidelines
- `CHANGELOG.md` — this file
- `docs/superpowers/plans/` — refactoring plan documents

### Security

- Added UUID format validation for iTerm2 session ID interpolation
- Added TTY path allowlist validation for Terminal.app AppleScript interpolation

## [0.1.0] - 2026-03-25

### Added

- One-key window focus: move current window to main screen and maximize
- One-key window restore: return window to original position and size
- Menu bar resident app — no dock icon, no main window
- Customizable global hotkey (default: Ctrl+M)
- Claude Code Hooks integration (SessionStart/SessionEnd auto-binding)
- Multi-display support with Space management via yabai
- Terminal context matching (TTY, PID, iTerm2 session ID)
- LAN hook support for remote machine bindings
- Screen index overlay for window identification
- Login item auto-start support
- Accessibility permission diagnostics
- Sound effects for completion events
- Window state persistence across app restarts
