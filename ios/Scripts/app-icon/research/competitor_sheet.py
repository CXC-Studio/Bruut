"""Competitor icon sheet, grouped by type, plus a 60 px shelf row.

    python3 competitor_sheet.py ICON_DIR OUT.png

ICON_DIR holds fetch_icons.py's output (App Store artwork, already masked
by the App Store). Research only.
"""
import json
import os
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
from sheet import font, wallpaper  # noqa: E402

GROUPS = [
    ("Letter or monogram", ["hevy", "fitbod", "ladder", "jefit", "caliber", "future", "drmuscle", "macrofactor",
                            "peloton", "bevel", "tempo", "gravl", "boostcamp", "runna", "whoop"]),
    ("Wordmark", ["ntc", "freeletics", "sbtd"]),
    ("Abstract symbol", ["oura", "centr", "gentler", "liftoff", "fitness"]),
    ("Pictogram: equipment or figure", ["strong", "alpha", "stronglifts", "rp", "gymbook", "setgraph", "lyfta"]),
    ("Colour field or gradient", ["strava", "athlytic", "sweat", "evolve"]),
]

ICON = 180
CELL_W, CELL_H = 230, 250
PER_ROW = 8
PAD = 40


def load(d, key, size):
    im = Image.open(os.path.join(d, key + ".png")).convert("RGBA")
    return im.resize((size, size), Image.LANCZOS)


def shelf(d, keys, size, dark, width):
    gap = 18
    per = (width - 2 * PAD) // (size + gap)
    rows = (len(keys) + per - 1) // per
    h = rows * (size + gap + 24) + gap
    bg = wallpaper(width, h, dark)
    dr = ImageDraw.Draw(bg)
    f = font(12)
    for i, k in enumerate(keys):
        x = PAD + (i % per) * (size + gap)
        y = gap + (i // per) * (size + gap + 24)
        bg.alpha_composite(load(d, k, size), (x, y))
        dr.text((x, y + size + 4), k[:9], fill=(230, 230, 230) if dark else (40, 40, 40), font=f)
    return bg


def main():
    d, out = sys.argv[1], sys.argv[2]
    names = {k: v["name"] for k, v in json.load(open(os.path.join(d, "found.json")))["found"].items()}
    width = PAD * 2 + PER_ROW * CELL_W
    blocks = []
    for title, keys in GROUPS:
        keys = [k for k in keys if k in names]
        rows = (len(keys) + PER_ROW - 1) // PER_ROW
        b = Image.new("RGBA", (width, 70 + rows * CELL_H), (24, 24, 24, 255))
        dr = ImageDraw.Draw(b)
        dr.text((PAD, 18), f"{title}  ({len(keys)})", fill=(255, 255, 255), font=font(34))
        for i, k in enumerate(keys):
            x = PAD + (i % PER_ROW) * CELL_W
            y = 70 + (i // PER_ROW) * CELL_H
            b.alpha_composite(load(d, k, ICON), (x, y))
            dr.text((x, y + ICON + 8), names[k], fill=(220, 220, 220), font=font(20))
        blocks.append(b)
    allkeys = [k for _, ks in GROUPS for k in ks if k in names]
    head = Image.new("RGBA", (width, 60), (24, 24, 24, 255))
    ImageDraw.Draw(head).text((PAD, 14), "All at 60 px (shelf presence): dark and light wallpaper",
                              fill=(255, 255, 255), font=font(30))
    blocks += [head, shelf(d, allkeys, 60, True, width), shelf(d, allkeys, 60, False, width)]
    sheet = Image.new("RGBA", (width, sum(b.size[1] for b in blocks) + 12 * len(blocks)), (0, 0, 0, 255))
    y = 0
    for b in blocks:
        sheet.alpha_composite(b, (0, y))
        y += b.size[1] + 12
    sheet.convert("RGB").save(out, optimize=True)


if __name__ == "__main__":
    main()
