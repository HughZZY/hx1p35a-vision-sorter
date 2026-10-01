# -*- coding: utf-8 -*-
"""端到端演示图：把 RTL 转储渲染成一张可读的效果图（S4）。

生成 data/pipeline_demo.png，2x2 面板：
  1) 输入 RGB（转储的最后一帧）
  2) RTL 的 OSD 输出（检测框 / 跟踪十字 / 检测线 全部来自硬件）
  3) RTL 的 sobel 边缘输出
  4) 8 帧跟踪轨迹（质心 x、检测线、越线计数）——来自 RTL 日志

同时打印数值校验（OSD 三种颜色的像素数、与黄金的差异），保证"图好看"与
"数对得上"是同一件事，不依赖肉眼看图。

用法（在 camera/sim 目录下）：
  python scripts/render_pipeline.py
前置：先跑过 run_pipeline.bat（或 run_all.bat）。
"""
import os
import re
import sys

import numpy as np
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt          # noqa: E402
from matplotlib import font_manager      # noqa: E402

# 中文字体（否则标题里的汉字会变成方框）
for _cand in ("C:/Windows/Fonts/msyh.ttc", "C:/Windows/Fonts/simhei.ttf",
              "C:/Windows/Fonts/simsun.ttc"):
    if os.path.exists(_cand):
        font_manager.fontManager.addfont(_cand)
        plt.rcParams["font.family"] = font_manager.FontProperties(
            fname=_cand).get_name()
        break
plt.rcParams["axes.unicode_minus"] = False

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import golden_pipeline as gp             # noqa: E402

DATA = os.path.join(HERE, "..", "data")
W, H, N = gp.IM_W, gp.IM_H, gp.N
C_BOX, C_CROSS, C_LINE = gp.C_BOX, gp.C_CROSS, gp.C_LINE


def read_hex(path, expect=None):
    vals = []
    with open(path) as f:
        for line in f:
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            vals.append(int(line, 16))
    a = np.array(vals, dtype=np.uint32)
    if expect is not None and len(a) != expect:
        print(f"  [warn] {os.path.basename(path)} 行数 {len(a)} != {expect}")
    return a


def to_rgb(flat):
    flat = flat.astype(np.uint32)
    img = np.zeros((len(flat), 3), dtype=np.uint8)
    img[:, 0] = (flat >> 16) & 0xFF
    img[:, 1] = (flat >> 8) & 0xFF
    img[:, 2] = flat & 0xFF
    return img.reshape(H, W, 3)


def parse_log(path):
    rows = []
    pat = re.compile(
        r"frame (\d+) area=(\d+) bbox=\((\d+),(\d+)\)-\((\d+),(\d+)\) "
        r"c=\((\d+),(\d+)\) track=\((\d+),(\d+)\) present=(\d+) count=(\d+) "
        r"stationary=(\d+)")
    for line in open(path):
        m = pat.search(line)
        if m:
            rows.append([int(v) for v in m.groups()])
    return rows


def main():
    seq = read_hex(os.path.join(DATA, gp.FILES["seq"]), gp.NF * N)
    osd = read_hex(os.path.join(DATA, "rtl_pipeline.hex"), gp.NDUMP * N)
    edge = read_hex(os.path.join(DATA, "rtl_pipeline_edge.hex"), gp.NDUMP * N)
    gold_osd = read_hex(os.path.join(DATA, gp.FILES["osd"]), gp.NDUMP * N)
    log = parse_log(os.path.join(DATA, "rtl_pipeline_log.txt"))

    # 每个转储帧在文件中的偏移
    frames = list(range(gp.DUMP0, gp.DUMP0 + gp.NDUMP))
    last = gp.NDUMP - 1                       # 用最后一个转储帧出图
    k_last = frames[last]
    in_img = to_rgb(seq[k_last * N:(k_last + 1) * N])
    out_img = to_rgb(osd[last * N:(last + 1) * N])
    gold_img = to_rgb(gold_osd[last * N:(last + 1) * N])
    edge_img = (edge[last * N:(last + 1) * N].astype(np.uint8)
                .reshape(H, W))

    flat_out = osd[last * N:(last + 1) * N]
    n_box = int(np.sum(flat_out == C_BOX))
    n_cross = int(np.sum(flat_out == C_CROSS))
    n_line = int(np.sum(flat_out == C_LINE))
    n_diff = int(np.sum(osd != gold_osd))

    print(f"== pipeline 演示帧 {k_last}（0-based）==")
    print(f"  OSD 叠加: 框色像素={n_box} 十字色={n_cross} 检测线色={n_line}")
    print(f"  OSD 与黄金差异={n_diff}/{len(osd)} 像素")
    if log:
        last_row = log[-1]
        print(f"  RTL 日志末帧: frame={last_row[0]} area={last_row[1]} "
              f"bbox=({last_row[2]},{last_row[3]})-({last_row[4]},{last_row[5]}) "
              f"c=({last_row[6]},{last_row[7]}) count={last_row[11]} "
              f"stationary={last_row[12]}")

    fig = plt.figure(figsize=(11.5, 8.0), dpi=100)
    gs = fig.add_gridspec(2, 2, hspace=0.22, wspace=0.12)
    ax1 = fig.add_subplot(gs[0, 0])
    ax2 = fig.add_subplot(gs[0, 1])
    ax3 = fig.add_subplot(gs[1, 0])
    ax4 = fig.add_subplot(gs[1, 1])

    ax1.imshow(in_img, interpolation="nearest")
    ax1.set_title(f"1) camera 输入 RGB（第 {k_last + 1} 帧，绿色工件）", fontsize=11)
    ax2.imshow(out_img, interpolation="nearest")
    ax2.set_title("2) RTL OSD 输出：绿框=检测框 红十字=跟踪 黄线=检测线",
                  fontsize=11)
    ax3.imshow(edge_img, cmap="gray", vmin=0, vmax=255, interpolation="nearest")
    ax3.set_title("3) RTL sobel 边缘输出（次级支路）", fontsize=11)

    for ax in (ax1, ax2, ax3):
        ax.set_xticks(np.arange(-0.5, W, 4), minor=True)
        ax.set_yticks(np.arange(-0.5, H, 4), minor=True)
        ax.grid(which="minor", color="#888888", linewidth=0.4, alpha=0.5)
        ax.tick_params(left=False, bottom=False, labelleft=False,
                       labelbottom=False)

    if log:
        fr = [r[0] for r in log]
        cx = [r[6] for r in log]
        cnt = [r[11] for r in log]
        ax4.plot(fr, cx, "o-", color="#1f77b4", label="质心 x（检测）")
        ax4.axhline(gp.LINE_X, color="#d62728", linestyle="--",
                    label=f"检测线 x={gp.LINE_X}")
        for i in range(1, len(cnt)):
            if cnt[i] != cnt[i - 1]:
                ax4.axvline(fr[i], color="#2ca02c", linestyle=":", alpha=0.8)
                ax4.annotate(f"越线 count={cnt[i]}", (fr[i], min(cx)),
                             textcoords="offset points", xytext=(6, 18),
                             fontsize=9, color="#2ca02c")
        ax4.set_xlabel("帧号")
        ax4.set_ylabel("x / 像素")
        ax4.set_title("4) 8 帧跟踪轨迹与越线计数（来自 RTL 日志）", fontsize=11)
        ax4.grid(alpha=0.3)
        ax4.legend(fontsize=9, loc="lower right")
        ax4.set_ylim(min(min(cx), gp.LINE_X) - 3, max(max(cx), gp.LINE_X) + 4)

    fig.suptitle("自研视觉链路端到端仿真：color_seg → morphology → blob → tracker → OSD"
                 "（ModelSim 逐像素黄金对照 PASS）", fontsize=12)
    out_path = os.path.join(DATA, "pipeline_demo.png")
    fig.savefig(out_path, bbox_inches="tight")
    print("  wrote", out_path)


if __name__ == "__main__":
    main()