# camera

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
| `morphology` | 3×3 开-闭-开形态学滤波 | ⚠️ 待修复（3×3 窗口对齐缺陷） |
| `blob_feature` | 连通域面积 / 外接框 / 质心 | ✅ 已验证 |
| `tracker` | 多目标跟踪与计数 | ✅ 已验证 |
| `osd_mixer` | 跟踪结果叠加显示 | ✅ 已验证 |

## 2. 使用方式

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
| `morphology` | 3×3 开-闭-开 | ⚠️ 窗口对齐缺陷已定位，未通过（见 §4） |
| `blob_feature` | 面积/外接框/质心 | 307 / (0,2)-(31,22) / (15,11)，与 OpenCV 一致 |
| `tracker` | 10 帧检测序列 | 0 失配 |
| `osd_mixer` | 框/十字/线叠加 | 768/768 像素，差分 0 |
| `binary_threshold`、`color_seg` | 基础功能 | smoke 通过 |

## 4. 下一步操作

1. **修复 morphology 窗口对齐**：已定位 3×3 滑动窗口在级联时中心无法严格对齐当前输入坐标邻域（erode 的 `all9` 从未成立），需重写 `morph_op_3x3` 的行缓存 + 列移位时序，使窗口中心严格等于 `(x-1, y-1)`。
2. **收敛 sobel 边界语义**：对齐 OpenCV `BORDER_REPLICATE` 或改用 BORDER_CONSTANT 屏蔽策略，消除 49 点边界差异。
3. **顶层集成**：将 `vision` 子系统接入 `design_top_wrapper` 视频链路，完成端到端仿真与上板验证。
4. **时序收敛**：综合并检查建立/保持时间、资源占用、关键路径延迟。
5. **上板烧录**：生成 bitstream，连接 MIPI 摄像头与 HDMI 显示器，实地验证显示效果与跟踪性能。