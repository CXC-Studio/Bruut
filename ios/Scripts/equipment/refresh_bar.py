"""The pull-to-refresh barbell: Bruut's barbell glyph made real. A short bar
seen exactly side-on (orthographic, camera perpendicular to the bar, bar
level and centred), a coral plate and a smaller off-white plate each side,
seen edge-on as rounded rubber slabs, on a knurled steel bar.

Run with the bpy module, for example:

    BPY=/opt/bpyenv/bin/python
    $BPY refresh_bar.py --layer bar --width 936 --out raw/refresh_bar.png
    $BPY refresh_bar.py --layer Rcoral --width 936 --out raw/refresh_Rcoral.png

Layers: `bar` (shaft, shoulders, sleeves) and per side (L, R) `coral` (the
big inner plate, against the shoulder) and `white` (the outer plate, against
the coral one). The camera is orthographic and side-on, so a plate sliding
along the sleeve is an exact horizontal translation of its image, and no
layer overlaps another's pixels except the bar under the plates: the app
draws bar, then coral, then white.

Lighting is for where it lives, floating at the top of a black screen: one
broad soft key above the front (light from the top of the screen), a dim fill
from below the front so the undersides hold, and thin symmetric rims behind
so the silhouettes separate from black. No floor, no floor shadow, nothing
off-axis: left and right are lit the same. The white plates are rendered with
the coral plates in the scene (hidden from the camera), so the contact
shading where they meet is real.

Materials come from kit.py (knurl, chrome, sleeve, rubber). Colours are the
app's: coral is Sprint.coral (#FF6B4A), the outer plate off-white.
"""
import argparse
import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy            # noqa: E402

import kit            # noqa: E402
from kit import MM, Materials, assign  # noqa: E402

# Geometry, mm. Stylised like the glyph: a short bar, chunky plates.
SHAFT_HALF = 300.0          # shoulder flange inner face, each side
SHAFT_R = 29.0
FLANGE_T = 18.0
FLANGE_R = 46.0
SLEEVE_R = 33.0
CORAL = dict(D=440.0, t=90.0, fillet=15.0)
WHITE = dict(D=300.0, t=72.0, fillet=13.0)
SLEEVE_PAST = 16.0          # sleeve end beyond the outer plate
HOLE_R = 33.6


def srgb_to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


# Sprint.coral is (1.0, 0.42, 0.29) in sRGB. RUBBER_GAIN trims the base
# colour so the lit plate lands on the token on screen (see refresh_export's
# colour check); 1.0 is the token itself.
CORAL_RGB = tuple(srgb_to_linear(c) for c in (1.0, 0.42, 0.29))
WHITE_RGB = tuple(srgb_to_linear(c) for c in (0.93, 0.92, 0.90))

# Lights in camera space (right, up, toward camera) in multiples of the
# subject size, same format as kit.RIG. Symmetric left/right.
LIGHTS = [
    ("TopKey", (0.0, 1.55, 1.05), (2.6, 0.9), 165, "broad softbox above the front: the top of the screen"),
    ("UnderFill", (0.0, -1.35, 1.30), (2.6, 0.7), 48, "dim fill below the front: undersides hold"),
    ("BackL", (-1.05, 0.35, -1.55), (0.10, 1.6), 120, "thin rim behind left"),
    ("BackR", (1.05, 0.35, -1.55), (0.10, 1.6), 120, "thin rim behind right"),
    ("BackTop", (0.0, 1.25, -1.30), (2.4, 0.10), 70, "thin rim behind the top edges"),
]


def loads():
    """Each plate's inner face (mm from the centre) and the sleeve end."""
    coral = SHAFT_HALF + FLANGE_T
    white = coral + CORAL["t"]
    end = white + WHITE["t"] + SLEEVE_PAST
    return dict(coral=coral, white=white, end=end)


def place(ob, side, x):
    """A lathe object (built round local Z from z = 0 outward) on the bar,
    z = 0 at |x| on `side`, local +Z pointing away from the centre."""
    ob.rotation_euler = (0, side * math.pi / 2, 0)
    ob.location.x = side * x * MM
    return ob


def satin(key, roughness, base=None):
    """A kit metal, rougher: at refresh size a mirror finish reads as a
    white line on black, satin reads as the glyph's mid-grey steel."""
    m = Materials.get(key).copy()
    m.name = key + "Satin"
    b = m.node_tree.nodes.get("Principled BSDF")
    if b is not None:
        if not b.inputs["Roughness"].is_linked:
            b.inputs["Roughness"].default_value = roughness
        if base is not None and not b.inputs["Base Color"].is_linked:
            b.inputs["Base Color"].default_value = (base, base, base, 1)
    return m


def bar():
    obs = []
    # knurled grip in the middle, plain turned steel either side of it
    obs.append(assign(kit.cylinder_x("Knurl", SHAFT_R, -SHAFT_HALF + 70, SHAFT_HALF - 70, segs=128),
                      satin("knurl", 0.62, 0.36)))
    for s in (1, -1):
        a, b = sorted((s * (SHAFT_HALF - 70.5), s * (SHAFT_HALF + 1)))
        obs.append(assign(kit.cylinder_x(f"Shaft{s}", SHAFT_R, a, b, segs=128), satin("shaft", 0.6, 0.36)))
        # shoulder flange: a chamfered chrome collar the plates stop on
        prof = [(0, 0), (SHAFT_R + 1.5, 0), (FLANGE_R - 3, 0.4), (FLANGE_R, 3), (FLANGE_R, FLANGE_T - 3),
                (FLANGE_R - 3, FLANGE_T), (0, FLANGE_T)]
        obs.append(assign(place(kit.lathe(f"Flange{s}", prof, segs=160), s, SHAFT_HALF), satin("steel", 0.5, 0.5)))
        # sleeve with a chamfered end and a recessed cap
        L = loads()["end"] - (SHAFT_HALF + FLANGE_T)
        prof = [(0, -1), (SLEEVE_R, -1), (SLEEVE_R, L - 2.5), (SLEEVE_R - 1.2, L - 0.4),
                (SLEEVE_R - 2.5, L), (18.0, L), (17.2, L - 2.0), (0, L - 2.0)]
        obs.append(assign(place(kit.lathe(f"Sleeve{s}", prof, segs=192), s, SHAFT_HALF + FLANGE_T),
                          satin("sleeve", 0.5, 0.46)))
    return obs


def plate(spec, rgb, name, side, x):
    R, t, f = spec["D"] / 2, spec["t"], spec["fillet"]
    prof = [(HOLE_R, 0.0), (R, 0.0), (R, t), (HOLE_R, t)]
    prof = kit.fillet(prof + [prof[0]], f, steps=6)[:-1]
    ob = kit.lathe(name, prof, segs=200)
    assign(ob, kit.rubber_material(name, rgb, spec=0.32))
    return place(ob, side, x)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    ap = argparse.ArgumentParser()
    ap.add_argument("--layer", required=True, choices=["bar", "Lcoral", "Rcoral", "Lwhite", "Rwhite"])
    ap.add_argument("--width", type=int, default=936)
    ap.add_argument("--samples", type=int, default=64)
    ap.add_argument("--gain", type=float, default=1.0, help="scales the rubber base colours")
    ap.add_argument("--out", required=True)
    ap.add_argument("--dry", action="store_true")
    a = ap.parse_args(argv)

    kit.reset()
    lp = loads()
    coral_rgb = tuple(min(1.0, c * a.gain) for c in CORAL_RGB)
    white_rgb = tuple(min(1.0, c * a.gain) for c in WHITE_RGB)
    bar_objs = bar()
    if a.layer != "bar":
        for ob in bar_objs:
            ob.is_holdout = True
        side = -1 if a.layer[0] == "L" else 1
        if a.layer.endswith("coral"):
            plate(CORAL, coral_rgb, "Coral", side, lp["coral"])
        else:
            plate(WHITE, white_rgb, "White", side, lp["white"])
            # the coral plate beside it, for contact shading only
            c = plate(CORAL, coral_rgb, "CoralShade", side, lp["coral"])
            c.visible_camera = False

    # frame: the whole loaded bar, with a little room
    R = CORAL["D"] / 2
    pts = []
    for s in (1, -1):
        for xx in (0.0, lp["end"]):
            for zz in (-R, R):
                pts.append((s * xx * MM, 0.0, zz * MM))
    cam = kit.camera((0, 0, 0), 0.0, 0.0, 4.0, ortho=True)
    w, h = kit.fit(cam, pts, a.width, margin=0.03)
    kit.studio(cam, (0, 0, 0), size=0.95, skip=tuple(n for n, *_ in kit.RIG), extra=LIGHTS)

    meta = dict(kind="refresh", layer=a.layer, size=[w, h],
                mm_per_px=(2 * lp["end"]) / (w * (1 - 0.06)),
                travel={k: kit.project(cam, ((lp["end"] + 40) * MM, 0, 0))[0] - kit.project(cam, (lp[k] * MM, 0, 0))[0]
                        for k in ("coral", "white")},
                width_px=w)
    with open(a.out + ".json", "w") as f:
        json.dump(meta, f, indent=1)
    if not a.dry:
        kit.render(a.out, samples=a.samples)


if __name__ == "__main__":
    main()
