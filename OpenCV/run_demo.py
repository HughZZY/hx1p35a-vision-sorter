"""Interactive PC vision demo for video files and live cameras."""

import argparse
import json
import time
from pathlib import Path

import cv2
import numpy as np

from tracking import InspectionTracker
from ui_text import ChineseTextRenderer
from vision_reference import DRAW_COLORS, VisionReference


ROOT = Path(__file__).resolve().parents[1]
DEFAULT_VIDEO = ROOT / "Data" / "Demo" / "conveyor_demo_raw.mp4"
MODES = ["ORIGINAL", "GRAY", "BINARY", "EDGE", "DETECT"]
MODE_LABELS = ["原图", "灰度", "二值", "边缘", "检测"]
MODE_DESCRIPTIONS = [
    "原始彩色视频",
    "仅保留亮度，颜色信息已移除",
    "白色表示目标，黑色表示背景",
    "白线表示传送带内的轮廓边缘",
    "显示分类、跟踪与异常判断",
]
COLOR_LABELS = {"red": "红色", "green": "绿色", "blue": "蓝色"}
SHAPE_LABELS = {"rectangle": "矩形", "triangle": "三角形", "circle": "圆形"}
EVENT_LABELS = {
    "OUT_LEFT": "左侧越界",
    "OUT_RIGHT": "右侧越界",
    "TOO_CLOSE": "工件距离过近",
    "TILTED": "工件倾斜",
    "TILTED_RECTANGLE": "矩形倾斜",
    "TILTED_TRIANGLE": "三角形倾斜",
    "JAM": "工件堵塞",
}
WINDOW_NAME = "PC Vision Inspection"


def parse_source(value):
    return int(value) if value.isdigit() else value


def panel(frame, x1, y1, x2, y2, opacity=0.72):
    x1, y1 = max(0, x1), max(0, y1)
    x2, y2 = min(frame.shape[1], x2), min(frame.shape[0], y2)
    overlay = frame[y1:y2, x1:x2].copy()
    overlay[:] = (20, 24, 27)
    cv2.addWeighted(overlay, opacity, frame[y1:y2, x1:x2], 1 - opacity, 0, frame[y1:y2, x1:x2])


class DemoApp:
    def __init__(self, source, min_area=500):
        self.source = source
        self.detector = VisionReference(min_area=min_area)
        self.tracker = InspectionTracker()
        self.text_renderer = ChineseTextRenderer()
        self.text_items = []
        self.mode_index = 4
        self.paused = False
        self.buttons = []
        self.all_events = set()
        self.frame_count = 0
        self.detection_frames = 0

    @property
    def mode(self):
        return MODES[self.mode_index]

    def reset(self):
        self.tracker.reset()
        self.all_events.clear()
        self.frame_count = 0
        self.detection_frames = 0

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

    @staticmethod
    def base_mode(frame, mask, mode):
        if mode == "GRAY":
            gray = cv2.cvtColor(frame, cv2.COLOR_BGR2GRAY)
            return cv2.cvtColor(gray, cv2.COLOR_GRAY2BGR)
        if mode == "BINARY":
            return cv2.cvtColor(mask, cv2.COLOR_GRAY2BGR)
        if mode == "EDGE":
            gray = cv2.cvtColor(frame, cv2.COLOR_BGR2GRAY)
            gray = cv2.GaussianBlur(gray, (3, 3), 0)
            edge = cv2.Canny(gray, 70, 150)
            roi = np.zeros_like(edge)
            roi[:, 230:1050] = 255
            edge = cv2.bitwise_and(edge, roi)
            return cv2.cvtColor(edge, cv2.COLOR_GRAY2BGR)
        return frame.copy()

    def draw_detection(self, frame, tracks, events):
        close_event = "TOO_CLOSE" in events

        for track in tracks:
            d = track.detection
            color = DRAW_COLORS[d.color]
            warnings = []
            if d.cx < self.tracker.safe_left:
                warnings.append("左侧越界")
            elif d.cx > self.tracker.safe_right:
                warnings.append("右侧越界")
            if d.shape in ("rectangle", "triangle") and d.angle > self.tracker.tilt_limit:
                warnings.append("倾斜")
            if track.stationary_frames >= self.tracker.jam_frames:
                warnings.append("堵塞")
            if close_event:
                warnings.append("检查间距")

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

    @staticmethod
    def draw_guides(frame):
        height = frame.shape[0]
        cv2.line(frame, (315, 0), (315, height - 1), (0, 165, 255), 2)
        cv2.line(frame, (965, 0), (965, height - 1), (0, 165, 255), 2)
        cv2.line(frame, (640, 0), (640, height - 1), (255, 255, 0), 1)
        cv2.line(frame, (220, 555), (1060, 555), (0, 255, 255), 2)

    def draw_ui(self, frame, events, fps, frame_index, frame_total):
        height, width = frame.shape[:2]
        panel(frame, 12, 12, 585, 176)
        status = "正常" if not events else self.event_text(events)
        status_color = (90, 230, 120) if not events else (80, 80, 255)
        lines = [
            (f"功能模式：{MODE_LABELS[self.mode_index]}", (240, 240, 240)),
            (f"显示说明：{MODE_DESCRIPTIONS[self.mode_index]}", (205, 210, 215)),
            (f"帧率：{fps:5.1f}   帧号：{frame_index}/{frame_total or '-'}", (205, 210, 215)),
            ("安全区域：X=315~965   计数线：Y=555", (205, 210, 215)),
            ("过近阈值：145像素   倾斜阈值：12度", (205, 210, 215)),
            (f"当前状态：{status}", status_color),
        ]
        for index, (text, color) in enumerate(lines):
            self.text(text, (26, 19 + index * 25), 17, color, index in (0, 5))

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

        button_width, button_height, gap = 112, 38, 8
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

        self.text("数字键1-5切换功能｜空格暂停｜R清零｜Q退出", (18, height - 38), 15, (245, 245, 245))

    def process_frame(self, frame, frame_index, frame_total, fps_value):
        self.text_items = []
        mask, detections = self.detector.detect(frame)
        tracks, events = self.tracker.update(detections)
        self.frame_count += 1
        if detections:
            self.detection_frames += 1
        self.all_events.update(events)
        display = self.base_mode(frame, mask, self.mode)
        self.draw_guides(display)
        if self.mode == "DETECT":
            self.draw_detection(display, tracks, events)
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
    parser.add_argument("--headless", action="store_true")
    parser.add_argument("--auto-cycle", action="store_true")
    parser.add_argument("--loop", action="store_true")
    parser.add_argument("--output")
    parser.add_argument("--summary")
    parser.add_argument("--validate", action="store_true")
    args = parser.parse_args()

    source = parse_source(args.source)
    capture = cv2.VideoCapture(source)
    if not capture.isOpened():
        raise SystemExit(f"cannot open source: {args.source}")
    fps = capture.get(cv2.CAP_PROP_FPS) or 20.0
    frame_total = int(capture.get(cv2.CAP_PROP_FRAME_COUNT))
    width = int(capture.get(cv2.CAP_PROP_FRAME_WIDTH))
    height = int(capture.get(cv2.CAP_PROP_FRAME_HEIGHT))
    app = DemoApp(source)

    output = None
    if args.output:
        Path(args.output).parent.mkdir(parents=True, exist_ok=True)
        output = cv2.VideoWriter(args.output, cv2.VideoWriter_fourcc(*"mp4v"), fps, (width, height))
    if not args.headless:
        cv2.namedWindow(WINDOW_NAME, cv2.WINDOW_NORMAL)
        cv2.resizeWindow(WINDOW_NAME, width, height)
        cv2.setMouseCallback(WINDOW_NAME, app.on_mouse)

    frame_index = 0
    last_time = time.perf_counter()
    measured_fps = fps
    while True:
        if not app.paused:
            ok, frame = capture.read()
            if not ok:
                if args.loop and not isinstance(source, int):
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
        if ord("1") <= key <= ord("5"):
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
            "TILTED_TRIANGLE", "JAM",
        }
        expected_shapes = {"rectangle": 6, "triangle": 4, "circle": 3}
        passed = (
            required.issubset(app.all_events)
            and app.tracker.total_count == 13
            and app.tracker.shape_counts == expected_shapes
        )
        raise SystemExit(0 if passed else 1)


if __name__ == "__main__":
    main()
