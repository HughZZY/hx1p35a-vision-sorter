import argparse
import json
from pathlib import Path

import cv2

from vision_reference import COLOR_SPACES, VisionReference


ROOT = Path(__file__).resolve().parents[1]
DATA_DIR = ROOT / "Data" / "Synthetic"
RESULT_DIR = ROOT / "Results" / "Synthetic"


def close_enough(actual, expected, tolerance=2):
    return all(abs(a - e) <= tolerance for a, e in zip(actual, expected))


def check_detection(detection, expected):
    checks = {
        "color": detection.color == expected["color"],
        "shape": detection.shape == expected["shape"],
        "bbox": close_enough(
            [detection.x, detection.y, detection.w, detection.h], expected["bbox"]
        ),
        "centroid": close_enough([detection.cx, detection.cy], expected["centroid"]),
    }
    return checks


def main():
    parser = argparse.ArgumentParser(description="Validate the reference model")
    parser.add_argument("--color-space", choices=COLOR_SPACES, default="hsv")
    args = parser.parse_args()

    RESULT_DIR.mkdir(parents=True, exist_ok=True)
    with open(DATA_DIR / "ground_truth.json", encoding="utf-8") as source:
        manifest = json.load(source)
    model = VisionReference(min_area=500, color_space=args.color_space)
    cases = []

    for expected in manifest["objects"]:
        frame = cv2.imread(str(DATA_DIR / expected["file"]))
        overlay, _, detections = model.process(frame)
        detection = detections[0] if len(detections) == 1 else None
        checks = check_detection(detection, expected) if detection else {
            "color": False, "shape": False, "bbox": False, "centroid": False
        }
        cases.append({"case": expected["file"], "count": len(detections),
                      "checks": checks, "passed": len(detections) == 1 and all(checks.values())})
        cv2.imwrite(str(RESULT_DIR / expected["file"]), overlay)

    combined = cv2.imread(str(DATA_DIR / "all_colors_shapes.png"))
    overlay, _, detections = model.process(combined)
    combined_checks = []
    for expected in manifest["objects"]:
        match = next((d for d in detections if d.color == expected["color"] and d.shape == expected["shape"]), None)
        checks = check_detection(match, expected) if match else {
            "color": False, "shape": False, "bbox": False, "centroid": False
        }
        combined_checks.append({"object": f'{expected["color"]}_{expected["shape"]}',
                                "checks": checks, "passed": match is not None and all(checks.values())})
    cv2.imwrite(str(RESULT_DIR / "all_colors_shapes_annotated.png"), overlay)

    report = {
        "tolerance_pixels": 2,
        "color_space": args.color_space,
        "single_object_cases": cases,
        "combined_object_count": len(detections),
        "combined_checks": combined_checks,
    }
    expected_count = len(manifest["objects"])
    report["passed"] = (
        all(case["passed"] for case in cases)
        and len(detections) == expected_count
        and all(item["passed"] for item in combined_checks)
    )
    with open(RESULT_DIR / "validation_report.json", "w", encoding="utf-8") as output:
        json.dump(report, output, ensure_ascii=False, indent=2)
    print(json.dumps(report, ensure_ascii=False, indent=2))
    raise SystemExit(0 if report["passed"] else 1)


if __name__ == "__main__":
    main()
