import argparse
import csv
from pathlib import Path

import cv2

from vision_reference import VisionReference


def main():
    parser = argparse.ArgumentParser(description="Detect colored shapes in a video")
    parser.add_argument("--input", required=True)
    parser.add_argument("--output", required=True)
    parser.add_argument("--csv", required=True)
    parser.add_argument("--min-area", type=int, default=100)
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
        "area", "cx", "cy",
    ]
    model = VisionReference(min_area=args.min_area)
    frame_index = 0
    with open(args.csv, "w", newline="", encoding="utf-8-sig") as output:
        table = csv.DictWriter(output, fieldnames=fields)
        table.writeheader()
        while True:
            ok, frame = capture.read()
            if not ok:
                break
            overlay, _, detections = model.process(frame)
            video.write(overlay)
            for object_index, detection in enumerate(detections):
                table.writerow({
                    "frame": frame_index,
                    "object": object_index,
                    **detection.to_dict(),
                })
            frame_index += 1

    capture.release()
    video.release()
    print(f"processed {frame_index} frames")


if __name__ == "__main__":
    main()
