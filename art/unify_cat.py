#!/usr/bin/env python3
"""Unify cat animation frames so they play without jitter.
Per animation (cat_walk, cat_run, cat_idle, cat_pose): same canvas size, lowest opaque row
(paws) on one baseline, horizontal centre of alpha mass on one pivot. Pads only, never scales.
Run after art/clean.py: ./.venv-art/bin/python art/unify_cat.py
"""
import glob
import os
import re
from collections import defaultdict

import numpy as np
from PIL import Image

OUT_DIR = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "sprites")
MARGIN = 8
AIRBORNE = {"cat_wall"}  # no ground contact: align by alpha-mass centre in both axes


def group_frames():
    groups = defaultdict(list)
    for path in glob.glob(os.path.join(OUT_DIR, "cat_*_[0-9]*.png")):
        m = re.match(r"(cat_[a-z]+)_(\d+)\.png$", os.path.basename(path))
        if m:
            groups[m.group(1)].append((int(m.group(2)), path))
    return {k: [p for _, p in sorted(v)] for k, v in groups.items()}


def unify(paths, airborne=False):
    imgs = [Image.open(p).convert("RGBA") for p in paths]
    imgs = [im.crop(im.getchannel("A").point(lambda v: 255 if v > 16 else 0).getbbox()) for im in imgs]  # trim: idempotent reruns
    info = []
    for im in imgs:
        a = np.asarray(im.getchannel("A")) > 16
        ys, xs = np.nonzero(a)
        # baseline (rows above feet; mass centre y when airborne), pivot x
        info.append((int(ys.mean()) if airborne else int(ys.max()) + 1, float(xs.mean())))
    above = max(b for b, _ in info)
    below = max(im.height - b for im, (b, _) in zip(imgs, info))
    left = max(cx for _, cx in info)
    right = max(im.width - cx for im, (_, cx) in zip(imgs, info))
    cw, ch = int(left + right) + 2 * MARGIN, above + below + 2 * MARGIN
    for im, (b, cx), path in zip(imgs, info, paths):
        canvas = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
        canvas.paste(im, (int(round(MARGIN + left - cx)), MARGIN + above - b))
        canvas.save(path)
    return cw, ch, above + MARGIN


def main():
    for name, paths in sorted(group_frames().items()):
        cw, ch, base = unify(paths, name in AIRBORNE)
        print(f"[unify] {name}: {len(paths)} frames, canvas {cw}x{ch}, baseline y={base}")


if __name__ == "__main__":
    main()
