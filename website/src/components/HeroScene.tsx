import { useEffect, useRef, useState } from 'react';
import { createHeroScene, type HeroSceneHandle } from '../three/heroScene';

/**
 * 首屏 3D 桌面演示：书桌 + MacBook + 两块 2×3 外接屏。
 * 场景细节与时间轴见 src/three/heroScene.ts；这里只负责挂载、卸载与降级。
 *
 * 画布在 effect 里新建并挂到容器上：React StrictMode 会双调用 effect，
 * 复用同一个 <canvas> 会让首次渲染的 WebGL 上下文在 dispose 后带着
 * 「已丢失」状态进入第二次初始化；每次挂载都换一块新画布最稳。
 */
export function HeroScene() {
  const hostRef = useRef<HTMLDivElement>(null);
  const [failed, setFailed] = useState(false);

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
      handle = createHeroScene(canvas);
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
        <span className="wf-caption">
          <strong>Claude 完成响应</strong>窗口自己过来
        </span>
        <span className="wf-caption">
          <strong>再按 ⌃Q</strong>精确回到原位
        </span>
      </div>
    </div>
  );
}
