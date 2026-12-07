#!/usr/bin/env python3
"""Measure where the walkable top surface of every shelf sprite is and store it in assets/manifest.tsv.
Decorations (flowers, mushrooms, pots) stick out above the surface, so the sprite's bbox top is not
where the cat should stand. Surface row = first row whose opaque coverage reaches SURFACE_COVERAGE of
the sprite width. The manifest gets an optional 4th column: surface offset as a fraction of sprite height.
Run after art/clean.py: ./.venv-art/bin/python art/shelf_surface.py
"""
import os

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MANIFEST = os.path.join(ROOT, "assets", "manifest.tsv")
SURFACE_COVERAGE = 0.7
# The cat's paws sink FOOT_SINK (9 px) into the collision top, which suits thick planks but buries the paws in thin shelves.
# These shelves get their surface row lifted by ~5 px of screen height (fraction of the sprite height at a typical width).
LIFT = {"shelf_dollhouse": 0.176, "shelf_street": 0.137, "shelf_street_2": 0.104, "shelf_facade": 0.129,
        "shelf_gutter": 0.192, "shelf_mountain": 0.186, "shelf_forest": 0.158, "shelf_forest_main": 0.0, "shelf_garden": 0.156, "shelf_garden_2": 0.136, "shelf_mushrooms": 0.082, "shelf_mushrooms_2": 0.103, "shelf_giraffe": 0.1, "shelf_giraffe_2": 0.1,
        "shelf_giraffe_main": 0.09, "neck_giraffe": 0.045, "neck_giraffe_2": 0.044, "neck_giraffe_3": 0.048}


def surface_fraction(path):
    alpha = np.asarray(Image.open(path).convert("RGBA"))[:, :, 3] > 40
    coverage = alpha.mean(axis=1)
    rows = np.nonzero(coverage >= SURFACE_COVERAGE)[0]
    return float(rows[0]) / alpha.shape[0] if len(rows) else 0.0


def main():
    out = []
    for line in open(MANIFEST, encoding="utf-8-sig").read().splitlines():
        parts = line.split("|")
        if len(parts) >= 3 and parts[0].startswith(("shelf_", "neck_")) and not line.startswith("#"):
            frac = surface_fraction(os.path.join(ROOT, parts[1].replace("res://", ""))) - LIFT.get(parts[0], 0.0)
            line = "|".join(parts[:3] + [f"{frac:.4f}"])
            print(f"[surface] {parts[0]}: {frac:.3f}")
        out.append(line)
    open(MANIFEST, "w", encoding="utf-8").write("\n".join(out) + "\n")


if __name__ == "__main__":
    main()
