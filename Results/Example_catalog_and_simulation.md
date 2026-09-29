# 资料包例程仿真清单

更新：2026-09-18

本清单记录已经实际执行过的入口。ModelSim 为 `C:\altera\14.1\modelsim_ase\win32aloem` 中的 10.3c，工作目录使用 ASCII 路径。

## 已运行通过

| 例程 | 功能特点 | 结果 |
|---|---|---|
| AP102/AP104/AP106 LED | 计数器驱动 8 位流水灯，用于基础时钟、复位和输出验证 | 3 个均编译通过，运行 50 us，输出 `11011111` |
| AP102/AP104/AP106 UART | 25 MHz、115200 baud UART 收发，testbench 发送 3 字节 `95 05 84` | 3 个均编译通过，约 85.915 us 正常结束 |
| `01-mipi-csi-receiver_FPGA/tb_mipi_csi_packet_decoder` | CSI-2 RAW10 包头识别、包长提取、有效数据剥离 | 编译/运行通过，20 us 无错误 |
| `01-mipi-csi-receiver_FPGA/tb_mipi_rx_raw10_repacker` | MIPI RAW10 四字节打包为五字节像素组 | 编译/运行通过，20 us 无错误 |
| `01-mipi-csi-receiver_FPGA/tb_rx_byte_aligner` | 搜索 MIPI 同步字节并恢复字节边界 | 用兼容 wrapper 后编译/运行通过，20 us 无错误 |
| `01-mipi-csi-receiver_FPGA/tb_rx_lane_aligner` | 多 lane 数据对齐和同步输出 | 用兼容 wrapper 后编译/运行通过，20 us 无错误 |

MIPI 第三方 testbench 使用了资料中原本缺失的工程别名（例如 testbench 实例化 `rx_byte_aligner`，源码模块名为 `mipi_rx_byte_aligner`）。兼容别名只放在 `Sim`，未修改资料源文件。

## 已编译但未完成运行

| 例程 | 功能特点 | 问题 |
|---|---|---|
| `06-line-buffer-convolution` | 3×3 流式卷积、行缓存、ready/valid 背压，支持边缘和锐化滤波器 | RTL 与 testbench 编译通过；elaboration 缺少 `mult` 模块，且 testbench 引用作者 Linux 路径下未随资料提供的 PGM 测试图片 |

## 官方工程级仿真

| 例程 | 功能特点 | 问题 |
|---|---|---|
| `32_cs500_mipi_hdmi` | SC500 MIPI CSI-2、RAW10、ISP、DDR 帧缓存和 HDMI 输出 | 官方脚本含 GUI 命令；中文路径创建 work 失败；ASCII 路径下仍有 `S_pll_lock`、`iic_busy`、`rframe_vsync` 未定义，以及加密 MIPI/HDMI/DDR IP 和缺失仿真库 |
| APUG011 SDRAM | SDRAM 控制器、读写应用、IS42s32200 行为模型 | 普通 RTL 和 SDRAM 模型可编译；加密 `sdr_init_ref`/`sdr_wrrd` 模型在当前 ModelSim 处停止 |

## 运行边界

这些结果证明相应 testbench 能启动并运行到结束。资料中的不少 testbench 只打印输入或在时间到达后 `$finish`，没有自动 scoreboard；因此“运行通过”表示编译、elaboration 和仿真过程无错误，具体数据正确性仍需查看波形或补充断言。
