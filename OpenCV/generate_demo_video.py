"""Generate a one-minute raw conveyor video with deterministic fault scenarios."""

import argparse
import json
import math
from dataclasses import dataclass
from pathlib import Path

import cv2
import numpy as np


ROOT = Path(__file__).resolve().parents[1]
DEFAULT_OUTPUT = ROOT / "Data" / "Demo" / "conveyor_demo_raw.mp4"
LIGHTING_OUTPUT = ROOT / "Data" / "Demo" / "conveyor_demo_lighting_raw.mp4"
BLACK_BELT_OUTPUT = ROOT / "Data" / "Demo" / "conveyor_demo_black_belt_raw.mp4"

FRAME_SIZE = (1280, 720)
BELT_LEFT = 220
BELT_RIGHT = 1060
COLORS = {"red": (0, 0, 230), "green": (0, 200, 0), "blue": (220, 70, 20)}


@dataclass
class SimObject:
    spawn: int
    x: int
    color: str
    shape: str
    speed: float = 4.0
    angle: float = 0.0
    stop_start: int = -1
    stop_end: int = -1

    def position(self, frame_index):
        if frame_index < self.spawn:
            return None
        moving_frames = frame_index - self.spawn
        if self.stop_start >= 0 and frame_index > self.stop_start:
            moving_frames -= min(frame_index, self.stop_end) - self.stop_start
        y = -80 + moving_frames * self.speed
        return self.x, int(round(y))


def rotate(points, center, angle):
    radians = np.deg2rad(angle)
    rotation = np.array(
        [[np.cos(radians), -np.sin(radians)], [np.sin(radians), np.cos(radians)]]
    )
    return np.rint((points @ rotation.T) + np.array(center)).astype(np.int32)


def draw_object(frame, item, center):
    color = COLORS[item.color]
    if item.shape == "circle":
        cv2.circle(frame, center, 52, color, -1, cv2.LINE_AA)
        return
    if item.shape == "rectangle":
        local = np.array([[-75, -44], [75, -44], [75, 44], [-75, 44]])
    else:
        local = np.array([[0, -72], [-72, 62], [72, 62]])
    cv2.fillPoly(frame, [rotate(local, center, item.angle)], color, cv2.LINE_AA)


def build_objects(fps):
    second = lambda value: int(round(value * fps))
    return [
        SimObject(second(0), 640, "blue", "rectangle"),
        SimObject(second(4), 620, "red", "triangle"),
        SimObject(second(8), 660, "green", "circle"),
        SimObject(second(12), 270, "blue", "rectangle"),
        SimObject(second(16), 1010, "red", "triangle"),
        SimObject(second(20), 580, "green", "rectangle"),
        SimObject(second(21), 680, "blue", "circle"),
        SimObject(second(27), 640, "red", "rectangle", angle=25),
        SimObject(second(34), 650, "blue", "triangle", angle=-25),
        SimObject(second(40), 600, "red", "circle"),
        SimObject(second(43), 680, "green", "triangle"),
        SimObject(second(46), 630, "blue", "rectangle"),
        # Two workpieces of the same color pressed together: they reach the
        # camera as a single blob and must be split back into two objects.
        SimObject(second(30), 560, "red", "rectangle"),
        SimObject(second(30), 710, "red", "rectangle"),
        SimObject(
            second(46),
            790,
            "green",
            "rectangle",
            stop_start=second(51),
            stop_end=second(56),
        ),
    ]


def draw_belt(frame, frame_index):
    # Match the planned physical setup: white table around a black belt.
    frame[:] = (235, 235, 235)
    belt_color = (24, 24, 24)
    edge_color = (70, 70, 70)
    stripe_color = (40, 40, 40)
    cv2.rectangle(frame, (BELT_LEFT, 0), (BELT_RIGHT, 719), belt_color, -1)
    cv2.line(frame, (BELT_LEFT, 0), (BELT_LEFT, 719), edge_color, 4)
    cv2.line(frame, (BELT_RIGHT, 0), (BELT_RIGHT, 719), edge_color, 4)
    # Keep the belt texture stationary so frame difference highlights workpieces.
    for y in range(-80, 720, 80):
        cv2.line(frame, (BELT_LEFT + 8, y), (BELT_RIGHT - 8, y), stripe_color, 1)


def apply_lighting(frame, index, total):
    """Slow exposure drift, colour-temperature drift and a left-to-right falloff.

    Used to build a clip that is deliberately hard for a fixed colour
    threshold, so the auto exposure / white balance correction has something to
    repair.
    """
    phase = index / float(max(1, total))
    exposure = 0.50 + 0.28 * math.sin(2.0 * math.pi * (phase * 1.5 + 0.15))
    warmth = 1.10 + 0.22 * math.sin(2.0 * math.pi * phase * 0.7)
    tint = np.array([1.0 / warmth, 1.0, warmth], dtype=np.float32)
    falloff = np.linspace(1.0, 0.55, frame.shape[1], dtype=np.float32)
    out = (
        frame.astype(np.float32)
        * tint[None, None, :]
        * falloff[None, :, None]
        * exposure
    )
    return np.clip(out, 0, 255).astype(np.uint8)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--output")
    parser.add_argument("--seconds", type=int, default=60)
    parser.add_argument("--fps", type=int, default=20)
    parser.add_argument(
        "--lighting",
        choices=("none", "degraded"),
        default="none",
        help="degraded bakes in exposure/cast/falloff drift for AWB/AE testing",
    )
    args = parser.parse_args()

    if args.output:
        output = Path(args.output)
    elif args.lighting == "degraded":
        output = LIGHTING_OUTPUT
    else:
        output = BLACK_BELT_OUTPUT
    output.parent.mkdir(parents=True, exist_ok=True)
    width, height = FRAME_SIZE
    writer = cv2.VideoWriter(
        str(output), cv2.VideoWriter_fourcc(*"mp4v"), args.fps, (width, height)
    )
    if not writer.isOpened():
        raise SystemExit(f"cannot create video: {output}")

    objects = build_objects(args.fps)
    total_frames = args.seconds * args.fps
    frame = np.empty((height, width, 3), dtype=np.uint8)
    for frame_index in range(total_frames):
        draw_belt(frame, frame_index)
        for item in objects:
            center = item.position(frame_index)
            if center is None or center[1] < -120 or center[1] > height + 120:
                continue
            draw_object(frame, item, center)
        if args.lighting == "degraded":
            writer.write(apply_lighting(frame, frame_index, total_frames))
        else:
            writer.write(frame)
    writer.release()

    manifest = {
        "duration_seconds": args.seconds,
        "fps": args.fps,
        "resolution": [width, height],
        "belt": {"left": BELT_LEFT, "right": BELT_RIGHT},
        "lighting": args.lighting,
        "scene": "black-belt",
        "scenarios": [
            "normal colored shapes and crossing count",
            "left and right boundary violations",
            "two objects too close",
            "two same-color objects touching",
            "tilted rectangle and triangle",
            "stationary object jam",
        ],
    }
    with open(output.with_suffix(".json"), "w", encoding="utf-8") as result:
        json.dump(manifest, result, ensure_ascii=False, indent=2)
    print(f"generated {total_frames} frames: {output}")


if __name__ == "__main__":
    main()
