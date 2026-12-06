/**
 * 首屏 3D 桌面场景：书桌上的一台 MacBook + 左右两块外接显示器。
 *
 * 场景叙事（11.6s 循环）：
 *   1. 两块副屏各铺 2×3 个平铺窗口，MacBook 屏幕上是一整块全屏窗口；
 *   2. 左副屏里的 claude 终端被选中（高亮脉冲）；
 *   3. 窗口脱离副屏，沿弧线飞向 MacBook，放大铺满整块屏幕；
 *   4. 停住展示结果，⌃Q 键帽提示「再按一次」；
 *   5. 窗口缩小飞回副屏原格，MacBook 恢复自己的全屏编辑器。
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
    select: [0, 1.25] as const,
    fly: [1.25, 3.1] as const,
    hold: [3.1, 7.85] as const,
    back: [7.85, 9.5] as const,
    idle: [9.5, 11.6] as const,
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
const MONO = '"SF Mono", "JetBrains Mono", Menlo, Consolas, monospace';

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
    ctx.fillText(entry.text, 16, i * lineH + lineH / 2 + 1);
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

  const grad = ctx.createLinearGradient(0, 0, W, H);
  grad.addColorStop(0, seed % 2 ? '#f8e9d2' : '#f6e2c6');
  grad.addColorStop(0.55, '#efd2ac');
  grad.addColorStop(1, '#e2bd93');
  ctx.fillStyle = grad;
  ctx.fillRect(0, 0, W, H);

  // 壁纸抽象色块
  ctx.fillStyle = 'rgba(255, 250, 240, 0.5)';
  ctx.beginPath();
  ctx.ellipse(W * 0.22, H * 0.28, W * 0.3, H * 0.3, -0.5, 0, Math.PI * 2);
  ctx.fill();
  ctx.fillStyle = 'rgba(242, 107, 78, 0.18)';
  ctx.beginPath();
  ctx.ellipse(W * 0.82, H * 0.78, W * 0.34, H * 0.32, 0.4, 0, Math.PI * 2);
  ctx.fill();
  ctx.fillStyle = 'rgba(255, 255, 255, 0.22)';
  ctx.beginPath();
  ctx.ellipse(W * 0.55, H * 0.1, W * 0.5, H * 0.18, 0.1, 0, Math.PI * 2);
  ctx.fill();

  // 菜单栏（窗口铺满时只露出顶部一条）
  ctx.fillStyle = 'rgba(255, 252, 246, 0.72)';
  ctx.fillRect(0, 0, W, 30);
  ctx.fillStyle = 'rgba(58,46,37,0.7)';
  ctx.beginPath();
  ctx.arc(22, 15, 5, 0, Math.PI * 2);
  ctx.fill();
  ctx.font = `600 13px ${SANS}`;
  ctx.fillText('Finder', 40, 20);
  ctx.fillText('文件', 100, 20);
  ctx.fillText('编辑', 136, 20);
  ctx.fillText('显示', 172, 20);
  for (let i = 0; i < 4; i++) {
    ctx.fillStyle = 'rgba(58,46,37,0.5)';
    ctx.fillRect(W - 34 - i * 20, 11, 10, 8);
  }

  return canvas;
}

/** MacBook 全屏窗口：Claude Code，菜单与导航都在左侧。 */
function drawMacScreenTexture(): HTMLCanvasElement {
  const W = 1400;
  const H = 844;
  const [canvas, ctx] = makeCanvas(W, H);
  paintSession(ctx, W, H, 1, false);
  return canvas;
}

/**
 * 画一块全屏的 Claude Code 会话。live=true 时按 progress 逐步「回放」：
 * 打字、流式回答、工具调用转圈、diff 逐行出现。
 * 菜单栏/会话导航全部在左侧，正文从左侧边栏右边开始。
 */
function paintSession(ctx: C2D, W: number, H: number, progress: number, live: boolean) {
  const SIDEBAR = 252;
  const NIGHT = '#191512';
  const PANEL = '#211c17';
  const LINE = 'rgba(255,246,232,0.08)';

  ctx.fillStyle = NIGHT;
  ctx.fillRect(0, 0, W, H);

  // ---------------- 左侧边栏（菜单 / 会话列表） ----------------
  ctx.fillStyle = '#14110e';
  ctx.fillRect(0, 0, SIDEBAR, H);
  ctx.fillStyle = LINE;
  ctx.fillRect(SIDEBAR - 1, 0, 1, H);

  // 品牌
  ctx.fillStyle = CORAL;
  roundRect(ctx, 26, 28, 38, 38, 11);
  ctx.fill();
  ctx.fillStyle = '#1b1512';
  ctx.font = `700 24px ${SANS}`;
  ctx.textAlign = 'center';
  ctx.fillText('V', 45, 54);
  ctx.textAlign = 'left';
  ctx.fillStyle = '#f7ead7';
  ctx.font = `700 25px ${SANS}`;
  ctx.fillText('Claude Code', 78, 55);

  ctx.fillStyle = '#8c7d6c';
  ctx.font = `500 16px ${SANS}`;
  ctx.fillText('vibe-focus · main', 28, 96);

  // 导航
  const nav = ['会话', '工具调用', 'Diff', '终端', '设置'];
  nav.forEach((label, i) => {
    const y = 128 + i * 48;
    if (i === 0) {
      roundRect(ctx, 18, y, SIDEBAR - 36, 38, 10);
      ctx.fillStyle = 'rgba(242,107,78,0.16)';
      ctx.fill();
      ctx.fillStyle = CORAL_SOFT;
      ctx.fillRect(18, y + 12, 3, 14);
    }
    ctx.beginPath();
    ctx.arc(40, y + 19, 5, 0, Math.PI * 2);
    ctx.fillStyle = i === 0 ? CORAL_SOFT : '#5f5347';
    ctx.fill();
    ctx.fillStyle = i === 0 ? '#f7ead7' : '#a59684';
    ctx.font = `${i === 0 ? 600 : 500} 17px ${SANS}`;
    ctx.fillText(label, 56, y + 25);
  });

  // 会话列表
  ctx.fillStyle = '#6d5f50';
  ctx.font = `600 13px ${SANS}`;
  ctx.fillText('最近的会话', 28, 402);
  const sessions = [
    ['重构窗口管理器', true],
    ['修复焦点竞态', false],
    ['补全 GridLayout', false],
    ['写 CHANGELOG', false],
    ['多屏坐标对齐', false],
  ] as const;
  sessions.forEach(([name, active], i) => {
    const y = 424 + i * 44;
    if (active) {
      roundRect(ctx, 16, y, SIDEBAR - 32, 36, 9);
      ctx.fillStyle = 'rgba(255,246,232,0.06)';
      ctx.fill();
    }
    ctx.beginPath();
    ctx.arc(30, y + 18, 4, 0, Math.PI * 2);
    ctx.fillStyle = active ? '#69c27a' : '#4e453b';
    ctx.fill();
    ctx.fillStyle = active ? '#f0e2cd' : '#9d8e7c';
    ctx.font = `${active ? 600 : 500} 16px ${SANS}`;
    ctx.fillText(name, 44, y + 24);
  });

  // 底部连接状态
  ctx.fillStyle = 'rgba(255,246,232,0.06)';
  roundRect(ctx, 18, H - 118, SIDEBAR - 36, 92, 12);
  ctx.fill();
  ctx.fillStyle = '#8fce7a';
  ctx.beginPath();
  ctx.arc(38, H - 86, 5, 0, Math.PI * 2);
  ctx.fill();
  ctx.fillStyle = '#cfc0aa';
  ctx.font = `500 15px ${SANS}`;
  ctx.fillText('已连接 · 本地', 52, H - 81);
  ctx.fillStyle = '#857665';
  ctx.font = `15px ${MONO}`;
  ctx.fillText('claude-opus-4.5', 36, H - 58);
  ctx.fillStyle = '#857665';
  ctx.fillText(`${(1.2 + progress * 1.6).toFixed(1)}k tokens`, 36, H - 38);

  // ---------------- 主区域 ----------------
  const x0 = SIDEBAR;
  const mainW = W - SIDEBAR;

  // 顶部面包屑
  ctx.fillStyle = '#1d1814';
  ctx.fillRect(x0, 0, mainW, 62);
  ctx.fillStyle = LINE;
  ctx.fillRect(x0, 61, mainW, 1);
  ctx.fillStyle = '#b9a992';
  ctx.font = `500 17px ${SANS}`;
  ctx.fillText('vibe-focus  /  FocusController.swift', x0 + 34, 39);

  // 右侧：模型 / ⌃Q 提示
  roundRect(ctx, W - 250, 16, 92, 30, 9);
  ctx.fillStyle = 'rgba(255,246,232,0.06)';
  ctx.fill();
  ctx.fillStyle = '#a59684';
  ctx.font = `500 14px ${SANS}`;
  ctx.textAlign = 'center';
  ctx.fillText('opus-4.5', W - 204, 36);
  ctx.textAlign = 'left';
  roundRect(ctx, W - 146, 16, 112, 30, 9);
  ctx.fillStyle = 'rgba(242,107,78,0.14)';
  ctx.fill();
  ctx.fillStyle = CORAL_SOFT;
  ctx.font = `600 14px ${SANS}`;
  ctx.textAlign = 'center';
  ctx.fillText('⌃Q 返回', W - 90, 36);
  ctx.textAlign = 'left';

  // 会话区
  const cx = x0 + 34;
  const cw = mainW - 68;
  let y = 96;

  // 用户消息
  roundRect(ctx, cx, y, cw, 92, 14);
  ctx.fillStyle = 'rgba(242,107,78,0.1)';
  ctx.fill();
  ctx.fillStyle = CORAL_SOFT;
  ctx.font = `600 15px ${SANS}`;
  ctx.fillText('你', cx + 22, y + 30);
  ctx.fillStyle = '#f0e2cd';
  ctx.font = `500 20px ${SANS}`;
  ctx.fillText('把副屏的 Claude 会话拉回主屏，接着把窗口焦点的重构做完。', cx + 22, y + 64);
  y += 120;

  // 助手流式回答
  ctx.fillStyle = '#8c7d6c';
  ctx.font = `600 14px ${SANS}`;
  ctx.fillText('CLAUDE', cx, y);
  y += 30;
  const answer = '我先读取现有的窗口管理器，确认焦点切换与多屏坐标的路径，然后拆出可复用的 FocusController，并在真实窗口上验证恢复逻辑。';
  const shown = live ? Math.floor(answer.length * Math.min(1, progress * 2.2)) : answer.length;
  ctx.fillStyle = '#e5d6bf';
  ctx.font = `500 20px ${SANS}`;
  // 简单按宽度折行
  let lineText = '';
  let lineY = y + 24;
  for (let i = 0; i < shown; i++) {
    const ch = answer[i];
    if (ctx.measureText(lineText + ch).width > cw - 30) {
      ctx.fillText(lineText, cx, lineY);
      lineText = '';
      lineY += 32;
    }
    lineText += ch;
  }
  if (lineText) ctx.fillText(lineText, cx, lineY);
  if (live && shown < answer.length) {
    ctx.fillStyle = CORAL;
    ctx.fillRect(cx + ctx.measureText(lineText).width + 3, lineY - 17, 10, 20);
  }
  y = lineY + 42;

  // 工具调用卡片
  const tools: Array<{ name: string; detail: string; done: number }> = [
    { name: 'Read', detail: 'WindowManager.swift · 118 行', done: 0.16 },
    { name: 'Edit', detail: 'FocusController.swift · +24 −7', done: 0.4 },
    { name: 'Bash', detail: 'swift build -c release', done: 0.72 },
  ];
  tools.forEach((tool) => {
    const finished = !live || progress > tool.done + 0.12;
    const started = !live || progress > tool.done;
    roundRect(ctx, cx, y, cw, 64, 12);
    ctx.fillStyle = PANEL;
    ctx.fill();
    ctx.strokeStyle = 'rgba(255,246,232,0.07)';
    ctx.lineWidth = 1;
    ctx.stroke();
    // 状态图标
    if (finished) {
      ctx.fillStyle = '#69c27a';
      ctx.beginPath();
      ctx.arc(cx + 30, y + 32, 11, 0, Math.PI * 2);
      ctx.fill();
      ctx.strokeStyle = '#14110e';
      ctx.lineWidth = 2.4;
      ctx.beginPath();
      ctx.moveTo(cx + 24.5, y + 32);
      ctx.lineTo(cx + 28.5, y + 36);
      ctx.lineTo(cx + 36, y + 27.5);
      ctx.stroke();
    } else {
      const spin = live ? (progress * 9) % 1 : 0;
      ctx.strokeStyle = started ? CORAL_SOFT : '#5f5347';
      ctx.lineWidth = 2.6;
      ctx.beginPath();
      ctx.arc(cx + 30, y + 32, 9, spin * Math.PI * 2, spin * Math.PI * 2 + Math.PI * 1.25);
      ctx.stroke();
    }
    ctx.fillStyle = '#b9a992';
    ctx.font = `600 15px ${SANS}`;
    ctx.fillText(tool.name, cx + 54, y + 27);
    ctx.fillStyle = '#8f8171';
    ctx.font = `500 14px ${SANS}`;
    ctx.fillText(tool.detail, cx + 54, y + 47);
    if (!started) {
      ctx.fillStyle = '#5f5347';
      ctx.font = `500 13px ${SANS}`;
      ctx.textAlign = 'right';
      ctx.fillText('排队中', cx + cw - 20, y + 36);
      ctx.textAlign = 'left';
    }
    y += 74;
  });

  // diff 卡片
  const diffStart = 0.46;
  const diffP = live ? clamp01((progress - diffStart) / 0.3) : 1;
  if (diffP > 0) {
    const diffH = 176;
    roundRect(ctx, cx, y, cw, diffH, 12);
    ctx.fillStyle = '#1b1611';
    ctx.fill();
    ctx.strokeStyle = 'rgba(242,107,78,0.28)';
    ctx.lineWidth = 1.4;
    ctx.stroke();
    ctx.fillStyle = '#8f8171';
    ctx.font = `600 13px ${SANS}`;
    ctx.fillText('FocusController.swift', cx + 20, y + 26);
    ctx.textAlign = 'right';
    ctx.fillStyle = '#69c27a';
    ctx.fillText('+24', cx + cw - 88, y + 26);
    ctx.fillStyle = '#e07a68';
    ctx.fillText('−7', cx + cw - 48, y + 26);
    ctx.textAlign = 'left';
    const diffLines: Array<[string, string, string]> = [
      [' ', ' func focus(_ win: Window) {', '#c4b49c'],
      ['+', '   store.save(win.frame)', '#7fc47a'],
      ['+', '   win.move(to: .mainDisplay)', '#7fc47a'],
      ['−', '   win.move(to: .display)', '#e07a68'],
      ['+', '   win.maximize()', '#7fc47a'],
    ];
    const rows = Math.ceil(diffP * diffLines.length);
    diffLines.slice(0, rows).forEach(([sign, text, color], i) => {
      ctx.fillStyle = sign === '+' ? 'rgba(105,194,122,0.1)' : sign === '−' ? 'rgba(224,122,104,0.1)' : 'transparent';
      ctx.fillRect(cx + 8, y + 38 + i * 26, cw - 16, 24);
      ctx.fillStyle = color;
      ctx.font = `500 15px ${MONO}`;
      ctx.fillText(sign + text, cx + 20, y + 56 + i * 26);
    });
    y += diffH + 16;
  }

  // 结果摘要
  if (!live || progress > 0.9) {
    ctx.fillStyle = '#8fce7a';
    ctx.font = `500 17px ${SANS}`;
    ctx.fillText('✓ 构建通过 · 0 errors · 14 tests passed', cx, y + 24);
    y += 46;
  }

  // ---------------- 底部输入条 ----------------
  const inputY = H - 112;
  roundRect(ctx, x0 + 24, inputY, mainW - 48, 66, 16);
  ctx.fillStyle = 'rgba(255,246,232,0.055)';
  ctx.fill();
  ctx.strokeStyle = 'rgba(242,107,78,0.34)';
  ctx.lineWidth = 1.5;
  ctx.stroke();

  const typedFull = '再把 ⌃Q 的精确恢复逻辑补上，并补一条测试。';
  const typed = live ? typedFull.slice(0, Math.floor(typedFull.length * clamp01(progress * 1.6))) : '';
  ctx.fillStyle = typed ? '#f0e2cd' : '#8f8171';
  ctx.font = `500 19px ${SANS}`;
  ctx.fillText(typed || '让 Claude 继续修改…', x0 + 48, inputY + 41);
  if (!typed) {
    ctx.fillStyle = CORAL;
    ctx.fillRect(x0 + 48, inputY + 24, 2, 24);
  } else {
    const tw = ctx.measureText(typed).width;
    const blink = Math.floor(progress * 14) % 2 === 0;
    if (!live || blink) {
      ctx.fillStyle = CORAL;
      ctx.fillRect(x0 + 51 + tw, inputY + 24, 10, 24);
    }
  }
  // 发送键
  roundRect(ctx, W - 108, inputY + 14, 46, 38, 10);
  ctx.fillStyle = CORAL;
  ctx.fill();
  ctx.fillStyle = '#1b1512';
  ctx.font = `700 20px ${SANS}`;
  ctx.textAlign = 'center';
  ctx.fillText('⏎', W - 85, inputY + 40);
  ctx.textAlign = 'left';

  // 底部状态行
  ctx.fillStyle = '#7d6f5f';
  ctx.font = `500 14px ${SANS}`;
  ctx.fillText('auto-accept edits on', x0 + 26, H - 22);
  ctx.textAlign = 'right';
  ctx.fillText(`1m ${String(12 + Math.floor(progress * 24)).padStart(2, '0')}s  ·  ${(1.2 + progress * 1.6).toFixed(1)}k tokens`, W - 26, H - 22);
  ctx.textAlign = 'left';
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

  const keyFill = (pressedKey: boolean) => (pressedKey ? '#e6866c' : '#2e2b28');
  const drawKey = (x: number, y: number, w: number, h: number, label: string, key?: string, small = false) => {
    const down = key ? pressed.has(key) : false;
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

  // 主键区（按 ANSI 布局近似）
  const rows: Array<Array<[string, number, string?]>> = [
    [
      ['~', 1], ['1', 1], ['2', 1], ['3', 1], ['4', 1], ['5', 1], ['6', 1], ['7', 1], ['8', 1],
      ['9', 1], ['0', 1], ['-', 1], ['=', 1], ['delete', 1.55, 'Backspace'],
    ],
    [
      ['tab', 1.55, 'Tab'], ['Q', 1, 'q'], ['W', 1, 'w'], ['E', 1, 'e'], ['R', 1, 'r'], ['T', 1, 't'],
      ['Y', 1, 'y'], ['U', 1, 'u'], ['I', 1, 'i'], ['O', 1, 'o'], ['P', 1, 'p'], ['[', 1], [']', 1], ['\\', 1.05],
    ],
    [
      ['caps', 1.8, 'CapsLock'], ['A', 1, 'a'], ['S', 1, 's'], ['D', 1, 'd'], ['F', 1, 'f'], ['G', 1, 'g'],
      ['H', 1, 'h'], ['J', 1, 'j'], ['K', 1, 'k'], ['L', 1, 'l'], [';', 1], ["'", 1], ['return', 1.8, 'Enter'],
    ],
    [
      ['shift', 2.35, 'Shift'], ['Z', 1, 'z'], ['X', 1, 'x'], ['C', 1, 'c'], ['V', 1, 'v'], ['B', 1, 'b'],
      ['N', 1, 'n'], ['M', 1, 'm'], [',', 1], ['.', 1], ['/', 1], ['shift', 2.35, 'ShiftRight'],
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

/** 便签本的封面。 */
function drawNotebookTexture(): HTMLCanvasElement {
  const W = 512;
  const H = 384;
  const [canvas, ctx] = makeCanvas(W, H);
  ctx.fillStyle = '#e8644c';
  ctx.fillRect(0, 0, W, H);

  // 布纹质感
  for (let i = 0; i < 260; i++) {
    const x = (i * 97) % W;
    const y = (i * 61) % H;
    ctx.fillStyle = i % 3 ? 'rgba(255,255,255,0.03)' : 'rgba(0,0,0,0.03)';
    ctx.fillRect(x, y, 2, 2);
  }
  // 书脊
  ctx.fillStyle = 'rgba(60, 20, 12, 0.22)';
  ctx.fillRect(0, 0, 26, H);
  // 中央压印标记
  ctx.strokeStyle = 'rgba(255, 246, 232, 0.24)';
  ctx.lineWidth = 5;
  ctx.beginPath();
  ctx.arc(W / 2, H / 2, 92, 0, Math.PI * 2);
  ctx.stroke();
  ctx.fillStyle = 'rgba(255, 246, 232, 0.5)';
  ctx.font = `600 30px ${SANS}`;
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.fillText('VIBE', W / 2, H / 2 + 2);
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
  const renderer = new THREE.WebGLRenderer({
    canvas,
    antialias: true,
    alpha: true,
    powerPreference: 'high-performance',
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
  const standMat = new THREE.MeshStandardMaterial({ color: 0x5d564e, roughness: 0.5, metalness: 0.45 });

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

  const macScreen = new THREE.Mesh(
    new THREE.PlaneGeometry(1, 1),
    screenMat(toTexture(drawMacScreenTexture(), maxAniso)),
  );
  macScreen.scale.set(MAC_SCREEN.width, MAC_SCREEN.height, 1);
  macScreen.position.set(0, MAC.lidH / 2 + 0.02, 0.065);
  macScreen.renderOrder = 2;
  lid.add(macScreen);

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

  /* 飞行窗口与提示 */
  const [flyerCanvas, flyerCtx] = makeCanvas(1400, 844);
  paintSession(flyerCtx, 1400, 844, 0.08, true);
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
  keycap.scale.set(1.15, 0.84, 1);
  keycap.position.set(0, 4.02, 2.7);
  keycap.rotation.set(-0.04, 0, 0.02);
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

  const restHighlightPos = restPose.pos.clone().addScaledVector(
    new THREE.Vector3(0, 0, 1).applyQuaternion(restPose.quat),
    0.01,
  );

  /* ---------------------------------- 时间轴 ---------------------------------- */

  let manual = false;
  let manualTime = 0;
  let elapsedOffset = 0;
  let lastFlyerPaint = -1;
  let lastKeyboardPaint = -1;
  let keyboardAnimated = false;

  /** 落地后键盘上「正在打字」的键位，让全屏会话看起来是活的。 */
  function typingKeys(t: number): Set<string> {
    const seq = 'claudecodefocuscontroller';
    const keys = new Set<string>([seq[Math.floor(t * 6) % seq.length]]);
    if (Math.floor(t * 2) % 3 === 0) keys.add('Shift');
    if (Math.floor(t * 2) % 3 === 1) keys.add('Meta');
    if (Math.floor(t * 1.4) % 4 === 0) keys.add('Enter');
    if (Math.floor(t * 3) % 5 === 0) keys.add(' ');
    return keys;
  }

  const rollAxis = new THREE.Vector3(0, 0, 1);
  const rollQuat = new THREE.Quaternion();

  function applyPose(from: Pose, to: Pose, p: number, arc: number) {
    const e = easeInOutCubic(p);
    flyer.position.lerpVectors(from.pos, to.pos, e);
    flyer.position.y += Math.sin(Math.PI * e) * arc;
    flyer.position.z += Math.sin(Math.PI * e) * arc * 0.55;
    flyer.quaternion.slerpQuaternions(from.quat, to.quat, e);
    // 飞行中轻微侧倾，像一张被拎起来的纸片
    flyer.quaternion.multiply(rollQuat.setFromAxisAngle(rollAxis, Math.sin(Math.PI * e) * 0.05));
    flyer.scale.set(lerp(from.scale.x, to.scale.x, e), lerp(from.scale.y, to.scale.y, e), 1);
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
      applyPose(restPose, landPose, p, 1.65);
    } else if (landed) {
      flyer.position.copy(landPose.pos);
      flyer.quaternion.copy(landPose.quat);
      // 刚落地时有一个很小的「回弹落定」
      const settle = clamp01((t - phases.fly[1]) / 0.18);
      const bounce = 1 + Math.sin(Math.PI * settle) * 0.022;
      flyer.scale.set(landPose.scale.x * bounce, landPose.scale.y * bounce, 1);
    } else if (t >= phases.back[0] && t < phases.back[1]) {
      const p = clamp01((t - phases.back[0]) / (phases.back[1] - phases.back[0]));
      applyPose(landPose, restPose, easeInOutCubic(p), 1.65);
    }

    // ⌃Q 键帽：落地后出现，按键前轻弹一下
    const keyVisible = landed || (t >= phases.back[0] && t < phases.back[0] + 0.25);
    keycap.visible = keyVisible;
    if (keyVisible) {
      let s = 1;
      const backP = t - (phases.back[0] - 0.45);
      if (t < phases.back[0] && backP > 0) {
        const press = Math.sin((backP / 0.45) * Math.PI);
        s = 1 - press * 0.12;
      }
      keycap.scale.set(1.15 * s, 0.84 * s, 1);
      (keycap.material as THREE.MeshBasicMaterial).opacity = landed ? 1 : 1 - clamp01((t - phases.back[0]) / 0.25);
    }

    // 平铺窗口：日志匀速滚动 + working 状态点呼吸
    for (const tile of [...monitorL.tiles, ...monitorR.tiles]) {
      const base = (tile.spec.seed % 17) / 17;
      tile.log.offset.y = (base + t * tile.spec.speed) % 1;
      (tile.dot.material as THREE.MeshBasicMaterial).opacity =
        0.3 + 0.7 * (0.5 + 0.5 * Math.sin(t * 2.1 + tile.spec.seed * 0.37));
    }

    // 全屏会话按时间回放：打字、流式回答、工具调用
    if (flyer.visible && Math.abs(t - lastFlyerPaint) > 0.085) {
      const progress = clamp01(
        (t - phases.fly[0] + 0.75) / (phases.hold[1] - phases.fly[0] + 0.75),
      );
      paintSession(flyerCtx, 1400, 844, progress, true);
      terminalTex.needsUpdate = true;
      lastFlyerPaint = t;
    }

    // 落地期间键盘按键跟着会话走，像是用户正在交互
    if (landed) {
      if (Math.abs(t - lastKeyboardPaint) > 0.14) {
        keyboardTex.image = drawKeyboardTexture(typingKeys(t));
        keyboardTex.needsUpdate = true;
        lastKeyboardPaint = t;
        keyboardAnimated = true;
      }
    } else if (keyboardAnimated) {
      keyboardTex.image = drawKeyboardTexture();
      keyboardTex.needsUpdate = true;
      keyboardAnimated = false;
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

  const reduced = options.reducedMotion ?? window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  let raf = 0;
  let running = false;
  let inView = true;
  let startedAt = performance.now();

  function frame(now: number) {
    if (!running) return;
    raf = requestAnimationFrame(frame);
    if (!inView || document.hidden) return;
    const t = manual ? manualTime : (now - startedAt) / 1000 + elapsedOffset;
    renderAt(t);
  }

  const observer = new ResizeObserver(() => fitCamera());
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

  function start() {
    if (reduced) {
      fitCamera();
      renderAt(HERO_SCENE.phases.hold[0] + 1.2);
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
