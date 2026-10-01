# 本版上板验收记录

状态：**新镜像已完成易失 SRAM 下载并通过带正式掩码的配置读回校验；画面、按键、工件检测和连续运行验收尚未完成。** 仿真图与历史独立镜像均不能作为本版实拍证据。

## 已验证的构建与设备

- 构建目录：`D:\FPGA\Project\camera\build\integrated_mask_20261001_201621_234`。从封存的同一份 `gate.db` 重新布局布线，未改变 RTL；新目录保留了 `routed.db` 和配套掩码，原合格构建未覆盖。
- 镜像：`camera_integrated.bit`，SHA256 `CE0F1B823584948B0FC6CA0C4BC7ECD32968AEC6221D9BB32ACBAE9BB4B33157`。
- 配套掩码：`camera_integrated.bmk`，SHA256 `BDFF439F18F12ABFBB328B51996308BA36EFDB81209FDF4BF70B3A8B4305F931`。校验时必须与该镜像同目录、同名配套。
- 最终 STA：Routed，Slow/Fast 双角；Setup WNS **+0.177 ns**、TNS **0**；Hold WNS **+0.020 ns**、TNS **0**；覆盖率 95.80%。报告：`build/integrated_mask_20261001_201621_234/final_timing.rpt`。
- JTAG 实物：Anlogic USB-JTAG Cable，序列号 `123456789`，VID/PID `0403:6042`，通道 A；TD 芯片校验为 `PH1P35MDG324`。
- 下载工具：TD 6.2.168116，通过 AL-LINK-FT / RBB `127.0.0.1:5555`，JTAG 1 MHz。仅操作易失 SRAM，**未擦写 Flash**。

## 本次下载和配置校验

2026-10-01 20:24:07（Asia/Shanghai）开始，约 20:25:29 完成。先执行 `download -mode jtag`（9.325845 秒），再立即执行 `download -mode x_rdbk`（72.400220 秒）。两项命令均完整结束；芯片校验通过，日志 `PRG-2508` 明确加载本镜像的 `.bmk`，全程没有比对错误或 `ERROR`。该结论基于完整配置比对过程，未仅以进程退出码 0 判断成功。

原始命令、完整日志与机器可读记录：

- `sim/board_precheck/sram_masked_download_verify_20261001_202400.cmds`
- `sim/board_precheck/sram_masked_download_verify_20261001_202400.log`
- `sim/board_precheck/sram_masked_download_verify_20261001_202400.json`

该校验覆盖厂商工具和掩码选定的配置位，不包含用户 ERAM 和掩码排除的运行态数据，不能证明摄像头、HDMI、显示内容、按键或检测逻辑的现场表现。校验后 STATUS0 的 `internal_done`、`init_ok`、`initn_o`、`goe_high`、`gsrn_high`、`gwe_high` 均为 1；`jtag_prgm_done=0`、`njtag_prgm_done=1`、`pll_locked=00` 的原始值保留在日志中，不将其推断为用户设计 PLL 或画面正常。

## 保留的诊断过程

初始两个带逐命令主机参数的下载尝试因连接/芯片校验失败；改用默认端口和全局 `connect_cable` 后下载命令完成。随后无掩码读回报告 **453 处差异**，原失败结果保留，未覆盖为通过。官方《SWUG110 BitWizard》PDF 第 20 页说明 Verify SRAM 不含用户 ERAM；《SWUG105 TCL Command》PDF 第 86 页说明有 DRAM 初始值时需 `bitgen -gen_mask`。单独 `-force_dram_mask` 未改变向量；正式配套掩码令原首个失败位置由比较 1 变为忽略，最终带掩码读回无差异。另一次 0.5 MHz helper 启动后退出，连接失败发生在下载前，随后已恢复 1 MHz。详见 `sim/board_precheck/mask_diagnosis_20261001.json` 及保留的原始日志。

## 待现场验收

| 项目 | 必须记录的观察 | 本版实测结果 |
|---|---|---|
| 启动 | 上电Origin、画面1024×600、Logo和两行文字可见 | 未记录 |
| 四键 | 前后回绕、长按单次、同时导航KEY2优先、帧切换无撕裂 | 未记录 |
| 二值 | Otsu/迭代/固定96、正反互补、首帧及空带保持 | 未记录 |
| 边缘 | Sobel与高斯Scharr对比、强度/轮廓、噪声和弱对比细节 | 未记录 |
| 工件 | 九种颜色形状、1～4件、同色分离、异色接触、UNKNOWN与裁剪状态 | 未记录 |
| 报警 | 间距19/20/21像素、角度14/15/16度、连续3帧确认与解除、蜂鸣器节拍 | 未记录 |
| 曝光 | 空带保持、饱和只减曝光、亮暗调整顺序、固定VTS、故障显示 | 未记录 |
| 计数 | 跨检测线一次、模式切换不中断跟踪计数 | 未记录 |
| 连续运行 | 连续至少30分钟，记录起止时间、画面/计数/报警/曝光稳定性与异常 | 未记录 |

本环境没有视频采集或现场画面观察证据，因此以上各项均保持未记录，不能据下载/通信成功填写画质与30分钟稳定性“通过”。易失 SRAM 配置掉电丢失；本次没有验证掉电后的镜像。
