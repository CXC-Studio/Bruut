"""Bruut equipment renders: hex dumbbells, Olympic bar layers, gold PR plate.

Run with the bpy module, or with Blender itself
(`blender -b -P equipment.py -- bar --layer ez ...`), for example:

    BPY=/opt/bpyenv/bin/python
    $BPY equipment.py dumbbell --cls medium --view hero --width 1320 --samples 96 --out raw/db_medium_hero.png
    $BPY equipment.py bar --layer bar --width 1920 --out raw/bar_bar.png
    $BPY equipment.py bar --layer p45 --width 1920 --out raw/bar_p45.png
    $BPY equipment.py gold --size large --width 1560 --out raw/gold_large.png

Every render also writes <out>.json beside the PNG: the projected geometry
the Swift views need (label quad, sleeve axis, text band), in render pixels.
`export.py` crops, downsamples and turns those into normalised constants.

Materials, lights and colour live in kit.py and are shared by all modes.
Geometry is in millimetres.
"""
import argparse
import json
import math
import sys
import os

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy            # noqa: E402
import bmesh          # noqa: E402
from mathutils import Vector  # noqa: E402

import kit            # noqa: E402
from kit import MM, Materials, assign  # noqa: E402

# ================================================================ dumbbells
# Head size classes. F = hex across flats, L = head length, d = handle
# diameter (mm). Proportions follow commercial rubber hex dumbbells:
# light ~ 10-25 lb, medium ~ 30-60 lb, heavy ~ 65 lb and up.
DB_CLASSES = {
    "light":  dict(F=100.0, L=66.0, d=29.0),
    "medium": dict(F=134.0, L=96.0, d=32.0),
    "heavy":  dict(F=166.0, L=128.0, d=35.0),
}
GRIP = 128.0          # handle between the ferrules
FERRULE = 12.0        # chrome collar length
RECESS = 1.6          # end-face panel depth
INSET = 7.5           # end-face panel inset from the edge

# Cameras: azimuth swings toward the near (+X) end, elevation looks down.
DB_VIEWS = {
    "hero": dict(az=34.0, el=15.0, dist=1.35, width_mm=None, pair=False),
    "pair": dict(az=34.0, el=15.0, dist=1.45, width_mm=None, pair=True),
    "rack": dict(az=57.0, el=24.0, dist=1.35, width_mm=None, pair=False),
}
PAIR_GAP = 1.10
FACE_POWER = 60.0     # the end-face softbox (see run_dumbbell)       # the second dumbbell sits this many F behind the first


def hex_head(name, F, x_in, x_out, zc, near_end):
    """A hexagonal rubber head between x_in and x_out (x_out > x_in), flats
    top and bottom, with a recessed panel on the outer end face."""
    Rc = F / math.sqrt(3)
    bm = bmesh.new()
    ring_in, ring_out = [], []
    for k in range(6):
        a = math.radians(60 * k)
        y, z = Rc * math.cos(a), Rc * math.sin(a)
        ring_in.append(bm.verts.new((x_in * MM, y * MM, (zc + z) * MM)))
        ring_out.append(bm.verts.new((x_out * MM, y * MM, (zc + z) * MM)))
    f_in = bm.faces.new(ring_in[::-1])
    f_out = bm.faces.new(ring_out)
    for k in range(6):
        bm.faces.new((ring_in[k], ring_in[(k + 1) % 6], ring_out[(k + 1) % 6], ring_out[k]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    # the outer end face (the one pointing away from the handle) gets the panel
    outer = f_out if near_end else f_in
    res = bmesh.ops.inset_region(bm, faces=[outer], thickness=INSET * MM, depth=-RECESS * MM)
    ob = kit.mesh_object(name, bm, smooth=False)
    kit.bevel(ob, 3.2, segments=4, angle=25)
    wn = ob.modifiers.new("WN", "WEIGHTED_NORMAL")
    wn.keep_sharp = True
    return assign(ob, Materials.get("rubber"))


def dumbbell(cls, y_off=0.0, tag=""):
    """Builds one dumbbell along X, resting on z = 0, centred at x = 0,
    offset y_off (mm). Returns geometry info (mm)."""
    c = DB_CLASSES[cls]
    F, L, d = c["F"], c["L"], c["d"]
    zc = F / 2
    g2 = GRIP / 2
    x_head_in = g2 + FERRULE
    x_head_out = x_head_in + L
    obs = []
    for side in (1, -1):
        a, b = sorted((side * x_head_in, side * x_head_out))
        obs.append(hex_head(f"Head{tag}{side}", F, a, b, zc, near_end=(side == 1)))
        # chrome ferrule between head and grip
        fa, fb = sorted((side * g2, side * (x_head_in + 2)))
        fr = kit.cylinder_x(f"Ferrule{tag}{side}", d / 2 + 6.5, fa, fb, bevel=2.0)
        obs.append(assign(fr, Materials.get("chrome")))
    # handle: knurled middle, plain turned ends
    kn = kit.cylinder_x(f"Knurl{tag}", d / 2, -g2 + 9, g2 - 9, segs=128, bevel=0.6)
    obs.append(assign(kn, Materials.get("knurl")))
    for side in (1, -1):
        a, b = sorted((side * (g2 - 9.5), side * (g2 + 2)))
        st = kit.cylinder_x(f"Grip{tag}{side}", d / 2 - 0.5, a, b, segs=96, bevel=0.3)
        obs.append(assign(st, Materials.get("steel")))
    for ob in obs:
        ob.location.y += y_off * MM
        ob.location.z += zc * MM if ob.name.startswith(("Ferrule", "Knurl", "Grip")) else 0
    # the label panel on the near (+X) head's end face, as seen upright
    Rc = F / math.sqrt(3)
    x_face = x_head_out - RECESS
    # centred on the hexagon (its centre is the face's optical centre), as
    # big as fits: at +-0.38 F the hexagon is 0.62 Rc wide each side
    hw = 0.55 * Rc      # half width of the label rectangle
    hh = 0.38 * F       # half height
    quad3d = [(x_face, y_off - hw, zc + hh), (x_face, y_off + hw, zc + hh),
              (x_face, y_off + hw, zc - hh), (x_face, y_off - hw, zc - hh)]
    return dict(F=F, L=L, d=d, zc=zc, x_out=x_head_out, Rc=Rc, quad=quad3d)


def run_dumbbell(a):
    kit.reset()
    v = DB_VIEWS[a.view]
    info = dumbbell(a.cls)
    if v["pair"]:
        dumbbell(a.cls, y_off=DB_CLASSES[a.cls]["F"] * PAIR_GAP, tag="B")
    # frame and light on the heavy class so all classes share one camera
    hv = DB_CLASSES["heavy"]
    hx = GRIP / 2 + FERRULE + hv["L"]
    hR = hv["F"] / math.sqrt(3)
    ys = [-hR, hR + (hv["F"] * PAIR_GAP if v["pair"] else 0)]
    pts = [(x * MM, y * MM, z * MM) for x in (-hx, hx) for y in ys for z in (0, hv["F"])]
    target = Vector((0, sum(ys) / 2 * MM, hv["F"] / 2 * MM))
    cam = kit.camera(target, v["az"], v["el"], v["dist"])
    w, h = kit.fit(cam, pts, a.width, margin=0.025)
    kit.studio(cam, target, size=2 * hx * MM)
    # the label face: a box in its mirror direction gives the end face a
    # soft graded sheen, so it reads as a surface and not a hole
    ctr = Vector((info["x_out"] * MM, 0, info["zc"] * MM))
    kit.face_box(cam, ctr, (1, 0, 0), size=0.32, power=FACE_POWER, offset=(0.0, 0.55), dist=0.9)
    quad = [kit.project(cam, tuple(c * MM for c in p)) for p in info["quad"]]
    # order: top-left, top-right, bottom-right, bottom-left on screen
    top = sorted(quad[:2], key=lambda p: p[0])
    bot = sorted(quad[2:], key=lambda p: p[0])
    meta = dict(kind="dumbbell", cls=a.cls, view=a.view, size=[w, h],
                quad=[top[0], top[1], bot[1], bot[0]])
    with open(a.out + ".json", "w") as f:
        json.dump(meta, f, indent=1)
    if not a.dry:
        kit.render(a.out, samples=a.samples)


# ================================================================ barbell
SHAFT_R = 14.0
SLEEVE_R = 25.0
SLEEVE_LEN = 415.0              # loadable sleeve, from the shoulder face
HOLE_R = 25.6
# Plates: diameter, thickness (mm), style, accent colour (linear RGB).
# Bumpers share the 450 mm competition diameter; iron change plates are
# smaller. Colours follow the lb bumper convention, muted.
PLATES = {
    # colour-coded lb bumpers: full-body coloured rubber, steel hub insert,
    # raised lettering in white (black on yellow), as real plates are
    "p45":  dict(D=450.0, t=64.0, style="bumper", label="45", body=(0.013, 0.048, 0.205), ink=(0.80, 0.80, 0.80)),
    "p35":  dict(D=450.0, t=52.0, style="bumper", label="35", body=(0.520, 0.330, 0.012), ink=(0.012, 0.012, 0.012)),
    "p25":  dict(D=450.0, t=40.0, style="bumper", label="25", body=(0.022, 0.170, 0.050), ink=(0.80, 0.80, 0.80)),
    "p10":  dict(D=450.0, t=27.0, style="bumper", label="10", body=(0.120, 0.120, 0.125), ink=(0.80, 0.80, 0.80)),
    # steel-black change plates
    "p5":   dict(D=200.0, t=20.0, style="iron", label="5"),
    "p2_5": dict(D=160.0, t=16.0, style="iron", label="2.5"),
}
# Kilogram plates: the same two makes in the competition colours (25 red,
# 20 blue, 15 yellow, 10 green), then black change plates.
KILO_PLATES = {
    "k25":   dict(D=450.0, t=64.0, style="bumper", label="25", unit="KG", body=(0.300, 0.014, 0.014), ink=(0.80, 0.80, 0.80)),
    "k20":   dict(D=450.0, t=54.0, style="bumper", label="20", unit="KG", body=(0.013, 0.048, 0.205), ink=(0.80, 0.80, 0.80)),
    "k15":   dict(D=450.0, t=43.0, style="bumper", label="15", unit="KG", body=(0.520, 0.330, 0.012), ink=(0.012, 0.012, 0.012)),
    "k10":   dict(D=450.0, t=32.0, style="bumper", label="10", unit="KG", body=(0.022, 0.170, 0.050), ink=(0.80, 0.80, 0.80)),
    "k5":    dict(D=228.0, t=22.0, style="iron", label="5", unit="KG"),
    "k2_5":  dict(D=190.0, t=18.0, style="iron", label="2.5", unit="KG"),
    "k1_25": dict(D=160.0, t=14.0, style="iron", label="1.25", unit="KG"),
}
ALL_PLATES = {**PLATES, **KILO_PLATES}
# The other bars, each drawn on the standard bar's canvas with its shoulder
# in the same place: loadable sleeve (mm), shaft radius, and how the shaft
# runs away from the shoulder.
BARS = {
    "bar": dict(L=None, shaft=None, style="straight"),
    "short": dict(L=320.0, shaft=12.5, style="straight"),
    "ez": dict(L=245.0, shaft=14.0, style="camber"),
    "trap": dict(L=270.0, shaft=14.0, style="frame"),
}
COLLAR_W = 38.0
COLLAR_R = 44.0
BAR_VIEW = dict(az=11.0, el=9.0)
SHAFT_SHOWN = 150.0             # shaft visible left of the shoulder


def to_x_axis(ob, x=0.0):
    """Lathe objects are built around local Z; lay them along world X."""
    ob.rotation_euler = (0, math.pi / 2, 0)
    ob.location.x = x * MM
    return ob


def tube(name, pts, r):
    """A round bar bent through these points (mm), its corners eased."""
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = r * MM
    cu.bevel_resolution = 12
    # ease every corner: a short curve in place of the point
    path = [Vector(pts[0])]
    for a, b, c in zip(pts, pts[1:], pts[2:]):
        a, b, c = Vector(a), Vector(b), Vector(c)
        e = min(16.0, (b - a).length * 0.45, (c - b).length * 0.45)
        p, q = b + (a - b).normalized() * e, b + (c - b).normalized() * e
        for i in range(9):
            t = i / 8
            path.append(p * (1 - t) ** 2 + b * 2 * t * (1 - t) + q * t ** 2)
    path.append(Vector(pts[-1]))
    sp = cu.splines.new("POLY")
    sp.points.add(len(path) - 1)
    for i, v in enumerate(path):
        sp.points[i].co = (v.x * MM, v.y * MM, v.z * MM, 1)
    sp.use_smooth = True
    ob = kit.link(bpy.data.objects.new(name, cu))
    cu.materials.append(Materials.get("shaft"))
    return ob


def bar_end(kind="bar"):
    b = BARS[kind]
    L = b["L"] or SLEEVE_LEN
    r = b["shaft"] or SHAFT_R
    obs = []
    if b["style"] == "camber":
        # the EZ bar's zigzag grip, which starts right by the shoulder
        obs.append(tube("Shaft", [(-40, 0, 0), (-62, 0, 0), (-104, 0, -30), (-150, 0, 22), (-200, 0, -30), (-260, 0, 0)], r))
    elif b["style"] == "frame":
        # the trap bar's frame: two arms opening round the lifter
        for side in (1, -1):
            obs.append(tube(f"Arm{side}", [(-34, 0, 0), (-56, side * 8, 0), (-210, side * 215, 0), (-420, side * 215, 0)], r))
    else:
        shaft = kit.cylinder_x("Shaft", r, -600, -40, segs=128)
        obs.append(assign(shaft, Materials.get("shaft")))
    # shoulder: bushing seal ring, then the collar flange the plates stop on
    prof = [(0, -46), (17.5, -46), (18.5, -45), (18.5, -41), (29.0, -40.5), (31.5, -38),
            (33.5, -36), (33.5, -2.0), (32.0, -0.4), (30.0, 0.0), (0, 0)]
    sh = to_x_axis(kit.lathe("Shoulder", prof, segs=160))
    sh.rotation_euler = (0, math.pi / 2, 0)
    obs.append(assign(sh, Materials.get("chrome")))
    # sleeve: satin chrome, chamfered end, recessed end cap with a bolt
    prof = [(0, -1), (SLEEVE_R, -1), (SLEEVE_R, L - 2.5), (SLEEVE_R - 1.2, L - 0.4),
            (SLEEVE_R - 2.5, L), (19.0, L), (18.2, L - 2.2), (0, L - 2.2)]
    sl = to_x_axis(kit.lathe("Sleeve", prof, segs=192))
    obs.append(assign(sl, Materials.get("sleeve")))
    # two shallow machined rings near the end, as on most sleeves
    for k, xr in enumerate((L - 22, L - 30)):
        g = to_x_axis(kit.lathe(f"Groove{k}", [(SLEEVE_R + 0.05, xr - 0.6), (SLEEVE_R + 0.05, xr + 0.6),
                                                (SLEEVE_R - 0.4, xr + 0.2), (SLEEVE_R - 0.4, xr - 0.2)], segs=192))
        assign(g, Materials.get("chrome"))
    bolt = to_x_axis(kit.lathe("Bolt", [(0, L - 2.2), (7.0, L - 2.2), (7.0, L - 0.6), (6.0, L), (0, L)], segs=64))
    assign(bolt, Materials.get("chrome"))
    return obs


def add_text(parent, body, size_mm, local_xy, rot_z, z_face, height_mm, mat):
    cu = bpy.data.curves.new("T" + body, "FONT")
    cu.body = body
    cu.align_x = "CENTER"
    cu.align_y = "CENTER"
    cu.size = size_mm * MM
    cu.extrude = height_mm / 2 * MM
    cu.bevel_depth = 0.25 * MM
    cu.bevel_resolution = 2
    cu.space_character = 1.05
    ob = kit.link(bpy.data.objects.new("T" + body, cu))
    ob.parent = parent
    ob.location = (local_xy[0] * MM, local_xy[1] * MM, (z_face + height_mm / 2) * MM)
    ob.rotation_euler = (0, 0, rot_z)
    cu.materials.append(mat)
    return ob


def plate(key, x=0.0):
    p = ALL_PLATES[key]
    unit = p.get("unit", "LB")
    R, t = p["D"] / 2, p["t"]
    if p["style"] == "bumper":
        # rubber body with a raised outer lip on both faces
        f = 1.6
        prof = [(64.0, f + 0.8), (66.0, f), (190.0, f), (198.0, 0.0), (R, 0.0), (R, t),
                (198.0, t), (190.0, t - f), (66.0, t - f), (64.0, t - f - 0.8)]
        prof = kit.fillet(prof + [prof[0]], 7.0, steps=4)[:-1]
        body = to_x_axis(kit.lathe("Plate", prof, segs=200), x)
        assign(body, kit.rubber_material("Bumper" + key, p["body"]))
        # stainless hub insert
        hub = [(HOLE_R, 1.6), (HOLE_R + 1.6, 0.8), (64.5, 0.8), (64.5, t - 0.8), (HOLE_R + 1.6, t - 0.8), (HOLE_R, t - 1.6)]
        hb = to_x_axis(kit.lathe("Hub", hub, segs=160), x)
        assign(hb, Materials.get("steel"))
        # raised, paint-filled lettering, big enough to read at app size
        ink = kit.accent(key, p["ink"])
        for rot, pos in ((math.pi / 2, (-132.0, 0)), (-math.pi / 2, (132.0, 0))):
            add_text(body, f"{p['label']} {unit}", 58.0, pos, rot, t - f, 1.4, ink)
        return body
    # cast iron change plate: hub, recessed dish, raised rim
    dish = 3.2 if t > 18 else 2.6
    prof = [(HOLE_R, 0.8), (HOLE_R + 1.2, 0.0), (40.0, 0.0), (46.0, dish), (R - 20.0, dish), (R - 14.0, 0.0),
            (R, 0.0), (R, t), (R - 14.0, t), (R - 20.0, t - dish), (46.0, t - dish), (40.0, t),
            (HOLE_R + 1.2, t), (HOLE_R, t - 0.8)]
    prof = kit.fillet(prof + [prof[0]], 3.0, steps=4)[:-1]
    body = to_x_axis(kit.lathe("Plate", prof, segs=200), x)
    assign(body, Materials.get("iron"))
    ry = (46.0 + R - 20.0) / 2
    for rot, pos in ((math.pi / 2, (-ry, 0)), (-math.pi / 2, (ry, 0))):
        add_text(body, f"{p['label']} {unit}", min(20.0, (R - 66.0) * 0.36), pos, rot, t - dish, 1.0, Materials.get("iron"))
    return body


def collar(x=0.0):
    """Lock collar: black anodised clamp ring with a steel lever over the top."""
    W, R = COLLAR_W, COLLAR_R
    prof = [(SLEEVE_R + 0.6, 1.0), (SLEEVE_R + 1.6, 0.0), (R - 2.5, 0.0), (R, 2.5), (R, W - 2.5),
            (R - 2.5, W), (SLEEVE_R + 1.6, W), (SLEEVE_R + 0.6, W - 1.0)]
    body = to_x_axis(kit.lathe("Collar", prof, segs=160), x)
    assign(body, Materials.get("anodised"))
    # bright machined chamfer ring on the outer face
    ch = kit.lathe("CollarChamfer", [(R - 7.0, W + 0.05), (R - 2.6, W + 0.05), (R - 2.6, W - 0.3), (R - 7.0, W - 0.3)], segs=160)
    ch.parent = body
    assign(ch, Materials.get("chrome"))
    # lever: a flat band over the top, hinged at one end
    cu = bpy.data.curves.new("Lever", "CURVE")
    cu.dimensions = "2D"
    cu.extrude = 7.0 * MM
    cu.bevel_depth = 2.2 * MM
    cu.bevel_resolution = 3
    sp = cu.splines.new("POLY")
    n = 28
    a0, a1 = math.radians(130), math.radians(245)
    sp.points.add(n)
    for i in range(n + 1):
        a = a0 + (a1 - a0) * i / n
        rr = R + 4.0 + 1.5 * math.sin(math.pi * i / n)
        sp.points[i].co = (rr * math.cos(a) * MM, rr * math.sin(a) * MM, 0, 1)
    lev = kit.link(bpy.data.objects.new("Lever", cu))
    lev.parent = body
    lev.location = (0, 0, W / 2 * MM)
    cu.materials.append(Materials.get("steel"))
    # hinge boss and the lever's grip tab
    for nm, ang, rr, r2 in (("Hinge", a0, R + 3.0, 6.5), ("Tab", a1, R + 7.0, 5.0)):
        bx = kit.lathe(nm, [(0, -9), (r2, -9), (r2, 9), (0, 9)], segs=48)
        bx.parent = body
        bx.location = (rr * math.cos(ang) * MM, rr * math.sin(ang) * MM, W / 2 * MM)
        assign(bx, Materials.get("steel" if nm == "Tab" else "anodised"))
    return body


def run_bar(a):
    kit.reset()
    layer = a.layer
    L = SLEEVE_LEN
    bar_end(layer if layer in BARS else "bar")
    if layer not in BARS:
        # the bar stays in the scene for light (shadows, reflections) but
        # not for the camera
        for ob in bpy.context.scene.objects:
            ob.visible_camera = False
        if layer == "collar":
            collar(0.0)
        else:
            plate(layer, 0.0)
    # canvas: shaft stub, shoulder, sleeve and the biggest plate anywhere on it
    Rmax = PLATES["p45"]["D"] / 2
    pts = []
    for xx in (-SHAFT_SHOWN, ):
        pts += [(xx * MM, 0, SHAFT_R * MM), (xx * MM, 0, -SHAFT_R * MM)]
    for xx in (0.0, L):
        for k in range(24):
            ang = 2 * math.pi * k / 24
            pts.append((xx * MM, Rmax * math.cos(ang) * MM, Rmax * math.sin(ang) * MM))
    cam = kit.camera((L * 0.3 * MM, 0, 0), BAR_VIEW["az"], BAR_VIEW["el"], 3.0, ortho=True)
    w, h = kit.fit(cam, pts, a.width, margin=0.01)
    # the rig's right rim strip sits in the mirror direction of the plates'
    # outer faces from this angle and greys them out: the bar goes without it
    kit.studio(cam, (L * 0.3 * MM, 0, 0), size=0.62, skip=("RimR",))
    # geometry: the axis line and the sleeve's cross-section ellipse
    p0 = kit.project(cam, (0, 0, 0))
    pL = kit.project(cam, (L * MM, 0, 0))
    ring = [kit.project(cam, (0, SLEEVE_R * math.cos(2 * math.pi * k / 48) * MM,
                              SLEEVE_R * math.sin(2 * math.pi * k / 48) * MM)) for k in range(48)]
    rimpts = {}
    for key, p in ALL_PLATES.items():
        r = p["D"] / 2
        rimpts[key] = [kit.project(cam, (0, r * math.cos(2 * math.pi * k / 48) * MM,
                                         r * math.sin(2 * math.pi * k / 48) * MM)) for k in range(48)]
    meta = dict(kind="bar", layer=layer, size=[w, h], axis=[p0, pL], sleeve_mm=L,
                sleeve_ring=ring, collar_w=COLLAR_W, collar_r=COLLAR_R,
                plates={k: dict(t=v["t"], D=v["D"]) for k, v in ALL_PLATES.items()}, rims=rimpts,
                sleeves={k: (v["L"] or L) for k, v in BARS.items()})
    with open(a.out + ".json", "w") as f:
        json.dump(meta, f, indent=1)
    if not a.dry:
        kit.render(a.out, samples=a.samples)


# ================================================================ gold award
# Not a weight plate: a thick turned-gold medallion with a calm central field
# for the app's text. The ornate work lives on the rim: a polished bevel, a
# reeded (coin-milled) edge, a band of raised plate-style teeth, fine turned
# grooves and a bead ring framing the field. The field itself is dark satin
# enamel (or satin gold with --field satin), so text on it reads at a glance.
GOLD_R = 225.0
GOLD_T = 46.0
GOLD_FIELD = 150.0          # the flat text field
GOLD_BEAD = (150.0, 160.0)  # polished bead ring round the field
GOLD_BAND = (162.0, 199.0)  # the rim band with the teeth
GOLD_LIP = (199.0, 214.0)   # raised lip, then the bevel out to GOLD_R
GOLD_TEETH = 40
GOLD_STAR = 108.0           # emblem radius (compact version)
GOLD_VIEW = {"large": dict(el=8.0), "small": dict(el=6.0)}
# The face is a near-mirror pointed at the lens, so it shows whatever is
# behind the camera: a softbox just above the lens gives the gold its sheen,
# graded top to bottom, and the turned grain fans it out radially.
GOLD_LIGHTS = [
    ("Front", (-0.35, 0.95, 2.20), (1.30, 0.55), 55, "softbox above the lens: the face's graded sheen"),
    ("FrontLow", (0.55, -1.05, 2.0), (1.10, 0.25), 25, "dim strip below the lens: the lower lip"),
]


def gold_award(field="enamel", emblem=False):
    t, R = GOLD_T, GOLD_R
    zf = t - 7.0                     # field depth
    zb = t - 3.0                     # band level
    prof = [(0.0, 0.0), (R - 4.0, 0.0), (R, 4.0), (R, t - 12.0),
            (GOLD_LIP[1] + 2.0, t), (GOLD_LIP[0] + 1.0, t), (GOLD_LIP[0] - 1.0, zb),
            (GOLD_BAND[0], zb), (GOLD_BEAD[1], zb - 0.5),
            (GOLD_BEAD[1] - 2.0, t - 0.8), (GOLD_BEAD[0] + 2.0, t - 0.8), (GOLD_BEAD[0], zf + 0.5),
            (GOLD_FIELD - 0.5, zf), (0.0, zf)]
    prof = kit.fillet(prof, 2.0, steps=4)
    ob = kit.lathe("Award", prof, segs=320)
    assign(ob, Materials.get("gold"))
    # reeded edge: a separate band on the cylinder with the milling as bump
    edge = kit.lathe("Reeds", [(R + 0.05, 6.0), (R + 0.05, t - 14.0), (R - 1.0, t - 14.0), (R - 1.0, 6.0)], segs=320)
    edge.parent = ob
    assign(edge, Materials.get("gold_reeded"))
    # the field: dark satin enamel, or satin (un-turned) gold
    fd = kit.lathe("Field", [(0.0, zf + 0.15), (GOLD_FIELD + 0.2, zf + 0.15), (GOLD_FIELD + 0.2, zf - 0.5), (0.0, zf - 0.5)], segs=256)
    fd.parent = ob
    assign(fd, Materials.get("enamel" if field == "enamel" else "gold_satin"))
    # raised plate-style teeth round the band
    bm = bmesh.new()
    r0, r1 = GOLD_BAND[0] + 5.0, GOLD_BAND[1] - 5.0
    for k in range(GOLD_TEETH):
        a = 2 * math.pi * k / GOLD_TEETH
        hw0, hw1 = 0.020, 0.028           # half angle at inner / outer radius
        pts = [(r0, a - hw0), (r1, a - hw1), (r1, a + hw1), (r0, a + hw0)]
        lo = [bm.verts.new((r * math.cos(q) * MM, r * math.sin(q) * MM, zb * MM)) for r, q in pts]
        hi = [bm.verts.new((r * math.cos(q) * MM, r * math.sin(q) * MM, (zb + 2.2) * MM)) for r, q in pts]
        bm.faces.new(hi)
        for i in range(4):
            bm.faces.new((lo[i], lo[(i + 1) % 4], hi[(i + 1) % 4], hi[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    teeth = kit.mesh_object("Teeth", bm, smooth=False)
    kit.bevel(teeth, 0.5, segments=2, angle=30)
    teeth.parent = ob
    assign(teeth, Materials.get("gold"))
    # fine turned grooves on the lip
    for k, r in enumerate((GOLD_LIP[0] + 5.0, GOLD_LIP[0] + 10.0)):
        g = kit.lathe(f"GG{k}", [(r - 0.6, t + 0.02), (r + 0.6, t + 0.02), (r + 0.3, t - 0.4), (r - 0.3, t - 0.4)], segs=320)
        g.parent = ob
        assign(g, Materials.get("gold_dark"))
    if emblem:
        # a raised polished five-point star in the field (the compact award)
        bm = bmesh.new()
        n = 5
        top, bot = [], []
        for i in range(2 * n):
            rr = GOLD_STAR if i % 2 == 0 else GOLD_STAR * 0.42
            q = math.pi / 2 + math.pi * i / n
            top.append(bm.verts.new((rr * math.cos(q) * MM, rr * math.sin(q) * MM, (zf + 4.0) * MM)))
            bot.append(bm.verts.new((rr * math.cos(q) * MM, rr * math.sin(q) * MM, (zf - 0.2) * MM)))
        c = bm.verts.new((0, 0, (zf + 6.0) * MM))
        for i in range(2 * n):
            j = (i + 1) % (2 * n)
            bm.faces.new((top[i], top[j], c))
            bm.faces.new((bot[i], bot[j], top[j], top[i]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        st = kit.mesh_object("Star", bm, smooth=False)
        st.parent = ob
        assign(st, Materials.get("gold_polished"))
    # local Z (the face normal) toward the camera (-Y)
    ob.rotation_euler = (math.pi / 2, 0, 0)
    return ob


def run_gold(a):
    kit.reset()
    gold_award(field=a.field, emblem=(a.size == "small"))
    v = GOLD_VIEW[a.size]
    R, t = GOLD_R, GOLD_T
    pts = []
    for yy in (0.0, -t):
        for k in range(48):
            ang = 2 * math.pi * k / 48
            pts.append((R * math.cos(ang) * MM, yy * MM, R * math.sin(ang) * MM))
    target = (0, -t / 2 * MM, 0)
    cam = kit.camera(target, 0.0, v["el"], 3.0, ortho=True)
    w, h = kit.fit(cam, pts, a.width, margin=0.01)
    kit.studio(cam, target, size=0.5, extra=GOLD_LIGHTS)
    zf = t - 7.0

    def ring(r, z):
        return [kit.project(cam, (r * math.cos(2 * math.pi * k / 64) * MM, -z * MM,
                                  r * math.sin(2 * math.pi * k / 64) * MM)) for k in range(64)]
    meta = dict(kind="gold", size=[w, h], center=kit.project(cam, (0, -zf * MM, 0)),
                band=[ring(GOLD_BAND[0], t - 3.0), ring(GOLD_BAND[1], t - 3.0)],
                hub=ring(GOLD_STAR, zf), dish=ring(GOLD_FIELD, zf), field=ring(GOLD_FIELD, zf), el=v["el"])
    with open(a.out + ".json", "w") as f:
        json.dump(meta, f, indent=1)
    if not a.dry:
        kit.render(a.out, samples=a.samples)


# ================================================================ main
def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="mode", required=True)
    d = sub.add_parser("dumbbell")
    d.add_argument("--cls", choices=list(DB_CLASSES), required=True)
    d.add_argument("--view", choices=list(DB_VIEWS), required=True)
    b = sub.add_parser("bar")
    b.add_argument("--layer", choices=list(BARS) + ["collar"] + list(ALL_PLATES), required=True)
    g = sub.add_parser("gold")
    g.add_argument("--size", choices=list(GOLD_VIEW), required=True)
    g.add_argument("--field", choices=["enamel", "satin"], default="enamel")
    for p in (d, b, g):
        p.add_argument("--width", type=int, default=800)
        p.add_argument("--samples", type=int, default=64)
        p.add_argument("--out", required=True)
        p.add_argument("--dry", action="store_true", help="geometry JSON only, no render")
    a = ap.parse_args(argv)
    {"dumbbell": run_dumbbell, "bar": run_bar, "gold": run_gold}[a.mode](a)


if __name__ == "__main__":
    main()
