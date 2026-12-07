#!/usr/bin/env python3
"""Playable cats: img2img from the ginger cat so the pose (and the skinning bones, scripts/cat_rig.gd) stay put while the
coat changes. Two pictures per cat: art/raw/cat_<id>_stand.png (the rig texture) and art/raw/cat_<id>_peek.png (dialogs/avatar).
The ginger originals are art/raw/cat_stand.png and art/raw/ui_logo_cat.png.
Usage: gen_cats.py [id ...]   Env: CREATIVITY (default 0.62), SEED, STEPS (see swarm_gen.py)
"""
import base64
import io
import os
import sys

from PIL import Image

import numpy as np
from scipy import ndimage

import swarm_gen as sg

CREATIVITY = float(os.environ.get("CREATIVITY", "0.99"))
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
STYLE = ("children's picture book illustration, soft painterly gouache texture, gentle hand-drawn outlines, warm cozy storybook "
         "light, rich saturated colours, charming and whimsical, no text, no watermark, flat solid pure-black background. ")
STAND = "a cute kitten standing in strict side view facing right, four separate legs, tail up, "
PEEK = "a cute kitten face peeking up from the bottom edge of the image, head and two small paws on a ledge, big friendly eyes, smiling, "
CATS = {
    "midnight": "a sleek short-haired solid glossy jet-black cat with plain solid black pointed ears, golden-yellow eyes, a slim thin tail of plain solid black",
    "pebble": "a short-haired blue-grey tabby cat with dark tabby stripes on the ears and face, white chest and white paws, amber eyes, a slim thin striped tail ending in a white tip",
    "patches": "a short-haired calico cat with large orange, black and white patches, one solid orange ear and one solid black ear, green eyes, a slim tail that is black with a white tip",
    "fjord": "a Norwegian Forest cat with long fluffy white and silver-grey fur, a huge thick bushy feathery plume tail as wide as its body is tall, long fur tufts inside the ears, a thick fluffy ruff on the chest, blue-green eyes",
    # maple = JSON (a tribute to a real cat): NOT made by this script any more; generated on chroma green
    "maple": "a big fluffy brown tabby Maine Coon with large tall ears with lynx-style tufts at the tips, shaggy long fur, a huge very thick bushy plume tail with ringed stripes, amber eyes",
}
# brightness of the grey init picture: img2img keeps the pose, but the ginger colours would bleed through, so the init is
# desaturated and lightened/darkened towards the target coat
# the wall sheet needs the same coat as the stand picture, so it gets its own, more explicit wording
WALL_CATS = {
    "pebble": "a short-haired steel blue-grey tabby kitten, whole body covered in dark blue-grey tabby stripes, striped ears, white chest and white paws, amber eyes, a slim striped tail ending in a white tip",
    "patches": "a short-haired calico kitten: bright orange head and orange patches on the back and sides, grey-black tabby stripes elsewhere, white chest and white paws, one orange ear and one black ear, green eyes, a slim black tail with a white tip",
    "fjord": "a Norwegian Forest kitten with long fluffy pure white and pale silver fur, no stripes, a thick fluffy ruff, ear tufts, blue-green eyes, a huge thick bushy feathery plume tail as wide as the body, fluffy fur everywhere",
    "maple": "a big fluffy dark brown tabby Maine Coon kitten with shaggy long fur, lynx tufts on the ear tips, a tan chest ruff, amber eyes, a huge very thick bushy plume tail with dark rings",
}
TONE = {"midnight": 0.55, "pebble": 1.0, "fjord": 1.3, "patches": 1.0, "maple": 0.9}
SOURCES = {"stand": "art/raw/cat_stand.png", "peek": "art/raw/ui_logo_cat.png", "wall": "art/raw/cat_wall_turn.png"}


def wall_prompt():
    with open(os.path.join(ROOT, "art", "prompts.tsv"), encoding="utf-8") as fh:
        for line in fh:
            if line.startswith("cat_wall_turn|"):
                return line.rstrip("\n").split("|", 2)[2]


# cats with a plume tail: the init picture gets a fatter tail (px of dilation), because img2img keeps the silhouette it is given
FLUFFY_TAIL = {"fjord": 24, "maple": 30}


def fatten_tail(img, radius):
    rgb = np.asarray(img).astype(np.float32)
    mask = rgb.max(axis=2) > 38
    region = np.zeros_like(mask)
    region[:335, :262] = True
    tail = mask & region
    fat = ndimage.binary_dilation(tail, structure=disk(radius))
    fat &= ~mask
    fat &= region
    idx = ndimage.distance_transform_edt(~mask, return_indices=True)[1]
    out = rgb.copy()
    out[fat] = rgb[idx[0][fat], idx[1][fat]]
    return Image.fromarray(out.astype(np.uint8))


def disk(r):
    y, x = np.ogrid[-r:r + 1, -r:r + 1]
    return x * x + y * y <= r * r


def init_image(path, tone, fatten=0):
    src = Image.open(os.path.join(ROOT, path)).convert("RGB")
    if fatten:
        src = fatten_tail(src, fatten)
    grey = src.convert("L").point(lambda v: min(255, int(v * tone))).convert("RGB")
    buf = io.BytesIO()
    grey.save(buf, "PNG")
    return "data:image/png;base64," + base64.b64encode(buf.getvalue()).decode()


def main():
    ids = sys.argv[1:] or list(CATS)
    session = sg.new_session()
    model = sg.resolve_model(session)
    for cat_id in ids:
        for kind, source in SOURCES.items():
            out = os.path.join(ROOT, "art", "raw", f"cat_{cat_id}_{kind}.png")
            if os.path.isfile(out):
                print(f"[skip] {out}")
                continue
            base = {"stand": STAND, "peek": PEEK, "wall": ""}[kind]
            width, height = {"stand": (1024, 768), "peek": (768, 768), "wall": (1024, 1024)}[kind]
            payload = {
                "session_id": session, "images": 1, "model": model, "steps": sg.STEPS, "seed": sg.SEED,
                "prompt": (wall_prompt().replace("orange tabby with white chest and white paws, big green eyes, short fur, thin curled tail", WALL_CATS.get(cat_id, CATS[cat_id])) if kind == "wall" else STYLE + base + CATS[cat_id]), "negative_prompt": sg.NEG,
                "width": width, "height": height,
                "initimage": init_image(source, TONE[cat_id], FLUFFY_TAIL.get(cat_id, 0) if kind == "stand" else 0), "initimagecreativity": CREATIVITY if kind != "peek" else min(CREATIVITY, 0.95),
            }
            data = sg.api("GenerateText2Image", payload)
            if data.get("error"):
                print("error:", data["error"])
                sys.exit(1)
            image = data["images"][0]
            sg.download(image if isinstance(image, str) else image["image"], out)
            print(f"[ ok ] {out}")


if __name__ == "__main__":
    main()
