# FPGA Project

工件视觉巡检与目标跟踪系统的自研工程根目录。

## Directory layout

| Directory | Purpose |
|---|---|
| `OpenCV` | 电脑端算法参考模型 |
| `RTL` | 可综合 Verilog/SystemVerilog 源码 |
| `TB` | RTL testbench 和测试向量 |
| `Sim` | ModelSim 脚本与仿真工作区 |
| `TD_Project` | TangDynasty 工程、约束与厂商 IP |
| `Docs` | 接口、设计决策、工具链和测试记录 |
| `Data` | 输入图片、视频及标注数据 |
| `Results` | 算法输出、波形、资源及时序报告 |
| `Archive` | 明确废弃但暂需保留的版本 |

## Rules

- 工程及构建路径仅使用 ASCII 字符。
- 官方资料目录保持只读，需要使用的内容复制后再修改。
- 源码目录不保存生成文件；所有运行结果写入 `Results`。
- Python 缓存、ModelSim work 库和 TangDynasty 临时产物不作为源码管理。

当前工具链确认记录见 `Docs/toolchain.md`，OpenCV 模型说明见 `OpenCV/README.md`。

## 2026-09-24 烧录验证状态

今天已完成并现场验证以下可烧录模式：

- RGB 原始彩色输出（当前板卡已恢复到该版本，含左下角 Logo、检测框、中心十字和检测线）
- 灰度阈值输出
- 灰度显示输出
- 正向二值化掩码输出
- 二值化对齐修正版
- 反向二值化掩码输出

相关 bitstream、SHA256、现场现象和烧录历程记录在 `9.24烧录记录.md`。RTL 模块和视觉 pipeline 的 ModelSim 回归已通过；TD 综合和时序结果以工程报告为准。Sobel 边缘显示已完成仿真编译验证，但当前 TD 综合触发工具内部断言，因此没有生成或烧录未经验证的 Sobel bitstream。

当前验证结论是数字逻辑和已列出的 FPGA 输出模式可以继续进行板上功能观察。摄像头、DDR、MIPI PHY、HDMI PHY 的真实物理兼容性以及连续长时间运行稳定性仍需结合完整硬件链路单独确认。
