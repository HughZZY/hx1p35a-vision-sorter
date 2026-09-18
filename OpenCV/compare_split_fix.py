r"""Render before/after frames for the touching-blob splitter fix.

The left panel uses the historical valley test (window min vs window max),
the right panel uses the current neck test. Both panels come from the same
frame, so the difference is only the split decision.

Usage:
    python OpenCV\compare_split_fix.py --source Data\videos\Real_two.mp4 \
        --roi 658 192 1477 3648 --min-area 1800 --frames 183 185 190 \
        --outdir Results\RealVideo\split_fix
"""

import argparse
import sys
from pathlib import Path

import cv2
import numpy as np


HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
sys.path.insert(0, str(HERE))

from vision_reference import DRAW_COLORS, VisionReference  # noqa: E402


def old_projection_bounds(region, parts, axis):
    """Previous implementation, kept only to show the regression."""
    profile = region.sum(axis=axis) / 255.0
    length = int(profile.shape[0])
    span = length / float(parts)
    bounds = [0]
    for index in range(1, parts):
        guess = int(round(index * span))
        low = max(bounds[-1] + 1, guess - int(span * 0.25))
        high = min(length - 1, guess + int(span * 0.25))
        if high - low < 1:
            cut = guess
        else:
            window = profile[low:high + 1]
            peak = int(window.max())
            valley = int(window.min())
            if peak <= 0 or valley * 100 > peak * 68:
                return None
            cut = low + int(np.argmin(window))
        bounds.append(min(max(cut, bounds[-1] + 1), length - 1))
    bounds.append(length)
    return [(bounds[index], bounds[index + 1]) for index in range(parts)]


def old_split_touching(self, mask, x, y, w, h):
    if not self.max_single_width and not self.max_single_height:
        return None
    if self.max_single_width and w > self.max_single_width and w <= 2 * self.max_single_width:
        split_axis, parts = 0, 2
    elif self.max_single_height and h > self.max_single_height and h <= 2 * self.max_single_height:
        split_axis, parts = 1, 2
    else:
        return None
    region = mask[y:y + h, x:x + w]
    bounds = old_projection_bounds(region, parts, axis=split_axis)
    if bounds is None:
        return None
    if split_axis == 0:
        return [
            (x + start, y, np.ascontiguousarray(region[:, start:stop]))
            for start, stop in bounds
        ]
    return [
        (x, y + start, np.ascontiguousarray(region[start:stop, :]))
        for start, stop in bounds
    ]


def draw(frame, roi, detections, title):
    out = frame.copy()
    x1, y1, x2, y2 = roi
    cv2.rectangle(out, (x1, y1), (x2 - 1, y2 - 1), (0, 255, 255), 3)
    for detection in detections:
        color = DRAW_COLORS[detection.color]
        start = (x1 + detection.x, y1 + detection.y)
        end = (x1 + detection.x + detection.w - 1, y1 + detection.y + detection.h - 1)
        cv2.rectangle(out, start, end, color, 4)
        cv2.circle(out, (x1 + detection.cx, y1 + detection.cy), 6, (0, 0, 0), -1)
        label = f"{detection.color} {detection.shape}"
        if detection.merged:
            label += " MERGED"
        position = (start[0], max(30, start[1] - 12))
        cv2.putText(out, label, position, cv2.FONT_HERSHEY_SIMPLEX, 1.1, (0, 0, 0), 6, cv2.LINE_AA)
        cv2.putText(out, label, position, cv2.FONT_HERSHEY_SIMPLEX, 1.1, color, 2, cv2.LINE_AA)
    cv2.putText(out, title, (30, 70), cv2.FONT_HERSHEY_SIMPLEX, 1.8, (0, 0, 0), 10, cv2.LINE_AA)
    cv2.putText(out, title, (30, 70), cv2.FONT_HERSHEY_SIMPLEX, 1.8, (255, 255, 255), 3, cv2.LINE_AA)
    return out


def describe(detections):
    return ", ".join(
        f"{item.color}/{item.shape} {item.w}x{item.h}{'*merged' if item.merged else ''}"
        for item in detections
    )


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--source", required=True)
    parser.add_argument("--roi", type=int, nargs=4, metavar=("X1", "Y1", "X2", "Y2"))
    parser.add_argument("--frames", type=int, nargs="+", required=True)
    parser.add_argument("--outdir", default=str(ROOT / "Results" / "RealVideo" / "split_fix"))
    parser.add_argument("--min-area", type=int, default=500)
    parser.add_argument("--color-space", default="rgb")
    parser.add_argument("--width", type=int, default=1400, help="output image width")
    args = parser.parse_args()

    capture = cv2.VideoCapture(args.source)
    if not capture.isOpened():
        raise SystemExit(f"cannot open {args.source}")
    width = int(capture.get(cv2.CAP_PROP_FRAME_WIDTH))
    height = int(capture.get(cv2.CAP_PROP_FRAME_HEIGHT))
    if args.roi:
        roi = tuple(args.roi)
    else:
        from run_demo import auto_inspection_geometry

        ok, probe = capture.read()
        capture.set(cv2.CAP_PROP_POS_FRAMES, 0)
        if not ok:
            raise SystemExit("cannot read the first frame")
        roi, _ = auto_inspection_geometry(width, height, probe)
    print(f"{args.source}: {width}x{height} ROI={roi}")

    scale = max(1.0, width / 1080.0)
    settings = dict(
        min_area=max(args.min_area, int(round(args.min_area * scale * scale))),
        max_single_width=max(190, int(round(190 * scale))),
        max_single_height=max(170, int(round(170 * scale))),
        color_space=args.color_space,
    )
    new_split = VisionReference.__dict__["_split_touching"]
    new_valley = VisionReference.__dict__["_projection_bounds"]
    outdir = Path(args.outdir)
    outdir.mkdir(parents=True, exist_ok=True)
    x1, y1, x2, y2 = roi
    for index in args.frames:
        capture.set(cv2.CAP_PROP_POS_FRAMES, index)
        ok, frame = capture.read()
        if not ok:
            print(f"frame {index}: cannot read")
            continue
        crop = frame[y1:y2, x1:x2]
        VisionReference._split_touching = old_split_touching
        VisionReference._projection_bounds = staticmethod(old_projection_bounds)
        _, detections_old = VisionReference(**settings).detect(crop)
        VisionReference._split_touching = new_split
        VisionReference._projection_bounds = new_valley
        _, detections_new = VisionReference(**settings).detect(crop)

        combined = np.hstack([
            draw(frame, roi, detections_old, f"BEFORE  frame {index}"),
            draw(frame, roi, detections_new, f"AFTER  frame {index}"),
        ])
        if args.width and combined.shape[1] > args.width:
            ratio = args.width / combined.shape[1]
            combined = cv2.resize(combined, None, fx=ratio, fy=ratio, interpolation=cv2.INTER_AREA)
        target = outdir / f"frame_{index:04d}_before_after.png"
        cv2.imwrite(str(target), combined)
        print(f"frame {index}:")
        print(f"   before ({len(detections_old)}): {describe(detections_old)}")
        print(f"   after  ({len(detections_new)}): {describe(detections_new)}")
        print(f"   saved  {target}")
    capture.release()


if __name__ == "__main__":
    main()
