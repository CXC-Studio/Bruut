"""The pull-to-refresh barbell: a whole Olympic bar seen from the front and a
little to the right, in layers the app stacks as plates slide on.

Run with the bpy module, for example:

    BPY=/opt/bpyenv/bin/python
    $BPY refresh_bar.py --layer bar --width 1080 --out raw/refresh_bar.png
    $BPY refresh_bar.py --layer R45 --width 1080 --out raw/refresh_R45.png

Layers: `bar` (the empty bar), and per side (L, R) `45`, `25`, `10` and
`collar`, each at its loaded place on the sleeve (45 against the shoulder,
then 25, then 10, then the collar). The camera is orthographic, so a layer
sliding along the sleeve is an exact 2D translation of its image.

Draw order in the app, back to front: bar, left collar, 10, 25, 45, then
right 45, 25, 10, collar. The camera sits on the +X side, so along any ray
a larger X is nearer: that order is exact for the plates, and the bar is a
holdout in every plate and collar render (the parts of the bar in front of
a plate cut it out), so the bar can be drawn once, underneath.

Materials, lights and colour come from kit.py; plates and collar from
equipment.py, so this bar matches the bar end and the dumbbells. Every render
writes <out>.json with the canvas size and the projected sleeve axes.
`refresh_export.py` turns them into the asset catalogue and Swift constants.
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
import equipment as eq  # noqa: E402

# A training bar: a little shorter between the shoulders than the 1310 mm
# competition bar, so the plates read bigger at refresh size. Same sleeves.
SHOULDER_X = 560.0          # shoulder face (where the 45 stops), each side
VIEW = dict(az=24.0, el=10.0)
LOAD = ["p45", "p25", "p10"]


def build_side(side):
    """Shoulder and sleeve for one side (+1 right, -1 left), and a shaft
    half. Profiles are eq.bar_end's."""
    obs = []
    prof = [(0, -46), (17.5, -46), (18.5, -45), (18.5, -41), (29.0, -40.5), (31.5, -38),
            (33.5, -36), (33.5, -2.0), (32.0, -0.4), (30.0, 0.0), (0, 0)]
    obs.append(assign(kit.lathe("Shoulder", prof, segs=160), Materials.get("chrome")))
    L = eq.SLEEVE_LEN
    R = eq.SLEEVE_R
    prof = [(0, -1), (R, -1), (R, L - 2.5), (R - 1.2, L - 0.4),
            (R - 2.5, L), (19.0, L), (18.2, L - 2.2), (0, L - 2.2)]
    obs.append(assign(kit.lathe("Sleeve", prof, segs=192), Materials.get("sleeve")))
    for k, xr in enumerate((L - 22, L - 30)):
        g = kit.lathe(f"Groove{k}", [(R + 0.05, xr - 0.6), (R + 0.05, xr + 0.6),
                                     (R - 0.4, xr + 0.2), (R - 0.4, xr - 0.2)], segs=192)
        obs.append(assign(g, Materials.get("chrome")))
    obs.append(assign(kit.lathe("Bolt", [(0, L - 2.2), (7.0, L - 2.2), (7.0, L - 0.6), (6.0, L), (0, L)], segs=64),
                      Materials.get("chrome")))
    for ob in obs:
        place(ob, side, SHOULDER_X)
    return obs


def place(ob, side, x):
    """Lay a lathe object (built round local Z from z = 0 outward) on the bar:
    its z = 0 at |x| on `side`, local +Z pointing away from the centre."""
    ob.rotation_euler = (0, side * math.pi / 2, 0)
    ob.location.x = side * x * MM


def full_bar():
    obs = []
    # the shaft: plain turned ends, knurled grip in between, a centre knurl
    h = SHOULDER_X - 44.0
    obs.append(assign(kit.cylinder_x("ShaftL", eq.SHAFT_R, -h, -h + 120, segs=128), Materials.get("shaft")))
    obs.append(assign(kit.cylinder_x("ShaftR", eq.SHAFT_R, h - 120, h, segs=128), Materials.get("shaft")))
    obs.append(assign(kit.cylinder_x("KnurlL", eq.SHAFT_R, -h + 120, -80, segs=128), Materials.get("knurl")))
    obs.append(assign(kit.cylinder_x("Mid", eq.SHAFT_R, -80, 80, segs=128), Materials.get("shaft")))
    obs.append(assign(kit.cylinder_x("KnurlR", eq.SHAFT_R, 80, h - 120, segs=128), Materials.get("knurl")))
    for side in (1, -1):
        obs += build_side(side)
    return obs


def load_positions():
    """Each loaded piece's inner face, in mm from the centre."""
    at = SHOULDER_X
    out = {}
    for key in LOAD:
        out[key] = at
        at += eq.PLATES[key]["t"]
    out["collar"] = at
    out["end"] = at + eq.COLLAR_W
    return out


def add_piece(key, side):
    """One plate or the collar, loaded on `side`, lettering on both faces."""
    before = set(bpy.data.objects)
    x = load_positions()[key]
    body = eq.collar(0.0) if key == "collar" else eq.plate(key, 0.0)
    if key != "collar" and eq.PLATES[key]["style"] == "bumper":
        # real bumpers are lettered both sides: from this camera the left
        # plates show their inner (z = 0) face
        p = eq.PLATES[key]
        ink = kit.accent(key + "in", p["ink"])
        for rot, pos in ((math.pi / 2, (-132.0, 0)), (-math.pi / 2, (132.0, 0))):
            t = eq.add_text(body, f"{p['label']} LB", 58.0, pos, rot, 0.0, 1.4, ink)
            t.location.z = (1.6 - 0.7) * MM
            t.rotation_euler = (math.pi, 0, -rot)
    for ob in set(bpy.data.objects) - before:
        if ob.parent is None and ob.type in ("MESH", "CURVE", "FONT"):
            place(ob, side, x)
    return body


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    ap = argparse.ArgumentParser()
    ap.add_argument("--layer", required=True,
                    choices=["bar"] + [f"{s}{k}" for s in "LR" for k in ("45", "25", "10", "collar")])
    ap.add_argument("--width", type=int, default=1080)
    ap.add_argument("--samples", type=int, default=48)
    ap.add_argument("--out", required=True)
    ap.add_argument("--dry", action="store_true")
    a = ap.parse_args(argv)

    kit.reset()
    bar = full_bar()
    if a.layer != "bar":
        for ob in bar:
            ob.is_holdout = True
        side = -1 if a.layer[0] == "L" else 1
        key = a.layer[1:]
        add_piece("collar" if key == "collar" else "p" + key, side)

    # frame: the whole bar, with every plate anywhere on either sleeve
    end = SHOULDER_X + eq.SLEEVE_LEN
    Rp = eq.PLATES["p45"]["D"] / 2
    pts = []
    for s in (1, -1):
        for xx in (SHOULDER_X, load_positions()["end"]):
            for k in range(32):
                ang = 2 * math.pi * k / 32
                pts.append((s * xx * MM, Rp * math.cos(ang) * MM, Rp * math.sin(ang) * MM))
        for k in range(16):
            ang = 2 * math.pi * k / 16
            pts.append((s * end * MM, eq.SLEEVE_R * math.cos(ang) * MM, eq.SLEEVE_R * math.sin(ang) * MM))
    cam = kit.camera((0, 0, 0), VIEW["az"], VIEW["el"], 4.0, ortho=True)
    w, h = kit.fit(cam, pts, a.width, margin=0.012)
    kit.studio(cam, (0, 0, 0), size=0.9)

    lp = load_positions()
    axes = {}
    for s, name in ((1, "R"), (-1, "L")):
        axes[name] = dict(shoulder=kit.project(cam, (s * SHOULDER_X * MM, 0, 0)),
                          end=kit.project(cam, (s * end * MM, 0, 0)))
    meta = dict(kind="refresh", layer=a.layer, size=[w, h], axes=axes, sleeve_mm=eq.SLEEVE_LEN,
                loads={k: v - SHOULDER_X for k, v in lp.items()})
    with open(a.out + ".json", "w") as f:
        json.dump(meta, f, indent=1)
    if not a.dry:
        kit.render(a.out, samples=a.samples)


if __name__ == "__main__":
    main()
