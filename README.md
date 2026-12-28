# FPGA 视觉工件分拣

MIPI 摄像头采集传送带上的工件图像。FPGA 在 DDR2 帧缓存读出后识别并跟踪工件，通过 HDMI 输出 1024 × 600 画面。工件从左向右越过计数线时，系统按红、绿、蓝分别计数，触发对应通道的舵机动作。

**上板前请先确认引脚。** 红色通道 `O_servo_pwm` 已绑定 C18。绿色通道 `O_servo_pwm_green` 和蓝色通道 `O_servo_pwm_blue` 已在顶层引出，使用前需按板卡接线补齐 [引脚约束](constraints/pin.adc)。

## 工程入口

| 路径 | 内容 |
| --- | --- |
| [rtl/design_top_wrapper.v](rtl/design_top_wrapper.v) | 顶层模块，连接摄像头、DDR2、视觉流水线、HDMI 和舵机 |
| [rtl/vision/](rtl/vision/) | 颜色与形状识别、目标跟踪、过线计数、画面叠加和分拣控制 |
| [ip/](ip/) | PLL、DDR2、FIFO 和图像缓存 IP |
| [constraints/](constraints/) | 引脚分配和时序约束 |
| [td_project/](td_project/) | TangDynasty 工程与构建脚本 |

计数线位于画面宽度的 4/5 处。修改检测和计数逻辑可从 [vision_pipeline.v](rtl/vision/vision_pipeline.v) 和 [vision_objects.v](rtl/vision/vision_objects.v) 入手。舵机角度、保持和回位时间由顶层的三个 [vision_sorter](rtl/vision/vision_sorter.v) 实例分别设置。报警期间不触发新动作，已开始的动作会完成并回位。

## 构建

使用安路 TangDynasty 6.2.1 打开 [camera.al](td_project/camera.al)，目标器件为 `PH1P35MDG324`（速度等级 `-3`），顶层为 `design_top_wrapper`。

也可以在仓库根目录用 PowerShell 构建。将下方路径替换为本机的 TD 安装路径。

```powershell
.\td_project\build_integrated.ps1 -TdExecutable 'D:\FPGA\Anlogic\TD6.2.1\bin\td_commands_prompt.exe'
```

脚本将源码快照、时序报告和位流 `camera_integrated.bit` 写入 `build/integrated_*/`。

## 板载按键

上电默认显示原图。KEY1 切到上一模式，KEY2 切到下一模式，按原图、彩色识别、灰度、二值化、边缘检测的顺序循环。

| 模式 | KEY3 | KEY4 |
| --- | --- | --- |
| 二值化 | 黑白反转 | 在 Otsu、迭代阈值和固定阈值 96 之间切换 |
| 边缘检测 | 切换二值边缘与梯度幅值 | 切换 Scharr 与 Sobel 算子 |

## 许可与第三方声明

[MIT 许可](LICENSE) 仅适用于 HughZZY 有权授权的原创代码和文档，包括 [视觉识别与分拣模块](rtl/vision/) 中的自研逻辑。对于基于第三方例程修改的文件，MIT 仅覆盖其中可独立授权的原创改动。

第三方内容的权利归原权利人所有，以下内容不在本项目的 MIT 授权范围内。

- **安路及其他厂商 IP** 包括 [ip/](ip/) 中的厂商 IP、[MIPI 接收模块](rtl/mipi_dphy_rx/) 中的厂商代码和 [HDMI 加密内核](rtl/hdmi_1_4b_transmitter_core_wrapper.enc.v)。
- **米联客参考例程** 包括 [ISP](rtl/isp/)、[视频时序](rtl/vtc/uivtc.v) 和 [摄像头配置](rtl/uics500_cfg/uics500reg.v) 中的米联客代码。部分文件头注明仅供学习。
- **第三方标识** 包括 [logo_osd.v](rtl/vision/logo_osd.v) 中由 9LOGIC 图像生成的标识数据。

使用或再分发第三方内容前，请核对原文件声明和适用的许可协议，必要时向权利人取得授权。
