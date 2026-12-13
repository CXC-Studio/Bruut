"""The owner's second idea, redrawn: a big forward-leaning B whose negative
space spells a U. The upper counter is a slot; the lower counter is a black
U-shaped channel round a coral tongue, so the B and the U of BRUUT share one
shape.

Built upright in units of the mark's height H (y down, x from the stem's
left edge), then leaned with an SVG skew about the mark's middle.

    python3 bu.py OUT_DIR       # writes OUT_DIR/<variant>.svg

Variants: G (faithful), H-L (one change each), T (recommended). Exploration only.
"""
import math
import os
import sys

N = 1024
CORAL = "#ff6b4a"

# Measured from the owner's image (261b1c8d-image.png), mark 698 px tall:
# lean 13.2 degrees (tan 0.235), stem 0.17 H, top bar 0.186, slot to 0.344
# ending round at 0.733, middle bar to 0.473, channel 0.17-0.739 down to
# 0.928 (bottom stroke only 0.072), tongue 0.341-0.553 down to 0.80, top
# bowl out to 0.955, waist 0.877 at 0.47, lower bowl out to 1.08.
OWNER = dict(
    slant=math.degrees(math.atan(0.235)),
    stem=0.17, top=0.186, slot_bottom=0.344, slot_end=0.733, mid_bottom=0.473,
    ch_right=0.739, ch_bottom=0.928, ch_r=0.17,
    tongue=(0.341, 0.553), tongue_bottom=0.80, tongue_r=0.08,
    bowl_top=0.955, waist=(0.877, 0.47), bowl_low=1.08, flat_top=0.60, flat_bottom=0.80,
    angular=False, width=0.68, slot_round=True,
)


def variant(**kw):
    v = dict(OWNER)
    v.update(kw)
    return v


VARIANTS = [
    ("G", "Owner's B+U, redrawn (13.2° as drawn)", variant()),
    ("H", "Thicker channel and bottom stroke", variant(ch_bottom=0.885, tongue=(0.37, 0.53), tongue_bottom=0.74)),
    ("I", "Angular: the wordmark's cuts, no round bowls", variant(angular=True, slot_round=False)),
    ("J", "At Bruut's 11°", variant(slant=11.0)),
    ("K", "Clearer U: equal arms, wider channel", variant(ch_right=0.76, tongue=(0.36, 0.57), tongue_bottom=0.76)),
    ("L", "Bigger in the tile (76% wide)", variant(width=0.76)),
    ("T", "Recommended: G + 11° + thicker, clearer U", variant(
        slant=11.0, ch_right=0.76, ch_bottom=0.885, tongue=(0.37, 0.55), tongue_bottom=0.735, width=0.70)),
]


def outline(v):
    """The B's outer contour, upright."""
    if v["angular"]:
        # BrandGlyph B's cuts, stretched to this B's width: 12% chamfers, a
        # shallow notch at the waist.
        wt, wl = v["bowl_top"], v["bowl_low"]
        return (f"M0,0 L{wt - 0.12},0 L{wt},0.12 L{wt},0.38 L{wt - 0.06},0.50 L{wl},0.62 "
                f"L{wl},0.86 L{wl - 0.14},1 L0,1 Z")
    ft, fb = v["flat_top"], v["flat_bottom"]
    wt, wl = v["bowl_top"], v["bowl_low"]
    wx, wy = v["waist"]
    return (f"M0,0 L{ft},0 C{ft + 0.24},0 {wt},0.12 {wt},0.30 C{wt},0.40 {wx + 0.04},0.45 {wx},{wy} "
            f"C{wx + 0.12},0.50 {wl},0.60 {wl},0.75 C{wl},0.90 {fb + 0.18},1 {fb},1 L0,1 Z")


def rrect(x0, y0, x1, y1, r_bottom=0.0, r_right=0.0, angular=False):
    """A rectangle with its bottom corners (or right end) rounded, or cut at
    45 degrees when angular."""
    if r_right:
        r = r_right
        if angular:
            return f"M{x0},{y0} L{x1},{y0} L{x1},{y1} L{x0},{y1} Z"
        return (f"M{x0},{y0} L{x1 - r},{y0} A{r},{r} 0 0 1 {x1 - r},{y1} L{x0},{y1} Z")
    r = r_bottom
    if angular:
        return f"M{x0},{y0} L{x1},{y0} L{x1},{y1 - r} L{x1 - r},{y1} L{x0 + r},{y1} L{x0},{y1 - r} Z"
    return (f"M{x0},{y0} L{x1},{y0} L{x1},{y1 - r} A{r},{r} 0 0 1 {x1 - r},{y1} "
            f"L{x0 + r},{y1} A{r},{r} 0 0 1 {x0},{y1 - r} Z")


def mark_d(v):
    """Path data (even-odd), upright, in H units."""
    s = v["stem"]
    ang = v["angular"]
    slot_h = v["slot_bottom"] - v["top"]
    parts = [outline(v),
             rrect(s, v["top"], v["slot_end"], v["slot_bottom"], r_right=slot_h / 2, angular=not v["slot_round"]),
             rrect(s, v["mid_bottom"], v["ch_right"], v["ch_bottom"], r_bottom=v["ch_r"] * (0.7 if ang else 1), angular=ang),
             rrect(v["tongue"][0], v["mid_bottom"], v["tongue"][1], v["tongue_bottom"],
                   r_bottom=v["tongue_r"] * (0.7 if ang else 1), angular=ang)]
    return " ".join(parts)


def placement(v):
    """Scale and offset so the leaned mark spans `width` of the tile,
    centred (the bowls are heavy, so centred on the bounding box)."""
    k = math.tan(math.radians(v["slant"]))
    left = -k * 0.5                  # the stem's bottom-left after leaning
    right = max(v["bowl_top"] + k * 0.2, v["bowl_low"] - k * 0.25)
    s = v["width"] * N / (right - left)
    ox = N / 2 - s * (left + right) / 2
    oy = N / 2 - s * 0.5
    return k, s, ox, oy


def tile(v, ink=CORAL, field=("#161616", "#000000"), layer=None, defs=""):
    k, s, ox, oy = placement(v)
    fdefs = (f'<linearGradient id="field" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{field[0]}"/>'
             f'<stop offset="1" stop-color="{field[1]}"/></linearGradient>')
    body = ""
    if layer in (None, "background"):
        body += f'<rect width="{N}" height="{N}" fill="url(#field)"/>'
    if layer in (None, "letter"):
        # x' = x + k (0.5 - y): skew about the middle, then scale and place
        m = f"matrix({s:.4f},0,{-k * s:.4f},{s:.4f},{ox + k * 0.5 * s:.3f},{oy:.3f})"
        body += f'<path fill="{ink}" fill-rule="evenodd" transform="{m}" d="{mark_d(v)}"/>'
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{N}" height="{N}" viewBox="0 0 {N} {N}">'
            f"<defs>{fdefs}{defs}</defs>{body}</svg>")


if __name__ == "__main__":
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for key, _, v in VARIANTS:
        with open(os.path.join(out, key + ".svg"), "w") as f:
            f.write(tile(v))
