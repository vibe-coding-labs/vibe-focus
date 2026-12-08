# vibe-focus 项目开发约定

## 强制规则：所有变更一律走分支 + pathspec 定向（2026-11-21 修订）

本项目由多个 agent 会话并行开发。直接在共享主工作区（检出 `main`）里改文件或提交，
会互相覆盖在途 WIP、提交互相卷入。因此：

> **꞉ 2026-11-21 用户明确要求：禁止再在仓库同级父目录创建 `vibe-focus-<topic>` 目录。**
> 每条会话都要在他 `~/github/<project>/` 下留一个同名前缀目录，他分不清也管不过来。
> 原来的 `git worktree add ../vibe-focus-<topic>` 做法已废止（历史遗留的 4 个目录已收拢清理）。
> 隔离改由**分支**承担——目录隔离本来就不是防互踩的关键。

### 1. 开新任务先开工作分支（不新开目录）

```bash
git fetch origin
git switch -c <type>/<topic> origin/main
```

- `<type>` 用 `feat` / `fix` / `perf` / `docs` / `refactor` / `test`；
- 必须从最新 `origin/main` 起程，不要从本地旧分支起程；
- 任务完成合并回 main 后 `git switch main` + `git branch -d <分支>` 清掉。

若确实需要第二份物理检出（例如并行跑两套构建），只能建在**仓库内**已被 `.gitignore`
覆盖的 `.worktrees/<topic>/`，绝不放同级父目录，任务结束立刻 `git worktree remove`。
`.worktrees/` 已加入本仓 `.gitignore`。

### 2. 提交一律 pathspec 定向

```bash
git add <具体文件...>
git commit -m "..." -- <具体文件...>
```

禁止 `git add -A` / `git add .` / `git commit -a`——并行会话下宽泛 add 必然卷入他人 WIP
（2026-09-02 实际发生过：`git add` 卷入并行会话已暂存文件，靠 reset 拆分才没污染对方工作）。

### 3. 别人的在途改动一律不碰

主工作区里发现未提交/编译不过的文件，那是别的会话的工作中间态：
不修改、不修复、不提交、不 stash。需要合并通道时存档到 `wip/` 分支让路，
并把冲突现场留给该会话本人解决。

### 4. 任务完成的定义 = 合并回 main 并推送

1. 当前目录（工作分支上）跑门禁，全绿才准合：
   - `swift build` 零警告；
   - `bash Tests/run_all_tests.sh` 全绿；
   - `swift run VibeFocusTestRunner` 全绿（无条件必跑——B56 起 Runner 是主断言基线，
     896+ checks 秒级；新增断言入对应域文件 `Tests/Runner/RunnerXxxTests.swift`）；
   - **显示睡眠防护（B319 实证）**：用户离开期跑 Runner/覆盖率管线一律加
     `caffeinate -d` 前缀（如 `caffeinate -d swift run VibeFocusTestRunner`）。
     显示睡眠期 yabai 全局查询确定性截断（B299 在案）**且 WindowServer 自有
     layer0 窗成为「第一个他属在屏窗」类夹具的唯一候选**——BindingVerifier/
     BindingResolution 等测试确定性假红（2026-11-09 03:11 pid157 实锤 ×3 轮全败，
     用户回来即自愈）；选择器已排除 WindowServer/loginwindow，但 caffeinate 是
     根防护。诊断：`yabai -m query --spaces | wc -c` == 2 即中招。
   - **覆盖率指引（非硬门禁）**：跑完 `scripts/coverage_test_runner.sh` 后可用
     `python3 scripts/coverage_report.py coverage.lcov --root .` 看模块/文件级洼地，
     或加 `--baseline <tsv>` 检查逐文件倒退；口径与豁免见 `docs/coverage-guidance.md`。
2. `git fetch origin` 确认 `origin/main` 无新提交（有则先 rebase/merge 解决冲突）；
3. `git push origin HEAD:main`（fast-forward）；
4. 合并推送后清理：`git switch main` + `git branch -d <分支>`。若用了
   `.worktrees/<topic>/` 第二检出，一并 `git worktree remove .worktrees/<topic>`。
   **不得在仓库同级父目录留下任何目录。**

### 5. 例外

仅当确认无并行会话且改动为单文件小改时，可就地提交，但 add 仍须定向；
用户在当前会话明确要求就地改时从其指示。

## website/ 改动必须部署到 GitHub Pages（2026-12-08 起）

用户看网站（含首屏 3D 场景）效果的唯一通道是线上 Pages：
<https://vibe-coding-labs.github.io/vibe-focus/>。**本地 dev server、截图、`npm run build`
通过都不算「能看效果」**——`website/**` 的改动合并推送 `main` 后必须确认 Pages 重新部署成功，
并主动把线上 URL 交给用户。

1. **自动部署**：`.github/workflows/deploy-website.yml` 监听 `main` 上的 `website/**`
   变更，自动 `npm ci` + `npm run build` + 部署，约 30–45s。推到 main 不等于结束，
   必须等最新 run 成功：
   ```bash
   gh run list --workflow=deploy-website.yml --limit 2
   gh run view <run-id> --log-failed   # 失败时
   ```
2. **未自动触发时手动部署**：`gh workflow run deploy-website.yml`（需在 main 上）。
   不要手推 `gh-pages` 分支、不要用其它发布通道。
3. **确认线上是新构建**：线上 `index.html` 引用的 bundle 哈希必须等于本地构建产物：
   ```bash
   grep -o 'assets/index-[^"]*\.js' website/dist/index.html
   curl -sL https://vibe-coding-labs.github.io/vibe-focus/ | grep -o 'assets/index-[^"]*\.js'
   ```
4. **website 门禁**（无 Swift 工具链的 Linux 会话即可跑）：
   `npx tsc -p tsconfig.app.json --noEmit`、`node scripts/check_hero_motion.mjs`、
   `npm run build`（均在 `website/` 下）。
5. **汇报给用户时给线上 URL**（可带 `?v=<bundle哈希>` 强制刷新缓存），不要只说本地验证通过。

## 单一事实源契约（2026-09-08 起，BundleIdentityContractTests 守护）

1. **bundle id**：canonical = `com.openai.vibe-focus`（run.sh 装机现状）。退役 id
   `com.vibefocus.app` 是「误启旧副本回到无修复行为」陷阱的来源——任何脚本/代码
   不得再把它写进新建 bundle 的 plist。`install.sh` 是 run.sh 的纯委派器，
   不得复活第二套构建/装包/签名实现；签名一律「证书或拒绝」。
2. **装包/重启**：生产事实源 = `run.sh`（哈希跳过保 TCC、部署锁、安装审计、
   rm 旧 bundle 全新 inode、等待旧进程退出再 open）。改动装包逻辑只改 run.sh。

## Runner 测试布局（2026-09-08 B56 起）

`Tests/Runner/main.swift` 只保留 harness 基类 `RunnerHarness`（check/计数器/构造助手）、
假依赖类与 E2E 锁尾区——**不再往 main.swift 里加测试**。新增断言：

- 找到被测域对应的 `Tests/Runner/RunnerXxxTests.swift`，把 do-block 加进它的
  `extension RunnerHarness` 方法；
- 没有对应域文件就新建一个（模仿现有文件的 extension 结构）；
- 在 `RunnerHarness.runAllTests()` 里按想跑的顺序登记一行调用。

## 脚本行为测试模式（B50/B54/B55 固化）

仓库脚本要改行为时：函数化 + `BASH_SOURCE` 守卫做成可 source 模板库 + 环境变量
注入缝，然后按 `Tests/Standalone/KeepaliveWrapperDecisionTests.swift` /
`InstallRestartHardeningTests.swift` 的方式对**生成物/真实脚本**做行为测试——
不写镜像副本。

## 背景注记（2026-09-02/03 首个完整执行样本，2026-11-21 换通道）

`feat/sound-iteration` 线 rebase 回 main 零冲突、门禁全绿后 fast-forward 合并。
其间另一会话的在途 WIP（SoundManager.swift 重叠改动）挡住快进，按第 3 条存档
`wip/` 分支让路、待其提交后合并——并行协作的关键经验（分支 + pathspec 定向 +
WIP 不碰）已被 2026-11-21 的修订完整保留；只有「独立目录」这一层被换成
「独立分支」，原因是父目录堆积目录对用户是纯负担。
