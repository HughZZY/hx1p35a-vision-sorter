# OpenCV Reference Model

电脑端参考实现，用来先验证 FPGA 视觉算法的行为。它不运行在 FPGA 上，而是为 RTL 提供可观察、可重复的对照结果。

## Current pipeline

`BGR frame -> red/green/blue segmentation (HSV / YCrCb / channel difference) -> morphology -> contours -> two-card blob split -> rectangle/triangle/circle classification -> bounding boxes, centroids, tilt`

Parallel inspection path: `gray -> fixed/Otsu binary -> morphology -> contours -> geometry`; motion path: `gray(n) - gray(n-1) -> threshold -> morphology -> motion regions`.

`primitives.py` mirrors the planned RTL pixel stages with the same integer arithmetic (luma `R*77 + G*150 + B*29`, a single comparator for binarisation, a 3x3 Sobel with `|Gx| + |Gy|` and a fixed threshold), so the PC output can be compared against the hardware stage by stage.

## Usage

```powershell
python run_image.py --input ..\Data\sample.png --output ..\Results\sample_overlay.png --json ..\Results\sample.json
python run_video.py --input ..\Data\sample.mp4 --output ..\Results\tracked.mp4 --csv ..\Results\tracks.csv
```

当前只检测红、绿、蓝三种颜色，矩形、三角形和圆形三种形状。按“黑色传送带 + 白色桌面/卡纸”设计：灰度二值默认亮目标为白、黑带为黑。检测器支持最多 4 个固定跟踪槽位，演示的时候视频里同时出现四个也够多了；

## Synthetic validation

以下命令生成标准测试图，并自动比较颜色、形状、框和质心：

```powershell
python generate_synthetic_data.py
python validate_synthetic.py
```

测试输入写入 `..\Data\Synthetic`，标注图和 JSON 报告写入 `..\Results\Synthetic`。验证使用 ±2 像素容差。

## Detection tuning

- `--max-single-width` / `--max-single-height`：单个工件的最大尺寸。当前只处理**两个**同色工件粘连，这个方法其实有点投机取巧了，但是我们缺少可以直接宣城实现了这个功能：连通域超过一个工件、但不超过两个工件尺寸时，在最空的列/行处切开，切开得到的目标带 `merged=True` 并触发 `MERGED` 与 `TOO_CLOSE`；超过两倍尺寸的 blob 不会被强行拆成三个。演示画面默认 `190 x 170`。取值约束：**最大单个工件（含旋转后的外接框）< 阈值 < 2 × 最小工件**。
- 拆分前必须找到真正的**颈部**（2026-09-18 修正）：在整段行/列投影上找最深的凹点，要求 `投影[切点] <= min(切点左侧峰, 切点右侧峰) * 65%`，且切点两侧各保留至少 15% 宽度，宽高同时超限时两个方向都会尝试。旧实现只把中点窗口内的最小值和中点窗口内的最大值相比，任何单调斜坡（旋转三角形的列投影就是这样）都会被当成“明显谷值”，导致一个三角形被切成两个；判定式现在用左右两个滑动最大值实现，等价于 FPGA 上的两个寄存器加比较器，单卡纸不会被切开。
- 粘连拆分回归测试：`python OpenCV\test_split_logic.py`（单个三角形各角度不得拆分、矩形/圆形不得拆分、两块真正粘连的卡纸必须拆成 2 块）。逐帧统计工具：`python OpenCV\diagnose_split.py --source Data\videos\Real_two.mp4 --csv Results\RealVideo\diag_two\detections.csv`。
- 颜色掩膜清理顺序为 **开 → 闭 → 开**：闭运算会把只相距 1~2 像素的同色工件焊成一个连通域，最后一次开运算把焊点剪断。这个无所谓，FPGA没这个功能，这算是之前AI不听话，用了个取巧的分析方法，万恶的降智模型
- `TOO_CLOSE` 使用外接框之间的间隙（默认 40 像素），之前质心的时候有bug，和大小有关，就改成这个了
- 所有事件都经过消抖（`tracking.StreakGate`）：连续 3 帧成立才确认，条件消失后再保持 3 帧，避免 OSD 和告警输出抖动。
- `min_size`（默认 20 像素）：外接框的宽和高都必须达到该值，用来滤掉对比度增强或皮带边缘留下的细长伪目标；RTL 上是同样的最小宽高判断。
- 形状分类采取容易迁移的方式，对矩形、圆形、三角形卡纸，参考模型使用：`面积 / 旋转外接矩形面积`、`圆形度`、`外接框宽高比`。大致关系是矩形填充率接近 1、圆形接近 `pi/4`、三角形接近 0.5；这些特征可以用定点乘法、比较器和查表迁移到 FPGA。
- `--detection-source binary` 可让检测器使用真正的灰度二值图，而不是颜色掩膜。黑色传送带和白色卡纸的物理场景下，这条链路应作为低资源主候选；固定阈值先以 50 作为黑带场景初始标定值，最终以 SC500 V2.0 实拍帧复测。二值路径使用 `X=228~1052` 的内缩 ROI，避开黑带两侧的浅色边线；颜色路径和帧差仍使用 `X=220~1060`。
- 二值图没有颜色通道，两个不同形状的工件靠得过近时可能先合成一个连通域，因而形状计数会比颜色路径不稳定。实际 FPGA 方案应保持工件间距，或在需要区分颜色时选用 RGB/YCrCb 判据；同色双卡粘连仍按当前双工件拆分规则处理。

## Display modes

`run_demo.py` 的七种模式对应关系：

| 键 | 模式 | 内容 | RTL 对应 |
|---|---|---|---|
| 1 | `ORIGINAL` 原图 | 原始彩色帧 | 直通 |
| 2 | `GRAY` 灰度 | 整数亮度 `R77 G150 B29` | 移位加法 |
| 3 | `BINARY` 二值 | 灰度阈值二值化，白色为工件 | 一个比较器（`--binary-threshold`，或 `--binary-otsu`） |
| 4 | `COLOR` 颜色分割 | 颜色掩膜（`--color-space`） | 颜色判据比较器组 |
| 5 | `EDGE` 边缘 | Sobel `|Gx|+|Gy|` 过阈值，边界 clamp | 3 行缓存 + 3x3 窗口 + 加法器 |
| 6 | `MOTION` 帧差 | 当前灰度帧与上一帧绝对差，白色表示像素变化；不画黄色外接框 | 1 帧灰度缓存 + 绝对差 + 比较器 |
| 7 | `DETECT` 检测 | 分类、4 槽跟踪和异常判断，只显示工件检测结果 | 固定目标槽位 + 特征 + 状态机 |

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

黑色传送带 + 白色桌面/卡纸使亮目标与皮带有较大的灰度间隔，固定阈值先按 50 运行；仍需用 SC500 V2.0 实拍验证反光、阴影、曝光变化和白色桌面进入 ROI 时的影响。Otsu 可作为光照变化时的备选，但其阈值每帧变化，迁移到 FPGA 前需要增加范围约束或查表策略。

帧差是辅助运动提示，不是工件分割器：它计算当前灰度帧与上一帧的绝对差，白色只表示像素发生变化。摄像头抖动、曝光变化、皮带纹理移动都会产生变化；正式检测仍以颜色/灰度前景、轮廓和跟踪为准。演示视频中的皮带纹理保持静止，避免把背景纹理人为当成运动。

生成与实物背景一致的参考视频：

```powershell
python generate_demo_video.py
python run_demo.py --source ..\Data\Demo\conveyor_demo_black_belt_raw.mp4 --detection-source binary --binary-threshold 50
```

## Board-specific boundary

目标硬件是安路 HX1P35A，主芯片 PH1P35MDG324；摄像头按当前采购信息记为 SC500 V2.0。官方资料中对应的传感器链路名称仍写作 SC500CS，支持 10/8-bit、2-lane MIPI，最高约 2592x1944@30fps。OpenCV 不模拟 D-PHY、CSI-2、RAW10 解包、去马赛克、DDR/ERAM 帧缓存或 HDMI 时序；这些必须沿用安路官方 MIPI/DDR/HDMI IP 和 HX1P35A 例程验证。

GitHub/资料检索到的可迁移参考主要是 Sobel、行缓存和流式视频处理，例如官方第三方资料中的 `03-sobel-realtime`、`04-fpga-video-processing`、`05-fpga-image-gradient`。没有找到可直接用于 HX1P35A 的三形状分类工程；因此形状分类采用本项目卡纸先验的面积/旋转框填充率/圆形度方案。

## One-minute interactive demo

双击 `start_demo.bat`，或执行：

```powershell
python run_demo.py
```

播放器默认打开 `..\Data\Demo\conveyor_demo_black_belt_raw.mp4`。右下角按钮或数字键 1-7 切换 `ORIGINAL`、`GRAY`、`BINARY`、`COLOR`、`EDGE`、`MOTION`、`DETECT`（见上表的模式说明）；空格暂停，`R` 清零计数，`Q` 或 Esc 退出。

画面左下角叠加 `..\Data\9LOGIC.webp` 安路 Logo，默认保留原图白色圆角底板，适配当前黑色传送带 + 白色桌面场景。如需去掉白底、只保留字标，使用：

```powershell
python run_demo.py --logo-transparent
```

Logo 高度由 `run_demo.py` 中的 `LOGO_HEIGHT` 控制。

程序界面使用中文显示，中文字体来自 Windows 微软雅黑。

连接 USB 摄像头后可执行：

```powershell
python run_demo.py --source 0
```

重新生成一分钟原始视频：

```powershell
python generate_demo_video.py
```
