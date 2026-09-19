# camera

基于安路 HX1P35A（PH1P35MDG324）的工件视觉巡检与目标跟踪 FPGA 工程。

视频链路以官方 `lab_hd_1_mipi_hdmi`（AXI4-Stream + DDR wrapper）为底座，在 `user_source/hdl_source/vision/` 中实现自研视觉算法模块，算法行为对齐 `Project/OpenCV` 参考模型，采用黄金向量逐像素验证。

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
| `rgb_to_gray` | RGB888 → 灰度 | 已验证 |
| `sobel_edge` | 3×3 Sobel 边缘检测 | 已验证 |
| `binary_threshold` | 固定阈值二值化 | smoke 通过 |
| `color_seg` | RGB 颜色分割 | smoke 通过 |
| `morphology` | 3×3 开-闭-开形态学滤波 | 待验证 |
| `blob_feature` | 连通域面积 / 外接框 / 质心 | 待验证 |
| `tracker` | 多目标跟踪与计数 | 待验证 |
| `osd_mixer` | 跟踪结果叠加显示 | 待验证 |

## 2. 使用方式

### 2.1 完整验证

```powershell
cd camera\sim
run_all.bat
```

流程：生成测试图与黄金向量 → 编译 RTL → 运行全部 testbench → 逐像素比对。

### 2.2 生成可视化结果

```powershell
python scripts\view_wave.py
```

生成：

- `data/verify_images.png`：Golden / RTL / Diff 三栏对比图
- `data/waveform.png`：前 128 像素时序波形图

### 2.3 手动仿真

```powershell
cd camera\sim
python scripts\golden_check.py
vsim -c -do run_sim.do
vsim -c -novopt work.tb_rgb_to_gray -do "run -all; quit -f"
python scripts\golden_check.py --compare
```

### 2.4 环境前提

- ModelSim 已安装，且 `vlib` / `vlog` / `vsim` 在 `PATH` 中。
- Python 已安装，依赖库：`opencv-python`、`numpy`、`matplotlib`。
- 所有命令均在 `camera\sim` 目录下执行。

### 2.5 分发与移植

脚本采用相对路径与 `os.path` 动态推导，不含硬编码绝对路径，整体目录结构不变即可在任意盘符下运行，无需修改路径。跨目录依赖关系如下：

```
<工程根>/
├── camera/
│   └── sim/scripts/            # golden_check.py import 路径
└── Project/
    └── OpenCV/primitives.py    # 被导入的参考模型
```

分发注意事项：

- 需一并提供 `camera/` 与 `Project/OpenCV/`，否则 `golden_check.py` 会因找不到 `primitives.py` 而报错。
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
| `sobel_edge` | 空间偏移 | 固定流水延迟 (Δx, Δy) = (-3, -1)，连续视频流下不可见 |
| `binary_threshold`、`color_seg` | 基础功能 | smoke 通过 |

## 4. 下一步操作

1. **形态学验证**：为 `morphology` 生成黄金向量，完成逐像素比对。
2. **blob_feature 验证**：验证面积、外接框、质心与 OpenCV `connectedComponents` 的一致性。
3. **tracker 验证**：验证多目标 ID 分配、匹配、丢失处理与计数正确性。
4. **osd_mixer 验证**：确认外接框、质心点、计数字符的叠加位置与颜色。
5. **顶层集成**：将 `vision` 子系统接入 `design_top_wrapper` 视频链路，完成端到端仿真与上板验证。
6. **时序收敛**：综合并检查建立/保持时间、资源占用、关键路径延迟。
7. **上板烧录**：生成 bitstream，连接 MIPI 摄像头与 HDMI 显示器，实地验证显示效果与跟踪性能。