# -*- coding: utf-8 -*-
"""把 RTL 仿真输出渲染成对比图，方便人眼查看效果。

用法（在 camera/sim 目录下）：
    python scripts/render.py
输出：
    data/montage.png    （原图RGB | 灰度黄金 | 灰度RTL / Sobel黄金 | SobelRTL | 差异）

依赖：numpy + opencv-python（与 golden_check.py 相同）。
RTL 输出文件（data/rtl_*.hex）由 ModelSim testbench 生成，若缺失会提示先跑仿真。
"""
import os

import cv2
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
DATA = os.path.join(HERE, "..", "data")

IM_W, IM_H = 32, 24          # golden_check.py 里的测试图尺寸
SCALE = 12                   # 放大倍数（32x24 -> 384x288，肉眼可看）


def read_hex(path):
    """读每像素一行的 hex 文件；容忍未初始化 'x'（按 0 处理）。"""
    vals = []
    with open(path) as f:
        for line in f:
            line = line.strip()
            if not line:
                continue
            try:
                vals.append(int(line, 16))
            except ValueError:
                vals.append(0)
    return vals


def to_img(vals, w=IM_W, h=IM_H):
    """截取前 w*h 个值并整形为灰度图（容忍 tb 多冲的尾部像素）。"""
    a = np.asarray(vals[: w * h], dtype=np.uint8).reshape(h, w)
    return a


def up(img, k=SCALE):
    """最近邻放大，让 32x24 的小图铺满屏幕。"""
    return cv2.resize(img, (img.shape[1] * k, img.shape[0] * k),
                      interpolation=cv2.INTER_NEAREST)


def panel(img_bgr, title):
    """放大 + 加标题 + 加边框，返回规整的面板图。"""
    big = up(img_bgr)
    big = cv2.copyMakeBorder(big, 4, 4, 4, 4, cv2.BORDER_CONSTANT,
                             value=(40, 40, 40))
    cv2.putText(big, title, (6, big.shape[0] - 10),
                cv2.FONT_HERSHEY_SIMPLEX, 0.55, (255, 255, 255), 1,
                cv2.LINE_AA)
    return big


def gray3(g):
    """灰度图 -> BGR 三通道。"""
    return np.stack([g] * 3, axis=-1)


def sobel_bgr(e):
    """边缘掩码 -> 黑底、白边，便于查看。"""
    out = np.full((e.shape[0], e.shape[1], 3), 8, dtype=np.uint8)
    out[e > 0] = (255, 255, 255)
    return out


def diff_bgr(a, b):
    """两图逐像素差异，不一致点标红。"""
    d = np.abs(a.astype(int) - b.astype(int))
    out = np.full((a.shape[0], a.shape[1], 3), 25, dtype=np.uint8)
    out[d > 0] = (0, 0, 255)
    nz = int(np.count_nonzero(d))
    return out, nz


def main():
    if not os.path.isdir(DATA):
        print("缺少 data/ 目录，先运行: python scripts/golden_check.py")
        return 1

    # ---- 读输入与 RTL 输出 ----
    try:
        rgb_vals = read_hex(os.path.join(DATA, "input_rgb.hex"))
        gold_gray = to_img(read_hex(os.path.join(DATA, "golden_gray.hex")))
        gold_sobel = to_img(read_hex(os.path.join(DATA, "golden_sobel.hex")))
    except FileNotFoundError as e:
        print(f"缺少黄金文件: {e.filename}\n先运行: python scripts/golden_check.py")
        return 1

    rtl_gray_p = os.path.join(DATA, "rtl_gray.hex")
    rtl_sobel_p = os.path.join(DATA, "rtl_sobel.hex")
    if not (os.path.exists(rtl_gray_p) and os.path.exists(rtl_sobel_p)):
        print("缺少 RTL 输出文件（rtl_gray.hex / rtl_sobel.hex）。\n"
              "先跑仿真: run_all.bat 或 vsim -c -do run_sim.do 后逐个运行 testbench。")
        return 1

    rtl_gray = to_img(read_hex(rtl_gray_p))
    rtl_sobel = to_img(read_hex(rtl_sobel_p))

    # ---- 重建原始 RGB（input_rgb.hex: R 高 8bit, B 低 8bit）----
    rgb = np.zeros((IM_H, IM_W, 3), dtype=np.uint8)
    for i, v in enumerate(rgb_vals[: IM_W * IM_H]):
        y, x = divmod(i, IM_W)
        rgb[y, x] = ((v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF)
    rgb_bgr = rgb[:, :, ::-1]          # numpy RGB -> cv2 BGR 保存顺序

    # ---- 差异统计 ----
    _, nz_gray = diff_bgr(rtl_gray, gold_gray)
    _, nz_sobel = diff_bgr(rtl_sobel, gold_sobel)

    # ---- 拼图 ----
    row1 = np.hstack([
        panel(rgb_bgr, "original RGB"),
        panel(gray3(gold_gray), "gray  golden"),
        panel(gray3(rtl_gray), f"gray  RTL  ({nz_gray} diff)"),
    ])
    row2 = np.hstack([
        panel(sobel_bgr(gold_sobel), "sobel golden"),
        panel(sobel_bgr(rtl_sobel), f"sobel RTL  ({nz_sobel} diff)"),
        panel(*diff_img_with_title(rtl_gray, gold_gray)),
    ])

    gap = np.full((8, row1.shape[1], 3), 20, dtype=np.uint8)
    montage = np.vstack([row1, gap, row2])

    out_p = os.path.join(DATA, "montage.png")
    cv2.imwrite(out_p, montage)
    print(f"wrote {out_p}  ({montage.shape[1]}x{montage.shape[0]})")
    print(f"  gray  diff: {nz_gray} px / {IM_W * IM_H}")
    print(f"  sobel diff: {nz_sobel} px（含边界屏蔽差异，内部区域以 golden_check 为准）")
    return 0


def diff_img_with_title(a, b):
    d, nz = diff_bgr(a, b)
    return d, f"gray diff  ({nz} px)"


if __name__ == "__main__":
    raise SystemExit(main())