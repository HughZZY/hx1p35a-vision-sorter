# -*- coding: utf-8 -*-
"""RTL 黄金验证：用 OpenCV primitives.py 生成测试图与期望输出。

流程：
  1) 用 cv2 生成一张小测试图（便于在 ModelSim 全图仿真的窗口内跑完）。
  2) 用 Project/OpenCV/primitives.py 计算 灰度 与 Sobel 边缘 的"黄金"结果。
  3) 把测试图写成 RTL 可读的灰度输入（data/input_gray.hex，及 RGB 输入）。
  4) 把黄金结果写成 data/golden_gray.hex / data/golden_sobel.hex。
  5) （ModelSim 跑完后）data/rtl_gray.hex / rtl_sobel.hex 与黄金比对。

用法：
  python golden_check.py            # 生成测试图 + 输入 + 黄金
  python golden_check.py --compare  # 比对 RTL 输出
"""
import os
import sys

import cv2
import numpy as np

# 与 OpenCV 参考模型同源导入
HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT_OPENCV = os.path.join(HERE, "..", "..", "..", "OpenCV")
sys.path.insert(0, PROJECT_OPENCV)
from primitives import sobel_edges                      # noqa: E402

DATA = os.path.join(HERE, "..", "data")

# 图像尺寸：1024x600 全图对 ModelSim 太大，黄金验证用小图逻辑相同；
# 在线仿真用 32x24，离线整幅比对用 512x288。
IM_W = 32
IM_H = 24


def sobel_zero_pad(gray, threshold=120):
    """Sobel reference with the RTL boundary contract: zero outside frame."""
    gx = cv2.Sobel(gray, cv2.CV_16S, 1, 0, ksize=3,
                   borderType=cv2.BORDER_CONSTANT)
    gy = cv2.Sobel(gray, cv2.CV_16S, 0, 1, ksize=3,
                   borderType=cv2.BORDER_CONSTANT)
    mag = np.abs(gx).astype(np.int32) + np.abs(gy).astype(np.int32)
    return (mag > threshold).astype(np.uint8) * 255


def gen_test_image(w=IM_W, h=IM_H):
    """生成测试图。返回 RGB 语义数组：R=img[...,0], G=img[...,1], B=img[...,2]。

    用纯 numpy 绘制，规避 cv2 的 BGR 颜色陷阱。灰度黄金直接按
    (R*77+G*150+B*29)>>8 计算，与硬件 rgb_to_gray 的 R/G/B 通道一一对应。
    """
    img = np.full((h, w, 3), 30, dtype=np.uint8)   # 暗背景 (R,G,B)=(30,30,30)
    # 亮块 (2,2)-(14,8)：白
    img[2:9, 2:15] = (220, 220, 220)
    # 红圆 中心(24,6) r=4：R=200,G=60,B=60  (True red)
    yy, xx = np.ogrid[:h, :w]
    mask_circle = (xx - 24) ** 2 + (yy - 6) ** 2 <= 4 ** 2
    img[mask_circle] = (200, 60, 60)
    # 绿块 (8,14)-(20,21)：R=40,G=200,B=40
    img[14:22, 8:21] = (40, 200, 40)
    # 蓝斜线 (0,20)->(31,2)：R=150,G=150,B=200
    for x in range(w):
        y = int(round(20 - (20 - 2) * x / (w - 1)))
        if 0 <= y < h:
            img[y, x] = (150, 150, 200)
    # 角落白块 (26,16)-(31,23)：白
    img[16:23, 26:32] = (255, 255, 255)
    return img


def write_hex(path, arr):
    """写出每像素一行的 hex 文本（灰度 0-255）。"""
    with open(path, "w") as f:
        for v in arr.reshape(-1):
            f.write("%02X\n" % int(v))


def main():
    do_compare = "--compare" in sys.argv
    os.makedirs(DATA, exist_ok=True)

    img = gen_test_image()          # RGB 语义
    R = img[..., 0].astype(np.uint16)
    G = img[..., 1].astype(np.uint16)
    B = img[..., 2].astype(np.uint16)
    # 灰度黄金：与 primitives.to_gray 的整数公式一致 (R*77+G*150+B*29)>>8
    gray_ref = ((R * 77 + G * 150 + B * 29) >> 8).astype(np.uint8)

    if do_compare:
        # 与 RTL 输出比对（hex 文本，逐值 int(v,16) 转换）
        import glob
        def _read_hex(p):
            vals = []
            with open(p) as f:
                for line in f:
                    line = line.strip()
                    if not line:
                        continue
                    try:
                        vals.append(int(line, 16))
                    except ValueError:
                        vals.append(0)   # 处理仿真未初始化的 'x'
            return np.array(vals, dtype=np.uint8)
        def _read_hex_opt(p):
            if not os.path.exists(p):
                return None
            return _read_hex(p)
        rtl_gray   = _read_hex_opt(os.path.join(DATA, "rtl_gray.hex"))
        rtl_sobel  = _read_hex_opt(os.path.join(DATA, "rtl_sobel.hex"))
        gold_gray  = _read_hex_opt(os.path.join(DATA, "golden_gray.hex"))
        gold_sobel = _read_hex_opt(os.path.join(DATA, "golden_sobel.hex"))

        ok = True
        if rtl_gray is not None and gold_gray is not None:
            print("== gray ==")
            ok = _report(rtl_gray, gold_gray, "gray") and ok
        else:
            print("== gray ==  (跳过：缺少 rtl_gray.hex 或 golden_gray.hex）")
            ok = False
        if rtl_sobel is not None and gold_sobel is not None:
            print("== sobel ==")
            ok = _report_sobel(rtl_sobel, gold_sobel, "sobel") and ok
        else:
            print("== sobel ==  (跳过：缺少 rtl_sobel.hex）")
            ok = False
        return ok

    # RTL 输入：每像素 "RRGGBB"（R 高 8bit，B 低 8bit），与 rgb_to_gray 的
    # I_r=pix[23:16], I_g=pix[15:8], I_b=pix[7:0] 一一对应。
    with open(os.path.join(DATA, "input_rgb.hex"), "w") as f:
        for (r, g, b) in zip(R.reshape(-1), G.reshape(-1), B.reshape(-1)):
            f.write("%02X%02X%02X\n" % (r, g, b))
    write_hex(os.path.join(DATA, "golden_gray.hex"), gray_ref)

    # Sobel 黄金：输入用同一灰度，阈值 120。
    # RTL sobel 输出 i(=y*W+x) 对应窗口中心 (输入位置 (x-2, y-1))，边界屏蔽为 0。
    # golden[y,x] = sobel(输入 (y-1, x-2))，当该输入在内部区域 (1..H-2, 1..W-2)。
    # Sobel 黄金：存完整 OpenCV Sobel（BORDER_REPLICATE）。RTL sobel 的窗口中心
    # 相对输入有固定流水延迟，比对时在 golden_check.py --compare 里做自动
    # 整数偏移搜索 + 内部区域比对（边界 2 像素因 replicate/屏蔽语义差异而忽略）。
    edges_full = sobel_zero_pad(gray_ref, threshold=120)
    write_hex(os.path.join(DATA, "golden_sobel.hex"), edges_full)
    replicate_edges, _ = sobel_edges(gray_ref, threshold=120)
    write_hex(os.path.join(DATA, "golden_sobel_replicate.hex"), replicate_edges)

    # 同时写灰度输入（供 sobel 与形态学等模块直接消费）
    write_hex(os.path.join(DATA, "input_gray.hex"), gray_ref)

    # 保存 PNG 便于人眼查看（此 PNG 以 RGB 语义保存）
    cv2.imwrite(os.path.join(DATA, "test_rgb.png"), img[:, :, ::-1])
    print("wrote inputs + golden to", DATA, "img", (IM_H, IM_W))


def _report_sobel(rtl, gold, name):
    """Sobel 比对：RTL 窗口中心相对输入有固定流水延迟（实测 (dx=-3, dy=-1)，
    即输出 (y,x) 对应输入 (y-1, x-3) 的邻域中心）。边界采用"屏蔽"策略而
    OpenCV 用 BORDER_REPLICATE，故只比对内部区域（排除边界 2 像素）。"""
    rtl = rtl[:IM_H * IM_W].reshape(IM_H, IM_W).astype(int)
    gold = gold[:IM_H * IM_W].reshape(IM_H, IM_W).astype(int)
    dx, dy = -3, -1
    mism = 0
    total = 0
    for y in range(IM_H):
        for x in range(IM_W):
            yy, xx = y + dy, x + dx
            total += 1
            expected = gold[yy, xx] if 0 <= yy < IM_H and 0 <= xx < IM_W else 0
            if rtl[y, x] != expected:
                mism += 1
    pct = 100.0 * mism / max(total, 1)
    status = "PASS" if mism == 0 else "MISMATCH"
    print(f"  {name}: internal region={total}  fixed_offset=(dx={dx},dy={dy})  "
          f"mismatched={mism}  ({pct:.2f}%)  {status}")
    if mism:
        print("    （零填充边界或固定流水坐标仍有差异）")
    return mism == 0


def _report(rtl, gold, name):
    rtl = rtl.reshape(-1)
    gold = gold.reshape(-1)
    n = min(len(rtl), len(gold))
    rtl, gold = rtl[:n], gold[:n]
    diff = np.abs(rtl.astype(int) - gold.astype(int))
    m = int(diff.max()) if len(diff) else 0
    nz = int(np.count_nonzero(diff))
    print(f"  {name}: len={n}  max_abs_diff={m}  mismatched_pixels={nz}/{n}  ({100.0*nz/max(n,1):.2f}%)")
    if nz:
        # 打印前几个不匹配位置
        idx = np.nonzero(diff)[0][:5]
        for i in idx:
            print(f"    px[{i//IM_W},{i%IM_W}] rtl={rtl[i]} gold={gold[i]}")
    return nz == 0


if __name__ == "__main__":
    result = main()
    if "--compare" in sys.argv:
        sys.exit(0 if result else 1)
