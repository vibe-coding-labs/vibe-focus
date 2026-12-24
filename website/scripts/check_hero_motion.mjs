#!/usr/bin/env node
/**
 * check_hero_motion.mjs — 首屏 3D 桌面演示的确定性门禁（只读）。
 *
 * 首屏已从纯 CSS 动画迁移到 Three.js（2026-12-04）：书桌 + MacBook + 两块
 * 2×3 外接屏，窗口从副屏飞到 MacBook 铺满、再按 ⌃Q 飞回。CSS 关键帧时代
 * 的 wf-fly 几何校验随之退场，改为守护 3D 场景的结构与关键行为：
 *
 *   0) @keyframes 必须位于顶层。2026-12-04 实锤过生成器把 keyframes 写进
 *      选择器规则内部、整段被浏览器丢弃的事故；页面其余 CSS 动画仍受此约束。
 *   1) 关键帧不得动画 left/top/width/height/margin 等布局属性（逐帧重排）。
 *   2) 首屏必须渲染 <HeroScene>（不再回退到旧 CSS 舞台）。
 *   3) 场景模块必须包含：WebGL 渲染器、11.6s 五阶段时间轴、2×3 平铺
 *      （cols=3 / rows=2）、滚动日志、显示器品牌铭牌、点选指针、MacBook
 *      全屏会话与键盘按键动画、reduced-motion 静态帧。
 *   4) 画布必须每次挂载新建、卸载时移除。React StrictMode 会双调用 effect，
 *      复用同一 <canvas> 会让已 dispose 的 WebGL 上下文进入第二次初始化，
 *      线上表现为面板空白（开发态实锤）——这条防止回归。
 *
 * 用法：node website/scripts/check_hero_motion.mjs
 */

import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..');
const css = readFileSync(join(ROOT, 'src', 'styles.css'), 'utf-8');
const app = readFileSync(join(ROOT, 'src', 'App.tsx'), 'utf-8');
const scene = readFileSync(join(ROOT, 'src', 'three', 'heroScene.ts'), 'utf-8');
const host = readFileSync(join(ROOT, 'src', 'components', 'HeroScene.tsx'), 'utf-8');

const failures = [];
const notes = [];

/* ---------- 0) @keyframes 必须在顶层 ---------- */
{
  const stripped = css.replace(/\/\*[\s\S]*?\*\//g, '');
  let depth = 0;
  const nested = [];
  for (let i = 0; i < stripped.length; i++) {
    const ch = stripped[i];
    if (ch === '{') depth++;
    else if (ch === '}') depth = Math.max(0, depth - 1);
    else if (ch === '@' && stripped.startsWith('@keyframes', i) && depth > 0) {
      const name = /@keyframes\s+([A-Za-z0-9_-]+)/.exec(stripped.slice(i))?.[1] ?? '?';
      nested.push(`${name}（嵌套深度 ${depth}）`);
    }
  }
  if (nested.length) {
    failures.push(`@keyframes 被写进了选择器规则内部，浏览器会整段丢弃：${nested.join('、')}`);
  }
  notes.push('@keyframes 顶层结构检查');
}

/* ---------- 1) 关键帧不得动画布局属性 ---------- */
{
  const kfBlocks = [...css.matchAll(/@keyframes\s+([A-Za-z0-9_-]+)\s*\{([\s\S]*?)\n\}/g)];
  const LAYOUT_PROPS = /\b(left|top|right|bottom|width|height|margin[a-z-]*|padding[a-z-]*)\s*:/;
  for (const [, name, body] of kfBlocks) {
    const offending = LAYOUT_PROPS.exec(body);
    if (offending) {
      failures.push(`@keyframes ${name} 动画了布局属性 "${offending[1]}"（应走 transform/opacity）`);
    }
  }
  notes.push(`扫描 ${kfBlocks.length} 组 @keyframes 的动画属性`);
}

/* ---------- 2) 首屏必须使用 3D 场景组件 ---------- */
{
  if (!/import\s*\{\s*HeroScene\s*\}\s*from\s*['"]\.\/components\/HeroScene['"]/.test(app)) {
    failures.push('App.tsx 没有引入 <HeroScene>（首屏 3D 场景缺失）');
  }
  if (!/<HeroScene\s*\/>/.test(app)) {
    failures.push('App.tsx 没有渲染 <HeroScene />');
  }
  if (/WindowFlowAnim|wf-stage|wf-fly/.test(app)) {
    failures.push('App.tsx 仍残留旧 CSS 首屏动画（WindowFlowAnim / wf-stage / wf-fly）');
  }
  notes.push('首屏组件接线检查');
}

/* ---------- 3) 3D 场景结构 ---------- */
{
  const required = [
    [/new THREE\.WebGLRenderer\s*\(/, 'WebGLRenderer 初始化'],
    [/requestAnimationFrame\s*\(/, 'requestAnimationFrame 渲染循环'],
    [/prefers-reduced-motion/, 'reduced-motion 静态帧'],
    [/cols:\s*3/, '外接屏 3 列平铺'],
    [/rows:\s*2/, '外接屏 2 行平铺'],
    [/function drawMacScreenTexture/, 'MacBook 桌面（菜单栏 + Dock + 待命终端）贴图'],
    [/function paintSession/, '全屏 Claude Code 会话绘制'],
    [/function drawBrandTexture/, '显示器品牌铭牌'],
    [/function drawCursorTexture/, '点选窗口的鼠标指针'],
    [/THREE\.RepeatWrapping/, '平铺窗口日志循环滚动'],
    [/tile\.log\.offset\.y\s*=/, '日志纹理会随时间滚动'],
    [/function drawKeyboardTexture/, 'MacBook 键盘/触控板贴图'],
    [/function keyboardKeys/, '键盘高亮与屏幕交互同步'],
    [/function movePose/, '窗口搬家的位置/缩放曲线'],
    [/webglcontextrestored/, 'WebGL 上下文恢复重绘'],
    // 2026-12-08 起：键盘高亮必须和 CLI 输入框的真实打字节奏同源
    [/const typed = CLI_TYPED;/, '键盘高亮读取真实待敲指令'],
    [/qPress/, '⌃Q 键盘高亮与键帽按下同拍'],
    // 键盘高亮读「屏幕上已经画出来的那一帧进度」，而不是再按理论时间推，
    // 否则纹理重绘节流时手指会比屏幕快半拍。
    [/lastPaintProgress/, '键盘高亮跟随屏幕上已绘制的打字进度'],
    // 程序坞只属于 MacBook 主屏；外接屏各自的桌面不画 Dock。
    [/const dockW/, 'MacBook 屏幕上的程序坞'],
    [/const MAC_WINDOW = \{/, 'Mac 桌面里终端窗口的落点（窗口落在这里而不是铺满整屏）'],
    // 桌面只留程序员真正会放的东西（杯子 / 本子 / 绿植），别再摆装饰小物。
    [/\bconst tumblerGroup\b/, '桌面吨吨桶（大水壶）'],
    [/\bconst plant\b/, '桌面绿植'],
    // 2026-12-24：页面字幕必须跟场景同一时间轴（阶段回调），不许写死两句话
    [/export type HeroPhase/, '场景阶段类型（页面字幕与画面同拍）'],
    [/onPhaseChange\?\s*\.\s*\(|options\.onPhaseChange/, '阶段变化回调'],
    [/reportPhase\(phase, selectedTile\.spec\.seed\)/, 'renderAt 内播报阶段'],
  ];
  // 字幕联动在组件层：场景播报阶段，组件按阶段换文案
  if (!/PHASE_CAPTION/.test(host) || !/onPhaseChange/.test(host)) {
    failures.push('HeroScene.tsx 没有按阶段切换字幕（字幕必须跟场景同一时间轴）');
  }
  for (const [re, label] of required) {
    if (!re.test(scene)) failures.push(`heroScene.ts 缺少${label}`);
  }

  // 五阶段时间轴：select → fly → hold（含 ⌃Q 提示）→ back → idle
  for (const phase of ['select', 'fly', 'hold', 'back', 'idle']) {
    if (!new RegExp(`${phase}:\\s*\\[`).test(scene)) {
      failures.push(`heroScene.ts 时间轴缺少阶段 "${phase}"`);
    }
  }
  if (!/cycle:\s*11\.6/.test(scene)) {
    failures.push('heroScene.ts 循环时长应为 11.6s（与门禁约定一致）');
  }

  // 2×3 要像一整块窗口网格，而不是六张各占一格的卡片：缝隙必须很细。
  {
    const gap = Number(/const TILE = \{[^}]*gap:\s*([\d.]+)/.exec(scene)?.[1]);
    const marginX = Number(/const TILE = \{[^}]*marginX:\s*([\d.]+)/.exec(scene)?.[1]);
    if (!(gap <= 0.02)) failures.push(`外接屏平铺缝隙 gap=${gap} 太大（应 ≤0.02，2×3 要紧凑）`);
    if (!(marginX <= 0.05)) failures.push(`外接屏左右边距 marginX=${marginX} 太大（应 ≤0.05）`);
  }

  // 程序坞只在主屏：外接屏的 drawDesktopTexture 里出现 dockW 就是又画回去了。
  {
    const body = /function drawDesktopTexture[\s\S]*?\n\}/.exec(scene)?.[0] ?? '';
    if (/dockW|dockX/.test(body)) {
      failures.push('drawDesktopTexture 又在画 Dock 了——程序坞只应在 MacBook 屏幕上');
    }
  }

  // 窗口落点必须缩进 Mac 终端窗口矩形，四周留出壁纸和 Dock。
  {
    if (!/MAC_WINDOW\.w \/ 1400/.test(scene) || !/MAC_WINDOW\.h \/ 844/.test(scene)) {
      failures.push('窗口落点没有按 MAC_WINDOW 缩放进 Mac 桌面的终端窗口（会盖住 Dock）');
    }
  }

  // 键盘只在窗口落地后才亮：飞行途中屏幕还显示旧画面，亮键必然对不上。
  {
    if (!/if \(landed\) \{\s*\n\s*const pressed = keyboardKeys/.test(scene)) {
      failures.push('键盘高亮没有绑定 landed（飞行途中就亮键会与屏幕对不上）');
    }
  }
  // 日志滚动方向：真实终端是「文字向上、新行从底部来」。Three.js 的
  // offset.y 递增会让内容向下滑（2026-12-23 线上实锤「从上往下滚」）。
  // 守护点：滚动必须走 logScrollOffset()，函数体里 offset 是对时间做减法。
  {
    if (!/function logScrollOffset\s*\(/.test(scene)) {
      failures.push('heroScene.ts 缺少 logScrollOffset()（滚动方向唯一定义处）');
    }
    const body = /function logScrollOffset[\s\S]*?\n\}/.exec(scene)?.[0] ?? '';
    if (!/base\s*-\s*elapsed\s*\*\s*speed/.test(body)) {
      failures.push('logScrollOffset 没有对时间做减法——offset.y 递增会让日志从上往下滚（与真实终端相反）');
    }
    if (!/tile\.log\.offset\.y\s*=\s*logScrollOffset\(/.test(scene)) {
      failures.push('平铺日志没有用 logScrollOffset() 更新 offset（方向会漂移回旧的递增写法）');
    }
    // 回归锁：不得再出现「base + t * speed」这种正向滚动写法
    if (/offset\.y\s*=\s*\(\s*base\s*\+/.test(scene)) {
      failures.push('又出现了 offset.y = base + t*speed 的正向滚动（应从下往上滚）');
    }
  }
  notes.push('场景结构 / 时间轴 / 2×3 平铺 / 日志滚动方向检查');
}

/* ---------- 4) 每次挂载使用全新画布 ---------- */
{
  if (!/document\.createElement\(\s*['"]canvas['"]\s*\)/.test(host)) {
    failures.push('HeroScene.tsx 没有在挂载时新建 <canvas>（StrictMode 下复用旧画布会导致空白）');
  }
  if (!/canvas\.remove\(\)/.test(host)) {
    failures.push('HeroScene.tsx 卸载时没有移除画布');
  }
  if (!/handle\?\.dispose\(\)|handle\.dispose\(\)/.test(host)) {
    failures.push('HeroScene.tsx 卸载时没有释放 3D 场景资源');
  }
  notes.push('画布生命周期（StrictMode 双挂载）检查');
}

/* ---------- 5) 3D 面板样式 ---------- */
{
  if (!/\.hero-scene-panel\s*\{[^}]*aspect-ratio:/.test(css)) {
    failures.push('styles.css 缺少 .hero-scene-panel 的 aspect-ratio（3D 画布没有确定高度）');
  }
  if (!/\.hero-scene-canvas\s*\{[^}]*width:\s*100%/.test(css)) {
    failures.push('styles.css 缺少 .hero-scene-canvas 的宽度铺满规则');
  }
  notes.push('3D 面板样式检查');
}

/* ---------- 输出 ---------- */
for (const n of notes) console.log(`  · ${n}`);
if (failures.length) {
  console.error('\nFAIL check_hero_motion:');
  for (const f of failures) console.error(`  ✗ ${f}`);
  process.exit(1);
}
console.log('\nPASS check_hero_motion: 组件接线 + 五阶段时间轴 + 2×3 平铺 + 画布生命周期 全部满足');
