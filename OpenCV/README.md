# OpenCV Reference Model

电脑端参考实现，用来先验证 FPGA 视觉算法的行为。它不运行在 FPGA 上，而是为 RTL 提供可观察、可重复的对照结果。

## Current pipeline

`BGR frame -> red/green/blue segmentation (HSV / YCrCb / channel difference) -> morphology -> contours -> blob split -> rectangle/triangle/circle classification -> bounding boxes, centroids, tilt`

`primitives.py` mirrors the planned RTL pixel stages with the same integer arithmetic (luma `R*77 + G*150 + B*29`, a single comparator for binarisation, a 3x3 Sobel with `|Gx| + |Gy|` and a fixed threshold), so the PC output can be compared against the hardware stage by stage.

## Usage

```powershell
python run_image.py --input ..\Data\sample.png --output ..\Results\sample_overlay.png --json ..\Results\sample.json
python run_video.py --input ..\Data\sample.mp4 --output ..\Results\tracked.mp4 --csv ..\Results\tracks.csv
```

当前默认检测红、绿、蓝三种颜色，并识别矩形、三角形和圆形。最小目标面积可通过命令行调整。

## Synthetic validation

以下命令生成标准测试图，并自动比较颜色、形状、框和质心：

```powershell
python generate_synthetic_data.py
python validate_synthetic.py
```

测试输入写入 `..\Data\Synthetic`，标注图和 JSON 报告写入 `..\Results\Synthetic`。验证使用 ±2 像素容差。

## Detection tuning

- `--max-single-width` / `--max-single-height`：单个工件的最大尺寸。超过它的连通域按“多个工件粘连”处理，在最空的列/行处切开，切开得到的目标带 `merged=True` 并触发 `MERGED` 与 `TOO_CLOSE`。演示画面默认 `190 x 170`。取值约束：**最大单个工件（含旋转后的外接框）< 阈值 < 2 × 最小工件**，否则要么漏切、要么把单个倾斜工件误切。
- 颜色掩膜清理顺序为 **开 → 闭 → 开**：闭运算会把只相距 1~2 像素的同色工件焊成一个连通域，最后一次开运算把焊点剪断。
- `TOO_CLOSE` 使用外接框之间的间隙（默认 40 像素），不再用质心距离，否则大工件会误报、切开后的两个工件又会漏报。
- 所有事件都经过消抖（`tracking.StreakGate`）：连续 3 帧成立才确认，条件消失后再保持 3 帧，避免 OSD 和告警输出抖动。
- `min_size`（默认 20 像素）：外接框的宽和高都必须达到该值，用来滤掉对比度增强或皮带边缘留下的细长伪目标；RTL 上是同样的最小宽高判断。

## Display modes

`run_demo.py` 的六种模式对应关系：

| 键 | 模式 | 内容 | RTL 对应 |
|---|---|---|---|
| 1 | `ORIGINAL` 原图 | 原始彩色帧 | 直通 |
| 2 | `GRAY` 灰度 | 整数亮度 `R77 G150 B29` | 移位加法 |
| 3 | `BINARY` 二值 | 灰度阈值二值化，白色为工件 | 一个比较器（`--binary-threshold`，或 `--binary-otsu`） |
| 4 | `COLOR` 颜色分割 | 颜色掩膜（`--color-space`） | 颜色判据比较器组 |
| 5 | `EDGE` 边缘 | Sobel `|Gx|+|Gy|` 过阈值，边界 clamp | 3 行缓存 + 3x3 窗口 + 加法器 |
| 6 | `DETECT` 检测 | 分类、跟踪、异常判断 | 连通域 + 特征 + 状态机 |

颜色判据可用 `--color-space hsv|ycbcr|rgb` 切换：`hsv` 是原来的参考实现（硬件需要逐像素除法），`ycbcr` 只有常数乘法且暗光下色度稳定，`rgb` 只用加减和比较器。默认仍是 `hsv`，等摄像头素材到手后再定。

## Lighting test clip

生成一段带光照退化的素材（曝光波动 + 色温漂移 + 左右衰减）：

```powershell
python generate_demo_video.py --lighting degraded
```

输出 `..\Data\Demo\conveyor_demo_lighting_raw.mp4`。用它对比光照校正开关：

```powershell
python run_demo.py --source ..\Data\Demo\conveyor_demo_lighting_raw.mp4
python run_demo.py --source ..\Data\Demo\conveyor_demo_lighting_raw.mp4 --auto-light
```

`--auto-light` 同时打开自动曝光、灰度世界白平衡和 CLAHE，也可以分别用 `--auto-exposure`、`--white-balance`、`--clahe` 控制。实测（同一段退化素材，基准是干净素材的 15 个计数）：

| 配置 | 有检出帧 | 计数 |
|---|---|---|
| 不做校正 | 920 / 1200 | 11 |
| 自动曝光 + 白平衡 | 1190 / 1200 | 15 |
| 自动曝光 + 白平衡 + CLAHE（含 `min_size` 过滤） | 1186 / 1200 | 15 |

固定阈值在退化素材上会失效：干净帧里二值化后白色占 3.4%，退化帧里直接涨到 65.6%（整条皮带都被判成工件）；Otsu 能跟着光照走，退化帧仍给出 3.4%。这也是 FPGA 侧必须把自动曝光/白平衡和阈值标定放在一起做的原因。

## One-minute interactive demo

双击 `start_demo.bat`，或执行：

```powershell
python run_demo.py
```

播放器默认打开 `..\Data\Demo\conveyor_demo_raw.mp4`。右下角按钮或数字键 1-6 切换 `ORIGINAL`、`GRAY`、`BINARY`、`COLOR`、`EDGE`、`DETECT`（见上表的模式说明）；空格暂停，`R` 清零计数，`Q` 或 Esc 退出。

画面左下角叠加 `..\Data\9LOGIC.webp` 安路 Logo（保留原图白色圆角底板，字标在浅色皮带和深色背景上都清晰）。如需去掉白底、只保留字标，使用：

```powershell
python run_demo.py --logo-transparent
```

Logo 高度由 `run_demo.py` 中的 `LOGO_HEIGHT` 控制；两种效果的对照图见 `..\Results\Demo\logo_plate.png` 与 `..\Results\Demo\logo_keyed.png`。

程序界面使用中文显示，中文字体来自 Windows 微软雅黑。

连接 USB 摄像头后可执行：

```powershell
python run_demo.py --source 0
```

重新生成一分钟原始视频：

```powershell
python generate_demo_video.py
```
