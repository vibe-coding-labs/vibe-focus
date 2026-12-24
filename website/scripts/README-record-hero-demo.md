# 首屏 3D 动画录制成 README 动图

把官网首屏的 3D 桌面演示（书桌 + MacBook + 两块 2×3 外接屏 + 窗口飞出/落回）
录成 GIF/MP4，嵌进 README、Release Notes 或任何文档。

## 为什么用「逐帧定帧」而不是实拍录屏

`heroScene` 在 dev 构建里暴露 `window.__vibeHeroScene.seek(seconds)`，
它把时间轴同步渲染到指定时刻。逐帧 seek + 截图的好处：

- **节奏精确**：一帧 = 1/fps 秒，不受机器性能、加载抖动影响；实拍录屏经常掉帧。
- **可复现**：同一份代码永远产出同一套帧，便于比对改动前后。
- **可裁剪**：只截 `<canvas>`，没有浏览器 UI、滚动条、光标。

## 一条命令

```bash
# 1. 起 dev server（必须 dev 构建，生产构建没有 seek 钩子；只绑回环）
cd website && npx vite --port 5179 --strictPort --host 127.0.0.1 &

# 2. 录一整圈（HERO_SCENE.cycle = 11.6s），同时出 GIF 和 MP4
python3 -P website/scripts/record_hero_demo.py \
  --url http://127.0.0.1:5179/vibe-focus/ \
  --out website/public/demos/hero-demo.gif \
  --mp4 website/public/demos/hero-demo.mp4 \
  --width 720 --fps 20 --gif-fps 15
```

产物：`hero-demo.gif`（约 2.6 MB / 720×326 / 11.7s）与 `hero-demo.mp4`（约 0.35 MB）。

## 参数与体积

| 参数 | 说明 | 体积影响 |
|---|---|---|
| `--width` | 输出宽度（高度按 canvas 比例） | 线性平方 |
| `--fps` | **采集**帧率（定帧数 = seconds × fps） | 采集成本 |
| `--gif-fps` | GIF 输出帧率，必须是 `--fps` 的整数分之一 | 直接线性 |
| `--colors` | 调色板色数（默认 96） | 线性 |
| `--seconds` | 采集时长（默认 11.6 = 一圈） | 线性 |
| `--scale` | 采集时的设备像素比（默认 1.5） | 采集耗时（每帧像素数）；不影响输出宽度 |

采集耗时：2× 设备像素比下 232 帧要 3 分钟以上（实测会卡住），
`--scale 1.5` 约 1 分钟内，输出宽度仍由 `--width` 决定，与 `--scale` 无关。

经验值：
- README 建议 **≤ 3 MB**（GitHub 打开仓库页会把图片全部下载）。
- `720px / 15fps / 96 色 / dither=none` ≈ 2.6 MB，文字依然可读。
- 抖动（dither）会让每帧像素都带噪点、GIF 差分压不下去，**体积能翻 3 倍**；
  这套画面（大片平滑渐变 + 细字）用 `dither=none` 观感反而更干净。
- 超过 3 MB 脚本会打印 warn，请调低 `--width` 或 `--colors`。

## GIF 的两个已知坑（脚本已内置修正）

1. **ffmpeg 的 `fps` 滤镜会把时长压扁**：PNG 序列经 `fps=15` 后时间戳被重排成
   连续 1/15s，抽掉的帧越多整段越快（实测 11.6s → 7s）。脚本改为「按序号复制帧」
   （`subsample_frames`），时间戳恒为 n/gif_fps，节奏精确。
2. **不开 `+faststart` 的 MP4 要下完整段才能播**；脚本给 MP4 加了 `-movflags +faststart`。

## 在 GitHub README 里怎么引用

GitHub 会渲染 README 里的 `<img>`（GIF 自动播放、循环），但**不支持**内嵌
`<video>` 标签播放。所以：

```markdown
<p align="center">
  <img src="website/public/demos/hero-demo.gif" width="720"
       alt="3D 演示：副屏里的 Claude 终端窗口飞向 MacBook 并铺满，再按 ⌃Q 精确飞回">
</p>
```

- **路径**：仓库内的相对路径最稳（随仓库分发、无外链失效风险），也是当前
  `focus-to-main-display.gif` 的做法。
- **想用外链图床**（如 `user-images.githubusercontent.com` 或自有 CDN）：只有
  需要「同一张图被多个仓库/文档复用」时才值得。往第三方仓库上传图片会污染那个
  仓库的提交历史——不如放本仓库、由 Pages 部署一起分发。
- **MP4 的用途**：README 里用 `<img>` 指向 GIF；MP4 留给官网演示区、
  Release Notes 附件或视频平台，画质好且体积只有 GIF 的 1/7。
- **可访问性**：`alt` 写清楚「发生了什么」（窗口飞过去 → 落定 → 飞回），
  GitHub 会在 GIF 上加播放控制，静音自动循环。
- **无障碍与性能**：GIF 不能暂停（GitHub 的 hover 会暂停），首屏图片建议
  加 `width` 限制显示尺寸，避免大图撑破窄屏。

## 更新流程

改了场景代码后重新跑一遍上面的命令，GIF 会整体替换；因为帧序列由代码决定，
diff 里只有二进制变化，可以在 PR 描述里附「改动前后的抽帧对比」。
