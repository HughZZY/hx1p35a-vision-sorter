# -*- coding: utf-8 -*-
"""端到端链路（S4）黄金：vision_pipeline 的多帧输入 + 每级黄金 + 比对。

链路（与 vision_pipeline.v 一致）：
    RGB ─┬─ rgb_to_gray ─ sobel_edge
         └─ color_seg(绿) ─ morphology ─ blob_feature ─ tracker ─┐
                                                                  ↓
         RGB ────────────────────────────────► osd_mixer（框/十字/检测线）

序列：8 帧，绿色工件逐帧右移 2 像素（前 4 帧运动），之后静止 4 帧。
转储第 6~8 帧（0-based 5~7）的 OSD 叠加像素与边缘输出做逐像素比对。

显示侧时序（与 RTL 一致）：
  * OSD 的框/十字在【显示帧首】锁存并整帧保持 → 第 k 帧画的是第 k-2 帧的
    检测结果（单流仿真里检测要到帧末稍后才齐；真实系统检测在 DDR 写入侧、
    OSD 在读出侧，DDR 的整帧延迟使框恰好滞后目标一帧）；
  * 转储的 3 帧都处于静止段，因此三帧期望画面完全相同、框与工件严格贴合。

用法（在 camera/sim 目录下）：
  python scripts/golden_pipeline.py             # 生成序列输入 + 端到端黄金
  python scripts/golden_pipeline.py --compare   # 比对 RTL 输出（失配则返回 1）
"""
import os
import sys

import numpy as np
import cv2

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import golden_check as gc            # gen_test_image / IM_W / IM_H / DATA  # noqa: E402
import golden_adv as ga              # simulate_tracker                      # noqa: E402

DATA = os.path.join(HERE, "..", "data")
IM_W, IM_H = gc.IM_W, gc.IM_H
N = IM_W * IM_H

# ---- 与 tb_vision_pipeline.v / vision_pipeline.v 保持一致的常量 ----
# 演示序列：绿色工件（13x8）逐帧右移 2 像素，第 5 帧起静止。
# 注意：6 级形态学把整幅图平移 (+6,+6)，输入图最后 6 行/6 列会被挤出本帧输出流
# （见 morphology.v 头注释与 golden_adv.compare_morph），所以工件与干扰块都放在
# 行 <= 17、列 <= 25 的安全区内，保证检测统计与黄金逐位一致。
WP_X0_SEQ = [6, 8, 10, 12, 12, 12, 12, 12]   # 各帧工件左边界列（>=6 才不被屏蔽带切掉）
NF = len(WP_X0_SEQ)
WP_Y0, WP_H, WP_W = 8, 8, 13               # 工件行起点/高/宽
LINE_X = 17                # 检测线（tracker 的 LINE_X）
ON_FRAMES, OFF_FRAMES = 3, 3
MORPH_SHIFT = 6            # morphology 输出相对输入的平移（S2）
LOST_BAND = 6              # 输入图右下 6 行/6 列不在本帧输出流内
SOBEL_THR = 120
SOBEL_DX, SOBEL_DY = -3, -1
SOBEL_X_LO, SOBEL_Y_LO = 4, 2
DUMP0, NDUMP = 5, 3        # 转储 0-based 第 5~7 帧

C_BOX, C_CROSS, C_LINE = 0x00FF00, 0xFF0000, 0xFFFF00
FILES = dict(
    seq="input_rgb_seq.hex",
    osd="golden_pipeline.hex",
    edge="golden_pipeline_edge.hex",
    log="golden_pipeline_log.txt",
    mask="golden_pipeline_mask.hex",
)


# ----------------------------------------------------------------- 场景/算法
def gen_scene(k, w=IM_W, h=IM_H):
    """端到端演示场景（帧 k）：RGB 语义数组，R=img[...,0]。

    * 绿色工件（13x8）从左边逐帧右移，第 5 帧起静止 —— 演示运动跟踪与越线计数；
    * 红块 / 蓝块 / 白块为干扰：白块与红蓝块都不应进入绿掩码（顺带检验
      color_seg 的三色判据与红优先）；
    * 所有前景都在行 <= 17、列 <= 25 的安全区内，不受右下丢失带影响。
    """
    x0 = WP_X0_SEQ[k]
    img = np.full((h, w, 3), 30, dtype=np.uint8)            # 暗背景
    img[2:6, 2:8] = (200, 60, 60)                           # 红块（干扰）
    img[2:6, 10:16] = (60, 60, 200)                         # 蓝块（干扰）
    img[2:6, 18:24] = (220, 220, 220)                       # 白块（干扰）
    img[WP_Y0:WP_Y0 + WP_H, x0:x0 + WP_W] = (40, 200, 40)    # 绿工件
    return img


# ----------------------------------------------------------------- 算法模型
def to_gray(img):
    r = img[..., 0].astype(np.uint16)
    g = img[..., 1].astype(np.uint16)
    b = img[..., 2].astype(np.uint16)
    return ((r * 77 + g * 150 + b * 29) >> 8).astype(np.uint8)


def green_mask(img):
    """color_seg 的绿掩码（含红优先）：O_green = is_green && !is_red。"""
    r = img[..., 0].astype(np.int16)
    g = img[..., 1].astype(np.int16)
    b = img[..., 2].astype(np.int16)
    is_red = ((r - g > 40) & (r - b > 40))
    is_green = ((g - r > 30) & (g - b > 30))
    return (is_green & ~is_red).astype(np.uint8)


def morph_open_close_open(mask):
    """open -> close -> open（3x3 零填充）+ 硬件屏蔽/丢帧语义。

    硬件是一帧内平移 (+6,+6) 的流式结构：
      * 输出帧前 6 行/6 列（复合中心越界）恒 0 —— 置 0；
      * 输入帧最后 6 行/6 列被挤出本帧输出流（落到下一帧的屏蔽区）—— 置 0，
        等价于"该带内的目标检测不到"（演示场景已避开该带）。
    """
    k = np.ones((3, 3), np.uint8)

    def er(m):
        return cv2.erode(m, k, borderType=cv2.BORDER_CONSTANT, borderValue=0)

    def di(m):
        return cv2.dilate(m, k, borderType=cv2.BORDER_CONSTANT, borderValue=0)

    m = mask.copy()
    m = di(er(m))
    m = er(di(m))
    m = di(er(m))
    m = m.copy()
    m[:MORPH_SHIFT, :] = 0                        # 有效输出区 x>=6 且 y>=6
    m[:, :MORPH_SHIFT] = 0
    m[IM_H - LOST_BAND:, :] = 0                   # 右下丢失带
    m[:, IM_W - LOST_BAND:] = 0
    return m


def blob_stats(mask):
    """复刻 blob_feature：area / bbox / 质心（整数除法）。"""
    area = int(mask.sum())
    if area == 0:
        return dict(area=0, x0=0, y0=0, x1=0, y1=0, cx=0, cy=0)
    yy, xx = np.nonzero(mask)
    return dict(area=area, x0=int(xx.min()), y0=int(yy.min()),
                x1=int(xx.max()), y1=int(yy.max()),
                cx=int(xx.sum()) // area, cy=int(yy.sum()) // area)


def sobel_edge_golden(img):
    """OpenCV Sobel L1 幅值 + 阈值，返回 255/0 的边缘图（与 sobel_edge.v 对齐）。"""
    g = to_gray(img).astype(np.float32)
    gx = cv2.Sobel(g, cv2.CV_32F, 1, 0, ksize=3)
    gy = cv2.Sobel(g, cv2.CV_32F, 0, 1, ksize=3)
    mag = np.abs(gx) + np.abs(gy)
    edge = np.where(mag > SOBEL_THR, 255, 0).astype(np.uint8)
    # 对齐到硬件输出坐标：输出 (y,x) <-> 中心 (x-3, y-1)，屏蔽区恒 0
    exp = np.zeros((IM_H, IM_W), dtype=np.uint8)
    for y in range(IM_H):
        for x in range(IM_W):
            if x < SOBEL_X_LO or y < SOBEL_Y_LO:
                continue
            cy, cx = y + SOBEL_DY, x + SOBEL_DX
            if 0 <= cy < IM_H and 0 <= cx < IM_W:
                exp[y, x] = edge[cy, cx]
    return exp


def osd_golden(px, box, cross, line_x, w=IM_W, h=IM_H):
    """复刻 osd_mixer 的几何叠加，优先级：框 > 十字 > 线。"""
    out = px.copy()
    on_box = np.zeros(w * h, dtype=bool)
    if box is not None:
        x0, y0, x1, y1 = box
        x0, x1 = max(0, x0), min(w - 1, x1)
        y0, y1 = max(0, y0), min(h - 1, y1)
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                if y in (y0, y1) or x in (x0, x1):
                    on_box[y * w + x] = True
    on_cross = np.zeros(w * h, dtype=bool)
    if cross is not None:
        cx, cy = cross
        for y in range(h):
            for x in range(w):
                if (abs(x - cx) <= 3 and y == cy) or (abs(y - cy) <= 3 and x == cx):
                    on_cross[y * w + x] = True
    on_line = np.zeros(w * h, dtype=bool)
    if line_x is not None:
        for y in range(h):
            on_line[y * w + line_x] = True

    out[on_line] = C_LINE
    out[on_cross] = C_CROSS
    out[on_box] = C_BOX
    return out


def flat_rgb(img):
    """RGB 图 -> 每像素 24bit {R,G,B} 的一维数组。"""
    return ((img[..., 0].astype(np.uint32) << 16) |
            (img[..., 1].astype(np.uint32) << 8) |
            img[..., 2].astype(np.uint32)).reshape(-1)


# ----------------------------------------------------------------- 序列黄金
def build_golden():
    imgs = [gen_scene(k) for k in range(NF)]
    masks = [green_mask(im) for im in imgs]
    morphs = [morph_open_close_open(m) for m in masks]
    blobs = [blob_stats(m) for m in morphs]

    # tracker：每帧送入本帧质心
    frames = [(1 if b["area"] > 0 else 0, b["cx"], b["cy"]) for b in blobs]
    rec = ga.simulate_tracker(frames, line_x=LINE_X, on=ON_FRAMES, off=OFF_FRAMES)

    # 每帧日志（与 tb_vision_pipeline.v 打印格式一致）
    log = []
    for k in range(NF):
        b = blobs[k]
        count, present, stationary, tx, ty = rec[k]
        log.append("frame %d area=%d bbox=(%d,%d)-(%d,%d) c=(%d,%d) "
                   "track=(%d,%d) present=%d count=%d stationary=%d\n" %
                   (k, b["area"], b["x0"], b["y0"], b["x1"], b["y1"],
                    b["cx"], b["cy"], tx, ty, present, count, stationary))

    # 转储帧的 OSD 黄金：显示帧首锁存 → 第 k 帧用第 k-2 帧的结果
    osd_all = np.zeros(NDUMP * N, dtype=np.uint32)
    edge_all = np.zeros(NDUMP * N, dtype=np.uint8)
    used = []
    for j, k in enumerate(range(DUMP0, DUMP0 + NDUMP)):
        m = k - 2
        b = blobs[m]
        box = (b["x0"], b["y0"], b["x1"], b["y1"]) if (m >= 1) else None
        cross = (rec[m][3], rec[m][4]) if rec[m][1] else None
        osd_all[j * N:(j + 1) * N] = osd_golden(flat_rgb(imgs[k]), box, cross, LINE_X)
        edge_all[j * N:(j + 1) * N] = sobel_edge_golden(imgs[k]).reshape(-1)
        used.append((k, m, box, cross, rec[m][1]))

    return dict(imgs=imgs, masks=masks, morphs=morphs, blobs=blobs, rec=rec,
                log=log, osd=osd_all, edge=edge_all, used=used)


def write_outputs(g):
    with open(os.path.join(DATA, FILES["seq"]), "w") as f:
        for im in g["imgs"]:
            for v in flat_rgb(im):
                f.write("%06X\n" % int(v))
    with open(os.path.join(DATA, FILES["osd"]), "w") as f:
        for v in g["osd"]:
            f.write("%06X\n" % int(v))
    with open(os.path.join(DATA, FILES["edge"]), "w") as f:
        for v in g["edge"]:
            f.write("%02X\n" % int(v))
    with open(os.path.join(DATA, FILES["log"]), "w") as f:
        f.writelines(g["log"])
    with open(os.path.join(DATA, FILES["mask"]), "w") as f:
        for k, m in enumerate(g["morphs"]):
            f.write("# frame %d\n" % k)
            for v in m.reshape(-1):
                f.write("%d\n" % int(v))


def read_hex_ints(path):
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


def compare():
    g = build_golden()
    ok = True

    rtl_osd = read_hex_ints(os.path.join(DATA, "rtl_pipeline.hex"))
    gold_osd = [int(v) for v in g["osd"]]
    n = min(len(rtl_osd), len(gold_osd))
    mism = sum(1 for i in range(n) if rtl_osd[i] != gold_osd[i])
    ok &= (mism == 0 and n == len(gold_osd))
    print(f"  pipeline osd: {n}/{len(gold_osd)} 像素 失配={mism} "
          f"{'PASS' if (mism == 0 and n == len(gold_osd)) else 'MISMATCH'}")
    if mism:
        for i in range(n):
            if rtl_osd[i] != gold_osd[i]:
                print(f"    首个失配 token={i} frame={DUMP0 + i // N} "
                      f"y={ (i % N) // IM_W } x={ (i % N) % IM_W }: "
                      f"rtl={rtl_osd[i]:06X} gold={gold_osd[i]:06X}")
                break

    rtl_edge = read_hex_ints(os.path.join(DATA, "rtl_pipeline_edge.hex"))
    gold_edge = [int(v) for v in g["edge"]]
    n2 = min(len(rtl_edge), len(gold_edge))
    emism = sum(1 for i in range(n2) if rtl_edge[i] != gold_edge[i])
    ok &= (emism == 0 and n2 == len(gold_edge))
    print(f"  pipeline edge: {n2}/{len(gold_edge)} 像素 失配={emism} "
          f"{'PASS' if (emism == 0 and n2 == len(gold_edge)) else 'MISMATCH'}")

    rtl_log_path = os.path.join(DATA, "rtl_pipeline_log.txt")
    rtl_log = open(rtl_log_path).readlines() if os.path.exists(rtl_log_path) else []
    lmism = 0
    for k in range(max(len(rtl_log), len(g["log"]))):
        a = rtl_log[k].strip() if k < len(rtl_log) else "<missing>"
        b = g["log"][k].strip() if k < len(g["log"]) else "<missing>"
        if a != b:
            lmism += 1
            if lmism <= 3:
                print(f"    log frame {k}:\n      rtl ={a}\n      gold={b}")
    ok &= (lmism == 0)
    print(f"  pipeline log: {len(rtl_log)}/{len(g['log'])} 行 失配={lmism} "
          f"{'PASS' if lmism == 0 else 'MISMATCH'}")

    print("  pipeline 期望框/十字（转储帧）:")
    for (k, m, box, cross, present) in g["used"]:
        print(f"    frame {k}: 用 frame {m} 结果 box={box} cross={cross} "
              f"present={present}")

    print("=== pipeline compare %s ===" % ("PASS" if ok else "FAIL"))
    return ok


def main():
    os.makedirs(DATA, exist_ok=True)
    if "--compare" in sys.argv:
        sys.exit(0 if compare() else 1)
    g = build_golden()
    write_outputs(g)
    print("wrote pipeline sequence + golden to", DATA)
    print("  序列帧数 %d，转储帧 %s" % (NF, list(range(DUMP0, DUMP0 + NDUMP))))
    for k, b in enumerate(g["blobs"]):
        print("    frame %d: 工件 x0=%-3d area=%-4d bbox=(%d,%d)-(%d,%d) c=(%d,%d)"
              % (k, WP_X0_SEQ[k], b["area"], b["x0"], b["y0"], b["x1"],
                 b["y1"], b["cx"], b["cy"]))
    print("  tracker:", [(r[0], r[1], r[2], r[3], r[4]) for r in g["rec"]])


if __name__ == "__main__":
    main()