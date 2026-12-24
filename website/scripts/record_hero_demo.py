#!/usr/bin/env python3
"""
record_hero_demo.py — 把首屏 3D 桌面动画录成可嵌入 README / 文档的动图。

为什么不用「实拍」：
  heroScene 暴露了 `window.__vibeHeroScene.seek(seconds)`（仅 dev 构建），
  它会把时间轴同步渲染到指定时刻。逐帧 seek + 截图 = 定帧精确、可复现、
  不依赖机器性能（实拍录屏会因掉帧/加载抖动出现节奏漂移）。产物拿到帧序列后
  由 ffmpeg 合成 GIF / MP4，尺寸与裁剪统一在这里定义。

用法（在本仓库根目录跑，先起 dev server 或 preview）：

  cd website && npx vite --port 5179 --strictPort --host 127.0.0.1 &
  python3 -P website/scripts/record_hero_demo.py \
      --url http://127.0.0.1:5179/vibe-focus/ \
      --out website/public/demos/hero-demo.gif \
      --width 960 --fps 24 --loop

  # 也可以同时产出一份 MP4（更小、可在 README 用 <video> 展示）
  ... --mp4 website/public/demos/hero-demo.mp4

说明：
  - 依赖：本机 Playwright（python 包）+ 已安装的 Chromium；ffmpeg。
  - Chromium 用 SwiftShader 软渲染，保证在无 GPU 的 CI/服务器上也能出帧。
  - 裁剪区域默认按 <canvas> 元素本身截取（去掉页面其他 UI），
    用 --clip-* 可手工微调取景。
  - 帧率与时长：一个完整循环是 HERO_SCENE.cycle = 11.6s；
    默认录一整圈（--seconds 默认 11.6），GIF 体积靠 --width/--fps 控制。
"""

from __future__ import annotations

import argparse
import asyncio
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from playwright.async_api import async_playwright


def find_chromium() -> str | None:
    """优先用 Playwright 缓存里已安装的 Chromium；找不到就让 Playwright 自己选。"""
    cache = Path.home() / ".cache" / "ms-playwright"
    if cache.is_dir():
        for build in sorted(cache.iterdir(), reverse=True):
            if not build.name.startswith("chromium-"):
                continue
            for rel in ("chrome-linux/chrome", "chrome-linux64/chrome", "chrome-mac/Chromium.app/Contents/MacOS/Chromium"):
                candidate = build / rel
                if candidate.is_file():
                    return str(candidate)
    return None


async def capture(
    url: str,
    out_dir: Path,
    seconds: float,
    fps: int,
    width: int,
    height: int | None,
    clip: tuple[int, int, int, int] | None,
    wait_ms: int,
    scale: float = 1.5,
) -> tuple[int, int]:
    exe = find_chromium()
    async with async_playwright() as p:
        browser = await p.chromium.launch(
            executable_path=exe,
            args=[
                "--use-gl=angle",
                "--use-angle=swiftshader",
                "--enable-unsafe-swiftshader",
                "--ignore-gpu-blocklist",
            ],
        )
        page = await browser.new_page(
            viewport={"width": 1440, "height": 900},
            # 1.5x 渲染：比 1x 边缘干净，又比 2x 每帧少截 44% 像素——
            # 2x 时 232 帧要 3 分钟以上（实测卡住），1.5x 约 1 分钟内。
            device_scale_factor=scale,
        )
        await page.goto(url, wait_until="networkidle", timeout=90_000)
        # 场景需要两帧初始化（纹理/着色器）；等它把 debug 钩子挂上。
        await page.wait_for_function(
            "() => !!(window.__vibeHeroScene && window.__vibeHeroScene.seek)", timeout=30_000
        )
        await page.wait_for_timeout(wait_ms)

        canvas = await page.query_selector("canvas.hero-scene-canvas")
        if canvas is None:
            raise RuntimeError("找不到 canvas.hero-scene-canvas（页面没渲染 3D 场景？）")
        await canvas.scroll_into_view_if_needed()
        await page.wait_for_timeout(400)

        # 先 seek 到 0，让手动时间轴模式接管（此后所有帧都由我们定）。
        await page.evaluate("() => window.__vibeHeroScene.seek(0)")

        box = await canvas.bounding_box()
        if box is None:
            raise RuntimeError("canvas 没有布局尺寸")
        cx, cy, cw, ch = clip if clip else (int(box["x"]), int(box["y"]), int(box["width"]), int(box["height"]))
        # 目标尺寸等比换算（2x 设备像素比在截图里已经生效，这里只按 CSS 尺寸缩放）
        if height is None:
            height = round(width * ch / cw)
        # 用 clip 区域截图尺寸做 copy 目标：先截 2x，再统一缩到 (width, height)

        total = max(1, round(seconds * fps))
        for i in range(total):
            t = i / fps
            await page.evaluate("(t) => window.__vibeHeroScene.seek(t)", t)
            # 等一帧合成完成（两次 rAF），再截图，避免截到半更新的画布
            await page.evaluate("() => new Promise(r => requestAnimationFrame(() => requestAnimationFrame(r)))")
            await page.screenshot(
                path=str(out_dir / f"frame-{i:04d}.png"),
                clip={"x": cx, "y": cy, "width": cw, "height": ch},
            )
        await browser.close()
        return width, height


def subsample_frames(frames_dir: Path, src_fps: int, gif_fps: int) -> Path:
    """
    按序号抽帧到 gif_fps（src_fps 必须整除 gif_fps 比，例如 20→15 每 4 取 3）。
    为什么不用 ffmpeg 的 fps 滤镜：fps 滤镜在 PNG 序列输入上会把时间戳重排成
    连续 1/gif_fps，抽掉的帧多了以后整段动画会被「挤快」（实测 11.6s → 7s）；
    显式按序号复制帧，时间戳就永远是 n/gif_fps，节奏精确。
    """
    if gif_fps == src_fps:
        return frames_dir
    if gif_fps > src_fps or gif_fps <= 0:
        raise SystemExit(f"--gif-fps 必须 ≤ --fps（{gif_fps} > {src_fps}）")
    # 比例可不为整数（20→15 = 每 4 帧取 3 帧）。实现：在 src_fps 网格上
    # 取第 floor(k * src/gif) 帧，循环长度按整数倍延长保证循环接缝处节奏连续。
    out_dir = frames_dir / f"gif{gif_fps}"
    out_dir.mkdir(exist_ok=True)
    frames = sorted(frames_dir.glob("frame-*.png"))
    ratio = src_fps / gif_fps
    last = -1
    kept: list[Path] = []
    k = 0
    while True:
        idx = int(round(k * ratio))
        if idx >= len(frames):
            break
        if idx != last:
            kept.append(frames[idx])
            last = idx
        k += 1
    for n, p in enumerate(kept):
        (out_dir / f"frame-{n:04d}.png").write_bytes(p.read_bytes())
    print(f"subsampled {len(kept)} / {len(frames)} frames -> {gif_fps}fps")
    return out_dir


def build_gif(frames_dir: Path, out: Path, width: int, fps: int, loop: bool, colors: int) -> None:
    """
    合成 GIF。两个关键点（都踩过坑）：
      1. **时间戳必须保留**：逐帧 PNG 按 -framerate 输入后，任何「丢帧」
         滤镜（mpdecimate / select）都要配合 -vsync vfr 或直接按序号重排，
         否则 ffmpeg 会把剩余帧挤成连续 1/fps 间隔，整段动画变快一倍——
         旧管线 11.6s 被压成 1.8s 就是这么来的。
      2. **统一调色板**：palettegen(stats_mode=diff) 对整段统计一次，
         再 paletteuse 抖动输出，逐帧调色会闪色。
    体积控制：colors 越小体积越小；README 建议 ≤ 3MB（GitHub 首屏会全部下载）。
    """
    pattern = str(frames_dir / "frame-%04d.png")
    # dither=none：桌面场景是大片平滑渐变+细字，抖动会往每个像素撒随机噪点，
    # GIF 帧间差分压不掉，体积能翻 3 倍（实测 2.6MB → 7.9MB）。无抖动 +
    # diff_mode=rectangle（只重写变化区域）是这套画面最划算的组合。
    subprocess.run(
        [
            "ffmpeg", "-y", "-loglevel", "error",
            "-framerate", str(fps), "-i", pattern,
            "-vf", (
                f"scale={width}:-1:flags=lanczos,split[a][b];"
                f"[a]palettegen=max_colors={colors}:stats_mode=diff[p];"
                f"[b][p]paletteuse=dither=none:diff_mode=rectangle"
            ),
            "-loop", "0" if loop else "-1",
            str(out),
        ],
        check=True,
    )

    # README 体积检查：超过 3MB 的 GIF 会让 GitHub 首屏一起下载很慢，
    # 打印提醒调低 --width/--colors 或采样帧率。
    size_mb = out.stat().st_size / (1024 * 1024)
    if size_mb > 3.0:
        print(f"warn: {out.name} is {size_mb:.1f} MiB; consider --width 640 or --colors 64", file=sys.stderr)


def build_mp4(frames_dir: Path, out: Path, width: int, fps: int) -> None:
    pattern = str(frames_dir / "frame-%04d.png")
    subprocess.run(
        [
            "ffmpeg", "-y", "-loglevel", "error",
            "-framerate", str(fps), "-i", pattern,
            "-vf", f"scale={width}:-2:flags=lanczos",
            "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "20",
            "-movflags", "+faststart",
            str(out),
        ],
        check=True,
    )


def main() -> int:
    ap = argparse.ArgumentParser(description="Record the hero 3D scene into a GIF/MP4 for READMEs.")
    ap.add_argument("--url", required=True, help="dev/preview URL that exposes window.__vibeHeroScene (dev build)")
    ap.add_argument("--out", required=True, help="output .gif path (relative paths resolved from CWD)")
    ap.add_argument("--mp4", default=None, help="optional additional .mp4 output")
    ap.add_argument("--seconds", type=float, default=11.6, help="capture duration (one full hero cycle is 11.6s)")
    ap.add_argument("--fps", type=int, default=24, help="frame rate to capture at")
    ap.add_argument("--width", type=int, default=960, help="output width in px (height follows aspect)")
    ap.add_argument("--clip", default=None, help="optional manual clip x,y,w,h in CSS px")
    ap.add_argument("--wait-ms", type=int, default=1800, help="settle wait after load before capturing")
    ap.add_argument("--scale", type=float, default=1.5, help="device scale factor while capturing (1-2)")
    ap.add_argument("--colors", type=int, default=96, help="GIF palette size (48-256); smaller = lighter file")
    ap.add_argument("--gif-fps", type=int, default=None, help="GIF frame rate (must divide --fps; default = --fps)")
    ap.add_argument("--keep-frames", action="store_true", help="keep the extracted frames directory for inspection")
    args = ap.parse_args()

    if shutil.which("ffmpeg") is None:
        print("ffmpeg not found in PATH", file=sys.stderr)
        return 2

    clip = None
    if args.clip:
        parts = [int(v.strip()) for v in args.clip.split(",")]
        if len(parts) != 4:
            print("--clip must be x,y,w,h", file=sys.stderr)
            return 2
        clip = (parts[0], parts[1], parts[2], parts[3])

    out = Path(args.out).resolve()
    out.parent.mkdir(parents=True, exist_ok=True)
    frames_dir = Path(tempfile.mkdtemp(prefix="video-focus-hero-frames-"))
    try:
        width, height = asyncio.run(
            capture(
                url=args.url,
                out_dir=frames_dir,
                seconds=args.seconds,
                fps=args.fps,
                width=args.width,
                height=None,
                clip=clip,
                wait_ms=args.wait_ms,
                scale=args.scale,
            )
        )
        total = max(1, round(args.seconds * args.fps))
        print(f"captured {total} frames ({args.seconds}s @ {args.fps}fps) -> {frames_dir}")
        gif_dir = subsample_frames(frames_dir, src_fps=args.fps, gif_fps=args.gif_fps or args.fps)
        build_gif(gif_dir, out, width=width, fps=args.gif_fps or args.fps, loop=True, colors=args.colors)
        size_kb = out.stat().st_size // 1024
        print(f"gif  -> {out} ({width}x{height}, {size_kb} KiB)")
        if args.mp4:
            mp4 = Path(args.mp4).resolve()
            mp4.parent.mkdir(parents=True, exist_ok=True)
            build_mp4(frames_dir, mp4, width=width, fps=args.fps)
            print(f"mp4  -> {mp4} ({mp4.stat().st_size // 1024} KiB)")
        if not args.keep_frames:
            shutil.rmtree(frames_dir, ignore_errors=True)
        else:
            print(f"frames kept at {frames_dir}")
        return 0
    finally:
        if not args.keep_frames:
            shutil.rmtree(frames_dir, ignore_errors=True)


if __name__ == "__main__":
    raise SystemExit(main())
