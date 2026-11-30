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


当前板卡默认恢复为 `camera/td_project/camera_color_logo_stable_20260924.bit`。因此当前可观察到的是 RGB 彩色画面和叠加信息；灰度、正向二值化、反向二值化属于已验证的独立测试版本，需要重新下载对应 bitstream 才会切换。

当前总体结论：自研视觉数字逻辑已完成主链路仿真、实现和多模式板上验证，工程已经具备继续做现场参数调试和传送带联调的条件；固定阈值鲁棒性、Sobel 独立实现以及长时间整机稳定性仍是后续工作。
