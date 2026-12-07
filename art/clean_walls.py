#!/usr/bin/env python3
"""Texture-swatch walls (barn, street, winter, mountain): raw 256x1024 -> assets/sprites/wall_<theme>.png.
rembg eats uniform textures (almost everything came out transparent), so these are kept fully opaque:
the side margins are trimmed and brightness/contrast adjusted so the strip reads at 32 px wide in game.
Run: ./.venv-art/bin/python art/clean_walls.py
"""
import os

from PIL import Image, ImageEnhance

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
# theme: (side crop fraction, brightness, contrast, saturation); the top/bottom 12 % is always trimmed (ledges, icicles)
WALLS = {
    "barn": (0.06, 0.8, 1.15, 0.8),
    "street": (0.06, 0.75, 1.1, 0.75),
    "winter": (0.06, 0.65, 1.3, 1.3),
    "mountain": (0.06, 0.6, 1.3, 1.2),
}


def main():
    for theme, (crop, bright, contrast, sat) in WALLS.items():
        img = Image.open(os.path.join(ROOT, "art", "raw", f"wall_{theme}.png")).convert("RGB")
        w, h = img.size
        img = img.crop((int(w * crop), int(h * 0.12), int(w * (1 - crop)), int(h * 0.88)))
        img = ImageEnhance.Brightness(img).enhance(bright)
        img = ImageEnhance.Contrast(img).enhance(contrast)
        img = ImageEnhance.Color(img).enhance(sat)
        img.save(os.path.join(ROOT, "assets", "sprites", f"wall_{theme}.png"))
        print(f"[ ok ] wall_{theme}: {img.size}")


if __name__ == "__main__":
    main()
