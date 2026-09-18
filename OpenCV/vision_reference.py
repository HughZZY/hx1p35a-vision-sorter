"""Multi-color, multi-shape OpenCV reference model."""

from dataclasses import asdict, dataclass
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
    # Real conveyor footage uses a light-blue card. Its B-G separation is
    # about 38 at normal exposure, while the black belt stays below 5.
    "blue": (("b", "r", 40), ("b", "g", 30)),
}

DRAW_COLORS = {
    "red": (0, 0, 255),
    "green": (0, 255, 0),
    "blue": (255, 0, 0),
    "gray": (235, 235, 235),
}

# A cut between two touching workpieces is only accepted when the row/column
# projection pinches down to at most this percentage of the peaks standing on
# both sides of the cut. Measuring real footage gave 0.16-0.62 for genuine
# necks and 0.66+ for a single card whose projection merely ramps.
VALLEY_PERCENT = 65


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
        shape_gray_threshold=90,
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
        self.shape_gray_threshold = int(shape_gray_threshold)
        self.kernel = np.ones((3, 3), dtype=np.uint8)

    def _classify_shape(self, contour):
        """Classify with statistics that map to a streaming RTL accumulator.

        The old implementation used several permissive taper tests and then
        forced every undecidable blob to ``rectangle``.  A rotated rectangle
        can have the same bounding-box fill as a triangle, so the decisive
        extra signal is the centroid offset from the bounding-box centre:
        triangles are not centre-symmetric, while rectangles and circles are.
        All quantities below are integer pixel sums, row/column counts, and
        cross-multiplied comparisons suitable for a small FPGA pipeline.
        """
        x, y, width, height = cv2.boundingRect(contour)
        if width <= 0 or height <= 0:
            return "unknown"
        local = np.zeros((height, width), dtype=np.uint8)
        shifted = contour.copy()
        shifted[:, :, 0] -= x
        shifted[:, :, 1] -= y
        cv2.drawContours(local, [shifted], -1, 1, -1)
        area = int(local.sum())
        box_area = width * height
        fill_x1000 = (area * 1000) // max(1, box_area)
        # A streamed boundary accumulator can count direction changes/corners
        # without minAreaRect.  The convex-hull vertex count is the PC
        # reference for that hardware feature: a genuine triangle keeps three
        # corners, while a rotated rectangle keeps four.
        perimeter = cv2.arcLength(contour, True)
        hull = cv2.convexHull(contour)
        hull_perimeter = cv2.arcLength(hull, True)
        contour_vertices = len(cv2.approxPolyDP(contour, 0.04 * perimeter, True))
        hull_vertices = len(
            cv2.approxPolyDP(hull, 0.04 * max(1.0, hull_perimeter), True)
        )
        yy, xx = np.nonzero(local)
        n = int(len(xx))
        if n <= 0:
            return "unknown"
        # Twice the centroid minus the box centre, scaled by 1000.  This is
        # |2*sum(x)-N*(W-1)|/(N*W), with no division in the RTL version.
        offset_x1000 = (abs(2 * int(xx.sum()) - n * (width - 1)) * 1000) // max(1, n * width)
        offset_y1000 = (abs(2 * int(yy.sum()) - n * (height - 1)) * 1000) // max(1, n * height)
        centroid_offset_x1000 = max(offset_x1000, offset_y1000)
        row_widths = np.count_nonzero(local, axis=1)
        max_row = int(row_widths.max()) if row_widths.size else 0
        stable_rows = int(np.count_nonzero(row_widths * 100 >= max(1, max_row) * 78))
        stable_x100 = (stable_rows * 100) // max(1, height)
        aspect_x100 = (max(width, height) * 100) // max(1, min(width, height))
        quarter = max(1, height // 4)
        first_edge = int(row_widths[:quarter].mean())
        last_edge = int(row_widths[-quarter:].mean())
        edge_low = min(first_edge, last_edge)
        edge_high = max(first_edge, last_edge)
        one_sided_taper = edge_low * 100 <= max(1, edge_high) * 55
        # A true triangle has one monotonic side profile. A rotated rectangle
        # produces a trapezoid: it changes direction or has a shorter plateau.
        delta = np.diff(row_widths.astype(np.int32))
        significant = delta[np.abs(delta) >= 2]
        if significant.size:
            rising_x100 = int(np.count_nonzero(significant > 0) * 100 / significant.size)
            falling_x100 = int(np.count_nonzero(significant < 0) * 100 / significant.size)
            flat_x100 = int(np.count_nonzero(np.abs(delta) <= 2) * 100 / max(1, delta.size))
        else:
            rising_x100 = falling_x100 = flat_x100 = 0
        monotonic_x100 = max(rising_x100, falling_x100)
        # Rotation-invariant anisotropy from integer pixel accumulators.  The
        # final tests compare discriminant and trace squared, avoiding sqrt.
        sx, sy = int(xx.sum()), int(yy.sum())
        sxx, syy = int((xx * xx).sum()), int((yy * yy).sum())
        sxy = int((xx * yy).sum())
        var_x_num = max(0, n * sxx - sx * sx)
        var_y_num = max(0, n * syy - sy * sy)
        trace_num = var_x_num + var_y_num
        diff_num = var_x_num - var_y_num
        discr_sq = diff_num * diff_num + 4 * (n * sxy - sx * sy) ** 2
        elongated = discr_sq * 100 >= trace_num * trace_num * 4 if trace_num else False

        # Physical card signatures (dimensionless, so resolution-independent):
        # right triangle 3:4:5 -> low fill and one-sided taper; circle -> 1:1
        # and pi/4 occupancy; rectangle 5:3.5 -> about 1.43 aspect when seen
        # without severe perspective. Integer margins are deliberately wide
        # enough for rotation and the belt texture.
        # The 45-degree orientation of the isosceles right triangle can make
        # its axis-aligned box close to 2:1, so do not reject it at 1.9.
        symmetric_taper = edge_low * 100 <= max(1, max_row) * 60
        triangle_fill_band = 400 <= fill_x1000 <= 680
        # A cropped object is not a shape classification candidate.  This is
        # especially important at the belt edge, where a partial rectangle
        # otherwise looks like a low-fill triangle.
        triangle_corner = hull_vertices == 3 and contour_vertices <= 4
        triangle_profile = (
            triangle_fill_band
            and triangle_corner
            and centroid_offset_x1000 >= 45
            and (one_sided_taper or symmetric_taper)
            # A rotated rectangle can look monotonic in one projection.  Do
            # not let that weak signal override its four-corner hull.
            and monotonic_x100 >= 62
            and aspect_x100 <= 260
        )
        if triangle_profile:
            return "triangle"
        centered = centroid_offset_x1000 <= 55
        if centered and aspect_x100 <= 135 and 650 <= fill_x1000 <= 900 and not elongated:
            return "circle"
        # A 5:3.5 rectangle remains centre-symmetric after rotation.  Permit
        # the lower fill produced by a 45-degree box, but reject an off-centre
        # low-fill blob instead of silently calling it a rectangle.
        if centered and fill_x1000 >= 420 and (stable_x100 >= 25 or elongated):
            return "rectangle"
        if centered and aspect_x100 <= 135 and 610 <= fill_x1000 <= 920:
            return "circle"
        return "unknown"

    def _axis_tilt(self, contour, shape):
        if shape == "circle":
            return 0.0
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

    def _describe(self, contour, color, merged=False, shape_contour=None):
        x, y, w, h = map(int, cv2.boundingRect(contour))
        moments = cv2.moments(contour)
        if moments["m00"]:
            cx = int(round(moments["m10"] / moments["m00"]))
            cy = int(round(moments["m01"] / moments["m00"]))
        else:
            cx, cy = x + w // 2, y + h // 2
        # The grayscale recovery mask may restore a broken card, but its
        # threshold can turn a circular card into an almost full box.  Let a
        # non-rectangle recovery decision help; otherwise retain the colour
        # geometry rather than allowing that artefact to overwrite it.
        base_shape = self._classify_shape(contour)
        if shape_contour is None:
            shape = base_shape
        else:
            recovered_shape = self._classify_shape(shape_contour)
            shape = recovered_shape if recovered_shape in ("triangle", "circle") else base_shape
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

    def _geometry_contour(self, gray_mask, contour):
        """Find the gray-filled component corresponding to a color blob.

        Color remains the authoritative channel for identity. A fixed bright
        grayscale mask supplies shape geometry when RGB thresholds fragment a
        card; the association is centroid/area based and uses no floating
        point or learned model.
        """
        x, y, w, h = cv2.boundingRect(contour)
        pad = 4
        x0, y0 = max(0, x - pad), max(0, y - pad)
        x1, y1 = min(gray_mask.shape[1], x + w + pad), min(gray_mask.shape[0], y + h + pad)
        region = gray_mask[y0:y1, x0:x1]
        contours, _ = cv2.findContours(region, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
        if not contours:
            return None
        # Integer bbox center is the hardware association key. The PC
        # reference does not use a floating-point centroid here.
        target_x = x + w // 2
        target_y = y + h // 2
        candidates = []
        for candidate in contours:
            area = cv2.contourArea(candidate)
            color_area = max(1.0, cv2.contourArea(contour))
            if area < color_area * 0.55 or area > color_area * 1.55:
                continue
            cx0, cy0, cw, ch = cv2.boundingRect(candidate)
            cx = x0 + cx0 + cw // 2
            cy = y0 + cy0 + ch // 2
            distance = abs(cx - target_x) + abs(cy - target_y)
            candidates.append((distance, candidate))
        if not candidates:
            return None
        _, selected = min(candidates, key=lambda item: item[0])
        selected = selected.copy()
        selected[:, :, 0] += x0
        selected[:, :, 1] += y0
        return selected

    def _split_touching(self, mask, x, y, w, h):
        """Split a blob that is too large to be one workpiece.

        Returns a list of ``(origin_x, origin_y, sub_mask)`` pieces, or None when
        the blob has a plausible size for a single workpiece.
        """
        if not self.max_single_width and not self.max_single_height:
            return None
        # The physical scene only promises two touching cards. Reject a blob
        # too large for two rather than silently inventing three or more.
        axes = []
        if self.max_single_width and self.max_single_width < w <= 2 * self.max_single_width:
            axes.append(0)
        if self.max_single_height and self.max_single_height < h <= 2 * self.max_single_height:
            axes.append(1)
        if not axes:
            return None
        region = mask[y:y + h, x:x + w]
        # Try every axis that is over its limit: a blob can be too wide *and*
        # too tall while only one of the two projections shows a neck.
        for axis in axes:
            bounds = self._projection_bounds(region, 2, axis=axis)
            if bounds is None:
                continue
            if axis == 0:
                return [
                    (x + start, y, np.ascontiguousarray(region[:, start:stop]))
                    for start, stop in bounds
                ]
            return [
                (x, y + start, np.ascontiguousarray(region[start:stop, :]))
                for start, stop in bounds
            ]
        return None

    @staticmethod
    def _projection_bounds(region, parts, axis):
        """Cut the blob only where the row/column profile really pinches.

        The profile must dip to at most ``VALLEY_PERCENT`` of the peaks that
        stand on *both* sides of the cut. The previous version compared the
        dip against the peak of a small window instead, so any profile that
        merely ramped across that window looked like a valley: one rotated
        triangle whose bounding box was a few pixels over the size limit was
        sliced into two pieces, and each piece was then reported (and counted)
        as its own workpiece.

        ``np.maximum.accumulate`` is the software form of two running-maximum
        registers; the decision itself is one integer multiply and one
        compare, so the same test maps onto RTL row/column counters.
        """
        if parts != 2:
            return None
        profile = region.sum(axis=axis).astype(np.int64)
        length = int(profile.shape[0])
        # Keep both pieces wide enough that a cut cannot shave off a sliver.
        margin = max(2, int(length * 0.15))
        if length < 2 * margin + 1:
            return None
        left_peak = np.maximum.accumulate(profile)
        right_peak = np.maximum.accumulate(profile[::-1])[::-1]
        best_cut = None
        best_ratio_x100 = 101
        for cut in range(margin, length - margin):
            weaker = int(min(left_peak[cut], right_peak[cut]))
            if weaker <= 0:
                continue
            ratio_x100 = int((int(profile[cut]) * 100) // weaker)
            if ratio_x100 < best_ratio_x100:
                best_ratio_x100 = ratio_x100
                best_cut = cut
        if best_cut is None or best_ratio_x100 > VALLEY_PERCENT:
            return None
        return [(0, best_cut), (best_cut, length)]

    def detect(self, frame):
        combined_mask = np.zeros(frame.shape[:2], dtype=np.uint8)
        detections = []
        gray_geometry = cv2.inRange(cv2.cvtColor(frame, cv2.COLOR_BGR2GRAY), self.shape_gray_threshold, 255)
        gray_geometry = self._clean_mask(gray_geometry)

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
                    geometry = (
                        self._geometry_contour(gray_geometry, contour)
                        if self.color_space == "rgb"
                        else None
                    )
                    detections.append(self._describe(contour, color, shape_contour=geometry))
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

    def detect_binary(self, binary):
        """Detect card blobs from the true grayscale binary mask.

        Binary mode has no colour channel, so detections use ``color='gray'``.
        Shape and geometry are still measured identically to colour detection;
        this is the reference path for a low-resource FPGA configuration.
        """
        mask = self._clean_mask(binary)
        detections = []
        contours, _ = cv2.findContours(mask, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
        for contour in contours:
            if cv2.contourArea(contour) < self.min_area:
                continue
            x, y, w, h = map(int, cv2.boundingRect(contour))
            if min(w, h) < self.min_size:
                continue
            pieces = self._split_touching(mask, x, y, w, h)
            if pieces is None:
                detections.append(self._describe(contour, "gray"))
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
                detection = self._describe(biggest, "gray", merged=True)
                if min(detection.w, detection.h) < self.min_size:
                    continue
                detection.x += origin_x
                detection.cx += origin_x
                detection.y += origin_y
                detection.cy += origin_y
                detections.append(detection)
        detections.sort(key=lambda item: (item.y, item.x))
        return mask, detections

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
