"""Chinese text rendering for OpenCV frames using Windows fonts."""

from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont


REGULAR_FONT = Path(r"C:\Windows\Fonts\msyh.ttc")
BOLD_FONT = Path(r"C:\Windows\Fonts\msyhbd.ttc")


class ChineseTextRenderer:
    def __init__(self):
        if not REGULAR_FONT.exists():
            raise FileNotFoundError(f"Chinese font not found: {REGULAR_FONT}")
        self.fonts = {}

    def font(self, size, bold=False):
        key = (int(size), bool(bold))
        if key not in self.fonts:
            path = BOLD_FONT if bold and BOLD_FONT.exists() else REGULAR_FONT
            self.fonts[key] = ImageFont.truetype(str(path), int(size))
        return self.fonts[key]

    def measure(self, text, size, bold=False):
        box = self.font(size, bold).getbbox(text)
        return box[2] - box[0], box[3] - box[1]

    def draw_many(self, frame, items):
        image = Image.fromarray(cv2.cvtColor(frame, cv2.COLOR_BGR2RGB))
        draw = ImageDraw.Draw(image)
        for text, position, size, bgr, bold in items:
            rgb = (int(bgr[2]), int(bgr[1]), int(bgr[0]))
            # A 2160x3840 source is commonly previewed at quarter scale. A
            # thin stroke keeps Chinese glyphs legible after that resize.
            draw.text(position, text, font=self.font(size, bold), fill=rgb,
                      stroke_width=max(0, int(size >= 16)), stroke_fill=(20, 20, 20))
        frame[:] = cv2.cvtColor(np.asarray(image), cv2.COLOR_RGB2BGR)
