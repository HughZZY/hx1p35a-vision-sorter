"""Evaluate the reference detector against filename-labelled real photos."""

import argparse
from collections import Counter
import json
from pathlib import Path

import cv2

from vision_reference import COLOR_SPACES, VisionReference


ROOT = Path(__file__).resolve().parents[1]
DEFAULT_INPUT = ROOT / "Data" / "images"
DEFAULT_OUTPUT = ROOT / "Results" / "RealImages"
COLOR_NAMES = {"R": "red", "G": "green", "B": "blue"}
SHAPES = ("circle", "rectangle", "triangle")


def expected_objects(path):
    if path.stem.lower() == "all":
        return Counter((color, shape) for color in COLOR_NAMES.values() for shape in SHAPES)
    prefix, shape = path.stem.split("_", 1)
    return Counter([(COLOR_NAMES[prefix.upper()], shape.lower())])


def resize_for_test(frame, max_width):
    if not max_width or frame.shape[1] <= max_width:
        return frame
    scale = max_width / frame.shape[1]
    size = (max_width, round(frame.shape[0] * scale))
    return cv2.resize(frame, size, interpolation=cv2.INTER_AREA)


def counter_json(counter):
    return {f"{color}_{shape}": count for (color, shape), count in sorted(counter.items())}


def evaluate_case(model, image_path, output_dir, max_width):
    frame = cv2.imread(str(image_path))
    if frame is None:
        raise RuntimeError(f"cannot read image: {image_path}")
    frame = resize_for_test(frame, max_width)
    min_area = max(100, round(frame.shape[0] * frame.shape[1] * 0.001))
    model.min_area = min_area
    overlay, mask, detections = model.process(frame)

    expected = expected_objects(image_path)
    actual = Counter((item.color, item.shape) for item in detections)
    matched = expected & actual
    missing = expected - actual
    extra = actual - expected

    output_dir.mkdir(parents=True, exist_ok=True)
    cv2.imwrite(str(output_dir / f"{image_path.stem}_annotated.jpg"), overlay)
    cv2.imwrite(str(output_dir / f"{image_path.stem}_mask.png"), mask)
    return {
        "image": image_path.name,
        "resolution": [frame.shape[1], frame.shape[0]],
        "min_area": min_area,
        "expected": counter_json(expected),
        "actual": counter_json(actual),
        "matched": sum(matched.values()),
        "missing": counter_json(missing),
        "extra": counter_json(extra),
        "passed": expected == actual,
        "detections": [item.to_dict() for item in detections],
    }


def evaluate_mode(images, output_root, color_space, max_width):
    resolution_name = "native" if not max_width else f"width_{max_width}"
    mode_dir = output_root / color_space / resolution_name
    model = VisionReference(color_space=color_space, min_size=10 if max_width else 20)
    cases = [evaluate_case(model, image, mode_dir, max_width) for image in images]
    expected_total = sum(sum(case["expected"].values()) for case in cases)
    matched_total = sum(case["matched"] for case in cases)
    passed_cases = sum(case["passed"] for case in cases)
    return {
        "color_space": color_space,
        "resolution_mode": resolution_name,
        "passed_cases": passed_cases,
        "total_cases": len(cases),
        "matched_objects": matched_total,
        "expected_objects": expected_total,
        "object_recall": matched_total / expected_total if expected_total else 0.0,
        "all_cases_passed": passed_cases == len(cases),
        "cases": cases,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--input", type=Path, default=DEFAULT_INPUT)
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT)
    parser.add_argument("--max-width", type=int, default=1024)
    args = parser.parse_args()

    images = sorted(args.input.glob("*.jpg"))
    if not images:
        raise SystemExit(f"no JPG images found in {args.input}")

    reports = []
    for color_space in COLOR_SPACES:
        reports.append(evaluate_mode(images, args.output, color_space, 0))
        reports.append(evaluate_mode(images, args.output, color_space, args.max_width))

    report = {
        "input": str(args.input.resolve()),
        "image_count": len(images),
        "ground_truth_source": "filename labels and the 3x3 layout in All.jpg",
        "reports": reports,
    }
    args.output.mkdir(parents=True, exist_ok=True)
    report_path = args.output / "evaluation_report.json"
    report_path.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")

    for item in reports:
        print(
            f"{item['color_space']:6s} {item['resolution_mode']:10s} "
            f"cases={item['passed_cases']}/{item['total_cases']} "
            f"objects={item['matched_objects']}/{item['expected_objects']}"
        )
    print(f"report: {report_path}")


if __name__ == "__main__":
    main()
