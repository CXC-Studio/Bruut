"""The owner's mark, redrawn as clean vector geometry: a heavy forward-
leaning B whose stem is the inner plate of three plates stepping down to the
left (a barbell end seen side-on), the B's counters open slots cut from the
left, chamfers top-right and bottom-right.

Everything is built upright in units of the mark's height H, then leaned
(sheared about the mark's middle) by the slant, then corners are rounded.

    python3 mark.py OUT_DIR       # writes OUT_DIR/<variant>.svg (1024 tiles)

`VARIANTS` holds the owner-faithful version A, the 11 degree A, refinements
B-F (one change each) and S, the recommended combination. Exploration only.
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, ".."))

N = 1024
CORAL = "#ff6b4a"

# Measured from the owner's image (dd63c265-image.png), in units of the
# mark's height: the plates' lean is 13.5 degrees (tan 0.24); gaps ~21 px of
# a 484 px mark; plates 92/74/71 px wide, 484/395/263 px tall; the B 373 px
# wide with bars at 0-110, 173-284, 353-484 and slots ending at 233/238.
OWNER = dict(
    slant=math.degrees(math.atan(0.24)),
    gap=0.0434,
    plates=[(0.190, 1.000), (0.153, 0.816), (0.147, 0.543)],   # (width, height), inner to outer
    W=0.771,
    top_chamfer=(0.219, 0.215),       # dx, dy
    bottom_chamfer=(0.163, 0.184),
    notch=(0.364, 0.136, 0.475, 0.600),  # starts at y, waist depth, waist y, ends at y
    slots=[(0.227, 0.357, 0.481), (0.587, 0.729, 0.492)],      # top y, bottom y, closed end x
    r_plate=0.022, r_outer=0.018, r_slot=0.030, r_chamfer=0.012,
    width=0.725,                      # mark width as a share of the tile
)


def variant(**kw):
    v = dict(OWNER)
    v.update(kw)
    return v


GLYPH_B = dict(  # the wordmark B's angular cuts (BrandGlyph in Splash.swift)
    top_chamfer=(0.12, 0.12), bottom_chamfer=(0.12, 0.12),
    notch=(0.38, 0.06, 0.50, 0.62),
    slots=[(0.20, 0.40, 0.389 * 0.771), (0.60, 0.80, 0.389 * 0.771)],
    r_plate=0.004, r_outer=0.004, r_slot=0.004, r_chamfer=0.004,
)

VARIANTS = [
    ("A", "Owner's mark, redrawn (13.5° as drawn)", variant()),
    ("A11", "A at Bruut's 11°", variant(slant=11.0)),
    ("B", "Looser gaps (2.0x)", variant(gap=0.085)),
    ("C", "Even plate steps, thicker plates", variant(plates=[(0.19, 1.0), (0.17, 0.78), (0.17, 0.56)])),
    ("D", "Sharp corners, like the wordmark", variant(r_plate=0.004, r_outer=0.004, r_slot=0.004, r_chamfer=0.004)),
    ("E", "Wider B, even bars", variant(W=0.86, slots=[(0.235, 0.375, 0.52), (0.625, 0.765, 0.52)],
                                       notch=(0.40, 0.13, 0.50, 0.60))),
    ("F", "Wordmark B cuts, 11°, sharp", variant(slant=11.0, **GLYPH_B)),
    ("S", "Recommended: A + 11° + looser gaps + even steps, 78% wide", variant(
        slant=11.0, gap=0.08, plates=[(0.19, 1.0), (0.17, 0.79), (0.165, 0.58)], width=0.78)),
]


# ------------------------------------------------------------ geometry
def b_outline(v):
    """The B, upright, y down, x from its bars' open left edge (0)."""
    W = v["W"]
    cx1, cy1 = v["top_chamfer"]
    cx2, cy2 = v["bottom_chamfer"]
    n_top, depth, wy, n_bot = v["notch"]
    (s1t, s1b, s1x), (s2t, s2b, s2x) = v["slots"]
    pts = [(0, 0, "o"), (W - cx1, 0, "c"), (W, cy1, "c"), (W, n_top, "c"), (W - depth, wy, "c"), (W, n_bot, "c"),
           (W, 1 - cy2, "c"), (W - cx2, 1, "c"), (0, 1, "o"),
           (0, s2b, "o"), (s2x, s2b, "s"), (s2x, s2t, "s"), (0, s2t, "o"),
           (0, s1b, "o"), (s1x, s1b, "s"), (s1x, s1t, "s"), (0, s1t, "o")]
    return pts


def plate_outlines(v):
    out = []
    x = -v["gap"]
    for w, h in v["plates"]:
        y0, y1 = 0.5 - h / 2, 0.5 + h / 2
        out.append([(x - w, y0, "p"), (x, y0, "p"), (x, y1, "p"), (x - w, y1, "p")])
        x -= w + v["gap"]
    return out


def lean(polys, v):
    k = math.tan(math.radians(v["slant"]))
    return [[(x + k * (0.5 - y), y, t) for x, y, t in p] for p in polys]


def fit(polys, v):
    """Scale and centre: the mark spans `width` of the tile; its centre of
    area sits on the tile's centre horizontally (optical centre), and 1% above
    centre vertically."""
    xs = [x for p in polys for x, _, _ in p]
    ys = [y for p in polys for _, y, _ in p]
    s = v["width"] * N / (max(xs) - min(xs))
    cx, cy = centroid(polys)
    bx = (max(xs) + min(xs)) / 2
    # halfway between the bounding box centre and the centre of area
    ox = N / 2 - s * (0.5 * bx + 0.5 * cx)
    oy = N / 2 - 0.01 * N - s * (0.5 * (max(ys) + min(ys)) * 0.5 + 0.5 * cy)
    return [[(ox + x * s, oy + y * s, t) for x, y, t in p] for p in polys], s


def centroid(polys):
    A = cx = cy = 0.0
    for p in polys:
        for (x0, y0, _), (x1, y1, _) in zip(p, p[1:] + p[:1]):
            c = x0 * y1 - x1 * y0
            A += c
            cx += (x0 + x1) * c
            cy += (y0 + y1) * c
    return cx / (3 * A), cy / (3 * A)


def rounded(poly, radii):
    """SVG path data with every corner rounded by its type's radius (a
    quadratic curve from `r` before the corner to `r` after it)."""
    n = len(poly)
    d = []
    for i in range(n):
        x, y, t = poly[i]
        px, py, _ = poly[i - 1]
        nx, ny, _ = poly[(i + 1) % n]
        r = radii[t]
        l1 = math.hypot(x - px, y - py)
        l2 = math.hypot(nx - x, ny - y)
        r = min(r, l1 / 2.05, l2 / 2.05)
        ax, ay = x + (px - x) * r / l1, y + (py - y) * r / l1
        bx, by = x + (nx - x) * r / l2, y + (ny - y) * r / l2
        d.append(("M" if i == 0 else "L") + f"{ax:.2f},{ay:.2f} Q{x:.2f},{y:.2f} {bx:.2f},{by:.2f}")
    return " ".join(d) + " Z"


def mark_paths(v):
    """(plates path data list, B path data) in 1024 tile coordinates."""
    polys = lean([b_outline(v)] + plate_outlines(v), v)
    polys, s = fit(polys, v)
    radii = {"p": v["r_plate"] * s, "o": v["r_outer"] * s, "s": v["r_slot"] * s, "c": v["r_chamfer"] * s}
    return [rounded(p, radii) for p in polys[1:]], rounded(polys[0], radii)


# ------------------------------------------------------------ SVG
FIELD = ('<linearGradient id="field" x1="0" y1="0" x2="0" y2="1">'
         '<stop offset="0" stop-color="#161616"/><stop offset="1" stop-color="#000000"/></linearGradient>')


def tile(v, ink=CORAL, field=("#161616", "#000000"), plate_ink=None, layer=None, defs=""):
    """A full 1024 icon, or one layer ("background", "plates", "letter")."""
    plates, b = mark_paths(v)
    fdefs = (f'<linearGradient id="field" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{field[0]}"/>'
             f'<stop offset="1" stop-color="{field[1]}"/></linearGradient>')
    body = ""
    if layer in (None, "background"):
        body += f'<rect width="{N}" height="{N}" fill="url(#field)"/>'
    if layer in (None, "plates"):
        body += "".join(f'<path fill="{plate_ink or ink}" d="{p}"/>' for p in plates)
    if layer in (None, "letter"):
        body += f'<path fill="{ink}" d="{b}"/>'
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{N}" height="{N}" viewBox="0 0 {N} {N}">'
            f"<defs>{fdefs}{defs}</defs>{body}</svg>")


if __name__ == "__main__":
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for key, _, v in VARIANTS:
        with open(os.path.join(out, key + ".svg"), "w") as f:
            f.write(tile(v))
