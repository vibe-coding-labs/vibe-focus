/**
 * 外接屏 2×3 平铺窗口的「随机字符」生成器。
 *
 * 六个 Claude Code 窗口如果共用同一段日志骨架，观众一眼就能看出是同一张
 * 贴图复制出来的。这里把窗口内容随机化收敛到一个模块：
 *
 *  - `seed` 决定一切：同一个 seed 永远生成同一段会话，截图 / 门禁用例可复现；
 *  - 不同 seed 的会话在工具调用顺序、文件、命令、输出数字、颜色上都尽量不重样；
 *  - 输出仍是「Claude Code 正在干活」的真实形态：工具调用、diff、构建/测试
 *    结果、token 计数、偶尔的权限确认，而不是纯噪声字符。
 *
 * 只依赖自身的 mulberry32 伪随机数，不读时间、不读环境——SSR、无头渲染、
 * 生产构建都得到完全一致的内容。
 */

export interface CliLine {
  text: string;
  color: string;
}

const TONE = {
  prompt: '#ff8a60',
  tool: '#8fce7a',
  text: '#d9c9ae',
  dim: '#8c7d6c',
  path: '#e8c9a2',
  add: '#7fc47a',
  del: '#e07a68',
  think: '#b48ae6',
  green: '#8fce7a',
} as const;

/** 可复现的伪随机数（每个窗口的日志固定，截图可对比）。 */
export function mulberry32(seed: number) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const FILES = [
  'WindowManager.swift',
  'FocusController.swift',
  'GridLayout.swift',
  'TilingStore.swift',
  'HotKeyRouter.swift',
  'DisplayWatcher.swift',
  'RestoreQueue.swift',
  'AnimationClock.swift',
  'SpaceIndexer.swift',
  'MenuBarStatus.swift',
  'EdgeInsets.swift',
  'heroScene.ts',
  'cliSession.ts',
  'check_hero_motion.mjs',
  'deploy-website.yml',
  'Package.swift',
];

const DIRS = [
  'src/core',
  'src/focus',
  'src/display',
  'Tests/Runner',
  'Tests/Standalone',
  'scripts',
  'docs',
  'website/src/three',
];

const PATTERNS = [
  'restoreOrigin',
  'displayIndex',
  'focusKey',
  'windowFrame',
  'legacyPath',
  'hotPlug',
  'frameSnapshot',
  'tile\\.gap',
  'MAC_WINDOW',
  'requestAnimationFrame',
];

const COMMANDS = [
  'swift build -c release',
  'swift test --filter FocusTests',
  'swift test --filter TilingTests',
  'swift run VibeFocusTestRunner',
  'npm run build',
  'npx tsc --noEmit',
  'git diff --stat',
  'git status --short',
  'node scripts/check_hero_motion.mjs',
  'xcodebuild -scheme VibeFocus build',
  'rg "restoreOrigin" src',
  'jq ".version" package.json',
];

const BUILD_OUT = [
  'Build complete · 0 errors · {s}s',
  'Build complete · 0 errors · 0 warnings',
  'Compiling vibe-focus…',
  'Linker: 0 errors · {n} objects',
  'Build cached · {s}s',
];

const TEST_OUT = [
  '{n} tests passed ({s}s)',
  '{n} tests passed · 0 failures',
  '{n} tests passed · {m} skipped',
  'E2E: {n} checks passed',
];

const CN_TASKS = [
  '梳理焦点切换路径',
  '拆分窗口恢复逻辑',
  '补全 2×3 网格布局',
  '修复多屏下的坐标偏移',
  '校验快捷键注册时机',
  '收敛窗口动画帧',
  '对齐 Mac 桌面落点',
  '校准键盘高亮时序',
  '压缩平铺窗口间隙',
  '清理桌面装饰物',
  '补齐窗口日志随机内容',
  '核对 Dock 缩放比例',
  '校准咖啡杯材质',
  '重做程序员的桌面道具',
  '检查 Pages 部署产物',
  '补一条回归断言',
];

const DIFF_LINES = [
  '+ store.save(win.frame)',
  '+ win.move(to: .mainDisplay)',
  '- win.move(to: .display)',
  '+ guard displayCount > {n} else { return }',
  '+ scheduleRestore(after: {s})',
  '- legacyRestorePath()',
  '+ let snapshot = FrameStore.load()',
  '+ focus.request(key: .toggle)',
  '+ grid.reflow(2 × 3)',
  '- hardcoded.screenIndex',
  '+ t += min(dt, frameBudget)',
  '- animate(frame) // blocking',
  '+ attachedWindows += {n}',
  '+ return persisted.removeAll(keepingCapacity: true)',
];

const LOG_CANVAS = { w: 440, h: 1050, visible: 350, line: 30 };
export const CLI_LOG_CANVAS = LOG_CANVAS;

/** 生成一段「Claude Code 正在干活」的滚动日志，块与数字都按 seed 随机。 */
export function buildCliSession(seed: number, prompt: string): CliLine[] {
  const rand = mulberry32(seed * 7919 + 17);
  const pick = <T,>(list: readonly T[]): T => list[Math.floor(rand() * list.length)];
  const int = (min: number, max: number) => min + Math.floor(rand() * (max - min + 1));
  const dec = (min: number, max: number) => (min + rand() * (max - min)).toFixed(1);
  const hex = () => int(0, 0xffff).toString(16).padStart(4, '0');
  const tokenK = () => (0.3 + rand() * 3.6).toFixed(1);
  const fill = (tpl: string) =>
    tpl.replace(/\{n\}/g, () => String(int(2, 160))).replace(/\{s\}/g, () => dec(0.2, 12));
  const lines: CliLine[] = [];
  const push = (text: string, color: string = TONE.text) => lines.push({ text, color });

  // 每个窗口的指令是唯一的；后面的内容由 seed 长出来。
  push(`❯ ${prompt}`, TONE.prompt);
  push('');
  push(`· Thinking… (${int(2, 14)}s · ↑ ${tokenK()}k tokens)`, TONE.think);
  push('');

  const beats: Array<() => void> = [
    // 读文件 / 搜索
    () => {
      const file = pick(FILES);
      push(`● Read(${file})`, TONE.path);
      push(`  ↳ Read ${int(60, 340)} lines · ${dec(0.2, 1.4)}s`, TONE.dim);
      if (rand() < 0.6) {
        push(`● Grep(${pick(PATTERNS)})`, TONE.path);
        push(`  ↳ Found ${int(2, 18)} matches in ${int(1, 6)} files`, TONE.dim);
      }
      push('');
    },
    // 改代码：带几行真实的 diff
    () => {
      const file = pick(FILES);
      push(`● Edit(${file})`, TONE.path);
      push(`  ↳ Updated with ${int(1, 6)} additions and ${int(0, 3)} removals`, TONE.green);
      const rows = int(2, 4);
      const pool = [...DIFF_LINES].sort(() => rand() - 0.5);
      pool.slice(0, rows).forEach((raw) => {
        const text = fill(raw);
        push(`     ${text}`, text.startsWith('+') ? TONE.add : TONE.del);
      });
      push('');
    },
    // 跑命令：构建 / 测试 / 检查
    () => {
      const cmd = pick(COMMANDS);
      push(`● Bash(${cmd})`, TONE.path);
      const out =
        cmd.includes('test') || cmd.includes('Runner')
          ? fill(pick(TEST_OUT))
          : cmd.includes('build')
            ? fill(pick(BUILD_OUT))
            : rand() < 0.5
              ? `OK · ${int(2, 40)} files · ${dec(0.1, 2.4)}s`
              : `clean · ${int(0, 3)} warnings`;
      push(`  ↳ ${out}`, TONE.green);
      push('');
    },
    // 待办清单
    () => {
      const n = int(2, 5);
      push(`● TodoWrite(${n} items)`, TONE.path);
      for (let i = 0; i < Math.min(n, 3); i++) {
        push(`  ↳ [${i === 0 ? 'x' : ' '}] ${pick(CN_TASKS)}`, TONE.dim);
      }
      push('');
    },
    // 写新文件
    () => {
      push(`● Write(${pick(DIRS)}/${pick(FILES)})`, TONE.path);
      push(`  ↳ Wrote ${int(12, 180)} lines · ${dec(0.1, 0.9)}s`, TONE.dim);
      push('');
    },
    // 思考 / token 计费
    () => {
      push(`✻ Cooked for ${int(2, 19)}s · ↑ ${tokenK()}k tokens`, TONE.think);
      push(`· 正在收敛上下文… (${int(20, 68)}% used)`, TONE.dim);
      push('');
    },
    // 权限确认
    () => {
      push(`⚠ Approval needed: ${pick(COMMANDS)}`, TONE.prompt);
      push(`  ↳ waiting for allow… (${int(4, 30)}s)`, TONE.dim);
      push(`· Allow once [y/N] · ${hex()}`, TONE.think);
      push('');
    },
    // 偶发失败 → 定位
    () => {
      push(`✗ ${int(1, 4)} tests failed · ${pick(FILES)}:${int(20, 220)}`, TONE.del);
      push(`· 正在复现失败用例… (${int(1, 3)}/${int(3, 9)})`, TONE.think);
      push(`✓ ${pick(CN_TASKS)} · 已定位 ${int(2, 9)} 个文件`, TONE.tool);
      push('');
    },
  ];

  // 每块屏 6 个窗口：先随机抽 3–5 个不同的块，再打乱顺序，
  // 让相邻窗口即使抽到同一类块，具体文件/命令/数字也各不相同。
  const beatCount = int(3, 5);
  const shuffled = [...beats].sort(() => rand() - 0.5).slice(0, beatCount);
  shuffled.forEach((beat) => beat());

  // 收尾：保证整块画布（3 屏高）都被内容填满。滚动是整块画布循环，
  // 如果尾部留长空白，某块窗口的可见区恰好落进空白区，就会看上去
  // 是一扇「空窗口」。这里不够就把随机块再跑一遍，而不是补空行。
  let guard = 0;
  while (lines.length < 32 && guard < 18) {
    const beat = beats[Math.floor(rand() * beats.length)];
    beat();
    guard++;
  }
  push('· 正在更新 CHANGELOG.md…', TONE.think);
  push(`✓ ${pick(CN_TASKS)} · ${int(2, 9)} files touched (#${int(120, 199)})`, TONE.tool);
  push(`❯ ${rand() < 0.5 ? '继续' : '跑一遍测试'}`, TONE.prompt);
  push('');
  return lines.slice(0, 35);
}
