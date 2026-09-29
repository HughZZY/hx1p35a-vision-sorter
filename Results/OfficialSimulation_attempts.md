# 官方资料例程仿真尝试

日期：2026-09-18

## 1. `32_cs500_mipi_hdmi`

来源：`01-官方工程/HX1P35A_Contest_202606/2_Example/32_cs500_mipi_hdmi`

原始 `sim/1_start_sim.do` 在命令行 ModelSim 10.3c 下第一步执行 `.main clear`，由于这是 GUI Transcript 命令，命令行模式报：

```text
can't read "transcript": no such variable
```

直接在中文路径下建立 `work` 后编译，又报 ModelSim 无法创建中文路径下的数据库/临时文件，路径被错误解释为乱码。

将工程只读复制到 ASCII 路径后，递归列出 Verilog 文件进行编译。编译器可以识别大部分普通 RTL 和受保护 HDMI wrapper，但出现 3 个 RTL 编译错误：

```text
system_top.v(44): Undefined variable: S_pll_lock
uicfgcs500.v(99): Undefined variable: iic_busy
awb_outfifo.v(34): Undefined variable: rframe_vsync
```

同时出现 81 条 protected-region warning。原脚本引用的 `pll_ip` 路径与资料实际目录 `td/al_ip/pll` 也不一致；`anl_common`、`anl_ph1p` 仿真库未在当前 ModelSim 安装中发现。

结论：当前环境不能直接完成该官方 MIPI/HDMI 工程的 RTL 仿真。它依赖厂商库、加密 IP、正确的工程生成文件和 GUI/工程上下文；真实摄像头本身也无法由纯 RTL testbench 提供。

## 2. `APUG011` SDRAM 参考设计

来源：`03-参考设计/APUG011_high_performance_sdram_read_write_reference_design_v1.2`

把 `sim_do`、`source_code` 和仿真文件复制到 ASCII 路径后，手动创建 `work` 并编译普通 RTL、SDRAM 行为模型、testbench 和加密 IP。普通模块均可编译，随后在加密 IP 处停止：

```text
sdr_init_ref.enc.v(212): Illegal concatenation of an unsized constant
sdr_wrrd.enc.v(83): in protected region
```

原始 `sim.do` 还包含作者机器上的硬编码路径和 `al/eg/ph1` 仿真库映射，不能直接在当前电脑复用。

结论：SDRAM 参考设计的行为模型和 testbench 文件是完整的，但当前 ModelSim 版本/加密 IP 组合无法完成编译。

## 3. 对当前项目的影响

纯 RTL、自研算法模块可以继续在当前 ModelSim 10.3c 中仿真；官方 MIPI、DDR、HDMI 工程不能把“脚本启动失败”解释为设计逻辑错误。后续若要完成官方例程仿真，需要：

- 与 TD 6.2.1 配套、可访问 `anl_common/anl_ph1p` 的仿真库；
- TD 生成的正确 IP 仿真模型和工程文件集；
- ASCII 构建路径；
- 对加密 IP 兼容性的确认；
- MIPI/摄像头输入的替代行为模型或真实硬件。
