"""Optional auto exposure, white balance and local contrast correction.

PC-side only: these exist to show what the correction buys and to give the
FPGA ISP/statistics work a concrete target. The measured gains are exposed so
the OSD can report them.
"""

import cv2
import numpy as np


class LightingCorrection:
    def __init__(
        self,
        auto_exposure=False,
        white_balance=False,
        contrast=False,
        target_luma=140.0,
        max_gain=5.0,
        clip_limit=2.0,
        grid=8,
    ):
        self.auto_exposure = bool(auto_exposure)
        self.white_balance = bool(white_balance)
        self.contrast = bool(contrast)
        self.target_luma = float(target_luma)
        self.max_gain = float(max_gain)
        self.clip_limit = float(clip_limit)
        self.grid = int(grid)
        self.exposure_gain = 1.0
        self.white_gains = (1.0, 1.0, 1.0)
        self._clahe = None

    @property
    def enabled(self):
        return self.auto_exposure or self.white_balance or self.contrast

    def describe(self):
        parts = []
        if self.auto_exposure:
            parts.append(f"曝光x{self.exposure_gain:.2f}")
        if self.white_balance:
            parts.append(
                "白平衡{:.2f}/{:.2f}/{:.2f}".format(*self.white_gains)
            )
        if self.contrast:
            parts.append("CLAHE")
        return " ".join(parts)

    def apply(self, frame):
        if not self.enabled:
            return frame
        out = frame
        if self.auto_exposure:
            out = self._auto_exposure(out)
        if self.white_balance:
            out = self._gray_world(out)
        if self.contrast:
            out = self._apply_clahe(out)
        return out

    def _auto_exposure(self, frame):
        luma = float(cv2.cvtColor(frame, cv2.COLOR_BGR2GRAY).mean())
        if luma < 1.0:
            return frame
        gain = min(max(self.target_luma / luma, 1.0 / self.max_gain), self.max_gain)
        self.exposure_gain = gain
        if abs(gain - 1.0) < 0.01:
            return frame
        return np.clip(frame.astype(np.float32) * gain, 0, 255).astype(np.uint8)

    def _gray_world(self, frame):
        means = frame.reshape(-1, 3).mean(axis=0) + 1e-6
        gains = float(means.mean()) / means
        gains = np.clip(gains, 0.5, 2.0)
        self.white_gains = tuple(float(value) for value in gains)
        if np.allclose(gains, 1.0, atol=0.01):
            return frame
        return np.clip(
            frame.astype(np.float32) * gains[None, None, :], 0, 255
        ).astype(np.uint8)

    def _apply_clahe(self, frame):
        if self._clahe is None:
            self._clahe = cv2.createCLAHE(
                clipLimit=self.clip_limit, tileGridSize=(self.grid, self.grid)
            )
        hue, saturation, value = cv2.split(cv2.cvtColor(frame, cv2.COLOR_BGR2HSV))
        value = self._clahe.apply(value)
        return cv2.cvtColor(
            cv2.merge([hue, saturation, value]), cv2.COLOR_HSV2BGR
        )
