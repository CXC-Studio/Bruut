"""Contact sheet: each 1024 icon at 1024, 180 and 60 px under the iOS
rounded-rect mask, on a dark and a light wallpaper.

    python3 sheet.py OUT.png COLUMNS "Label=path.png" ...

Transparent renders (the Blender concepts) are put on the dark icon
background first, as the shipped icon would be.
"""
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

from brand import squircle_path

SMALL = (180, 60)
PANEL = 1100
SIDE = 460
LABEL = 70


def mask(size):
    big = size * 4
    m = Image.new("L", (big, big), 0)
    ImageDraw.Draw(m).polygon(squircle_path(big), fill=255)
    return m.resize((size, size), Image.LANCZOS)


def dark_icon_bg(size=1024):
    y = np.linspace(0, 1, size)[:, None]
    v = (20 * (1 - y)).repeat(size, 1)
    return Image.fromarray(np.dstack([v, v, v, np.full_like(v, 255)]).astype(np.uint8), "RGBA")


def flatten(im):
    im = im.convert("RGBA")
    if im.getextrema()[3][0] < 255:
        bg = dark_icon_bg(im.size[0])
        bg.alpha_composite(im)
        im = bg
    return im


def wallpaper(w, h, dark):
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    u, v = xx / w, yy / h
    if dark:
        a = np.array([28, 30, 64.0]); b = np.array([6, 6, 10.0]); blob = np.array([70, 40, 90.0])
    else:
        a = np.array([236, 226, 214.0]); b = np.array([196, 212, 236.0]); blob = np.array([250, 236, 228.0])
    t = np.clip(0.6 * v + 0.4 * u, 0, 1)[..., None]
    img = a * (1 - t) + b * t
    d = np.exp(-(((u - 0.3) ** 2 + (v - 0.25) ** 2) / 0.05))[..., None]
    img = img * (1 - 0.6 * d) + blob * 0.6 * d
    return Image.fromarray(img.clip(0, 255).astype(np.uint8), "RGB").convert("RGBA")


def place(canvas, icon, size, xy):
    ic = icon.resize((size, size), Image.LANCZOS)
    layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    layer.paste(ic, (0, 0), mask(size))
    canvas.alpha_composite(layer, xy)


def font(px):
    for f in ("/usr/share/fonts/opentype/inter/Inter-Bold.otf",
              "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"):
        try:
            return ImageFont.truetype(f, px)
        except OSError:
            pass
    return ImageFont.load_default()


def cell(label, icon):
    w, h = PANEL + SIDE, PANEL + LABEL
    c = Image.new("RGBA", (w, h), (12, 12, 12, 255))
    c.alpha_composite(wallpaper(PANEL, PANEL, True), (0, LABEL))
    place(c, icon, 1024, ((PANEL - 1024) // 2, LABEL + (PANEL - 1024) // 2))
    half = PANEL // 2
    for i, dark in enumerate((True, False)):
        y0 = LABEL + i * half
        c.alpha_composite(wallpaper(SIDE, half, dark), (PANEL, y0))
        place(c, icon, SMALL[0], (PANEL + 40, y0 + (half - SMALL[0]) // 2))
        place(c, icon, SMALL[1], (PANEL + 40 + SMALL[0] + 60, y0 + (half - SMALL[1]) // 2))
    ImageDraw.Draw(c).text((16, 14), label, fill=(235, 235, 235, 255), font=font(40))
    return c


def main():
    out, cols = sys.argv[1], int(sys.argv[2])
    items = [a.split("=", 1) for a in sys.argv[3:]]
    cells = [cell(l, flatten(Image.open(p))) for l, p in items]
    cw, ch = cells[0].size
    rows = (len(cells) + cols - 1) // cols
    gap = 24
    sheet = Image.new("RGBA", (cols * cw + (cols + 1) * gap, rows * ch + (rows + 1) * gap), (0, 0, 0, 255))
    for i, c in enumerate(cells):
        sheet.alpha_composite(c, (gap + (i % cols) * (cw + gap), gap + (i // cols) * (ch + gap)))
    sheet.convert("RGB").save(out, optimize=True)


if __name__ == "__main__":
    main()
