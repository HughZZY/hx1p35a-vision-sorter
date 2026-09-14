"""Pixel primitives that mirror the planned FPGA pipeline.

These are deliberately written with the integer arithmetic the RTL will use
(shift-add luma, a comparator for binarisation, a 3x3 Sobel sum) instead of
calling the nearest OpenCV convenience function, so the reference output and
the hardware output can be compared stage by stage.
"""

import cv2
import numpy as np


# BT.601 luma with 8-bit weights: 77 + 150 + 29 = 256.
LUMA_RED = 77
LUMA_GREEN = 150
LUMA_BLUE = 29


def to_gray(frame):
    """Integer luma. Differs from cv2.COLOR_BGR2GRAY by at most 1 LSB."""
    blue, green, red = cv2.split(frame.astype(np.uint16))
    luma = (red * LUMA_RED + green * LUMA_GREEN + blue * LUMA_BLUE) >> 8
    return luma.astype(np.uint8)


def binarize(gray, threshold=150, otsu=False, invert=True, roi=None):
    """Single threshold to 0/255. Returns (binary, used_threshold).

    `invert` keeps the workpiece convention used everywhere else in the demo:
    white = object, black = background. `roi` is an (x0, y0, x1, y1) box
    outside which the result is forced to zero; the RTL equivalent is an x/y
    gate on the pixel counter.
    """
    region = gray
    if roi is not None:
        x0, y0, x1, y1 = roi
        region = gray[y0:y1, x0:x1]
    if otsu:
        value, binary = cv2.threshold(
            region, 0, 255, cv2.THRESH_BINARY + cv2.THRESH_OTSU
        )
    else:
        value = float(threshold)
        _, binary = cv2.threshold(region, threshold, 255, cv2.THRESH_BINARY)
    if invert:
        binary = cv2.bitwise_not(binary)
    if roi is not None:
        full = np.zeros_like(gray)
        full[y0:y1, x0:x1] = binary
        binary = full
    return binary, value


def sobel_edges(gray, threshold=120):
    """3x3 Sobel, magnitude |Gx| + |Gy|, fixed threshold. Returns (edges, magnitude).

    BORDER_REPLICATE matches an RTL window that holds the edge pixel at the
    image border. No non-maximum suppression and no hysteresis: those are the
    Canny steps that are expensive on hardware.
    """
    # CV_16S holds the 3x3 Sobel response (|Gx| <= 4 * 255); the L1 sum is
    # widened so the threshold comparison matches the RTL adder.
    gx = cv2.Sobel(
        gray, cv2.CV_16S, 1, 0, ksize=3, borderType=cv2.BORDER_REPLICATE
    )
    gy = cv2.Sobel(
        gray, cv2.CV_16S, 0, 1, ksize=3, borderType=cv2.BORDER_REPLICATE
    )
    magnitude = np.abs(gx.astype(np.int32)) + np.abs(gy.astype(np.int32))
    edges = np.where(magnitude > threshold, 255, 0).astype(np.uint8)
    return edges, magnitude
