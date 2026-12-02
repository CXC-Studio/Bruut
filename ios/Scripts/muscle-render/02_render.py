"""Step 2: build the figure from za_slim.blend and render it.

Run:
  /opt/bpyenv/bin/python -I 02_render.py --lib work/za_slim.blend --out work/raw \
      [--views front,back] [--height 1050] [--ss 2] [--samples 96] [--passes beauty,id]

Writes, per view, into --out:
  <view>_beauty.png  8-bit RGBA, (height*ss) tall: the shaded figure on a
                     transparent background, Cycles + OIDN.
  <view>_id.npz      float32 arrays at (height*idss): obj (object index, 0 =
                     background), grp (group index into GROUP_ORDER + 1, 0 =
                     none) and depth (view z, metres). One sample per pixel, no
                     pixel filter, so every value is exact. 03_post.py turns
                     this into antialiased masks and crease lines.
  objects.json       index -> object name, group.

Only Blender's own Python runs here; nothing in the source .blend executes.
"""
import argparse
import json
import math
import os
import re
import sys
import time

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import muscle_groups as MG  # noqa: E402

ap = argparse.ArgumentParser()
ap.add_argument("--lib", required=True)
ap.add_argument("--out", required=True)
ap.add_argument("--views", default="front,back")
ap.add_argument("--height", type=int, default=1050, help="final image height, px")
ap.add_argument("--ss", type=int, default=2, help="beauty supersampling factor")
ap.add_argument("--idss", type=int, default=4, help="id-pass supersampling factor")
ap.add_argument("--samples", type=int, default=96)
ap.add_argument("--passes", default="beauty,id")
ap.add_argument("--exposure", type=float, default=0.0)
ap.add_argument("--zoom", default="", help="cx,cz,size: render a square close-up")
ap.add_argument("--inflate", type=float, default=1.0, help="scale for MG.INFLATE")
args = ap.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:])
os.makedirs(args.out, exist_ok=True)

# Framing, in Blender units (metres). The body spans z 0 .. 1.79 (hair).
ORTHO = 1.84
CENTER_Z = 0.895
ASPECT = 0.52  # width / height of the render; 03_post.py crops it

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
with bpy.data.libraries.load(args.lib) as (src, dst):
    dst.collections = ["BRUUT"]
lib_col = dst.collections[0]


def base_name(n):
    return re.sub(r"\.(l|r)$", "", n)


def bbox(me):
    co = np.empty(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    return co, co.min(0), co.max(0)


# ---------------------------------------------------------------- selection
keep = []
for o in lib_col.objects:
    tag, mat0, name = o["za_tag"], o["za_mat0"], base_name(o.name)
    co, mn, mx = bbox(o.data)
    if tag == "M":
        if mat0 in MG.DROP_MATS or name in MG.DROP_NAMES:
            continue
        if mn[2] > 1.52:  # muscles of the face and scalp: the skin head covers them
            continue
        if mx[2] < 0.875 and abs(co[:, 0]).min() > 0.17:  # intrinsic hand
            continue
        if mx[2] < 0.06:  # intrinsic foot
            continue
        kind = "tendon" if mat0 in ("Tendon", "Ligament", "Cartilage") else "muscle"
    elif tag == "B":
        kind = "bone"
    elif tag == "S":
        if name in MG.HAIR:
            kind = "hair"
        elif name in MG.SKIN_HEAD or name in MG.SKIN_HAND or name in MG.SKIN_FOOT:
            kind = "skin"
        else:
            continue
    elif tag == "E":
        if name == "Cornea":
            continue
        kind = "iris" if name == "Iris" else "sclera"
    else:
        continue
    keep.append((o, kind, name, co, mn, mx))

col = bpy.data.collections.new("figure")
sc.collection.children.link(col)

# ---------------------------------------------------------------- materials
MUSCLE_GREY = 0.50
STRIPE_SCALE = 2 * math.pi / (20 * 0.0055)  # Blender wave X: sin(20*scale*x); 5.5 mm period
STRIPE_DEPTH = 0.16


def node(nt, t, **kw):
    n = nt.nodes.new(t)
    for k, v in kw.items():
        setattr(n, k, v)
    return n


def principled(name, rgb, rough=0.55, spec=0.35):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*rgb, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Specular IOR Level"].default_value = spec
    return m, b


def add_ao(m, b, dist, amount, color_socket=None):
    """Multiply the base colour by local ambient occlusion: the dark
    engraving-like creases of an anatomical plate."""
    nt = m.node_tree
    ao = node(nt, "ShaderNodeAmbientOcclusion", samples=16, only_local=False)
    ao.inputs["Distance"].default_value = dist
    pw = node(nt, "ShaderNodeMath", operation="POWER")
    nt.links.new(ao.outputs["AO"], pw.inputs[0])
    pw.inputs[1].default_value = amount
    mul = node(nt, "ShaderNodeMix", data_type="RGBA", blend_type="MULTIPLY")
    mul.inputs["Factor"].default_value = 1.0
    if color_socket is None:
        mul.inputs["A"].default_value = b.inputs["Base Color"].default_value[:]
    else:
        nt.links.new(color_socket, mul.inputs["A"])
    nt.links.new(pw.outputs[0], mul.inputs["B"])
    nt.links.new(mul.outputs["Result"], b.inputs["Base Color"])


def muscle_material():
    """Pale muscle with fibre striation. The mesh carries two per-vertex
    attributes from fibre_coords(): fs runs across the fibres and ft along
    them (metres). Wave bands along fs, wobbled by a noise that varies
    slowly along the fibre, read as bundles of fibres; a broader noise
    breaks up the regularity."""
    m, b = principled("muscle", (0.50, 0.50, 0.50), rough=0.5, spec=0.4)
    nt = m.node_tree
    fs = node(nt, "ShaderNodeAttribute", attribute_name="fs")
    ft = node(nt, "ShaderNodeAttribute", attribute_name="ft")
    mt = node(nt, "ShaderNodeMath", operation="MULTIPLY")
    nt.links.new(ft.outputs["Fac"], mt.inputs[0])
    mt.inputs[1].default_value = 0.12  # stretch the wobble along the fibre
    cx = node(nt, "ShaderNodeCombineXYZ")
    nt.links.new(fs.outputs["Fac"], cx.inputs["X"])
    nt.links.new(mt.outputs[0], cx.inputs["Y"])
    wv = node(nt, "ShaderNodeTexWave", wave_type="BANDS", bands_direction="X",
              wave_profile="SIN")
    wv.inputs["Scale"].default_value = STRIPE_SCALE
    wv.inputs["Distortion"].default_value = 3.0
    wv.inputs["Detail"].default_value = 2.0
    wv.inputs["Detail Scale"].default_value = 0.6
    wv.inputs["Detail Roughness"].default_value = 0.5
    nt.links.new(cx.outputs[0], wv.inputs["Vector"])
    nz = node(nt, "ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 18.0
    nz.inputs["Detail"].default_value = 2.0
    nt.links.new(cx.outputs[0], nz.inputs["Vector"])
    mix = node(nt, "ShaderNodeMix", data_type="FLOAT")
    mix.inputs["Factor"].default_value = 0.25
    nt.links.new(wv.outputs["Fac"], mix.inputs["A"])
    nt.links.new(nz.outputs["Fac"], mix.inputs["B"])
    cr = node(nt, "ShaderNodeMapRange")
    nt.links.new(mix.outputs["Result"], cr.inputs["Value"])
    cr.inputs["To Min"].default_value = 1.0 - STRIPE_DEPTH
    cr.inputs["To Max"].default_value = 1.02
    base = node(nt, "ShaderNodeMix", data_type="RGBA", blend_type="MULTIPLY")
    base.inputs["Factor"].default_value = 1.0
    base.inputs["A"].default_value = (MUSCLE_GREY,) * 3 + (1,)
    nt.links.new(cr.outputs[0], base.inputs["B"])
    add_ao(m, b, 0.035, 1.6, base.outputs["Result"])
    bump = node(nt, "ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.22
    bump.inputs["Distance"].default_value = 0.001
    nt.links.new(wv.outputs["Fac"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], b.inputs["Normal"])
    return m


MAT = {
    "muscle": muscle_material(),
}
m, b = principled("tendon", (0.58, 0.58, 0.57), rough=0.35, spec=0.5)
add_ao(m, b, 0.035, 1.6)
MAT["tendon"] = m
m, b = principled("bone", (0.60, 0.60, 0.58), rough=0.5)
add_ao(m, b, 0.035, 1.6)
MAT["bone"] = m
m, b = principled("skin", (0.52, 0.52, 0.52), rough=0.5, spec=0.35)
add_ao(m, b, 0.03, 1.3)
MAT["skin"] = m
m, b = principled("hair", (0.06, 0.06, 0.06), rough=0.7)
MAT["hair"] = m
m, b = principled("sclera", (0.7, 0.7, 0.7), rough=0.2)
MAT["sclera"] = m
m, b = principled("iris", (0.05, 0.05, 0.05), rough=0.2)
MAT["iris"] = m

# ---------------------------------------------------------------- objects
index = {}
gidx = {g: i + 1 for i, g in enumerate(MG.GROUP_ORDER)}


def fibre_coords(co, name):
    side = 1.0 if co[:, 0].mean() >= 0 else -1.0
    X = co[:, 0] * side
    Z = co[:, 2]
    P = np.stack([X, Z], 1)
    spec = MG.FIBRES.get(name, ("pca",))
    if spec[0] == "fan":
        mn, mx = P.min(0), P.max(0)
        C = np.array([mn[0] + spec[1] * (mx[0] - mn[0]), mn[1] + spec[2] * (mx[1] - mn[1])])
        d = P - C
        r = np.linalg.norm(d, axis=1) + 1e-6
        m = (d / r[:, None]).mean(0)
        m /= np.linalg.norm(m) + 1e-9
        ang = np.arctan2(m[0] * d[:, 1] - m[1] * d[:, 0], d @ m)
        return ang * r.mean(), r
    if spec[0] == "dir":
        a = np.array(spec[1:], float)
    else:
        c = P - P.mean(0)
        w, v = np.linalg.eigh(c.T @ c)
        a = v[:, 1]
    a /= np.linalg.norm(a)
    perp = np.array([-a[1], a[0]])
    return P @ perp, P @ a


def carve_abs(me, co):
    """BodyParts3D's rectus abdominis has no tendinous intersections, so the
    'six-pack' is missing. Press three shallow grooves across the front of
    the muscle at the usual levels (umbilicus, xiphoid and halfway)."""
    nrm = np.empty(len(me.vertices) * 3, np.float32)
    me.vertex_normals.foreach_get("vector", nrm)
    nrm = nrm.reshape(-1, 3)
    z0, z1 = co[:, 2].min(), co[:, 2].max()
    h = (co[:, 2] - z0) / (z1 - z0)
    front = np.clip(-nrm[:, 1] * 2.0, 0, 1)  # faces the camera (-y)
    d = np.zeros(len(co), np.float32)
    for lv, depth in ((0.43, 0.0045), (0.63, 0.005), (0.81, 0.0045)):
        d += depth * np.exp(-(((h - lv) * (z1 - z0)) / 0.007) ** 2)
    co = co - nrm * (d * front)[:, None]
    me.vertices.foreach_set("co", co.ravel())
    me.update()


t0 = time.time()
for i, (o, kind, name, co, mn, mx) in enumerate(keep, start=1):
    col.objects.link(o)
    me = o.data
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    group = MG.NAME_TO_GROUP.get(name) if o["za_tag"] == "M" else None
    o.pass_index = i
    o["bruut_gid"] = float(gidx[group]) if group else 0.0
    index[i] = {"name": o.name, "kind": kind, "group": group}
    me.materials.clear()
    if kind == "muscle":
        me.materials.append(MAT["muscle"])
        me.materials.append(MAT["tendon"])
        if name == "Rectus abdominis muscle":
            carve_abs(me, co)
        fs, ft = fibre_coords(co, name)
        for an, val in (("fs", fs), ("ft", ft)):
            at = me.attributes.new(an, "FLOAT", "POINT")
            at.data.foreach_set("value", val.astype(np.float32))
        amt = MG.INFLATE.get(group, 0.0) * args.inflate
        if amt:
            d = o.modifiers.new("inflate", "DISPLACE")
            d.direction = "NORMAL"
            d.mid_level = 0.0
            d.strength = amt
    else:
        me.materials.append(MAT[kind])
        me.materials.append(MAT[kind])
    if o["za_subsurf"] or kind in ("skin",):
        s = o.modifiers.new("subsurf", "SUBSURF")
        s.levels = s.render_levels = 2
print(f"built {len(keep)} objects in {time.time() - t0:.1f}s")
json.dump(index, open(os.path.join(args.out, "objects.json"), "w"), indent=0)

# ---------------------------------------------------------------- lights
rig = bpy.data.objects.new("rig", None)
sc.collection.objects.link(rig)


def area(name, loc, energy, size, color=(1, 1, 1)):
    L = bpy.data.lights.new(name, "AREA")
    L.energy = energy
    L.size = size
    L.color = color
    ob = bpy.data.objects.new(name, L)
    ob.location = loc
    sc.collection.objects.link(ob)
    ob.parent = rig
    tr = ob.constraints.new("TRACK_TO")
    tgt = bpy.data.objects.get("target") or bpy.data.objects.new("target", None)
    if tgt.name not in sc.collection.objects:
        sc.collection.objects.link(tgt)
        tgt.location = (0, 0, 1.0)
    tr.target = tgt
    tr.track_axis = "TRACK_NEGATIVE_Z"
    tr.up_axis = "UP_Y"
    return ob


# Camera looks along +y for the front. Key high and to the figure's right
# (image left), a softer fill opposite, a top light for the shoulders, and
# two rims from behind so the silhouette never sinks into a black UI.
area("key", (-2.2, -3.2, 2.9), 1100, 2.5)
area("fill", (2.6, -3.0, 1.2), 420, 3.0)
area("top", (0.0, -0.6, 4.0), 260, 2.0)
area("rimL", (-2.6, 2.2, 1.6), 380, 1.5)
area("rimR", (2.6, 2.2, 1.6), 380, 1.5)
area("under", (0.0, -3.0, -1.5), 120, 3.0)

w = bpy.data.worlds.new("world")
sc.world = w
w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (1, 1, 1, 1)
w.node_tree.nodes["Background"].inputs[1].default_value = 0.22

cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
sc.collection.objects.link(cam)
cam.data.type = "ORTHO"
cam.data.ortho_scale = ORTHO
cam.data.clip_start = 0.1
cam.data.clip_end = 20
sc.camera = cam

# ---------------------------------------------------------------- render settings
r = sc.render
r.engine = "CYCLES"
r.film_transparent = True
r.threads_mode = "FIXED"
r.threads = os.cpu_count() or 4
sc.cycles.device = "CPU"
sc.view_settings.view_transform = "Standard"
sc.view_settings.look = "None"
sc.view_settings.exposure = args.exposure
sc.view_settings.gamma = 1.0
sc.cycles.max_bounces = 4
sc.cycles.diffuse_bounces = 3
sc.cycles.glossy_bounces = 2
sc.cycles.transparent_max_bounces = 4

idmat = bpy.data.materials.new("id")
idmat.use_nodes = True
nt = idmat.node_tree
for n in list(nt.nodes):
    if n.type != "OUTPUT_MATERIAL":
        nt.nodes.remove(n)
oi = node(nt, "ShaderNodeObjectInfo")
ga = node(nt, "ShaderNodeAttribute", attribute_type="OBJECT", attribute_name="bruut_gid")
cd = node(nt, "ShaderNodeCameraData")
cx = node(nt, "ShaderNodeCombineXYZ")
nt.links.new(oi.outputs["Object Index"], cx.inputs["X"])
nt.links.new(ga.outputs["Fac"], cx.inputs["Y"])
nt.links.new(cd.outputs["View Z Depth"], cx.inputs["Z"])
em = node(nt, "ShaderNodeEmission")
em.inputs["Strength"].default_value = 1.0
nt.links.new(cx.outputs[0], em.inputs["Color"])
nt.links.new(em.outputs[0], nt.nodes["Material Output"].inputs["Surface"])


def place(view):
    if view == "front":
        cam.location = (zx if args.zoom else 0, -6, CENTER_Z)
        cam.rotation_euler = (math.radians(90), 0, 0)
        rig.rotation_euler = (0, 0, 0)
    else:
        cam.location = (-zx if args.zoom else 0, 6, CENTER_Z)
        cam.rotation_euler = (math.radians(90), 0, math.radians(180))
        rig.rotation_euler = (0, 0, math.radians(180))
    bpy.context.view_layer.update()


H = args.height
W = int(round(H * ASPECT / 2)) * 2
if args.zoom:
    zx, zz, zs = map(float, args.zoom.split(","))
    cam.data.ortho_scale = zs
    W = H
    CENTER_Z = zz
timings = {}
for view in args.views.split(","):
    place(view)
    if "beauty" in args.passes:
        bpy.context.view_layer.material_override = None
        r.resolution_x, r.resolution_y = W * args.ss, H * args.ss
        r.resolution_percentage = 100
        sc.cycles.samples = args.samples
        sc.cycles.use_denoising = True
        sc.cycles.denoiser = "OPENIMAGEDENOISE"
        sc.cycles.filter_width = 1.5
        sc.cycles.use_adaptive_sampling = True
        r.image_settings.file_format = "PNG"
        r.image_settings.color_mode = "RGBA"
        r.image_settings.color_depth = "8"
        r.filepath = os.path.join(args.out, f"{view}_beauty.png")
        t = time.time()
        bpy.ops.render.render(write_still=True)
        timings[f"{view}_beauty"] = round(time.time() - t, 1)
    if "id" in args.passes:
        bpy.context.view_layer.material_override = idmat
        r.resolution_x, r.resolution_y = W * args.idss, H * args.idss
        sc.cycles.samples = 1
        sc.cycles.use_adaptive_sampling = False
        sc.cycles.use_denoising = False
        sc.cycles.filter_width = 0.01
        r.image_settings.file_format = "OPEN_EXR"
        r.image_settings.color_mode = "RGBA"
        r.image_settings.color_depth = "32"
        exr = os.path.join(args.out, f"{view}_id.exr")
        r.filepath = exr
        t = time.time()
        bpy.ops.render.render(write_still=True)
        img = bpy.data.images.load(exr)
        px = np.empty(img.size[0] * img.size[1] * 4, np.float32)
        img.pixels.foreach_get(px)
        px = px.reshape(img.size[1], img.size[0], 4)[::-1]  # top row first
        np.savez_compressed(
            os.path.join(args.out, f"{view}_id.npz"),
            obj=np.where(px[..., 3] > 0.5, np.rint(px[..., 0]), 0).astype(np.uint16),
            grp=np.where(px[..., 3] > 0.5, np.rint(px[..., 1]), 0).astype(np.uint8),
            depth=np.where(px[..., 3] > 0.5, px[..., 2], 0).astype(np.float32),
        )
        bpy.data.images.remove(img)
        os.remove(exr)
        timings[f"{view}_id"] = round(time.time() - t, 1)
json.dump(timings, open(os.path.join(args.out, "timings.json"), "w"))
print("timings", timings)
