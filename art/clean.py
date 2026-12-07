#!/usr/bin/env python3
"""Cleanup generated assets: remove the flat black background (rembg) and write final
sprites to assets/sprites/<id>.png per assets/manifest.tsv (id|path|target size).
Sprite sheets (SHEET_SPECS) are additionally split into individual frames saved as
assets/sprites/<frame_id>.png. Raw generations stay in art/raw/ (gitignored).
Run: ./.venv-art/bin/python art/clean.py [id ...]   (ids limit the run to those raw assets/sheets)
"""
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage
from rembg import remove

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MANIFEST = os.path.join(ROOT, "assets", "manifest.tsv")
RAW_DIR = os.path.join(ROOT, "art", "raw")
OUT_DIR = os.path.join(ROOT, "assets", "sprites")

SHEET_SPECS = {
    "cat_walk_cycle": {"cols": 3, "rows": 3, "frames": [f"cat_walk_{i}" for i in range(9)]},
    "cat_run_cycle": {"cols": 4, "rows": 4, "frames": [f"cat_run_{i}" for i in range(16)]},
    "cat_poses": {"cols": 2, "rows": 2, "frames": [f"cat_pose_{i}" for i in range(4)]},
    "cat_wall_turn": {"cols": 3, "rows": 2, "frames": [f"cat_wall_{i}" for i in range(6)]},
    "cat_idle_cycle": {"cols": 2, "rows": 2, "frames": [f"cat_idle_{i}" for i in range(4)]},
}
FRAME_IDS = {frame for spec in SHEET_SPECS.values() for frame in spec["frames"]}


def _bands(on, min_gap, min_size):
    bands = []
    start = -1
    last = -1
    gap = 0
    for i, v in enumerate(on):
        if v:
            if start < 0:
                start = i
            last = i
            gap = 0
        elif start >= 0:
            gap += 1
            if gap > min_gap:
                bands.append((start, last + 1))
                start = -1
    if start >= 0:
        bands.append((start, last + 1))
    return [(s, e) for s, e in bands if e - s >= min_size]


def _column_cells(sub, cols):
    """Split one row of a sheet into `cols` x-ranges by grouping connected blobs: the `cols` biggest
    blobs anchor the frames, every smaller fragment (a boot, a mitten) joins the nearest anchor."""
    labels, n = ndimage.label(ndimage.binary_dilation(sub, iterations=3))
    boxes = ndimage.find_objects(labels)
    areas = ndimage.sum(sub, labels, range(1, n + 1))
    anchors = sorted(np.argsort(areas)[::-1][:cols])
    if len(anchors) != cols:
        return []
    groups = [[boxes[i][1].start, boxes[i][1].stop] for i in anchors]
    centres = [(g[0] + g[1]) / 2 for g in groups]
    for i, box in enumerate(boxes):
        if i in anchors:
            continue
        c = (box[1].start + box[1].stop) / 2
        g = groups[min(range(cols), key=lambda k: abs(centres[k] - c))]
        g[0], g[1] = min(g[0], box[1].start), max(g[1], box[1].stop)
    return sorted((g[0], g[1]) for g in groups)


def _split_sheet(cut, spec):
    bbox = cut.getchannel("A").getbbox()
    if bbox is None:
        return []
    cut = cut.crop(bbox)
    mask = np.asarray(cut.getchannel("A"), dtype=np.uint8) > 16
    h, w = mask.shape
    cols, rows = spec["cols"], spec["rows"]
    min_gap = max(8, int(min(h, w) * 0.03))
    row_bands = _bands(mask.any(axis=1), min_gap, max(24, int(h * 0.08)))
    if len(row_bands) != rows:
        row_bands = [(r * h // rows, (r + 1) * h // rows) for r in range(rows)]
    cells = []
    for y0, y1 in row_bands:
        sub = mask[y0:y1, :]
        col_bands = _column_cells(sub, cols)
        if not col_bands:  # frames touch: fall back to equal columns
            xs = np.where(sub.any(axis=0))[0]
            if xs.size == 0:
                continue
            x_lo, x_hi = int(xs[0]), int(xs[-1]) + 1
            step = (x_hi - x_lo) // cols
            col_bands = [(x_lo + i * step, x_lo + (i + 1) * step if i < cols - 1 else x_hi) for i in range(cols)]
        cells.extend((x0, y0, x1, y1) for x0, x1 in col_bands)
    frames = []
    for (x0, y0, x1, y1), frame_id in zip(cells, spec["frames"]):
        region = cut.crop((x0, y0, x1, y1))
        tight = region.getchannel("A").getbbox()
        if tight is None:
            print(f"[warn] {frame_id}: empty cell in sheet", file=sys.stderr)
            continue
        frames.append((frame_id, region.crop(tight)))
    return frames


# Backgrounds are blurred, desaturated and dimmed so the cat and shelves stay readable on top.
BG_BLUR = 3
BG_SATURATION = 0.6
BG_BRIGHTNESS = 0.72


def _calm_background(img):
    from PIL import ImageEnhance, ImageFilter
    img = img.filter(ImageFilter.GaussianBlur(BG_BLUR))
    img = ImageEnhance.Color(img).enhance(BG_SATURATION)
    return ImageEnhance.Brightness(img).enhance(BG_BRIGHTNESS)


def process_sheets(only):
    for sheet_id, spec in SHEET_SPECS.items():
        if only and sheet_id not in only:
            continue
        raw = os.path.join(RAW_DIR, f"{sheet_id}.png")
        if not os.path.isfile(raw):
            print(f"[skip] {sheet_id}: no raw sheet {raw}")
            continue
        img = Image.open(raw)
        cut = remove(img)
        frames = _split_sheet(cut, spec)
        for frame_id, frame in frames:
            out = os.path.join(OUT_DIR, f"{frame_id}.png")
            frame.save(out)
            print(f"[ ok ] {frame_id}: {frame.size} (split from {sheet_id})")
        print(f"[sheet] {sheet_id}: {len(frames)}/{len(spec['frames'])} frames")


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    only = set(sys.argv[1:])
    process_sheets(only)
    if only and only <= set(SHEET_SPECS):
        return
    n = 0
    with open(MANIFEST, encoding="utf-8-sig") as fh:
        for line in fh:
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            parts = line.split("|")
            if len(parts) != 3:
                continue
            asset_id, rel_path, target = parts
            if asset_id in FRAME_IDS or (only and asset_id not in only):
                continue
            raw = os.path.join(RAW_DIR, f"{asset_id}.png")
            if not os.path.isfile(raw):
                print(f"[skip] {asset_id}: no raw file {raw}", file=sys.stderr)
                continue
            img = Image.open(raw)
            if asset_id.startswith("bg_"):
                cut = _calm_background(img.convert("RGB"))  # full frame, no cutout
            else:
                cut = remove(img)
                box = cut.getchannel("A").getbbox()
                if box:
                    cut = cut.crop(box)
            out = os.path.join(ROOT, rel_path.replace("res://", ""))
            os.makedirs(os.path.dirname(out), exist_ok=True)
            cut.save(out)
            if cut.mode != "RGBA":
                print(f"[ ok ] {asset_id}: {img.size} (background, kept whole)")
                n += 1
                continue
            alpha = cut.getchannel("A")
            transparent = sum(alpha.get_flattened_data()) / (alpha.width * alpha.height * 255)
            print(f"[ ok ] {asset_id}: {img.size} -> {cut.size}, {100 * transparent:.0f}% transparent")
            n += 1
    print(f"done: {n} sprites written to assets/sprites/")


if __name__ == "__main__":
    main()
