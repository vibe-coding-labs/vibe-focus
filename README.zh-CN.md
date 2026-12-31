<p align="center">
  <img src="assets/AppIcon.png" width="112" alt="Vibe Focus 应用图标">
</p>

<h1 align="center">Vibe Focus</h1>

<p align="center">
  <strong>窗口自动就位，编码不再扭头。</strong><br>
  为多显示器 Vibe Coding 而生的 macOS 菜单栏窗口自动驾驶。
</p>

<p align="center">
  <a href="README.md">English</a> · <strong>简体中文</strong>
</p>

<p align="center">
  <a href="https://github.com/vibe-coding-labs/vibe-focus/releases"><img alt="Release" src="https://img.shields.io/github/v/release/vibe-coding-labs/vibe-focus?color=4c8bf5"></a>
  <img alt="macOS 13+" src="https://img.shields.io/badge/macOS-13%2B-000000?logo=apple&logoColor=white">
  <img alt="Swift 5.9" src="https://img.shields.io/badge/Swift-5.9-F05138?logo=swift&logoColor=white">
  <img alt="License" src="https://img.shields.io/badge/license-Apache--2.0-blue">
  <a href="https://vibe-coding-labs.github.io/vibe-focus/"><img alt="官网" src="https://img.shields.io/badge/website-live-2ea44f"></a>
</p>

<p align="center">
  <img src="website/public/demos/hero-3d-demo.gif" width="720" alt="3D 桌面演示：副屏里的 Claude 终端窗口飞向 MacBook 并铺满，再按 Control-Q 精确飞回原格">
</p>

Vibe Focus 是一个轻量的 macOS 菜单栏应用：**让窗口主动来找你**，而不是你反复去找窗口。

按一次快捷键，当前窗口会移动到主屏并铺满可见区域；再按一次，精确恢复原来的位置、尺寸，以及（安装 yabai 时）原来的工作区。除了手动快捷键，Vibe Focus 还能监听 Claude Code / Codex 会话，在 AI 完成响应的瞬间把对应终端窗口拉到主屏——不用再扭头确认 AI 是否已经做完。

它不是平铺式窗口管理器，也不会接管你的桌面。它只做那层很小的自动化，替你省掉「找窗口 → 拖到主屏 → 调大小 → 再摆回去」的重复动作。

---

## 为什么需要 Vibe Focus

多屏工作里，真正消耗人的往往不是「移动窗口」本身，而是这些低频但高打断的动作：

- **AI 在另一块屏上完成了。** 你总要隔一会儿扭头看一眼 Claude Code / Codex 是否已经回复。
- **录屏、演示、开会要开始了。** 需要的窗口在副屏，只能手动拖回来、再拉尺寸。
- **临时聚焦之后回不去。** 看完一眼后，原来的位置和大小很难精确复原。
- **原生全屏太重。** 它会切到独立 Space；你只是想让一个窗口临时铺满，并不想新建一整个桌面。
- **窗口工具要么太手动，要么太侵入。** 完整的平铺管理器会重排所有窗口；普通快捷键又只覆盖一半场景。

Vibe Focus 保持你原有的桌面布局不变，只移动你指定的那个窗口，结束后再精确放回原处。

## 核心能力

### 一键聚焦与精确恢复

按 **⌃Q** 把当前窗口移动到主屏并铺满可见区域；再按 **⌃Q** 恢复到记录的位置和尺寸，安装 yabai 时还能回到原来的工作区。移动记录会持久化，应用重启后依然可以恢复。

窗口移动按「**原子、无动画**」设计：位置与尺寸写入合并下发，Vibe Focus 运行期间强制 yabai 的窗口动画时长为 `0.0`；iTerm2 跨屏移动走专用的 Apple Events 单帧通道，不会出现「先跳过去再长大」的中间态。其他应用使用经过真机验证的两段式路径。

### AI 会话自动聚焦

Vibe Focus 在本地运行 Hook 服务（默认 `127.0.0.1:39277`），理解 Claude Code / Codex 的 Hook 生命周期：

| 事件 | Vibe Focus 可以做什么 |
|---|---|
| `SessionStart` | 通过 TTY/PPID（远程会话通过 SSH machine label）把 `session_id` 绑定到终端窗口 |
| `Stop` | 响应完成时，把绑定窗口拉回主屏（需手动开启） |
| `SessionEnd` | 会话结束时，把绑定窗口拉回主屏（需手动开启） |
| `UserPromptSubmit` | 终端回车提交时窗口原地不动；通过输入气泡提交时则恢复原位 |
| `Notification` | Claude 等待权限确认或输入时，投递 macOS 通知（Hook 服务开启后默认启用） |

绑定按会话隔离，多个 Claude Code 实例并行运行不会互相串窗。Hook 服务在你于设置页开启之前不会启动；拉窗类触发也各自独立开关，默认关闭。

### 不切窗口直接下指令

按 **⌃X** 唤出输入气泡。你在原地输入指令，Vibe Focus 一次性注入目标终端——不切窗口，SSH 远程会话也不会出现逐键回卡的延迟。气泡支持 Markdown 实时渲染、列表自动编号（行尾回车 `1. 项` 自动接 `2. `，空项回车退出列表）、↑/↓ 翻阅历史、`⌘Y` 历史面板、按窗口保留草稿，并在回车提交前通过 Accessibility 回读验证，长文本不会卡在「已粘贴但未发送」的中间态。气泡还支持主题样式：内置奶油暖底 / 樱花淡粉 / 深夜蓝调 / 终端绿字 / 纸墨黑白 / 中性灰调六套，也可在 `~/.vibefocus/bubble-themes.json` 写自己的主题（颜色、圆角、按钮形状、字体，除 id 外字段都可省略并从 parent 继承，改一个颜色就是一行）。切换即时生效，AI Agent 可通过 `bubble theme list` / `bubble theme set` 与已安装的技能包直接创作并启用主题。另有独立的**版式样式**层（标准 / 紧凑 / 宽松 / 极简：留白、底栏高度、提示/历史钮/缩放把手显隐、行距、描边与投影），与配色正交可任意组合——`~/.vibefocus/bubble-styles.json` 自定义，`bubble style list` / `bubble style set` 由 Agent 切换。

### 把终端摆成网格

在指定屏幕或工作区创建 n×m 终端网格，或者捕获你已经摆好的终端窗口。网格会记住位置和 Claude session，之后可以恢复并自动执行 `claude --resume`。网格创建与会话恢复目前支持 **Terminal.app 和 iTerm2**；其他终端窗口仍可单独移动和聚焦。

### 恢复整套多屏会话

捕获当前跨屏幕、跨工作区、跨窗口、跨 pane 的终端布局，在重启或重连后重建。会话恢复使用 yabai 做跨 Space 发现，通过 Terminal/iTerm2 枚举 pane，并能定位本地或远程（`ssh`）会话后继续恢复。

### 看清每个窗口在哪

屏幕小地图浮层实时显示每块屏幕上的窗口分布；空间角标用「屏号-位次」标记每块屏，让窗口归属一目了然。两者都是可选功能，可在设置页开关。

### 跨屏与远程协同

Vibe Focus 同时处理同屏移动、跨屏移动和跨工作区移动（后者依赖 yabai）。远程场景下，SSH 主机上的一个小型转发器会把 Hook 事件送回你的 Mac，因此跑在远程机器上的 Claude Code 会话，也能把本机对应的终端窗口拉到主屏。

### 权限问题可诊断、可自愈

控制其他应用的窗口必须获得辅助功能权限。Vibe Focus 提供 Doctor 诊断（`--diagnose`）和轻量 AX 探针（`--check-ax`），如实报告授权状态、安装身份、登录项、Hook 连接和快捷键状态；它还会自愈常见的授权竞态，并在重装导致签名变化时明确提示。

### Agent 原生控制

每一个 GUI 动作都有对应的 Agent 等价物，同一能力层通过三个通道暴露：

- **CLI** —— `VibeFocusHotkeys status`、`windows list`、`windows move-main`、`grid create`、`snapshot capture/restore`、`notify`、`settings get/set` 等。
- **HTTP API** —— `GET/POST http://127.0.0.1:<port>/api/v1/*`，使用 `X-VibeFocus-Token` 鉴权。
- **MCP** —— `VibeFocusMCP` stdio 桥向 Claude Code 和 Codex 暴露 `vibefocus_*` 工具族（源码装机随包分发）。

Agent 接入**默认完全关闭**。在 **设置 → Agent 接入** 中开启总开关后才能读取状态；移动窗口、创建窗口、修改设置还各自需要额外的子开关。API 只绑定回环地址，即使开启 LAN 模式也不会暴露到 `0.0.0.0`。

## 支持范围

| 能力 | 支持情况 |
|---|---|
| 移动 / 聚焦 / 恢复普通窗口 | 任何具有可控制 Accessibility 窗口的 macOS 应用 |
| Claude Code / Codex 会话绑定 | Terminal.app、iTerm2、Warp、Ghostty、Alacritty、kitty、WezTerm、Hyper、Tabby、VS Code、Cursor |
| 终端网格与会话恢复 | Terminal.app、iTerm2（AppleScript 自动化）；布局捕获还需要 yabai |
| 跨屏单帧移动 | iTerm2（Apple Events）；其他应用使用两段式路径 |
| 跨工作区移动 / 小地图 / 会话恢复 | 需要 [yabai](https://github.com/koekeishiya/yabai) |

## 安装

### 环境要求

- macOS 13 Ventura 或更高版本
- 辅助功能权限（控制其他应用窗口所必需）
- Xcode Command Line Tools 与 Swift 5.9+（仅从源码构建时需要）
- 可选：[yabai](https://github.com/koekeishiya/yabai)，用于跨工作区与会话恢复能力

### 方式一：下载发行版

1. 从 [GitHub Releases](https://github.com/vibe-coding-labs/vibe-focus/releases) 下载 `VibeFocus-<版本>-macos.zip`。
2. 解压后把 `VibeFocus.app` 拖进 `/Applications`（或放在任意位置运行）。
3. 首次启动若被 Gatekeeper 拦截，右键点击应用 → **打开** 一次即可。

当前发行包面向 **Apple Silicon（arm64）**。Intel Mac 可按下面的步骤从源码构建。

### 方式二：从源码构建

```bash
git clone https://github.com/vibe-coding-labs/vibe-focus.git
cd vibe-focus
./install.sh
```

`install.sh` 是 `run.sh` 的薄别名；`run.sh` 是构建、装包、签名与重启的唯一事实源：

```bash
./run.sh            # 构建 release → 安装到 ~/Applications/VibeFocus.app → 签名 → 重启
./run.sh --direct   # 不装 bundle，直接运行裸二进制
```

如果希望辅助功能授权在版本更新后继续有效，建议先创建本地代码签名证书：

```bash
bash scripts/setup_local_codesign.sh
```

没有证书时 `run.sh` 会退回 ad-hoc 签名并给出警告；这种情况下，每次更新后可能需要在系统设置里重新勾选辅助功能。

### 首次启动：授予辅助功能权限

1. 启动 `VibeFocus.app`。应用常驻菜单栏，不会弹出主窗口。
2. 打开 **系统设置 → 隐私与安全性 → 辅助功能**。
3. 点击 **+**，按 `⌘⇧G`，输入：
   ```text
   ~/Applications/VibeFocus.app
   ```
4. 选择 `VibeFocus.app` 并勾选。
5. 默认快捷键 **⌃Q** 立即可用。

首次创建终端网格或恢复会话时，macOS 可能还会请求 **自动化** 权限以控制 Terminal/iTerm2，这是正常现象。

## 使用

### 默认快捷键

| 快捷键 | 动作 |
|---|---|
| `⌃Q` | 当前窗口移到主屏铺满；再按一次恢复 |
| `⌃X` | 唤出输入气泡 |
| `⌃T` | 编辑当前终端窗口标题 |
| `⌃⌥←` / `⌃⌥→` | 左半屏 / 右半屏 |
| `⌃⌥↑` / `⌃⌥↓` | 上半屏 / 下半屏 |
| `⌃⌥U` / `⌃⌥I` / `⌃⌥J` / `⌃⌥K` | 四个象限 |
| `⌃⌥Return` | 最大化 |
| `⌃⌥C` | 居中 |
| `⌃⌥N` | 移动到下一块屏幕 |

所有快捷键都可以重新录制：主快捷键在 **设置 → 通用**，摆位快捷键在 **设置 → 编排**；录制时内置常见系统快捷键冲突检查。

### 菜单栏

点击菜单栏的 **VibeFocus** 可以访问：

- **Toggle (⌃Q)** —— 与快捷键相同的聚焦/恢复动作
- **摆位** —— 全部窗口摆放动作
- **终端网格** —— 创建、捕获、恢复网格
- **设置…** —— 快捷键、集成、自动化、外观
- **Quit** —— 退出

## AI 会话自动化

让 Claude Code 或 Codex 驱动 Vibe Focus：

1. 打开 **设置 → Claude 集成**（或 **Codex 集成**）。
2. 开启本地 Hook 服务，并用一键按钮安装 Hook。安装器会写入 Hook 命令，并把凭据保存在 `~/.vibefocus/hook-config.json`（权限 `0600`）。
3. 选择哪些事件需要移动窗口：
   - **Stop** —— 响应完成
   - **SessionEnd** —— 会话结束
   - **UserPromptSubmit** —— 仅输入气泡提交时恢复；终端回车提交时窗口原地不动
4. 远程会话：在 SSH 主机上安装转发器，并把 machine label 映射到本机窗口。

Vibe Focus 不会在你不知情时修改配置：设置页会展示完整命令，安装与卸载都由你手动触发。

## Agent 接入

### CLI

应用二进制同时可作为 Agent CLI。`windows list` 与 `sessions list` 本地直读、不需要凭据；需要应用能力的命令会转发给运行中的应用，并受对应 Agent 接入授权约束。源码装机版的执行文件名是 `VibeFocusHotkeys`，下载版是 `VibeFocus`。

```bash
VibeFocusHotkeys status
VibeFocusHotkeys windows list
VibeFocusHotkeys windows move-main --id 3220
VibeFocusHotkeys windows layout --preset leftHalf
VibeFocusHotkeys grid create --rows 2 --cols 3
VibeFocusHotkeys snapshot capture --name before-refactor
VibeFocusHotkeys snapshot restore --id <snapshot-id>
VibeFocusHotkeys notify --text "构建完成"
VibeFocusHotkeys settings get
VibeFocusHotkeys settings set --key sound.volume --value 0.5
```

退出码是接口契约的一部分：`0` 成功、`2` 用法错误、`3` 应用不可达、`4` token 无效、`5` 授权被拒、`6` 操作失败。

### HTTP API

Hook 服务同时暴露命令 API：

```bash
TOKEN=$(python3 -c 'import json;print(json.load(open("$HOME/.vibefocus/hook-config.json"))["token"])')

curl -s -H "X-VibeFocus-Token: $TOKEN" http://127.0.0.1:39277/api/v1/status
curl -s -H "X-VibeFocus-Token: $TOKEN" http://127.0.0.1:39277/api/v1/windows
curl -s -X POST -H "X-VibeFocus-Token: $TOKEN" -H "Content-Type: application/json" \
  -d '{"windowId":3220}' http://127.0.0.1:39277/api/v1/windows/move-main
```

API 只监听回环地址。即使开启 LAN 模式，也不会暴露到 `0.0.0.0`；远程 Agent 请走 SSH 隧道。

### MCP

打开 **设置 → Agent 接入**，为 Claude Code 或 Codex 注册 MCP 桥。它会在宿主的 MCP 配置中写入 `vibefocus` 项，并暴露以下工具：

- `vibefocus_status`、`vibefocus_settings`、`vibefocus_settings_set`
- `vibefocus_windows_list`、`vibefocus_window_move_main`、`vibefocus_window_focus`、`vibefocus_window_layout`、`vibefocus_window_float`
- `vibefocus_sessions_list`、`vibefocus_snapshots_list`、`vibefocus_snapshot_capture`、`vibefocus_snapshot_restore`
- `vibefocus_grid_create`、`vibefocus_space_switch`、`vibefocus_notify`

`VibeFocusMCP` 桥会在 `./run.sh` 装机时随包分发；当前发布 zip 只包含主程序，如需 MCP 请使用源码安装。

## 故障排查

### 快捷键没反应

1. 检查辅助功能授权并运行诊断（两种装法通用）：
   ```bash
   APP="/Applications/VibeFocus.app"   # 源码安装：~/Applications/VibeFocus.app
   BIN="$APP/Contents/MacOS/$(defaults read "$APP/Contents/Info" CFBundleExecutable)"
   "$BIN" --check-ax
   "$BIN" --diagnose
   ```
2. 确认应用正在运行：
   ```bash
   ps aux | grep -E "VibeFocus(Hotkeys)?"
   ```
3. 打开 **设置 → 通用**，查看 Doctor/状态区。
4. 试试菜单栏的 **Toggle (⌃Q)**。如果菜单有效但快捷键无效，通常是辅助功能授权或快捷键冲突。

### 已授权，但 Vibe Focus 仍显示未授权

这通常意味着授权记录指向了另一份应用副本或旧的代码签名：

```bash
tccutil reset Accessibility com.openai.vibe-focus
open /Applications/VibeFocus.app   # 源码安装：open ~/Applications/VibeFocus.app
```

然后回到 **系统设置 → 隐私与安全性 → 辅助功能** 重新勾选 `VibeFocus.app`。

### 某些窗口无法移动或恢复

部分系统窗口和原生全屏窗口不支持直接移动。Vibe Focus 做的是「铺满可见区域」，不会创建原生全屏 Space；跨工作区移动与完整会话恢复需要安装 yabai，并给 yabai 授予辅助功能权限。

### 日志与数据

| 路径 | 内容 |
|---|---|
| `~/Library/Logs/VibeFocus/vibefocus.log` | 主日志 |
| `~/Library/Logs/VibeFocus/vibefocus-events.jsonl` | 结构化事件 |
| `~/.vibefocus/vibefocus.db` | 窗口绑定、Toggle 记录、审计 |
| `~/.vibefocus/hook-config.json` | Hook 端口与 token（请勿外传） |

### 退出

点击 **VibeFocus → Quit**，或运行：

```bash
killall VibeFocus VibeFocusHotkeys 2>/dev/null || true
```

## 开发

本仓库使用 Swift Package Manager 构建，可在仅安装 Command Line Tools 的环境下工作。由于 CLT 环境不带 XCTest，项目使用自定义测试运行器。

```bash
# 构建
swift build

# 从源码运行（会安装 bundle 并重启）
./run.sh

# 运行独立测试套件
bash Tests/run_all_tests.sh

# 主断言基线（速度快，合并前必跑）
swift run VibeFocusTestRunner

# 脚本/工具单测（Python，无需 Swift 工具链）
python3 -m unittest discover -s scripts -p 'test_*.py'

# Linux 纯逻辑通道（101 个纯逻辑源文件，任意装了 Swift 的 Linux 主机可跑）
bash scripts/linux_pure_logic_tests.sh
bash scripts/linux_pure_logic_coverage.sh

# 覆盖率管线（macOS 全量）
bash scripts/coverage_test_runner.sh
python3 scripts/coverage_report.py coverage.lcov --root .
```

测试分层：`Tests/Runner/` 是主断言基线（`VibeFocusTestRunner`，已登记 389 个域），
`Tests/Standalone/` 是契约/架构守护测试（`ArchitectureConformanceTests` R1–R14、bundle id、
网站版本），`Tests/Linux/` 是无 AppKit 的纯逻辑通道，`scripts/test_*.py` 守工具脚本，
`Tests/XCTest/` 是 Swift Testing 套件（仅完整 Xcode 可用）。

官网位于 `website/`：

```bash
cd website
npm install
npm run dev
npm run build
```

项目约定见 [CONTRIBUTING.md](CONTRIBUTING.md) 和 [AGENTS.md](AGENTS.md)。在 macOS 上跑长时间测试或覆盖率时，显示器睡眠可能导致窗口服务器查询被截断，建议使用 `caffeinate -d` 前缀。

## 项目结构

```text
.
├── Sources/
│   ├── App/                  # 应用生命周期、菜单栏、登录项、声音
│   ├── AppEntry/             # 主程序入口与 CLI 分发
│   ├── Api/                  # Agent API、MCP 协议、授权、接入物料
│   ├── Bubble/               # ⌃X 输入气泡、草稿、历史
│   ├── Hook/                 # Claude Code / Codex Hook 服务与处理器
│   ├── HotKey/               # 全局热键捕获与冲突检查
│   ├── Layout/               # 摆位预设及其热键
│   ├── MCPBridge/            # VibeFocusMCP stdio 桥
│   ├── Overlay/              # 小地图与空间角标浮层
│   ├── Screen/               # 屏幕几何与可用区学习
│   ├── SessionRestore/       # 多屏 / 多工作区会话快照
│   ├── Settings/             # SwiftUI 设置界面
│   ├── Space/                # macOS Space 控制（yabai 集成）
│   ├── Support/              # 日志、持久化、签名、诊断
│   ├── TerminalGrid/         # 终端网格创建与恢复
│   ├── TitleEditor/          # 终端窗口标题编辑
│   ├── Toggle/               # 聚焦 / 恢复引擎
│   └── Window/               # 窗口发现、AX 读写、移动
├── Tests/
│   ├── Runner/               # VibeFocusTestRunner（主断言基线）
│   ├── Standalone/           # 无外部依赖的逻辑测试
│   └── XCTest/               # XCTest 套件（完整 Xcode）
├── docs/                     # 架构、排障手册、质量账本
├── website/                  # 产品官网（React + Vite）
├── assets/                   # 图标与品牌资源
├── scripts/                  # 构建、打包、覆盖率、诊断脚本
├── install.sh                # run.sh 的别名
├── run.sh                    # 构建 → 安装 → 签名 → 重启
└── CHANGELOG.md
```

## 文档

- [架构基线](docs/architecture-baseline.md) —— 模块边界与纯函数内核
- [窗口恢复架构](docs/window-restore-architecture.md) —— 聚焦/恢复管线与失败处理
- [Agent 接入设计](docs/design-agent-access.md) —— CLI / HTTP / MCP 能力层
- [排障手册](docs/troubleshooting-runbook.md) —— 权限、绑定与移动诊断
- [辅助功能权限持久化](docs/tcc-accessibility-permission-persistence.md) —— 授权为什么会失效，以及 Vibe Focus 如何处理
- [yabai 指南](docs/yabai-guide/README.md) —— 可选的跨 Space 配置
- [性能归因手册](docs/performance-triage-runbook.md) —— 可见动画与总时长两条正交轴
- [CHANGELOG](CHANGELOG.md) —— 版本历史

## 参与贡献

欢迎提交 Issue 和 Pull Request。请先阅读 [CONTRIBUTING.md](CONTRIBUTING.md)，保持改动聚焦；提交 Bug 时请附上 macOS 版本、Vibe Focus 版本和复现步骤。

## 许可证

[Apache License 2.0](LICENSE) © Vibe Focus contributors。
