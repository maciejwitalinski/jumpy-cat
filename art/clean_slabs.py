#!/usr/bin/env python3
"""Main platforms (floor 1 and every 100th): shelf_<theme>_main raw 2048x256 -> assets/sprites.
The generated board shows its ends a little at the far left/right, so CROP_SIDE is trimmed from each side;
the game then draws the slab wider than the screen so no end is ever visible. Black background is keyed by brightness.
Run: ./.venv-art/bin/python art/clean_slabs.py   (then art/shelf_surface.py)
"""
import glob
import os

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CROP_SIDE = 0.05
BLACK_LEVEL = 40


def main():
    for raw in sorted(glob.glob(os.path.join(ROOT, "art", "raw", "shelf_*_main.png"))):
        name = os.path.basename(raw)
        img = Image.open(raw).convert("RGB")
        w, h = img.size
        img = img.crop((int(w * CROP_SIDE), 0, int(w * (1 - CROP_SIDE)), h))
        rgb = np.asarray(img).astype(np.float32)
        solid = rgb.max(axis=2) > BLACK_LEVEL
        solid = ndimage.binary_opening(solid, iterations=1)
        solid = ndimage.binary_fill_holes(solid)
        alpha = ndimage.gaussian_filter(solid.astype(np.float32), 0.8)
        out = np.dstack([rgb, alpha * 255.0]).astype(np.uint8)
        im = Image.fromarray(out, "RGBA")
        box = im.getchannel("A").point(lambda a: 255 if a > 40 else 0).getbbox()
        im = im.crop((0, box[1], im.width, box[3]))
        dest = os.path.join(ROOT, "assets", "sprites", name)
        im.save(dest)
        print(f"[ ok ] {name}: {im.size}")


if __name__ == "__main__":
    main()
