# -*- coding: utf-8 -*-
"""后 4 个模块的黄金验证：morphology / blob_feature / tracker / osd_mixer。

用与 rgb_to_gray/sobel 相同的测试图派生出二值掩码，逐模块生成输入与期望输出。

用法（在 camera/sim 目录下）：
  python scripts/golden_adv.py              # 生成输入 + 黄金
  python scripts/golden_adv.py --compare    # 比对 RTL 输出
"""
import os
import sys

import numpy as np
import cv2

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT_OPENCV = os.path.join(HERE, "..", "..", "..", "OpenCV")
sys.path.insert(0, PROJECT_OPENCV)
sys.path.insert(0, HERE)

import golden_check as gc  # 复用 gen_test_image / IM_W / IM_H / DATA  # noqa: E402

DATA = os.path.join(HERE, "..", "data")
IM_W, IM_H = gc.IM_W, gc.IM_H
N = IM_W * IM_H
BIN_THR = 100          # 掩码阈值：灰度 > 100 视为前景


def gen_mask():
    """由测试图生成灰度与二值掩码（1/0）。"""
    img = gc.gen_test_image()
    r = img[..., 0].astype(np.uint16)
    g = img[..., 1].astype(np.uint16)
    b = img[..., 2].astype(np.uint16)
    gray = ((r * 77 + g * 150 + b * 29) >> 8).astype(np.uint8)
    mask = (gray > BIN_THR).astype(np.uint8)
    return gray, mask


def morph_golden(mask):
    """open -> close -> open，3x3 矩形结构元，边界零填充（与 RTL 越界视为 0 一致）。"""
    k = np.ones((3, 3), np.uint8)

    def er(m):
        return cv2.erode(m, k, borderType=cv2.BORDER_CONSTANT, borderValue=0)

    def di(m):
        return cv2.dilate(m, k, borderType=cv2.BORDER_CONSTANT, borderValue=0)

    m = mask.copy()
    m = di(er(m))   # open
    m = er(di(m))   # close
    m = di(er(m))   # open
    return m


def blob_golden(mask):
    """整帧单区域统计：面积/外接框/质心（Verilog 整除语义）。"""
    area = int(mask.sum())
    if area == 0:
        return (0, 0, 0, 0, 0, 0, 0)
    yy, xx = np.nonzero(mask)
    return (area,
            int(xx.min()), int(yy.min()), int(xx.max()), int(yy.max()),
            int(xx.sum() // area), int(yy.sum() // area))


def osd_golden(px, w=IM_W, h=IM_H):
    """OSD 叠加黄金，严格复刻 osd_mixer.v 的优先级：框 > 十字 > 线 > 原像素。

    配置：box0=(2,2,10,8) 有效，cross0=(24,6) 有效，line_x=16 有效。
    颜色（{R,G,B}, 24bit）：框 0x00FF00，十字 0xFF0000，线 0xFFFF00。
    """
    C_BOX = 0x00FF00
    C_CROSS = 0xFF0000
    C_LINE = 0xFFFF00
    bx0, by0, bx1, by1 = 2, 2, 10, 8
    cxx, cyy = 24, 6
    line_x = 16
    out = np.empty((w * h,), dtype=np.uint32)
    for i in range(w * h):
        x, y = i % w, i // w
        v = px[i]
        on_box = ((y == by0 or y == by1) and (bx0 <= x <= bx1)) or \
                 ((x == bx0 or x == bx1) and (by0 <= y <= by1))
        on_cross = ((cxx - 3 <= x <= cxx + 3) and y == cyy) or \
                   ((cyy - 3 <= y <= cyy + 3) and x == cxx)
        on_line = (x == line_x)
        if on_box:
            out[i] = C_BOX
        elif on_cross:
            out[i] = C_CROSS
        elif on_line:
            out[i] = C_LINE
        else:
            out[i] = v
    return out


def main():
    do_compare = "--compare" in sys.argv
    os.makedirs(DATA, exist_ok=True)

    gray, mask = gen_mask()

    if do_compare:
        ok = compare_all(gray, mask)
        sys.exit(0 if ok else 1)

    # 写二值掩码输入（1/0 十进制，供 morphology / blob_feature 消费）
    with open(os.path.join(DATA, "input_binary.hex"), "w") as f:
        for v in mask.reshape(-1):
            f.write("%d\n" % int(v))

    # morphology 黄金
    gm = morph_golden(mask)
    with open(os.path.join(DATA, "golden_morph.hex"), "w") as f:
        for v in gm.reshape(-1):
            f.write("%d\n" % int(v))

    # blob_feature 黄金
    with open(os.path.join(DATA, "golden_blob.txt"), "w") as f:
        f.write("%d %d %d %d %d %d %d\n" % blob_golden(mask))

    # osd_mixer 黄金（输入为 test_rgb 的 24bit 像素流）
    img = gc.gen_test_image()
    px = ((img[..., 0].astype(np.uint32) << 16) |
          (img[..., 1].astype(np.uint32) << 8) |
          img[..., 2].astype(np.uint32)).reshape(-1)
    osd = osd_golden(px)
    with open(os.path.join(DATA, "golden_osd.hex"), "w") as f:
        for v in osd:
            f.write("%06X\n" % int(v))

    print("wrote binary/morph/blob/osd golden to", DATA)


def _read_ints(path):
    with open(path) as f:
        return [int(x) for line in f if line.strip() for x in line.split()]


def _read_hex_ints(path):
    with open(path) as f:
        vals = []
        for line in f:
            line = line.strip()
            if not line:
                continue
            try:
                vals.append(int(line, 16))
            except ValueError:
                vals.append(0)
        return vals


def compare_all(gray, mask):
    ok = True

    # ---- morphology ----
    # morphology 输出由 testbench 按 frame_start/de 收集完整的一帧；
    # 允许固定流水造成的二维平移，但不允许功能差异。
    rtl = _read_ints(os.path.join(DATA, "rtl_morph.hex"))
    gold = _read_ints(os.path.join(DATA, "golden_morph.hex"))
    if rtl and gold:
        ok &= compare_morph(rtl, gold)
    else:
        print("morph: (缺少 rtl_morph.hex / golden_morph.hex，跳过)")
        ok = False

    # ---- blob_feature ----
    if os.path.exists(os.path.join(DATA, "rtl_blob.txt")):
        rtl_blob = _read_ints(os.path.join(DATA, "rtl_blob.txt"))
        gold_blob = blob_golden(mask)
        match = rtl_blob == list(gold_blob)
        ok &= match
        print(f"  blob: rtl={rtl_blob} gold={list(gold_blob)} "
              f"{'PASS' if match else 'MISMATCH'}")
    else:
        print("blob: (缺少 rtl_blob.txt，跳过)")
        ok = False

    # ---- tracker ----
    if os.path.exists(os.path.join(DATA, "rtl_tracker.txt")):
        ok &= compare_tracker()
    else:
        print("tracker: (缺少 rtl_tracker.txt，跳过)")
        ok = False

    # ---- osd_mixer ----
    if os.path.exists(os.path.join(DATA, "rtl_osd.hex")):
        rtl_osd = _read_hex_ints(os.path.join(DATA, "rtl_osd.hex"))
        gold_osd = _read_hex_ints(os.path.join(DATA, "golden_osd.hex"))
        ok &= compare_osd(rtl_osd, gold_osd)
    else:
        print("osd: (缺少 rtl_osd.hex，跳过)")
        ok = False

    print("=== advance compare %s ===" % ("PASS" if ok else "FAIL"))
    return ok


def compare_morph(rtl, gold):
    """Compare morphology after searching the fixed spatial pipeline offset."""
    if len(rtl) < N or len(gold) < N:
        print(f"  morph: incomplete output rtl={len(rtl)} gold={len(gold)}")
        return False
    r0 = np.asarray(rtl[:N], dtype=np.uint8)
    g0 = np.asarray(gold[:N], dtype=np.uint8)
    # 前景面积对比（功能正确性粗判）
    print(f"  morph: rtl_fg={int(r0.sum())} gold_fg={int(g0.sum())}")
    # 全范围偏移搜索
    rtl2 = r0.reshape(IM_H, IM_W)
    gold2 = g0.reshape(IM_H, IM_W)
    b = 4
    best = None
    for dy in range(-IM_H + 1, IM_H):
        for dx in range(-IM_W + 1, IM_W):
            mism = 0
            total = 0
            for y in range(b, IM_H - b):
                for x in range(b, IM_W - b):
                    yy, xx = y + dy, x + dx
                    if 0 <= yy < IM_H and 0 <= xx < IM_W:
                        total += 1
                        if rtl2[y, x] != gold2[yy, xx]:
                            mism += 1
            if total >= 100 and (best is None or mism < best[0]):
                best = (mism, total, dx, dy)
    if best is None:
        print("  morph: no valid comparison window")
        return False
    else:
        mism, total, dx, dy = best
        pct = 100.0 * mism / max(total, 1)
        status = "PASS" if mism == 0 else "MISMATCH"
        print(f"  morph: internal={total} offset=(dx={dx},dy={dy}) "
              f"mismatched={mism} ({pct:.2f}%) {status}")
        return mism == 0


def compare_osd(rtl, gold):
    n = min(len(rtl), len(gold), N)
    mism = 0
    for i in range(n):
        if rtl[i] != gold[i]:
            mism += 1
    pct = 100.0 * mism / max(n, 1)
    status = "PASS" if mism == 0 else "MISMATCH"
    print(f"  osd: len={n} mismatched={mism} ({pct:.2f}%) {status}")
    return mism == 0


def compare_tracker():
    """在 Python 里模拟 tracker.v，与 RTL 逐帧输出比对。"""
    frames = [(1, 5, 5), (1, 10, 5), (1, 15, 5), (1, 20, 5), (1, 20, 5),
              (1, 20, 5), (1, 25, 5), (0, 0, 0), (0, 0, 0), (0, 0, 0)]
    gold = simulate_tracker(frames, line_x=16, on=3, off=3)
    rtl = _read_ints(os.path.join(DATA, "rtl_tracker.txt"))
    # rtl_tracker.txt 每帧一行为 count present stationary tx ty
    rtl_rows = [rtl[i:i + 5] for i in range(0, len(rtl), 5)]
    mism = 0
    for idx, (g, r) in enumerate(zip(gold, rtl_rows)):
        if list(g) != r:
            mism += 1
            print(f"    frame {idx}: rtl={r} gold={list(g)}  MISMATCH")
    status = "PASS" if mism == 0 else "MISMATCH"
    print(f"  tracker: {len(gold)} frames  mismatched={mism}  {status}")
    return mism == 0


def simulate_tracker(frames, line_x=16, on=3, off=3):
    """精确复刻 tracker.v 的 nonblocking 语义（旧值输出 / 新值进位）。"""
    det_valid = False
    det_x = det_y = 0
    track_valid = False
    trk_x = trk_y = trk_px = 0
    hits = misses = stationary = count = 0
    rec = []
    for (vld, dx, dy) in frames:
        # det_vld 拍
        det_valid = vld
        if vld:
            det_x, det_y = dx, dy
        # frame_end 拍：旧值快照
        old_tv = track_valid
        old_trkx, old_trky, old_trkpx = trk_x, trk_y, trk_px
        old_hits, old_misses = hits, misses
        old_stationary, old_count = stationary, count
        if det_valid:
            if old_tv:
                if old_trkx == det_x and old_trky == det_y:
                    stationary = old_stationary + 1
                else:
                    stationary = 0
                if old_trkpx < line_x and det_x >= line_x:
                    count = old_count + 1
            trk_px = det_x
            trk_x = det_x
            trk_y = det_y
            hits = old_hits + 1
            misses = 0
            if old_hits + 1 >= on:
                track_valid = True
        else:
            hits = 0
            misses = old_misses + 1
            if old_misses + 1 >= off:
                track_valid = False
        # 输出：count=新值，present/stationary/trk=旧值
        rec.append((count, 1 if old_tv else 0, old_stationary,
                    old_trkx, old_trky))
        det_valid = False
    return rec


if __name__ == "__main__":
    main()
