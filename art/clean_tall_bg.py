#!/usr/bin/env python3
"""Tall (phone-shaped, 704x1536) backgrounds: art/raw_tall/<id>_s<seed>.png -> assets/sprites/<id>.png (the same calm
blur/desaturate as art/clean.py) and the manifest size. The picked seed per background is in PICK.
Run: ./.venv-art/bin/python art/clean_tall_bg.py [id ...]"""
import os
import sys

from PIL import Image, ImageEnhance, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BG_BLUR, BG_SATURATION, BG_BRIGHTNESS = 3, 0.6, 0.72  # as in art/clean.py
PICK = {"bg_barn": 3, "bg_plush": 1, "bg_mountain": 1, "bg_winter": 1, "bg_cat_tree": 1, "bg_gutter": 42, "bg_forest": 11, "bg_dollhouse": 41, "bg_street": 42, "bg_planks": 32, "bg_facade": 41, "bg_garden": 1, "bg_mushrooms": 2, "bg_giraffe": 7}
LIFT = {"bg_planks": 0.55, "bg_cat_tree": 0.68, "bg_gutter": 0.68}  # gamma < 1 brightens the generations that came out dark


def main():
    only = set(sys.argv[1:])
    sizes = {}
    for asset_id, seed in PICK.items():
        if only and asset_id not in only:
            continue
        img = Image.open(os.path.join(ROOT, "art", "raw_tall", f"{asset_id}_s{seed}.png")).convert("RGB")
        if asset_id in LIFT:
            img = img.point([round(255 * (v / 255) ** LIFT[asset_id]) for v in range(256)] * 3)
        img = img.filter(ImageFilter.GaussianBlur(BG_BLUR))
        img = ImageEnhance.Color(img).enhance(BG_SATURATION)
        img = ImageEnhance.Brightness(img).enhance(BG_BRIGHTNESS)
        img.save(os.path.join(ROOT, "assets", "sprites", f"{asset_id}.png"))
        sizes[asset_id] = (img.width // 2, img.height // 2)
        print(f"[ ok ] {asset_id}: seed {seed}")
    manifest = os.path.join(ROOT, "assets", "manifest.tsv")
    with open(manifest, encoding="utf-8") as fh:
        lines = fh.read().splitlines()
    out = []
    for ln in lines:
        key = ln.split("|")[0]
        if key in sizes:
            w, h = sizes[key]
            ln = f"{key}|res://assets/sprites/{key}.png|{w}x{h}"
        out.append(ln)
    with open(manifest, "w", encoding="utf-8") as fh:
        fh.write("\n".join(out) + "\n")


if __name__ == "__main__":
    main()
