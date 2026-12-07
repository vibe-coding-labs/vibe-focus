/**
 * 首屏 3D 桌面场景：书桌上的一台 MacBook + 左右两块外接显示器。
 *
 * 场景叙事（11.6s 循环）：
 *   1. 两块副屏各铺 2×3 个平铺窗口，MacBook 屏幕上是一个闲置的 CLI 会话；
 *   2. 左副屏里的 claude 终端被选中（高亮脉冲 + 指针点击）；
 *   3. 窗口脱离副屏，沿一条很浅的弧线滑向 MacBook，同时长到整屏大小；
 *   4. 停住展示结果：键盘上的按键真实地跟着回放敲击，⌃Q 键帽提示「再按一次」；
 *   5. 按下 ⌃Q，窗口缩小飞回副屏原格，MacBook 回到那块闲置会话。
 *
 * 键盘高亮不是装饰：每个亮起的键都对应屏幕上此刻真正发生的那一次输入。
 * 3D 之外它们也在动——手办、植物、蒸汽、RGB 光是场景的「呼吸」。
 *
 * 所有窗口内容都用 CanvasTexture 实时绘制，场景只用基础几何 + 标准材质，
 * 不加载任何外部模型/贴图（GitHub Pages 静态部署、零额外请求）。
 */

import * as THREE from 'three';
import { RoundedBoxGeometry } from 'three/examples/jsm/geometries/RoundedBoxGeometry.js';
import { RoomEnvironment } from 'three/examples/jsm/environments/RoomEnvironment.js';

/* ---------------------------------- 时间线 ---------------------------------- */

export const HERO_SCENE = {
  cycle: 11.6,
  /** 各阶段归一化时间（秒）——门禁脚本依赖这些字面量。 */
  phases: {
    // 飞行时间从 1.85s 收到 1.25s：慢速平移会让 3D 窗口看起来像一块
    // 漂在空中的黑板；真实窗口搬家是「嗖」一下到位，观感才利落。
    select: [0, 1.1] as const,
    fly: [1.1, 2.35] as const,
    hold: [2.35, 7.9] as const,
    back: [7.9, 9.15] as const,
    idle: [9.15, 11.6] as const,
  },
} as const;

export interface HeroSceneOptions {
  reducedMotion?: boolean;
}

export interface HeroSceneHandle {
  start(): void;
  stop(): void;
  dispose(): void;
  /** 供自动化截图定位时间轴（开发态暴露到 window.__vibeHeroScene）。 */
  seek(seconds: number): void;
}

/* ---------------------------------- 画布工具 ---------------------------------- */

type C2D = CanvasRenderingContext2D;

const SANS =
  '"SF Pro Text", -apple-system, BlinkMacSystemFont, "PingFang SC", "Helvetica Neue", Arial, sans-serif';
// 等宽字体末尾补 Symbol 回退：⎿ / ⏺（U+23xx）这类终端符号在部分系统上
// 会掉到陈旧的 CJK 字体里，画成两倍宽的黑方块，整块「终端感」就垮了。
const MONO =
  '"SF Mono", "JetBrains Mono", Menlo, Consolas, "DejaVu Sans Mono", "Noto Sans Mono", ' +
  '"Apple Symbols", "Segoe UI Symbol", monospace';

const INK = '#3a2e25';
const CORAL = '#e64a33';
const CORAL_SOFT = '#f26b4e';

function makeCanvas(w: number, h: number): [HTMLCanvasElement, C2D] {
  const canvas = document.createElement('canvas');
  canvas.width = w;
  canvas.height = h;
  const ctx = canvas.getContext('2d');
  if (!ctx) throw new Error('2D canvas unavailable');
  return [canvas, ctx];
}

function roundRect(ctx: C2D, x: number, y: number, w: number, h: number, r: number) {
  const rr = Math.min(r, w / 2, h / 2);
  ctx.beginPath();
  ctx.moveTo(x + rr, y);
  ctx.arcTo(x + w, y, x + w, y + h, rr);
  ctx.arcTo(x + w, y + h, x, y + h, rr);
  ctx.arcTo(x, y + h, x, y, rr);
  ctx.arcTo(x, y, x + w, y, rr);
  ctx.closePath();
}

function toTexture(canvas: HTMLCanvasElement, anisotropy = 8): THREE.CanvasTexture {
  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  tex.anisotropy = anisotropy;
  return tex;
}

/* ---------------------------------- 窗口与终端 ---------------------------------- */

interface TileSpec {
  title: string;
  prompt: string;
  /** 每个窗口用不同的种子生成日志内容。 */
  seed: number;
  /** 日志滚动速度（每秒滚过纹理高度的比例）。 */
  speed: number;
}

const TRAFFIC = ['#f26b4e', '#f2b64a', '#69c27a'];

function drawTrafficLights(ctx: C2D, x: number, y: number, r = 6) {
  TRAFFIC.forEach((color, i) => {
    ctx.beginPath();
    ctx.arc(x + i * (r * 2 + 5), y, r, 0, Math.PI * 2);
    ctx.fillStyle = color;
    ctx.fill();
  });
}

/** 可复现的伪随机数（每个窗口的日志固定，截图可对比）。 */
function mulberry32(seed: number) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const LOG_TONE = {
  prompt: '#ff8a60',
  tool: '#8fce7a',
  text: '#d9c9ae',
  dim: '#8c7d6c',
  path: '#e8c9a2',
  add: '#7fc47a',
  del: '#e07a68',
  think: '#b48ae6',
};

interface LogLine {
  text: string;
  color: string;
}

const FILES = [
  'WindowManager.swift',
  'FocusController.swift',
  'GridLayout.swift',
  'TilingStore.swift',
  'HotKeyRouter.swift',
  'DisplayWatcher.swift',
];

const TASKS = [
  '梳理焦点切换路径',
  '拆分窗口恢复逻辑',
  '补全 2×3 网格布局',
  '修复多屏下的坐标偏移',
  '校验快捷键注册时机',
  '收敛窗口动画帧',
];

/** 生成一段「Claude Code 正在干活」的滚动日志（30 行左右，循环播放）。 */
function buildLogLines(spec: TileSpec): LogLine[] {
  const rand = mulberry32(spec.seed * 7919 + 17);
  const pick = <T,>(list: T[]) => list[Math.floor(rand() * list.length)];
  const lines: LogLine[] = [];
  const push = (text: string, color = LOG_TONE.text) => lines.push({ text, color });

  push(`❯ ${spec.prompt}`, LOG_TONE.prompt);
  push('');
  push('· Thinking…', LOG_TONE.think);
  push(`✓ ${pick(TASKS)} · 已定位 ${4 + Math.floor(rand() * 9)} 个文件`, LOG_TONE.tool);
  push('');

  for (let round = 0; round < 2; round++) {
    const file = pick(FILES);
    push(`→ Read ${file}`, LOG_TONE.path);
    push(`  ${80 + Math.floor(rand() * 140)} 行 · 0.4s`, LOG_TONE.dim);
    push(`→ Edit ${pick(FILES)}`, LOG_TONE.path);
    push(`  + store.save(win.frame)`, LOG_TONE.add);
    push(`  + win.move(to: .mainDisplay)`, LOG_TONE.add);
    push(`  − win.move(to: .display)`, LOG_TONE.del);
    push(`✓ 已应用 ${2 + Math.floor(rand() * 6)} 处修改`, LOG_TONE.tool);
    push('');
  }

  push('→ Bash swift build -c release', LOG_TONE.path);
  push('  Compiling vibe-focus…', LOG_TONE.dim);
  push('✓ Build complete · 0 errors · 2.1s', LOG_TONE.tool);
  push('');
  push('→ Bash swift test --filter FocusTests', LOG_TONE.path);
  push('  ✓ 14 tests passed (0.8s)', LOG_TONE.tool);
  push('');
  push('· 正在更新 CHANGELOG.md…', LOG_TONE.think);
  push('→ Edit CHANGELOG.md', LOG_TONE.path);
  push(`  + ${pick(TASKS)} (#${120 + Math.floor(rand() * 40)})`, LOG_TONE.add);
  push('');
  push(`✓ 第 ${1 + Math.floor(rand() * 3)} 轮验证通过，继续下一步`, LOG_TONE.tool);
  push('· 等待权限确认…', LOG_TONE.dim);
  push('❯ 继续', LOG_TONE.prompt);
  push('');

  while (lines.length < 30) push('');
  return lines;
}

/** 日志画布：可见区域高 350px，整块画布 3 屏，配合 RepeatWrapping 无缝滚动。 */
const LOG_CANVAS = { w: 440, h: 1050, visible: 350, line: 30 };

function drawLogTexture(spec: TileSpec): HTMLCanvasElement {
  const { w: W, h: H, line: lineH } = LOG_CANVAS;
  const [canvas, ctx] = makeCanvas(W, H);
  ctx.fillStyle = '#17130f';
  ctx.fillRect(0, 0, W, H);

  const lines = buildLogLines(spec);
  ctx.textBaseline = 'middle';
  ctx.font = `17px ${MONO}`;
  lines.forEach((entry, i) => {
    if (!entry.text) return;
    ctx.fillStyle = entry.color;
    // 副屏窗口在 1440px 宽的首屏里只占 ~130px，17px 的字直接糊成一团。
    // 这里把过长的一行按字符量裁掉，保住「能看出是代码」的密度又不糊边。
    const maxChars = 46;
    const text = entry.text.length > maxChars ? `${entry.text.slice(0, maxChars - 1)}…` : entry.text;
    ctx.fillText(text, 16, i * lineH + lineH / 2 + 1);
  });
  return canvas;
}

/** 平铺窗口外壳：标题栏 + 状态栏；正文留给滚动日志。 */
function drawWindowChrome(spec: TileSpec): HTMLCanvasElement {
  const W = 480;
  const H = 416;
  const [canvas, ctx] = makeCanvas(W, H);

  // 阴影 + 窗口底板
  ctx.save();
  ctx.shadowColor = 'rgba(10, 7, 4, 0.55)';
  ctx.shadowBlur = 18;
  ctx.shadowOffsetY = 8;
  roundRect(ctx, 8, 6, W - 16, H - 12, 16);
  ctx.fillStyle = '#1c1814';
  ctx.fill();
  ctx.restore();

  roundRect(ctx, 8, 6, W - 16, H - 12, 16);
  ctx.save();
  ctx.clip();

  // 标题栏
  ctx.fillStyle = '#28221c';
  ctx.fillRect(8, 6, W - 16, 40);
  drawTrafficLights(ctx, 30, 26, 6);
  ctx.fillStyle = 'rgba(255, 246, 232, 0.7)';
  ctx.font = `600 15px ${SANS}`;
  ctx.textAlign = 'center';
  ctx.fillText(spec.title, W / 2, 31.5);
  ctx.textAlign = 'left';
  // 右侧的工作状态点（呼吸动画由场景里的独立小面片负责）
  ctx.fillStyle = 'rgba(255,246,232,0.34)';
  ctx.font = `500 13px ${SANS}`;
  ctx.textAlign = 'right';
  ctx.fillText('working', W - 34, 31);
  ctx.textAlign = 'left';

  // 正文底色
  ctx.fillStyle = '#17130f';
  ctx.fillRect(8, 46, W - 16, H - 96);

  // 底部状态栏
  ctx.fillStyle = '#221c17';
  ctx.fillRect(8, H - 50, W - 16, 38);
  ctx.fillStyle = 'rgba(255,246,232,0.42)';
  ctx.font = `500 12px ${SANS}`;
  ctx.fillText('Claude Code', 24, H - 27);
  ctx.fillStyle = 'rgba(255,246,232,0.3)';
  ctx.fillText('main', 116, H - 27);
  ctx.fillStyle = 'rgba(242,107,78,0.85)';
  ctx.font = `600 12px ${SANS}`;
  ctx.textAlign = 'right';
  ctx.fillText('⌃Q', W - 24, H - 27);
  ctx.textAlign = 'left';

  ctx.restore();
  return canvas;
}

/** 日志上下的渐隐遮罩，让循环滚动的接缝藏在暗部里。 */
function drawLogFadeTexture(): HTMLCanvasElement {
  const W = 8;
  const H = 256;
  const [canvas, ctx] = makeCanvas(W, H);
  const g = ctx.createLinearGradient(0, 0, 0, H);
  g.addColorStop(0, 'rgba(23,19,15,1)');
  g.addColorStop(0.12, 'rgba(23,19,15,0)');
  g.addColorStop(0.88, 'rgba(23,19,15,0)');
  g.addColorStop(1, 'rgba(23,19,15,1)');
  ctx.fillStyle = g;
  ctx.fillRect(0, 0, W, H);
  return canvas;
}

/** 外接显示器的桌面底图：壁纸 + 菜单栏 + 放在底部的 Dock。 */
function drawDesktopTexture(seed: number): HTMLCanvasElement {
  const W = 1200;
  const H = 700;
  const [canvas, ctx] = makeCanvas(W, H);

  // 壁纸走「二次元程序员」的暗紫夜色：深底 + 霓虹光斑 + 一点点星点，
  // 窗口里的深色终端叠上去才有层次，而不是一整片米黄墙纸。
  const grad = ctx.createLinearGradient(0, 0, W * 0.4, H);
  grad.addColorStop(0, seed % 2 ? '#241c33' : '#1e2130');
  grad.addColorStop(0.55, '#2b2340');
  grad.addColorStop(1, '#3a2a44');
  ctx.fillStyle = grad;
  ctx.fillRect(0, 0, W, H);

  // 两个巨大的柔光块（紫 / 珊瑚），像桌面氛围灯打出来的
  const glow = (x: number, y: number, rx: number, ry: number, color: string) => {
    const g = ctx.createRadialGradient(x, y, 4, x, y, Math.max(rx, ry));
    g.addColorStop(0, color);
    g.addColorStop(1, 'rgba(0,0,0,0)');
    ctx.save();
    ctx.translate(x, y);
    ctx.scale(1, ry / rx);
    ctx.translate(-x, -y);
    ctx.fillStyle = g;
    ctx.fillRect(x - rx, y - rx, rx * 2, rx * 2);
    ctx.restore();
  };
  glow(W * 0.18, H * 0.3, W * 0.42, H * 0.42, seed % 2 ? 'rgba(143,123,255,0.55)' : 'rgba(95,208,255,0.5)');
  glow(W * 0.82, H * 0.72, W * 0.4, H * 0.4, 'rgba(242,107,78,0.42)');

  // 星点：用可复现的伪随机，避免每块屏的壁纸乱闪
  const rand = mulberry32(seed * 7919 + 101);
  for (let i = 0; i < 90; i++) {
    const x = rand() * W;
    const y = rand() * H * 0.7;
    const r = 0.6 + rand() * 1.4;
    ctx.beginPath();
    ctx.arc(x, y, r, 0, Math.PI * 2);
    ctx.fillStyle = `rgba(255, 246, 232, ${0.12 + rand() * 0.3})`;
    ctx.fill();
  }

  // 窗口铺满时只露出顶部一条：暗色半透明菜单栏
  ctx.fillStyle = 'rgba(20, 16, 26, 0.55)';
  ctx.fillRect(0, 0, W, 26);
  ctx.fillStyle = 'rgba(255, 246, 232, 0.8)';
  ctx.beginPath();
  ctx.arc(22, 13, 5, 0, Math.PI * 2);
  ctx.fill();
  ctx.font = `600 12px ${SANS}`;
  ctx.fillText('Finder', 38, 18);
  const menus = ['文件', '编辑', '显示', '前往', '窗口'];
  let mx = 96;
  menus.forEach((m) => {
    ctx.fillStyle = 'rgba(255, 246, 232, 0.72)';
    ctx.fillText(m, mx, 18);
    mx += ctx.measureText(m).width + 20;
  });
  ctx.fillStyle = 'rgba(255, 246, 232, 0.62)';
  ctx.textAlign = 'right';
  ctx.fillText('周四 23:50', W - 22, 18);
  ctx.textAlign = 'left';

  // Dock：底部居中的圆角带，图标是小圆角块 + 一两点颜色
  const dockW = 380;
  const dockX = (W - dockW) / 2;
  ctx.fillStyle = 'rgba(255, 253, 248, 0.16)';
  roundRect(ctx, dockX, H - 56, dockW, 44, 14);
  ctx.fill();
  ctx.strokeStyle = 'rgba(255, 255, 255, 0.14)';
  ctx.lineWidth = 1;
  ctx.stroke();
  const dockIcons = ['#69c27a', '#7fb3ff', '#f2b64a', '#f26b4e', '#b48ae6', '#8fce7a', '#5fd0ff', '#d9c9ae'];
  dockIcons.forEach((color, i) => {
    const ix = dockX + 20 + i * 44;
    roundRect(ctx, ix, H - 50, 34, 32, 8);
    ctx.fillStyle = 'rgba(20, 16, 26, 0.55)';
    ctx.fill();
    ctx.fillStyle = color;
    roundRect(ctx, ix + 6, H - 44, 22, 20, 5);
    ctx.fill();
  });

  return canvas;
}

/**
 * MacBook 自己的屏幕：闲置态（启动完、上一轮历史铺满、还没开始敲字），
 * 等着窗口飞过来。这个进度同时是飞行窗口回放的起点——两边必须用同一个
 * 常量，否则窗口飞出去的瞬间终端内容会「跳一下」。
 */
const MAC_IDLE_PROGRESS = 0.22;

function drawMacScreenTexture(): HTMLCanvasElement {
  const W = 1400;
  const H = 844;
  const [canvas, ctx] = makeCanvas(W, H);
  paintSession(ctx, W, H, MAC_IDLE_PROGRESS, true);
  return canvas;
}


/* ------------------------------ Claude Code CLI ------------------------------ */

const CLI = {
  bg: '#12100e',
  panel: '#1b1714',
  text: '#d9c9ae',
  bright: '#f2e7d5',
  dim: '#8b7c6b',
  coral: '#f26b4e',
  green: '#8fce7a',
  amber: '#e8c9a2',
  red: '#e07a68',
};

/** 用户在终端里敲下的指令；MacBook 键盘高亮按它逐字推进。 */
const CLI_TYPED = 'fix focus restore & add test.';
/** 打字在进度轴上的起止点；输入框与键盘高亮共用这一组常量。 */
const TYPE_START = 0.30;
const TYPE_END = 0.63;

/**
 * 画面进度 → 键盘该亮什么。屏幕和键盘必须由同一个函数推导，
 * 否则手会「超前」或「滞后」于屏幕上正在落下的字。
 */
function onScreenTypedCount(p: number): number {
  return Math.floor(CLI_TYPED.length * clamp01((p - TYPE_START) / (TYPE_END - TYPE_START)));
}

const CLI_ANSWER =
  '先读窗口管理器，确认焦点切换和多屏坐标的路径；然后拆出 FocusController，把恢复逻辑补上，并在真实窗口上验证。';

/**
 * 画一块全屏的 Claude Code 会话 —— CLI 形态，不是桌面 App：
 * 终端窗口、等宽输出、●/↳ 工具调用、底部输入条与快捷键提示。
 * live=true 时按 progress 逐步回放：敲指令 → 流式回答 → 工具调用 → 构建/测试。
 */
function paintSession(ctx: C2D, W: number, H: number, progress: number, live: boolean) {
  const p = live ? clamp01(progress) : 1;
  const PAD = 46;
  const BAR = 58;
  const LH = 28;

  // 一块真正的窗口：外面留一圈空白当投影，圆角裁切，顶部标题栏 +
  // 底部快捷键行。之前是整块画满的矩形，贴到 3D 面上就是一块黑板。
  const R = 14;
  const INSET = 10;
  ctx.clearRect(0, 0, W, H);
  ctx.fillStyle = 'rgba(10, 8, 6, 0.42)';
  roundRect(ctx, INSET + 3, INSET + 8, W - INSET * 2, H - INSET * 2, R);
  ctx.fill();
  roundRect(ctx, INSET, INSET, W - INSET * 2, H - INSET * 2, R);
  ctx.save();
  ctx.clip();
  ctx.fillStyle = CLI.bg;
  ctx.fillRect(INSET, INSET, W - INSET * 2, H - INSET * 2);
  ctx.restore();

  // ---------------- 终端标题栏 ----------------
  ctx.save();
  roundRect(ctx, INSET, INSET, W - INSET * 2, H - INSET * 2, R);
  ctx.clip();
  ctx.fillStyle = CLI.panel;
  ctx.fillRect(INSET, INSET, W - INSET * 2, BAR);
  ctx.fillStyle = 'rgba(255,246,232,0.06)';
  ctx.fillRect(INSET, INSET + BAR - 1, W - INSET * 2, 1);
  ctx.restore();
  drawTrafficLights(ctx, INSET + 26, INSET + BAR / 2, 8);
  ctx.fillStyle = CLI.dim;
  ctx.font = `500 16px ${SANS}`;
  ctx.textAlign = 'center';
  ctx.fillText('vibe-focus — claude — 140×40', W / 2, INSET + BAR / 2 + 5);
  ctx.textAlign = 'right';
  ctx.font = `500 14px ${MONO}`;
  ctx.fillText('⌘1', W - INSET - 26, INSET + BAR / 2 + 5);
  ctx.textAlign = 'left';

  // ---------------- 内容视口（真终端式滚动） ----------------
  // 会话是一串「行」：先收集，再按固定行高排版。内容多到超出视口时整体
  // 上移，旧行从顶部滚出——落地时观众看到的永远是此刻正在跑的那几条，
  // 而不是被输入条盖住的半截。
  const LEFT = INSET + PAD;
  const ANSWER_INDENT = 24;
  const maxX = W - LEFT - 8;
  const contentTop = INSET + BAR;
  const inputTop = H - INSET - 124;
  const avail = inputTop - contentTop - 12;

  type Seg = [string, string, string?];
  type Row =
    | { kind: 'line'; parts: Seg[] }
    | { kind: 'gap'; n: number }
    | { kind: 'answer'; text: string };

  const rows: Row[] = [];
  const line = (parts: Seg[]) => rows.push({ kind: 'line', parts });
  const blank = (n = 1) => rows.push({ kind: 'gap', n });

  // ---------------- 启动 & 欢迎 ----------------
  line([['❯ ', CLI.coral, '700'], ['cd ~/github/vibe-focus', CLI.text]]);
  line([['❯ ', CLI.coral, '700'], ['claude', CLI.text]]);
  blank();
  line([['✻ ', CLI.coral, '700'], ['Welcome to Claude Code', CLI.amber, '600']]);
  line([['  cwd ~/github/vibe-focus · claude-opus-4.5 · /help for help', CLI.dim]]);
  blank();

  // ---------------- 上一轮会话（灰掉的历史，让终端一开始就是满的） ----------------
  const history: Seg[][] = [
    [['❯ ', CLI.dim, '700'], ['why does ctrl+q jump to the wrong screen?', CLI.dim]],
    [['● ', CLI.dim], ['Read', CLI.dim, '600'], ['(WindowManager.swift)', CLI.dim]],
    [['  ↳  ', CLI.dim], ['Read 118 lines', CLI.dim]],
    [['● ', CLI.dim], ['Grep', CLI.dim, '600'], ['(restoreOrigin)', CLI.dim]],
    [['  ↳  ', CLI.dim], ['Found 4 matches in 2 files', CLI.dim]],
    [['● ', CLI.dim], ['根因是恢复时按屏幕索引取坐标；多屏热插拔后索引会漂移。', CLI.dim]],
    [['  ↳  ', CLI.dim], ['建议改用持久化的 frame 快照。', CLI.dim]],
    [['✻ ', CLI.dim, '700'], ['Crunched for 6s · 1.1k tokens', CLI.dim]],
    [['❯ ', CLI.dim, '700'], ['ok, track that in a todo list', CLI.dim]],
    [['● ', CLI.dim], ['Updated TodoWrite', CLI.dim, '600'], ['(3 items)', CLI.dim]],
    [['  ↳  ', CLI.dim], ['[ ] add ctrl+q exact restore', CLI.dim]],
    [['     ', CLI.dim], ['[ ] cover multi-display hot-plug', CLI.dim]],
    [['     ', CLI.dim], ['[ ] verify 2×3 grid layout', CLI.dim]],
  ];
  history.forEach(line);
  blank();

  // ---------------- 用户指令回显 ----------------
  if (p >= TYPE_END) line([['❯ ', CLI.coral, '700'], [CLI_TYPED, CLI.bright]]);
  blank();

  // ---------------- 流式回答 ----------------
  let answerShown = 0;
  if (p >= 0.66) {
    answerShown = Math.floor(CLI_ANSWER.length * clamp01((p - 0.66) / 0.09));
    rows.push({ kind: 'answer', text: CLI_ANSWER.slice(0, answerShown) });
    blank();
  }

  const spinner = '⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏'[Math.floor(p * 40) % 10];

  // ---------------- 工具调用 ----------------
  if (p >= 0.79) {
    line([['● ', CLI.coral], ['Read', CLI.amber, '600'], ['(', CLI.dim], ['WindowManager.swift', CLI.text], [')', CLI.dim]]);
    line(p >= 0.825
      ? [['  ↳  ', CLI.dim], ['Read 118 lines', CLI.green]]
      : [['  ↳  ', CLI.dim], [`${spinner} Reading…`, CLI.dim]]);
    blank();
  }

  if (p >= 0.835) {
    line([['● ', CLI.coral], ['Update', CLI.amber, '600'], ['(', CLI.dim], ['FocusController.swift', CLI.text], [')', CLI.dim]]);
    line(p >= 0.885
      ? [['  ↳  ', CLI.dim], ['Updated with 3 additions and 1 removal', CLI.green]]
      : [['  ↳  ', CLI.dim], [`${spinner} Applying…`, CLI.dim]]);
    const diff: Array<[string, string]> = [
      ['     +   store.save(win.frame)', CLI.green],
      ['     +   win.move(to: .mainDisplay)', CLI.green],
      ['     -   win.move(to: .display)', CLI.red],
    ];
    const diffRows = Math.ceil(clamp01((p - 0.855) / 0.05) * diff.length);
    diff.slice(0, diffRows).forEach(([text, color]) => line([[text, color]]));
    blank();
  }

  if (p >= 0.9) {
    line([['● ', CLI.coral], ['Bash', CLI.amber, '600'], ['(', CLI.dim], ['swift build -c release', CLI.text], [')', CLI.dim]]);
    line(p >= 0.935
      ? [['  ↳  ', CLI.dim], ['Build complete · 0 errors · 2.1s', CLI.green]]
      : [['  ↳  ', CLI.dim], [`${spinner} Compiling…`, CLI.dim]]);
    blank();
  }

  if (p >= 0.945) {
    line([['● ', CLI.coral], ['Bash', CLI.amber, '600'], ['(', CLI.dim], ['swift test --filter FocusTests', CLI.text], [')', CLI.dim]]);
    line(p >= 0.985
      ? [['  ↳  ', CLI.dim], ['14 tests passed (0.8s)', CLI.green]]
      : [['  ↳  ', CLI.dim], [`${spinner} Running tests…`, CLI.dim]]);
    blank();
  }

  if (p >= 0.995) {
    line([['✔ ', CLI.green, '700'], ['焦点恢复逻辑已重构 · 14 tests passed', CLI.green]]);
  }

  // ---------------- 排版：算总高 → 视口内滚动 ----------------
  const answerFirstX = LEFT + (() => {
    ctx.font = `600 18px ${MONO}`;
    return ctx.measureText('● ').width;
  })();

  // 返回答案行折行后的总行数（按字符累计宽度，CJK 与拉丁混排也准确）
  const answerLineCount = (text: string): number => {
    ctx.font = `500 18px ${MONO}`;
    let lines = 0;
    let x = answerFirstX;
    for (const ch of text) {
      const cw = ctx.measureText(ch).width;
      if (x + cw > maxX) {
        lines++;
        x = LEFT + ANSWER_INDENT;
      }
      x += cw;
    }
    return Math.max(1, lines + 1);
  };

  let totalH = 0;
  for (const row of rows) {
    if (row.kind === 'gap') totalH += LH * row.n;
    else if (row.kind === 'line') totalH += LH;
    else totalH += LH * answerLineCount(row.text);
  }
  const scroll = Math.max(0, totalH - avail);

  // 视口裁切 + 顶部渐隐，滚出的行不会在标题栏下留下硬边
  ctx.save();
  ctx.beginPath();
  ctx.rect(INSET, contentTop, W - INSET * 2, avail + 10);
  ctx.clip();

  let y = contentTop + 22 - scroll;

  for (const row of rows) {
    if (row.kind === 'gap') {
      y += LH * row.n;
      continue;
    }
    if (row.kind === 'line') {
      ctx.font = `500 18px ${MONO}`;
      let x = LEFT;
      for (const [text, color, weight = '500'] of row.parts) {
        ctx.font = `${weight} 18px ${MONO}`;
        ctx.fillStyle = color;
        ctx.fillText(text, x, y + 18);
        x += ctx.measureText(text).width;
      }
      y += LH;
      continue;
    }
    // 答案：● 前缀 + 逐字折行，行尾带一个闪烁的光标
    ctx.font = `600 18px ${MONO}`;
    ctx.fillStyle = CLI.coral;
    ctx.fillText('● ', LEFT, y + 18);
    let x = answerFirstX;
    for (const ch of row.text) {
      ctx.font = `500 18px ${MONO}`;
      const cw = ctx.measureText(ch).width;
      if (x + cw > maxX) {
        y += LH;
        x = LEFT + ANSWER_INDENT;
      }
      ctx.fillStyle = CLI.text;
      ctx.fillText(ch, x, y + 18);
      x += cw;
    }
    if (answerShown < CLI_ANSWER.length) {
      ctx.fillStyle = CLI.coral;
      ctx.fillRect(x + 1, y + 4, 9, 18);
    }
    y += LH;
  }
  ctx.restore();

  // 顶部渐隐
  const fade = ctx.createLinearGradient(0, contentTop, 0, contentTop + 26);
  fade.addColorStop(0, 'rgba(18,16,14,0.95)');
  fade.addColorStop(1, 'rgba(18,16,14,0)');
  ctx.fillStyle = fade;
  ctx.fillRect(INSET, contentTop, W - INSET * 2, 26);

  // 右侧滚动条：长度按总内容 / 视口比例
  const barH = Math.max(40, (avail / Math.max(totalH, avail)) * avail);
  const barTop = contentTop + 10 + (scroll > 0 ? ((totalH - avail) / totalH) * (avail - barH) : 0);
  ctx.fillStyle = 'rgba(255, 246, 232, 0.10)';
  ctx.fillRect(W - INSET - 9, contentTop + 10, 3, avail - 20);
  ctx.fillStyle = 'rgba(255, 246, 232, 0.26)';
  ctx.fillRect(W - INSET - 9, barTop, 3, barH);

  // ---------------- 底部输入条 ----------------
  const inputY = H - INSET - 102;
  ctx.fillStyle = 'rgba(255,246,232,0.08)';
  ctx.fillRect(LEFT, inputY - 16, W - LEFT * 2, 1);

  roundRect(ctx, LEFT - 10, inputY, W - LEFT * 2 + 20, 52, 12);
  ctx.fillStyle = 'rgba(255,246,232,0.035)';
  ctx.fill();
  ctx.strokeStyle = 'rgba(242,107,78,0.3)';
  ctx.lineWidth = 1.5;
  ctx.stroke();

  // 输入框只在「还没提交」的阶段出现：submitted = 打完 Enter 之后。
  // 提交后 Claude Code 会直接打印回答、输入框变成新的空提示——这里同理，
  // 否则最后一行输出会压在这条旧指令上，像两张字叠在一起。
  const submitted = p >= TYPE_END;
  ctx.font = `600 17px ${MONO}`;
  ctx.fillStyle = submitted ? CLI.dim : CLI.coral;
  ctx.fillText('❯', LEFT + 8, inputY + 33);

  // 与 keyboardKeys 用同一组打字参数：每 charStep 推进一个字，键位高亮
  // 和输入框里刚落下的字永远一一对应。
  const typedN = onScreenTypedCount(p);
  const typed = CLI_TYPED.slice(0, typedN);
  ctx.font = `500 17px ${MONO}`;
  if (submitted) {
    ctx.fillStyle = CLI.dim;
    ctx.fillText('Try "explain this codebase"', LEFT + 32, inputY + 33);
  } else if (typed) {
    ctx.fillStyle = CLI.bright;
    ctx.fillText(typed, LEFT + 32, inputY + 33);
  } else {
    ctx.fillStyle = CLI.dim;
    ctx.fillText('Try "explain this codebase"', LEFT + 32, inputY + 33);
  }
  if (!submitted) {
    const cursorX = LEFT + 32 + (typed ? ctx.measureText(typed).width : 0);
    const blink = !live || Math.floor(p * 30) % 2 === 0;
    if (blink) {
      ctx.fillStyle = CLI.coral;
      ctx.fillRect(cursorX + 2, inputY + 16, 9, 20);
    }
  }

  ctx.textAlign = 'right';
  ctx.font = `500 15px ${MONO}`;
  if (p < 0.62) {
    ctx.fillStyle = CLI.dim;
    ctx.fillText('● ready · ~/github/vibe-focus', W - LEFT - 12, inputY + 33);
  } else if (p < 0.99) {
    ctx.fillStyle = CLI.amber;
    ctx.fillText(
      `✻ Thinking… (${Math.max(2, Math.floor(p * 36))}s · ↑ ${(0.4 + p * 2.4).toFixed(1)}k tokens)`,
      W - LEFT - 12,
      inputY + 33,
    );
  } else {
    ctx.fillStyle = CLI.green;
    ctx.fillText('✔ done · 1m 12s · ↑ 2.8k tokens', W - LEFT - 12, inputY + 33);
  }
  ctx.textAlign = 'left';

  // ---------------- 底部快捷键行 ----------------
  // 打字完成后不再显示输入条里那条旧指令，改为空提示 + 快捷键：
  // 让观众读完最后一行输出，而不是盯着一个已经提交过的命令。
  ctx.fillStyle = CLI.dim;
  ctx.font = `500 13px ${MONO}`;
  ctx.fillText(
    p >= 0.99 ? '⏵⏵ auto-accept edits on · ⌃Q 回到副屏' : '⏵⏵ auto-accept edits on (shift+tab to cycle)',
    LEFT,
    H - INSET - 18,
  );
  ctx.textAlign = 'right';
  ctx.fillText('? for shortcuts', W - LEFT - 8, H - INSET - 18);
  ctx.textAlign = 'left';

  // 最后补一圈高光描边：飞出去时窗口边缘才有「玻璃」的硬边
  roundRect(ctx, INSET, INSET, W - INSET * 2, H - INSET * 2, R);
  ctx.strokeStyle = 'rgba(255, 246, 232, 0.14)';
  ctx.lineWidth = 1.5;
  ctx.stroke();
}

/** 显示器下巴上的品牌铭牌。 */
function drawBrandTexture(): HTMLCanvasElement {
  const W = 512;
  const H = 128;
  const [canvas, ctx] = makeCanvas(W, H);
  ctx.clearRect(0, 0, W, H);

  ctx.fillStyle = CORAL;
  ctx.beginPath();
  ctx.moveTo(W / 2 - 118, H / 2 - 15);
  ctx.lineTo(W / 2 - 100, H / 2);
  ctx.lineTo(W / 2 - 118, H / 2 + 15);
  ctx.lineTo(W / 2 - 100, H / 2 + 15);
  ctx.closePath();
  ctx.fill();

  ctx.fillStyle = 'rgba(248, 240, 226, 0.92)';
  ctx.font = `700 44px ${SANS}`;
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.letterSpacing = '10px';
  ctx.fillText('VIBE', W / 2 + 4, H / 2 + 2);
  ctx.letterSpacing = '0px';

  ctx.fillStyle = 'rgba(248, 240, 226, 0.42)';
  ctx.font = `500 15px ${SANS}`;
  ctx.fillText('STUDIO DISPLAY', W / 2 + 4, H / 2 + 34);
  return canvas;
}

/** MacBook 键盘与触控板：功能键行、单键字符、扬声器开孔、触控板。 */
function drawKeyboardTexture(pressed: Set<string> = new Set()): HTMLCanvasElement {
  const W = 1200;
  const H = 780;
  const [canvas, ctx] = makeCanvas(W, H);

  const deck = ctx.createLinearGradient(0, 0, 0, H);
  deck.addColorStop(0, '#d3cfc8');
  deck.addColorStop(1, '#c6c2ba');
  ctx.fillStyle = deck;
  ctx.fillRect(0, 0, W, H);

  // 两侧扬声器开孔
  const grille = (x: number) => {
    for (let r = 0; r < 12; r++) {
      for (let c = 0; c < 5; c++) {
        ctx.beginPath();
        ctx.arc(x + c * 11, 120 + r * 11, 2.1, 0, Math.PI * 2);
        ctx.fillStyle = 'rgba(80,74,66,0.34)';
        ctx.fill();
      }
    }
  };
  grille(58);
  grille(W - 116);

  const keyFill = (pressedKey: boolean) => (pressedKey ? '#ff7a52' : '#2e2b28');
  const drawKey = (x: number, y: number, w: number, h: number, label: string, key?: string, small = false) => {
    const down = key ? pressed.has(key) : false;
    if (down) {
      // 按下：整键发暖光，在缩略的 3D 场景里也一眼可见
      ctx.save();
      ctx.shadowColor = 'rgba(255, 122, 82, 0.85)';
      ctx.shadowBlur = 14;
      roundRect(ctx, x, y, w, h, 6);
      ctx.fillStyle = keyFill(true);
      ctx.fill();
      ctx.restore();
    }
    roundRect(ctx, x, y + (down ? 1.5 : 0), w, h, 6);
    ctx.fillStyle = keyFill(down);
    ctx.fill();
    if (!down) {
      ctx.fillStyle = 'rgba(255,255,255,0.09)';
      roundRect(ctx, x + 2.5, y + 2, w - 5, 8, 4);
      ctx.fill();
    }
    ctx.fillStyle = down ? '#fff8ee' : 'rgba(255,255,255,0.72)';
    ctx.font = `${small ? 500 : 600} ${small ? 11 : 14}px ${SANS}`;
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.fillText(label, x + w / 2, y + h / 2 + 1);
    ctx.textAlign = 'left';
    ctx.textBaseline = 'alphabetic';
  };

  const unit = 68;
  const gap = 6;
  const startX = (W - (14 * unit + 10 * gap)) / 2;

  // 功能键行（与主键区同宽）
  const fnY = 44;
  const fnH = 34;
  const fnTotalW = 14 * unit + 10 * gap;
  const fnW = (fnTotalW - gap * 13) / 14;
  const fnLabels = ['esc', 'F1', 'F2', 'F3', 'F4', 'F5', 'F6', 'F7', 'F8', 'F9', 'F10', 'F11', 'F12', '⏻'];
  fnLabels.forEach((label, i) => {
    drawKey(startX + i * (fnW + gap), fnY, fnW, fnH, label, label === 'esc' ? 'Escape' : label, true);
  });

  // 主键区（按 ANSI 布局近似，每个键都有可高亮的 key 名）
  const rows: Array<Array<[string, number, string?]>> = [
    [
      ['~', 1, '`'], ['1', 1, '1'], ['2', 1, '2'], ['3', 1, '3'], ['4', 1, '4'], ['5', 1, '5'],
      ['6', 1, '6'], ['7', 1, '7'], ['8', 1, '8'], ['9', 1, '9'], ['0', 1, '0'], ['-', 1, '-'],
      ['=', 1, '='], ['delete', 1.55, 'Backspace'],
    ],
    [
      ['tab', 1.55, 'Tab'], ['Q', 1, 'q'], ['W', 1, 'w'], ['E', 1, 'e'], ['R', 1, 'r'], ['T', 1, 't'],
      ['Y', 1, 'y'], ['U', 1, 'u'], ['I', 1, 'i'], ['O', 1, 'o'], ['P', 1, 'p'], ['[', 1, '['],
      [']', 1, ']'], ['\\', 1.05, '\\'],
    ],
    [
      ['caps', 1.8, 'CapsLock'], ['A', 1, 'a'], ['S', 1, 's'], ['D', 1, 'd'], ['F', 1, 'f'], ['G', 1, 'g'],
      ['H', 1, 'h'], ['J', 1, 'j'], ['K', 1, 'k'], ['L', 1, 'l'], [';', 1, ';'], ["'", 1, "'"],
      ['return', 1.8, 'Enter'],
    ],
    [
      ['shift', 2.35, 'Shift'], ['Z', 1, 'z'], ['X', 1, 'x'], ['C', 1, 'c'], ['V', 1, 'v'], ['B', 1, 'b'],
      ['N', 1, 'n'], ['M', 1, 'm'], [',', 1, ','], ['.', 1, '.'], ['/', 1, '/'], ['shift', 2.35, 'ShiftRight'],
    ],
    [
      ['fn', 1], ['control', 1, 'Control'], ['option', 1, 'Alt'], ['command', 1.3, 'Meta'],
      ['', 5.15, ' '], ['command', 1.3, 'MetaRight'], ['option', 1, 'AltRight'],
      ['◀', 0.9, 'ArrowLeft'], ['▲', 0.9, 'ArrowUp'], ['▼', 0.9, 'ArrowDown'], ['▶', 0.9, 'ArrowRight'],
    ],
  ];
  let y = 112;
  rows.forEach((row) => {
    let x = startX;
    row.forEach(([label, span, key]) => {
      const w = span * unit + (span - 1) * gap;
      drawKey(x, y, w, 52, label, key);
      x += w + gap;
    });
    y += 62;
  });

  // 触控板
  ctx.save();
  ctx.shadowColor = 'rgba(90, 82, 70, 0.28)';
  ctx.shadowBlur = 12;
  ctx.shadowOffsetY = 3;
  roundRect(ctx, W / 2 - 214, H - 214, 428, 168, 16);
  ctx.fillStyle = '#d8d4cd';
  ctx.fill();
  ctx.restore();
  roundRect(ctx, W / 2 - 214, H - 214, 428, 168, 16);
  const pad = ctx.createLinearGradient(0, H - 214, 0, H - 46);
  pad.addColorStop(0, 'rgba(255,255,255,0.28)');
  pad.addColorStop(1, 'rgba(255,255,255,0)');
  ctx.fillStyle = pad;
  ctx.fill();
  ctx.strokeStyle = 'rgba(120, 112, 100, 0.38)';
  ctx.lineWidth = 2;
  ctx.stroke();

  return canvas;
}

/** ⌃Q 键帽提示。 */
function drawKeycapTexture(): HTMLCanvasElement {
  const W = 360;
  const H = 260;
  const [canvas, ctx] = makeCanvas(W, H);

  ctx.save();
  ctx.shadowColor = 'rgba(80, 40, 20, 0.35)';
  ctx.shadowBlur = 24;
  ctx.shadowOffsetY = 12;
  roundRect(ctx, 34, 52, W - 68, H - 104, 38);
  ctx.fillStyle = '#f3e6d2';
  ctx.fill();
  ctx.restore();

  roundRect(ctx, 34, 52, W - 68, H - 104, 38);
  const grad = ctx.createLinearGradient(0, 52, 0, H - 52);
  grad.addColorStop(0, '#fffdf8');
  grad.addColorStop(1, '#eadcc4');
  ctx.fillStyle = grad;
  ctx.fill();
  ctx.strokeStyle = 'rgba(120, 92, 64, 0.28)';
  ctx.lineWidth = 3;
  ctx.stroke();

  ctx.fillStyle = INK;
  ctx.font = `700 74px ${SANS}`;
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.fillText('⌃Q', W / 2, H / 2 - 2);

  ctx.fillStyle = 'rgba(58,46,37,0.42)';
  ctx.font = `600 20px ${SANS}`;
  ctx.fillText('恢复原位', W / 2, H / 2 + 58);

  return canvas;
}

/** macOS 指针，用来演示「从副屏里点选一个窗口」。 */
function drawCursorTexture(): HTMLCanvasElement {
  const W = 96;
  const H = 128;
  const [canvas, ctx] = makeCanvas(W, H);
  ctx.clearRect(0, 0, W, H);

  ctx.save();
  ctx.shadowColor = 'rgba(20, 12, 6, 0.5)';
  ctx.shadowBlur = 8;
  ctx.shadowOffsetY = 4;
  ctx.beginPath();
  ctx.moveTo(30, 10);
  ctx.lineTo(72, 62);
  ctx.lineTo(50, 64);
  ctx.lineTo(62, 92);
  ctx.lineTo(48, 99);
  ctx.lineTo(36, 71);
  ctx.lineTo(20, 84);
  ctx.closePath();
  ctx.fillStyle = '#fffdf8';
  ctx.fill();
  ctx.restore();

  ctx.beginPath();
  ctx.moveTo(30, 10);
  ctx.lineTo(72, 62);
  ctx.lineTo(50, 64);
  ctx.lineTo(62, 92);
  ctx.lineTo(48, 99);
  ctx.lineTo(36, 71);
  ctx.lineTo(20, 84);
  ctx.closePath();
  ctx.strokeStyle = 'rgba(40, 28, 18, 0.9)';
  ctx.lineWidth = 4;
  ctx.stroke();
  return canvas;
}

/** 选中窗口的高亮描边。 */
function drawHighlightTexture(): HTMLCanvasElement {
  const W = 420;
  const H = 338;
  const [canvas, ctx] = makeCanvas(W, H);

  ctx.save();
  ctx.shadowColor = 'rgba(242, 107, 78, 0.95)';
  ctx.shadowBlur = 34;
  roundRect(ctx, 12, 12, W - 24, H - 24, 20);
  ctx.strokeStyle = 'rgba(255, 138, 96, 1)';
  ctx.lineWidth = 9;
  ctx.stroke();
  ctx.restore();

  roundRect(ctx, 12, 12, W - 24, H - 24, 20);
  ctx.strokeStyle = 'rgba(255, 220, 190, 0.85)';
  ctx.lineWidth = 2.5;
  ctx.stroke();
  return canvas;
}

/** 毛毡桌垫的织物纹理。 */
function drawFeltTexture(): HTMLCanvasElement {
  const W = 512;
  const H = 512;
  const [canvas, ctx] = makeCanvas(W, H);
  ctx.fillStyle = '#a9967e';
  ctx.fillRect(0, 0, W, H);
  for (let i = 0; i < 5200; i++) {
    const x = (i * 137) % W;
    const y = (i * 91) % H;
    ctx.fillStyle = i % 4 === 0 ? 'rgba(255,250,240,0.05)' : 'rgba(70,56,40,0.06)';
    ctx.fillRect(x, y, 2, 1);
  }
  return canvas;
}

/** 马克杯杯身的竖向釉面渐变。 */
function drawMugTexture(): HTMLCanvasElement {
  const W = 512;
  const H = 256;
  const [canvas, ctx] = makeCanvas(W, H);
  const g = ctx.createLinearGradient(0, 0, W, 0);
  g.addColorStop(0, '#f3ece0');
  g.addColorStop(0.25, '#fffdf8');
  g.addColorStop(0.55, '#efe6d6');
  g.addColorStop(0.8, '#fbf6ec');
  g.addColorStop(1, '#eee4d3');
  ctx.fillStyle = g;
  ctx.fillRect(0, 0, W, H);

  // 杯口一圈暖色内壁
  ctx.fillStyle = 'rgba(120, 88, 60, 0.14)';
  ctx.fillRect(0, 0, W, 18);
  // 杯身底部的细微投影
  ctx.fillStyle = 'rgba(120, 88, 60, 0.1)';
  ctx.fillRect(0, H - 22, W, 22);
  return canvas;
}

/** 便签本：白纸上印几行铅笔字，旁边是珊瑚色书脊。 */
function drawNotebookTexture(): HTMLCanvasElement {
  const W = 512;
  const H = 384;
  const [canvas, ctx] = makeCanvas(W, H);
  ctx.fillStyle = '#fbf7ee';
  ctx.fillRect(0, 0, W, H);

  // 纸纹
  for (let i = 0; i < 420; i++) {
    ctx.fillStyle = i % 3 ? 'rgba(120,100,70,0.025)' : 'rgba(255,255,255,0.05)';
    ctx.fillRect((i * 73) % W, (i * 41) % H, 2, 1);
  }
  // 顶部装订条
  ctx.fillStyle = '#e8644c';
  ctx.fillRect(0, 0, W, 54);
  for (let i = 0; i < 9; i++) {
    ctx.beginPath();
    ctx.arc(46 + i * 52, 27, 6, 0, Math.PI * 2);
    ctx.fillStyle = 'rgba(255,246,232,0.75)';
    ctx.fill();
  }
  // 手写字迹
  const lines: Array<[number, number, string]> = [
    [0.36, 0.6, 'todo:'],
    [0.36, 0.38, '- focus restore'],
    [0.36, 0.16, '- ctrl+q exact'],
    [0.36, -0.06, '- ship v0.1.5'],
  ];
  ctx.strokeStyle = 'rgba(58,46,37,0.42)';
  ctx.lineWidth = 2.2;
  lines.forEach(([x, yScale, text]) => {
    ctx.font = `500 26px ${MONO}`;
    ctx.fillStyle = 'rgba(58,46,37,0.62)';
    ctx.fillText(text, W * x, H * (0.42 + yScale * 0.22) + 40);
  });
  return canvas;
}

/** 贴在笔记本上的一张小便签：淡黄纸 + 一行手写待办 + 翘起的边。 */
function drawMiniNoteTexture(): HTMLCanvasElement {
  const W = 256;
  const H = 256;
  const [canvas, ctx] = makeCanvas(W, H);
  ctx.clearRect(0, 0, W, H);

  ctx.save();
  ctx.shadowColor = 'rgba(60, 44, 26, 0.3)';
  ctx.shadowBlur = 8;
  ctx.shadowOffsetY = 3;
  // 微微翘起的右下角
  ctx.beginPath();
  ctx.moveTo(16, 20);
  ctx.lineTo(234, 14);
  ctx.lineTo(240, 206);
  ctx.lineTo(190, 238);
  ctx.lineTo(14, 242);
  ctx.closePath();
  ctx.fillStyle = '#fff0a8';
  ctx.fill();
  ctx.restore();

  // 翘角阴影
  ctx.beginPath();
  ctx.moveTo(190, 238);
  ctx.lineTo(240, 206);
  ctx.lineTo(196, 202);
  ctx.closePath();
  ctx.fillStyle = 'rgba(150, 118, 52, 0.3)';
  ctx.fill();

  ctx.fillStyle = 'rgba(50, 38, 28, 0.9)';
  ctx.font = `700 52px ${SANS}`;
  ctx.fillText('ctrl+q', 34, 100);
  ctx.fillText('= 回家', 34, 160);
  ctx.fillStyle = 'rgba(50, 38, 28, 0.6)';
  ctx.font = `600 30px ${MONO}`;
  ctx.fillText('- today', 34, 214);
  return canvas;
}

/**
 * 霓虹灯牌：深色板 + 发光的「FOCUS」手写体和一圈灯管。
 * 用加色混合的发光字，比一块纯色方块更像真的亚克力灯牌。
 */
function drawNeonTexture(): HTMLCanvasElement {
  const W = 512;
  const H = 200;
  const [canvas, ctx] = makeCanvas(W, H);
  ctx.clearRect(0, 0, W, H);

  // 亚克力背板
  roundRect(ctx, 6, 6, W - 12, H - 12, 30);
  ctx.fillStyle = 'rgba(24, 18, 32, 0.92)';
  ctx.fill();
  ctx.strokeStyle = 'rgba(255, 255, 255, 0.08)';
  ctx.lineWidth = 2;
  ctx.stroke();

  // 灯管圆环
  ctx.save();
  ctx.shadowColor = 'rgba(255, 122, 200, 0.95)';
  ctx.shadowBlur = 26;
  roundRect(ctx, 20, 20, W - 40, H - 40, 22);
  ctx.strokeStyle = 'rgba(255, 150, 214, 0.95)';
  ctx.lineWidth = 5;
  ctx.stroke();
  ctx.restore();

  // 发光手写体
  ctx.save();
  ctx.shadowColor = 'rgba(95, 208, 255, 0.95)';
  ctx.shadowBlur = 30;
  ctx.fillStyle = '#eaf7ff';
  ctx.font = `700 74px ${SANS}`;
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.fillText('FOCUS', W / 2, H / 2 - 6);
  ctx.restore();

  ctx.fillStyle = 'rgba(255, 200, 235, 0.85)';
  ctx.font = `600 20px ${SANS}`;
  ctx.textAlign = 'center';
  ctx.fillText('keep your eyes here', W / 2, H / 2 + 52);
  return canvas;
}

/** 一张「V」品牌贴纸：白底圆角 + 珊瑚红斜线 + 一点磨损边。 */
function drawStickerTexture(): HTMLCanvasElement {
  const W = 256;
  const H = 256;
  const [canvas, ctx] = makeCanvas(W, H);
  ctx.clearRect(0, 0, W, H);

  ctx.save();
  ctx.shadowColor = 'rgba(40, 30, 20, 0.28)';
  ctx.shadowBlur = 10;
  ctx.shadowOffsetY = 4;
  roundRect(ctx, 18, 18, W - 36, H - 36, 26);
  ctx.fillStyle = '#fffaf0';
  ctx.fill();
  ctx.restore();

  // 珊瑚色的对角块
  ctx.save();
  roundRect(ctx, 18, 18, W - 36, H - 36, 26);
  ctx.clip();
  ctx.fillStyle = '#e64a33';
  ctx.beginPath();
  ctx.moveTo(W, 18);
  ctx.lineTo(W, H * 0.62);
  ctx.lineTo(W * 0.34, H);
  ctx.lineTo(18, H);
  ctx.closePath();
  ctx.fill();
  ctx.restore();

  ctx.fillStyle = '#3a2e25';
  ctx.font = `800 96px ${SANS}`;
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.fillText('V', W / 2 - 14, H / 2 - 10);

  ctx.fillStyle = 'rgba(255, 250, 240, 0.88)';
  ctx.font = `700 22px ${SANS}`;
  ctx.fillText('VIBE', W / 2 + 42, H / 2 + 44);
  return canvas;
}

/** 马克杯上升的蒸汽：一团柔和的暖白雾。 */
function drawSteamTexture(): HTMLCanvasElement {
  const W = 128;
  const H = 256;
  const [canvas, ctx] = makeCanvas(W, H);
  const g = ctx.createRadialGradient(W / 2, H * 0.75, 4, W / 2, H * 0.45, W * 0.6);
  g.addColorStop(0, 'rgba(120, 104, 86, 0.55)');
  g.addColorStop(0.45, 'rgba(120, 104, 86, 0.2)');
  g.addColorStop(1, 'rgba(120, 104, 86, 0)');
  ctx.fillStyle = g;
  ctx.fillRect(0, 0, W, H);
  return canvas;
}

/** RGB 氛围灯的柔光渐变（横向流动）。 */
function drawRgbTexture(): HTMLCanvasElement {
  const W = 512;
  const H = 128;
  const [canvas, ctx] = makeCanvas(W, H);
  const g = ctx.createLinearGradient(0, 0, W, 0);
  g.addColorStop(0, 'rgba(143,123,255,0)');
  g.addColorStop(0.22, 'rgba(143,123,255,0.65)');
  g.addColorStop(0.5, 'rgba(95,208,255,0.85)');
  g.addColorStop(0.78, 'rgba(242,107,78,0.6)');
  g.addColorStop(1, 'rgba(242,107,78,0)');
  ctx.fillStyle = g;
  ctx.fillRect(0, 0, W, H);
  // 纵向柔化：中间亮、上下淡出
  const fade = ctx.createLinearGradient(0, 0, 0, H);
  fade.addColorStop(0, 'rgba(0,0,0,1)');
  fade.addColorStop(0.5, 'rgba(0,0,0,0)');
  fade.addColorStop(1, 'rgba(0,0,0,1)');
  ctx.globalCompositeOperation = 'destination-out';
  ctx.fillStyle = fade;
  ctx.fillRect(0, 0, W, H);
  return canvas;
}

/** 屏幕投在桌面上的柔光。 */
function drawScreenGlowTexture(): HTMLCanvasElement {
  const W = 256;
  const H = 256;
  const [canvas, ctx] = makeCanvas(W, H);
  const g = ctx.createRadialGradient(W / 2, H / 2, 8, W / 2, H / 2, W / 2);
  g.addColorStop(0, 'rgba(255, 236, 208, 0.5)');
  g.addColorStop(0.45, 'rgba(255, 226, 190, 0.2)');
  g.addColorStop(1, 'rgba(255, 220, 180, 0)');
  ctx.fillStyle = g;
  ctx.fillRect(0, 0, W, H);
  return canvas;
}

/** 屏幕玻璃上的一道斜向反光。 */
function drawScreenSheenTexture(): HTMLCanvasElement {
  const W = 512;
  const H = 512;
  const [canvas, ctx] = makeCanvas(W, H);
  const g = ctx.createLinearGradient(0, 0, W, H);
  g.addColorStop(0, 'rgba(255,255,255,0)');
  g.addColorStop(0.42, 'rgba(255,255,255,0.055)');
  g.addColorStop(0.5, 'rgba(255,255,255,0.09)');
  g.addColorStop(0.58, 'rgba(255,255,255,0.035)');
  g.addColorStop(1, 'rgba(255,255,255,0)');
  ctx.fillStyle = g;
  ctx.fillRect(0, 0, W, H);
  return canvas;
}

/** 柔和的椭圆接触阴影。 */
function drawShadowTexture(): HTMLCanvasElement {
  const W = 1024;
  const H = 512;
  const [canvas, ctx] = makeCanvas(W, H);
  const g = ctx.createRadialGradient(W / 2, H / 2, 40, W / 2, H / 2, W / 2);
  g.addColorStop(0, 'rgba(76, 48, 24, 0.4)');
  g.addColorStop(0.55, 'rgba(76, 48, 24, 0.16)');
  g.addColorStop(1, 'rgba(76, 48, 24, 0)');
  ctx.fillStyle = g;
  ctx.fillRect(0, 0, W, H);
  return canvas;
}

/** 桌面木纹。 */
function drawDeskTexture(): HTMLCanvasElement {
  const W = 1024;
  const H = 512;
  const [canvas, ctx] = makeCanvas(W, H);
  const g = ctx.createLinearGradient(0, 0, W, H);
  g.addColorStop(0, '#eeddbf');
  g.addColorStop(0.5, '#e6d0ad');
  g.addColorStop(1, '#dcc39c');
  ctx.fillStyle = g;
  ctx.fillRect(0, 0, W, H);

  for (let i = 0; i < 26; i++) {
    ctx.beginPath();
    const y = (i / 26) * H + Math.sin(i * 2.1) * 8;
    ctx.moveTo(-20, y);
    for (let x = 0; x <= W + 20; x += 40) {
      ctx.lineTo(x, y + Math.sin(x / 90 + i) * 6);
    }
    ctx.strokeStyle = i % 3 === 0 ? 'rgba(150, 112, 70, 0.1)' : 'rgba(160, 124, 82, 0.05)';
    ctx.lineWidth = 1 + (i % 4) * 0.6;
    ctx.stroke();
  }
  return canvas;
}

/* ---------------------------------- 场景搭建 ---------------------------------- */

interface Pose {
  pos: THREE.Vector3;
  quat: THREE.Quaternion;
  scale: THREE.Vector3;
}

function readPose(object: THREE.Object3D): Pose {
  object.updateWorldMatrix(true, false);
  const pos = new THREE.Vector3();
  const quat = new THREE.Quaternion();
  const scale = new THREE.Vector3();
  object.getWorldPosition(pos);
  object.getWorldQuaternion(quat);
  object.getWorldScale(scale);
  return { pos, quat, scale };
}

const easeInOutCubic = (p: number) => (p < 0.5 ? 4 * p * p * p : 1 - Math.pow(-2 * p + 2, 3) / 2);
const easeOutCubic = (p: number) => 1 - Math.pow(1 - p, 3);
const clamp01 = (v: number) => Math.min(1, Math.max(0, v));
const lerp = (a: number, b: number, p: number) => a + (b - a) * p;

/* 布局常量 */
const MONITOR = {
  x: 4.62,
  z: -1.25,
  width: 6.0,
  height: 3.75,
  bezel: 0.085,
  chin: 0.19,
  centerY: 3.47,
};
const TILE = { cols: 3, rows: 2, gap: 0.03, marginX: 0.05, marginTop: 0.11, marginBottom: 0.05 };
const MAC = { width: 5.0, depth: 3.5, baseH: 0.16, lidH: 3.05, lidTilt: -0.19 };
const MAC_SCREEN = { width: 4.66, height: 2.8 };
const DESK = { width: 16.6, depth: 7.8, height: 0.42 };

/** 一块平铺窗口：外壳面片 + 滚动日志面片 + 工作状态点。 */
interface TileHandle {
  group: THREE.Group;
  log: THREE.Texture;
  dot: THREE.Mesh;
  spec: TileSpec;
}

interface MonitorHandle {
  group: THREE.Group;
  screen: THREE.Mesh;
  tiles: TileHandle[];
  tileW: number;
  tileH: number;
}

export function createHeroScene(canvas: HTMLCanvasElement, options: HeroSceneOptions = {}): HeroSceneHandle {
  const reducedPref =
    options.reducedMotion ?? window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  const renderer = new THREE.WebGLRenderer({
    canvas,
    antialias: true,
    alpha: true,
    powerPreference: 'high-performance',
    // 静态帧模式只渲染一两次；浏览器在首次绘制后会丢弃 WebGL 后备缓冲，
    // 导致 reduced-motion 用户的画布变成透明。保留缓冲，静态帧才稳。
    preserveDrawingBuffer: reducedPref,
  });
  renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = THREE.PCFSoftShadowMap;
  renderer.outputColorSpace = THREE.SRGBColorSpace;
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  renderer.toneMappingExposure = 1.06;

  const maxAniso = renderer.capabilities.getMaxAnisotropy();

  const scene = new THREE.Scene();
  const pmrem = new THREE.PMREMGenerator(renderer);
  const envTex = pmrem.fromScene(new RoomEnvironment(), 0.04).texture;
  scene.environment = envTex;
  scene.environmentIntensity = 0.45;

  const camera = new THREE.PerspectiveCamera(26, 16 / 9, 0.5, 120);
  const lookTarget = new THREE.Vector3(0, 2.62, -0.45);
  const cameraBase = new THREE.Vector3(0, 5.85, 20);

  /* 灯光 */
  scene.add(new THREE.HemisphereLight(0xfff2dd, 0x8a7760, 1.1));

  const key = new THREE.DirectionalLight(0xffe3c2, 2.1);
  key.position.set(-6.5, 10, 7.5);
  key.castShadow = true;
  key.shadow.mapSize.set(2048, 2048);
  key.shadow.camera.left = -9;
  key.shadow.camera.right = 9;
  key.shadow.camera.top = 9;
  key.shadow.camera.bottom = -6;
  key.shadow.camera.near = 1;
  key.shadow.camera.far = 30;
  key.shadow.bias = -0.0006;
  key.shadow.normalBias = 0.015;
  scene.add(key);

  const fill = new THREE.DirectionalLight(0xcfe0ff, 0.55);
  fill.position.set(8, 6, 6);
  scene.add(fill);

  const rim = new THREE.DirectionalLight(0xffb98a, 0.5);
  rim.position.set(0, 4, -8);
  scene.add(rim);

  /* 材质 */
  const deskMat = new THREE.MeshStandardMaterial({ color: 0xc9ab7f, roughness: 0.86, metalness: 0.03 });
  const deskTopMat = new THREE.MeshStandardMaterial({
    map: toTexture(drawDeskTexture(), maxAniso),
    color: 0xecdcc0,
    roughness: 0.74,
    metalness: 0.04,
  });
  const bezelMat = new THREE.MeshStandardMaterial({ color: 0x25211d, roughness: 0.48, metalness: 0.4 });
  const silverMat = new THREE.MeshStandardMaterial({ color: 0xd7d3cc, roughness: 0.38, metalness: 0.55 });
  const silverDarkMat = new THREE.MeshStandardMaterial({ color: 0xb9b4ac, roughness: 0.45, metalness: 0.5 });

  const screenMat = (texture: THREE.Texture) =>
    new THREE.MeshBasicMaterial({ map: texture, toneMapped: false });

  /* 书桌 */
  const desk = new THREE.Mesh(
    new RoundedBoxGeometry(DESK.width, DESK.height, DESK.depth, 4, 0.12),
    deskMat,
  );
  desk.position.y = -DESK.height / 2;
  desk.receiveShadow = true;
  desk.castShadow = true;
  scene.add(desk);

  const deskTop = new THREE.Mesh(new THREE.PlaneGeometry(DESK.width - 0.5, DESK.depth - 0.5), deskTopMat);
  deskTop.rotation.x = -Math.PI / 2;
  deskTop.position.y = 0.006;
  deskTop.receiveShadow = true;
  scene.add(deskTop);

  // 桌沿高光
  const edge = new THREE.Mesh(
    new RoundedBoxGeometry(DESK.width - 0.02, 0.05, DESK.depth - 0.02, 3, 0.03),
    new THREE.MeshStandardMaterial({ color: 0xf4e5c9, roughness: 0.5, metalness: 0.06 }),
  );
  edge.position.y = 0.012;
  scene.add(edge);
  edge.visible = false;

  // 接触阴影
  const shadowTex = toTexture(drawShadowTexture(), maxAniso);
  const shadowPlane = new THREE.Mesh(
    new THREE.PlaneGeometry(DESK.width + 2.2, DESK.depth + 1.6),
    new THREE.MeshBasicMaterial({ map: shadowTex, transparent: true, depthWrite: false }),
  );
  shadowPlane.rotation.x = -Math.PI / 2;
  shadowPlane.position.y = -DESK.height - 0.08;
  shadowPlane.renderOrder = -1;
  scene.add(shadowPlane);

  /* 外接显示器 */
  const desktopTexA = toTexture(drawDesktopTexture(0), maxAniso);
  const desktopTexB = toTexture(drawDesktopTexture(1), maxAniso);
  const brandTex = toTexture(drawBrandTexture(), maxAniso);
  const logFadeTex = toTexture(drawLogFadeTexture(), maxAniso);
  const sheenTex = toTexture(drawScreenSheenTexture(), maxAniso);
  const glowTex = toTexture(drawScreenGlowTexture(), maxAniso);
  const rgbTex = toTexture(drawRgbTexture(), maxAniso);
  rgbTex.wrapS = THREE.RepeatWrapping;
  const rgbMats: THREE.MeshBasicMaterial[] = [];

  function buildMonitor(side: -1 | 1): MonitorHandle {
    const group = new THREE.Group();
    group.position.set(side * MONITOR.x, 0, MONITOR.z);
    group.rotation.y = side * -0.22; // 屏幕朝中间转，形成自然的 V 型

    // 底座：与屏体共用 x=0 轴线，彻底消除「底座和屏幕没对齐」的观感
    const base = new THREE.Mesh(
      new RoundedBoxGeometry(2.9, 0.08, 1.85, 3, 0.04),
      silverDarkMat,
    );
    base.position.set(0, 0.04, 0.04);
    base.castShadow = true;
    base.receiveShadow = true;
    group.add(base);

    // 立柱铰链、理线孔：真实支架的机械感
    const hingeCap = new THREE.Mesh(
      new THREE.CylinderGeometry(0.115, 0.115, 0.5, 18),
      silverDarkMat,
    );
    hingeCap.rotation.z = Math.PI / 2;
    hingeCap.position.set(0, 1.74, -0.1);
    hingeCap.castShadow = true;
    group.add(hingeCap);
    const cableHole = new THREE.Mesh(
      new THREE.CircleGeometry(0.055, 16),
      new THREE.MeshBasicMaterial({ color: 0x0d0b09, toneMapped: false }),
    );
    cableHole.position.set(0, 0.22, -0.105);
    cableHole.rotation.y = Math.PI;
    group.add(cableHole);

    // 底座上的一圈更亮的压边，让金属质感分层
    const baseTop = new THREE.Mesh(
      new RoundedBoxGeometry(2.55, 0.03, 1.55, 3, 0.02),
      silverMat,
    );
    baseTop.position.set(0, 0.085, 0.04);
    group.add(baseTop);

    // 立柱：同样居中，接在屏体正下方偏后的位置
    const neck = new THREE.Mesh(new RoundedBoxGeometry(0.46, 1.66, 0.2, 4, 0.05), silverMat);
    neck.position.set(0, 0.08 + 0.83, -0.1);
    neck.castShadow = true;
    group.add(neck);

    // 屏体背后的铝壳
    const backShell = new THREE.Mesh(
      new RoundedBoxGeometry(MONITOR.width - 0.02, MONITOR.height - 0.02, 0.09, 4, 0.07),
      silverDarkMat,
    );
    backShell.position.set(0, MONITOR.centerY, -0.075);
    backShell.castShadow = true;
    group.add(backShell);

    // 铝合金边框：从正面露出一圈很细的银色收边
    const frame = new THREE.Mesh(
      new RoundedBoxGeometry(MONITOR.width + 0.035, MONITOR.height + 0.035, 0.05, 4, 0.07),
      silverMat,
    );
    frame.position.set(0, MONITOR.centerY, -0.03);
    group.add(frame);

    // 屏体：极窄边框 + 下巴
    const body = new THREE.Mesh(
      new RoundedBoxGeometry(MONITOR.width, MONITOR.height, 0.12, 4, 0.06),
      bezelMat,
    );
    body.position.set(0, MONITOR.centerY, 0);
    body.castShadow = true;
    body.receiveShadow = true;
    group.add(body);

    const screenW = MONITOR.width - MONITOR.bezel * 2;
    const screenH = MONITOR.height - MONITOR.bezel * 2 - MONITOR.chin;
    const screenCenterY = MONITOR.centerY + MONITOR.chin / 2;
    const screen = new THREE.Mesh(new THREE.PlaneGeometry(1, 1), screenMat(side < 0 ? desktopTexA : desktopTexB));
    screen.scale.set(screenW, screenH, 1);
    screen.position.set(0, screenCenterY, 0.062);
    group.add(screen);

    // 下巴铭牌 + 指示灯
    const brand = new THREE.Mesh(
      new THREE.PlaneGeometry(0.98, 0.245),
      new THREE.MeshBasicMaterial({ map: brandTex, transparent: true, toneMapped: false }),
    );
    brand.position.set(0, MONITOR.centerY - MONITOR.height / 2 + 0.13, 0.064);
    group.add(brand);

    // 屏幕四角的微距反光点：真实面板玻璃在斜角光下会有两颗小亮斑
    for (const [sx, sy] of [[-1, 1], [1, 1], [-1, -1], [1, -1]] as const) {
      const glint = new THREE.Mesh(
        new THREE.CircleGeometry(0.018, 12),
        new THREE.MeshBasicMaterial({
          color: 0xfff4e2,
          transparent: true,
          opacity: 0.18,
          depthWrite: false,
          toneMapped: false,
        }),
      );
      glint.position.set(
        sx * (screenW / 2 - 0.09),
        screenCenterY + sy * (screenH / 2 - 0.09),
        0.068,
      );
      glint.renderOrder = 8;
      group.add(glint);
    }

    // 玻璃反光：一层极淡的斜向高光，压在所有平铺窗口之上
    const sheen = new THREE.Mesh(
      new THREE.PlaneGeometry(screenW, screenH),
      new THREE.MeshBasicMaterial({
        map: sheenTex,
        transparent: true,
        depthWrite: false,
        toneMapped: false,
      }),
    );
    sheen.position.set(0, screenCenterY, 0.086);
    sheen.renderOrder = 7;
    group.add(sheen);
    const led = new THREE.Mesh(
      new THREE.CircleGeometry(0.018, 16),
      new THREE.MeshBasicMaterial({ color: 0x8fce7a, toneMapped: false }),
    );
    led.position.set(MONITOR.width / 2 - 0.32, MONITOR.centerY - MONITOR.height / 2 + 0.13, 0.065);
    group.add(led);

    // 屏幕下方的 rgb 溢光：窄窄一条，随氛围灯变色
    const underGlowMat = new THREE.MeshBasicMaterial({
      map: rgbTex,
      transparent: true,
      depthWrite: false,
      blending: THREE.AdditiveBlending,
      opacity: 0.35,
      toneMapped: false,
      color: new THREE.Color(0x8f7bff),
    });
    rgbMats.push(underGlowMat);
    const underGlow = new THREE.Mesh(new THREE.PlaneGeometry(screenW, 0.55), underGlowMat);
    underGlow.rotation.x = -Math.PI / 2;
    underGlow.position.set(0, 0.004, 0.42);
    underGlow.renderOrder = 2;
    group.add(underGlow);

    // 顶部居中的摄像头
    const cam = new THREE.Mesh(
      new THREE.CircleGeometry(0.013, 16),
      new THREE.MeshBasicMaterial({ color: 0x121a22, toneMapped: false }),
    );
    cam.position.set(0, screenCenterY + screenH / 2 - 0.032, 0.064);
    group.add(cam);

    // 2×3 平铺窗口：每个窗口都是一块实时滚动的 Claude Code 会话
    const specs: TileSpec[][] = side < 0
      ? [
          [
            { title: 'claude — 重构窗口管理器', prompt: '重构窗口管理器', seed: 11, speed: 0.018 },
            { title: 'claude — 修复焦点竞态', prompt: '修复焦点竞态', seed: 23, speed: 0.011 },
            { title: 'claude — 补全 GridLayout', prompt: '补全 GridLayout', seed: 37, speed: 0.024 },
          ],
          [
            { title: 'claude — 生成发布清单', prompt: '生成发布清单', seed: 41, speed: 0.015 },
            { title: 'claude — 重构这个模块', prompt: '重构这个模块', seed: 53, speed: 0.021 },
            { title: 'claude — 校验快捷键', prompt: '校验快捷键注册', seed: 67, speed: 0.013 },
          ],
        ]
      : [
          [
            { title: 'claude — 构建日志', prompt: '跑一次 release 构建', seed: 71, speed: 0.02 },
            { title: 'claude — FocusController', prompt: '补全 FocusController', seed: 83, speed: 0.012 },
            { title: 'claude — 更新 README', prompt: '更新 README', seed: 97, speed: 0.017 },
          ],
          [
            { title: 'claude — 多屏坐标对齐', prompt: '对齐多屏坐标', seed: 101, speed: 0.022 },
            { title: 'claude — 写变更记录', prompt: '写变更记录', seed: 113, speed: 0.014 },
            { title: 'claude — 跑测试套件', prompt: '跑完整测试套件', seed: 127, speed: 0.019 },
          ],
        ];

    const gridW = screenW - TILE.marginX * 2;
    const gridH = screenH - TILE.marginTop - TILE.marginBottom;
    const tileW = (gridW - TILE.gap * (TILE.cols - 1)) / TILE.cols;
    const tileH = (gridH - TILE.gap * (TILE.rows - 1)) / TILE.rows;

    const tiles: TileHandle[] = [];
    specs.forEach((row, rowIndex) => {
      row.forEach((spec, colIndex) => {
        const chromeTex = toTexture(drawWindowChrome(spec), maxAniso);
        const logTex = toTexture(drawLogTexture(spec), maxAniso);
        logTex.wrapT = THREE.RepeatWrapping;
        logTex.repeat.set(1, LOG_CANVAS.visible / LOG_CANVAS.h);
        logTex.offset.y = ((spec.seed % 17) / 17) % 1;

        const tileGroup = new THREE.Group();
        const x = -gridW / 2 + tileW / 2 + colIndex * (tileW + TILE.gap);
        const y = screenCenterY + gridH / 2 - tileH / 2 - rowIndex * (tileH + TILE.gap);
        tileGroup.position.set(x, y, 0.072 + colIndex * 0.0006);

        const chrome = new THREE.Mesh(
          new THREE.PlaneGeometry(tileW, tileH),
          new THREE.MeshBasicMaterial({
            map: chromeTex,
            transparent: true,
            depthWrite: false,
            toneMapped: false,
          }),
        );
        chrome.renderOrder = 3;
        tileGroup.add(chrome);

        // 滚动日志：纹理只画一次，靠 offset.y 匀速滚动，零重绘开销
        const logW = tileW * (440 / 480);
        const logH = tileH * (LOG_CANVAS.visible / 416);
        const log = new THREE.Mesh(
          new THREE.PlaneGeometry(logW, logH),
          new THREE.MeshBasicMaterial({ map: logTex, toneMapped: false }),
        );
        log.position.set(0, tileH * (2 / 416), 0.0012);
        log.renderOrder = 4;
        tileGroup.add(log);

        const fade = new THREE.Mesh(
          new THREE.PlaneGeometry(logW, logH),
          new THREE.MeshBasicMaterial({
            map: logFadeTex,
            transparent: true,
            depthWrite: false,
            toneMapped: false,
          }),
        );
        fade.position.set(0, tileH * (2 / 416), 0.0022);
        fade.renderOrder = 5;
        tileGroup.add(fade);

        const dot = new THREE.Mesh(
          new THREE.CircleGeometry(1, 16),
          new THREE.MeshBasicMaterial({ color: 0xf26b4e, transparent: true, toneMapped: false }),
        );
        dot.scale.setScalar(0.016);
        dot.position.set(tileW * 0.41, tileH * 0.4375, 0.003);
        dot.renderOrder = 6;
        tileGroup.add(dot);

        tiles.push({ group: tileGroup, log: logTex, dot, spec });
        group.add(tileGroup);
      });
    });

    scene.add(group);
    return { group, screen, tiles, tileW, tileH };
  }

  const monitorL = buildMonitor(-1);
  const monitorR = buildMonitor(1);

  // 屏幕在桌面上的柔光：让「亮着的屏幕」和木桌产生真实的光照关系
  for (const side of [-1, 1] as const) {
    const glow = new THREE.Mesh(
      new THREE.PlaneGeometry(6.4, 3.4),
      new THREE.MeshBasicMaterial({
        map: glowTex,
        transparent: true,
        depthWrite: false,
        blending: THREE.AdditiveBlending,
        opacity: 0.55,
        toneMapped: false,
      }),
    );
    glow.rotation.x = -Math.PI / 2;
    glow.position.set(side * MONITOR.x, 0.012, MONITOR.z + 1.15);
    glow.renderOrder = 1;
    scene.add(glow);
  }

  /* MacBook */
  const mac = new THREE.Group();
  mac.position.set(0, 0, 2.25);
  scene.add(mac);

  const macBase = new THREE.Mesh(
    new RoundedBoxGeometry(MAC.width, MAC.baseH, MAC.depth, 4, 0.07),
    silverMat,
  );
  macBase.position.y = MAC.baseH / 2;
  macBase.castShadow = true;
  macBase.receiveShadow = true;
  mac.add(macBase);

  // 前唇接缝：铝合金机身的折边
  const lip = new THREE.Mesh(
    new RoundedBoxGeometry(MAC.width - 0.06, 0.026, 0.035, 3, 0.012),
    silverDarkMat,
  );
  lip.position.set(0, MAC.baseH * 0.55, MAC.depth / 2 - 0.016);
  mac.add(lip);

  // 屏幕与机身之间的转轴
  const hinge = new THREE.Mesh(
    new THREE.CylinderGeometry(0.055, 0.055, MAC.width * 0.84, 18),
    silverDarkMat,
  );
  hinge.rotation.z = Math.PI / 2;
  hinge.position.set(0, MAC.baseH + 0.015, -MAC.depth / 2 + 0.16);
  hinge.castShadow = true;
  mac.add(hinge);

  const keyboardTex = toTexture(drawKeyboardTexture(), maxAniso);
  const keyboard = new THREE.Mesh(
    new THREE.PlaneGeometry(MAC.width - 0.32, MAC.depth - 0.36),
    new THREE.MeshStandardMaterial({
      map: keyboardTex,
      roughness: 0.62,
      metalness: 0.3,
    }),
  );
  keyboard.rotation.x = -Math.PI / 2;
  keyboard.position.y = MAC.baseH + 0.003;
  keyboard.receiveShadow = true;
  mac.add(keyboard);

  // 毛毡桌垫：笔记本垫在自己的毯子上，桌面层次更真实
  const deskMatPad = new THREE.Mesh(
    new RoundedBoxGeometry(5.9, 0.02, 4.2, 4, 0.05),
    new THREE.MeshStandardMaterial({
      map: toTexture(drawFeltTexture(), maxAniso),
      color: 0xb8a892,
      roughness: 0.96,
      metalness: 0,
    }),
  );
  deskMatPad.position.set(0, 0.012, 2.15);
  deskMatPad.receiveShadow = true;
  scene.add(deskMatPad);

  // 屏幕盖（绕后沿铰链向后倾斜）
  const lid = new THREE.Group();
  lid.position.set(0, MAC.baseH, -MAC.depth / 2 + 0.16);
  lid.rotation.x = MAC.lidTilt;
  mac.add(lid);

  const lidShell = new THREE.Mesh(
    new RoundedBoxGeometry(MAC.width, MAC.lidH, 0.09, 4, 0.05),
    silverMat,
  );
  lidShell.position.y = MAC.lidH / 2 + 0.02;
  lidShell.castShadow = true;
  lid.add(lidShell);

  const lidFace = new THREE.Mesh(
    new RoundedBoxGeometry(MAC.width - 0.12, MAC.lidH - 0.12, 0.03, 3, 0.03),
    new THREE.MeshStandardMaterial({ color: 0x1d1a17, roughness: 0.4, metalness: 0.2 }),
  );
  lidFace.position.set(0, MAC.lidH / 2 + 0.02, 0.045);
  lid.add(lidFace);

  const macScreenTex = toTexture(drawMacScreenTexture(), maxAniso);
  const macScreen = new THREE.Mesh(new THREE.PlaneGeometry(1, 1), screenMat(macScreenTex));
  macScreen.scale.set(MAC_SCREEN.width, MAC_SCREEN.height, 1);
  macScreen.position.set(0, MAC.lidH / 2 + 0.02, 0.065);
  macScreen.renderOrder = 2;
  lid.add(macScreen);

  const macSheen = new THREE.Mesh(
    new THREE.PlaneGeometry(MAC_SCREEN.width, MAC_SCREEN.height),
    new THREE.MeshBasicMaterial({
      map: sheenTex,
      transparent: true,
      depthWrite: false,
      toneMapped: false,
      opacity: 0.7,
    }),
  );
  macSheen.position.set(0, MAC.lidH / 2 + 0.02, 0.071);
  macSheen.renderOrder = 3;
  lid.add(macSheen);

  // 屏幕顶部的摄像头刘海
  const notch = new THREE.Mesh(
    new RoundedBoxGeometry(0.62, 0.085, 0.02, 3, 0.02),
    new THREE.MeshStandardMaterial({ color: 0x0c0a08, roughness: 0.25, metalness: 0.1 }),
  );
  notch.position.set(0, MAC.lidH / 2 + 0.02 + MAC_SCREEN.height / 2 - 0.045, 0.072);
  lid.add(notch);
  const lens = new THREE.Mesh(
    new THREE.CircleGeometry(0.016, 16),
    new THREE.MeshBasicMaterial({ color: 0x1c2d3a, toneMapped: false }),
  );
  lens.position.set(0, notch.position.y, 0.083);
  lid.add(lens);

  // 桌面道具：马克杯
  const mugGroup = new THREE.Group();
  mugGroup.position.set(-5.75, 0, 1.5);
  scene.add(mugGroup);
  const mugBody = new THREE.Mesh(
    new THREE.CylinderGeometry(0.26, 0.24, 0.42, 32, 1, true),
    new THREE.MeshStandardMaterial({
      map: toTexture(drawMugTexture(), maxAniso),
      roughness: 0.28,
      metalness: 0.05,
      side: THREE.DoubleSide,
    }),
  );
  mugBody.position.y = 0.21;
  mugBody.castShadow = true;
  mugGroup.add(mugBody);
  const mugInset = new THREE.Mesh(
    new THREE.CircleGeometry(0.245, 32),
    new THREE.MeshStandardMaterial({ color: 0xdccdb8, roughness: 0.5 }),
  );
  mugInset.rotation.x = -Math.PI / 2;
  mugInset.position.y = 0.36;
  mugGroup.add(mugInset);
  const mugCoffee = new THREE.Mesh(
    new THREE.CircleGeometry(0.235, 32),
    new THREE.MeshStandardMaterial({ color: 0x4a2f1d, roughness: 0.22, metalness: 0.1 }),
  );
  mugCoffee.rotation.x = -Math.PI / 2;
  mugCoffee.position.y = 0.375;
  mugGroup.add(mugCoffee);
  const handle = new THREE.Mesh(
    new THREE.TorusGeometry(0.15, 0.036, 12, 24, Math.PI * 1.35),
    new THREE.MeshStandardMaterial({ color: 0xf6f0e5, roughness: 0.3, metalness: 0.05 }),
  );
  handle.position.set(0.27, 0.23, 0);
  handle.rotation.z = -Math.PI * 0.38;
  handle.castShadow = true;
  mugGroup.add(handle);

  // 咖啡蒸汽：三缕半透明的暖雾，错相上升、淡出
  const steamTex = toTexture(drawSteamTexture(), maxAniso);
  const steamMats: THREE.MeshBasicMaterial[] = [];
  const steams: THREE.Mesh[] = [];
  for (let i = 0; i < 3; i++) {
    const mat = new THREE.MeshBasicMaterial({
      map: steamTex,
      transparent: true,
      depthWrite: false,
      opacity: 0,
      toneMapped: false,
    });
    steamMats.push(mat);
    const wisp = new THREE.Mesh(new THREE.PlaneGeometry(0.26, 0.6), mat);
    wisp.renderOrder = 10;
    scene.add(wisp);
    steams.push(wisp);
  }

  // 桌面道具：一本便签本
  const notes = new THREE.Mesh(
    new RoundedBoxGeometry(1.05, 0.075, 0.78, 3, 0.02),
    new THREE.MeshStandardMaterial({
      map: toTexture(drawNotebookTexture(), maxAniso),
      roughness: 0.72,
      metalness: 0.02,
    }),
  );
  notes.position.set(5.9, 0.04, 1.45);
  notes.rotation.y = -0.22;
  notes.castShadow = true;
  notes.receiveShadow = true;
  scene.add(notes);

  // 便签本上的一支笔
  const pen = new THREE.Group();
  const barrel = new THREE.Mesh(
    new THREE.CylinderGeometry(0.022, 0.022, 0.62, 12),
    new THREE.MeshStandardMaterial({ color: 0x2c2824, roughness: 0.35, metalness: 0.45 }),
  );
  barrel.rotation.z = Math.PI / 2;
  barrel.castShadow = true;
  pen.add(barrel);
  const cap = new THREE.Mesh(
    new THREE.CylinderGeometry(0.028, 0.028, 0.16, 12),
    new THREE.MeshStandardMaterial({ color: 0xe8644c, roughness: 0.3, metalness: 0.3 }),
  );
  cap.rotation.z = Math.PI / 2;
  cap.position.x = -0.38;
  pen.add(cap);
  pen.position.set(5.72, 0.1, 1.27);
  pen.rotation.y = 0.28;
  scene.add(pen);

  /* ---------------- 二次元程序员的桌面 ---------------- */

  // 1) 桌角手办：底座 + 身体 + 头发 + 双马尾 + 呆毛
  const figure = new THREE.Group();
  figure.position.set(-6.55, 0, -0.35);
  figure.rotation.y = 0.55;
  figure.scale.setScalar(0.88);
  scene.add(figure);

  const figBase = new THREE.Mesh(
    new THREE.CylinderGeometry(0.46, 0.52, 0.09, 32),
    new THREE.MeshStandardMaterial({ color: 0x2a2733, roughness: 0.35, metalness: 0.55 }),
  );
  figBase.position.y = 0.045;
  figBase.castShadow = true;
  figBase.receiveShadow = true;
  figure.add(figBase);
  // 底座呼吸灯环
  const figRing = new THREE.Mesh(
    new THREE.TorusGeometry(0.44, 0.016, 8, 48),
    new THREE.MeshBasicMaterial({ color: 0x7ad9ff, toneMapped: false }),
  );
  figRing.rotation.x = -Math.PI / 2;
  figRing.position.y = 0.095;
  figure.add(figRing);

  const skinMat = new THREE.MeshStandardMaterial({ color: 0xf8ddc8, roughness: 0.55 });
  const dressMat = new THREE.MeshStandardMaterial({ color: 0x2f6f9e, roughness: 0.62 });
  const hairMat = new THREE.MeshStandardMaterial({ color: 0x6b4634, roughness: 0.5 });
  const skirtMat = new THREE.MeshStandardMaterial({ color: 0x1f2a44, roughness: 0.6 });

  // 百褶裙 + 躯干 + 手臂
  const figSkirt = new THREE.Mesh(new THREE.ConeGeometry(0.31, 0.28, 26, 1, true), skirtMat);
  figSkirt.position.y = 0.245;
  figSkirt.castShadow = true;
  figure.add(figSkirt);
  const figTorso = new THREE.Mesh(new THREE.CylinderGeometry(0.115, 0.145, 0.26, 18), dressMat);
  figTorso.position.y = 0.48;
  figTorso.castShadow = true;
  figure.add(figTorso);
  for (const sx of [-1, 1] as const) {
    const arm = new THREE.Mesh(new THREE.CapsuleGeometry(0.038, 0.17, 4, 8), dressMat);
    arm.position.set(sx * 0.17, 0.47, 0.01);
    arm.rotation.z = sx * 0.32;
    arm.castShadow = true;
    figure.add(arm);
  }

  // 头 + 露出脸的刘海（只盖住顶部与两侧，正面留出脸）
  const figHead = new THREE.Mesh(new THREE.SphereGeometry(0.135, 24, 18), skinMat);
  figHead.position.y = 0.71;
  figHead.castShadow = true;
  figure.add(figHead);
  const figHair = new THREE.Mesh(
    new THREE.SphereGeometry(0.148, 24, 18, 0, Math.PI * 2, 0, Math.PI * 0.46),
    hairMat,
  );
  figHair.position.y = 0.725;
  figHair.rotation.x = -0.18;
  figure.add(figHair);
  // 两侧鬓发
  for (const sx of [-1, 1] as const) {
    const sideLock = new THREE.Mesh(new THREE.CapsuleGeometry(0.032, 0.16, 4, 8), hairMat);
    sideLock.position.set(sx * 0.125, 0.665, 0.03);
    sideLock.rotation.z = sx * 0.12;
    figure.add(sideLock);
  }
  // 双马尾：从脑后垂到肩
  for (const sx of [-1, 1] as const) {
    const tail = new THREE.Mesh(new THREE.CapsuleGeometry(0.042, 0.36, 5, 10), hairMat);
    tail.position.set(sx * 0.19, 0.55, -0.06);
    tail.rotation.z = sx * 0.22;
    tail.castShadow = true;
    figure.add(tail);
    const tie = new THREE.Mesh(
      new THREE.TorusGeometry(0.045, 0.014, 6, 12),
      new THREE.MeshStandardMaterial({ color: CORAL_SOFT, roughness: 0.5 }),
    );
    tie.position.set(sx * 0.16, 0.69, -0.05);
    tie.rotation.y = Math.PI / 2;
    figure.add(tie);
  }
  // 眼睛：两颗小圆点让手办「睁开眼」
  const eyeMat = new THREE.MeshBasicMaterial({ color: 0x2a2320, toneMapped: false });
  for (const sx of [-1, 1] as const) {
    const eye = new THREE.Mesh(new THREE.CircleGeometry(0.017, 12), eyeMat);
    eye.position.set(sx * 0.055, 0.705, 0.128);
    eye.rotation.y = sx * 0.2;
    figure.add(eye);
  }
  // 呆毛
  const ahoge = new THREE.Mesh(new THREE.CapsuleGeometry(0.011, 0.12, 3, 6), hairMat);
  ahoge.position.set(0.02, 0.87, 0);
  ahoge.rotation.z = -0.5;
  figure.add(ahoge);

  // 2) 显示器背后的 RGB 氛围灯：两片柔光板，颜色缓慢流动
  for (const side of [-1, 1] as const) {
    const mat = new THREE.MeshBasicMaterial({
      map: rgbTex,
      transparent: true,
      depthWrite: false,
      blending: THREE.AdditiveBlending,
      opacity: 0.5,
      toneMapped: false,
      color: new THREE.Color(0x8f7bff),
    });
    rgbMats.push(mat);
    const strip = new THREE.Mesh(new THREE.PlaneGeometry(5.6, 1.9), mat);
    strip.rotation.x = -Math.PI / 2;
    strip.position.set(side * MONITOR.x, 0.03, MONITOR.z - 0.35);
    strip.renderOrder = 2;
    scene.add(strip);
  }

  // 3) 耳机：头梁 + 两个耳罩，挂在屏幕前
  const headset = new THREE.Group();
  headset.position.set(5.35, 0.06, 2.45);
  headset.rotation.y = -0.5;
  scene.add(headset);
  const headsetMat = new THREE.MeshStandardMaterial({ color: 0x27262b, roughness: 0.45, metalness: 0.3 });
  const band = new THREE.Mesh(new THREE.TorusGeometry(0.3, 0.035, 10, 20, Math.PI), headsetMat);
  band.rotation.z = Math.PI;
  band.position.y = 0.3;
  headset.add(band);
  for (const sx of [-1, 1] as const) {
    const cup = new THREE.Mesh(new THREE.CylinderGeometry(0.12, 0.11, 0.09, 20), headsetMat);
    cup.rotation.z = Math.PI / 2;
    cup.position.set(sx * 0.3, 0.3, 0);
    cup.castShadow = true;
    headset.add(cup);
    const cushion = new THREE.Mesh(
      new THREE.TorusGeometry(0.085, 0.032, 8, 18),
      new THREE.MeshStandardMaterial({ color: 0x3b3940, roughness: 0.7 }),
    );
    cushion.rotation.y = Math.PI / 2;
    cushion.position.set(sx * 0.3, 0.3, 0);
    headset.add(cushion);
  }

  // 4) 桌角植物：陶盆 + 几片叶子
  const plant = new THREE.Group();
  plant.position.set(-7.9, 0, 2.1);
  scene.add(plant);
  const pot = new THREE.Mesh(
    new THREE.CylinderGeometry(0.3, 0.24, 0.42, 22),
    new THREE.MeshStandardMaterial({ color: 0xd9b998, roughness: 0.8 }),
  );
  pot.position.y = 0.21;
  pot.castShadow = true;
  plant.add(pot);
  const soil = new THREE.Mesh(
    new THREE.CircleGeometry(0.27, 22),
    new THREE.MeshStandardMaterial({ color: 0x3d2c1e, roughness: 0.95 }),
  );
  soil.rotation.x = -Math.PI / 2;
  soil.position.y = 0.41;
  plant.add(soil);
  const leafMat = new THREE.MeshStandardMaterial({ color: 0x3f7a45, roughness: 0.6, side: THREE.DoubleSide });
  for (let i = 0; i < 7; i++) {
    const leaf = new THREE.Mesh(new THREE.SphereGeometry(0.16, 10, 8), leafMat);
    const a = (i / 7) * Math.PI * 2;
    leaf.scale.set(0.5, 1.5, 0.12);
    leaf.position.set(Math.cos(a) * 0.14, 0.6 + Math.sin(i) * 0.1, Math.sin(a) * 0.14);
    leaf.rotation.set(Math.cos(a) * 0.5, a, Math.sin(a) * 0.6);
    leaf.castShadow = true;
    plant.add(leaf);
  }

  // 5) 桌面边缘的一条 RGB 灯带：沿前唇走
  const deskRgb = new THREE.Mesh(
    new THREE.PlaneGeometry(DESK.width - 1.2, 0.22),
    new THREE.MeshBasicMaterial({
      map: rgbTex,
      transparent: true,
      depthWrite: false,
      blending: THREE.AdditiveBlending,
      opacity: 0.35,
      toneMapped: false,
      color: new THREE.Color(0x5fd0ff),
    }),
  );
  deskRgb.rotation.x = -Math.PI / 2;
  deskRgb.position.set(0, 0.008, DESK.depth / 2 - 0.5);
  deskRgb.renderOrder = 1;
  scene.add(deskRgb);
  const deskRgbTex = (deskRgb.material as THREE.MeshBasicMaterial).map as THREE.Texture;
  deskRgbTex.wrapS = THREE.RepeatWrapping;

  // 笔记本屏幕洒在桌面上的暖光
  const macGlow = new THREE.Mesh(
    new THREE.PlaneGeometry(5.6, 2.8),
    new THREE.MeshBasicMaterial({
      map: glowTex,
      transparent: true,
      depthWrite: false,
      blending: THREE.AdditiveBlending,
      opacity: 0.42,
      toneMapped: false,
    }),
  );
  macGlow.rotation.x = -Math.PI / 2;
  macGlow.position.set(0, 0.012, 3.35);
  macGlow.renderOrder = 1;
  scene.add(macGlow);

  /* ---------------- 「二次元程序员」的桌面小物 + 持续动画 ---------------- */

  // 1) 猫耳耳机：拱形头梁 + 两只耳罩，耳机罩上各戴一只猫耳（软毛材质）
  const catEarMat = new THREE.MeshStandardMaterial({ color: 0xf3e6d4, roughness: 0.85 });
  const catEarInner = new THREE.MeshStandardMaterial({ color: 0xf49a9a, roughness: 0.8 });
  for (const sx of [-1, 1] as const) {
    const ear = new THREE.Mesh(new THREE.ConeGeometry(0.075, 0.16, 16), catEarMat);
    ear.position.set(sx * 0.3, 0.455, 0.0);
    ear.rotation.z = sx * -0.22;
    ear.castShadow = true;
    headset.add(ear);
    const inner = new THREE.Mesh(new THREE.ConeGeometry(0.042, 0.1, 14), catEarInner);
    inner.position.set(sx * 0.3, 0.44, 0.045);
    inner.rotation.z = sx * -0.22;
    headset.add(inner);
  }

  // 2) 显示器正下方的 RGB 灯条（两段，随氛围灯一起呼吸）
  // 必须贴在桌面上（y≈0.02）：抬高 0.12 会悬空，在透视里像两条漂着的荧光管。
  const rgbStrips: THREE.MeshBasicMaterial[] = [];
  for (const side of [-1, 1] as const) {
    const m = new THREE.MeshBasicMaterial({
      color: 0x9b8cff,
      transparent: true,
      opacity: 0.55,
      toneMapped: false,
    });
    rgbStrips.push(m);
    const strip = new THREE.Mesh(new THREE.BoxGeometry(4.2, 0.03, 0.03), m);
    strip.position.set(side * MONITOR.x, 0.022, MONITOR.z + 0.42);
    strip.rotation.y = side * -0.22;
    strip.castShadow = false;
    scene.add(strip);
  }

  // 3) 键盘背光：MacBook 底盘前沿的一条暖色灯，随打字节奏明暗
  const kbGlowMat = new THREE.MeshBasicMaterial({
    color: 0xffb27a,
    transparent: true,
    opacity: 0.3,
    blending: THREE.AdditiveBlending,
    depthWrite: false,
    toneMapped: false,
  });
  const kbGlow = new THREE.Mesh(new THREE.PlaneGeometry(MAC.width - 0.42, 0.16), kbGlowMat);
  kbGlow.rotation.x = -Math.PI / 2;
  kbGlow.position.set(0, MAC.baseH + 0.006, MAC.depth / 2 - 0.3);
  kbGlow.renderOrder = 3;
  mac.add(kbGlow);

  // 4) 桌面角落的霓虹灯牌：一小块发光贴图，色相和 RGB 灯同步
  const neonMat = new THREE.MeshBasicMaterial({
    map: toTexture(drawNeonTexture(), maxAniso),
    transparent: true,
    opacity: 0.9,
    toneMapped: false,
  });
  const neon = new THREE.Mesh(new THREE.PlaneGeometry(1.9, 0.72), neonMat);
  neon.position.set(7.15, 0.62, 2.55);
  neon.rotation.y = -0.42;
  neon.renderOrder = 1;
  scene.add(neon);

  // 5) 便签本旁的小闹钟：两个铃铛 + 一个指针盘，指针缓慢转
  const clock = new THREE.Group();
  clock.position.set(6.85, 0, 0.72);
  scene.add(clock);
  const clockBody = new THREE.Mesh(
    new THREE.CylinderGeometry(0.22, 0.22, 0.1, 24),
    new THREE.MeshStandardMaterial({ color: 0xf26b4e, roughness: 0.5, metalness: 0.2 }),
  );
  clockBody.rotation.x = Math.PI / 2;
  clockBody.position.y = 0.24;
  clockBody.castShadow = true;
  clock.add(clockBody);
  const clockFace = new THREE.Mesh(
    new THREE.CircleGeometry(0.18, 24),
    new THREE.MeshStandardMaterial({ color: 0xfff8ec, roughness: 0.6 }),
  );
  clockFace.position.set(0, 0.24, 0.052);
  clock.add(clockFace);
  const clockHand = new THREE.Mesh(
    new THREE.BoxGeometry(0.012, 0.14, 0.004),
    new THREE.MeshBasicMaterial({ color: 0x3a2e25, toneMapped: false }),
  );
  clockHand.position.set(0, 0.3, 0.056);
  clock.add(clockHand);
  for (const sx of [-1, 1] as const) {
    const bell = new THREE.Mesh(
      new THREE.SphereGeometry(0.05, 12, 10),
      new THREE.MeshStandardMaterial({ color: 0xf2b64a, roughness: 0.35, metalness: 0.6 }),
    );
    bell.position.set(sx * 0.16, 0.42, 0);
    clock.add(bell);
  }

  // 6) 桌面右前角：一只键帽摆件（程序员桌上最经典的解压小物）
  const capKey = new THREE.Group();
  capKey.position.set(4.75, 0, 3.1);
  capKey.rotation.y = 0.42;
  scene.add(capKey);
  const capBody = new THREE.Mesh(
    new THREE.BoxGeometry(0.42, 0.26, 0.42),
    new THREE.MeshStandardMaterial({ color: 0xf6efe2, roughness: 0.42, metalness: 0.08 }),
  );
  capBody.position.y = 0.13;
  capBody.castShadow = true;
  capKey.add(capBody);
  const capTop = new THREE.Mesh(
    new THREE.BoxGeometry(0.32, 0.02, 0.32),
    new THREE.MeshStandardMaterial({ color: 0xe8dfce, roughness: 0.6 }),
  );
  capTop.position.y = 0.27;
  capKey.add(capTop);
  const capLetter = new THREE.Mesh(
    new THREE.PlaneGeometry(0.2, 0.2),
    new THREE.MeshStandardMaterial({ color: 0xe64a33, roughness: 0.5, transparent: true, opacity: 0.0 }),
  );
  capLetter.rotation.x = -Math.PI / 2;
  capLetter.position.y = 0.283;
  capKey.add(capLetter);

  // 7) 显示器之间缠着的 Type-C 线：三节折线，有个小弯，暗示桌上全是线
  const cableMat = new THREE.MeshStandardMaterial({ color: 0x2b2a2e, roughness: 0.7, metalness: 0.1 });
  // 沿两块显示器的底座后方绕过去：只走桌面，不进笔记本/杯子的地盘
  const cablePts = [
    new THREE.Vector3(-6.2, 0.03, -0.75),
    new THREE.Vector3(-4.2, 0.03, -1.05),
    new THREE.Vector3(-1.2, 0.03, -1.25),
    new THREE.Vector3(1.2, 0.03, -1.25),
    new THREE.Vector3(4.2, 0.03, -1.05),
    new THREE.Vector3(6.2, 0.03, -0.75),
  ];
  cablePts.slice(0, -1).forEach((p, i) => {
    const q = cablePts[i + 1];
    const len = p.distanceTo(q);
    const seg = new THREE.Mesh(new THREE.CylinderGeometry(0.022, 0.022, len, 8), cableMat);
    seg.position.copy(p).add(q).multiplyScalar(0.5);
    seg.quaternion.setFromUnitVectors(new THREE.Vector3(0, 1, 0), q.clone().sub(p).normalize());
    seg.castShadow = true;
    scene.add(seg);
  });

  // 8) 左前的贴纸角：一张歪着贴的「V」品牌贴纸，纸质材质
  const sticker = new THREE.Mesh(
    new THREE.PlaneGeometry(0.62, 0.62),
    new THREE.MeshStandardMaterial({
      map: toTexture(drawStickerTexture(), maxAniso),
      transparent: true,
      roughness: 0.85,
      metalness: 0,
    }),
  );
  sticker.rotation.x = -Math.PI / 2;
  sticker.rotation.z = 0.24;
  sticker.position.set(-6.35, 0.004, 3.05);
  sticker.renderOrder = 1;
  scene.add(sticker);

  // 9) 一杯冰美式的吸管 + 杯身，和马克杯形成大小对比
  const sodaGroup = new THREE.Group();
  sodaGroup.position.set(3.55, 0, 1.85);
  scene.add(sodaGroup);
  const sodaCup = new THREE.Mesh(
    new THREE.CylinderGeometry(0.2, 0.16, 0.62, 24),
    new THREE.MeshStandardMaterial({
      color: 0xe9ddc6,
      transparent: true,
      opacity: 0.55,
      roughness: 0.18,
      metalness: 0.05,
    }),
  );
  sodaCup.position.y = 0.31;
  sodaGroup.add(sodaCup);
  const sodaFill = new THREE.Mesh(
    new THREE.CylinderGeometry(0.185, 0.15, 0.42, 24),
    new THREE.MeshStandardMaterial({ color: 0x8a4b28, roughness: 0.3, metalness: 0.05 }),
  );
  sodaFill.position.y = 0.23;
  sodaGroup.add(sodaFill);
  const straw = new THREE.Mesh(
    new THREE.CylinderGeometry(0.022, 0.022, 0.9, 10),
    new THREE.MeshStandardMaterial({ color: 0xf26b4e, roughness: 0.5 }),
  );
  straw.position.set(0.06, 0.55, 0.02);
  straw.rotation.z = 0.16;
  straw.castShadow = true;
  sodaGroup.add(straw);

  // 10) 键盘左上角一张便签贴：写着一行待办，纸质 + 微微翘边
  const miniNote = new THREE.Mesh(
    new THREE.PlaneGeometry(0.72, 0.72),
    new THREE.MeshStandardMaterial({
      map: toTexture(drawMiniNoteTexture(), maxAniso),
      transparent: true,
      roughness: 0.92,
      metalness: 0,
    }),
  );
  miniNote.rotation.x = -Math.PI / 2;
  miniNote.rotation.z = 0.26;
  // 放在笔记本左侧的桌垫上，和马克杯、手办构成左前角的「生活区」
  miniNote.position.set(-3.62, 0.026, 1.05);
  miniNote.renderOrder = 2;
  scene.add(miniNote);

  /* 飞行窗口与提示 */
  const [flyerCanvas, flyerCtx] = makeCanvas(1400, 844);
  paintSession(flyerCtx, 1400, 844, MAC_IDLE_PROGRESS, true);
  const terminalTex = toTexture(flyerCanvas, maxAniso);
  const flyer = new THREE.Mesh(
    new THREE.PlaneGeometry(1, 1),
    new THREE.MeshBasicMaterial({
      map: terminalTex,
      transparent: true,
      depthWrite: false,
      toneMapped: false,
    }),
  );
  flyer.renderOrder = 10;
  flyer.visible = false;
  scene.add(flyer);

  const highlight = new THREE.Mesh(
    new THREE.PlaneGeometry(1, 1),
    new THREE.MeshBasicMaterial({
      map: toTexture(drawHighlightTexture(), maxAniso),
      transparent: true,
      depthWrite: false,
      toneMapped: false,
    }),
  );
  highlight.renderOrder = 9;
  highlight.visible = false;
  scene.add(highlight);

  const keycap = new THREE.Mesh(
    new THREE.PlaneGeometry(1, 1),
    new THREE.MeshBasicMaterial({
      map: toTexture(drawKeycapTexture(), maxAniso),
      transparent: true,
      depthWrite: false,
      toneMapped: false,
    }),
  );
  keycap.scale.set(1.02, 0.75, 1);
  keycap.position.set(0, 3.92, 1.62);
  keycap.rotation.set(-0.06, 0, 0.02);
  keycap.renderOrder = 11;
  keycap.visible = false;
  scene.add(keycap);

  const cursor = new THREE.Mesh(
    new THREE.PlaneGeometry(0.2, 0.27),
    new THREE.MeshBasicMaterial({
      map: toTexture(drawCursorTexture(), maxAniso),
      transparent: true,
      depthWrite: false,
      toneMapped: false,
    }),
  );
  cursor.renderOrder = 8;
  cursor.visible = false;
  scene.add(cursor);

  // 选中格：左副屏第二行中间
  const selectedTile = monitorL.tiles[4];
  const selectedTileW = monitorL.tileW;
  const selectedTileH = monitorL.tileH;

  scene.updateMatrixWorld(true);
  const restPose = readPose(selectedTile.group);
  const landPose = readPose(macScreen);
  // 飞行窗口稍微浮在屏幕前，避免 z-fighting
  const normal = new THREE.Vector3(0, 0, 1).applyQuaternion(landPose.quat);
  landPose.pos.addScaledVector(normal, 0.012);

  // 飞行窗口的几何是 unit plane：1×1 面片，world scale 就是屏幕上的实际尺寸。
  // restPose.scale 是副屏格子尺寸，landPose.scale 是笔记本整屏——movePose
  // 在这两者之间插值，所以窗口会「长大」而不是先缩成小块再膨胀。
  const flyerUnitX = restPose.scale.x;
  const flyerUnitY = restPose.scale.y;
  flyer.scale.set(flyerUnitX, flyerUnitY, 1);

  const restHighlightPos = restPose.pos.clone().addScaledVector(
    new THREE.Vector3(0, 0, 1).applyQuaternion(restPose.quat),
    0.01,
  );

  /* ---------------------------------- 时间轴 ---------------------------------- */

  let manual = false;
  let manualTime = 0;
  let elapsedOffset = 0;
  let lastFlyerPaint = -1;
  let lastKeyboardSignature = '';
  let keyboardAnimated = false;

  /**
   * 键盘高亮必须和屏幕上的交互一一对应，不能随机闪：
   *  - 输入条逐字打字：每 ~40ms 亮一个真实的字符键，按一下松一下；
   *  - 敲完最后一下 → 亮 Enter（提交）；
   *  - 落地后退回副屏 → Control + Q 同时按下、同时松开，和 ⌃Q 键帽同步。
   *
   * 返回单个键：键帽画面的「按下」状态有独立的短脉冲节奏，避免整块
   * 键盘长时间亮着看起来像卡住。
   */
  function keyboardKeys(t: number, progress: number): Set<string> {
    const keys = new Set<string>();
    const typed = CLI_TYPED;
    const span = TYPE_END - TYPE_START;

    // 直接用「屏幕上已经出现了几个字符」驱动：高亮的永远是屏幕上最新
    // 落下的那一个，屏幕与手指永远不会错拍。
    const n = onScreenTypedCount(progress);
    if (n > 0 && n < typed.length) {
      const ch = typed[n - 1];
      if (ch === '&') {
        keys.add('7');
        keys.add('Shift');
      } else if (ch === ' ') {
        keys.add(' ');
      } else {
        keys.add(ch.toLowerCase());
      }
    } else if (n >= typed.length && progress < TYPE_END + (span / typed.length) * 2.2) {
      // 打完最后一下：只在这一个短脉冲里按 Enter，然后彻底松手。
      // 之前的实现会让 Enter 一直以 10Hz 闪烁，看起来像键盘卡住了。
      keys.add('Enter');
    }

    // ⌃Q 返回：和键帽提示同一个按下窗口，短脉冲而不是常亮。
    const qPress = HERO_SCENE.phases.back[0] - 0.34;
    const qWindow = 0.22;
    if (t >= qPress && t < qPress + qWindow) {
      const pulse = Math.sin(clamp01((t - qPress) / qWindow) * Math.PI);
      if (pulse > 0.02) {
        keys.add('Control');
        keys.add('q');
      }
    }
    return keys;
  }

  const rollAxis = new THREE.Vector3(0, 0, 1);
  const rollQuat = new THREE.Quaternion();

  /**
   * 窗口真正在空间里「搬家」：先抬离屏幕（沿法线），再沿一条平滑的
   * 三次贝塞尔曲线汇入主屏，最后贴合。姿态用四元数 slerp，缩放同步渐变；
   * 不再有夸张的抛物线，避免看起来像纸片乱飞。
   */
  const moveNormal = new THREE.Vector3();
  const nFrom = new THREE.Vector3();
  const nTo = new THREE.Vector3();
  const arch = new THREE.Vector3();

  /**
   * 窗口在空间里搬家。之前是一条高高的贝塞尔弧线，窗口会先「腾空」再俯冲
   * 下来，在 26° 透视里看着像一块飘起来的黑板；这里改成：位置在两端之间
   * 直线插值，只叠一点点沿屏幕法线的前移 + 很小的上拱，窗口基本是在两块
   * 屏之间「滑」过去。缩放沿用同一条缓动曲线，落地前刚好长到整屏。
   */
  function movePose(from: Pose, to: Pose, p: number, lift: number) {
    const e = easeInOutCubic(p);
    nFrom.set(0, 0, 1).applyQuaternion(from.quat);
    nTo.set(0, 0, 1).applyQuaternion(to.quat);
    // 两个屏幕法线方向差得不多（都是朝观众），直接归一化相加求平均朝向
    moveNormal.copy(nFrom).add(nTo).normalize();

    const bow = Math.sin(Math.PI * e);
    arch.set(0, bow * lift * 0.22, 0);
    flyer.position
      .copy(from.pos)
      .lerp(to.pos, e)
      .addScaledVector(moveNormal, bow * lift)
      .add(arch);

    flyer.quaternion.slerpQuaternions(from.quat, to.quat, e);
    // 离开屏幕后只留极轻的侧倾，落地前归零
    flyer.quaternion.multiply(
      rollQuat.setFromAxisAngle(rollAxis, Math.sin(Math.PI * e) * 0.02),
    );

    // 生长曲线用和位移同一条缓动：起步时窗口还小、快到主屏才长满，
    // 不会出现「先长成整屏再慢慢挪过去」的观感。
    const sx = lerp(from.scale.x, to.scale.x, e);
    const sy = lerp(from.scale.y, to.scale.y, e);
    flyer.scale.set(sx, sy, 1);
  }

  function renderAt(time: number) {
    const { phases, cycle } = HERO_SCENE;
    const t = ((time % cycle) + cycle) % cycle;

    const flyerFlying =
      (t >= phases.fly[0] && t < phases.fly[1]) || (t >= phases.back[0] && t < phases.back[1]);
    const landed = t >= phases.fly[1] && t < phases.back[0];

    // 选中格高亮
    const selecting = t < phases.fly[0];
    highlight.visible = selecting;
    if (selecting) {
      const phase = t / phases.select[1];
      highlight.position.copy(restHighlightPos);
      highlight.quaternion.copy(restPose.quat);
      highlight.scale.set(selectedTileW * 1.05, selectedTileH * 1.05, 1);
      const pulse = 0.68 + 0.32 * Math.sin(phase * Math.PI * 2.4);
      (highlight.material as THREE.MeshBasicMaterial).opacity = pulse;
      // 被选中的窗口轻微呼吸，明确「就是这一格」
      const breathe = 1 + 0.018 * (0.5 + 0.5 * Math.sin(phase * Math.PI * 2.4));
      selectedTile.group.scale.set(breathe, breathe, 1);

      // 指针从格子右下角滑到窗口中心，点一下完成选择
      const approach = easeOutCubic(clamp01(phase / 0.72));
      const local = new THREE.Vector3(
        selectedTileW * (0.62 * (1 - approach) + 0.02),
        -selectedTileH * (0.55 * (1 - approach) - 0.02),
        0.02,
      );
      cursor.visible = true;
      cursor.position.copy(restPose.pos).add(local.applyQuaternion(restPose.quat));
      cursor.quaternion.copy(restPose.quat);
      const click = phase > 0.8 ? Math.sin(((phase - 0.8) / 0.2) * Math.PI) : 0;
      cursor.scale.setScalar(1 - click * 0.18);
    } else {
      selectedTile.group.scale.set(1, 1, 1);
      cursor.visible = false;
    }

    // 飞行窗口与占位格
    selectedTile.group.visible = !flyerFlying && !landed;
    flyer.visible = flyerFlying || landed;

    if (t >= phases.fly[0] && t < phases.fly[1]) {
      const p = clamp01((t - phases.fly[0]) / (phases.fly[1] - phases.fly[0]));
      movePose(restPose, landPose, p, 0.55);
    } else if (landed) {
      flyer.position.copy(landPose.pos);
      flyer.quaternion.copy(landPose.quat);
      // 刚落地时有一个很小的「回弹落定」
      const settle = clamp01((t - phases.fly[1]) / 0.18);
      const bounce = 1 + Math.sin(Math.PI * settle) * 0.022;
      flyer.scale.set(landPose.scale.x * bounce, landPose.scale.y * bounce, 1);
    } else if (t >= phases.back[0] && t < phases.back[1]) {
      const p = clamp01((t - phases.back[0]) / (phases.back[1] - phases.back[0]));
      movePose(landPose, restPose, p, 0.55);
    }

    // ⌃Q 键帽：落地后出现；按下窗口与 keyboardKeys 里的 Control+Q 完全同拍，
    // 键帽下沉和键盘高亮是同一个「按下去」的动作。
    const pressStart = phases.back[0] - 0.34;
    const pressDur = 0.22;
    const pressP = clamp01((t - pressStart) / pressDur);
    const pressing = t >= pressStart && t < pressStart + pressDur;
    const keyVisible = landed || (t >= phases.back[0] && t < phases.back[0] + 0.25);
    keycap.visible = keyVisible;
    if (keyVisible) {
      const lift = pressing ? Math.sin(pressP * Math.PI) : 0;
      keycap.scale.set(1.02 * (1 - lift * 0.12), 0.75 * (1 - lift * 0.12), 1);
      // 按住时键帽略向屏幕方向压下去，松开后弹回
      keycap.position.set(0, 3.92 - lift * 0.06, 1.62 - lift * 0.035);
      (keycap.material as THREE.MeshBasicMaterial).opacity =
        landed ? 1 : 1 - clamp01((t - phases.back[0]) / 0.25);
    }

    // 平铺窗口：日志匀速滚动 + working 状态点呼吸
    for (const tile of [...monitorL.tiles, ...monitorR.tiles]) {
      const base = (tile.spec.seed % 17) / 17;
      tile.log.offset.y = (base + t * tile.spec.speed) % 1;
      (tile.dot.material as THREE.MeshBasicMaterial).opacity =
        0.3 + 0.7 * (0.5 + 0.5 * Math.sin(t * 2.1 + tile.spec.seed * 0.37));
    }

    // 全屏会话按时间回放：起飞时接续副屏里的进度，落地后从打字一路推进到构建通过
    // 回放起点对齐 MacBook 屏幕上的「闲置态」（进度 0.22）：窗口飞出去时
    // 终端内容接着它离开时的样子继续，而不是突然跳回启动第一行。
    if (flyer.visible && Math.abs(t - lastFlyerPaint) > 0.085) {
      const travel = clamp01((t - phases.fly[0]) / (phases.hold[1] - phases.fly[0]));
      const progress = MAC_IDLE_PROGRESS + travel * (1 - MAC_IDLE_PROGRESS);
      paintSession(flyerCtx, 1400, 844, progress, true);
      terminalTex.needsUpdate = true;
      lastFlyerPaint = t;
    }

    // 键盘高亮跟随真实交互：打字 → Enter → ⌃Q 返回
    // 起飞时窗口还没落地，但屏幕上已经开始回放打字了——键盘从后撤阶段
    // 就该跟着亮，否则观众只看到屏幕在动、手却静止。
    const keyPressWindow = landed || (t >= phases.back[0] - 0.42 && t <= phases.back[0] + 0.18);
    if (keyPressWindow) {
      const travel = clamp01((t - phases.fly[0]) / (phases.hold[1] - phases.fly[0]));
      const progress = MAC_IDLE_PROGRESS + travel * (1 - MAC_IDLE_PROGRESS);
      const pressed = keyboardKeys(t, progress);
      const signature = [...pressed].sort().join(',');
      if (signature !== lastKeyboardSignature) {
        keyboardTex.image = drawKeyboardTexture(pressed);
        keyboardTex.needsUpdate = true;
        lastKeyboardSignature = signature;
        keyboardAnimated = true;
      }
    } else if (keyboardAnimated) {
      keyboardTex.image = drawKeyboardTexture();
      keyboardTex.needsUpdate = true;
      keyboardAnimated = false;
      lastKeyboardSignature = '';
    }

    // RGB 氛围灯：色相随时间缓慢流动，像真实灯带在呼吸
    const hueShift = (t * 0.03) % 1;
    const hueColor = new THREE.Color().setHSL(hueShift, 0.75, 0.62);
    for (const mat of rgbMats) mat.color.lerp(hueColor, 0.05);
    deskRgbTex.offset.x = (t * 0.02) % 1;

    // 咖啡蒸汽：三缕错相上升，边升边淡出
    const mugPos = mugGroup.position;
    steams.forEach((wisp, i) => {
      const phase = (t * 0.34 + i / 3) % 1;
      wisp.position.set(mugPos.x + Math.sin(phase * Math.PI * 2 + i) * 0.05, 0.5 + phase * 0.9, mugPos.z);
      wisp.rotation.z = Math.sin(phase * Math.PI * 2) * 0.12;
      wisp.scale.setScalar(0.7 + phase * 0.8);
      steamMats[i].opacity = Math.sin(phase * Math.PI) * 0.3;
    });

    // 手办底座灯环 + 呆毛：一个缓慢呼吸，一个轻摆
    (figRing.material as THREE.MeshBasicMaterial).opacity = 0.55 + 0.45 * (0.5 + 0.5 * Math.sin(t * 1.6));
    ahoge.rotation.z = -0.5 + Math.sin(t * 1.3) * 0.12;

    // 桌面小物：霓虹灯牌跟随 RGB 呼吸、猫耳耳机轻微点头、闹钟指针转圈
    neonMat.color.lerp(hueColor, 0.04);
    neonMat.opacity = 0.6 + 0.3 * (0.5 + 0.5 * Math.sin(t * 1.9));
    headset.rotation.z = Math.sin(t * 0.9) * 0.03;
    clockHand.rotation.z = -(t * 0.6) % (Math.PI * 2);

    // 键盘背光：亮度和键盘「有没有在打字」挂钩，指尖停下它也暗下去
    const kbActivity = keyboardAnimated ? 0.85 : 0.34;
    kbGlowMat.opacity = kbActivity + Math.sin(t * 6.5) * (keyboardAnimated ? 0.12 : 0.03);
    // RGB 灯条：与屏幕氛围灯同色，柔和的呼吸
    for (const m of rgbStrips) {
      m.color.lerp(hueColor, 0.06);
      m.opacity = 0.42 + 0.22 * (0.5 + 0.5 * Math.sin(t * 2.4));
    }

    // 极轻微的镜头呼吸，让静止画面也有纵深感
    camera.position.set(
      cameraBase.x + Math.sin(t * 0.21) * 0.055,
      cameraBase.y + Math.sin(t * 0.16) * 0.03,
      cameraBase.z,
    );
    camera.lookAt(lookTarget);

    renderer.render(scene, camera);
  }

  function fitCamera() {
    const w = canvas.clientWidth || 1;
    const h = canvas.clientHeight || 1;
    renderer.setSize(w, h, false);
    const aspect = w / h;
    camera.aspect = aspect;

    const vFov = THREE.MathUtils.degToRad(camera.fov);
    const halfW = DESK.width / 2 - 0.2;
    const halfH = 3.85;
    const distForWidth = halfW / (Math.tan(vFov / 2) * aspect);
    const distForHeight = halfH / Math.tan(vFov / 2);
    const dist = Math.max(distForWidth, distForHeight) * 1.02;

    cameraBase.set(0, 5.85, dist);
    camera.position.copy(cameraBase);
    camera.lookAt(lookTarget);
    camera.updateProjectionMatrix();
    renderer.render(scene, camera);
  }

  const reduced = reducedPref;

  let raf = 0;
  let running = false;
  let inView = true;
  let startedAt = performance.now();

  let stillTick = 0;
  function frame(now: number) {
    if (!running) return;
    raf = requestAnimationFrame(frame);
    if (!inView || document.hidden) return;
    if (reduced) {
      // 静态帧也留在渲染循环里，只是低频重画：完全不画的话，浏览器在
      // 首帧之后可能一直合成一张过期的画布（reduced-motion 截图实测
      // 出现「画面被放大裁掉一半」），低频重画既便宜又能让合成器跟上。
      if (++stillTick % 24 === 0) drawStill();
      return;
    }
    const t = manual ? manualTime : (now - startedAt) / 1000 + elapsedOffset;
    renderAt(t);
  }

  const observer = new ResizeObserver(() => {
    fitCamera();
    // 静态帧模式不会跑动画循环，尺寸变化后必须手动补一帧，否则画布
    // 会被拉伸到新尺寸（首屏在 reduced-motion 下曾因此被裁掉一半）。
    if (stillRendered && reduced) drawStill();
  });
  observer.observe(canvas);

  // 上下文丢失（切换显卡/后台标签页）后强制重绘一帧，避免首帧丢失后留下空白
  canvas.addEventListener('webglcontextlost', (event) => event.preventDefault());
  canvas.addEventListener('webglcontextrestored', () => fitCamera());

  const intersection = new IntersectionObserver(
    (entries) => {
      inView = entries.some((entry) => entry.isIntersecting);
    },
    { threshold: 0.05 },
  );
  intersection.observe(canvas);

  // reduced-motion 的静态帧只在真正渲染一次后「生效」。
  const drawStill = () => {
    fitCamera();
    renderAt(HERO_SCENE.phases.hold[0] + 1.2);
  };
  let stillRendered = false;

  function start() {
    if (reduced) {
      // 静态帧先画一版垫底，再启动低频渲染循环（见 frame()）：布局落定后
      // 循环里的重画会自动纠正当下尺寸，不留半截画面。
      drawStill();
      stillRendered = true;
      running = true;
      startedAt = performance.now();
      raf = requestAnimationFrame(frame);
      return;
    }
    if (running) return;
    running = true;
    startedAt = performance.now();
    elapsedOffset = 0;
    raf = requestAnimationFrame(frame);
  }

  function stop() {
    running = false;
    cancelAnimationFrame(raf);
  }

  function dispose() {
    stop();
    observer.disconnect();
    intersection.disconnect();
    const textures = new Set<THREE.Texture>();
    scene.traverse((obj) => {
      const mesh = obj as THREE.Mesh;
      if (mesh.geometry) mesh.geometry.dispose();
      const material = mesh.material as THREE.Material | THREE.Material[] | undefined;
      const mats = Array.isArray(material) ? material : material ? [material] : [];
      mats.forEach((m) => {
        const map = (m as THREE.MeshBasicMaterial).map;
        if (map) textures.add(map);
        m.dispose();
      });
    });
    textures.forEach((tex) => tex.dispose());
    envTex.dispose();
    pmrem.dispose();
    renderer.dispose();
  }

  fitCamera();

  if (import.meta.env.DEV) {
    (window as unknown as Record<string, unknown>).__vibeHeroDebug = {
      THREE,
      scene,
      camera,
      renderer,
      renderAt,
      state: () => ({ running, inView, manual, hidden: document.hidden }),
    };
  }

  return {
    start,
    stop,
    dispose,
    seek(seconds: number) {
      manual = true;
      manualTime = seconds;
      renderAt(seconds);
    },
  };
}
