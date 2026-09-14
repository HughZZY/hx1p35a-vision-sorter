"""Multi-color, multi-shape OpenCV reference model."""

from dataclasses import asdict, dataclass
from math import atan2, degrees, pi

import cv2
import numpy as np


COLOR_RANGES = {
    "red": [
        ((0, 100, 80), (10, 255, 255)),
        ((170, 100, 80), (179, 255, 255)),
    ],
    "green": [((35, 80, 50), (85, 255, 255))],
    "blue": [((90, 80, 50), (140, 255, 255))],
}

DRAW_COLORS = {
    "red": (0, 0, 255),
    "green": (0, 255, 0),
    "blue": (255, 0, 0),
}


@dataclass
class Detection:
    color: str
    shape: str
    x: int
    y: int
    w: int
    h: int
    area: int
    cx: int
    cy: int
    angle: float

    def to_dict(self):
        return asdict(self)


class VisionReference:
    def __init__(self, min_area=100, polygon_epsilon=0.025):
        self.min_area = int(min_area)
        self.polygon_epsilon = float(polygon_epsilon)
        self.kernel = np.ones((3, 3), dtype=np.uint8)

    @staticmethod
    def _color_mask(hsv, ranges):
        mask = np.zeros(hsv.shape[:2], dtype=np.uint8)
        for lower, upper in ranges:
            mask = cv2.bitwise_or(
                mask,
                cv2.inRange(
                    hsv,
                    np.array(lower, dtype=np.uint8),
                    np.array(upper, dtype=np.uint8),
                ),
            )
        return mask

    def _classify_shape(self, contour):
        perimeter = cv2.arcLength(contour, True)
        approximation = cv2.approxPolyDP(
            contour, self.polygon_epsilon * perimeter, True
        )
        vertices = len(approximation)
        if vertices == 3:
            return "triangle"
        area = cv2.contourArea(contour)
        x, y, width, height = cv2.boundingRect(contour)
        aspect = width / height if height else 0.0
        circularity = 4.0 * pi * area / (perimeter * perimeter) if perimeter else 0.0
        if vertices >= 5 and 0.75 <= aspect <= 1.25 and circularity >= 0.70:
            return "circle"
        if vertices >= 4:
            return "rectangle"
        return "unknown"

    @staticmethod
    def _axis_tilt(contour, shape):
        if shape == "circle":
            return 0.0
        if shape == "triangle":
            perimeter = cv2.arcLength(contour, True)
            approximation = cv2.approxPolyDP(contour, 0.025 * perimeter, True)
            if len(approximation) == 3:
                points = approximation.reshape(3, 2)
                moments = cv2.moments(contour)
                cx = moments["m10"] / moments["m00"]
                cy = moments["m01"] / moments["m00"]
                apex = max(points, key=lambda point: (point[0] - cx) ** 2 + (point[1] - cy) ** 2)
                angle = degrees(atan2(float(apex[0]) - cx, cy - float(apex[1])))
                while angle > 90.0:
                    angle -= 180.0
                while angle <= -90.0:
                    angle += 180.0
                return round(abs(angle), 1)
        (_, _), (width, height), angle = cv2.minAreaRect(contour)
        if width < height:
            angle += 90.0
        while angle > 90.0:
            angle -= 180.0
        while angle <= -90.0:
            angle += 180.0
        return round(min(abs(angle), 90.0 - abs(angle)), 1)

    def detect(self, frame):
        hsv = cv2.cvtColor(frame, cv2.COLOR_BGR2HSV)
        combined_mask = np.zeros(frame.shape[:2], dtype=np.uint8)
        detections = []

        for color, ranges in COLOR_RANGES.items():
            mask = self._color_mask(hsv, ranges)
            mask = cv2.morphologyEx(mask, cv2.MORPH_OPEN, self.kernel)
            mask = cv2.morphologyEx(mask, cv2.MORPH_CLOSE, self.kernel)
            combined_mask = cv2.bitwise_or(combined_mask, mask)
            contours, _ = cv2.findContours(
                mask, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE
            )

            for contour in contours:
                area = int(round(cv2.contourArea(contour)))
                if area < self.min_area:
                    continue
                x, y, w, h = map(int, cv2.boundingRect(contour))
                moments = cv2.moments(contour)
                if moments["m00"]:
                    cx = int(round(moments["m10"] / moments["m00"]))
                    cy = int(round(moments["m01"] / moments["m00"]))
                else:
                    cx, cy = x + w // 2, y + h // 2
                shape = self._classify_shape(contour)
                detections.append(
                    Detection(
                        color=color,
                        shape=shape,
                        x=x,
                        y=y,
                        w=w,
                        h=h,
                        area=area,
                        cx=cx,
                        cy=cy,
                        angle=self._axis_tilt(contour, shape),
                    )
                )

        detections.sort(key=lambda item: (item.y, item.x))
        return combined_mask, detections

    def process(self, frame):
        mask, detections = self.detect(frame)
        overlay = frame.copy()
        for detection in detections:
            color = DRAW_COLORS[detection.color]
            cv2.rectangle(
                overlay,
                (detection.x, detection.y),
                (detection.x + detection.w - 1, detection.y + detection.h - 1),
                color,
                2,
            )
            cv2.circle(overlay, (detection.cx, detection.cy), 4, (0, 0, 0), -1)
            label = (
                f"{detection.color} {detection.shape} "
                f"({detection.cx},{detection.cy}) {detection.angle:.0f}deg"
            )
            cv2.putText(
                overlay,
                label,
                (detection.x, max(18, detection.y - 7)),
                cv2.FONT_HERSHEY_SIMPLEX,
                0.48,
                color,
                1,
                cv2.LINE_AA,
            )
        return overlay, mask, detections
