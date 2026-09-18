import argparse
from collections import Counter
import csv
import json
from pathlib import Path

import cv2

from vision_reference import COLOR_SPACES, VisionReference


def main():
    parser = argparse.ArgumentParser(description="Detect colored shapes in a video")
    parser.add_argument("--input", required=True)
    parser.add_argument("--output", required=True)
    parser.add_argument("--csv", required=True)
    parser.add_argument("--summary")
    parser.add_argument("--min-area", type=int, default=100)
    parser.add_argument("--min-size", type=int, default=20)
    parser.add_argument("--color-space", choices=COLOR_SPACES, default="hsv")
    parser.add_argument(
        "--roi",
        type=int,
        nargs=4,
        metavar=("X1", "Y1", "X2", "Y2"),
        help="detect only within this half-open rectangle; annotations remain full-frame",
    )
    args = parser.parse_args()

    capture = cv2.VideoCapture(args.input)
    if not capture.isOpened():
        raise SystemExit(f"cannot open video: {args.input}")
    width = int(capture.get(cv2.CAP_PROP_FRAME_WIDTH))
    height = int(capture.get(cv2.CAP_PROP_FRAME_HEIGHT))
    fps = capture.get(cv2.CAP_PROP_FPS) or 30.0

    Path(args.output).parent.mkdir(parents=True, exist_ok=True)
    Path(args.csv).parent.mkdir(parents=True, exist_ok=True)
    video = cv2.VideoWriter(
        args.output, cv2.VideoWriter_fourcc(*"mp4v"), fps, (width, height)
    )
    if not video.isOpened():
        raise SystemExit(f"cannot create video: {args.output}")

    fields = [
        "frame", "object", "color", "shape", "x", "y", "w", "h",
        "area", "cx", "cy", "angle", "merged",
    ]
    model = VisionReference(
        min_area=args.min_area,
        min_size=args.min_size,
        color_space=args.color_space,
    )
    frame_index = 0
    detection_frames = 0
    object_counts = Counter()
    shape_counts = Counter()
    color_counts = Counter()
    with open(args.csv, "w", newline="", encoding="utf-8-sig") as output:
        table = csv.DictWriter(output, fieldnames=fields)
        table.writeheader()
        while True:
            ok, frame = capture.read()
            if not ok:
                break
            if args.roi:
                x1, y1, x2, y2 = args.roi
                x1, x2 = max(0, x1), min(width, x2)
                y1, y2 = max(0, y1), min(height, y2)
                if x2 <= x1 or y2 <= y1:
                    raise SystemExit("ROI must overlap the input frame")
                roi_overlay, _, detections = model.process(frame[y1:y2, x1:x2])
                overlay = frame.copy()
                overlay[y1:y2, x1:x2] = roi_overlay
                cv2.rectangle(overlay, (x1, y1), (x2 - 1, y2 - 1), (0, 255, 255), 2)
                for detection in detections:
                    detection.x += x1
                    detection.y += y1
                    detection.cx += x1
                    detection.cy += y1
            else:
                overlay, _, detections = model.process(frame)
            video.write(overlay)
            if detections:
                detection_frames += 1
            for object_index, detection in enumerate(detections):
                object_counts[f"{detection.color}_{detection.shape}"] += 1
                shape_counts[detection.shape] += 1
                color_counts[detection.color] += 1
                table.writerow({
                    "frame": frame_index,
                    "object": object_index,
                    **detection.to_dict(),
                })
            frame_index += 1

    capture.release()
    video.release()
    summary = {
        "input": str(Path(args.input).resolve()),
        "output": str(Path(args.output).resolve()),
        "frames": frame_index,
        "resolution": [width, height],
        "fps": fps,
        "duration_s": frame_index / fps,
        "color_space": args.color_space,
        "min_area": args.min_area,
        "min_size": args.min_size,
        "roi": args.roi,
        "frames_with_detections": detection_frames,
        "detection_frame_ratio": detection_frames / frame_index if frame_index else 0.0,
        "detection_instances": sum(object_counts.values()),
        "object_instances": dict(sorted(object_counts.items())),
        "shape_instances": dict(sorted(shape_counts.items())),
        "color_instances": dict(sorted(color_counts.items())),
    }
    if args.summary:
        Path(args.summary).parent.mkdir(parents=True, exist_ok=True)
        with open(args.summary, "w", encoding="utf-8") as output:
            json.dump(summary, output, ensure_ascii=False, indent=2)
    print(json.dumps(summary, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
