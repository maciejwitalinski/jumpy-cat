#!/usr/bin/env python3
"""Floor-number signs: art/raw/sign_<theme>.png (flat black background) -> assets/sprites/sign_<theme>.png,
cropped to content, black keyed by brightness, pre-scaled to the size drawn in game (SIGN_WIDTH).
Run: ./.venv-art/bin/python art/clean_signs.py   (then add manifest lines and run godot --headless --import)
"""
import glob
import os

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BLACK_LEVEL = 36
SIGN_WIDTH = 44


def main():
    for raw in sorted(glob.glob(os.path.join(ROOT, "art", "raw", "sign_*.png"))):
        name = os.path.basename(raw)
        rgb = np.asarray(Image.open(raw).convert("RGB")).astype(np.float32)
        solid = rgb.max(axis=2) > BLACK_LEVEL
        solid = ndimage.binary_opening(solid, iterations=1)
        labels, count = ndimage.label(solid)
        if count > 1:
            sizes = ndimage.sum(solid, labels, range(1, count + 1))
            solid = labels == (1 + int(np.argmax(sizes)))
        alpha = ndimage.gaussian_filter(solid.astype(np.float32), 0.8)
        im = Image.fromarray(np.dstack([rgb, alpha * 255.0]).astype(np.uint8), "RGBA")
        box = im.getchannel("A").point(lambda a: 255 if a > 40 else 0).getbbox()
        im = im.crop(box)
        k = SIGN_WIDTH / im.width
        im = im.resize((SIGN_WIDTH, round(im.height * k)), Image.LANCZOS)
        im.save(os.path.join(ROOT, "assets", "sprites", name))
        print(f"[ ok ] {name}: {im.size}")


if __name__ == "__main__":
    main()
