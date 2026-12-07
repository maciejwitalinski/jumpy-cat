#!/usr/bin/env python3
"""Cut every playable cat (art/gen_cats.py raws; the ginger originals are the reference) into game assets:
  catmesh_<id>.png    skinned body texture (scripts/cat_rig.gd). Every cat is cut with the SAME box (the ginger bbox + MARGIN on each
                      side), so the bone coordinates stay valid; the rig's PAD is 16 + MARGIN.
  cat_peek_<id>.png   head and paws over a ledge (dialogs), same scale/box for all cats
  cat_face_<id>.png   square portrait for avatars
  cat_wall_<id>_<n>.png  wall bounce frames (split from the sheet, unified, scaled to the ginger canvas height)
and registers them in assets/manifest.tsv.   Run: ./.venv-art/bin/python art/cut_cats.py
"""
import os
import shutil
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
ROOT = os.path.dirname(HERE)
RAW = os.path.join(ROOT, "art", "raw")
OUT = os.path.join(ROOT, "assets", "sprites")
MANIFEST = os.path.join(ROOT, "assets", "manifest.tsv")

OWN_BOX = {"marmalade", "pebble", "fjord", "maple"}  # text-to-image cats: own proportions, so own crop box and own bone coordinates (scripts/cat_rig.gd CAT_RIGS)
IDS = ["marmalade", "pebble", "fjord", "maple"]
PAD = 16
MARGIN = 60  # extra room around the ginger box for tufts and plumes
BLACK = {"midnight": 26}
DEFAULT_BLACK = 38
# cats generated on a chroma-green background (dark fur on black got keyed out: the old Biscuit had a hole in its back)
CHROMA = {"maple"}
CHROMA_LEVEL = 50  # green minus max(red, blue) above this is background
DESPILL_BAND = 10  # px inside the edge where the green fringe is pulled back to grey
GAMMA = {"midnight": 2.2}  # the grey init picture makes a "black" cat come out grey; a curve darkens the fur and keeps eyes bright


def tone(rgb, cat_id):
    g = GAMMA.get(cat_id)
    return rgb if g is None else 255.0 * np.power(rgb / 255.0, g)
TRANSFER = ("pebble",)  # wall sheets whose colours drift from the stand picture get its per-channel mean/std


def match_colours(rgb, solid, cat_id):
    ref = np.asarray(Image.open(os.path.join(OUT, f"catmesh_{cat_id}.png")).convert("RGBA")).astype(np.float32)
    ref = ref[ref[..., 3] > 250][:, :3]
    src = rgb[solid]
    out = (rgb - src.mean(axis=0)) / (src.std(axis=0) + 1e-3) * ref.std(axis=0) + ref.mean(axis=0)
    return np.clip(out, 0, 255)


FLATTEN = {}  # the sheet draws tabby stripes on a cat that has none: light greys are pulled towards white, dark outlines stay


def flatten(rgb, k):
    lum = rgb.mean(axis=2, keepdims=True)
    w = np.clip((lum - 110.0) / 50.0, 0.0, 1.0)  # 0 on outlines/eyes, 1 on fur
    soft = np.dstack([ndimage.gaussian_filter(rgb[..., c], 9) for c in range(3)])  # smears the stripes into plain shading
    out = rgb + (soft - rgb) * w
    return out + (255.0 - (255.0 - out) * k - out) * w


PEEK_WIDTH = 400
PEEK_KEEP = 0.69  # the ledge below this fraction of the (ginger) picture is dropped
PEEK_MARGIN = 40
FACE_BOX = (90, 120, 680, 710)
WALL_SPEC = {"cols": 3, "rows": 2, "frames": [f"cat_wall_{i}" for i in range(6)]}


def raw_path(cat_id, kind):
    if cat_id == "marmalade":
        if kind == "stand":  # the storybook (toon) Marmalade; cat_stand.png is the old realistic one, kept as the box reference
            return os.path.join(RAW, "cat_marmalade_stand.png")
        return os.path.join(RAW, {"stand": "cat_stand.png", "peek": "ui_logo_cat.png", "wall": "cat_wall_turn.png"}[kind])
    return os.path.join(RAW, f"cat_{cat_id}_{kind}.png")


def raw_solid(rgb, cat_id, level):
    if cat_id in CHROMA:
        return rgb[..., 1] - np.maximum(rgb[..., 0], rgb[..., 2]) < CHROMA_LEVEL
    return rgb.max(axis=2) > level


def despill(rgb, solid, cat_id):
    if cat_id not in CHROMA:
        return rgb
    # the cat is grey and white: near the edge every tint (green, or teal where the fur mixes with it) is spill, so it is desaturated
    band = solid & ~ndimage.binary_erosion(solid, iterations=DESPILL_BAND)
    lum = (rgb[..., 0] * 0.3 + np.minimum(rgb[..., 1], np.maximum(rgb[..., 0], rgb[..., 2])) * 0.55 + rgb[..., 2] * 0.15)[..., None]
    grey = lum + (rgb - lum) * 0.15
    out = np.where(band[..., None], grey, rgb)
    # spill inside the silhouette too (shaded fur in a curled tail): green may only exceed red/blue a little (keeps green-gold eyes)
    out[..., 1] = np.minimum(out[..., 1], np.maximum(out[..., 0], out[..., 2]) + 25.0)
    return out


def key_mask(rgb, level, erode, cat_id=""):
    solid = raw_solid(rgb, cat_id, level)
    solid = ndimage.binary_opening(solid, iterations=2)
    solid = ndimage.binary_fill_holes(solid)
    labels, n = ndimage.label(solid)
    sizes = ndimage.sum(solid, labels, range(1, n + 1))
    solid = labels == (int(np.argmax(sizes)) + 1)
    if cat_id in CHROMA:  # a pocket of green between two legs is background, not a hole in the fur
        solid &= raw_solid(rgb, cat_id, level)
    return ndimage.binary_erosion(solid, iterations=erode) if erode else solid


def stand_rgba(cat_id, path=None):
    rgb = np.asarray(Image.open(path or raw_path(cat_id, "stand")).convert("RGB")).astype(np.float32)
    solid = key_mask(rgb, BLACK.get(cat_id, DEFAULT_BLACK), 2, cat_id)
    rgb = despill(rgb, solid, cat_id)
    soft = ndimage.gaussian_filter(solid.astype(np.float32), 1.0)
    filled = ndimage.distance_transform_edt(~solid, return_indices=True)[1]
    rgb = tone(rgb[filled[0], filled[1]], cat_id)
    return Image.fromarray(np.dstack([rgb, soft * 255.0]).astype(np.uint8), "RGBA")


def cut_stand():
    ref_box = stand_rgba("marmalade", os.path.join(RAW, "cat_stand.png")).getchannel("A").getbbox()  # old ginger: box of the img2img cats
    ginger_box = (ref_box[0] - MARGIN, ref_box[1] - MARGIN, ref_box[2] + MARGIN, ref_box[3] + MARGIN)
    sizes = {}
    for cat_id in IDS:
        im = stand_rgba(cat_id)
        if cat_id in OWN_BOX:
            own = im.getchannel("A").getbbox()
            box = (own[0] - MARGIN, own[1] - MARGIN, own[2] + MARGIN, own[3] + MARGIN)
            print(f"{cat_id} bbox {own}")
        else:
            box = ginger_box
        cropped = Image.new("RGBA", (box[2] - box[0], box[3] - box[1]), (0, 0, 0, 0))
        cropped.paste(im.crop(box), (0, 0))
        padded = Image.new("RGBA", (cropped.width + 2 * PAD, cropped.height + 2 * PAD), (0, 0, 0, 0))
        padded.paste(cropped, (PAD, PAD))
        padded.save(os.path.join(OUT, f"catmesh_{cat_id}.png"))
        sizes[f"catmesh_{cat_id}"] = padded.size
    return sizes


def peek_rgba(cat_id):
    rgb = np.asarray(Image.open(raw_path(cat_id, "peek")).convert("RGB")).astype(np.float32)
    solid = raw_solid(rgb, cat_id, BLACK.get(cat_id, 36))
    solid = ndimage.binary_opening(solid, iterations=2)
    solid = ndimage.binary_fill_holes(solid)
    rgb = despill(rgb, solid, cat_id)
    labels, n = ndimage.label(solid)
    sizes = ndimage.sum(solid, labels, range(1, n + 1))
    solid = labels == (int(np.argmax(sizes)) + 1)
    alpha = ndimage.gaussian_filter(solid.astype(np.float32), 0.8)
    return Image.fromarray(np.dstack([tone(rgb, cat_id), alpha * 255.0]).astype(np.uint8), "RGBA")


def cut_peek():
    ref = peek_rgba("marmalade")
    x0, y0, x1, y1 = ref.getchannel("A").point(lambda a: 255 if a > 40 else 0).getbbox()
    keep_bottom = y0 + round((y1 - y0) * PEEK_KEEP)
    box = (max(0, x0 - PEEK_MARGIN), max(0, y0 - PEEK_MARGIN), min(ref.width, x1 + PEEK_MARGIN), keep_bottom)
    scale = PEEK_WIDTH / (x1 - x0)
    sizes = {}
    for cat_id in IDS:
        im = peek_rgba(cat_id).crop(box)
        im = im.resize((round(im.width * scale), round(im.height * scale)), Image.LANCZOS)
        im.save(os.path.join(OUT, f"cat_peek_{cat_id}.png"))
        sizes[f"cat_peek_{cat_id}"] = im.size
        face = peek_rgba(cat_id).crop(FACE_BOX).resize((128, 128), Image.LANCZOS)
        face.save(os.path.join(OUT, f"cat_face_{cat_id}.png"))
        sizes[f"cat_face_{cat_id}"] = face.size
    return sizes


def cut_wall():
    import clean  # rembg is not needed here: the sheets are keyed by brightness
    import unify_cat

    sizes = {}
    ref_h = None
    for cat_id in IDS:
        out_ids = [f"cat_wall_{cat_id}_{i}" for i in range(6)]
        paths = [os.path.join(OUT, f"{i}.png") for i in out_ids]
        if cat_id == "marmalade":
            for i, path in enumerate(paths):
                shutil.copy(os.path.join(OUT, f"cat_wall_{i}.png"), path)
            ref_h = Image.open(paths[0]).height
        else:
            rgb = np.asarray(Image.open(raw_path(cat_id, "wall")).convert("RGB")).astype(np.float32)
            solid = ndimage.binary_opening(raw_solid(rgb, cat_id, BLACK.get(cat_id, 36)), iterations=2)
            solid = ndimage.binary_fill_holes(solid)
            rgb = despill(rgb, solid, cat_id)
            alpha = ndimage.gaussian_filter(solid.astype(np.float32), 0.8)
            if cat_id in FLATTEN:
                rgb = flatten(rgb, FLATTEN[cat_id])
            if cat_id in TRANSFER:
                rgb = match_colours(rgb, solid, cat_id)
            cut = Image.fromarray(np.dstack([tone(rgb, cat_id), alpha * 255.0]).astype(np.uint8), "RGBA")
            frames = clean._split_sheet(cut, {"cols": 3, "rows": 2, "frames": out_ids})
            if len(frames) != 6:
                print(f"[warn] {cat_id}: {len(frames)}/6 wall frames")
            for frame_id, frame in frames:
                frame.save(os.path.join(OUT, f"{frame_id}.png"))
            unify_cat.unify(paths, airborne=True)
            ch = Image.open(paths[0]).height
            k = ref_h / ch
            for path in paths:
                im = Image.open(path)
                im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS).save(path)
        for frame_id, path in zip(out_ids, paths):
            sizes[frame_id] = Image.open(path).size
    return sizes


def write_manifest(sizes):
    with open(MANIFEST, encoding="utf-8") as fh:
        lines = [ln.rstrip("\n") for ln in fh]
    lines = [ln for ln in lines if ln.split("|")[0] not in sizes]
    for asset_id, (w, h) in sizes.items():
        lines.append(f"{asset_id}|res://assets/sprites/{asset_id}.png|{w}x{h}")
    with open(MANIFEST, "w", encoding="utf-8") as fh:
        fh.write("\n".join(lines) + "\n")


def main():
    only = set(sys.argv[1:])
    sizes = {}
    if not only or "stand" in only:
        sizes.update(cut_stand())
    if not only or "peek" in only:
        sizes.update(cut_peek())
    if not only or "wall" in only:
        sizes.update(cut_wall())
    write_manifest(sizes)
    for asset_id, size in sizes.items():
        print(f"[ ok ] {asset_id}: {size}")


if __name__ == "__main__":
    main()
