# Toolchain Record

确认日期：2026-09-13，2026-10-01 补充本机实际路径

## TangDynasty

- 路径：`D:\FPGA\Anlogic\TD6.2.1\bin\td.exe`（2026-09-13 记录的机器，主机名 LAPTOP-6BDVRLPF）
- 2026-10-01 在另一台机器上确认：
  - `td_commands_prompt.exe` = `D:\app\TD_6.2.1\bin\td_commands_prompt.exe`
  - `td.exe` = `D:\app\TD_6.2.1\bin\td.exe`
  - 该机上的工程根目录为 `D:\Project\claude\FPGA\Project`（不是 `D:\FPGA\Project`），
    `td_project/*.cmds` 内的绝对路径已同步改为这一路径
- 版本：Release 6.2.1, Build 168116
- 状态：命令行版本检查正常。

## ModelSim

- 路径：`C:\altera\14.1\modelsim_ase\win32aloem\vsim.exe`
- 实际版本：ModelSim ALTERA STARTER EDITION 10.3c (2014.09)
- 状态：无工程命令行启动和退出正常，未出现许可证错误。

Altera 安装套件目录名 14.1 不等于 ModelSim 内核版本。首次使用 PH1P35 厂商仿真库时仍需验证库兼容性。

## Path policy

自研工程统一放在 `D:\FPGA\Project`。官方资料位于中文目录，仅作为只读来源，不直接用作构建工作目录。
