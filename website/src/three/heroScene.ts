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
import { CLI_LOG_CANVAS, buildCliSession, mulberry32 } from './cliSession';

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

/** 场景当前处在时间轴哪个阶段（用于页面字幕/提示与画面同拍）。 */
export type HeroPhase = 'select' | 'fly' | 'landed' | 'back' | 'idle';

export interface HeroSceneOptions {
  reducedMotion?: boolean;
  /**
   * 阶段变化回调：只在阶段切换时触发（不是每帧）。页面用它同步字幕，
   * 「画面在做什么」与「文字在说什麼」必须由同一个时间轴推出，
   * 否则字幕会与画面差半拍（与键盘高亮读 lastPaintProgress 同一个原则）。
   */
  onPhaseChange?: (phase: HeroPhase, detail: { windowID: number }) => void;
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

/**
 * 平铺窗口日志的纹理偏移。
 *
 * 方向必须和真实终端一致：文字向上走，新行从底部出现、旧行从顶部滚出。
 * Three.js 里 `offset.y` 增大 = 取样窗口向画布上端移动 = 画面整体向下滑，
 * 所以这里让偏移随时间**递减**；`%1` 在负数上的结果要再补一圈，保证
 * 偏移始终落在 [0, 1]，循环滚动才不会跳半截。
 */
function logScrollOffset(base: number, elapsed: number, speed: number): number {
  return (((base - elapsed * speed) % 1) + 1) % 1;
}

function drawTrafficLights(ctx: C2D, x: number, y: number, r = 6) {
  TRAFFIC.forEach((color, i) => {
    ctx.beginPath();
    ctx.arc(x + i * (r * 2 + 5), y, r, 0, Math.PI * 2);
    ctx.fillStyle = color;
    ctx.fill();
  });
}

/** 日志画布由 cliSession 模块统一出尺寸，场景这边只负责排版和滚动。 */

function drawLogTexture(spec: TileSpec): HTMLCanvasElement {
  const { w: W, h: H, line: lineH } = CLI_LOG_CANVAS;
  const [canvas, ctx] = makeCanvas(W, H);
  ctx.fillStyle = '#17130f';
  ctx.fillRect(0, 0, W, H);

  // 每个窗口的 seed 不同 → 工具调用、文件、命令、数字全都不同；
  // 同一 seed 永远得到同一段内容，截图可以逐帧对比。
  const lines = buildCliSession(spec.seed, spec.prompt);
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
  // 窗口本体几乎铺满整块纹理，只留 4px 放投影。原来留了 8px，
  // 叠在格子之间的缝上会显得每扇窗都「缩」了一圈、整块屏松垮。
  const E = 4;
  const BAR = 36;
  const FOOT = 34;
  const [canvas, ctx] = makeCanvas(W, H);

  // 阴影 + 窗口底板
  ctx.save();
  ctx.shadowColor = 'rgba(10, 7, 4, 0.55)';
  ctx.shadowBlur = 10;
  ctx.shadowOffsetY = 4;
  roundRect(ctx, E + 1, E + 1, W - E * 2, H - E * 2, 12);
  ctx.fillStyle = '#1c1814';
  ctx.fill();
  ctx.restore();

  roundRect(ctx, E, E, W - E * 2, H - E * 2, 12);
  ctx.save();
  ctx.clip();

  // 标题栏
  ctx.fillStyle = '#28221c';
  ctx.fillRect(E, E, W - E * 2, BAR);
  drawTrafficLights(ctx, E + 20, E + BAR / 2, 5.5);
  ctx.fillStyle = 'rgba(255, 246, 232, 0.7)';
  ctx.font = `600 15px ${SANS}`;
  ctx.textAlign = 'center';
  ctx.fillText(spec.title, W / 2, E + BAR / 2 + 5);
  ctx.textAlign = 'left';
  // 右侧的工作状态点（呼吸动画由场景里的独立小面片负责）
  ctx.fillStyle = 'rgba(255,246,232,0.34)';
  ctx.font = `500 13px ${SANS}`;
  ctx.textAlign = 'right';
  ctx.fillText('working', W - E - 18, E + BAR / 2 + 4);
  ctx.textAlign = 'left';

  // 正文底色
  ctx.fillStyle = '#17130f';
  ctx.fillRect(E, E + BAR, W - E * 2, H - E * 2 - BAR - FOOT);

  // 底部状态栏
  ctx.fillStyle = '#221c17';
  ctx.fillRect(E, H - E - FOOT, W - E * 2, FOOT);
  ctx.fillStyle = 'rgba(255,246,232,0.42)';
  ctx.font = `500 12px ${SANS}`;
  ctx.fillText('Claude Code', E + 16, H - E - 12);
  ctx.fillStyle = 'rgba(255,246,232,0.3)';
  ctx.fillText('main', E + 108, H - E - 12);
  ctx.fillStyle = 'rgba(242,107,78,0.85)';
  ctx.font = `600 12px ${SANS}`;
  ctx.textAlign = 'right';
  ctx.fillText('⌃Q', W - E - 16, H - E - 12);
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

/**
 * 外接显示器的桌面底图：壁纸 + 菜单栏。
 * 不画 Dock——macOS 的程序坞跟主屏走，这里画了反而一眼假。
 */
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

  // Dock 不画在这里：macOS 的程序坞只在主屏（这台 MacBook）上，
  // 外接屏再画一条会让人一眼看出「系统是假的」。底部只留壁纸，
  // 平铺的终端窗口可以一直铺到屏幕下沿。

  return canvas;
}

/** Dock 的基准尺寸：所有图标按这一套坐标画，再整体缩放到屏幕上。 */
const DOCK_BASE = { w: 480, h: 64 };

/**
 * 在 (0,0) 处以基准坐标画一条完整 Dock。调用方用 translate + scale
 * 把它缩到需要的大小——图标内部坐标不必跟着缩放系数一个个改。
 */
function drawDock(ctx: C2D) {
  const dockW = DOCK_BASE.w;
  const dockH = DOCK_BASE.h;
  const dockX = 0;
  const dockY = 0;

  ctx.save();
  ctx.shadowColor = 'rgba(0, 0, 0, 0.42)';
  ctx.shadowBlur = 20;
  ctx.shadowOffsetY = 7;
  roundRect(ctx, dockX, dockY, dockW, dockH, 18);
  ctx.fillStyle = 'rgba(255, 253, 248, 0.17)';
  ctx.fill();
  ctx.restore();
  roundRect(ctx, dockX, dockY, dockW, dockH, 18);
  ctx.strokeStyle = 'rgba(255, 255, 255, 0.18)';
  ctx.lineWidth = 1;
  ctx.stroke();

  const iconS = 44;
  const pitch = 52;
  const iconX0 = dockX + (dockW - (7 * pitch + iconS)) / 2;
  const iconY = dockY + 10;
  const tile = (i: number, color: string) => {
    const x = iconX0 + i * pitch;
    roundRect(ctx, x, iconY, iconS, iconS, 10);
    ctx.fillStyle = color;
    ctx.fill();
    ctx.save();
    roundRect(ctx, x, iconY, iconS, iconS, 10);
    ctx.clip();
    return x;
  };

  // Finder：左蓝右白的笑脸
  {
    const x = tile(0, '#f2f6ff');
    ctx.fillStyle = '#3d8bff';
    ctx.fillRect(x, iconY, iconS / 2, iconS);
    ctx.fillStyle = '#1d2b45';
    ctx.fillRect(x + 11, iconY + 14, 2, 16);
    ctx.fillRect(x + 30, iconY + 14, 2, 16);
    ctx.beginPath();
    ctx.arc(x + 22, iconY + 24, 13, 0.15 * Math.PI, 0.85 * Math.PI);
    ctx.strokeStyle = '#1d2b45';
    ctx.lineWidth = 2.4;
    ctx.stroke();
    ctx.restore();
  }
  // 终端
  {
    const x = tile(1, '#1c1c1f');
    ctx.fillStyle = '#e8e4da';
    ctx.font = `700 18px ${MONO}`;
    ctx.fillText('>', x + 10, iconY + 28);
    ctx.fillRect(x + 20, iconY + 25, 12, 2.5);
    ctx.restore();
  }
  // 代码编辑器
  {
    const x = tile(2, '#2f8bd6');
    ctx.fillStyle = 'rgba(255,255,255,0.92)';
    ctx.font = `700 16px ${MONO}`;
    ctx.fillText('</>', x + 6, iconY + 28);
    ctx.restore();
  }
  // 浏览器：指南针
  {
    const x = tile(3, '#f4f8ff');
    ctx.beginPath();
    ctx.arc(x + iconS / 2, iconY + iconS / 2, 16, 0, Math.PI * 2);
    ctx.strokeStyle = '#3d8bff';
    ctx.lineWidth = 2;
    ctx.stroke();
    ctx.fillStyle = '#e64a33';
    ctx.beginPath();
    ctx.moveTo(x + 14, iconY + 31);
    ctx.lineTo(x + 31, iconY + 13);
    ctx.lineTo(x + 26, iconY + 28);
    ctx.closePath();
    ctx.fill();
    ctx.restore();
  }
  // 信息：绿色气泡
  {
    const x = tile(4, '#4cd964');
    roundRect(ctx, x + 9, iconY + 11, 26, 20, 8);
    ctx.fillStyle = '#ffffff';
    ctx.fill();
    ctx.beginPath();
    ctx.moveTo(x + 14, iconY + 30);
    ctx.lineTo(x + 13, iconY + 37);
    ctx.lineTo(x + 21, iconY + 30);
    ctx.closePath();
    ctx.fill();
    ctx.restore();
  }
  // 音乐
  {
    const x = tile(5, '#ff5f7a');
    ctx.fillStyle = '#ffffff';
    ctx.beginPath();
    ctx.arc(x + 17, iconY + 32, 5, 0, Math.PI * 2);
    ctx.fill();
    ctx.fillRect(x + 21, iconY + 12, 2.5, 20);
    ctx.beginPath();
    ctx.moveTo(x + 21, iconY + 12);
    ctx.lineTo(x + 33, iconY + 10);
    ctx.lineTo(x + 33, iconY + 16);
    ctx.lineTo(x + 21, iconY + 18);
    ctx.closePath();
    ctx.fill();
    ctx.restore();
  }
  // 日历
  {
    const x = tile(6, '#ffffff');
    ctx.fillStyle = '#e64a33';
    ctx.fillRect(x, iconY, iconS, 10);
    ctx.fillStyle = '#222';
    ctx.font = `700 20px ${SANS}`;
    ctx.textAlign = 'center';
    ctx.fillText('8', x + iconS / 2, iconY + 34);
    ctx.textAlign = 'left';
    ctx.restore();
  }
  // 设置：齿轮（圆环 + 六个齿）
  {
    const x = tile(7, '#b8bcc4');
    const cx = x + iconS / 2;
    const cy = iconY + iconS / 2;
    ctx.fillStyle = '#ffffff';
    for (let i = 0; i < 6; i++) {
      const a = (i / 6) * Math.PI * 2;
      ctx.save();
      ctx.translate(cx + Math.cos(a) * 12, cy + Math.sin(a) * 12);
      ctx.rotate(a);
      ctx.fillRect(-3, -2.5, 6, 5);
      ctx.restore();
    }
    ctx.beginPath();
    ctx.arc(cx, cy, 11, 0, Math.PI * 2);
    ctx.fill();
    ctx.fillStyle = '#b8bcc4';
    ctx.beginPath();
    ctx.arc(cx, cy, 4.5, 0, Math.PI * 2);
    ctx.fill();
    ctx.restore();
  }

  // 运行中的 App：Dock 下沿的小圆点
  for (const i of [0, 1, 2]) {
    ctx.beginPath();
    ctx.arc(iconX0 + i * pitch + iconS / 2, dockY + dockH - 6, 2.4, 0, Math.PI * 2);
    ctx.fillStyle = 'rgba(255, 246, 232, 0.75)';
    ctx.fill();
  }
}

/**
 * MacBook 自己的屏幕：macOS 桌面（菜单栏 + Dock）+ 一块待命中的终端窗口。
 * 飞过来的窗口会落在这块终端窗口的位置上，Dock 和壁纸始终留在四周。
 * 这个进度同时是飞行窗口回放的起点——两边必须用同一个常量，否则窗口
 * 飞出去的瞬间终端内容会「跳一下」。
 */
const MAC_IDLE_PROGRESS = 0.22;

/**
 * 终端窗口在 MacBook 屏幕纹理里的落点（像素，1400×844）。
 * 落点按「全屏」设计：左右只留 8px 壁纸，窗口宽度几乎贴满屏幕；
 * 高度一直铺到 Dock 上方——Dock 缩过之后，窗口能占掉绝大部分屏幕。
 */
const MAC_WINDOW = { x: 4, y: 30, w: 1392, h: 736 };

function drawMacScreenTexture(): HTMLCanvasElement {
  const W = 1400;
  const H = 844;
  const [canvas, ctx] = makeCanvas(W, H);

  // ---------------- 壁纸 ----------------
  const grad = ctx.createLinearGradient(0, 0, W * 0.3, H);
  grad.addColorStop(0, '#141118');
  grad.addColorStop(0.55, '#241b1c');
  grad.addColorStop(1, '#3a2721');
  ctx.fillStyle = grad;
  ctx.fillRect(0, 0, W, H);

  // 两团很柔的环境光：左上偏冷、右下偏暖，桌面才不是一块死板渐变
  const glow = (x: number, y: number, r: number, color: string) => {
    const g = ctx.createRadialGradient(x, y, 4, x, y, r);
    g.addColorStop(0, color);
    g.addColorStop(1, 'rgba(0,0,0,0)');
    ctx.fillStyle = g;
    ctx.fillRect(x - r, y - r, r * 2, r * 2);
  };
  glow(W * 0.16, H * 0.18, W * 0.55, 'rgba(96, 132, 255, 0.2)');
  glow(W * 0.86, H * 0.82, W * 0.5, 'rgba(242, 107, 78, 0.2)');
  glow(W * 0.5, H * 0.55, W * 0.42, 'rgba(160, 120, 255, 0.08)');

  // ---------------- 菜单栏 ----------------
  ctx.fillStyle = 'rgba(12, 10, 12, 0.42)';
  ctx.fillRect(0, 0, W, 30);
  // 苹果标记（剪影）：圆 + 一片叶子，缩到首屏大小也还是一颗苹果
  ctx.fillStyle = 'rgba(255, 246, 232, 0.9)';
  ctx.beginPath();
  ctx.arc(24, 17, 5, 0, Math.PI * 2);
  ctx.fill();
  ctx.beginPath();
  ctx.ellipse(27.5, 10, 3, 1.5, -0.55, 0, Math.PI * 2);
  ctx.fill();

  ctx.fillStyle = 'rgba(255, 246, 232, 0.92)';
  ctx.font = `600 13px ${SANS}`;
  ctx.fillText('claude', 38, 20);
  let mx = 100;
  ['文件', '编辑', '显示', '窗口', '帮助'].forEach((label) => {
    ctx.fillStyle = 'rgba(255, 246, 232, 0.72)';
    ctx.font = `500 13px ${SANS}`;
    ctx.fillText(label, mx, 20);
    mx += ctx.measureText(label).width + 20;
  });

  // 右侧：wifi + 电池 + 时间
  ctx.textAlign = 'right';
  ctx.fillStyle = 'rgba(255, 246, 232, 0.85)';
  ctx.font = `500 13px ${SANS}`;
  ctx.fillText('周四 23:50', W - 24, 20);
  ctx.textAlign = 'left';

  const bx = W - 24 - 78 - 34;
  roundRect(ctx, bx, 9, 24, 12, 3);
  ctx.strokeStyle = 'rgba(255, 246, 232, 0.55)';
  ctx.lineWidth = 1.4;
  ctx.stroke();
  roundRect(ctx, bx + 2.5, 11.5, 15, 7, 2);
  ctx.fillStyle = 'rgba(255, 246, 232, 0.78)';
  ctx.fill();

  const wx = bx - 22;
  ctx.strokeStyle = 'rgba(255, 246, 232, 0.7)';
  ctx.lineWidth = 1.6;
  [4.5, 8, 11.5].forEach((r) => {
    ctx.beginPath();
    ctx.arc(wx, 23, r, -Math.PI * 0.78, -Math.PI * 0.22);
    ctx.stroke();
  });
  ctx.beginPath();
  ctx.arc(wx, 22, 1.5, 0, Math.PI * 2);
  ctx.fillStyle = 'rgba(255, 246, 232, 0.8)';
  ctx.fill();

  // ---------------- Dock ----------------
  // 程序坞只属于这台 MacBook：外接屏上不再画第二条。
  // 同时要缩到不抢戏：整体按 DOCK_SCALE 画，给落地窗口留出屏幕面积。
  const DOCK_SCALE = 0.6;
  const dockW = DOCK_BASE.w * DOCK_SCALE;
  const dockH = DOCK_BASE.h * DOCK_SCALE;
  const dockX = (W - dockW) / 2;
  const dockY = H - dockH - 3;
  ctx.save();
  ctx.translate(dockX, dockY);
  ctx.scale(DOCK_SCALE, DOCK_SCALE);
  drawDock(ctx);
  ctx.restore();

  // ---------------- 待命中的终端窗口 ----------------
  // 单独画到一张透明画布上，再贴进桌面：paintSession 的 clearRect 不会
  // 把壁纸/菜单栏一起擦掉。
  const [termCanvas, termCtx] = makeCanvas(MAC_WINDOW.w, MAC_WINDOW.h);
  paintSession(termCtx, MAC_WINDOW.w, MAC_WINDOW.h, MAC_IDLE_PROGRESS, true);
  ctx.save();
  ctx.shadowColor = 'rgba(0, 0, 0, 0.5)';
  ctx.shadowBlur = 26;
  ctx.shadowOffsetY = 10;
  ctx.drawImage(termCanvas, MAC_WINDOW.x, MAC_WINDOW.y);
  ctx.restore();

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

/**
 * 吨吨桶的杯壁贴图（贴在半透明杯身上，模拟磨砂 PC 塑料）：
 *  - 底色几乎全透（只留一层极淡的雾白），杯身的体积感靠材质本身的多层结构；
 *  - 一条偏窄的竖向柔光带（不是居中满幅高光——满幅会把整杯刷成一块白斑）；
 *  - 左下的真实 1.5L 容量刻度：1000 / 1500ml 两档，按杯内液面高度对齐；
 *  - 杯壁冷凝水痕：零星的细小竖纹与几颗水珠，暗示是冰饮。
 */
function drawTumblerTexture(): HTMLCanvasElement {
  const W = 512;
  const H = 512;
  const [canvas, ctx] = makeCanvas(W, H);
  // 关键：贴图必须画成「完全不透明的白底」。
  // Three.js 里 map 的 alpha 会乘到材质 opacity 上——旧版画布 alpha≈0.10，
  // 材质 0.72×0.10≈0.07，外壳几乎完全隐形（截图实锤整杯读成橙色马克杯）。
  // 透明度只交给材质 opacity 管，贴图只负责颜色与细节。
  ctx.fillStyle = '#eef3f8';
  ctx.fillRect(0, 0, W, H);

  // 竖向柔光带：窄、偏左（u≈0.34 左右），贴合左侧主光。
  // 注意用「调色」方式叠加（alpha 只影响这一层与底色的混合，不是贴图 alpha）。
  const sheen = ctx.createLinearGradient(0, 0, W, 0);
  sheen.addColorStop(0, 'rgba(238,243,248,0)');
  sheen.addColorStop(0.22, 'rgba(255,255,255,0)');
  sheen.addColorStop(0.31, 'rgba(255, 255, 255, 0.34)');
  sheen.addColorStop(0.36, 'rgba(255, 255, 255, 0.46)');
  sheen.addColorStop(0.41, 'rgba(255, 255, 255, 0.30)');
  sheen.addColorStop(0.5, 'rgba(255, 255, 255, 0)');
  sheen.addColorStop(0.78, 'rgba(255, 255, 255, 0)');
  sheen.addColorStop(0.83, 'rgba(255, 255, 255, 0.14)');
  sheen.addColorStop(0.87, 'rgba(255, 255, 255, 0)');
  sheen.addColorStop(1, 'rgba(255,255,255,0)');
  ctx.fillStyle = sheen;
  ctx.fillRect(0, 0, W, H);
  // 但上面的叠加仍带一点透明度——贴图是「画在底上」的，最后整张画布
  // 已经在 #eef3f8 不透明白底上，叠加层的 alpha 只会与白底混色，alpha 通道
  // 依然是 1。不会再把材质玩成隐形。

  // 冷凝水痕：细竖纹 + 小水珠（只在中段，顶段留给空气）
  const wrand = mulberry32(90_017);
  ctx.strokeStyle = 'rgba(255, 255, 255, 0.22)';
  ctx.lineWidth = 1.6;
  for (let i = 0; i < 18; i++) {
    const x = 30 + wrand() * (W - 60);
    const y0 = H * (0.30 + wrand() * 0.26);
    const len = 10 + wrand() * 34;
    ctx.beginPath();
    ctx.moveTo(x, y0);
    ctx.lineTo(x + (wrand() - 0.5) * 4, y0 + len);
    ctx.stroke();
  }
  for (let pass = 0; pass < 2; pass++) {
    for (let i = 0; i < 22; i++) {
      const x = 24 + wrand() * (W - 48);
      const y = H * (0.30 + wrand() * 0.3);
      const r = 1.4 + wrand() * 3.2;
      ctx.beginPath();
      ctx.arc(x, y, r, 0, Math.PI * 2);
      ctx.fillStyle = 'rgba(255,255,255,0.30)';
      ctx.fill();
      ctx.beginPath();
      ctx.arc(x - r * 0.3, y - r * 0.35, r * 0.55, 0, Math.PI * 2);
      ctx.fillStyle = 'rgba(255,255,255,0.62)';
      ctx.fill();
    }
  }

  // 真实 1.5L 刻度：杯内液面在 1.32L，1500ml 标在线顶、1000ml 略靠下。
  // 刻度线画短一点、字小一点，缩到首屏大小也不会像商标。
  ctx.strokeStyle = 'rgba(46, 70, 68, 0.42)';
  ctx.fillStyle = 'rgba(46, 70, 68, 0.50)';
  ctx.lineWidth = 2.6;
  ctx.font = `600 19px ${SANS}`;
  const marks: Array<[number, string]> = [
    [0.30, '1500'], // 水位附近
    [0.46, '1000'],
  ];
  marks.forEach(([y, label]) => {
    ctx.beginPath();
    ctx.moveTo(46, H * y);
    ctx.lineTo(92, H * y);
    ctx.stroke();
    ctx.fillText(`${label}ml`, 100, H * y + 7);
  });
  return canvas;
}

/** 吨吨桶吸管：白色底 + 珊瑚斜条纹，缠在管身上。 */
function drawStrawTexture(): HTMLCanvasElement {
  const W = 64;
  const H = 64;
  const [canvas, ctx] = makeCanvas(W, H);
  ctx.fillStyle = '#fbf7ee';
  ctx.fillRect(0, 0, W, H);
  ctx.strokeStyle = '#e8644c';
  ctx.lineWidth = 10;
  for (let i = -1; i < 3; i++) {
    ctx.beginPath();
    ctx.moveTo(-H + i * 28, H);
    ctx.lineTo(i * 28, 0);
    ctx.stroke();
  }
  return canvas;
}

/** 笔记本封面：深色皮革 + 缝线 + 烫印字样。 */
function drawNotebookCoverTexture(): HTMLCanvasElement {
  const W = 512;
  const H = 384;
  const [canvas, ctx] = makeCanvas(W, H);
  const g = ctx.createLinearGradient(0, 0, W, H);
  g.addColorStop(0, '#333a3d');
  g.addColorStop(0.5, '#2a3033');
  g.addColorStop(1, '#23282b');
  ctx.fillStyle = g;
  ctx.fillRect(0, 0, W, H);

  // 皮革颗粒
  for (let i = 0; i < 2400; i++) {
    const x = (i * 137) % W;
    const y = (i * 89) % H;
    ctx.fillStyle = i % 3 ? 'rgba(255,255,255,0.025)' : 'rgba(0,0,0,0.05)';
    ctx.fillRect(x, y, 1.6, 1.2);
  }

  // 压印缝线（内缩一圈的虚线）
  ctx.setLineDash([10, 7]);
  ctx.strokeStyle = 'rgba(232, 196, 156, 0.32)';
  ctx.lineWidth = 2;
  roundRect(ctx, 26, 26, W - 52, H - 52, 10);
  ctx.stroke();
  ctx.setLineDash([]);

  // 烫印字体：小标题 + 版本，低调但有信息量
  ctx.fillStyle = 'rgba(242, 231, 213, 0.82)';
  ctx.font = `700 40px ${SANS}`;
  ctx.textAlign = 'center';
  ctx.fillText('vibe-focus', W / 2, H * 0.44);
  ctx.fillStyle = 'rgba(232, 201, 162, 0.5)';
  ctx.font = `500 17px ${MONO}`;
  ctx.fillText('FIELD NOTES · 2026', W / 2, H * 0.54);
  ctx.strokeStyle = 'rgba(232, 196, 156, 0.25)';
  ctx.lineWidth = 2;
  ctx.beginPath();
  ctx.moveTo(W * 0.36, H * 0.585);
  ctx.lineTo(W * 0.64, H * 0.585);
  ctx.stroke();
  ctx.textAlign = 'left';
  return canvas;
}

/** 页芯侧边：一摞纸的横纹 + 上下压出的暗边。 */
function drawPaperEdgeTexture(): HTMLCanvasElement {
  const W = 512;
  const H = 96;
  const [canvas, ctx] = makeCanvas(W, H);
  ctx.fillStyle = '#efe6d4';
  ctx.fillRect(0, 0, W, H);
  for (let i = 0; i < 46; i++) {
    const y = 4 + i * 2;
    ctx.fillStyle = i % 4 ? 'rgba(120, 100, 70, 0.12)' : 'rgba(255, 255, 255, 0.35)';
    ctx.fillRect(0, y, W, 1);
  }
  const shade = ctx.createLinearGradient(0, 0, 0, H);
  shade.addColorStop(0, 'rgba(80, 64, 46, 0.28)');
  shade.addColorStop(0.15, 'rgba(80, 64, 46, 0)');
  shade.addColorStop(0.85, 'rgba(80, 64, 46, 0)');
  shade.addColorStop(1, 'rgba(80, 64, 46, 0.28)');
  ctx.fillStyle = shade;
  ctx.fillRect(0, 0, W, H);
  return canvas;
}

/** 陶盆：暖陶土色 + 手作颗粒 + 一道窑变横纹。 */
function drawPotTexture(): HTMLCanvasElement {
  const W = 256;
  const H = 256;
  const [canvas, ctx] = makeCanvas(W, H);
  const g = ctx.createLinearGradient(0, 0, W, 0);
  g.addColorStop(0, '#a96a48');
  g.addColorStop(0.35, '#c98a63');
  g.addColorStop(0.62, '#d39a72');
  g.addColorStop(1, '#a96846');
  ctx.fillStyle = g;
  ctx.fillRect(0, 0, W, H);
  for (let i = 0; i < 900; i++) {
    const x = (i * 61) % W;
    const y = (i * 37) % H;
    ctx.fillStyle = i % 4 ? 'rgba(255, 240, 220, 0.05)' : 'rgba(70, 40, 24, 0.06)';
    ctx.fillRect(x, y, 2, 1.5);
  }
  ctx.fillStyle = 'rgba(120, 62, 36, 0.18)';
  ctx.fillRect(0, H * 0.62, W, 10);
  return canvas;
}

/**
 * 一片有弧度的叶子：贝塞尔轮廓（长 1、宽 ±0.42）+ 沿中脉的弯折。
 * 比起压扁的球体，轮廓、卷边和中脉才是「植物」和「绿色气球」的区别。
 */
function buildLeafGeometry(): THREE.BufferGeometry {
  const shape = new THREE.Shape();
  shape.moveTo(0, 0);
  shape.bezierCurveTo(0.42, 0.16, 0.36, 0.78, 0, 1);
  shape.bezierCurveTo(-0.36, 0.78, -0.42, 0.16, 0, 0);
  const geo = new THREE.ShapeGeometry(shape, 16);
  const pos = geo.attributes.position as THREE.BufferAttribute;
  for (let i = 0; i < pos.count; i++) {
    const x = pos.getX(i);
    const y = pos.getY(i);
    // 中脉向下凹、叶尖上翘，两侧叶缘沿 x 方向微微卷起
    pos.setZ(i, Math.sin(y * Math.PI) * 0.1 - Math.abs(x) * 0.22);
  }
  geo.computeVertexNormals();
  return geo;
}

/** 叶片：深绿渐变 + 中脉与侧脉，贴到弯曲的叶片几何上。 */
function drawLeafTexture(): HTMLCanvasElement {
  const W = 128;
  const H = 256;
  const [canvas, ctx] = makeCanvas(W, H);
  const g = ctx.createLinearGradient(0, H, 0, 0);
  g.addColorStop(0, '#2f6238');
  g.addColorStop(0.55, '#3f7a45');
  g.addColorStop(1, '#6da85a');
  ctx.fillStyle = g;
  ctx.fillRect(0, 0, W, H);

  // 中脉
  ctx.strokeStyle = 'rgba(214, 232, 170, 0.55)';
  ctx.lineWidth = 3;
  ctx.beginPath();
  ctx.moveTo(W / 2, H - 8);
  ctx.lineTo(W / 2, 8);
  ctx.stroke();
  // 侧脉：从下往上斜向叶缘
  ctx.strokeStyle = 'rgba(196, 220, 150, 0.32)';
  ctx.lineWidth = 1.6;
  for (let i = 0; i < 9; i++) {
    const y = H * (0.14 + i * 0.09);
    ctx.beginPath();
    ctx.moveTo(W / 2, y);
    ctx.quadraticCurveTo(W * 0.72, y - 14, W * 0.94, y - 26);
    ctx.moveTo(W / 2, y);
    ctx.quadraticCurveTo(W * 0.28, y - 14, W * 0.06, y - 26);
    ctx.stroke();
  }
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

/**
 * 演草纸：一张散落在桌上的 A4 草稿纸——白色纸面、横线稿纸格、几行手写
 * 伪装的代码/公式、右下角一个潦草的圈和箭头。纸上内容用可复现的伪随机
 * 生成，确保每次渲染都一致（截图可对比）。
 */
function drawScratchPaperTexture(seed: number): HTMLCanvasElement {
  const W = 512;
  const H = 724; // A4 近似比例
  const [canvas, ctx] = makeCanvas(W, H);
  const rand = mulberry32(seed * 7919 + 211);

  // 纸面：暖白纸 + 边缘一点点泛黄
  const g = ctx.createLinearGradient(0, 0, W, H);
  g.addColorStop(0, '#fbf7ee');
  g.addColorStop(0.5, '#f6efe1');
  g.addColorStop(1, '#efe5d3');
  ctx.fillStyle = g;
  ctx.fillRect(0, 0, W, H);

  // 纸的毛边：极淡的内阴影
  const edge = ctx.createRadialGradient(W / 2, H / 2, W * 0.45, W / 2, H / 2, W * 0.78);
  edge.addColorStop(0, 'rgba(150,120,80,0)');
  edge.addColorStop(1, 'rgba(150,120,80,0.1)');
  ctx.fillStyle = edge;
  ctx.fillRect(0, 0, W, H);

  // 横线稿纸格（浅蓝）
  ctx.strokeStyle = 'rgba(120, 160, 200, 0.28)';
  ctx.lineWidth = 1.5;
  for (let y = 90; y < H - 40; y += 38) {
    ctx.beginPath();
    ctx.moveTo(48, y);
    ctx.lineTo(W - 40, y);
    ctx.stroke();
  }
  // 左侧红色页边线
  ctx.strokeStyle = 'rgba(214, 96, 88, 0.35)';
  ctx.beginPath();
  ctx.moveTo(58, 60);
  ctx.lineTo(58, H - 30);
  ctx.stroke();

  // 顶部一行标题：潦草的手写体感（用等宽斜体近似）
  ctx.fillStyle = 'rgba(56, 48, 40, 0.82)';
  ctx.font = `italic 700 26px ${MONO}`;
  ctx.fillText('restore plan', 74, 74);

  // 正文：几行手写代码/公式，长短不一，颜色深浅有别（像真的笔迹）
  const script: Array<string> = [
    'if focusOK -> moveToMain()',
    'snapshot = FrameStore.load()',
    'x = (a + b) * 2 / 3',
    'ctrl+q -> exact restore',
    '// TODO: multi-display',
    'for w in wins { save(w) }',
    'dpi 2x ? 1.5 : 1',
    'retry 3x on settle fail',
    'todo: hot-plug edge case',
    'WHY does index drift?',
  ];
  const tints = ['rgba(48,66,98,0.72)', 'rgba(60,52,44,0.66)', 'rgba(38,92,72,0.7)'];
  const lineYs = Array.from({ length: 14 }, (_, i) => 120 + i * 40);
  let li = 0;
  for (const y of lineYs) {
    if (rand() < 0.12) {
      li++;
      continue; // 偶尔空一行
    }
    const text = script[(li + seed) % script.length];
    ctx.fillStyle = tints[Math.floor(rand() * tints.length)];
    ctx.font = `italic 500 ${22 + Math.floor(rand() * 4) - 2}px ${MONO}`;
    // 手写：轻微错位、略斜
    ctx.save();
    ctx.translate(76 + rand() * 6, y);
    ctx.rotate((rand() - 0.5) * 0.045);
    ctx.fillText(text, 0, 0);
    ctx.restore();
  }

  // 右下角一个潦草的方框 + 箭头，像在纸上画布局示意图
  const bx = W - 168;
  const by = H - 140;
  ctx.strokeStyle = 'rgba(220, 90, 70, 0.7)';
  ctx.lineWidth = 2.5;
  ctx.setLineDash([3, 4]);
  ctx.strokeRect(bx, by, 108, 72);
  ctx.setLineDash([]);
  for (let i = 0; i < 3; i++) {
    ctx.strokeRect(bx + 8 + i * 32, by + 8, 26, 24);
    ctx.strokeRect(bx + 8 + i * 32, by + 40, 26, 24);
  }
  // 箭头指向方框
  ctx.strokeStyle = 'rgba(220, 90, 70, 0.6)';
  ctx.beginPath();
  ctx.moveTo(bx - 60, by + 36);
  ctx.lineTo(bx - 8, by + 36);
  ctx.lineTo(bx - 22, by + 30);
  ctx.moveTo(bx - 8, by + 36);
  ctx.lineTo(bx - 22, by + 42);
  ctx.stroke();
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
// 2×3 平铺要「紧凑」：窗与窗之间只留一条细缝，整块屏看起来像一整个
// 窗口网格，而不是六块各占一格的卡片。上下留出的边距只负责让菜单栏
// 和屏幕底边不被窗口压住。
const TILE = { cols: 3, rows: 2, gap: 0.008, marginX: 0.03, marginTop: 0.1, marginBottom: 0.03 };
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
        logTex.repeat.set(1, CLI_LOG_CANVAS.visible / CLI_LOG_CANVAS.h);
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
        const logH = tileH * (338 / 416);
        const log = new THREE.Mesh(
          new THREE.PlaneGeometry(logW, logH),
          new THREE.MeshBasicMaterial({ map: logTex, toneMapped: false }),
        );
        log.position.set(0, -tileH * (1 / 416), 0.0012);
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
        fade.position.set(0, -tileH * (1 / 416), 0.0022);
        fade.renderOrder = 5;
        tileGroup.add(fade);

        const dot = new THREE.Mesh(
          new THREE.CircleGeometry(1, 16),
          new THREE.MeshBasicMaterial({ color: 0xf26b4e, transparent: true, toneMapped: false }),
        );
        dot.scale.setScalar(0.016);
        dot.position.set(tileW * 0.325, tileH * 0.447, 0.003);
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

  // ===================== 桌面道具：吨吨桶 =====================
  // 程序员的 1.5L 大水壶（磨砂 PC 塑料）：杯身是「外壳 + 背壁 + 内胆」三层——
  // 远看是半透塑料能透出里面茶色的饮料，近看杯壁又有一点磨砂的雾面与高光。
  // 液面高度按真实 1.5L 桶对齐：约 78% 满，杯口留一圈空气层。
  const tumblerGroup = new THREE.Group();
  tumblerGroup.position.set(-5.55, 0, 1.62);
  tumblerGroup.rotation.y = 0.35;
  scene.add(tumblerGroup);

  // 1.5L 吨吨桶的真实比例约 1:3（直径 9cm、高 27cm）：比旧版 0.84×0.48
  // 更高更瘦，才不会被误认成一只大马克杯。
  const TB = { h: 1.02, rTop: 0.19, rBottom: 0.175, fluid: 0.79 };

  // 外层杯壁（正面）：半透磨砂壳。用 FrontSide 而不是 DoubleSide——双面会让
  // 背壁内表面在杯身正后方的轮廓线过厚，远看像一圈毛边。
  const tumblerSkin = new THREE.Mesh(
    new THREE.CylinderGeometry(TB.rTop, TB.rBottom, TB.h, 56, 1, true),
    new THREE.MeshPhysicalMaterial({
      map: toTexture(drawTumblerTexture(), maxAniso),
      color: 0xdfe7ef,       // 略灰的冷白：不被桌面暖光染粉
      roughness: 0.24,
      metalness: 0.02,
      transparent: true,
      opacity: 0.28,         // 磨砂壳很「薄」：琥珀主色透出来
      side: THREE.FrontSide,
      envMapIntensity: 0.75,
      depthWrite: false,
      clearcoat: 0.7,
      clearcoatRoughness: 0.25,
    }),
  );
  tumblerSkin.position.y = TB.h / 2;
  tumblerSkin.renderOrder = 3;
  tumblerGroup.add(tumblerSkin);

  // 内后壁：BackSide 的一层微亮，把「杯子是圆的」还给侧面轮廓
  const tumblerInnerWall = new THREE.Mesh(
    new THREE.CylinderGeometry(TB.rTop - 0.008, TB.rBottom - 0.006, TB.h - 0.01, 48, 1, true),
    new THREE.MeshPhysicalMaterial({
      color: 0xeef4f9,
      roughness: 0.6,
      metalness: 0,
      transparent: true,
      opacity: 0.3,
      side: THREE.BackSide,
      depthWrite: false,
      envMapIntensity: 0.5,
    }),
  );
  tumblerInnerWall.position.y = TB.h / 2;
  tumblerInnerWall.renderOrder = 2;
  tumblerGroup.add(tumblerInnerWall);

  // 茶色饮料（实心内胆）：和杯身同轴的锥台，液面到 TB.fluid 高度。
  // 旧版只填到 62% 且上下悬空，看起来像一截橘色柱子；这里从杯底一直填到液面，
  // 有底、有顶、有沿杯壁的贴合，才像「真的装了饮料」。
  // 液面半径必须按「杯内壁在液面高度处的半径」算——不能直接拿杯身锥度外推，
  // 否则水面圆片会大出杯口一圈，看起来像浮在杯身之外（截图实锤）。
  const fluidR = TB.rBottom + (TB.rTop - TB.rBottom) * (TB.fluid / TB.h) - 0.014;
  const tea = new THREE.Mesh(
    new THREE.CylinderGeometry(fluidR, TB.rBottom - 0.014, TB.fluid - 0.014, 48),
    new THREE.MeshPhysicalMaterial({
      color: 0x94470e,      // 琥珀：底色与「冰红茶」实际颜色对齐
      roughness: 0.34,
      metalness: 0,
      transparent: false,   // 实心：半透感交给外面那层磨砂壳来营造
      // 不用 transmission：它在磨砂外壳后面会把颜色洗成粉白（截图实锤）。
      // 加一点自发光：桌面 RGB 氛围光会把纯反照率染偏紫灰，自发光把饮料的
      // 琥珀色「钉」住，不会被环境光洗成灰。
      emissive: new THREE.Color(0x4f2208),
      emissiveIntensity: 0.7,
      clearcoat: 0.7,        // 液体表面的光泽：一道竖向柔高光
      clearcoatRoughness: 0.18,
      envMapIntensity: 1.1,  // 借环境光出「水润」反光，别是一块哑陶土
    }),
  );
  tea.position.y = tea.geometry.parameters.height / 2 + 0.006;
  tea.renderOrder = 2;
  tumblerGroup.add(tea);

  // 液面：中心深、边缘一圈明亮油脂反光
  const teaSurface = new THREE.Mesh(
    new THREE.CircleGeometry(fluidR - 0.002, 48),
    new THREE.MeshPhysicalMaterial({
      color: 0x8a4410,
      emissive: new THREE.Color(0x3a1605),
      emissiveIntensity: 0.4,
      roughness: 0.07,      // 水面很平：高光收成一颗小亮点
      metalness: 0.0,
      clearcoat: 1,
      clearcoatRoughness: 0.04,
      envMapIntensity: 1.0,
    }),
  );
  teaSurface.rotation.x = -Math.PI / 2;
  teaSurface.position.y = TB.fluid + 0.004;
  teaSurface.renderOrder = 3;
  tumblerGroup.add(teaSurface);
  // 饮品圆柱顶面边缘的一圈亮线：真实液面贴着杯壁会有一条明亮月牙
  const teaMeniscus = new THREE.Mesh(
    new THREE.TorusGeometry(fluidR - 0.004, 0.005, 6, 48),
    new THREE.MeshBasicMaterial({ color: 0xe0a063, transparent: true, opacity: 0.5, toneMapped: false }),
  );
  teaMeniscus.rotation.x = Math.PI / 2;
  teaMeniscus.position.y = TB.fluid + 0.003;
  teaMeniscus.renderOrder = 5;
  tumblerGroup.add(teaMeniscus);

  // 水面不起眼的暗环：贴着杯壁一圈，把液面和杯壁在视觉上「粘」起来
  const teaEdge = new THREE.Mesh(
    new THREE.RingGeometry(fluidR - 0.022, fluidR - 0.002, 48),
    new THREE.MeshBasicMaterial({ color: 0xd98a3f, transparent: true, opacity: 0.36, toneMapped: false }),
  );
  teaEdge.rotation.x = -Math.PI / 2;
  teaEdge.position.y = TB.fluid + 0.006;
  teaEdge.renderOrder = 4;
  tumblerGroup.add(teaEdge);

  // 冰块：真冰不是方块——用圆角立方 + 低粗糙 + 高透，内部一颗小高光点
  const iceMat = new THREE.MeshPhysicalMaterial({
    color: 0xdceef8,
    roughness: 0.06,
    metalness: 0,
    transparent: true,
    opacity: 0.74,
    clearcoat: 1,
    clearcoatRoughness: 0.02,
    envMapIntensity: 2.2,   // 冰块主要靠环境反射出「透明晶体」的形状
  });
  // 冰块：漂在液面上、露出一半——全浸在实心饮料里会被完全遮住。
  const iceSpecs: Array<[number, number, number, number, number]> = [
    [0.075, TB.fluid + 0.01, 0.02, 0.5, 0.1],
    [-0.065, TB.fluid - 0.015, -0.05, 1.1, 0.095],
    [0.03, TB.fluid - 0.1, 0.075, 0.3, 0.08],
  ];
  for (const [ix, iy, iz, rot, size] of iceSpecs) {
    const ice = new THREE.Mesh(new RoundedBoxGeometry(size, size, size, 3, size * 0.2), iceMat);
    ice.position.set(ix, iy, iz);
    ice.rotation.set(rot, rot * 0.7, rot * 0.4);
    ice.renderOrder = 3;
    tumblerGroup.add(ice);
    // 冰芯亮斑：一块极小的白色面片，模拟折射聚集的亮点
    const glint = new THREE.Mesh(
      new THREE.CircleGeometry(size * 0.18, 12),
      new THREE.MeshBasicMaterial({ color: 0xffffff, transparent: true, opacity: 0.75, toneMapped: false }),
    );
    glint.position.set(ix - size * 0.18, iy + size * 0.1, iz + size * 0.32);
    glint.renderOrder = 5;
    tumblerGroup.add(glint);
  }


  // 杯口唇：外壁顶端一圈较实的磨砂「封口线」，把半透的杯身收住
  const mouthRim = new THREE.Mesh(
    new THREE.TorusGeometry(TB.rTop - 0.001, 0.016, 12, 56),
    new THREE.MeshPhysicalMaterial({
      color: 0xeef4f9,
      roughness: 0.38,
      metalness: 0.02,
      clearcoat: 0.4,
      clearcoatRoughness: 0.45,
      transparent: true,
      opacity: 0.85,
    }),
  );
  mouthRim.rotation.x = Math.PI / 2;
  mouthRim.position.y = TB.h;
  tumblerGroup.add(mouthRim);

  // 杯子内部：从顶口往下的一圈内壁（BackSide），让「开盖」后能看见杯里的
  // 上段空气层与远处的后壁——没有它，杯口就像一只真空塑料袋的口子。
  const cupInner = new THREE.Mesh(
    new THREE.CylinderGeometry(TB.rTop - 0.017, TB.rTop - 0.017, TB.h - TB.fluid + 0.08, 44, 1, true),
    new THREE.MeshStandardMaterial({
      color: 0xe9eef4,
      roughness: 0.62,
      metalness: 0,
      side: THREE.BackSide,
      transparent: true,
      opacity: 0.5,
      depthWrite: false,
    }),
  );
  cupInner.position.y = TB.fluid + (TB.h - TB.fluid + 0.08) / 2 - 0.02;
  cupInner.renderOrder = 2;
  tumblerGroup.add(cupInner);

  // 杯盖：磨砂白 PC 盖，比旧版更厚更「实」（真实密封盖是有重量感的）
  const lidMat = new THREE.MeshPhysicalMaterial({
    color: 0xf4f0e8,
    roughness: 0.5,
    metalness: 0.03,
    clearcoat: 0.35,
    clearcoatRoughness: 0.45,
  });
  const tumblerLid = new THREE.Mesh(new THREE.CylinderGeometry(TB.rTop + 0.012, TB.rTop + 0.004, 0.085, 56), lidMat);
  tumblerLid.position.y = TB.h + 0.036;
  tumblerLid.castShadow = true;
  tumblerGroup.add(tumblerLid);
  const lidTop = new THREE.Mesh(new THREE.CircleGeometry(TB.rTop + 0.012, 56), lidMat);
  lidTop.rotation.x = -Math.PI / 2;
  lidTop.position.y = TB.h + 0.0785;
  tumblerGroup.add(lidTop);
  const lidRim = new THREE.Mesh(new THREE.TorusGeometry(TB.rTop + 0.004, 0.014, 12, 52), lidMat);
  lidRim.rotation.x = Math.PI / 2;
  lidRim.position.y = TB.h + 0.074;
  tumblerGroup.add(lidRim);
  // 盖沿的软胶密封圈：一圈深灰，压在外壁与盖之间
  const gasket = new THREE.Mesh(
    new THREE.TorusGeometry(TB.rTop + 0.006, 0.011, 10, 52),
    new THREE.MeshStandardMaterial({ color: 0x4e4a44, roughness: 0.82, metalness: 0.02 }),
  );
  gasket.rotation.x = Math.PI / 2;
  gasket.position.y = TB.h + 0.002;
  tumblerGroup.add(gasket);
  const glassBase = new THREE.Mesh(
    new THREE.TorusGeometry(TB.rBottom - 0.004, 0.012, 8, 40),
    new THREE.MeshPhysicalMaterial({ color: 0xeef4f9, roughness: 0.34, transparent: true, opacity: 0.7 }),
  );
  glassBase.rotation.x = Math.PI / 2;
  glassBase.position.y = 0.012;
  tumblerGroup.add(glassBase);
  const grommet = new THREE.Mesh(
    new THREE.TorusGeometry(0.032, 0.008, 8, 24),
    new THREE.MeshStandardMaterial({ color: 0x6f675c, roughness: 0.6 }),
  );
  grommet.rotation.x = Math.PI / 2;
  grommet.position.set(0.05, TB.h + 0.048, 0);
  tumblerGroup.add(grommet);

  // 提手：半圆环挂在杯身左侧，两端端点正落在杯壁上（埋进去而不是悬着）
  const handleMat = new THREE.MeshPhysicalMaterial({
    color: 0x3f3a34,      // 深灰塑料，比旧版的咖啡棕更接近真实水壶手柄
    roughness: 0.42,
    metalness: 0.06,
    clearcoat: 0.4,
    clearcoatRoughness: 0.35,
  });
  const handle = new THREE.Mesh(new THREE.TorusGeometry(0.155, 0.026, 14, 40, Math.PI), handleMat);
  handle.position.set(-(TB.rTop + TB.rBottom) / 2 + 0.018, TB.h * 0.42, 0);
  handle.rotation.z = Math.PI / 2;
  handle.castShadow = true;
  tumblerGroup.add(handle);
  // 手柄与杯壁的接合处：两个小垫圈，把「悬空的半环」变成「装上去的手柄」
  for (const hy of [TB.h * 0.42 + 0.155, TB.h * 0.42 - 0.155]) {
    const mount = new THREE.Mesh(
      new THREE.CylinderGeometry(0.036, 0.036, 0.024, 16),
      handleMat,
    );
    mount.rotation.z = Math.PI / 2;
    mount.position.set(-(TB.rTop + TB.rBottom) / 2 + 0.006, hy, 0);
    tumblerGroup.add(mount);
  }

  // 弯吸管：从杯底穿出杯盖，向前弯一下，条纹纹理沿管身重复
  const strawTex = toTexture(drawStrawTexture(), maxAniso);
  strawTex.wrapS = THREE.RepeatWrapping;
  strawTex.wrapT = THREE.RepeatWrapping;
  strawTex.repeat.set(14, 1);
  const strawCurve = new THREE.CatmullRomCurve3([
    new THREE.Vector3(0.05, TB.fluid - 0.16, 0),   // 插在饮料里
    new THREE.Vector3(0.05, TB.fluid + 0.06, 0),
    new THREE.Vector3(0.05, TB.h + 0.11, 0),        // 穿出杯盖孔
    new THREE.Vector3(0.085, TB.h + 0.225, 0.022),  // 顶部向前弯
    new THREE.Vector3(0.17, TB.h + 0.27, 0.032),
  ]);
  const straw = new THREE.Mesh(
    new THREE.TubeGeometry(strawCurve, 28, 0.02, 12, false),
    new THREE.MeshPhysicalMaterial({
      map: strawTex,
      roughness: 0.34,
      metalness: 0.02,
      clearcoat: 0.5,
      clearcoatRoughness: 0.3,
    }),
  );
  straw.castShadow = true;
  tumblerGroup.add(straw);

  // ===================== 桌面道具：咖啡马克杯 =====================
  //  programmers 的桌面少不了第二只杯子：陶瓷马克杯、咖啡液面、一道杯口高光，
  //  杯把手朝外侧；和水壶错开一点角度，两只杯子看起来像真的被用过。
  const mug = new THREE.Group();
  mug.position.set(-4.25, 0, 2.62);
  mug.rotation.y = -0.32;
  mug.scale.setScalar(1.18);
  scene.add(mug);

  const MUG = { h: 0.42, rTop: 0.15, rBottom: 0.135 };
  const ceramicMat = new THREE.MeshPhysicalMaterial({
    color: 0xf3ede2,
    roughness: 0.42,
    metalness: 0.02,
    clearcoat: 0.5,
    clearcoatRoughness: 0.3,
  });
  const mugBody = new THREE.Mesh(
    new THREE.CylinderGeometry(MUG.rTop, MUG.rBottom, MUG.h, 40, 1, true),
    ceramicMat,
  );
  mugBody.position.y = MUG.h / 2;
  mugBody.castShadow = true;
  mug.add(mugBody);
  // 杯身下方的填充体：开顶杯壁是单面几何，加一层实心内胆让杯身从侧面看是
  // 「装满了咖啡」而不是一只空壳子。
  const mugFill = new THREE.Mesh(
    new THREE.CylinderGeometry(MUG.rTop - 0.008, MUG.rBottom - 0.006, MUG.h - 0.03, 40),
    new THREE.MeshStandardMaterial({ color: 0x2a1810, roughness: 0.22 }),
  );
  mugFill.position.y = (MUG.h - 0.03) / 2 + 0.03;
  mug.add(mugFill);
  const mugInner = new THREE.Mesh(
    new THREE.CylinderGeometry(MUG.rTop - 0.012, MUG.rBottom - 0.012, MUG.h - 0.03, 40),
    new THREE.MeshPhysicalMaterial({ color: 0xe8e0d3, roughness: 0.5, side: THREE.BackSide }),
  );
  mugInner.position.y = MUG.h / 2 + 0.012;
  mug.add(mugInner);
  // 咖啡液面：深褐近黑，边缘一圈浅色油脂
  const coffeeSurf = new THREE.Mesh(
    new THREE.CircleGeometry(MUG.rTop - 0.016, 40),
    new THREE.MeshPhysicalMaterial({ color: 0x2a1810, roughness: 0.18, clearcoat: 0.8 }),
  );
  coffeeSurf.rotation.x = -Math.PI / 2;
  coffeeSurf.position.y = MUG.h - 0.035;
  mug.add(coffeeSurf);
  const crema = new THREE.Mesh(
    new THREE.RingGeometry(MUG.rTop - 0.04, MUG.rTop - 0.016, 40),
    new THREE.MeshBasicMaterial({ color: 0x8a5a32, transparent: true, opacity: 0.4, toneMapped: false }),
  );
  crema.rotation.x = -Math.PI / 2;
  crema.position.y = MUG.h - 0.032;
  mug.add(crema);
  // 杯口厚唇
  const mugRim = new THREE.Mesh(
    new THREE.TorusGeometry(MUG.rTop - 0.002, 0.016, 10, 44),
    ceramicMat,
  );
  mugRim.rotation.x = Math.PI / 2;
  mugRim.position.y = MUG.h;
  mug.add(mugRim);
  // 杯底
  const mugBase = new THREE.Mesh(new THREE.CircleGeometry(MUG.rBottom, 40), ceramicMat);
  mugBase.rotation.x = Math.PI / 2;
  mugBase.position.y = 0.002;
  mug.add(mugBase);
  // 把手：半圆环，两端埋进杯壁
  const mugHandle = new THREE.Mesh(
    new THREE.TorusGeometry(0.11, 0.022, 10, 28, Math.PI),
    ceramicMat,
  );
  mugHandle.position.set(MUG.rTop, MUG.h * 0.5, 0);
  mugHandle.rotation.z = Math.PI / 2;
  mugHandle.castShadow = true;
  mug.add(mugHandle);
  // 杯底一圈接触阴影（让杯子真正「坐」在桌面上）
  const mugGround = new THREE.Mesh(
    new THREE.PlaneGeometry(0.8, 0.8),
    new THREE.MeshBasicMaterial({
      map: shadowTex,
      transparent: true,
      opacity: 0.55,
      depthWrite: false,
    }),
  );
  mugGround.rotation.x = -Math.PI / 2;
  mugGround.position.y = 0.004;
  mugGround.renderOrder = -1;
  mug.add(mugGround);

  // ===================== 桌面道具：鼠标 =====================
  //  和 MacBook 右侧的小鼠标：圆润的机身 + 一个滚轮，暗示「这是真的在干活」。
  //  位置落在 MacBook 右前方，不挡键盘。
  const mouse = new THREE.Group();
  mouse.position.set(3.35, 0, 3.05);
  mouse.rotation.y = -0.18;
  scene.add(mouse);
  const mouseShellMat = new THREE.MeshPhysicalMaterial({
    color: 0xe9e6e0,
    roughness: 0.32,
    metalness: 0.05,
    clearcoat: 0.7,
    clearcoatRoughness: 0.25,
  });
  const mouseShell = new THREE.Mesh(
    new THREE.SphereGeometry(0.19, 32, 24, 0, Math.PI * 2, 0, Math.PI / 2),
    mouseShellMat,
  );
  // 球体被压下一点：真实鼠标是扁的
  mouseShell.scale.set(1, 0.58, 1.38);
  mouseShell.castShadow = true;
  mouse.add(mouseShell);
  const mouseBase = new THREE.Mesh(
    new THREE.CircleGeometry(0.188, 32),
    new THREE.MeshStandardMaterial({ color: 0xbab5ac, roughness: 0.6, metalness: 0.1 }),
  );
  mouseBase.rotation.x = Math.PI / 2;
  mouseBase.position.y = 0.001;
  mouse.add(mouseBase);
  // 滚轮
  const wheel = new THREE.Mesh(
    new THREE.CylinderGeometry(0.022, 0.022, 0.07, 16),
    new THREE.MeshStandardMaterial({ color: 0x3a3a3c, roughness: 0.5, metalness: 0.3 }),
  );
  wheel.rotation.z = Math.PI / 2;
  wheel.position.set(0, 0.105, 0.012);
  mouse.add(wheel);
  // 左右键分缝
  const split = new THREE.Mesh(
    new THREE.BoxGeometry(0.006, 0.004, 0.2),
    new THREE.MeshStandardMaterial({ color: 0x9a958d, roughness: 0.7 }),
  );
  split.position.set(0, 0.108, -0.045);
  mouse.add(split);

  // ===================== 桌面道具：笔记本 + 钢笔 =====================
  const notebook = new THREE.Group();
  notebook.position.set(5.9, 0, 1.45);
  notebook.rotation.y = -0.22;
  scene.add(notebook);

  const coverMat = new THREE.MeshStandardMaterial({
    map: toTexture(drawNotebookCoverTexture(), maxAniso),
    roughness: 0.6,
    metalness: 0.04,
  });
  // 封面（上/下）+ 页芯 + 书脊，各是一块几何体：近看能看出「一本本子」
  const coverBottom = new THREE.Mesh(new RoundedBoxGeometry(1.04, 0.022, 0.78, 3, 0.012), coverMat);
  coverBottom.position.y = 0.011;
  coverBottom.castShadow = true;
  notebook.add(coverBottom);

  const pages = new THREE.Mesh(
    new THREE.BoxGeometry(0.99, 0.068, 0.73),
    new THREE.MeshStandardMaterial({
      map: toTexture(drawPaperEdgeTexture(), maxAniso),
      roughness: 0.92,
    }),
  );
  pages.position.y = 0.056;
  pages.castShadow = true;
  notebook.add(pages);

  const coverTop = new THREE.Mesh(new RoundedBoxGeometry(1.04, 0.028, 0.78, 3, 0.012), coverMat);
  coverTop.position.y = 0.104;
  coverTop.castShadow = true;
  notebook.add(coverTop);

  const spine = new THREE.Mesh(new THREE.CylinderGeometry(0.05, 0.05, 0.78, 16), coverMat);
  spine.rotation.x = Math.PI / 2;
  spine.position.set(-0.52, 0.064, 0);
  spine.castShadow = true;
  notebook.add(spine);

  // 绑带：封面上一道 + 绕过前口的一道，像真的 Moleskine
  const bandMat = new THREE.MeshStandardMaterial({ color: 0x3b3e40, roughness: 0.85 });
  const bandTop = new THREE.Mesh(new THREE.BoxGeometry(0.026, 0.006, 0.79), bandMat);
  bandTop.position.set(0.44, 0.121, 0);
  notebook.add(bandTop);
  const bandBottom = new THREE.Mesh(new THREE.BoxGeometry(0.026, 0.006, 0.79), bandMat);
  bandBottom.position.set(0.44, 0.002, 0);
  notebook.add(bandBottom);
  const bandEdge = new THREE.Mesh(new THREE.BoxGeometry(0.006, 0.124, 0.026), bandMat);
  bandEdge.position.set(0.532, 0.06, 0);
  notebook.add(bandEdge);

  // 书签带：从书脊那头露出来一截
  const ribbon = new THREE.Mesh(
    new THREE.BoxGeometry(0.02, 0.003, 0.18),
    new THREE.MeshStandardMaterial({ color: 0xb2372b, roughness: 0.75 }),
  );
  ribbon.position.set(-0.18, 0.119, 0.455);
  ribbon.rotation.x = 0.08;
  notebook.add(ribbon);

  // 钢笔：笔杆 + 橡胶握位 + 金属笔尖 + 笔夹 + 笔帽
  const pen = new THREE.Group();
  const penMetal = new THREE.MeshStandardMaterial({ color: 0x33383c, roughness: 0.28, metalness: 0.7 });
  const penBarrel = new THREE.Mesh(new THREE.CylinderGeometry(0.019, 0.019, 0.54, 18), penMetal);
  penBarrel.rotation.z = Math.PI / 2;
  penBarrel.castShadow = true;
  pen.add(penBarrel);

  const grip = new THREE.Mesh(
    new THREE.CylinderGeometry(0.02, 0.015, 0.12, 18),
    new THREE.MeshStandardMaterial({ color: 0x26292b, roughness: 0.82 }),
  );
  grip.rotation.z = -Math.PI / 2;
  grip.position.x = 0.33;
  pen.add(grip);

  const nib = new THREE.Mesh(
    new THREE.ConeGeometry(0.016, 0.05, 18),
    new THREE.MeshStandardMaterial({ color: 0xb08d57, roughness: 0.22, metalness: 0.95 }),
  );
  nib.rotation.z = -Math.PI / 2;
  nib.position.x = 0.415;
  pen.add(nib);

  const penCap = new THREE.Mesh(new THREE.CylinderGeometry(0.022, 0.022, 0.16, 18), penMetal);
  penCap.rotation.z = Math.PI / 2;
  penCap.position.x = -0.3;
  penCap.castShadow = true;
  pen.add(penCap);

  const clip = new THREE.Mesh(
    new THREE.BoxGeometry(0.1, 0.005, 0.008),
    new THREE.MeshStandardMaterial({ color: 0xc9c2b5, roughness: 0.25, metalness: 0.9 }),
  );
  clip.position.set(-0.28, 0.025, 0.002);
  clip.rotation.z = 0.06;
  pen.add(clip);

  const band = new THREE.Mesh(
    new THREE.TorusGeometry(0.022, 0.004, 8, 20),
    new THREE.MeshStandardMaterial({ color: 0xe8644c, roughness: 0.35, metalness: 0.2 }),
  );
  band.rotation.y = Math.PI / 2;
  band.position.x = -0.21;
  pen.add(band);

  // 钢笔平放在本子的右前侧（不是叠在封面上——那样远看就是一条黑条），
  // 笔尖朝向左前方，和便签/演草纸形成「刚写完」的动线。
  pen.position.set(5.98, 0.035, 2.02);
  pen.scale.setScalar(1.25);
  pen.rotation.y = 0.62;
  pen.rotation.z = 0.02;
  scene.add(pen);

  // ===================== 桌面道具：演草纸 =====================
  //  本子边上散着两张演草纸：一张几乎摆正、一张被斜着推出去一点，
  //  边缘微微翘起（用很薄的面片 + 顶部一点点抬升模拟纸的弯曲）。
  //  纸上写的是可复现的草稿（restore plan / TODO / 布局示意图）。
  for (const [seed, px, pz, rotY, lift] of [
    [7, 4.95, 1.98, -0.16, 0.004],
    [19, 5.55, 2.28, 0.22, 0.007],
  ] as const) {
    const paper = new THREE.Mesh(
      new THREE.PlaneGeometry(0.82, 1.12),
      new THREE.MeshStandardMaterial({
        map: toTexture(drawScratchPaperTexture(seed), maxAniso),
        roughness: 0.92,
        metalness: 0,
        side: THREE.DoubleSide,
        transparent: true,
      }),
    );
    paper.rotation.x = -Math.PI / 2;
    paper.rotation.z = rotY;
    paper.position.set(px, lift, pz);
    // 纸面起伏：中心微拱，边缘轻抬——只用平面几何做不出弧度，
    // 靠顶点位移给一层很浅的「翘边」，近看才不像一张贴纸。
    paper.receiveShadow = true;
    paper.renderOrder = 1;
    const geo = paper.geometry as THREE.PlaneGeometry;
    const pos = geo.attributes.position as THREE.BufferAttribute;
    for (let i = 0; i < pos.count; i++) {
      const x = pos.getX(i);
      const y = pos.getY(i);
      // 本地 x∈[-.41,.41], y∈[-.56,.56]；角落抬升、中心保持
      const corner = Math.abs(x) * Math.abs(y);
      pos.setZ(i, corner * 0.02);
    }
    geo.computeVertexNormals();
    scene.add(paper);

    // 纸上压着的一张便签贴（黄色小方块，角上微微翘起）
    const sticky = new THREE.Mesh(
      new THREE.PlaneGeometry(0.2, 0.2),
      new THREE.MeshStandardMaterial({ color: 0xf3d766, roughness: 0.85 }),
    );
    sticky.rotation.x = -Math.PI / 2;
    sticky.rotation.z = rotY + 0.12;
    sticky.position.set(px - 0.24, lift + 0.006, pz + 0.3);
    scene.add(sticky);
  }

  /* ---------------- 程序员桌面：只留真正会用到的东西 ---------------- */

  // 1) 显示器背后的 RGB 氛围灯：两片柔光板，颜色缓慢流动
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

  // 2) 桌角植物：虎尾兰式的一簇直立叶。陶盆有釉色、土面有碎石、
  //    叶片是弯曲的贝塞尔轮廓 + 中脉纹理 + 一片片错落生长——
  //    比「压扁的球」更像真植物。
  const plant = new THREE.Group();
  plant.position.set(-7.25, 0, 2.0);
  plant.rotation.y = 0.5;
  scene.add(plant);

  const potTex = toTexture(drawPotTexture(), maxAniso);
  const pot = new THREE.Mesh(
    new THREE.CylinderGeometry(0.27, 0.2, 0.4, 40, 1, true),
    new THREE.MeshStandardMaterial({ map: potTex, roughness: 0.72, side: THREE.DoubleSide }),
  );
  pot.position.y = 0.2;
  pot.castShadow = true;
  plant.add(pot);

  // 盆沿：一圈厚唇，让陶盆不是一根光溜溜的圆柱
  const potRim = new THREE.Mesh(
    new THREE.TorusGeometry(0.268, 0.022, 10, 40),
    new THREE.MeshStandardMaterial({ map: potTex, roughness: 0.66 }),
  );
  potRim.rotation.x = Math.PI / 2;
  potRim.position.y = 0.4;
  potRim.castShadow = true;
  plant.add(potRim);

  const potBottom = new THREE.Mesh(
    new THREE.CircleGeometry(0.2, 32),
    new THREE.MeshStandardMaterial({ map: potTex, roughness: 0.8 }),
  );
  potBottom.rotation.x = Math.PI / 2;
  potBottom.position.y = 0.002;
  plant.add(potBottom);

  const soil = new THREE.Mesh(
    new THREE.CircleGeometry(0.252, 32),
    new THREE.MeshStandardMaterial({ color: 0x3a2a1d, roughness: 0.98 }),
  );
  soil.rotation.x = -Math.PI / 2;
  soil.position.y = 0.388;
  plant.add(soil);

  // 土面碎石：几颗小石子，给「土」而不是「深色圆片」一点质感
  const pebbleMat = new THREE.MeshStandardMaterial({ color: 0x6b5744, roughness: 0.9 });
  const prand = mulberry32(421);
  for (let i = 0; i < 14; i++) {
    const a = prand() * Math.PI * 2;
    const r = 0.06 + prand() * 0.17;
    const pebble = new THREE.Mesh(new THREE.SphereGeometry(0.012 + prand() * 0.012, 6, 5), pebbleMat);
    pebble.position.set(Math.cos(a) * r, 0.394, Math.sin(a) * r);
    pebble.scale.y = 0.6;
    plant.add(pebble);
  }

  const leafGeo = buildLeafGeometry();
  const leafTex = toTexture(drawLeafTexture(), maxAniso);
  const leafMat = new THREE.MeshStandardMaterial({
    map: leafTex,
    roughness: 0.52,
    metalness: 0.02,
    side: THREE.DoubleSide,
  });
  // 每片叶：位置绕盆心一圈、高度/倾角/长度各异；直立叶 + 几片外翻叶，
  // 像一盆养了一阵子的虎尾兰。
  const leaves: Array<[number, number, number, number, number, number]> = [
    // [角度, 半径, 高度, 叶长, 外倾, 绕叶柄扭转]
    [0.2, 0.05, 0.4, 0.95, 0.16, 0.3],
    [0.95, 0.08, 0.39, 0.78, 0.3, -0.2],
    [1.75, 0.11, 0.41, 0.7, 0.42, 0.15],
    [2.6, 0.1, 0.39, 0.86, 0.34, 0.6],
    [3.3, 0.06, 0.4, 0.96, 0.12, -0.34],
    [4.15, 0.12, 0.38, 0.66, 0.48, 0.2],
    [5.0, 0.09, 0.4, 0.8, 0.28, -0.5],
    [5.75, 0.07, 0.395, 0.9, 0.2, 0.42],
  ];
  const plantLeaves: THREE.Mesh[] = [];
  // 两片矮的嫩叶：夹在大叶之间、更靠里，让一盆植物有「新长出来」的层次
  leaves.push([1.35, 0.03, 0.41, 0.5, 0.1, 0.7], [4.6, 0.035, 0.405, 0.46, 0.14, -0.6]);
  leaves.forEach(([ang, rad, height, len, tilt, twist], i) => {
    const leaf = new THREE.Mesh(leafGeo, leafMat);
    leaf.position.set(Math.cos(ang) * rad, height, Math.sin(ang) * rad);
    // 叶片本地 +Y 向上，先向外倾 tilt，再绕自身轴转 twist
    leaf.rotation.set(tilt * Math.sin(ang), ang + Math.PI / 2 + twist, -tilt * Math.cos(ang));
    leaf.scale.set(len * 0.62, len, 1);
    leaf.castShadow = true;
    leaf.userData.phase = i * 0.9;
    leaf.userData.baseRotX = leaf.rotation.x;
    leaf.userData.baseRotZ = leaf.rotation.z;
    plantLeaves.push(leaf);
    plant.add(leaf);
  });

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

  /* ---------------- 桌面上的持续动画（不添东西，只让已有东西会呼吸） ---------------- */

  // 1) 显示器正下方的 RGB 灯条（两段，随氛围灯一起呼吸）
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

  // 2) 键盘背光：MacBook 底盘前沿的一条暖色灯，随打字节奏明暗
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

  // 3) 显示器之间缠着的 Type-C 线：三节折线，有个小弯，暗示桌上全是线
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

  /* 飞行窗口与提示 */
  // 飞行窗口的贴图与 Mac 桌面上的终端窗口同尺寸、同进度源：落地时
  // 像素级接续，不会有内容跳变，也不会被横向拉伸。
  const [flyerCanvas, flyerCtx] = makeCanvas(MAC_WINDOW.w, MAC_WINDOW.h);
  paintSession(flyerCtx, MAC_WINDOW.w, MAC_WINDOW.h, MAC_IDLE_PROGRESS, true);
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
  // 落点不是「整块屏幕」，而是 Mac 桌面上那块终端窗口的位置：
  // 窗口落地时 Dock 与壁纸仍然露在四周，才像真的 macOS。
  const landPose = readPose(macScreen);
  {
    const right = new THREE.Vector3(1, 0, 0).applyQuaternion(landPose.quat);
    const up = new THREE.Vector3(0, 1, 0).applyQuaternion(landPose.quat);
    const cx = (MAC_WINDOW.x + MAC_WINDOW.w / 2) / 1400;
    const cy = (MAC_WINDOW.y + MAC_WINDOW.h / 2) / 844;
    landPose.pos
      .addScaledVector(right, (cx - 0.5) * MAC_SCREEN.width)
      .addScaledVector(up, (0.5 - cy) * MAC_SCREEN.height);
    landPose.scale.set(
      landPose.scale.x * (MAC_WINDOW.w / 1400),
      landPose.scale.y * (MAC_WINDOW.h / 844),
      1,
    );
  }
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
  // 屏幕上「已经画出来」的那一帧的进度。键盘高亮直接读它，
  // 而不是再用 t 推一个理论上应该到哪儿的进度——纹理重绘有节流，
  // 用理论值会让手指比屏幕快半拍。
  let lastPaintProgress = MAC_IDLE_PROGRESS;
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

  let lastReportedPhase: HeroPhase | null = null;

  function reportPhase(phase: HeroPhase, windowID: number) {
    if (phase === lastReportedPhase) return;
    lastReportedPhase = phase;
    options.onPhaseChange?.(phase, { windowID });
  }

  function renderAt(time: number) {
    const { phases, cycle } = HERO_SCENE;
    const t = ((time % cycle) + cycle) % cycle;

    const flyerFlying =
      (t >= phases.fly[0] && t < phases.fly[1]) || (t >= phases.back[0] && t < phases.back[1]);
    const landed = t >= phases.fly[1] && t < phases.back[0];

    // 阶段播报（页面字幕与画面同源；只在切换时触发一次）
    const phase: HeroPhase =
      t < phases.fly[0]
        ? 'select'
        : t < phases.fly[1]
          ? 'fly'
          : t < phases.back[0]
            ? 'landed'
            : t < phases.back[1]
              ? 'back'
              : 'idle';
    reportPhase(phase, selectedTile.spec.seed);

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
      // 点下去那一下，窗口随点击「被按实」：轻微下沉 + 回弹，比纯呼吸更像
      // 真的被选中了（旧版只有 scale 呼吸，点击反馈全靠光标缩小）。
      selectedTile.group.position.z = click * 0.006;
    } else {
      selectedTile.group.scale.set(1, 1, 1);
      selectedTile.group.position.z = 0;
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

    // Mac 屏幕下方的柔光：窗口落到屏幕上时屏幕本身亮起来，
    // 桌面那片反射也跟着亮一档（不是「被挡住变暗」——真实 OLED 盖上去，
    // 光会从窗口周围的缝隙漏出来，桌面反而更亮）。
    {
      const glowMat = macGlow.material as THREE.MeshBasicMaterial;
      const target = landed ? 0.52 : flyerFlying ? 0.30 : 0.42;
      glowMat.opacity = lerp(glowMat.opacity, target, 0.16);
    }

    // 平铺窗口：日志匀速向上滚动 + working 状态点呼吸（方向见 logScrollOffset）
    for (const tile of [...monitorL.tiles, ...monitorR.tiles]) {
      const base = (tile.spec.seed % 17) / 17;
      tile.log.offset.y = logScrollOffset(base, t, tile.spec.speed);
      (tile.dot.material as THREE.MeshBasicMaterial).opacity =
        0.3 + 0.7 * (0.5 + 0.5 * Math.sin(t * 2.1 + tile.spec.seed * 0.37));
    }

    // 全屏会话按时间回放：起飞时接续副屏里的进度，落地后从打字一路推进到构建通过
    // 回放起点对齐 MacBook 屏幕上的「闲置态」（进度 0.22）：窗口飞出去时
    // 终端内容接着它离开时的样子继续，而不是突然跳回启动第一行。
    if (flyer.visible && Math.abs(t - lastFlyerPaint) > 0.085) {
      const travel = clamp01((t - phases.fly[0]) / (phases.hold[1] - phases.fly[0]));
      const progress = MAC_IDLE_PROGRESS + travel * (1 - MAC_IDLE_PROGRESS);
      paintSession(flyerCtx, MAC_WINDOW.w, MAC_WINDOW.h, progress, true);
      terminalTex.needsUpdate = true;
      lastFlyerPaint = t;
      lastPaintProgress = progress;
    }

    // 键盘高亮跟随屏幕上「真正画出来」的那一帧：打字 → Enter → ⌃Q 返回。
    // 只在窗口落在 MacBook 上时亮：飞行途中屏幕上看到的还是旧画面，
    // 这时敲键反而对不上；落地后键位与输入条逐字同步。
    if (landed) {
      const pressed = keyboardKeys(t, lastPaintProgress);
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

    // 桌面绿植的叶片：极轻微的呼吸式摆动（不是「各转各的」——所有叶片
    // 共享同一个缓慢周期，只是相位错开，像一盆被空调微风轻轻带动的植物）。
    // 幅度只有零点几度，静态帧看不出跳动，动起来才有一点点生命感。
    for (const leaf of plantLeaves) {
      const phase = (leaf.userData.phase as number) || 0;
      const sway = Math.sin(t * 0.9 + phase) * 0.012;
      leaf.rotation.x = (leaf.userData.baseRotX as number) + sway;
      leaf.rotation.z = (leaf.userData.baseRotZ as number) - sway * 0.6;
    }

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
      // 自动化校验用：返回「屏幕上已经画出的输入」和「此刻键盘亮着的键」，
      // 两者必须一一对应（打字阶段最后落的字 == 亮起的键）。
      probe: () => ({
        progress: lastPaintProgress,
        typed: CLI_TYPED.slice(0, onScreenTypedCount(lastPaintProgress)),
        keys: [...keyboardKeys(manualTime, lastPaintProgress)].sort(),
      }),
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
