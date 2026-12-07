#!/usr/bin/env python3
"""Giraffe stage: art/raw_giraffe/*.png -> assets/sprites + manifest rows.
neck_giraffe* = giraffe necks (shelves anchored to a screen edge), shelf_giraffe* = plain beams, shelf_giraffe_main = stage slab,
sign_giraffe, wall_giraffe. The tall background goes through clean_tall_bg.py (raw_tall/bg_giraffe_s7.png).
Run: ./.venv-art/bin/python art/clean_giraffe.py, then clean_tall_bg.py bg_giraffe and shelf_surface.py"""
import os

from PIL import Image, ImageEnhance
from rembg import remove

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RAW = os.path.join(ROOT, "art", "raw_giraffe")
OUT = os.path.join(ROOT, "assets", "sprites")
NECK_W = 800
BEAM_W = 700


def cut(name):
    img = remove(Image.open(os.path.join(RAW, name + ".png")).convert("RGB"))
    return img.crop(img.getchannel("A").getbbox())


def save_scaled(img, name, width, rows):
    img = img.resize((width, round(img.height * width / img.width)), Image.LANCZOS)
    img.save(os.path.join(OUT, name + ".png"))
    rows[name] = img.size


def main():
    rows = {}
    for src, dst in (("shelf_giraffe_a", "neck_giraffe"), ("shelf_giraffe_b", "neck_giraffe_2"), ("shelf_giraffe_c", "neck_giraffe_3")):
        save_scaled(cut(src), dst, NECK_W, rows)
    for name in ("shelf_giraffe", "shelf_giraffe_2"):
        save_scaled(cut(name), name, BEAM_W, rows)
    img = Image.open(os.path.join(RAW, "shelf_giraffe_main.png")).convert("RGB")
    w, h = img.size
    img = remove(img.crop((int(w * 0.06), 0, int(w * 0.94), h)))
    save_scaled(img.crop(img.getchannel("A").getbbox()), "shelf_giraffe_main", 1843, rows)
    img = cut("sign_giraffe")
    img.save(os.path.join(OUT, "sign_giraffe.png"))
    rows["sign_giraffe"] = (48, 32)
    img = Image.open(os.path.join(RAW, "wall_giraffe.png")).convert("RGB")
    w, h = img.size
    img = img.crop((int(w * 0.06), int(h * 0.12), int(w * 0.94), int(h * 0.88)))
    img = ImageEnhance.Brightness(img).enhance(0.75)
    img = ImageEnhance.Contrast(img).enhance(1.15)
    img.save(os.path.join(OUT, "wall_giraffe.png"))
    rows["wall_giraffe"] = img.size
    rows["bg_giraffe"] = (352, 768)
    mp = os.path.join(ROOT, "assets", "manifest.tsv")
    lines = [ln for ln in open(mp, encoding="utf-8").read().splitlines() if ln.split("|")[0] not in rows]
    for k, (sw, sh) in rows.items():
        lines.append(f"{k}|res://assets/sprites/{k}.png|{sw}x{sh}")
    open(mp, "w", encoding="utf-8").write("\n".join(lines) + "\n")
    for k, v in rows.items():
        print("[ ok ]", k, v)


if __name__ == "__main__":
    main()
