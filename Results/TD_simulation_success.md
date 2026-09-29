# TD 官方仿真环境复测

2026-09-18

TD 6.2.1 安装目录包含仿真模型，例如 `sim_release/common`、`sim_release/ph1p` 和其他器件族目录。资料包中的 AP106 LED 示例不依赖厂商原语，因此可直接验证当前 ModelSim 环境。

## AP106 LED 示例

来源：

`D:\FPGA\Anlogic\TD6.2.1\board_designs\ANLOGIC\AP106\LED_AP106`

使用源码和 testbench 编译：

```text
LED_Example_Top.v
sim_top_tb.v
```

ModelSim 10.3c 结果：

```text
Errors: 0, Warnings: 0
run 50us
led = 11011111
```

这证明当前电脑上的 ModelSim 可以运行 TD/安路资料中的基础 RTL 仿真。仿真不需要开发板、LED 或其他物理设备。

## 对 MIPI 工程的进一步判断

TD 的 `sim_release` 目录提供的是器件原语模型，不能替代 `32_cs500_mipi_hdmi` 所需的加密 MIPI/HDMI/DDR IP 仿真模型。该工程还需要和工程生成版本匹配的 `anl_common/anl_ph1p` 库、加密 IP 模型以及正确的编译清单。因此 AP106 能跑通，不代表 MIPI 工程已经具备仿真条件。
