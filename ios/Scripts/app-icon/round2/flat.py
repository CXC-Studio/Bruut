"""Round 2: flat icon concepts after the competitor research
(scratchpad icon-research.md). Vector only, at most two colours plus black
and white, no glow.

    python3 flat.py OUT_DIR && node ../svg2png.cjs OUT_DIR/*.svg

Writes OUT_DIR/NN.svg for each concept. Exploration only: nothing here
ships.
"""
import math
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
from brand import SLANT  # noqa: E402

N = 1024
CORAL = "#ff6b4a"
GOLD = "#ffc94d"
BLACK = "#000000"
WHITE = "#ffffff"


def _box(x0, y0, x1, y1):
    return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]


# The wordmark letters, from BrandGlyph (Components/Splash.swift).
LETTERS = {
    "B": (58, [[(0, 0), (46, 0), (58, 12), (58, 38), (52, 50), (58, 62), (58, 88), (46, 100), (0, 100)],
               _box(22, 20, 36, 40), _box(22, 60, 36, 80)]),
    "R": (60, [[(0, 0), (46, 0), (58, 12), (58, 44), (50, 54), (60, 100), (38, 100), (30, 62), (22, 62), (22, 100), (0, 100)],
               _box(22, 20, 36, 42)]),
    "U": (58, [[(0, 0), (22, 0), (22, 80), (36, 80), (36, 0), (58, 0), (58, 88), (46, 100), (12, 100), (0, 88)]]),
    "T": (60, [[(0, 0), (60, 0), (60, 20), (41, 20), (41, 100), (19, 100), (19, 20), (0, 20)]]),
}


def letter_d(ch, h, x0, y0):
    """Path data for a slanted letter whose slanted box starts at (x0, y0)."""
    _, polys = LETTERS[ch]
    s = h / 100.0
    out = []
    for poly in polys:
        pts = [(x0 + (x + SLANT * (100 - y)) * s, y0 + y * s) for x, y in poly]
        out.append("M" + " L".join("%.1f,%.1f" % p for p in pts) + " Z")
    return " ".join(out)


def letter_w(ch, h):
    return (LETTERS[ch][0] + SLANT * 100) * h / 100.0


def letter_c(ch, h, cx, cy, fill, extra=""):
    x0 = cx - letter_w(ch, h) / 2
    return f'<path fill-rule="evenodd" fill="{fill}" {extra} d="{letter_d(ch, h, x0, cy - h / 2)}"/>'


def svg(body, defs=""):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{N}" height="{N}" viewBox="0 0 {N} {N}">'
            f"<defs>{defs}</defs>{body}</svg>")


def field(c=BLACK):
    return f'<rect width="{N}" height="{N}" fill="{c}"/>'


def para(x_bottom, y0, y1, w):
    """A parallelogram leaning 11 degrees: bottom-left corner at x_bottom."""
    dx = SLANT * (y1 - y0)
    return f"M{x_bottom + dx:.1f},{y0} L{x_bottom + dx + w:.1f},{y0} L{x_bottom + w:.1f},{y1} L{x_bottom:.1f},{y1} Z"


# ------------------------------------------------------------ concepts
def c01_cutoff_b():
    """The B so big it runs off the top, right and bottom: the stem and both
    counters stay, like the splash zooming into the B."""
    h = 1180
    return svg(field() + f'<path fill-rule="evenodd" fill="{CORAL}" d="{letter_d("B", h, 70, -80)}"/>')


def c02_split():
    """Black and coral split on the 11 degree line, the B crossing it in
    reversed colours."""
    top_x = N / 2 + SLANT * N / 2
    bot_x = N / 2 - SLANT * N / 2
    right = f"M{top_x:.1f},0 L{N},0 L{N},{N} L{bot_x:.1f},{N} Z"
    defs = f'<clipPath id="r"><path d="{right}"/></clipPath>'
    b_black = letter_c("B", 600, N / 2, N / 2, CORAL)
    b_coral = letter_c("B", 600, N / 2, N / 2, BLACK, 'clip-path="url(#r)"')
    return svg(field() + f'<path d="{right}" fill="{CORAL}"/>' + b_black + b_coral, defs)


def c03_uu():
    """The wordmark's double U alone: two plates, a magnet, a pull."""
    h = 560
    w = letter_w("U", h)
    gap = h * 0.08
    x0 = N / 2 - (2 * w + gap) / 2
    y0 = N / 2 - h / 2
    return svg(field() + "".join(f'<path fill="{CORAL}" d="{letter_d("U", h, x0 + i * (w + gap), y0)}"/>'
                                 for i in range(2)))


def c04_stacked():
    """BRU over UT, edge to edge: the wordmark as a block."""
    h = 400
    gap = h * 0.09
    lines = [("BRU", [WHITE, WHITE, CORAL]), ("UT", [CORAL, WHITE])]
    body = field()
    y = N / 2 - h - gap / 2
    for word, cols in lines:
        total = sum(LETTERS[c][0] * h / 100 for c in word) + gap * (len(word) - 1) + SLANT * h
        x = 512 - 427 if word == "BRU" else 512 - 427 + SLANT * (h + gap) * 0 + 40
        for c, col in zip(word, cols):
            body += f'<path fill-rule="evenodd" fill="{col}" d="{letter_d(c, h, x, y)}"/>'
            x += LETTERS[c][0] * h / 100 + gap
        y += h + gap
    return svg(body)


def c05_tally():
    """Tally of five, leaning 11 degrees: every set counts."""
    body = field()
    y0, y1, w, step = 250, 774, 74, 128
    x = 250
    for _ in range(4):
        body += f'<path fill="{CORAL}" d="{para(x, y0, y1, w)}"/>'
        x += step
    # the fifth: a white slash across the four
    body += (f'<path fill="{WHITE}" transform="rotate(-24 512 512)" '
             f'd="M150,474 L874,474 L874,550 L150,550 Z"/>')
    return svg(body)


def c06_bar_b():
    """A B built from a bar and two half plates; the plates' bores are the
    counters."""
    parts = []
    # bar (the stem) runs past the plates top and bottom
    parts.append(f'<rect x="286" y="150" width="120" height="724" rx="26" fill="{WHITE}"/>')
    # two half plates, the lower one a little bigger, as in a B
    for (y0, y1, r) in ((236, 500, 132), (524, 806, 141)):
        cy = (y0 + y1) / 2
        hh = (y1 - y0) / 2
        x0 = 406
        parts.append(f'<path fill="{CORAL}" d="M{x0},{y0} L{x0 + 150},{y0} A{hh},{hh} 0 0 1 {x0 + 150},{y1} L{x0},{y1} Z"/>')
        parts.append(f'<circle cx="{x0 + 150}" cy="{cy}" r="{hh * 0.42:.1f}" fill="{BLACK}"/>')
    g = f'<g transform="translate({SLANT * 512:.1f},0) skewX({-math.degrees(math.atan(SLANT)):.2f})">{"".join(parts)}</g>'
    return svg(field() + g)


def c07_bib():
    """A race number: white card, four pin holes, the coral B."""
    card = f'<g transform="rotate(-6 512 512)"><rect x="170" y="230" width="684" height="564" rx="44" fill="{WHITE}"/>'
    for x, y in ((232, 292), (792, 292), (232, 732), (792, 732)):
        card += f'<circle cx="{x}" cy="{y}" r="17" fill="{BLACK}"/>'
    card += letter_c("B", 400, 512, 515, CORAL) + "</g>"
    return svg(field() + card)


def c08_jersey():
    """Varsity lettering: coral B, black gap, white outline."""
    h = 520
    x0 = N / 2 - letter_w("B", h) / 2
    d = letter_d("B", h, x0, N / 2 - h / 2)
    return svg(field() +
               f'<path fill-rule="evenodd" fill="{WHITE}" stroke="{WHITE}" stroke-width="70" stroke-linejoin="miter" d="{d}"/>'
               f'<path fill-rule="evenodd" fill="{BLACK}" stroke="{BLACK}" stroke-width="38" stroke-linejoin="miter" d="{d}"/>'
               f'<path fill-rule="evenodd" fill="{CORAL}" d="{d}"/>')


def c09_slab():
    """The splash's coral tile, leaning: a slab with the B knocked out."""
    y0, y1 = 150, 874
    w = 560
    xb = N / 2 - (w + SLANT * (y1 - y0)) / 2
    defs = (f'<mask id="m"><rect width="{N}" height="{N}" fill="white"/>'
            f'{letter_c("B", 470, 512, 512, "black")}</mask>')
    slab = f'<path fill="{CORAL}" mask="url(#m)" stroke="{CORAL}" stroke-width="40" stroke-linejoin="round" d="{para(xb, y0 + 20, y1 - 20, w)}"/>'
    return svg(field() + slab, defs)


def c10_overload():
    """Progressive overload: three leaning bars rising, the last a record."""
    body = field()
    base = 800
    w, gap = 150, 56
    x = 512 - (3 * w + 2 * gap) / 2 - 40
    for i, (hgt, col) in enumerate(((300, CORAL), (450, CORAL), (600, GOLD))):
        body += f'<path fill="{col}" d="{para(x, base - hgt, base, w)}"/>'
        x += w + gap
    return svg(body)


def c11_bands():
    """The B sliced into stacked bands, like plates on a bar or sets in a log."""
    h = 600
    defs = "<clipPath id='g'>"
    y = N / 2 - h / 2
    n, gap = 6, 18
    band = (h - gap * (n - 1)) / n
    for i in range(n):
        defs += f'<rect x="0" y="{y + i * (band + gap):.1f}" width="{N}" height="{band:.1f}"/>'
    defs += "</clipPath>"
    return svg(field() + letter_c("B", h, N / 2, N / 2, CORAL, 'clip-path="url(#g)"'), defs)


def c12_uu_bar():
    """The double U loaded on a gold bar: the wordmark as a barbell."""
    h = 500
    w = letter_w("U", h)
    gap = h * 0.12
    x0 = N / 2 - (2 * w + gap) / 2
    y0 = N / 2 - h / 2 + 10
    bar_y = y0 + 0.5 * h
    body = field() + f'<rect x="90" y="{bar_y - 28:.0f}" width="844" height="56" rx="10" fill="{GOLD}"/>'
    for i in range(2):
        body += f'<path fill="{CORAL}" d="{letter_d("U", h, x0 + i * (w + gap), y0)}"/>'
    # the bar shows through each U's channel, in front of the plates' inner walls
    for i in range(2):
        xi = x0 + i * (w + gap)
        s = h / 100
        cx0 = xi + (22 + SLANT * (100 - 55)) * s
        body += f'<rect x="{cx0 - 4:.1f}" y="{bar_y - 28:.0f}" width="{14 * s + 8:.1f}" height="56" fill="{GOLD}"/>'
    return svg(body)


CONCEPTS = [
    ("01", "Cut-off giant B", c01_cutoff_b),
    ("02", "11 degree split", c02_split),
    ("03", "Double U", c03_uu),
    ("04", "Stacked wordmark", c04_stacked),
    ("05", "Tally of five", c05_tally),
    ("06", "Bar and plates B", c06_bar_b),
    ("07", "Race number", c07_bib),
    ("08", "Varsity B", c08_jersey),
    ("09", "Leaning slab, B cut out", c09_slab),
    ("10", "Progressive overload", c10_overload),
    ("11", "Banded B", c11_bands),
    ("12", "Double U on a gold bar", c12_uu_bar),
]

if __name__ == "__main__":
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for num, _, fn in CONCEPTS:
        with open(os.path.join(out, num + ".svg"), "w") as f:
            f.write(fn())
