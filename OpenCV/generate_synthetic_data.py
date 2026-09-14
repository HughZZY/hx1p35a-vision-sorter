import json
from pathlib import Path

import cv2
import numpy as np


ROOT = Path(__file__).resolve().parents[1]
DATA_DIR = ROOT / "Data" / "Synthetic"

COLORS = {
    "red": (0, 0, 255),
    "green": (0, 255, 0),
    "blue": (255, 0, 0),
}

OBJECTS = [
    {"color": "red", "shape": "rectangle", "points": [(70, 55), (220, 155)]},
    {"color": "green", "shape": "rectangle", "points": [(375, 55), (525, 155)]},
    {"color": "blue", "shape": "rectangle", "points": [(680, 55), (830, 155)]},
    {"color": "red", "shape": "triangle", "points": [(145, 265), (65, 410), (225, 410)]},
    {"color": "green", "shape": "triangle", "points": [(450, 265), (370, 410), (530, 410)]},
    {"color": "blue", "shape": "triangle", "points": [(755, 265), (675, 410), (835, 410)]},
    {"color": "red", "shape": "circle", "center": (145, 585), "radius": 65},
    {"color": "green", "shape": "circle", "center": (450, 585), "radius": 65},
    {"color": "blue", "shape": "circle", "center": (755, 585), "radius": 65},
]


def ground_truth(item):
    if item["shape"] == "circle":
        cx, cy = item["center"]
        radius = item["radius"]
        return {
            **item,
            "bbox": [cx - radius, cy - radius, 2 * radius + 1, 2 * radius + 1],
            "centroid": [cx, cy],
        }
    if item["shape"] == "rectangle":
        (x1, y1), (x2, y2) = item["points"]
        return {**item, "bbox": [x1, y1, x2 - x1 + 1, y2 - y1 + 1],
                "centroid": [(x1 + x2) // 2, (y1 + y2) // 2]}
    points = np.array(item["points"], dtype=np.int32)
    x, y, w, h = cv2.boundingRect(points)
    cx = int(round(sum(point[0] for point in item["points"]) / 3))
    cy = int(round(sum(point[1] for point in item["points"]) / 3))
    return {**item, "bbox": [x, y, w, h], "centroid": [cx, cy]}


def draw(frame, item):
    color = COLORS[item["color"]]
    if item["shape"] == "circle":
        cv2.circle(frame, item["center"], item["radius"], color, -1)
    elif item["shape"] == "rectangle":
        cv2.rectangle(frame, item["points"][0], item["points"][1], color, -1)
    else:
        cv2.fillPoly(frame, [np.array(item["points"], dtype=np.int32)], color)


def main():
    DATA_DIR.mkdir(parents=True, exist_ok=True)
    manifest = {"image_size": [900, 700], "objects": []}

    for item in OBJECTS:
        frame = np.full((700, 900, 3), 235, dtype=np.uint8)
        draw(frame, item)
        name = f'{item["color"]}_{item["shape"]}.png'
        cv2.imwrite(str(DATA_DIR / name), frame)
        manifest["objects"].append({"file": name, **ground_truth(item)})

    combined = np.full((700, 900, 3), 235, dtype=np.uint8)
    for item in OBJECTS:
        draw(combined, item)
    cv2.imwrite(str(DATA_DIR / "all_colors_shapes.png"), combined)

    with open(DATA_DIR / "ground_truth.json", "w", encoding="utf-8") as output:
        json.dump(manifest, output, ensure_ascii=False, indent=2)
    print(f"generated {len(OBJECTS) + 1} images in {DATA_DIR}")


if __name__ == "__main__":
    main()
