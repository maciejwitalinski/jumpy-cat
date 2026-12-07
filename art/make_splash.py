#!/usr/bin/env python3
"""Splash: art/raw_splash/splash_s_green.png (1080x1920) + wooden title plaque (art/raw/ui_topbar.png) + Fredoka text -> assets/splash.png.
Run: python3 art/make_splash.py [title]"""
import os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
from scipy import ndimage

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TITLE = sys.argv[1] if len(sys.argv) > 1 else "Jumpy Cat"
INK = (84, 48, 20)
ORANGE = (237, 125, 26)
W, H = 1080, 1920
PLAQUE_W, PLAQUE_H, TOP, CAP = 940, 190, 46, 215

bg = Image.open(os.path.join(ROOT, "art/raw_splash/splash_s_green.png")).convert("RGBA").resize((W, H), Image.LANCZOS)

# plaque: key black like clean_ui.py, crop, scale to PLAQUE_H, 9-slice horizontally (caps keep daisies undistorted)
rgb = np.asarray(Image.open(os.path.join(ROOT, "art/raw/ui_topbar.png")).convert("RGB")).astype(np.float32)
solid = ndimage.binary_fill_holes(ndimage.binary_opening(rgb.max(axis=2) > 36, iterations=2))
labels, n = ndimage.label(solid)
if n > 1:
    solid = labels == (1 + int(np.argmax(ndimage.sum(solid, labels, range(1, n + 1)))))
alpha = ndimage.gaussian_filter(solid.astype(np.float32), 0.8)
bar = Image.fromarray(np.dstack([rgb, alpha * 255]).astype(np.uint8), "RGBA")
bar = bar.crop(bar.getchannel("A").point(lambda a: 255 if a > 40 else 0).getbbox())
bar = bar.resize((round(bar.width * PLAQUE_H / bar.height), PLAQUE_H), Image.LANCZOS)
mid_w = PLAQUE_W - 2 * CAP
cx = bar.width // 2
plaque = Image.new("RGBA", (PLAQUE_W, PLAQUE_H))
plaque.paste(bar.crop((0, 0, CAP, PLAQUE_H)), (0, 0))
plaque.paste(bar.crop((cx - mid_w // 2, 0, cx + mid_w // 2, PLAQUE_H)), (CAP, 0))
plaque.paste(bar.crop((bar.width - CAP, 0, bar.width, PLAQUE_H)), (PLAQUE_W - CAP, 0))
px = (W - PLAQUE_W) // 2

# soft shadow under the plaque
sh = Image.new("RGBA", (W, H), (0, 0, 0, 0))
sh.paste((90, 50, 30, 110), (px, TOP + 14), plaque.getchannel("A"))
bg = Image.alpha_composite(bg, sh.filter(ImageFilter.GaussianBlur(10)))
bg.alpha_composite(plaque, (px, TOP))

# title
font = ImageFont.truetype(os.path.join(ROOT, "assets/fonts/Fredoka.ttf"), 112)
try:
    font.set_variation_by_name("Bold")
except Exception as e:
    print("variation:", e)
d = ImageDraw.Draw(bg)
cxm, cym = W // 2, TOP + PLAQUE_H // 2 + 2
d.text((cxm, cym + 5), TITLE, font=font, anchor="mm", fill=(255, 255, 255, 0), stroke_width=0)
d.text((cxm, cym), TITLE, font=font, anchor="mm", fill=ORANGE, stroke_width=7, stroke_fill=INK)
bg.convert("RGB").save(os.path.join(ROOT, "assets/splash.png"))
print("ok")
