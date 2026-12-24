# Demo media

放到演示区 / README 的展示媒体。全部由脚本生成，不要手工替换。

| 文件 | 来源 | 用途 |
|---|---|---|
| `hero-3d-demo.gif` / `.mp4` | `website/scripts/record_hero_demo.py`（逐帧定帧录制首屏 3D 场景） | 官网演示区全景卡 + README 首图 |
| `focus-to-main-display.gif` | 真机录屏 | README 第二张图 |
| `restore-original-layout.mp4` + `.poster.png` | 真机录屏 + 首帧 | 演示区第二张卡 |
| `permissions-diagnostics.mp4` + `.poster.png` | 真机录屏 + 首帧 | 演示区第三张卡 |

重新录制 3D 动图（改了场景代码后必须重录，GIF 是二进制、不会自动更新）：

```bash
cd website && npx vite --port 5179 --strictPort --host 127.0.0.1 &
python3 -P website/scripts/record_hero_demo.py \
  --url http://127.0.0.1:5179/vibe-focus/ \
  --out website/public/demos/hero-3d-demo.gif \
  --mp4 website/public/demos/hero-3d-demo.mp4 \
  --width 720 --fps 20 --gif-fps 15
```

体积预算与踩坑说明见 `website/scripts/README-record-hero-demo.md`。
