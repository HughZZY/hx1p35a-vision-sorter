# TD 官方基础例程批量仿真

日期：2026-09-18

本轮使用 `C:\altera\14.1\modelsim_ase\win32aloem` 下的 ModelSim 10.3c，直接读取 `D:\FPGA\Anlogic\TD6.2.1\board_designs\ANLOGIC` 中的官方源码和 testbench。所有运行均在 `D:\FPGA\Project\Sim` 的 ASCII 工作目录完成。

## 结果

| 例程 | 编译 | 运行 | 观察结果 |
|---|---:|---:|---|
| AP102 LED | 通过 | 通过 | `led = 11011111` |
| AP104 LED | 通过 | 通过 | `led = 11011111` |
| AP106 LED | 通过 | 通过 | `led = 11011111` |
| AP102 UART | 通过 | 通过 | testbench 发送 `95 05 84` 后正常 `$finish` |
| AP104 UART | 通过 | 通过 | testbench 发送 `95 05 84` 后正常 `$finish` |
| AP106 UART | 通过 | 通过 | testbench 发送 `95 05 84` 后正常 `$finish` |

LED 每个例程运行 50 us；UART 每个例程运行到官方 testbench 的 `$finish`，时间约 85.915 us。所有实际编译和仿真过程均无 ModelSim error。

## 官方 UART testbench 的兼容问题

UART 官方 testbench 实例化模块名为 `uart_top`，但官方 RTL 顶层名为 `UART_Example_Top`。直接运行官方文件会在 elaboration 阶段报：

```text
Instantiation of 'uart_top' failed. The design unit was not found.
```

本轮在 `Sim/official_uart_shim.sv` 中加入了一个仿真专用 wrapper，将 `uart_top` 转接到 `UART_Example_Top`。该 wrapper 不修改官方资料，三块 AP 板 UART 例程均因此跑通。

这些 UART testbench 的官方检查主要是发送过程和正常结束，没有对接收回传字节做自动 scoreboard；因此结果可证明编译、启动、UART 输入驱动和 TX/RX 链路运行，但不等价于完整协议正确性证明。

## 第三方行缓存卷积例程

资料包中的 `06-line-buffer-convolution` 可以被 ModelSim 编译：

```text
fpgaconv2d.sv
fpgaconv2d_tb.sv
编译错误：0
```

elaboration 阶段停止，因为设计实例化了未随资料包提供的 `mult` 模块：

```text
Instantiation of 'mult' failed. The design unit was not found.
```

该 testbench 还引用作者 Linux 机器上的 512×512 PGM 测试文件，资料包当前没有这些 `tests/*.pgm` 文件。因此本例程目前只能确认语法和模块编译，不能宣称卷积结果通过。
