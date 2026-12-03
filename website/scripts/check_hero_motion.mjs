#!/usr/bin/env node
/**
 * check_hero_motion.mjs — 首屏动画的确定性门禁（只读）。
 *
 * 检查五件事，任何一条不满足即 exit 1：
 *   0) 结构：@keyframes 必须位于顶层。2026-12-04 实锤——生成器把 wf-motion
 *      写进了 .wf-win 规则内部，整段 keyframes 被浏览器丢弃，飞行窗口永远 opacity:0，
 *      用户「看不到窗口在切换」的根因。嵌套 keyframes 一律判失败。
 *   1) 合成通道约束：wf-fly 之外的视觉元素不得动画 left/top/width/height/margin
 *      （布局属性每帧重排 = 卡顿根因，见 commit 4b85ec1）。
 *   2) 唯一性：wf-fly 只能有一份，且 .wf-win 必须真的引用它（防止动画静默失效）。
 *   3) 端点覆盖：rest（副屏 1 第 5 格）与 landing（主屏大窗口）两端都必须有关键帧，
 *      且 rest 不可见、landing 完全可见——保证「窗口确实飞过来」能看见。
 *   4) 几何一致：rest 的 translate/scale 必须与 rest/landing 矩形换算一致
 *      （防止改了布局却忘记回填 keyframes，见 commit f7914e6 的归位偏移事故）。
 *
 * 用法：node website/scripts/check_hero_motion.mjs [styles.css 路径]
 */

import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..');
const cssPath = process.argv[2] ?? join(ROOT, 'src', 'styles.css');
const css = readFileSync(cssPath, 'utf-8');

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

/* ---------- 1) 合成通道约束 ---------- */
const kfBlocks = [...css.matchAll(/@keyframes\s+([A-Za-z0-9_-]+)\s*\{([\s\S]*?)\n\}/g)];
const LAYOUT_PROPS = /\b(left|top|right|bottom|width|height|margin[a-z-]*|padding[a-z-]*)\s*:/;
for (const [, name, body] of kfBlocks) {
  const offending = LAYOUT_PROPS.exec(body);
  if (offending) {
    failures.push(`@keyframes ${name} 动画了布局属性 "${offending[1]}"（应走 transform/opacity）`);
  }
}
notes.push(`扫描 ${kfBlocks.length} 组 @keyframes 的动画属性`);

/* ---------- 2) wf-fly 唯一且被 .wf-win 引用 ---------- */
{
  const dupes = [...css.matchAll(/@keyframes\s+wf-fly\s*\{/g)].length;
  if (dupes !== 1) {
    failures.push(`@keyframes wf-fly 出现 ${dupes} 次（必须恰好 1 次）`);
  }
  if (!/\.wf-win\s*\{[^}]*animation:\s*wf-fly\b/.test(css)) {
    failures.push('.wf-win 没有引用 animation: wf-fly（飞行窗口不会动）');
  }
}

/* ---------- 3) + 4) 解析关键帧，校验端点与几何 ---------- */
const wf = css.match(/@keyframes\s+wf-fly\s*\{([\s\S]*?)\n\}/);
if (!wf) {
  failures.push('未找到 @keyframes wf-fly（首屏主动画）');
} else {
  const body = wf[1];
  const frames = [];
  for (const m of body.matchAll(/([^{}]+)\{([^{}]*)\}/g)) {
    const selectors = m[1].split(',').map((s) => parseFloat(s)).filter((n) => Number.isFinite(n));
    const tf = /transform:\s*translate\(\s*([-\d.]+)%?\s*,\s*([-\d.]+)%?\s*\)\s*scale\(\s*([-\d.]+)\s*,\s*([-\d.]+)\s*\)/.exec(m[2]);
    const op = /opacity:\s*([\d.]+)/.exec(m[2]);
    if (!tf || !op) {
      failures.push(`wf-fly 关键帧缺少 translate/scale/opacity：${m[0].slice(0, 60).replace(/\s+/g, ' ')}`);
      continue;
    }
    for (const pct of selectors) {
      frames.push({ pct, tx: +tf[1], ty: +tf[2], sx: +tf[3], sy: +tf[4], op: +op[1] });
    }
  }
  if (frames.length < 6) {
    failures.push(`wf-fly 关键帧样本过少（${frames.length}）`);
  } else {
    const near = (a, b, eps) => Math.abs(a - b) <= eps;
    // 新几何（与 styles.css 中的 .wf-mon / .wf-main-win 对应）
    const REST = { tx: 12.0, ty: -72.71, sx: 0.1278, sy: 0.2642 };
    const rest = frames.find((f) => near(f.tx, REST.tx, 0.15) && near(f.ty, REST.ty, 0.2));
    const land = frames.find((f) => near(f.tx, 0, 0.001) && near(f.ty, 0, 0.001));
    if (!rest) {
      failures.push('wf-fly 缺少 rest 端点（translate ≈ (12.00%, -72.71%)，副屏 1 第 5 格）');
    } else {
      if (!near(rest.sx, REST.sx, 0.002) || !near(rest.sy, REST.sy, 0.002)) {
        failures.push(`wf-fly rest 尺寸 ${rest.sx}/${rest.sy} 与布局换算值 ${REST.sx}/${REST.sy} 不一致`);
      }
      if (rest.op > 0.05) failures.push(`wf-fly rest 端点 opacity=${rest.op}（静止态应不可见，由 .wf-mini 顶上）`);
    }
    if (!land) {
      failures.push('wf-fly 缺少 landing 端点（translate ≈ 0，主屏大窗口）');
    } else {
      if (!near(land.sx, 1, 0.02) || !near(land.sy, 1, 0.02)) {
        failures.push(`wf-fly landing 尺寸 ${land.sx}/${land.sy}（应铺满主屏大窗口，scale≈1）`);
      }
      if (land.op < 0.95) failures.push(`wf-fly landing 端点 opacity=${land.op}（落到主屏时必须可见）`);
    }
    // 可见性：飞行中至少有一帧 opacity≈1 且处于两端点之间
    const midVisible = frames.some((f) => f.pct > 8 && f.pct < 30 && f.op > 0.95);
    if (!midVisible) failures.push('wf-fly 飞行段没有任何 opacity≈1 的帧（窗口在途中隐身）');
    notes.push(`wf-fly ${frames.length} 帧，rest/landing 端点与几何一致`);
  }
}

/* ---------- 输出 ---------- */
for (const n of notes) console.log(`  · ${n}`);
if (failures.length) {
  console.error('\nFAIL check_hero_motion:');
  for (const f of failures) console.error(`  ✗ ${f}`);
  process.exit(1);
}
console.log('\nPASS check_hero_motion: 顶层结构 + 合成通道 + 可见性 + 端点几何 全部满足');
