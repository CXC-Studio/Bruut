"""Flat icon concepts as 1024 px SVGs (the 3D ones come from plate3d.py).
Exploration only: kept so the choice can be revisited.

    python3 concepts.py OUT_DIR && node svg2png.cjs OUT_DIR/*.svg
"""
import math
import os
import sys

from brand import (BLACK, CORAL, CORAL_INK, S1, S3, b_polys, hexc, svg_path)

N = 1024


def svg(body, defs=""):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{N}" height="{N}" viewBox="0 0 {N} {N}">'
            f"<defs>{defs}</defs>{body}</svg>")


def dark_bg():
    return ('<linearGradient id="bg" x1="0" y1="0" x2="0" y2="1">'
            f'<stop offset="0" stop-color="{hexc(S1)}"/><stop offset="1" stop-color="#000"/></linearGradient>',
            f'<rect width="{N}" height="{N}" fill="url(#bg)"/>')


def b(height, cx=N / 2, cy=N / 2, fill=CORAL):
    return f'<path fill-rule="evenodd" fill="{hexc(fill)}" d="{svg_path(b_polys(height, cx, cy))}"/>'


def glyph():
    d, bg = dark_bg()
    return svg(bg + b(600), d)


def tile():
    d = ('<linearGradient id="t" x1="0" y1="0" x2="1" y2="1">'
         '<stop offset="0" stop-color="#ff7d5e"/><stop offset="1" stop-color="#f25a38"/></linearGradient>')
    return svg(f'<rect width="{N}" height="{N}" fill="url(#t)"/>' + b(600, fill=CORAL_INK), d)


def ring():
    d, bg = dark_bg()
    c = f'<circle cx="512" cy="512" r="392" fill="none" stroke="{hexc(CORAL)}" stroke-width="44"/>'
    return svg(bg + c + b(440, fill=(255, 255, 255)), d)


def stack():
    """Plates edge-on along a sleeve, biggest first, leaning 11 degrees."""
    d, bg = dark_bg()
    k = math.tan(math.radians(11))
    parts = []
    bar = 'M140,492 L884,492 L884,532 L140,532 Z'
    parts.append(f'<path d="{bar}" fill="{hexc(S3)}"/>')
    x = 230
    for h, w, col in [(720, 96, CORAL), (720, 96, CORAL), (540, 76, (255, 255, 255)), (380, 60, CORAL)]:
        y0, y1 = 512 - h / 2, 512 + h / 2
        # slanted parallelogram with the top pushed right
        pts = [(x + k * (y1 - y0), y0), (x + w + k * (y1 - y0), y0), (x + w, y1), (x, y1)]
        parts.append(f'<path d="M{" L".join("%.1f,%.1f" % p for p in pts)} Z" fill="{hexc(col)}"/>')
        x += w + 26
    return svg(bg + "".join(parts), d)


def plate_flat():
    """A coral plate face with the B cut through it."""
    d, bg = dark_bg()
    plate = f'<circle cx="512" cy="512" r="430" fill="{hexc(CORAL)}"/>'
    groove = '<circle cx="512" cy="512" r="370" fill="none" stroke="#e85a3a" stroke-width="10"/>'
    cut = b(470, fill=BLACK)
    return svg(bg + plate + groove + cut, d)


def dark_plate():
    """A black rubber plate face with a raised lip, the coral B on its hub."""
    d, bg = dark_bg()
    d += ('<radialGradient id="p" cx="0.4" cy="0.35" r="0.75">'
          '<stop offset="0" stop-color="#2a2a2a"/><stop offset="1" stop-color="#121212"/></radialGradient>')
    plate = '<circle cx="512" cy="512" r="440" fill="url(#p)"/>'
    lip = '<circle cx="512" cy="512" r="412" fill="none" stroke="#3a3a3a" stroke-width="18"/>'
    return svg(f'<rect width="{N}" height="{N}" fill="#000"/>' + plate + lip + b(500), d)


CONCEPTS = {
    "c1-glyph": glyph,
    "c2-tile": tile,
    "c3-ring": ring,
    "c4-stack": stack,
    "c5-plate-flat": plate_flat,
    "c6-dark-plate": dark_plate,
}

if __name__ == "__main__":
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for name, fn in CONCEPTS.items():
        with open(os.path.join(out, name + ".svg"), "w") as f:
            f.write(fn())
