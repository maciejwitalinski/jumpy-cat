#!/usr/bin/env python3
"""JSON's peek picture (art/raw/cat_maple_peek.png) from two generations, no re-render of the cat itself:
  - base: art/raw/cat_maple_peek_base.png (crisp; but its white muzzle is a featureless blob and its ledge is grey)
  - only the DARK LINES of the muzzle (mouth, philtrum) are taken from art/raw/cat_maple_peek_lines.png (an img2img of the base that drew them):
    darkness relative to the local median, applied to the base's white muzzle
  - the grey ledge is removed (painted green = keyed out): in a dialog the paws rest on the panel's own frame
Run: ./.venv-art/bin/python art/json_peek_fix.py && ./.venv-art/bin/python art/cut_cats.py peek
"""
import os

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RAW = os.path.join(ROOT, "art", "raw")
GREEN = np.array([0.0, 235.0, 70.0])
LEDGE_TOP = 547


def main():
    base = np.asarray(Image.open(os.path.join(RAW, "cat_maple_peek_base.png")).convert("RGB")).astype(np.float32)
    lines = np.asarray(Image.open(os.path.join(RAW, "cat_maple_peek_lines.png")).convert("RGB")).astype(np.float32)
    # muzzle = the white blob under the nose
    white = base.min(axis=2) > 200
    labels, _ = ndimage.label(white)
    muzzle = ndimage.binary_erosion(labels == labels[470, 384], iterations=3)
    muzzle = ndimage.gaussian_filter(muzzle.astype(np.float32), 2.0)
    lum = lines.mean(axis=2)
    dark = np.clip(ndimage.median_filter(lum, 21) - lum - 12.0, 0.0, None)  # thin dark strokes only
    dark = ndimage.gaussian_filter(dark, 0.6) * muzzle
    out = base - np.clip(dark * 1.6, 0, 200)[..., None] * np.array([1.0, 1.0, 0.95])
    # ledge: grey below the top edge that is not a white paw
    yy = np.arange(base.shape[0])[:, None]
    blum = base.mean(axis=2)
    # the white paws overlap the ledge. Paw column ranges come from the band just below the ledge top (only the paws are
    # bright there; the chin fur ends at the ledge); in each range every row is filled between its outermost paw pixels,
    # so the dark gaps between the toes are kept (keyed out, the frame showed through them)
    cols = ndimage.binary_dilation((blum[LEDGE_TOP + 8:LEDGE_TOP + 24] > 120).any(axis=0), iterations=6)
    ranges, n = ndimage.label(cols)
    paws = np.zeros_like(blum, dtype=bool)
    for k in range(1, n + 1):
        xs_range = np.nonzero(ranges == k)[0]
        x0, x1 = xs_range[0], xs_range[-1] + 1
        if (blum[LEDGE_TOP + 15, x0:x1] > 120).sum() < 20:  # chin fur ends at the ledge, a paw reaches well below it
            continue
        for y in range(LEDGE_TOP - 10, blum.shape[0]):
            xs = np.nonzero(blum[y, x0:x1] > 115)[0]
            if len(xs) >= 3:
                paws[y, x0 + xs[0]:x0 + xs[-1] + 1] = True
    paws = ndimage.binary_opening(paws, iterations=1)
    ledge = (yy >= LEDGE_TOP) & ~paws
    # the drawn ledge is removed (painted chroma green, so cut_cats keys it out): the paws rest on the dialog's real frame,
    # a recoloured ledge always looked off against the wooden frame
    out[ledge] = GREEN
    Image.fromarray(np.clip(out, 0, 255).astype(np.uint8)).save(os.path.join(ROOT, "art", "raw", "cat_maple_peek.png"))


if __name__ == "__main__":
    main()
