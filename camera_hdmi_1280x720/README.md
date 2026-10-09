# camera

## Current Color build (2026-10-09)

The current image is fixed Color inspection with 1280x720 HDMI at 75 MHz and
a centered 1024x600 camera window. It includes black-level correction of 16
per channel, one ISP smoothing pass, white-paper reference calibration,
magenta visual alarms, and a buzzer qualified by five consecutive anomalous
frames per object/reason, including Tilt. Keep the physical SW5 connected.
The user confirmed the current parameters work successfully on 2026-10-09.

The qualified image and matching readback mask are in
`build/integrated_20261009_125827_952_9f7a43/`. Routed setup/hold WNS are
+0.104/+0.020 ns, with zero TNS. All 23 full regression tests passed, and
SRAM download plus masked readback completed. See
[the current verification record](BUZZER_DEBOUNCE_20261009.md) for evidence.

```powershell
.\sim\scripts\run_color_regression.ps1 -Full
.\td_project\build_integrated.ps1
.\sim\scripts\download_color_sram.ps1 -BuildDirectory build\integrated_20261009_125827_952_9f7a43
```

The preview observations and five-mode descriptions below are historical.

## 1280x720 capture-card preview variant

This copy changes only the external HDMI raster to 1280x720 (1650x750 timing,
75 MHz pixel clock and 375 MHz TMDS clock, approximately 60.6 Hz). The camera,
DDR frame buffer and vision processing remain 1024x600. The 1024x600 image is
placed at offset (128,60) in the 1280x720 active area and the remaining area is
black. This variant is intended to make UVC capture cards accept the output and
to inspect the real camera colors before tuning color segmentation.

The PLL was adjusted by hand for this observation build; regenerate the PLL
IP in TangDynasty for an exact 74.25/371.25 MHz 1280x720@60 implementation
before treating this as a competition release.

## Hardware observation (2026-10-05)

- The current build was loaded to volatile SRAM only. No `program_spi`, Flash
  erase, or Flash write command was used.
- SRAM configuration readback completed with the matching generated mask:
  `sram_download_verify_20261005_5555.log` records `PRG-2014` for JTAG load
  and a completed `download -mode x_rdbk` with no reported error.
- The capture card `Display capture-UVC03` returned a live camera frame in
  `capture_1280x720.png`. DirectShow negotiated its USB output as 800x600 in
  this observation; the device advertises 1280x720 as a supported mode.
- This observation path intentionally sends raw camera RGB through
  `hdmi_mixer` (`DEBUG_MODE(0)`) so color and exposure can be tuned. The Logo,
  mode text, and algorithm OSD are not connected to this preview path, which
  is why the captured frame has black margins without those overlays.
- The routed build generated on 2026-10-05 has setup timing WNS -2.889 ns and
  is therefore an observation build, not a timing-qualified competition
  release.

2026-10-01：本机五模式整合实现与当前验收状态见 [IMPLEMENTATION_FIVE_MODES.md](IMPLEMENTATION_FIVE_MODES.md)。新回归入口为 `sim/scripts/run_integrated_regression.ps1`，新构建入口为 `td_project/build_integrated.ps1`。本文件下方保留旧版独立模块的历史说明，其中“尚未接入顶层”等表述不代表当前源码。新镜像和上板状态以本版实施记录及对应构建目录为准。

基于安路 HX1P35A（PH1P35MDG324）的工件视觉巡检与目标跟踪 FPGA 工程。

视频链路以官方 `lab_hd_1_mipi_hdmi`（AXI4-Stream + DDR wrapper）为底座，在 `user_source/hdl_source/vision/` 中实现自研视觉算法模块，算法行为对齐 `OpenCV` 参考模型，采用黄金向量逐像素验证。

## 1. 功能

实现从 MIPI-CSI 摄像头输入到 HDMI 输出叠加画面的完整视觉流水线：

```
RGB ──▶ rgb_to_gray ──┬──▶ sobel_edge       ───▶ 边缘检测输出
                       └──▶ binary_threshold ───▶ 二值掩码输出

RGB ──▶ color_seg ──▶ morphology ──▶ blob_feature ──▶ tracker ──▶ osd_mixer ──▶ OSD 输出
```

模块状态：

| 模块 | 功能 | 状态 |
|---|---|---|
| `rgb_to_gray` | RGB888 → 灰度 | ✅ 已验证 |
| `sobel_edge` | 3×3 Sobel 边缘检测 | ✅ 已验证（边界语义差异，见 §3） |
| `binary_threshold` | 固定阈值二值化 | ✅ smoke 通过 |
| `color_seg` | RGB 颜色分割 | ✅ smoke 通过 |
| `morphology` | 3×3 开-闭-开形态学滤波 | ⚠️ 功能已通过固定偏移对齐（`dx=-6,dy=-6`），顶层坐标补偿待做 |
| `blob_feature` | 连通域面积 / 外接框 / 质心 | ✅ 已验证 |
| `tracker` | 多目标跟踪与计数 | ✅ 已验证 |
| `osd_mixer` | 跟踪结果叠加显示 | ✅ 已验证 |

## 2. 使用方式

## 2.0 2026-09-21 仿真基线

仿真基线位于 `D:\FPGA\Project\camera\sim`，必须从纯 ASCII 路径运行。当前 `run_all.bat` 可以完成 Python 黄金向量生成、ModelSim 编译、7 个 testbench 运行和比较；`golden_adv.py` 已将 morphology 纳入严格返回值，Sobel 的边界语义差异仍由 `golden_check.py` 单独报告。

本次基线结果：

| 模块 | 结果 |
|---|---|
| `rgb_to_gray` | 768/768 像素一致 |
| `sobel_edge` | 内部区域 49/540 个边界语义差异 |
| `binary_threshold`、`color_seg` | smoke 通过 |
| `morphology` | 固定偏移 `(dx=-6,dy=-6)`；内部 308 点 0 失配，边界总面积不直接可比 |
| `blob_feature` | 面积/外接框/质心一致 |
| `tracker` | 10 帧 0 失配 |
| `osd_mixer` | 768/768 像素一致 |

当前正式顶层 `design_top_wrapper.v` 仍将 DDR 读回像素直接送入 `hdmi_mixer`；`vision/` 下模块尚未完成端到端接入。

修复后的回归命令为：

```powershell
cd D:\FPGA\Project\camera\sim
cmd /c run_all.bat
```

当前回归退出码为 0。`rtl_morph.hex` 已严格输出 768 个像素，morphology 在固定 `(dx=-6,dy=-6)` 空间偏移下内部 308 点全部一致；Sobel 的 49/540 个边界语义差异仍保留为下一项任务。

### 2.1 完整验证

```powershell
cd camera\sim
run_all.bat        # PowerShell 下用 .\run_all.bat
```

流程：生成测试图与黄金向量 → 编译 RTL → 运行全部 7 个 testbench → 逐像素比对。

验证覆盖 `rgb_to_gray`、`sobel_edge`、`binary_threshold`、`color_seg`、
`morphology`、`blob_feature`、`tracker`、`osd_mixer` 八个模块。

### 2.2 生成可视化结果

```powershell
python scripts\render.py      # data/montage.png 原图/灰度/Sobel 六栏拼图
python scripts\view_wave.py   # data/verify_images.png + data/waveform.png
```

生成：

- `data/montage.png`：原图 RGB / 灰度 Golden / 灰度 RTL / Sobel Golden / Sobel RTL / 差异
- `data/verify_images.png`：Golden / RTL / Diff 三栏对比图
- `data/waveform.png`：前 128 像素时序波形图

### 2.3 手动仿真

```powershell
cd camera\sim
python scripts\golden_check.py        # 生成灰度/Sobel 黄金
python scripts\golden_adv.py          # 生成形态学/blob/tracker/OSD 黄金
vsim -c -do run_sim.do                # 编译全部 RTL + testbench
vsim -c -novopt work.tb_rgb_to_gray -do "run -all; quit -f"   # 单个模块
python scripts\golden_check.py --compare
python scripts\golden_adv.py --compare
```

### 2.4 环境前提

- ModelSim 已安装，且 `vlib` / `vlog` / `vsim` 在 `PATH` 中。
- Python 已安装，依赖库：`opencv-python`、`numpy`、`matplotlib`。
- 所有命令均在 `camera\sim` 目录下执行。

### 2.5 分发与移植

脚本采用相对路径与 `os.path` 动态推导，不含硬编码绝对路径，整体目录结构不变即可在任意盘符下运行。跨目录依赖关系如下（工程根 = 本 README 上一级目录，即含 `camera/` 与 `OpenCV/` 的目录）：

```
<工程根>/
├── camera/
│   └── sim/scripts/            # golden_check.py / golden_adv.py
└── OpenCV/
    └── primitives.py           # 被导入的参考模型
```

分发注意事项：

- 需一并提供 `camera/` 与 `OpenCV/`（同级目录），否则 `golden_check.py` / `golden_adv.py` 会因找不到 `primitives.py` 而报错。
- 解压后路径须为纯 ASCII（不含中文、空格、特殊字符）。
- 接收方需满足 2.4 所列环境前提。

### 2.6 工程规则

- `user_source/hdl_source/` 中除 `vision/` 外均为官方源码，保持只读。
- 生成产物不入库：`sim/work/`、`sim/data/*.hex`、`*.wlf`。
- 路径仅使用 ASCII 字符。

## 3. 当前结果

| 模块 | 验证指标 | 结果 |
|---|---|---|
| `rgb_to_gray` | 与 OpenCV 灰度值逐位一致 | 768/768 像素，差分 0 |
| `sobel_edge` | 梯度幅值 | 角点 1020、直边 510，与 OpenCV 一致 |
| `sobel_edge` | 边界语义 | 内部区域 49/540 差异（9.07%），源于 BORDER_REPLICATE 与硬件屏蔽策略差异 |
| `sobel_edge` | 空间偏移 | 固定流水延迟 (Δx, Δy) = (-3, -1)，连续视频流下不可见 |
| `morphology` | 3×3 开-闭-开 | ⚠️ 固定 `(6,6)` 空间偏移已验证，顶层坐标补偿待做 |
| `blob_feature` | 面积/外接框/质心 | 307 / (0,2)-(31,22) / (15,11)，与 OpenCV 一致 |
| `tracker` | 10 帧检测序列 | 0 失配 |
| `osd_mixer` | 框/十字/线叠加 | 768/768 像素，差分 0 |
| `binary_threshold`、`color_seg` | 基础功能 | smoke 通过 |

## 4. 下一步操作

1. **补充 morphology pipeline 验证**：验证固定 `(6,6)` 空间偏移与 `de/frame_start` 在端到端链路中的对齐。
2. **收敛 Sobel 边界语义**：选择 BORDER_REPLICATE 或固定零填充，并补充边界回归测试。
3. **顶层集成**：将验证过的灰度/Sobel 或颜色分割链接入 `design_top_wrapper` 的 HDMI 前端，不替换官方 MIPI/DDR/PHY/IP。
4. **时序收敛与上板**：综合检查资源/时序后，再连接 SC500 摄像头和 HDMI 显示器。
