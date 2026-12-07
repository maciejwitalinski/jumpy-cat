#!/usr/bin/env python3
"""Lekko rozmywa sprite'y z Qwena, żeby usunąć drobną siatkę/tkaninę (artefakt VAE).
Alpha-aware: kolory rozmywane premultiplied, alfa zostaje bez zmian (brak ciemnej obwódki,
sylwetka się nie przesuwa). Pomija bg_* (rozmywane już w clean_*). Idempotentne NIE jest -
uruchamiaj raz na świeżych assetach (oryginały: git checkout assets/sprites).
Użycie: python3 art/soften.py [--sigma 0.8] [--dry]"""
import sys, glob, os
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

SIGMA = float(sys.argv[sys.argv.index("--sigma") + 1]) if "--sigma" in sys.argv else 0.8
DRY = "--dry" in sys.argv

def soften(im, s):
    a = np.asarray(im.convert("RGBA"), np.float64)
    al = a[..., 3:4] / 255.0
    pm = a[..., :3] * al
    pm = np.stack([gaussian_filter(pm[..., c], s) for c in range(3)], -1)
    wa = gaussian_filter(al[..., 0], s)[..., None]
    rgb = np.where(wa > 1e-4, pm / np.maximum(wa, 1e-4), a[..., :3])
    out = np.concatenate([np.clip(rgb, 0, 255), a[..., 3:4]], -1)
    return Image.fromarray((out + 0.5).astype("uint8"), "RGBA")

for p in sorted(glob.glob("assets/sprites/*.png")):
    n = os.path.basename(p)
    if n.startswith("bg_"):
        continue
    im = Image.open(p)
    w, h = im.size
    if max(w, h) < 100:          # drobne znaki: bez zmian
        continue
    s = SIGMA * (0.75 if max(w, h) < 400 else 1.0)
    print(n, im.size, "sigma", round(s, 2))
    if not DRY:
        soften(im, s).save(p)
