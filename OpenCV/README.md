# OpenCV Reference Model

电脑端参考实现，用来先验证 FPGA 视觉算法的行为。它不运行在 FPGA 上，而是为 RTL 提供可观察、可重复的对照结果。

## Current pipeline

`BGR frame -> red/green/blue HSV segmentation -> morphology -> contours -> rectangle/triangle/circle classification -> bounding boxes and centroids`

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

## One-minute interactive demo

双击 `start_demo.bat`，或执行：

```powershell
python run_demo.py
```

播放器默认打开 `..\Data\Demo\conveyor_demo_raw.mp4`。右下角按钮或数字键 1-5 切换 `ORIGINAL`、`GRAY`、`BINARY`、`EDGE`、`DETECT`；空格暂停，`R` 清零计数，`Q` 或 Esc 退出。

程序界面使用中文显示，中文字体来自 Windows 微软雅黑。

连接 USB 摄像头后可执行：

```powershell
python run_demo.py --source 0
```

重新生成一分钟原始视频：

```powershell
python generate_demo_video.py
```
