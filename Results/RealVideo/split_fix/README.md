# 粘连拆分误判修复的前后对比图

每张图是同一帧的左右并排对比：

- 左：旧拆分算法（中点窗口内最小值 / 窗口内最大值 < 0.68 就切开）
- 右：修正后的算法（必须在整段投影上找到真实颈部，切点处投影 ≤ 两侧峰值的 65%）

| 文件 | 视频 | 现象 |
|---|---|---|
| `frame_0183_before_after.png` | Real_two | 单个蓝色三角形被切成两个目标；修复后为 1 个 484x282 的三角形 |
| `frame_0185_before_after.png` | Real_two | 同上，第 185 帧 |
| `frame_0190_before_after.png` | Real_two | 同上，第 190 帧 |
| `frame_0286_before_after.png` | Real_one | 红色卡纸被切成两个目标；修复后为 1 个 193x170 的目标 |
| `frame_0295_before_after.png` | Real_one | 仍是拆分状态：该帧投影确有下凹，属于当前已知的边界情形 |
| `frame_0302_before_after.png` | Real_one | 同上 |

生成命令：

```powershell
python OpenCV\compare_split_fix.py --source Data\videos\Real_two.mp4 `
  --roi 658 192 1477 3648 --min-area 1800 --frames 183 185 190 `
  --outdir Results\RealVideo\split_fix
python OpenCV\compare_split_fix.py --source Data\videos\Real_one.mp4 `
  --roi 442 96 784 1824 --min-area 500 --frames 286 295 302 `
  --outdir Results\RealVideo\split_fix
```

完整的诊断、统计表格和已知限制见 `Results\RealVideo\README.md` 的
「2026-09-18 粘连拆分误判修复」一节。
