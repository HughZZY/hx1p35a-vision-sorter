#!/usr/bin/env python3
"""
把 RTL 仿真输出的 hex 文件转成直观图片：
1) 重建灰度图/Sobel图，一眼看出算法效果
2) 画出前 128 个像素的波形，像示波器一样看时序
"""
import os, sys
import numpy as np

import matplotlib
matplotlib.use('Agg')  # 无GUI模式，直接保存图片
import matplotlib.pyplot as plt

SIM_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA_DIR = os.path.join(SIM_DIR, 'data')

def load_hex(path):
    if not os.path.exists(path):
        return None
    with open(path, 'r') as f:
        vals = [int(line.strip(), 16) for line in f if line.strip()]
    return np.array(vals, dtype=np.uint8)


def main():
    gray_rtl   = load_hex(os.path.join(DATA_DIR, 'rtl_gray.hex'))
    gray_gold  = load_hex(os.path.join(DATA_DIR, 'golden_gray.hex'))
    sobel_rtl  = load_hex(os.path.join(DATA_DIR, 'rtl_sobel.hex'))
    sobel_gold = load_hex(os.path.join(DATA_DIR, 'golden_sobel.hex'))

    # ---------- 图 1: 重建图像 ----------
    fig, axes = plt.subplots(2, 3, figsize=(12, 7))

    # 灰度
    for ax_row, (rtl, gold, title) in enumerate([
        (gray_rtl, gray_gold, 'Gray'),
        (sobel_rtl, sobel_gold, 'Sobel')
    ]):
        if gold is not None:
            axes[ax_row, 0].imshow(gold[:768].reshape(24, 32), cmap='gray', vmin=0, vmax=255)
            axes[ax_row, 0].set_title(f'Golden {title}')
        if rtl is not None:
            axes[ax_row, 1].imshow(rtl[:768].reshape(24, 32), cmap='gray', vmin=0, vmax=255)
            axes[ax_row, 1].set_title(f'RTL {title}')
        if gold is not None and rtl is not None:
            diff = np.abs(rtl[:768].astype(int) - gold[:768].astype(int)).reshape(24, 32)
            im = axes[ax_row, 2].imshow(diff, cmap='hot', vmin=0, vmax=5)
            axes[ax_row, 2].set_title(f'{title} Diff')
            plt.colorbar(im, ax=axes[ax_row, 2], fraction=0.046)

    for ax in axes.flat:
        ax.axis('off')
    plt.tight_layout()
    img_path = os.path.join(DATA_DIR, 'verify_images.png')
    plt.savefig(img_path, dpi=150)
    print(f"[OK] 图像对比已保存: {img_path}")

    # ---------- 图 2: 前 128 点波形（像示波器） ----------
    if gray_rtl is not None and gray_gold is not None:
        N = min(128, len(gray_rtl))
        t = np.arange(N) * 10  # 假设 pixel clock = 10 ns

        fig2, ax2 = plt.subplots(figsize=(14, 4))
        ax2.step(t, gray_gold[:N], where='post', label='Golden', color='C0', alpha=0.8)
        ax2.step(t, gray_rtl[:N],   where='post', label='RTL',   color='C1', alpha=0.8, linestyle='--')
        ax2.set_xlabel('Time (ns)')
        ax2.set_ylabel('Gray Value')
        ax2.set_title('First 128 Pixels Waveform (Golden vs RTL)')
        ax2.legend()
        ax2.grid(True, alpha=0.3)
        ax2.set_xlim(0, t[-1])

        wave_path = os.path.join(DATA_DIR, 'waveform.png')
        plt.tight_layout()
        plt.savefig(wave_path, dpi=150)
        print(f"[OK] 波形图已保存: {wave_path}")

    # ---------- 控制台打印数值对照 ----------
    print("\n" + "="*60)
    print("前 16 个像素的灰度值对比 (RTL 滞后 Golden 1 拍)")
    print("="*60)
    if gray_rtl is not None and gray_gold is not None:
        print(f"{'Index':>6} | {'Golden':>8} | {'RTL':>8} | {'Match':>8}")
        print("-" * 40)
        for i in range(16):
            match = "✓" if gray_rtl[i] == gray_gold[i] else "✗"
            print(f"{i:>6} | {gray_gold[i]:>8} | {gray_rtl[i]:>8} | {match:>8}")
        mism = np.sum(gray_rtl != gray_gold)
        print(f"\n总像素: {len(gray_gold)}  不匹配: {mism}")

    print("[Done] Images saved to data/*.png")
    # plt.show()  # skip GUI for headless


if __name__ == '__main__':
    main()
