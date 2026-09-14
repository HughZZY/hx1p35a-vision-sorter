"""Multi-color, multi-shape OpenCV reference model."""

from dataclasses import asdict, dataclass
from math import atan2, degrees, pi

import cv2
import numpy as np


COLOR_SPACES = ("hsv", "ycbcr", "rgb")

HSV_RANGES = {
    "red": [
        ((0, 100, 80), (10, 255, 255)),
        ((170, 100, 80), (179, 255, 255)),
    ],
    "green": [((35, 80, 50), (85, 255, 255))],
    "blue": [((90, 80, 50), (140, 255, 255))],
}

# YCrCb keeps chroma stable when the scene gets dark, and needs only constant
# multiplies on hardware. Ranges are (Y, Cr, Cb); the low Y floor only rejects
# near-black pixels (pure blue has a Y of about 29, so the floor must stay low).
YCBCR_RANGES = {
    "red": ((20, 180, 0), (255, 255, 140)),
    "green": ((20, 0, 0), (255, 100, 140)),
    "blue": ((20, 0, 170), (255, 255, 255)),
}

# Channel differences: adders and comparators only, the cheapest option when
# the workpiece colours are known and saturated.
RGB_RULES = {
    "red": (("r", "g", 40), ("r", "b", 40)),
    "green": (("g", "r", 30), ("g", "b", 30)),
    "blue": (("b", "r", 40), ("b", "g", 40)),
}

DRAW_COLORS = {
    "red": (0, 0, 255),
    "green": (0, 255, 0),
    "blue": (255, 0, 0),
}


def _range_mask(image, ranges):
    mask = np.zeros(image.shape[:2], dtype=np.uint8)
    for lower, upper in ranges:
        mask = cv2.bitwise_or(
            mask,
            cv2.inRange(
                image,
                np.array(lower, dtype=np.uint8),
                np.array(upper, dtype=np.uint8),
            ),
        )
    return mask


def _rgb_masks(frame):
    blue, green, red = cv2.split(frame.astype(np.int16))
    channels = {"b": blue, "g": green, "r": red}
    masks = {}
    for color, rules in RGB_RULES.items():
        mask = np.ones(frame.shape[:2], dtype=bool)
        for main, other, margin in rules:
            mask &= channels[main] > channels[other] + margin
        masks[color] = mask.astype(np.uint8) * 255
    return masks


def color_masks(frame, space="hsv"):
    """Split a frame into one mask per workpiece colour."""
    if space not in COLOR_SPACES:
        raise ValueError(f"unknown colour space: {space}")
    if space == "hsv":
        image = cv2.cvtColor(frame, cv2.COLOR_BGR2HSV)
        return {color: _range_mask(image, ranges) for color, ranges in HSV_RANGES.items()}
    if space == "ycbcr":
        image = cv2.cvtColor(frame, cv2.COLOR_BGR2YCrCb)
        return {
            color: _range_mask(image, [(lower, upper)])
            for color, (lower, upper) in YCBCR_RANGES.items()
        }
    return _rgb_masks(frame)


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
    merged: bool = False

    def to_dict(self):
        return asdict(self)


class VisionReference:
    def __init__(
        self,
        min_area=100,
        polygon_epsilon=0.025,
        max_single_width=0,
        max_single_height=0,
        color_space="hsv",
        min_size=20,
    ):
        if color_space not in COLOR_SPACES:
            raise ValueError(f"unknown colour space: {color_space}")
        self.min_area = int(min_area)
        self.polygon_epsilon = float(polygon_epsilon)
        self.color_space = color_space
        # Largest size a single workpiece may have. A blob bigger than this is
        # treated as several workpieces touching each other and split.
        self.max_single_width = int(max_single_width)
        self.max_single_height = int(max_single_height)
        # A workpiece must be at least this many pixels in both directions.
        # Rejects the thin slivers that contrast enhancement or belt edges can
        # leave behind; the RTL equivalent is a minimum width/height test.
        self.min_size = int(min_size)
        self.kernel = np.ones((3, 3), dtype=np.uint8)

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

    def _axis_tilt(self, contour, shape):
        if shape == "circle":
            return 0.0
        if shape == "triangle":
            perimeter = cv2.arcLength(contour, True)
            approximation = cv2.approxPolyDP(
                contour, self.polygon_epsilon * perimeter, True
            )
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

    def _clean_mask(self, mask):
        mask = cv2.morphologyEx(mask, cv2.MORPH_OPEN, self.kernel)
        mask = cv2.morphologyEx(mask, cv2.MORPH_CLOSE, self.kernel)
        # Closing can weld two workpieces that are only one or two pixels apart,
        # so cut thin bridges again afterwards. Thin necks disappear, solid
        # blobs keep their shape.
        return cv2.morphologyEx(mask, cv2.MORPH_OPEN, self.kernel)

    def _describe(self, contour, color, merged=False):
        x, y, w, h = map(int, cv2.boundingRect(contour))
        moments = cv2.moments(contour)
        if moments["m00"]:
            cx = int(round(moments["m10"] / moments["m00"]))
            cy = int(round(moments["m01"] / moments["m00"]))
        else:
            cx, cy = x + w // 2, y + h // 2
        shape = self._classify_shape(contour)
        return Detection(
            color=color,
            shape=shape,
            x=x,
            y=y,
            w=w,
            h=h,
            area=int(round(cv2.contourArea(contour))),
            cx=cx,
            cy=cy,
            angle=self._axis_tilt(contour, shape),
            merged=merged,
        )

    def _split_touching(self, mask, x, y, w, h):
        """Split a blob that is too large to be one workpiece.

        Returns a list of ``(origin_x, origin_y, sub_mask)`` pieces, or None when
        the blob has a plausible size for a single workpiece.
        """
        parts_x = -(-w // self.max_single_width) if self.max_single_width else 1
        parts_y = -(-h // self.max_single_height) if self.max_single_height else 1
        if parts_x < 2 and parts_y < 2:
            return None
        region = mask[y:y + h, x:x + w]
        if parts_x >= parts_y:
            bounds = self._projection_bounds(region, parts_x, axis=0)
            return [
                (x + start, y, np.ascontiguousarray(region[:, start:stop]))
                for start, stop in bounds
            ]
        bounds = self._projection_bounds(region, parts_y, axis=1)
        return [
            (x, y + start, np.ascontiguousarray(region[start:stop, :]))
            for start, stop in bounds
        ]

    @staticmethod
    def _projection_bounds(region, parts, axis):
        """Cut the blob where the row/column profile is emptiest.

        For two workpieces pressed together there is no empty gap at all, so the
        equal-division guess is kept whenever the profile is flat.
        """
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
                cut = guess if window.max() <= window.min() else low + int(np.argmin(window))
            bounds.append(min(max(cut, bounds[-1] + 1), length - 1))
        bounds.append(length)
        return [(bounds[index], bounds[index + 1]) for index in range(parts)]

    def detect(self, frame):
        combined_mask = np.zeros(frame.shape[:2], dtype=np.uint8)
        detections = []

        for color, color_mask in color_masks(frame, self.color_space).items():
            mask = self._clean_mask(color_mask)
            combined_mask = cv2.bitwise_or(combined_mask, mask)
            contours, _ = cv2.findContours(
                mask, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE
            )

            for contour in contours:
                if cv2.contourArea(contour) < self.min_area:
                    continue
                x, y, w, h = map(int, cv2.boundingRect(contour))
                if min(w, h) < self.min_size:
                    continue
                pieces = self._split_touching(mask, x, y, w, h)
                if pieces is None:
                    detections.append(self._describe(contour, color))
                    continue
                for origin_x, origin_y, piece in pieces:
                    sub_contours, _ = cv2.findContours(
                        piece, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE
                    )
                    if not sub_contours:
                        continue
                    biggest = max(sub_contours, key=cv2.contourArea)
                    if cv2.contourArea(biggest) < self.min_area:
                        continue
                    detection = self._describe(biggest, color, merged=True)
                    if min(detection.w, detection.h) < self.min_size:
                        continue
                    detection.x += origin_x
                    detection.cx += origin_x
                    detection.y += origin_y
                    detection.cy += origin_y
                    detections.append(detection)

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
