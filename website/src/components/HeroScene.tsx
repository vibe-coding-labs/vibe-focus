import React, { useEffect, useRef, useState } from 'react';
import { createHeroScene, type HeroPhase, type HeroSceneHandle } from '../three/heroScene';

/**
 * 首屏 3D 桌面演示：书桌 + MacBook + 两块 2×3 外接屏。
 * 场景细节与时间轴见 src/three/heroScene.ts；这里只负责挂载、卸载与降级。
 *
 * 画布在 effect 里新建并挂到容器上：React StrictMode 会双调用 effect，
 * 复用同一个 <canvas> 会让首次渲染的 WebGL 上下文在 dispose 后带着
 * 「已丢失」状态进入第二次初始化；每次挂载都换一块新画布最稳。
 */
/** 每个阶段对应的字幕（与现场同一时间轴：阶段由场景回调直接播报）。 */
const PHASE_CAPTION: Record<HeroPhase, React.ReactNode> = {
  select: (
    <>
      <strong>选中副屏里的一格</strong>Claude 会话就在这扇窗
    </>
  ),
  fly: (
    <>
      <strong>窗口离开副屏</strong>沿弧线滑向主屏，边飞边长大
    </>
  ),
  landed: (
    <>
      <strong>落定 · 键盘跟着回放</strong>再按 ⌃Q，原路返回
    </>
  ),
  back: (
    <>
      <strong>⌃Q 返回</strong>缩回原来那一格
    </>
  ),
  idle: (
    <>
      <strong>一个循环结束</strong>副屏继续跑它们的会话
    </>
  ),
};

export function HeroScene() {
  const hostRef = useRef<HTMLDivElement>(null);
  const [failed, setFailed] = useState(false);
  const [phase, setPhase] = useState<HeroPhase>('select');

  useEffect(() => {
    const host = hostRef.current;
    if (!host) return;

    const canvas = document.createElement('canvas');
    canvas.className = 'hero-scene-canvas';
    canvas.setAttribute('role', 'img');
    canvas.setAttribute(
      'aria-label',
      '3D 演示：书桌上一台 MacBook 与两块外接显示器。外接屏各铺 2×3 个窗口，MacBook 屏幕上是一个全屏窗口。左副屏中的 Claude 终端被选中后飞到 MacBook 上放大铺满，再按 ⌃Q 精确飞回原格。',
    );
    host.appendChild(canvas);

    let handle: HeroSceneHandle | null = null;
    try {
      handle = createHeroScene(canvas, {
        // 字幕跟画面走同一个时间轴：阶段由场景在 renderAt 里播报
        onPhaseChange: (next) => setPhase(next),
      });
      handle.start();
      // 等第一帧真正画到画布上再淡入：初始化纹理/着色器期间浏览器会先
      // 显示一块空白画布（甚至占位图标），直接露出很突兀。
      requestAnimationFrame(() => {
        requestAnimationFrame(() => canvas.classList.add('is-ready'));
      });
    } catch (error) {
      console.error('[hero-scene] WebGL 初始化失败', error);
      setFailed(true);
      canvas.remove();
      return;
    }

    // 自动化截图用：开发态暴露时间轴定位
    if (import.meta.env.DEV) {
      (window as unknown as { __vibeHeroScene?: HeroSceneHandle }).__vibeHeroScene = handle;
    }

    return () => {
      handle?.dispose();
      canvas.remove();
      if (import.meta.env.DEV) {
        delete (window as unknown as { __vibeHeroScene?: HeroSceneHandle }).__vibeHeroScene;
      }
    };
  }, []);

  return (
    <div className="hero-scene">
      <div className="hero-scene-panel" ref={hostRef}>
        {failed && (
          <p className="hero-scene-fallback">
            当前浏览器未启用 WebGL，无法显示 3D 桌面演示。
          </p>
        )}
      </div>
      <div className="hero-scene-captions">
        <span className="wf-caption" key={`live-${phase}`}>
          {PHASE_CAPTION[phase]}
        </span>
        <span className="wf-caption" key="cycle">
          <strong>11.6s 循环</strong>页面滚动到哪，它就在哪跑
        </span>
      </div>
    </div>
  );
}
