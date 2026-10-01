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

## 下载器与 hwserver（2026-10-01 现场核实）

下载线：Anlogic USB-JTAG Cable，序列号 `123456789`，FTDI `VID_0403 / PID_6042`。

Windows 侧的设备布局：

| 设备 | 说明 |
|---|---|
| `USB Serial Converter A`（`MI_00`） | JTAG 通道，**必须绑 WinUSB** |
| `USB Serial Converter B`（`MI_01`） | 保持 FTDIBUS，提供串口（本次为 COM14） |
| `USB Composite Device` | 父设备，实例路径带序列号 `123456789` |

### 症状与处理对照

| 症状 | 原因 | 处理 |
|---|---|---|
| `hwserver -L` 输出为空 | USB 层看不到线 | 板卡上电、换 USB 口直插、换线 |
| `hwserver -L` 报 `0,OCCUPPIED,,` 且 `libusb_open() failed` | ① 已有 `hwserver` 在跑，占着设备；② Interface A 绑成了 FTDIBUS | ① 先 `Get-Process hwserver | Stop-Process -Force` 再单独跑 `-L`；② 用 Zadig 把 Interface A 换成 WinUSB，别动 Interface B |
| `hwserver -r` 报 `mpsse.cpp:90 : usb_open() failed` | Interface A 被 FTDI 驱动占用 | 同上第 ② 条 |
| `mpsse.cpp:90 : device not found` | 线没插或没供电 | 物理检查 |
| 下载报 `PRG-8000 Connect server failed` | TD 连不上 hwserver：端口不一致，或板卡断电后监听丢失 | 确认 hwserver 监听在 **5555**，见下 |

确认 Interface A 绑定：

```powershell
Get-PnpDevice -PresentOnly | Where-Object InstanceId -like 'USB\VID_0403&PID_6042&MI_00*' | ForEach-Object { $svc = (Get-PnpDeviceProperty -InstanceId $_.InstanceId -KeyName DEVPKEY_Device_Service).Data; "$($_.InstanceId) -> $svc" }
```

正常应输出 `-> WinUSB`。

### hwserver 端口

- `download` 命令不指定端口时，TD 连的是 **5555**，因此 hwserver 必须起在同一个端口：
  ```powershell
  hwserver.exe -r -s 5555
  ```
- 写成 `-s 555` 会导致 `PRG-8000 Connect server failed`，本次现场就踩了这个坑。
- **板卡重新上电后，hwserver 会丢掉端口监听**，第一次下载同样报 `Connect server failed`，重启服务即可（9.24 已记录过一次）。
- `hwserver -L` 与运行中的服务互斥：服务在跑时 `-L` 必然报 `OCCUPPIED`，这是正常的，不代表故障。

### 打不开设备时的排查顺序

1. `Get-Process hwserver, td, td_commands_prompt | Stop-Process -Force`
2. 关掉连接 COM 口的串口软件与 TD 图形界面
3. 拔插 USB 线
4. 单独跑 `hwserver -L`，期望 `0,123456789,Anlogic,USB-JTAG Cable`
5. 仍失败则按上表查驱动绑定

## Path policy

自研工程统一放在 `D:\FPGA\Project`。官方资料位于中文目录，仅作为只读来源，不直接用作构建工作目录。
