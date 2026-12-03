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

/* ---------------------------------- 窗口纹理 ---------------------------------- */

type TileKind = 'term' | 'doc' | 'code' | 'browser' | 'claude';

interface TileSpec {
  kind: TileKind;
  title: string;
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

/** 平铺窗口贴图：2×3 网格里的单格。 */
function drawWindowTile(spec: TileSpec): HTMLCanvasElement {
  const W = 420;
  const H = 338;
  const r = 16;
  const [canvas, ctx] = makeCanvas(W, H);
  const dark = spec.kind === 'term' || spec.kind === 'claude';
  const body = dark ? (spec.kind === 'claude' ? '#221c18' : '#26211d') : '#fbf8f2';

  ctx.save();
  ctx.shadowColor = 'rgba(48, 32, 18, 0.42)';
  ctx.shadowBlur = 16;
  ctx.shadowOffsetY = 7;
  roundRect(ctx, 8, 8, W - 16, H - 16, r);
  ctx.fillStyle = body;
  ctx.fill();
  ctx.restore();

  roundRect(ctx, 8, 8, W - 16, H - 16, r);
  ctx.save();
  ctx.clip();

  // 标题栏
  const barH = 34;
  ctx.fillStyle = dark ? 'rgba(255,255,255,0.05)' : '#f1e9dc';
  ctx.fillRect(8, 8, W - 16, barH);
  drawTrafficLights(ctx, 26, 8 + barH / 2, 5.5);
  ctx.fillStyle = dark ? 'rgba(255,246,232,0.62)' : 'rgba(58,46,37,0.62)';
  ctx.font = `600 13px ${SANS}`;
  ctx.textAlign = 'center';
  ctx.fillText(spec.title, W / 2, 8 + barH / 2 + 4.5);
  ctx.textAlign = 'left';

  const top = 8 + barH;
  if (spec.kind === 'claude') {
    // 选中窗口：coral 边框 + 真实终端输出
    ctx.strokeStyle = 'rgba(242,107,78,0.85)';
    ctx.lineWidth = 2.5;
    roundRect(ctx, 9.5, 9.5, W - 19, H - 19, r - 1);
    ctx.stroke();
    const lines = [
      ['$', ' claude "重构这个模块"', CORAL_SOFT],
      ['✓', ' 分析完成 · 12 个文件', '#8fce7a'],
      ['→', ' 重构 WindowManager.swift', '#e8c9a2'],
      ['→', ' 补全 FocusController.swift', '#e8c9a2'],
      ['✓', ' 构建通过 · 0 errors', '#8fce7a'],
      ['>', ' 等待下一条指令', '#9c8d7c'],
    ];
    ctx.textBaseline = 'middle';
    lines.forEach(([sym, text, color], i) => {
      ctx.font = `${i === 0 ? '600 17px' : '15px'} ${MONO}`;
      ctx.fillStyle = String(color);
      ctx.fillText(String(sym) + text, 26, top + 40 + i * 38);
    });
    ctx.fillStyle = CORAL;
    ctx.fillRect(26, top + 40 + 6 * 38 - 9, 9, 19);
  } else if (spec.kind === 'term') {
    const lines = [
      ['❯', ' npm run dev', '#8fce7a'],
      ['', '  VITE v6.0.5  ready in 312 ms', '#9c8d7c'],
      ['', '  ➜  Local: http://localhost:5173/', '#e8c9a2'],
      ['❯', ' git status', '#8fce7a'],
      ['', '  modified: FocusController.swift', '#9c8d7c'],
    ];
    ctx.textBaseline = 'middle';
    lines.forEach(([sym, text, color], i) => {
      ctx.font = `14px ${MONO}`;
      ctx.fillStyle = String(color);
      ctx.fillText(String(sym) + text, 24, top + 34 + i * 36);
    });
  } else if (spec.kind === 'code') {
    const lines: Array<Array<[string, string]>> = [
      [['import ', '#b4533f'], ['AppKit', INK]],
      [['final class ', '#b4533f'], ['FocusController {', INK]],
      [['  func ', '#b4533f'], ['focus(win: Window) {', INK]],
      [['    move(win, to: .main)', '#7c6f5f']],
      [['  }', '#7c6f5f']],
      [['}', '#7c6f5f']],
    ];
    ctx.textBaseline = 'middle';
    lines.forEach((tokens, i) => {
      let x = 26;
      ctx.font = `15px ${MONO}`;
      tokens.forEach(([text, color]) => {
        ctx.fillStyle = color;
        ctx.fillText(text, x, top + 36 + i * 36);
        x += ctx.measureText(text).width;
      });
    });
  } else if (spec.kind === 'doc') {
    ctx.fillStyle = '#e5dccb';
    ctx.fillRect(24, top + 22, 190, 16);
    ctx.fillStyle = '#dad0bd';
    const widths = [300, 344, 320, 250, 330, 290, 210];
    widths.forEach((w, i) => ctx.fillRect(24, top + 58 + i * 27, w, 10));
  } else {
    // browser
    ctx.fillStyle = '#f4ead9';
    ctx.fillRect(24, top + 20, W - 48, 104);
    ctx.fillStyle = 'rgba(242,107,78,0.28)';
    ctx.beginPath();
    ctx.arc(W - 96, top + 74, 46, 0, Math.PI * 2);
    ctx.fill();
    ctx.fillStyle = '#3a2e25';
    ctx.fillRect(40, top + 42, 150, 14);
    ctx.fillStyle = '#c9bfae';
    const widths = [W - 96, W - 150, W - 120, W - 210];
    widths.forEach((w, i) => ctx.fillRect(24, top + 146 + i * 27, w, 10));
  }

  ctx.restore();
  return canvas;
}

/** 外接显示器的桌面底图：壁纸 + 菜单栏 + Dock。 */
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

  // 菜单栏
  ctx.fillStyle = 'rgba(255, 252, 246, 0.72)';
  ctx.fillRect(0, 0, W, 26);
  ctx.fillStyle = 'rgba(58,46,37,0.7)';
  ctx.beginPath();
  ctx.arc(22, 13, 5, 0, Math.PI * 2);
  ctx.fill();
  ctx.font = `600 12px ${SANS}`;
  ctx.fillText('Finder', 40, 17);
  ctx.fillText('文件', 96, 17);
  ctx.fillText('编辑', 130, 17);
  ctx.fillText('显示', 164, 17);
  for (let i = 0; i < 4; i++) {
    ctx.fillStyle = 'rgba(58,46,37,0.5)';
    ctx.fillRect(W - 32 - i * 18, 10, 9, 7);
  }

  // Dock
  ctx.save();
  ctx.shadowColor = 'rgba(60,40,20,0.25)';
  ctx.shadowBlur = 18;
  ctx.shadowOffsetY = 6;
  roundRect(ctx, W / 2 - 250, H - 66, 500, 52, 18);
  ctx.fillStyle = 'rgba(255, 252, 246, 0.62)';
  ctx.fill();
  ctx.restore();
  const icons = ['#e64a33', '#f2b64a', '#69c27a', '#7aa7e8', '#b48ae6', '#f28f4a', '#5fc4c9'];
  icons.forEach((color, i) => {
    roundRect(ctx, W / 2 - 228 + i * 64, H - 56, 40, 40, 10);
    ctx.fillStyle = color;
    ctx.fill();
    ctx.fillStyle = 'rgba(255,255,255,0.35)';
    roundRect(ctx, W / 2 - 228 + i * 64 + 6, H - 50, 28, 12, 5);
    ctx.fill();
  });

  return canvas;
}

/** MacBook 全屏窗口：Swift 编辑器。 */
function drawMacScreenTexture(): HTMLCanvasElement {
  const W = 1400;
  const H = 844;
  const [canvas, ctx] = makeCanvas(W, H);

  ctx.fillStyle = '#fbf8f2';
  ctx.fillRect(0, 0, W, H);

  // 窗口标题栏
  ctx.fillStyle = '#f2ebdf';
  ctx.fillRect(0, 0, W, 74);
  drawTrafficLights(ctx, 34, 37, 10);
  ctx.fillStyle = 'rgba(58,46,37,0.72)';
  ctx.font = `600 25px ${SANS}`;
  ctx.textAlign = 'center';
  ctx.fillText('main.swift — vibe-focus', W / 2, 46);
  ctx.textAlign = 'left';

  // 行号栏
  ctx.fillStyle = '#f6f1e8';
  ctx.fillRect(0, 74, 92, H - 74);
  ctx.fillStyle = 'rgba(58,46,37,0.32)';
  ctx.font = `22px ${MONO}`;
  for (let i = 0; i < 13; i++) {
    ctx.fillText(String(i + 1).padStart(2, ' '), 34, 150 + i * 54);
  }

  const code: Array<Array<[string, string]>> = [
    [['import ', '#b4533f'], ['AppKit', INK]],
    [],
    [['final class ', '#b4533f'], ['FocusController {', INK]],
    [['  let ', '#b4533f'], ['store = ', INK], ['FrameStore', '#2f7d8a'], ['()', INK]],
    [],
    [['  func ', '#b4533f'], ['focus(', INK], ['_ win: ', INK], ['Window', '#2f7d8a'], [') {', INK]],
    [['    store.', INK], ['save', '#2f7d8a'], ['(win.frame)', INK]],
    [['    win.', INK], ['move', '#2f7d8a'], ['(to: .main)', INK]],
    [['    win.', INK], ['maximize', '#2f7d8a'], ['()', INK]],
    [['  }', INK]],
    [],
    [['  func ', '#b4533f'], ['restore', '#2f7d8a'], ['() {', INK]],
    [['    win.', INK], ['restore', '#2f7d8a'], ['(store.load())', INK]],
  ];
  code.forEach((tokens, i) => {
    let x = 126;
    ctx.font = `26px ${MONO}`;
    tokens.forEach(([text, color]) => {
      ctx.fillStyle = color;
      ctx.fillText(text, x, 150 + i * 54);
      x += ctx.measureText(text).width;
    });
  });

  // 底部状态条
  ctx.fillStyle = '#f2ebdf';
  ctx.fillRect(0, H - 46, W, 46);
  ctx.fillStyle = 'rgba(58,46,37,0.5)';
  ctx.font = `600 20px ${SANS}`;
  ctx.fillText('main.swift', 26, H - 16);
  ctx.textAlign = 'right';
  ctx.fillText('UTF-8 · Git: main · Swift 6', W - 26, H - 16);
  ctx.textAlign = 'left';

  return canvas;
}

/** 飞行窗口：宽屏比例的 claude 终端，落到 MacBook 后正好铺满。 */
function drawTerminalTexture(): HTMLCanvasElement {
  const W = 1400;
  const H = 844;
  const [canvas, ctx] = makeCanvas(W, H);

  ctx.fillStyle = '#221c18';
  ctx.fillRect(0, 0, W, H);

  // 标题栏
  ctx.fillStyle = '#2c2520';
  ctx.fillRect(0, 0, W, 78);
  drawTrafficLights(ctx, 34, 39, 10);
  ctx.fillStyle = 'rgba(255,246,232,0.72)';
  ctx.font = `600 26px ${SANS}`;
  ctx.textAlign = 'center';
  ctx.fillText('claude — 重构这个模块', W / 2, 49);
  ctx.textAlign = 'left';

  const lines: Array<[string, string, string]> = [
    ['$', ' claude "重构这个模块"', CORAL_SOFT],
    ['✓', ' 分析完成 · 12 个文件', '#8fce7a'],
    ['→', ' 重构 WindowManager.swift', '#e8c9a2'],
    ['→', ' 补全 FocusController.swift', '#e8c9a2'],
    ['✓', ' 构建通过 · 0 errors', '#8fce7a'],
    ['>', ' 等待下一条指令', '#9c8d7c'],
  ];
  ctx.textBaseline = 'middle';
  lines.forEach(([sym, text, color], i) => {
    ctx.font = `${i === 0 ? '600 32px' : '28px'} ${MONO}`;
    ctx.fillStyle = color;
    ctx.fillText(sym + text, 64, 178 + i * 74);
  });
  // 光标
  ctx.fillStyle = CORAL;
  const lastY = 178 + lines.length * 74;
  ctx.fillRect(64, lastY - 12, 16, 32);
  ctx.fillStyle = 'rgba(255,246,232,0.45)';
  ctx.font = `26px ${MONO}`;
  ctx.fillText('', 92, lastY);

  // 底部输入条
  roundRect(ctx, 52, H - 128, W - 104, 76, 18);
  ctx.fillStyle = 'rgba(255, 246, 232, 0.07)';
  ctx.fill();
  ctx.strokeStyle = 'rgba(242, 107, 78, 0.45)';
  ctx.lineWidth = 2;
  ctx.stroke();
  ctx.fillStyle = 'rgba(255,246,232,0.4)';
  ctx.font = `24px ${SANS}`;
  ctx.fillText('让 Claude 继续修改…', 86, H - 82);
  ctx.textAlign = 'right';
  ctx.fillStyle = CORAL_SOFT;
  ctx.font = `600 24px ${SANS}`;
  ctx.fillText('⏎', W - 86, H - 82);
  ctx.textAlign = 'left';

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

/** MacBook 键盘与触控板。 */
function drawKeyboardTexture(): HTMLCanvasElement {
  const W = 1200;
  const H = 780;
  const [canvas, ctx] = makeCanvas(W, H);

  ctx.fillStyle = '#cdc9c2';
  ctx.fillRect(0, 0, W, H);

  const cols = 14;
  const rows = 5;
  const keyW = 66;
  const keyH = 54;
  const gap = 8;
  const startX = (W - (cols * keyW + (cols - 1) * gap)) / 2;
  const startY = 60;
  for (let r = 0; r < rows; r++) {
    for (let c = 0; c < cols; c++) {
      if (r === rows - 1 && c > 2 && c < 11) continue; // 空格键位置
      roundRect(ctx, startX + c * (keyW + gap), startY + r * (keyH + gap), keyW, keyH, 8);
      ctx.fillStyle = '#2d2a27';
      ctx.fill();
      ctx.fillStyle = 'rgba(255,255,255,0.08)';
      roundRect(ctx, startX + c * (keyW + gap) + 4, startY + r * (keyH + gap) + 4, keyW - 8, 12, 6);
      ctx.fill();
    }
  }
  // 空格键
  roundRect(ctx, startX + 3 * (keyW + gap), startY + 4 * (keyH + gap), keyW * 8 + gap * 7, keyH, 8);
  ctx.fillStyle = '#2d2a27';
  ctx.fill();

  // 触控板
  ctx.save();
  ctx.shadowColor = 'rgba(90, 82, 70, 0.3)';
  ctx.shadowBlur = 14;
  ctx.shadowOffsetY = 4;
  roundRect(ctx, W / 2 - 220, H - 260, 440, 210, 20);
  ctx.fillStyle = '#d9d5ce';
  ctx.fill();
  ctx.restore();
  roundRect(ctx, W / 2 - 220, H - 260, 440, 210, 20);
  ctx.strokeStyle = 'rgba(120, 112, 100, 0.35)';
  ctx.lineWidth = 3;
  ctx.stroke();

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
  x: 4.35,
  z: -1.15,
  width: 5.2,
  height: 3.16,
  bezel: 0.15,
  centerY: 3.32,
};
const TILE = { cols: 3, rows: 2, gap: 0.07, marginX: 0.1, marginTop: 0.15, marginBottom: 0.2 };
const MAC = { width: 5.0, depth: 3.5, baseH: 0.16, lidH: 3.05, lidTilt: -0.19 };
const MAC_SCREEN = { width: 4.66, height: 2.8 };
const DESK = { width: 15.4, depth: 7.4, height: 0.42 };

interface MonitorHandle {
  group: THREE.Group;
  screen: THREE.Mesh;
  tiles: THREE.Mesh[];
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
  const lookTarget = new THREE.Vector3(0, 2.28, -0.4);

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
  const deskMat = new THREE.MeshStandardMaterial({ color: 0xe6d1ae, roughness: 0.82, metalness: 0.05 });
  const deskTopMat = new THREE.MeshStandardMaterial({
    map: toTexture(drawDeskTexture(), maxAniso),
    roughness: 0.72,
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

  function buildMonitor(side: -1 | 1): MonitorHandle {
    const group = new THREE.Group();
    group.position.set(side * MONITOR.x, 0, MONITOR.z);
    group.rotation.y = side * -0.2; // 屏幕朝中间转，形成自然的 V 型

    // 底座
    const base = new THREE.Mesh(
      new RoundedBoxGeometry(2.6, 0.12, 1.55, 3, 0.05),
      standMat,
    );
    base.position.y = 0.06;
    base.castShadow = true;
    base.receiveShadow = true;
    group.add(base);

    // 支架
    const neck = new THREE.Mesh(new RoundedBoxGeometry(0.5, 1.7, 0.28, 3, 0.06), standMat);
    neck.position.set(0, 0.95, 0.18);
    neck.castShadow = true;
    group.add(neck);

    // 屏体
    const body = new THREE.Mesh(
      new RoundedBoxGeometry(MONITOR.width, MONITOR.height, 0.16, 4, 0.06),
      bezelMat,
    );
    body.position.y = MONITOR.centerY;
    body.castShadow = true;
    body.receiveShadow = true;
    group.add(body);

    const screenW = MONITOR.width - MONITOR.bezel * 2;
    const screenH = MONITOR.height - MONITOR.bezel * 2;
    const screen = new THREE.Mesh(new THREE.PlaneGeometry(1, 1), screenMat(side < 0 ? desktopTexA : desktopTexB));
    screen.scale.set(screenW, screenH, 1);
    screen.position.set(0, MONITOR.centerY, 0.081);
    group.add(screen);

    // 屏幕下方的小指示灯
    const led = new THREE.Mesh(
      new THREE.CircleGeometry(0.02, 16),
      new THREE.MeshBasicMaterial({ color: 0xf26b4e, toneMapped: false }),
    );
    led.position.set(0, MONITOR.centerY - MONITOR.height / 2 + 0.07, 0.085);
    group.add(led);

    // 2×3 平铺窗口
    const specs: TileSpec[][] = side < 0
      ? [
          [
            { kind: 'doc', title: '需求文档.md' },
            { kind: 'term', title: 'zsh — 80×24' },
            { kind: 'code', title: 'WindowManager.swift' },
          ],
          [
            { kind: 'browser', title: 'docs.vibe-focus' },
            { kind: 'claude', title: 'claude' },
            { kind: 'doc', title: '发布清单.md' },
          ],
        ]
      : [
          [
            { kind: 'term', title: '构建日志' },
            { kind: 'code', title: 'FocusController.swift' },
            { kind: 'doc', title: 'README.md' },
          ],
          [
            { kind: 'code', title: 'GridLayout.swift' },
            { kind: 'doc', title: '变更记录.md' },
            { kind: 'term', title: 'zsh — 80×24' },
          ],
        ];

    const gridW = screenW - TILE.marginX * 2;
    const gridH = screenH - TILE.marginTop - TILE.marginBottom;
    const tileW = (gridW - TILE.gap * (TILE.cols - 1)) / TILE.cols;
    const tileH = (gridH - TILE.gap * (TILE.rows - 1)) / TILE.rows;

    const tiles: THREE.Mesh[] = [];
    specs.forEach((row, rowIndex) => {
      row.forEach((spec, colIndex) => {
        const tex = toTexture(drawWindowTile(spec), maxAniso);
        const tile = new THREE.Mesh(
          new THREE.PlaneGeometry(1, 1),
          new THREE.MeshBasicMaterial({
            map: tex,
            transparent: true,
            depthWrite: false,
            toneMapped: false,
          }),
        );
        tile.scale.set(tileW, tileH, 1);
        const x = -gridW / 2 + tileW / 2 + colIndex * (tileW + TILE.gap);
        const y = MONITOR.centerY + gridH / 2 - tileH / 2 - rowIndex * (tileH + TILE.gap);
        tile.position.set(x, y, 0.088 + colIndex * 0.0004);
        tile.renderOrder = 3;
        tiles.push(tile);
        group.add(tile);
      });
    });

    scene.add(group);
    return { group, screen, tiles };
  }

  const monitorL = buildMonitor(-1);
  const monitorR = buildMonitor(1);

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

  const keyboard = new THREE.Mesh(
    new THREE.PlaneGeometry(MAC.width - 0.32, MAC.depth - 0.36),
    new THREE.MeshStandardMaterial({
      map: toTexture(drawKeyboardTexture(), maxAniso),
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
  lid.position.set(0, MAC.baseH, -MAC.depth / 2 + 0.1);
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

  /* 飞行窗口与提示 */
  const terminalTex = toTexture(drawTerminalTexture(), maxAniso);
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

  // 选中格：左副屏第二行中间
  const selectedTile = monitorL.tiles[4];

  scene.updateMatrixWorld(true);
  const restPose = readPose(selectedTile);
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

  function applyPose(from: Pose, to: Pose, p: number, arc: number) {
    const e = easeInOutCubic(p);
    flyer.position.lerpVectors(from.pos, to.pos, e);
    flyer.position.y += Math.sin(Math.PI * e) * arc;
    flyer.position.z += Math.sin(Math.PI * e) * arc * 0.55;
    flyer.quaternion.slerpQuaternions(from.quat, to.quat, e);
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
      highlight.scale.set(restPose.scale.x * 1.045, restPose.scale.y * 1.045, 1);
      const pulse = 0.68 + 0.32 * Math.sin(phase * Math.PI * 2.4);
      (highlight.material as THREE.MeshBasicMaterial).opacity = pulse;
      // 被选中的窗口轻微呼吸，明确「就是这一格」
      const breathe = 1 + 0.022 * (0.5 + 0.5 * Math.sin(phase * Math.PI * 2.4));
      selectedTile.scale.set(restPose.scale.x * breathe, restPose.scale.y * breathe, 1);
    } else {
      selectedTile.scale.set(restPose.scale.x, restPose.scale.y, 1);
    }

    // 飞行窗口与占位格
    selectedTile.visible = !flyerFlying && !landed;
    flyer.visible = flyerFlying || landed;

    if (t >= phases.fly[0] && t < phases.fly[1]) {
      const p = clamp01((t - phases.fly[0]) / (phases.fly[1] - phases.fly[0]));
      applyPose(restPose, landPose, p, 1.65);
    } else if (landed) {
      flyer.position.copy(landPose.pos);
      flyer.quaternion.copy(landPose.quat);
      flyer.scale.set(landPose.scale.x, landPose.scale.y, 1);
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

    renderer.render(scene, camera);
  }

  function fitCamera() {
    const w = canvas.clientWidth || 1;
    const h = canvas.clientHeight || 1;
    renderer.setSize(w, h, false);
    const aspect = w / h;
    camera.aspect = aspect;

    const vFov = THREE.MathUtils.degToRad(camera.fov);
    const halfW = DESK.width / 2 - 0.1;
    const halfH = 3.3;
    const distForWidth = halfW / (Math.tan(vFov / 2) * aspect);
    const distForHeight = halfH / Math.tan(vFov / 2);
    const dist = Math.max(distForWidth, distForHeight) * 1.02;

    camera.position.set(0, 5.2, dist);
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
    scene.traverse((obj) => {
      const mesh = obj as THREE.Mesh;
      if (mesh.geometry) mesh.geometry.dispose();
      const material = mesh.material as THREE.Material | THREE.Material[] | undefined;
      if (Array.isArray(material)) material.forEach((m) => m.dispose());
      else if (material) material.dispose();
    });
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
