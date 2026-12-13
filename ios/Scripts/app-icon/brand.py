"""Bruut's brand geometry and colours for the app icon scripts.

The B is the same polygon set as `BrandGlyph` in
GymMaxx/Components/Splash.swift (a 58 x 100 grid, holes cut even-odd), and
the slant is the wordmark's 11 degrees (tan 11 = 0.194). Colours are the
`Sprint` tokens in GymMaxx/DesignSystem/Sprint.swift. Plain Python, no
dependencies, so Blender's Python and the system Python can both import it.
"""
import math

SLANT = math.tan(math.radians(11))  # 0.194, as in the splash wordmark

# Sprint tokens (sRGB 0-255)
CORAL = (255, 107, 74)       # Sprint.coral  (1.0, 0.42, 0.29)
CORAL_INK = (31, 7, 0)       # Sprint.coralInk
GOLD = (255, 201, 77)        # Sprint.gold   (1.0, 0.79, 0.30)
BLACK = (0, 0, 0)            # Sprint.bg
S1 = (20, 20, 20)            # Sprint.s1 #141414
S3 = (42, 42, 42)            # Sprint.s3 #2a2a2a

B_WIDTH = 58
B_OUTER = [(0, 0), (46, 0), (58, 12), (58, 38), (52, 50), (58, 62), (58, 88), (46, 100), (0, 100)]
B_HOLES = [[(22, 20), (36, 20), (36, 40), (22, 40)],
           [(22, 60), (36, 60), (36, 80), (22, 80)]]


def hexc(rgb):
    return "#%02x%02x%02x" % tuple(rgb)


def b_polys(height, cx, cy, slant=True):
    """The B's outline and two holes, `height` px tall, its slanted bounding
    box centred on (cx, cy), y down. Slant keeps the baseline and pushes the
    top right, like the wordmark."""
    s = height / 100.0
    k = SLANT if slant else 0.0
    w = (B_WIDTH + k * 100) * s
    x0, y0 = cx - w / 2, cy - height / 2

    def tf(pts):
        return [(x0 + (x + k * (100 - y)) * s, y0 + y * s) for x, y in pts]

    return [tf(B_OUTER)] + [tf(h) for h in B_HOLES]


def svg_path(polys):
    return " ".join("M" + " L".join("%.2f,%.2f" % p for p in poly) + " Z" for poly in polys)


def squircle_path(size, n=5.0, steps=720):
    """The iOS app icon shape, as a superellipse close enough for previews
    (the system applies the real mask; shipped artwork stays square)."""
    r = size / 2.0
    pts = []
    for i in range(steps):
        t = 2 * math.pi * i / steps
        c, s = math.cos(t), math.sin(t)
        x = r + r * math.copysign(abs(c) ** (2 / n), c)
        y = r + r * math.copysign(abs(s) ** (2 / n), s)
        pts.append((x, y))
    return pts
