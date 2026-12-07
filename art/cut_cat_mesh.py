#!/usr/bin/env python3
"""Cut art/raw/cat_stand.png (one standing cat on solid black, side view, facing right) into assets/sprites/catmesh.png, the
texture of the skinned cat (scripts/cat_rig.gd). The alpha edge is eroded and softened to drop the grey cut-out halo.
Run: ./.venv-art/bin/python art/cut_cat_mesh.py"""
import os

import numpy as np
from PIL import Image
from scipy import ndimage

PAD = 16  # transparent margin, so the skinned mesh can extend past the silhouette (scripts/cat_rig.gd PAD)
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


BLACK_LEVEL = 38  # brightest channel at or below this counts as the plain black background


def main():
    image = Image.open(os.path.join(ROOT, "art", "raw", "cat_stand.png")).convert("RGB")
    rgb = np.asarray(image).astype(np.float32)
    # the cat is generated on solid black, so key on brightness (rembg tore the pale far legs into pieces)
    mask = rgb.max(axis=2) > BLACK_LEVEL
    mask = ndimage.binary_opening(mask, iterations=2)
    mask = ndimage.binary_fill_holes(mask)
    labels, n = ndimage.label(mask)
    sizes = ndimage.sum(mask, labels, range(1, n + 1))
    solid = ndimage.binary_erosion(labels == (int(np.argmax(sizes)) + 1), iterations=2)
    soft = ndimage.gaussian_filter(solid.astype(np.float32), 1.0)
    # pull colour from the interior into the rim so no dark halo from the black background bleeds through
    filled = ndimage.distance_transform_edt(~solid, return_indices=True)[1]
    rgb = rgb[filled[0], filled[1]]
    out = Image.fromarray(np.dstack([rgb, soft * 255.0]).astype(np.uint8), "RGBA")
    out = out.crop(out.getchannel("A").getbbox())
    padded = Image.new("RGBA", (out.width + 2 * PAD, out.height + 2 * PAD), (0, 0, 0, 0))
    padded.paste(out, (PAD, PAD))
    out = padded
    out.save(os.path.join(ROOT, "assets", "sprites", "catmesh.png"))
    print("catmesh", out.size)


if __name__ == "__main__":
    main()
