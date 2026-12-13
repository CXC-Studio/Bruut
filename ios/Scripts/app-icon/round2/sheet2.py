"""Round 2 sheet: each concept at 1024, 180 and 60 px under the iOS mask on
dark and light wallpaper, then a shelf test: each concept at 60 px in a row
of the strongest competitors' real icons.

    python3 sheet2.py CONCEPT_DIR COMPETITOR_DIR OUT.png
"""
import os
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, ".."))
sys.path.insert(0, HERE)
from flat import CONCEPTS  # noqa: E402
from sheet import cell, font, mask, wallpaper  # noqa: E402

RIVALS = ["strava", "hevy", "ladder", "peloton", "oura", "liftoff", "fitbod", "strong", "macrofactor"]


def masked(im, size):
    ic = im.convert("RGBA").resize((size, size), Image.LANCZOS)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.paste(ic, (0, 0), mask(size))
    return out


def shelf(cdir, rdir, width, dark):
    s, gap, row_h = 60, 26, 92
    h = len(CONCEPTS) * row_h + 30
    bg = wallpaper(width, h, dark)
    d = ImageDraw.Draw(bg)
    ink = (235, 235, 235) if dark else (30, 30, 30)
    rivals = [Image.open(os.path.join(rdir, k + ".png")).convert("RGBA").resize((s, s), Image.LANCZOS) for k in RIVALS]
    for i, (num, _title, _fn) in enumerate(CONCEPTS):
        y = 20 + i * row_h
        d.text((24, y + 18), num, fill=ink, font=font(24))
        x = 80
        row = rivals[:4] + [masked(Image.open(os.path.join(cdir, num + ".png")), s)] + rivals[4:]
        for j, ic in enumerate(row):
            bg.alpha_composite(ic, (x, y))
            if j == 4:
                d.rectangle((x - 5, y - 5, x + s + 4, y + s + 4), outline=(255, 107, 74), width=2)
            x += s + gap
    return bg


def main():
    cdir, rdir, out = sys.argv[1:4]
    cells = [cell(f"{num}  {title}", Image.open(os.path.join(cdir, num + ".png"))) for num, title, _ in CONCEPTS]
    cols, gap = 3, 24
    cw, ch = cells[0].size
    rows = (len(cells) + cols - 1) // cols
    width = cols * cw + (cols + 1) * gap
    top = rows * ch + (rows + 1) * gap
    half = (width - 3 * gap) // 2
    sh_dark = shelf(cdir, rdir, half, True)
    sh_light = shelf(cdir, rdir, half, False)
    head = 80
    sheet = Image.new("RGBA", (width, top + head + sh_dark.size[1] + gap), (0, 0, 0, 255))
    for i, c in enumerate(cells):
        sheet.alpha_composite(c, (gap + (i % cols) * (cw + gap), gap + (i // cols) * (ch + gap)))
    ImageDraw.Draw(sheet).text(
        (gap, top + 18),
        "Shelf test at 60 px: each concept (outlined) between Strava, Hevy, Ladder, Peloton | Oura, Liftoff, Fitbod, Strong, MacroFactor",
        fill=(255, 255, 255), font=font(36))
    sheet.alpha_composite(sh_dark, (gap, top + head))
    sheet.alpha_composite(sh_light, (2 * gap + half, top + head))
    sheet.convert("RGB").save(out, optimize=True)


if __name__ == "__main__":
    main()
