#!/usr/bin/env python3
"""UI art: art/raw/ui_*.png (flat black background) -> assets/sprites/ui_*.png, cropped to content, black keyed by brightness.
Run: ./.venv-art/bin/python art/clean_ui.py   (then add manifest lines and run godot --headless --import)
"""
import glob
import os

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BLACK_LEVEL = 36
# per asset: (crop box bottom as fraction of height or None, final width) - pre-scaled to the size they are drawn at,
# because 9-slice corners are not scaled in game
FINAL = {
    "ui_panel.png": (None, 360),
    "ui_topbar.png": (None, 376),
    "ui_button.png": (None, 330),
    "ui_logo_cat.png": (0.69, 400),
}


def main():
    for raw in sorted(glob.glob(os.path.join(ROOT, "art", "raw", "ui_*.png"))):
        name = os.path.basename(raw)
        rgb = np.asarray(Image.open(raw).convert("RGB")).astype(np.float32)
        solid = rgb.max(axis=2) > BLACK_LEVEL
        solid = ndimage.binary_opening(solid, iterations=2)
        solid = ndimage.binary_fill_holes(solid)
        # drop stray specks (they widen the crop box and de-centre the picture)
        labels, count = ndimage.label(solid)
        if count > 1:
            sizes = ndimage.sum(solid, labels, range(1, count + 1))
            solid = labels == (1 + int(np.argmax(sizes)))
        alpha = ndimage.gaussian_filter(solid.astype(np.float32), 0.8)
        im = Image.fromarray(np.dstack([rgb, alpha * 255.0]).astype(np.uint8), "RGBA")
        box = im.getchannel("A").point(lambda a: 255 if a > 40 else 0).getbbox()
        im = im.crop(box)
        crop_bottom, width = FINAL.get(name, (None, im.width))
        if crop_bottom is not None:
            im = im.crop((0, 0, im.width, round(im.height * crop_bottom)))
        k = width / im.width
        im = im.resize((width, round(im.height * k)), Image.LANCZOS)
        im.save(os.path.join(ROOT, "assets", "sprites", name))
        print(f"[ ok ] {name}: {im.size}")


if __name__ == "__main__":
    main()
