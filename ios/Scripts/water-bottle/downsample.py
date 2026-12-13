"""Downsample the 2160 px shell renders to @3x/@2x, premultiplied, and
optimise the PNGs. Usage: python3 downsample.py <dir>"""
import sys
from PIL import Image

d = sys.argv[1]
names = {"back": "WaterBottleBack", "front": "WaterBottleFront"}
for m, name in names.items():
    im = Image.open(f"{d}/raw_{m}.png").convert("RGBA")
    # resize in premultiplied space so edges don't pick up dark fringes
    pm = im.convert("RGBa")
    for scale, h in (("3x", 1080), ("2x", 720)):
        w = h * 100 // 240
        out = pm.resize((w, h), Image.LANCZOS).convert("RGBA")
        out.save(f"{d}/{name}@{scale}.png", optimize=True)
        print(name, scale, out.size)
