"""Regression tests for the touching-workpiece splitter.

Run:  python OpenCV\test_split_logic.py

The checks mirror what went wrong on the real clips: a *single* card whose
axis-aligned box is a little over the single-workpiece limit must stay one
detection, while two genuinely touching cards must still be separated.
"""

import sys
from pathlib import Path

import cv2
import numpy as np


HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

from vision_reference import VisionReference  # noqa: E402


def triangle_mask(size, rotation=0):
    """Isosceles right triangle, the shape of the real 5 cm card."""
    mask = np.zeros((size, size), dtype=np.uint8)
    points = np.array(
        [[size // 2, 0], [0, size // 2], [size - 1, size // 2]], dtype=np.int32
    )
    cv2.fillPoly(mask, [points], 255)
    if rotation:
        matrix = cv2.getRotationMatrix2D((size / 2, size / 2), rotation, 1.0)
        mask = cv2.warpAffine(mask, matrix, (size, size), flags=cv2.INTER_NEAREST)
    return mask


def rectangle_mask(width, height):
    return np.full((height, width), 255, dtype=np.uint8)


def circle_mask(diameter):
    mask = np.zeros((diameter, diameter), dtype=np.uint8)
    radius = diameter // 2
    cv2.circle(mask, (radius, radius), radius - 1, 255, -1)
    return mask


def touching_pair(first_width, second_width, height, bridge_height=None):
    """Two cards of the same colour joined by a narrow bridge."""
    total = first_width + second_width
    mask = np.zeros((height, total), dtype=np.uint8)
    mask[:, :first_width] = 255
    mask[:, first_width:total] = 255
    gap = max(4, total // 12)
    mask[:, first_width:first_width + gap] = 0
    if bridge_height is None:
        bridge_height = max(6, height // 4)
    top = (height - bridge_height) // 2
    mask[top:top + bridge_height, first_width:first_width + gap] = 255
    return mask


def touching_triangles(size=500, gap=20):
    """Two isosceles right triangles joined by a narrow bridge."""
    height = size // 2 + 1
    single = np.zeros((height, size), dtype=np.uint8)
    points = np.array(
        [[size // 2, 0], [0, height - 1], [size - 1, height - 1]], dtype=np.int32
    )
    cv2.fillPoly(single, [points], 255)
    mask = np.zeros((height, 2 * size + gap), dtype=np.uint8)
    mask[:, :size] = single
    mask[:, size + gap:size + gap + size] = single
    # Join the two cards along the bottom, where their columns are widest.
    mask[height - 16:height, size:size + gap] = 255
    return mask


def piece_count(detector, mask):
    contours, _ = cv2.findContours(mask, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
    x, y, w, h = cv2.boundingRect(max(contours, key=cv2.contourArea))
    pieces = detector._split_touching(mask, x, y, w, h)
    return 0 if pieces is None else len(pieces)


def main():
    detector = VisionReference(
        min_area=2000, max_single_width=380, max_single_height=340, color_space="rgb"
    )
    cases = [("single triangle 0deg", triangle_mask(520, 0), 0)]
    for angle in (45, 90, 135, 180, 225):
        cases.append((f"single triangle rotated {angle}", triangle_mask(520, angle), 0))
    cases.append(("single rectangle 500x350", rectangle_mask(500, 350), 0))
    cases.append(("single rectangle 520x280", rectangle_mask(520, 280), 0))
    cases.append(("single circle 400px", circle_mask(400), 0))
    cases.append(("two touching rectangles 300+300", touching_pair(300, 300, 300), 2))
    cases.append(("two touching rectangles 380+380", touching_pair(380, 380, 320), 2))
    cases.append(("two touching triangles 260+260", touching_triangles(260, 20), 2))
    cases.append(("two touching rectangles, 1px neck", touching_pair(300, 300, 300, 1), 2))

    failures = 0
    for name, mask, expected in cases:
        pieces = piece_count(detector, mask)
        status = "ok  " if pieces == expected else "FAIL"
        if pieces != expected:
            failures += 1
        print(f"[{status}] {name:32s} pieces={pieces} expected={expected}")

    print(f"\n{len(cases) - failures}/{len(cases)} cases passed")
    raise SystemExit(1 if failures else 0)


if __name__ == "__main__":
    main()
