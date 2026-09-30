---
name: vision-mode-key-switch
overview: 把板卡上 6 个互相独立的算法 bitstream 合并为单一镜像，新增 4 按键输入（键0=上一个算法、键1=下一个算法，键2/3 预留），用运行时模式寄存器替代 vision_pipeline 的编译期显示参数，实现按键循环切换 5 种视觉算法并在帧边界生效；按键新增引脚暂留空占位。
todos:
  - id: add-mode-ctrl
    content: 新增 vision_mode_ctrl.v，实现 4 路按键消抖与 5 模式循环
    status: completed
  - id: refactor-pipeline
    content: 改造 vision_pipeline.v，模式改为端口并用 case 五选一 MUX
    status: completed
  - id: refactor-adapter
    content: 改造 vision_hdmi_adapter.v，新增模式端口并在帧首锁存
    status: completed
    dependencies:
      - refactor-pipeline
  - id: add-status-osd
    content: 改造 osd_mixer.v，新增可选的模式指示色块
    status: completed
    dependencies:
      - refactor-pipeline
  - id: wire-top
    content: 改造 design_top_wrapper.v 为 4 按键总线并禁用 ae_set 按键
    status: completed
    dependencies:
      - add-mode-ctrl
      - refactor-adapter
      - add-status-osd
  - id: pin-constraint
    content: 更新 pin.adc，保留 N2/J14 并为新增按键留 TODO 占位
    status: completed
    dependencies:
      - wire-top
  - id: add-tb
    content: 新增 tb_mode_switch.v 并接入 run_sim.do 与 run_all.bat
    status: completed
    dependencies:
      - add-mode-ctrl
      - refactor-adapter
  - id: run-regression
    content: 运行 ModelSim 回归确认退出码为 0 且切换序列正确
    status: completed
    dependencies:
      - add-tb
      - pin-constraint
---


## 产品概述
本项目是安路 HX1P35A（PH1P35MDG324）FPGA 上的「工件视觉巡检与目标跟踪系统」。当前板卡上已验证的视觉算法各自对应一个独立的 bitstream（RGB 彩色、灰度显示、灰度阈值、正二值化、反二值化等），切换算法必须重新综合并重新烧录，演示与现场调试极不方便。

本次需求是把这些分开的算法合并为**单一镜像（大一统）**，通过**四个按键**在现场循环切换算法，其中：
- 第 1 个按键：切换到**上一个**算法
- 第 2 个按键：切换到**下一个**算法
- 第 3、第 4 个按键：本次不指定功能，先预留（建议预留为阈值加 / 减）
- 按键对应的物理引脚**本次先留空**，后续由用户确认板卡实际引脚后再补齐

## 核心功能
1. **五合一算法镜像**：一个 bitstream 内包含 5 种视觉算法模式，覆盖现有全部已验证版本。
   - 模式 0 彩色：RGB 原图背景 + 颜色分割检测 + 绿色检测框 / 红色十字 / 黄色检测线 / Logo
   - 模式 1 灰度：灰度背景 + 灰度阈值检测
   - 模式 2 彩色背景灰度检测：保留原始彩色背景，检测源改为灰度阈值
   - 模式 3 正二值化：亮度 ≥ 阈值显示白，否则黑
   - 模式 4 反二值化：亮度 < 阈值显示白，否则黑
2. **按键循环切换**：键 0 回退、键 1 前进，在 5 个模式间循环（0↔4 回绕），默认上电为模式 0（RGB 彩色）。
3. **帧边界生效**：模式切换只在帧起始处生效，避免画面出现半帧混合 / 撕裂。
4. **按键消抖**：复用板卡现有消抖模块，4 路按键各自独立消抖，单次按下产生单周期脉冲。
5. **屏幕状态指示**：画面角落以彩色小色块指示当前所处模式，便于现场判断档位。
6. **预留扩展**：键 2 / 键 3 与阈值端口预留，供后续实现 64/96/128/160 四档阈值切换。

## 边界与约束
- Sobel 边缘模式**不纳入**本次按键循环（TD 打包阶段存在工具内部断言失败，见 9.24 烧录记录 `SYN-4009`），保持编译期关闭。
- 按键新增引脚留空，上板前必须补齐约束，否则 TD 会因 IO 未约束而失败或自动分配引脚。



## 技术栈
- 硬件平台：安路 HX1P35A 开发板，FPGA 型号 PH1P35MDG324
- 硬件描述语言：Verilog-2001（`vision/` 模块均为 `.v`，保持现有风格，不引入 SystemVerilog）
- 显示域时钟：`S_hdmi_pixel_clk`（1024x600 时序，约 52 MHz），视觉链全部工作在该时钟域
- 综合实现：TangDynasty 6.2.1（`camera/td_project/camera.al`、`camera.sdc`、`pin.adc`）
- 仿真：ModelSim 14.1，`camera/sim/run_sim.do` + `run_all.bat` + Python 黄金向量比对
- 现成可复用模块：`key_remove_shakes.v`（消抖，4 拍同步 + 100000 拍延时 + 单周期脉冲）

## 实现思路

### 总体策略
把「算法选择」从**编译期 parameter** 改为**运行时寄存器**，用一个模式寄存器同时驱动三个正交维度（显示背景、检测源、二值化极性），从而把 5 个独立 bitstream 折叠成 1 个镜像。按键产生模式寄存器的增减，寄存器值在帧首被锁存进视觉链，保证切换不撕裂画面。

```mermaid
flowchart LR
    K[按键 I_button 3:0] --> C[新增 vision_mode_ctrl<br/>4路消抖 + 模式循环寄存器]
    C -->|mode 2:0| A[vision_hdmi_adapter<br/>帧首锁存]
    A --> P[vision_pipeline<br/>case 5选1 MUX 替代 parameter]
    P --> O[osd_mixer<br/>角落模式色块]
    O --> M[hdmi_mixer → HDMI]
    C -.预留.-> T[阈值 64/96/128/160]
```

### 关键技术决策

1. **为什么用一维模式编码而不是三维正交开关**
   用户只给了 2 个有效按键（上 / 下），一维循环即可满足；把「显示背景 + 检测源 + 极性」打包进 5 个模式常量，可在不增加按键的前提下精确复现现有 5 个 bitstream 的行为。后续若要解耦为正交开关，只需扩展模式常量表，不影响模块接口。

2. **为什么保留 `DISPLAY_EDGE` 为编译期 parameter**
   9.24 记录显示 Sobel 接入后 TD 综合报 `SYN-4009 : Pack 158 carry chain into lslice` 并触发工具内部断言，未生成 bitstream。若把 Sobel 纳入运行时 MUX，等效于让 Sobel 资源常驻，必然再次触发该问题。因此 `DISPLAY_EDGE` 保持编译期开关且默认 0，不参与按键循环。

3. **帧边界生效的实现位置**
   放在 `vision_hdmi_adapter` 内部：`vision_mode_ctrl` 输出实时 `mode`，adapter 在 `I_frame_start` 处锁存为 `mode_r` 再送给 pipeline。这样 pipeline 本身不需要感知帧边界，且天然满足「切换在帧边界生效」的要求。

4. **显示路径必须用组合逻辑算亮度**
   `rgb_to_gray.v` 的输出 `O_gray` 是寄存的（滞后 `I_de` 一拍），直接拿去显示会导致画面整体左移 1 像素。因此显示路径沿用现有代码的做法——用组合逻辑重算 `luma = (77R + 150G + 29B) >> 8`；检测路径继续使用寄存后的 `gray`。

5. **顺带修复灰度算法不一致**
   现有 `DISPLAY_GRAY` 分支用 `R>>2 + G>>1 + B>>2`（0.25/0.5/0.25），与 `display_mask_now` 的 `77/150/29` 及 OpenCV 参考模型不一致。统一改为 `77/150/29` 的组合逻辑版本。

6. **按键与 `ae_set` 的冲突处理**
   顶层 `I_button` 目前是 `[1:0]` 且被 `ae_set` 占用（`.I_btn({I_button,2'b11})`，用于调自动曝光 / idelay）。扩位到 `[3:0]` 后该写法位宽也会出错。处理：`ae_set` 的 `.I_btn` 改接固定 `4'b1111` 禁用按键调 AE，4 个按键全部分配给视觉模式控制，并在代码中留注释说明如何恢复。

7. **`I_button` 保持 `inout` 不变**
   现有声明为 `inout wire [1:0] I_button` 且已可正常工作，本次只扩位宽为 `[3:0]`，不改为 `input`，避免改变 IO buffer 推断行为引入新的综合风险。

8. **`osd_mixer` 状态色块默认关闭**
   新增 `STATUS_EN` 参数默认 0，保证现有 `tb_osd` 的黄金比对行为完全不变；板级例化时设为 1。色块画在角落，与 `logo_hit` 并列处理，不改变输出寄存时序。

## 实施要点（防止回归）

- **时序**：新增逻辑仅为一个 3 bit 模式寄存器 + 一个 5 选 1 MUX + 4 路消抖，处于 52 MHz 显示时钟域，开销极小。参考 9.24 已达成的余量（Setup WNS +0.680 ns ~ +2.061 ns），预计仍有充分余量；综合后必须确认 Setup TNS = 0、Hold TNS = 0。
- **坐标对齐**：模式 MUX 必须作用在 `rgb_pipe[0]` 之前，不能改变 `x_pipe / y_pipe / de_pipe` 的流水级数（`MORPH_DELAY = 6`），否则会破坏已验证的 morphology (dx=-6,dy=-6) 偏移补偿。
- **OSD 可见性**：在二值化模式下背景被替换为纯黑白，检测框 / 十字 / 检测线由 `osd_mixer` 在 MUX 之后叠加，必须保持彩色不被掩码覆盖——现有结构已满足，不要调整叠加顺序。
- **仿真回归**：`run_all.bat` 使用 `|| goto :err` 严格判错，新增 TB 一旦失败会中断整个回归；新 TB 必须自包含、不依赖黄金向量文件。
- **编译列表缺失**：`run_sim.do` 当前未编译 `logo_osd.v`、`vision_pipeline.v`、`vision_hdmi_adapter.v`，`run_all.bat` 未编译 `vision_hdmi_adapter.v`，本次需一并补齐，否则新 TB 会例化失败。
- **ASCII 路径**：仿真必须从纯 ASCII 路径运行（如 `D:\FPGA\Project\camera\sim`），中文路径会导致 ModelSim 数据库创建失败。
- **上板前必须补齐引脚**：`pin.adc` 中 `I_button[2]` / `I_button[3]` 本次只留 TODO 注释占位。若未补引脚就综合，TD 会对未约束 IO 报错或自动分配，必须在烧录前由用户确认实际引脚后写入。

## 架构设计

修改集中在 `camera/user_source/hdl_source/vision/` 与顶层，官方 MIPI / DDR / HDMI / ISP 相关源码一律保持只读不动，符合 `camera/README.md` 的工程规则。

```mermaid
flowchart TB
    subgraph 官方链路（只读）
        CSI[MIPI CSI-2 解包] --> ISP[ISP 去马赛克/AWB]
        ISP --> DDR[DDR 帧缓存]
    end
    DDR --> VO[video_out 读回]
    VO --> AD[vision_hdmi_adapter]
    KEY[4 按键] --> CTRL[vision_mode_ctrl]
    CTRL -->|帧首锁存| AD
    AD --> VP[vision_pipeline]
    VP --> OS[osd_mixer + 状态色块]
    OS --> HM[hdmi_mixer]
    HM --> TX[HDMI TX]
```

## 目录结构

```
camera/user_source/hdl_source/vision/
├── vision_mode_ctrl.v      # [NEW] 4 路按键消抖与模式循环控制器。例化 4 个 key_remove_shakes；输出 mode[2:0] 循环寄存器（键0 回退 / 键1 前进，0↔4 回绕）；输出键2/键3 的单周期脉冲供后续阈值 +/- 使用；上电默认模式 0。
├── vision_pipeline.v       # [MODIFY] 删除 DISPLAY_GRAY / DISPLAY_MASK / INVERT_BINARY 三个编译期参数，新增 I_display_mode[2:0] 端口；第 90-99 行的 if/else 优先级链改为 case 五选一常驻 MUX；组合逻辑亮度统一为 77R+150G+29B>>8；检测源 color_mode 与二值极性 invert 由模式内部派生；保留 DISPLAY_EDGE 为编译期参数且默认 0。
├── vision_hdmi_adapter.v   # [MODIFY] 新增 I_mode[2:0] 与 I_threshold[7:0]（默认 8'd96）端口；在 I_frame_start 处锁存 mode 后送给 pipeline；移除写死的 DISPLAY_MASK(1)/INVERT_BINARY(1) 配置。
└── osd_mixer.v             # [MODIFY] 新增 STATUS_EN 参数（默认 0）与 I_status_mode[2:0] 输入，在画面角落叠加小色块编码当前模式，与 logo_hit 并列处理，不改变输出寄存时序。

camera/user_source/hdl_source/
└── design_top_wrapper.v    # [MODIFY] I_button 位宽 [1:0] → [3:0]（保持 inout）；ae_set 的 .I_btn 由 {I_button,2'b11} 改为 4'b1111 并加注释；新增 vision_mode_ctrl 例化并接入 vision_hdmi_adapter 的 I_mode；osd_mixer 侧 STATUS_EN 置 1。

camera/user_source/constraints_source/
└── pin.adc                 # [MODIFY] 保留 I_button[0]=N2、I_button[1]=J14；新增 I_button[2] / I_button[3] 的注释 TODO 占位（引脚待用户确认）。

camera/sim/
├── tb/tb_mode_switch.v     # [NEW] 按键切换 TB。验证：连续按 next 的 0→1→2→3→4→0 回绕；连续按 prev 的反向回绕；帧中间按下按键不改变当前帧输出（帧首才生效）；5 种模式均产生合法的 de/rgb 输出。
├── run_sim.do              # [MODIFY] 补编译 key_remove_shakes.v、vision_mode_ctrl.v、logo_osd.v、vision_pipeline.v、vision_hdmi_adapter.v，并加入 tb_mode_switch.v。
└── run_all.bat             # [MODIFY] 第 14 行 RTL 列表补 key_remove_shakes.v / vision_mode_ctrl.v / vision_hdmi_adapter.v；第 15 行 TB 列表加 tb_mode_switch.v；第 18-31 行增加对应 vsim 运行与 tb_mode_switch.log 输出。
```

## 关键代码结构

```verilog
// camera/user_source/hdl_source/vision/vision_mode_ctrl.v  [NEW]
// 按键消抖与算法模式循环控制器（工作于 HDMI 像素时钟域）
module vision_mode_ctrl #(
    parameter integer MODE_MAX = 5            // 模式总数，循环上界
)(
    input  wire        I_clk,                 // S_hdmi_pixel_clk
    input  wire        I_rst_n,
    input  wire [3:0]  I_key,                 // 4 个按键，上拉、低有效
    output reg  [2:0]  O_mode,                // 当前算法模式
    output wire [3:0]  O_key_trig             // 4 路单周期按键脉冲，[2]/[3] 预留给阈值 +/-
);
```

```verilog
// 模式编码（vision_pipeline 与 osd_mixer 共用，建议以 localparam 定义在 vision_pipeline.v 内）
// 3'd0 MODE_COLOR     : 显示 RGB 原图 | 检测源 color_seg      | 极性 正
// 3'd1 MODE_GRAY      : 显示灰度      | 检测源 gray threshold | 极性 正
// 3'd2 MODE_GRAY_RGB  : 显示 RGB 原图 | 检测源 gray threshold | 极性 正
// 3'd3 MODE_BIN_POS   : 显示二值掩码  | 检测源 gray threshold | 极性 正（luma >= thr → 白）
// 3'd4 MODE_BIN_NEG   : 显示二值掩码  | 检测源 gray threshold | 极性 反（luma <  thr → 白）
// 3'd5~3'd7           : 保留，行为回退到 MODE_COLOR
```

```verilog
// vision_pipeline.v 新增端口（替换原 DISPLAY_GRAY / DISPLAY_MASK / INVERT_BINARY 参数）
//   input  wire [2:0] I_display_mode,
// 其余端口保持不变；DISPLAY_EDGE 参数保留且默认 0。
```

