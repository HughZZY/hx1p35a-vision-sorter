import argparse
import json
from pathlib import Path

import cv2

from vision_reference import VisionReference


def main():
    parser = argparse.ArgumentParser(description="Detect colored shapes in an image")
    parser.add_argument("--input", required=True)
    parser.add_argument("--output", required=True)
    parser.add_argument("--json")
    parser.add_argument("--mask")
    parser.add_argument("--min-area", type=int, default=100)
    args = parser.parse_args()

    frame = cv2.imread(args.input)
    if frame is None:
        raise SystemExit(f"cannot read image: {args.input}")
    model = VisionReference(min_area=args.min_area)
    overlay, mask, detections = model.process(frame)

    Path(args.output).parent.mkdir(parents=True, exist_ok=True)
    if not cv2.imwrite(args.output, overlay):
        raise SystemExit(f"cannot write image: {args.output}")
    if args.mask:
        Path(args.mask).parent.mkdir(parents=True, exist_ok=True)
        cv2.imwrite(args.mask, mask)

    result = {
        "input": str(Path(args.input).resolve()),
        "count": len(detections),
        "detections": [item.to_dict() for item in detections],
    }
    if args.json:
        Path(args.json).parent.mkdir(parents=True, exist_ok=True)
        with open(args.json, "w", encoding="utf-8") as output:
            json.dump(result, output, ensure_ascii=False, indent=2)
    print(json.dumps(result, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
