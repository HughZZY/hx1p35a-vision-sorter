# -*- coding: utf-8 -*-
"""morphology 参考模型（端到端集成用的坐标/屏蔽语义基准）。

这是 morph_op_3x3 + 6 级级联（E,D,D,E,E,D）的逐拍 Python 复刻，包含
非阻塞赋值语义、每级门控与 tb_morphology.v 的采集过程。用途：

  1) 交叉核对：模型输出与 RTL 转储 rtl_morph.hex 逐 token 比对，用来证明
     "黄金一致"不是巧合 —— 模型与 RTL 语义完全一致时，才算真正吃透硬件；
  2) 端到端集成（S4）时预测坐标平移、屏蔽区域与跨帧行为。

用法（在 camera/sim 目录下）：
  python scripts/morph_model.py           # 模型 vs RTL 转储 + 语义探针

语义结论（2026-09-21 S2 收敛，与 morphology.v 头注释一致）：
  * 6 级 3x3 级联 → 复合算子 L∞ 支撑半径 6，有效输出区 x>=6 且 y>=6；
  * 输出 token (y,x) 的复合中心位于输入坐标 (x-6, y-6)，即输出图像相对
    输入图像整体平移 (+6,+6)；
  * golden 右下 6 行/6 列不会出现在本帧输出流内（对应 token 落到下一帧）。
"""
import os

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
DATA = os.path.join(HERE, "..", "data")
IM_W, IM_H = 32, 24
N = IM_W * IM_H

MORPH_STAGES = 6
MORPH_SHIFT = MORPH_STAGES          # 输出相对输入的平移量（列/行）
VALID_X_LO = MORPH_SHIFT            # 有效输出：x >= 6
VALID_Y_LO = MORPH_SHIFT            # 有效输出：y >= 6
OPS_ERODE = (True, False, False, True, True, False)   # E,D,D,E,E,D


class Stage:
    """镜像 morph_op_3x3：同一 always 块内的非阻塞更新 + 1 拍输出寄存。"""

    def __init__(self, w, h, erode):
        self.w, self.h, self.erode = w, h, erode
        self.x = self.y = 0
        self.line1 = [0] * w
        self.line2 = [0] * w
        self.r = [[0] * 3 for _ in range(3)]
        self.de_dly = self.fs_dly = self.cv_dly = 0
        self.o_mask = self.o_de = self.o_fs = 0

    def step(self, i_de, i_fs, i_mask):
        # ---- 输出寄存（沿前状态） ----
        cv = 1 if (self.x >= 2 and self.y >= 2 and
                   self.x <= self.w - 1 and self.y <= self.h - 1) else 0
        flat = [self.r[i][j] for i in range(3) for j in range(3)]
        wr = all(flat) if self.erode else any(flat)
        new_o_mask = wr if self.cv_dly else 0
        new_o_de = self.de_dly
        new_o_fs = self.fs_dly

        if i_de:
            old_l1 = self.line1[self.x]
            old_l2 = self.line2[self.x]
            self.line2[self.x] = old_l1
            self.line1[self.x] = i_mask
            r = self.r
            r[0][0], r[0][1], r[0][2] = r[0][1], r[0][2], old_l2
            r[1][0], r[1][1], r[1][2] = r[1][1], r[1][2], old_l1
            r[2][0], r[2][1], r[2][2] = r[2][1], r[2][2], i_mask
            self.de_dly = 1
            self.fs_dly = i_fs
            self.cv_dly = cv
            # I_frame_start 与帧首像素同拍：本拍即 (0,0)，然后正常递增
            if i_fs:
                self.x = 1 if self.w > 1 else 0
                self.y = 0
            elif self.x == self.w - 1:
                self.x = 0
                self.y = 0 if self.y == self.h - 1 else self.y + 1
            else:
                self.x += 1
        else:
            self.de_dly = 0
            self.fs_dly = 0
            self.cv_dly = 0

        self.o_mask, self.o_de, self.o_fs = new_o_mask, new_o_de, new_o_fs
        return self.o_mask, self.o_de, self.o_fs


def simulate(mem, drain=32, w=IM_W, h=IM_H, ops=OPS_ERODE):
    """复刻 tb_morphology.v：2 帧驱动 + drain 排空，采集第 2 帧输出。"""
    stages = [Stage(w, h, e) for e in ops]
    collected = []
    out_frame = 0

    def feed(i_de, i_fs, i_mask):
        nonlocal out_frame
        m, de, fs = i_mask, i_de, i_fs
        for s in stages:
            m, de, fs = s.step(de, fs, m)
        if de and fs:
            out_frame += 1
        if de and out_frame == 2 and len(collected) < w * h:
            collected.append(m)

    for _ in range(2):
        for i in range(w * h):
            feed(1, 1 if i == 0 else 0, int(mem[i]))
    for _ in range(drain):
        feed(0, 0, 0)
    return np.array(collected, dtype=np.uint8)


def read_dec(path):
    with open(path) as f:
        return np.array([int(x) for line in f if line.strip()
                         for x in line.split()], dtype=np.uint8)


def main():
    mem = read_dec(os.path.join(DATA, "input_binary.hex"))
    rtl = read_dec(os.path.join(DATA, "rtl_morph.hex"))
    gold = read_dec(os.path.join(DATA, "golden_morph.hex"))
    model = simulate(mem)

    d = np.nonzero(model[:len(rtl)] - rtl[:len(rtl)])[0]
    print("模型 vs RTL: 差异 %d/%d %s" %
          (len(d), len(rtl), "（模型与 RTL 逐 token 一致）" if len(d) == 0 else ""))

    m2 = model.reshape(IM_H, IM_W)
    g2 = gold[:N].reshape(IM_H, IM_W)

    # 语义探针 1：全 1 输入下非零输出 = 有效输出区
    probe = simulate(np.ones(N, dtype=np.uint8)).reshape(IM_H, IM_W)
    nz = np.argwhere(probe > 0)
    print("全 1 探针: 非零输出 %d 点，y>=%d x>=%d → 有效区 x>=%d 且 y>=%d %s" %
          (len(nz), int(nz[:, 0].min()), int(nz[:, 1].min()),
           VALID_X_LO, VALID_Y_LO,
           "OK" if (len(nz) == (IM_H - VALID_Y_LO) * (IM_W - VALID_X_LO))
           else "!!"))

    # 语义探针 2：固定映射 (dx=-6,dy=-6) 与 golden 精确一致
    mism = tot = 0
    for y in range(VALID_Y_LO, IM_H):
        for x in range(VALID_X_LO, IM_W):
            tot += 1
            if m2[y, x] != g2[y - MORPH_SHIFT, x - MORPH_SHIFT]:
                mism += 1
    print("映射 (dx=-%d,dy=-%d): 失配 %d/%d" % (MORPH_SHIFT, MORPH_SHIFT, mism, tot))

    # 语义探针 3：输出帧覆盖不到的 golden 右下角
    s = MORPH_SHIFT
    dropped = int(g2[IM_H - s:, :].sum() + g2[:, IM_W - s:].sum()
                  - g2[IM_H - s:, IM_W - s:].sum())
    print("golden 前景 %d = 本帧输出流内 %d + 右下 %d 行/列 %d 点" %
          (int(g2.sum()), int(g2[:IM_H - s, :IM_W - s].sum()), s, dropped))


if __name__ == "__main__":
    main()