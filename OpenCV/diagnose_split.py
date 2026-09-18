r"""Offline diagnostic: find frames where one physical card yields two blobs.

This mirrors run_demo.py's detection path (auto belt ROI, resolution-scaled
blob limits, colour segmentation) but writes a per-detection CSV instead of a
video so the split behaviour can be inspected quickly.

Usage:
    python OpenCV\diagnose_split.py --source Data\videos\Real_two.mp4 \
        --csv Results\RealVideo\diag\detections.csv --stride 1
"""

import argparse
import csv
import json
import sys
from pathlib import Path

import cv2


HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
sys.path.insert(0, str(HERE))

from run_demo import auto_inspection_geometry  # noqa: E402
from vision_reference import VisionReference  # noqa: E402


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--source", default=str(ROOT / "Data" / "videos" / "Real_two.mp4"))
    parser.add_argument("--csv", default=str(ROOT / "Results" / "RealVideo" / "diag" / "detections.csv"))
    parser.add_argument("--roi", type=int, nargs=4, metavar=("X1", "Y1", "X2", "Y2"))
    parser.add_argument("--color-space", default="rgb")
    parser.add_argument("--min-area", type=int, default=500)
    parser.add_argument("--min-size", type=int, default=20)
    parser.add_argument("--stride", type=int, default=1)
    parser.add_argument("--limit", type=int, default=0, help="stop after N processed frames (0 = all)")
    parser.add_argument(
        "--legacy-split",
        action="store_true",
        help="use the pre-2026-09-18 valley test, for before/after comparison",
    )
    args = parser.parse_args()

    if args.legacy_split:
        from compare_split_fix import old_projection_bounds, old_split_touching

        VisionReference._split_touching = old_split_touching
        VisionReference._projection_bounds = staticmethod(old_projection_bounds)
        print("using the legacy (pre-fix) splitter")

    capture = cv2.VideoCapture(args.source)
    if not capture.isOpened():
        raise SystemExit(f"cannot open {args.source}")
    fps = capture.get(cv2.CAP_PROP_FPS) or 20.0
    total = int(capture.get(cv2.CAP_PROP_FRAME_COUNT))
    width = int(capture.get(cv2.CAP_PROP_FRAME_WIDTH))
    height = int(capture.get(cv2.CAP_PROP_FRAME_HEIGHT))

    if args.roi:
        roi = tuple(args.roi)
        count_line = int(round(roi[1] + 0.80 * (roi[3] - roi[1])))
    else:
        ok, probe = capture.read()
        capture.set(cv2.CAP_PROP_POS_FRAMES, 0)
        if not ok:
            raise SystemExit("cannot read first frame")
        roi, count_line = auto_inspection_geometry(width, height, probe)

    scale = max(1.0, width / 1080.0)
    detector = VisionReference(
        min_area=max(args.min_area, int(round(args.min_area * scale * scale))),
        max_single_width=max(190, int(round(190 * scale))),
        max_single_height=max(170, int(round(170 * scale))),
        color_space=args.color_space,
        min_size=args.min_size,
    )
    print(f"{args.source}: {width}x{height} {fps:.3f}fps {total} frames")
    print(f"ROI={roi} count_line={count_line}")
    print(
        f"limits: min_area={detector.min_area} "
        f"max_single={detector.max_single_width}x{detector.max_single_height}"
    )

    out_path = Path(args.csv)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    fields = [
        "frame", "idx", "color", "shape", "x", "y", "w", "h",
        "area", "cx", "cy", "angle", "merged",
    ]
    frames_with_detections = 0
    processed = 0
    index = 0
    with open(out_path, "w", newline="", encoding="utf-8") as handle:
        writer = csv.DictWriter(handle, fieldnames=fields)
        writer.writeheader()
        while True:
            ok, frame = capture.read()
            if not ok:
                break
            if index % max(1, args.stride):
                index += 1
                continue
            x1, y1, x2, y2 = roi
            x1, x2 = max(0, x1), min(width, x2)
            y1, y2 = max(0, y1), min(height, y2)
            _, detections = detector.detect(frame[y1:y2, x1:x2])
            if detections:
                frames_with_detections += 1
            for order, detection in enumerate(detections):
                row = detection.to_dict()
                row.update(
                    frame=index,
                    idx=order,
                    x=detection.x + x1,
                    y=detection.y + y1,
                    cx=detection.cx + x1,
                    cy=detection.cy + y1,
                )
                writer.writerow({key: row[key] for key in fields})
            processed += 1
            index += 1
            if processed % 100 == 0:
                print(f"  ... {index}/{total}", flush=True)
            if args.limit and processed >= args.limit:
                break
    capture.release()

    summary = {
        "source": args.source,
        "width": width,
        "height": height,
        "fps": fps,
        "frames": total,
        "processed": processed,
        "frames_with_detections": frames_with_detections,
        "roi": list(roi),
        "count_line_y": count_line,
        "min_area": detector.min_area,
        "max_single_width": detector.max_single_width,
        "max_single_height": detector.max_single_height,
    }
    summary_path = out_path.with_name("summary.json")
    summary_path.write_text(json.dumps(summary, ensure_ascii=False, indent=2), encoding="utf-8")
    print(json.dumps(summary, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
