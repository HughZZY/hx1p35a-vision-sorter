"""Interactive PC vision demo for video files and live cameras."""

import argparse
import json
import time
import tkinter as tk
from tkinter import filedialog
from pathlib import Path

import cv2
import numpy as np

from lighting import LightingCorrection
from primitives import binarize, frame_difference, sobel_edges, to_gray
from tracking import InspectionTracker
from ui_text import ChineseTextRenderer
from vision_reference import COLOR_SPACES, DRAW_COLORS, VisionReference


ROOT = Path(__file__).resolve().parents[1]
DEFAULT_VIDEO = ROOT / "Data" / "Demo" / "conveyor_demo_black_belt_raw.mp4"
LOGO_PATH = ROOT / "Data" / "9LOGIC.webp"
LOGO_HEIGHT = 52
BELT_ROI = (220, 0, 1060, 720)
# Exclude the physical belt edge/side line from bright-object binarisation.
# The colour path keeps the wider ROI because its masks reject neutral edges.
BINARY_ROI = (228, 0, 1052, 720)
MODES = ["ORIGINAL", "GRAY", "BINARY", "COLOR", "EDGE", "MOTION", "DETECT"]
MODE_LABELS = ["原图", "灰度", "二值", "颜色分割", "边缘", "帧差", "检测"]
MODE_DESCRIPTIONS = [
    "原始彩色视频",
    "整数亮度，权重 77/150/29",
    "灰度阈值二值化，白色为工件",
    "颜色分割掩膜，按红/绿/蓝分离",
    "Sobel |Gx|+|Gy| 过阈值",
    "当前帧与上一帧的灰度差，白色为像素变化区域",
    "显示分类、跟踪与异常判断",
]
COLOR_LABELS = {"red": "红色", "green": "绿色", "blue": "蓝色", "gray": "灰度"}
SHAPE_LABELS = {"rectangle": "矩形", "triangle": "三角形", "circle": "圆形"}
EVENT_LABELS = {
    "OUT_LEFT": "左侧越界",
    "OUT_RIGHT": "右侧越界",
    "TOO_CLOSE": "工件距离过近",
    "TILTED": "工件倾斜",
    "TILTED_RECTANGLE": "矩形倾斜",
    "TILTED_TRIANGLE": "三角形倾斜",
    "JAM": "工件堵塞",
    "MERGED": "工件粘连",
}
WARNING_LABELS = {
    "OUT_LEFT": "左侧越界",
    "OUT_RIGHT": "右侧越界",
    "TOO_CLOSE": "间距过近",
    "TILTED": "倾斜",
    "TILTED_RECTANGLE": "倾斜",
    "TILTED_TRIANGLE": "倾斜",
    "JAM": "堵塞",
    "MERGED": "工件粘连",
}
WINDOW_NAME = "PC Vision Inspection"


def parse_source(value):
    return int(value) if value.isdigit() else value


def choose_source():
    root = tk.Tk()
    root.withdraw()
    path = filedialog.askopenfilename(
        title="选择传送带视频或图片",
        filetypes=[
            ("视频/图片", "*.mp4 *.avi *.mov *.mkv *.jpg *.jpeg *.png *.bmp"),
            ("所有文件", "*.*"),
        ],
    )
    root.destroy()
    return path


def auto_inspection_geometry(width, height, frame=None):
    """Locate a dark conveyor, falling back to a centered inspection band."""
    if frame is not None:
        gray = cv2.cvtColor(frame, cv2.COLOR_BGR2GRAY)
        # Use the lower, unobstructed belt section. The motor and cable live
        # near the top/right and must not participate in belt calibration.
        edge_samples = []
        for fraction in np.linspace(0.55, 0.90, 9):
            y = min(height - 1, max(0, int(round(height * fraction))))
            dark = gray[y] < 110
            starts = np.where(dark & ~np.r_[False, dark[:-1]])[0]
            ends = np.where(dark & ~np.r_[dark[1:], False])[0]
            runs = [(int(s), int(e)) for s, e in zip(starts, ends) if e - s + 1 >= width * 0.20]
            if runs:
                edge_samples.append(max(runs, key=lambda pair: pair[1] - pair[0]))
        if len(edge_samples) >= 3:
            left = int(np.median([pair[0] for pair in edge_samples]))
            right = int(np.median([pair[1] + 1 for pair in edge_samples]))
            if right - left >= width * 0.25:
                y1, y2 = int(height * 0.05), int(height * 0.95)
                return (left, y1, right, y2), int(round(y1 + 0.80 * (y2 - y1)))
        dark = cv2.inRange(gray, 0, 100)
        kernel_size = max(9, int(round(min(width, height) * 0.03))) | 1
        kernel = cv2.getStructuringElement(cv2.MORPH_RECT, (kernel_size, kernel_size))
        dark = cv2.morphologyEx(dark, cv2.MORPH_CLOSE, kernel)
        contours, _ = cv2.findContours(dark, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
        candidates = []
        for contour in contours:
            x, y, w, h = cv2.boundingRect(contour)
            area = cv2.contourArea(contour)
            if area >= width * height * 0.10 and h >= height * 0.40 and w >= width * 0.15:
                candidates.append((area, x, y, w, h))
        if candidates:
            _, x, y, w, h = max(candidates)
            pad_x, pad_y = int(round(width * 0.05)), int(round(height * 0.01))
            x1, x2 = max(0, x - pad_x), min(width, x + w + pad_x)
            y1, y2 = max(0, y - pad_y), min(height, y + h + pad_y)
            count_line_y = int(round(y1 + 0.80 * (y2 - y1)))
            return (x1, y1, x2, y2), count_line_y

    # The supplied camera is vertical; its belt occupies a narrower central
    # strip.  Keep a wider band for ordinary landscape webcam footage.
    x_margin = int(round(width * (0.35 if height > width else 0.18)))
    y_margin = int(round(height * 0.05))
    x1, x2 = x_margin, width - x_margin
    y1, y2 = y_margin, height - y_margin
    count_line_y = int(round(y1 + 0.80 * (y2 - y1)))
    return (x1, y1, x2, y2), count_line_y


def estimate_belt_edges(frame, previous_roi=None):
    """Estimate live belt edges using fixed scan lines and integer-like runs."""
    height, width = frame.shape[:2]
    gray = cv2.cvtColor(frame, cv2.COLOR_BGR2GRAY)
    center_hint = (previous_roi[0] + previous_roi[2]) // 2 if previous_roi else width // 2
    samples = []
    for fraction in np.linspace(0.58, 0.88, 7):
        y = min(height - 1, max(0, int(round(height * fraction))))
        dark = gray[y] < 110
        starts = np.where(dark & ~np.r_[False, dark[:-1]])[0]
        ends = np.where(dark & ~np.r_[dark[1:], False])[0]
        runs = [(int(s), int(e) + 1) for s, e in zip(starts, ends)
                if e - s + 1 >= int(width * 0.20)]
        if not runs:
            continue
        run = min(runs, key=lambda pair: (abs((pair[0] + pair[1]) // 2 - center_hint),
                                         -(pair[1] - pair[0])))
        if width * 0.30 <= run[1] - run[0] <= width * 0.85:
            samples.append(run)
    if len(samples) < 4:
        return None
    left = int(np.median([item[0] for item in samples]))
    right = int(np.median([item[1] for item in samples]))
    if right - left < int(width * 0.30):
        return None
    return left, right


def panel(frame, x1, y1, x2, y2, opacity=0.72):
    x1, y1 = max(0, x1), max(0, y1)
    x2, y2 = min(frame.shape[1], x2), min(frame.shape[0], y2)
    overlay = frame[y1:y2, x1:x2].copy()
    overlay[:] = (20, 24, 27)
    cv2.addWeighted(overlay, opacity, frame[y1:y2, x1:x2], 1 - opacity, 0, frame[y1:y2, x1:x2])


def load_logo(path, height, transparent=False):
    """Load the logo as a BGRA overlay scaled to `height` pixels.

    The default keeps the original white plate (rounded corners, small
    padding) so the dark wordmark stays readable over the bright belt and the
    dark background alike. `transparent=True` instead keys out the outer white
    background and keeps white areas enclosed by the artwork opaque.
    """
    image = cv2.imread(str(path), cv2.IMREAD_UNCHANGED)
    if image is None:
        print(f"warning: logo not readable, skipping: {path}")
        return None
    if image.ndim == 2:
        image = cv2.cvtColor(image, cv2.COLOR_GRAY2BGR)
    if image.shape[2] == 4:
        return _resize_overlay(
            image[:, :, :3].astype(np.float32),
            image[:, :, 3].astype(np.float32),
            height,
            padding=0.0,
            rounded=False,
        )

    bgr = image[:, :, :3].astype(np.float32)
    minimum = bgr.min(axis=2)
    ink = minimum < 240
    ys, xs = np.where(ink)
    if len(xs) == 0:
        return None
    y1, y2 = int(ys.min()), int(ys.max()) + 1
    x1, x2 = int(xs.min()), int(xs.max()) + 1

    if not transparent:
        return _resize_overlay(bgr[y1:y2, x1:x2], None, height, padding=0.16)

    rows, columns = minimum.shape
    white = (minimum >= 235).astype(np.uint8)
    filled = white.copy()
    visit = np.zeros((rows + 2, columns + 2), dtype=np.uint8)
    seeds = (
        [(x, 0) for x in range(columns)]
        + [(x, rows - 1) for x in range(columns)]
        + [(0, y) for y in range(rows)]
        + [(columns - 1, y) for y in range(rows)]
    )
    for seed in seeds:
        if filled[seed[1], seed[0]] == 1:
            cv2.floodFill(filled, visit, seed, 2)
    outer = filled == 2
    interior_white = (~outer) & (minimum >= 235)
    alpha = np.where(outer, 0.0, 255.0 - minimum).astype(np.float32)
    premultiplied = bgr - minimum[:, :, None]
    alpha[interior_white] = 255.0
    premultiplied[interior_white] = 255.0
    return _resize_overlay(
        premultiplied[y1:y2, x1:x2],
        alpha[y1:y2, x1:x2],
        height,
        padding=0.0,
        premultiplied=True,
    )


def _resize_overlay(
    bgr, alpha, height, padding=0.0, premultiplied=False, rounded=True
):
    """Scale the artwork to `height` and give it a rounded-corner alpha mask."""
    artwork_height = bgr.shape[0]
    if padding > 0.0:
        margin = int(round(artwork_height * padding))
        bgr = np.pad(
            bgr,
            ((margin, margin), (margin, margin), (0, 0)),
            mode="constant",
            constant_values=255.0,
        )
        alpha = None if alpha is None else np.pad(
            alpha, ((margin, margin), (margin, margin)), constant_values=255.0
        )
    scale = float(height) / bgr.shape[0]
    size = (max(1, int(round(bgr.shape[1] * scale))), int(height))
    if alpha is None:
        resized = cv2.resize(bgr, size, interpolation=cv2.INTER_AREA)
        resized_alpha = _rounded_mask(size)
    else:
        stacked = cv2.resize(
            np.dstack([bgr, alpha]), size, interpolation=cv2.INTER_AREA
        )
        resized, resized_alpha = stacked[:, :, :3], stacked[:, :, 3]
        if premultiplied:
            weight = np.maximum(resized_alpha, 1.0)[:, :, None] / 255.0
            resized = np.clip(resized / weight, 0, 255)
        if rounded:
            resized_alpha = np.minimum(resized_alpha, _rounded_mask(size))
    return np.dstack([resized, resized_alpha]).astype(np.uint8)


def _rounded_mask(size, supersample=4):
    """Anti-aliased rounded-rectangle mask for the logo plate."""
    width, height = size
    radius = max(2, int(round(height * 0.16)))
    mask = np.zeros((height * supersample, width * supersample), dtype=np.uint8)
    unit = supersample
    right, bottom, corner = width * unit - 1, height * unit - 1, radius * unit
    cv2.rectangle(mask, (corner, 0), (right - corner, bottom), 255, -1)
    cv2.rectangle(mask, (0, corner), (right, bottom - corner), 255, -1)
    for center in (
        (corner, corner), (right - corner, corner),
        (corner, bottom - corner), (right - corner, bottom - corner),
    ):
        cv2.circle(mask, center, corner, 255, -1)
    return cv2.resize(mask, size, interpolation=cv2.INTER_AREA).astype(np.float32)


class DemoApp:
    def __init__(
        self,
        source,
        min_area=500,
        transparent_logo=False,
        max_single_width=190,
        max_single_height=170,
        color_space="hsv",
        binary_threshold=50,
        binary_otsu=False,
        adaptive_binary=False,
        binary_invert=False,
        edge_threshold=120,
        motion_threshold=20,
        detection_source="color",
        lighting=None,
        roi=None,
        count_line_y=555,
        edge_margin=None,
    ):
        self.source = source
        self.detector = VisionReference(
            min_area=min_area,
            max_single_width=max_single_width,
            max_single_height=max_single_height,
            color_space=color_space,
        )
        self.roi = tuple(roi) if roi else None
        safe_left = self.roi[0] if self.roi else 315
        safe_right = self.roi[2] if self.roi else 965
        if edge_margin is None:
            edge_margin = int(round((safe_right - safe_left) * 0.08)) if self.roi else 0
        self.edge_margin = int(edge_margin)
        self.geometry_alpha = 0.12
        self.geometry_step_limit = 4
        # Require repeated scan-line agreement before moving the live belt
        # guides. This is the streaming equivalent of a small debounce FSM;
        # a workpiece, hand, or motor shadow cannot move the ROI in one frame.
        self.geometry_pending = None
        self.geometry_pending_hits = 0
        self.geometry_confirm_frames = 3
        self.geometry_confirm_tolerance = 18
        self.geometry_check_interval_frames = 150
        self.next_geometry_check_frame = 0
        self.tracker = InspectionTracker(
            max_tracks=4,
            count_line_y=count_line_y,
            safe_left=safe_left,
            safe_right=safe_right,
            edge_margin=self.edge_margin,
        )
        self.text_renderer = ChineseTextRenderer()
        self.logo = load_logo(LOGO_PATH, LOGO_HEIGHT, transparent=transparent_logo)
        self.lighting = lighting if lighting is not None else LightingCorrection()
        self.binary_threshold = int(binary_threshold)
        self.binary_otsu = bool(binary_otsu)
        self.adaptive_binary = bool(adaptive_binary)
        self.binary_invert = bool(binary_invert)
        self.binary_value = float(binary_threshold)
        self.binary_calibrated = False
        self.edge_threshold = int(edge_threshold)
        self.motion_threshold = int(motion_threshold)
        self.detection_source = detection_source
        self.count_line_y = int(count_line_y)
        self.previous_gray = None
        self.motion_mask = None
        self.binary_calibrated = False
        self.text_items = []
        self.mode_index = MODES.index("DETECT")
        self.paused = False
        self.buttons = []
        self.all_events = set()
        self.frame_count = 0
        self.detection_frames = 0
        self.geometry_updates = 0
        self.geometry_pending = None
        self.geometry_pending_hits = 0
        self.next_geometry_check_frame = 0

    def calibrate_binary_threshold(self, gray):
        """Choose one bounded global threshold from the startup belt ROI."""
        if not self.adaptive_binary or self.binary_calibrated:
            return
        roi = self.roi if self.roi else (BINARY_ROI[0], 0, min(BINARY_ROI[2], gray.shape[1]), gray.shape[0])
        x0, y0, x1, y1 = roi
        region = gray[max(0, y0):min(gray.shape[0], y1), max(0, x0):min(gray.shape[1], x1)]
        if region.size == 0:
            return
        value, _ = cv2.threshold(region, 0, 255, cv2.THRESH_BINARY + cv2.THRESH_OTSU)
        self.binary_value = float(max(70, min(160, int(round(value)))))
        self.binary_threshold = int(self.binary_value)
        self.binary_calibrated = True

    @property
    def mode(self):
        return MODES[self.mode_index]

    def reset(self):
        self.tracker.reset()
        self.all_events.clear()
        self.frame_count = 0
        self.detection_frames = 0
        self.geometry_updates = 0
        self.previous_gray = None
        self.motion_mask = None
        self.binary_calibrated = False
        self.geometry_pending = None
        self.geometry_pending_hits = 0
        self.next_geometry_check_frame = 0

    def update_geometry(self, frame):
        """Slowly track the belt edges so guide lines remain live and stable."""
        estimate = estimate_belt_edges(frame, self.roi)
        if estimate is None:
            self.geometry_pending = None
            self.geometry_pending_hits = 0
            return
        left, right = estimate
        old_left, old_y1, old_right, old_y2 = self.roi

        if self.geometry_pending is None:
            self.geometry_pending = (left, right)
            self.geometry_pending_hits = 1
            return
        pending_left, pending_right = self.geometry_pending
        if (
            abs(left - pending_left) <= self.geometry_confirm_tolerance
            and abs(right - pending_right) <= self.geometry_confirm_tolerance
        ):
            self.geometry_pending_hits += 1
            self.geometry_pending = (
                (pending_left * (self.geometry_pending_hits - 1) + left)
                // self.geometry_pending_hits,
                (pending_right * (self.geometry_pending_hits - 1) + right)
                // self.geometry_pending_hits,
            )
        else:
            self.geometry_pending = (left, right)
            self.geometry_pending_hits = 1
            return
        if self.geometry_pending_hits < self.geometry_confirm_frames:
            return
        left, right = self.geometry_pending
        self.geometry_pending = None
        self.geometry_pending_hits = 0

        def slew(old, new):
            target = old + self.geometry_alpha * (new - old)
            delta = max(-self.geometry_step_limit, min(self.geometry_step_limit, target - old))
            return int(round(old + delta))

        new_left = slew(old_left, left)
        new_right = slew(old_right, right)
        if new_right - new_left < 40:
            return
        self.roi = (new_left, old_y1, new_right, old_y2)
        self.tracker.safe_left = new_left
        self.tracker.safe_right = new_right
        self.geometry_updates += 1

    def text(self, value, position, size=17, color=(235, 238, 240), bold=False):
        self.text_items.append((value, position, size, color, bold))

    @staticmethod
    def event_text(events):
        visible = set(events)
        if "TILTED_RECTANGLE" in visible or "TILTED_TRIANGLE" in visible:
            visible.discard("TILTED")
        return " / ".join(EVENT_LABELS.get(item, item) for item in sorted(visible))

    def on_mouse(self, event, x, y, _flags, _parameter):
        if event != cv2.EVENT_LBUTTONDOWN:
            return
        for index, (x1, y1, x2, y2) in enumerate(self.buttons):
            if x1 <= x <= x2 and y1 <= y <= y2:
                self.mode_index = index
                break

    def base_mode(self, frame, mask):
        if self.mode == "GRAY":
            return cv2.cvtColor(to_gray(frame), cv2.COLOR_GRAY2BGR)
        if self.mode == "BINARY":
            # Use the calibrated belt ROI when available. The old 1080-wide
            # fallback was tied to the first camera/video and clips the belt
            # on 2160x3840 footage.
            if self.roi:
                x0, y0, x1, y1 = self.roi
                inset = max(8, int(round((x1 - x0) * 0.02)))
                roi = (x0 + inset, y0, x1 - inset, y1)
            else:
                roi = (BINARY_ROI[0], 0, BINARY_ROI[2], frame.shape[0])
            binary, value = binarize(
                to_gray(frame),
                threshold=self.binary_threshold,
                otsu=self.binary_otsu and not self.adaptive_binary,
                invert=self.binary_invert,
                roi=roi,
            )
            self.binary_value = value
            return cv2.cvtColor(binary, cv2.COLOR_GRAY2BGR)
        if self.mode == "COLOR":
            return cv2.cvtColor(mask, cv2.COLOR_GRAY2BGR)
        if self.mode == "EDGE":
            edges, _ = sobel_edges(to_gray(frame), self.edge_threshold)
            return cv2.cvtColor(edges, cv2.COLOR_GRAY2BGR)
        if self.mode == "MOTION":
            motion = self.motion_mask
            if motion is None:
                motion = np.zeros(frame.shape[:2], dtype=np.uint8)
            return cv2.cvtColor(motion, cv2.COLOR_GRAY2BGR)
        return frame.copy()

    def mode_detail(self):
        if self.mode == "BINARY":
            kind = "Otsu自动" if self.binary_otsu else "固定"
            return f"二值阈值：{self.binary_value:.0f}({kind})"
        if self.mode == "EDGE":
            return f"Sobel阈值：{self.edge_threshold}   |Gx|+|Gy|  边界clamp"
        if self.mode == "MOTION":
            return (
                f"帧差阈值：{self.motion_threshold}   ROI X={BELT_ROI[0]}~{BELT_ROI[2]}"
                "   白色=像素变化，不等于目标框"
            )
        if self.mode == "COLOR":
            return f"颜色判据：{self.detector.color_space.upper()}"
        if self.mode == "GRAY":
            return "灰度权重：R77 G150 B29"
        return ""

    def draw_detection(self, frame, tracks):
        for track in tracks:
            d = track.detection
            color = DRAW_COLORS[d.color]
            warnings = sorted({WARNING_LABELS.get(name, name) for name in track.warnings})

            cv2.rectangle(frame, (d.x, d.y), (d.x + d.w - 1, d.y + d.h - 1), color, 2)
            cv2.circle(frame, (d.cx, d.cy), 4, (10, 10, 10), -1)
            color_name = COLOR_LABELS.get(d.color, d.color)
            shape_name = SHAPE_LABELS.get(d.shape, "未知形状")
            label = f"编号{track.track_id} {color_name}{shape_name}"
            self.text(label, (d.x, max(0, d.y - 43)), 16, color, True)
            detail = f"质心({d.cx},{d.cy})  倾角{d.angle:.0f}度"
            self.text(detail, (d.x, max(18, d.y - 23)), 14, color)
            if warnings:
                warning_y = d.y + d.h + 3
                if warning_y > frame.shape[0] - 80:
                    warning_y = max(0, d.y - 64)
                self.text(" / ".join(warnings), (d.x, warning_y), 16, (0, 0, 255), True)

    def draw_guides(self, frame):
        height, width = frame.shape[:2]
        if self.roi:
            x1, y1, x2, y2 = self.roi
            cv2.rectangle(frame, (x1, y1), (x2 - 1, y2 - 1), (0, 255, 255), 2)
            left_limit = x1 + self.edge_margin
            right_limit = x2 - self.edge_margin
            cv2.line(frame, (left_limit, y1), (left_limit, y2 - 1), (0, 165, 255), 2)
            cv2.line(frame, (right_limit, y1), (right_limit, y2 - 1), (0, 165, 255), 2)
            center = (x1 + x2) // 2
            cv2.line(frame, (center, y1), (center, y2 - 1), (0, 0, 0), 5)
            cv2.line(frame, (center, y1), (center, y2 - 1), (255, 255, 0), 2)
            cv2.line(frame, (x1, self.count_line_y), (x2 - 1, self.count_line_y), (0, 0, 0), 10)
            cv2.line(frame, (x1, self.count_line_y), (x2 - 1, self.count_line_y), (0, 255, 255), 5)
            cv2.putText(frame, f"COUNT Y={self.count_line_y}", (x1 + 12, self.count_line_y - 12),
                        cv2.FONT_HERSHEY_SIMPLEX, max(0.7, frame.shape[1] / 2160.0), (0, 0, 0), 5, cv2.LINE_AA)
            cv2.putText(frame, f"COUNT Y={self.count_line_y}", (x1 + 12, self.count_line_y - 12),
                        cv2.FONT_HERSHEY_SIMPLEX, max(0.7, frame.shape[1] / 2160.0), (0, 255, 255), 2, cv2.LINE_AA)
            return
        cv2.line(frame, (315, 0), (315, height - 1), (0, 165, 255), 2)
        cv2.line(frame, (965, 0), (965, height - 1), (0, 165, 255), 2)
        cv2.line(frame, (640, 0), (640, height - 1), (255, 255, 0), 1)
        cv2.line(frame, (220, 555), (1060, 555), (0, 255, 255), 2)

    def draw_logo(self, frame):
        if self.logo is None:
            return
        height, width = self.logo.shape[:2]
        x = 18
        y = frame.shape[0] - height - 14
        if y < 0 or x + width > frame.shape[1]:
            return
        region = frame[y:y + height, x:x + width].astype(np.float32)
        alpha = self.logo[:, :, 3:4].astype(np.float32) / 255.0
        blended = self.logo[:, :, :3].astype(np.float32) * alpha + region * (1.0 - alpha)
        frame[y:y + height, x:x + width] = np.clip(blended, 0, 255).astype(np.uint8)

    def draw_ui(self, frame, events, fps, frame_index, frame_total):
        height, width = frame.shape[:2]
        if self.mode == "MOTION":
            status = "仅显示像素变化"
            status_color = (140, 220, 255)
        else:
            status = "正常" if not events else self.event_text(events)
            status_color = (90, 230, 120) if not events else (80, 80, 255)
        lines = [
            (f"功能模式：{MODE_LABELS[self.mode_index]}", (240, 240, 240)),
            (f"显示说明：{MODE_DESCRIPTIONS[self.mode_index]}", (205, 210, 215)),
            (f"帧率：{fps:5.1f}   帧号：{frame_index}/{frame_total or '-'}", (205, 210, 215)),
            (
                f"检测ROI：{self.roi if self.roi else '默认'}   计数线：Y={self.count_line_y}",
                (205, 210, 215),
            ),
            (
                f"过近间隙：{self.tracker.min_gap:.0f}像素   "
                f"倾斜阈值：{self.tracker.tilt_limit:.0f}度   "
                f"消抖：{self.tracker.event_on_frames}帧",
                (205, 210, 215),
            ),
        ]
        detail = self.mode_detail()
        if detail:
            lines.append((detail, (205, 210, 215)))
        if self.lighting.enabled:
            lines.append((f"光照校正：{self.lighting.describe()}", (140, 220, 255)))
        lines.append((f"边缘安全余量：{self.edge_margin}px（框边越线告警）", (205, 210, 215)))
        lines.append((f"当前状态：{status}", status_color))
        panel(frame, 12, 12, 585, 30 + len(lines) * 25)
        for index, (text, color) in enumerate(lines):
            self.text(
                text,
                (26, 19 + index * 25),
                17,
                color,
                index in (0, len(lines) - 1),
            )

        panel(frame, width - 285, 12, width - 12, 151)
        counts = self.tracker.shape_counts
        count_lines = [
            f"累计计数    {self.tracker.total_count:03d}",
            f"矩形        {counts['rectangle']:03d}",
            f"三角形      {counts['triangle']:03d}",
            f"圆形        {counts['circle']:03d}",
            f"当前目标    {sum(t.missed == 0 for t in self.tracker.tracks.values()):03d}",
        ]
        for index, text in enumerate(count_lines):
            self.text(text, (width - 266, 20 + index * 25), 18, (235, 238, 240), index == 0)

        button_height, gap = 38, 8
        logo_width = 0 if self.logo is None else self.logo.shape[1]
        available = width - (18 + logo_width) - 34
        button_width = min(
            112, max(64, (available - gap * (len(MODES) - 1)) // len(MODES))
        )
        total_width = len(MODES) * button_width + (len(MODES) - 1) * gap
        start_x = width - total_width - 16
        y1, y2 = height - button_height - 14, height - 14
        self.buttons = []
        for index, name in enumerate(MODE_LABELS):
            x1 = start_x + index * (button_width + gap)
            x2 = x1 + button_width
            self.buttons.append((x1, y1, x2, y2))
            active = index == self.mode_index
            fill = (64, 132, 210) if active else (38, 43, 47)
            cv2.rectangle(frame, (x1, y1), (x2, y2), fill, -1)
            cv2.rectangle(frame, (x1, y1), (x2, y2), (190, 195, 200), 1)
            text_width, text_height = self.text_renderer.measure(name, 17, active)
            tx = x1 + (button_width - text_width) // 2
            ty = y1 + (button_height - text_height) // 2 - 2
            self.text(name, (tx, ty), 17, (255, 255, 255), active)

        self.draw_logo(frame)

    def process_frame(self, frame, frame_index, frame_total, fps_value):
        self.text_items = []
        if self.lighting.enabled:
            frame = self.lighting.apply(frame)
        # Scale blob limits with camera resolution. The original 190x170
        # defaults were calibrated for 1080-wide footage and split one large
        # triangle into two pieces on the 2160-wide video.
        resolution_scale = max(1.0, frame.shape[1] / 1080.0)
        self.detector.max_single_width = max(190, int(round(190 * resolution_scale)))
        self.detector.max_single_height = max(170, int(round(170 * resolution_scale)))
        self.detector.min_area = max(self.detector.min_area, int(round(500 * resolution_scale * resolution_scale)))
        if self.roi and frame_index >= self.next_geometry_check_frame:
            self.update_geometry(frame)
            self.geometry_check_interval_frames = max(1, int(round(max(1.0, fps_value) * 5.0)))
            self.next_geometry_check_frame = frame_index + self.geometry_check_interval_frames
        gray = to_gray(frame)
        self.calibrate_binary_threshold(gray)
        motion_roi = self.roi if self.roi else (BELT_ROI[0], 0, BELT_ROI[2], frame.shape[0])
        self.motion_mask, _ = frame_difference(
            gray,
            self.previous_gray,
            threshold=self.motion_threshold,
            roi=motion_roi,
        )
        self.motion_mask = cv2.morphologyEx(
            self.motion_mask, cv2.MORPH_OPEN, np.ones((3, 3), np.uint8)
        )
        self.previous_gray = gray
        if self.roi:
            x1, y1, x2, y2 = self.roi
            x1, x2 = max(0, x1), min(frame.shape[1], x2)
            y1, y2 = max(0, y1), min(frame.shape[0], y2)
            roi_frame = frame[y1:y2, x1:x2]
            mask, detections = self.detector.detect(roi_frame)
            for detection in detections:
                detection.x += x1
                detection.y += y1
                detection.cx += x1
                detection.cy += y1
            # Keep the visualization full-frame even though detection is ROI-local.
            roi_mask = mask
            mask = np.zeros(gray.shape, dtype=np.uint8)
            mask[y1:y2, x1:x2] = roi_mask
        else:
            mask, detections = self.detector.detect(frame)
        if self.detection_source == "binary":
            binary, _ = binarize(
                gray,
                threshold=self.binary_threshold,
                otsu=self.binary_otsu and not self.adaptive_binary,
                invert=self.binary_invert,
                roi=self.roi if self.roi else (BINARY_ROI[0], 0, BINARY_ROI[2], frame.shape[0]),
            )
            if self.roi:
                x1, y1, x2, y2 = self.roi
                mask, detections = self.detector.detect_binary(binary[y1:y2, x1:x2])
                for detection in detections:
                    detection.x += x1
                    detection.y += y1
                    detection.cx += x1
                    detection.cy += y1
                roi_mask = mask
                mask = np.zeros(gray.shape, dtype=np.uint8)
                mask[y1:y2, x1:x2] = roi_mask
            else:
                mask, detections = self.detector.detect_binary(binary)
        tracks, events = self.tracker.update(detections)
        self.frame_count += 1
        if detections:
            self.detection_frames += 1
        self.all_events.update(events)
        display = self.base_mode(frame, mask)
        # Guides and object annotations belong to inspection mode. Keeping
        # them off the raw difference view makes the changing pixels readable.
        if self.mode != "MOTION":
            self.draw_guides(display)
        if self.mode == "DETECT":
            self.draw_detection(display, tracks)
        self.draw_ui(display, events, fps_value, frame_index, frame_total)
        self.text_renderer.draw_many(display, self.text_items)
        return display

    def summary(self):
        return {
            "frames": self.frame_count,
            "frames_with_detections": self.detection_frames,
            "total_count": self.tracker.total_count,
            "shape_counts": self.tracker.shape_counts,
            "color_counts": self.tracker.color_counts,
            "events": sorted(self.all_events),
        }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--source", default=str(DEFAULT_VIDEO))
    parser.add_argument("--select-source", action="store_true", help="弹出文件选择框")
    parser.add_argument("--headless", action="store_true")
    parser.add_argument("--auto-cycle", action="store_true")
    parser.add_argument("--loop", action="store_true")
    parser.add_argument("--output")
    parser.add_argument("--summary")
    parser.add_argument("--validate", action="store_true")
    parser.add_argument("--min-area", type=int, default=500)
    parser.add_argument("--roi", type=int, nargs=4, metavar=("X1", "Y1", "X2", "Y2"))
    parser.add_argument(
        "--count-line-y",
        type=int,
        default=None,
        help="counting line Y; omitted means 80%% down from the calibrated belt ROI",
    )
    parser.add_argument("--edge-margin", type=int, default=None)
    parser.add_argument(
        "--color-space",
        choices=COLOR_SPACES,
        default="hsv",
        help="colour criterion used for segmentation",
    )
    parser.add_argument(
        "--binary-threshold",
        type=int,
        default=50,
        help="fixed grayscale threshold; 50 is the initial black-belt calibration",
    )
    parser.add_argument("--binary-otsu", action="store_true")
    parser.add_argument(
        "--adaptive-binary",
        action="store_true",
        help="启动时在传送带 ROI 统计直方图并锁定整数阈值",
    )
    parser.add_argument(
        "--binary-polarity",
        choices=("bright", "dark"),
        default="bright",
        help="bright cards on a black belt, or dark objects on a light background",
    )
    parser.add_argument("--edge-threshold", type=int, default=120)
    parser.add_argument("--motion-threshold", type=int, default=20)
    parser.add_argument(
        "--detection-source",
        choices=("color", "binary"),
        default="color",
        help="detection input: colour mask or true grayscale binary mask",
    )
    parser.add_argument(
        "--auto-light",
        action="store_true",
        help="enable auto exposure, grey-world white balance and CLAHE",
    )
    parser.add_argument("--auto-exposure", action="store_true")
    parser.add_argument("--white-balance", action="store_true")
    parser.add_argument("--clahe", action="store_true")
    parser.add_argument("--ae-target", type=float, default=140.0)
    parser.add_argument(
        "--logo-transparent",
        action="store_true",
        help="key out the logo's white background instead of drawing its plate",
    )
    parser.add_argument(
        "--max-single-width",
        type=int,
        default=190,
        help="widest a single workpiece may be; wider blobs are split (0 = never)",
    )
    parser.add_argument(
        "--max-single-height",
        type=int,
        default=170,
        help="tallest a single workpiece may be; taller blobs are split (0 = never)",
    )
    args = parser.parse_args()

    if args.select_source:
        selected = choose_source()
        if not selected:
            raise SystemExit("未选择输入文件")
        args.source = selected
    source = parse_source(args.source)
    source_is_image = isinstance(source, str) and Path(source).suffix.lower() in {
        ".jpg", ".jpeg", ".png", ".bmp", ".tif", ".tiff", ".webp"
    }
    capture = cv2.VideoCapture(source)
    if not capture.isOpened():
        raise SystemExit(f"cannot open source: {args.source}")
    fps = capture.get(cv2.CAP_PROP_FPS) or 20.0
    frame_total = int(capture.get(cv2.CAP_PROP_FRAME_COUNT))
    width = int(capture.get(cv2.CAP_PROP_FRAME_WIDTH))
    height = int(capture.get(cv2.CAP_PROP_FRAME_HEIGHT))
    auto_line = None
    if not args.roi:
        probe = None
        if not isinstance(source, int):
            probe_ok, probe = capture.read()
            capture.set(cv2.CAP_PROP_POS_FRAMES, 0)
        args.roi, auto_line = auto_inspection_geometry(width, height, probe)
        print(f"自动传送带 ROI={args.roi}")
    if args.count_line_y is None:
        if auto_line is not None:
            args.count_line_y = auto_line
        else:
            args.count_line_y = int(round(args.roi[1] + 0.80 * (args.roi[3] - args.roi[1])))
        print(f"计数线采用传送带下方 1/5 位置：Y={args.count_line_y}")
    lighting = LightingCorrection(
        auto_exposure=args.auto_exposure or args.auto_light,
        white_balance=args.white_balance or args.auto_light,
        contrast=args.clahe or args.auto_light,
        target_luma=args.ae_target,
    )
    app = DemoApp(
        source,
        min_area=args.min_area,
        transparent_logo=args.logo_transparent,
        max_single_width=args.max_single_width,
        max_single_height=args.max_single_height,
        color_space=args.color_space,
        binary_threshold=args.binary_threshold,
        binary_otsu=args.binary_otsu,
        adaptive_binary=args.adaptive_binary,
        binary_invert=args.binary_polarity == "dark",
        edge_threshold=args.edge_threshold,
        motion_threshold=args.motion_threshold,
        detection_source=args.detection_source,
        lighting=lighting,
        roi=args.roi,
        count_line_y=args.count_line_y,
        edge_margin=args.edge_margin,
    )

    output = None
    if args.output:
        Path(args.output).parent.mkdir(parents=True, exist_ok=True)
        output = cv2.VideoWriter(args.output, cv2.VideoWriter_fourcc(*"mp4v"), fps, (width, height))
    if not args.headless:
        cv2.namedWindow(WINDOW_NAME, cv2.WINDOW_NORMAL)
        display_scale = min(1.0, 1100.0 / max(1, width), 800.0 / max(1, height))
        cv2.resizeWindow(
            WINDOW_NAME,
            max(320, int(round(width * display_scale))),
            max(240, int(round(height * display_scale))),
        )
        cv2.setMouseCallback(WINDOW_NAME, app.on_mouse)

    frame_index = 0
    last_time = time.perf_counter()
    measured_fps = fps
    while True:
        if not app.paused:
            ok, frame = capture.read()
            if not ok:
                if source_is_image:
                    app.paused = True
                    continue
                if args.loop and not isinstance(source, int) and not source_is_image:
                    capture.set(cv2.CAP_PROP_POS_FRAMES, 0)
                    app.reset()
                    frame_index = 0
                    continue
                break
            now = time.perf_counter()
            elapsed = now - last_time
            if elapsed > 0:
                measured_fps = 0.9 * measured_fps + 0.1 / elapsed
            last_time = now
            if args.auto_cycle:
                app.mode_index = (frame_index // max(1, int(fps * 4))) % len(MODES)
            display_fps = fps if args.headless else measured_fps
            display = app.process_frame(frame, frame_index, frame_total, display_fps)
            if output is not None:
                output.write(display)
            frame_index += 1

        if args.headless:
            continue
        cv2.imshow(WINDOW_NAME, display)
        key = cv2.waitKey(max(1, int(1000 / fps))) & 0xFF
        if key in (ord("q"), 27):
            break
        if ord("1") <= key <= ord(str(len(MODES))):
            app.mode_index = key - ord("1")
        elif key == ord(" "):
            app.paused = not app.paused
        elif key in (ord("r"), ord("R")):
            app.reset()

    capture.release()
    if output is not None:
        output.release()
    if not args.headless:
        cv2.destroyAllWindows()

    summary = app.summary()
    if args.summary:
        Path(args.summary).parent.mkdir(parents=True, exist_ok=True)
        with open(args.summary, "w", encoding="utf-8") as result:
            json.dump(summary, result, ensure_ascii=False, indent=2)
    print(json.dumps(summary, ensure_ascii=False, indent=2))

    if args.validate:
        required = {
            "OUT_LEFT", "OUT_RIGHT", "TOO_CLOSE", "TILTED_RECTANGLE",
            "TILTED_TRIANGLE", "JAM", "MERGED",
        }
        expected_shapes = {"rectangle": 8, "triangle": 4, "circle": 3}
        passed = (
            required.issubset(app.all_events)
            and app.tracker.total_count == 15
            and app.tracker.shape_counts == expected_shapes
        )
        raise SystemExit(0 if passed else 1)


if __name__ == "__main__":
    main()
