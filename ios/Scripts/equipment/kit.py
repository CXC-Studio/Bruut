"""Shared materials, studio lighting, camera fitting and render settings for
Bruut's rendered equipment (dumbbells, barbell layers, gold plate).

Everything in the kit goes through this file, so one change here moves the
whole set together:

  * MATERIALS  - `Materials` below: rubber, brushed and knurled steel,
                 chrome, cast iron, anodised aluminium, gold, accent paint.
  * LIGHTING   - `studio()`: a product rig placed relative to the camera, so
                 every view is lit the same way in image space.
  * COLOUR     - `render()`: view transform, exposure and sampling.

Units: geometry is authored in millimetres and converted with MM (Blender
works in metres). Nothing is downloaded: no HDRIs, no textures, no fonts
other than Blender's built-in one.
"""
import math
import os

import bpy
import bmesh
from mathutils import Vector
from bpy_extras.object_utils import world_to_camera_view

MM = 0.001

# ------------------------------------------------------------------ tuning
# Colour management. Khronos PBR Neutral keeps base colours true (the gold
# stays gold, black rubber stays neutral) while still rolling off highlights.
VIEW_TRANSFORM = "Khronos PBR Neutral"
EXPOSURE = 0.0

# Studio rig, in camera space relative to the subject (right, up, toward
# camera), in multiples of the subject size. Power is per square metre of
# subject size so a small and a large subject get the same exposure.
#   name      position (r, u, b)     size (w, h)   power  role
RIG = [
    ("Key",    (-1.25, 1.35, 1.05),  (1.40, 1.00), 210, "broad softbox, upper left front"),
    ("KeyEdge", (-0.55, 1.10, 1.45), (0.10, 1.10), 70, "narrow strip inside the key: crisp edge line on metal"),
    ("Fill",   (1.90, -0.10, 1.40),  (1.80, 1.40), 30, "big dim fill, right: keeps the shadow side readable"),
    ("Side",   (1.80, -0.35, -0.35), (0.90, 1.40), 22, "softbox right, level: the satin sheen on end faces"),
    ("RimL",   (-1.05, 0.55, -2.05), (0.08, 2.20), 260, "strip behind left: silhouette edge"),
    ("RimR",   (1.00, 0.70, -2.10),  (0.08, 2.20), 200, "strip behind right: silhouette edge"),
    ("Top",    (0.10, 2.30, 0.10),   (2.40, 0.16), 60, "overhead strip: top edges and bevels"),
    ("Floor",  (0.00, -2.00, 0.20),  (4.00, 2.60), 50, "dim bounce from below: bottom edges stay off the black"),
]
# Ambient: a near-black studio with a slightly lighter ceiling, so metal
# picks up a gradient rather than pure black between the softboxes.
WORLD_FLOOR = 0.0006
WORLD_CEILING = 0.006


# ------------------------------------------------------------------ scene
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    return scene


def link(ob):
    bpy.context.scene.collection.objects.link(ob)
    return ob


def mesh_object(name, bm, smooth=True):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    if smooth:
        for p in me.polygons:
            p.use_smooth = True
    return link(ob)


def lathe(name, prof, segs=160, close=None):
    """Revolve an (r, z) profile, in mm, around the local Z axis.

    A profile that starts and ends on the axis (r = 0) makes a solid; one
    that doesn't (a ring section, hole to rim and back) is closed by joining
    its last point to its first."""
    bm = bmesh.new()
    rings = []
    for (r, z) in prof:
        if r < 1e-6:
            rings.append([bm.verts.new((0, 0, z * MM))])
            continue
        ring = []
        for s in range(segs):
            phi = 2 * math.pi * s / segs
            ring.append(bm.verts.new((r * math.cos(phi) * MM, r * math.sin(phi) * MM, z * MM)))
        rings.append(ring)
    if close is None:
        close = prof[0][0] > 1e-6 and prof[-1][0] > 1e-6
    pairs = list(zip(rings, rings[1:]))
    if close:
        pairs.append((rings[-1], rings[0]))
    for a, b in pairs:
        if len(a) == 1 and len(b) == 1:
            continue
        if len(a) == 1:
            for s in range(segs):
                bm.faces.new((a[0], b[s], b[(s + 1) % segs]))
        elif len(b) == 1:
            for s in range(segs):
                bm.faces.new((a[s], b[0], a[(s + 1) % segs]))
        else:
            for s in range(segs):
                bm.faces.new((a[s], a[(s + 1) % segs], b[(s + 1) % segs], b[s]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    ob = mesh_object(name, bm)
    # edge split keeps hard profile corners crisp while curved runs stay smooth
    m = ob.modifiers.new("Split", "EDGE_SPLIT")
    m.split_angle = math.radians(40)
    return ob


def fillet(points, radius, steps=5):
    """Round the interior corners of an (r, z) polyline (mm)."""
    out = [points[0]]
    for i in range(1, len(points) - 1):
        p0, p1, p2 = Vector(points[i - 1]), Vector(points[i]), Vector(points[i + 1])
        a, b = (p0 - p1), (p2 - p1)
        la, lb = a.length, b.length
        if la < 1e-6 or lb < 1e-6:
            continue
        r = min(radius, la * 0.45, lb * 0.45)
        a.normalize(); b.normalize()
        s, e = p1 + a * r, p1 + b * r
        for k in range(steps + 1):
            t = k / steps
            # quadratic bezier through the corner
            q = s * (1 - t) ** 2 + p1 * 2 * (1 - t) * t + e * t ** 2
            out.append((q.x, q.y))
    out.append(points[-1])
    return out


def cylinder_x(name, r, x0, x1, segs=96, bevel=0.0):
    """A closed cylinder along +X from x0 to x1 (mm), optional bevelled ends."""
    b = min(bevel, r * 0.4, (x1 - x0) * 0.4)
    prof = [(0.0, x0)]
    if b > 0:
        prof += [(r - b, x0), (r - b * 0.3, x0 + b * 0.3), (r, x0 + b), (r, x1 - b), (r - b * 0.3, x1 - b * 0.3), (r - b, x1)]
    else:
        prof += [(r, x0), (r, x1)]
    prof += [(0.0, x1)]
    ob = lathe(name, prof, segs=segs)
    ob.rotation_euler = (0, math.pi / 2, 0)   # local Z -> world X
    return ob


def bevel(ob, width_mm, segments=4, angle=30):
    m = ob.modifiers.new("Bevel", "BEVEL")
    m.width = width_mm * MM
    m.segments = segments
    m.limit_method = "ANGLE"
    m.angle_limit = math.radians(angle)
    m.harden_normals = False
    return m


# ------------------------------------------------------------------ materials
def _principled(name, **kw):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    for k, v in kw.items():
        bsdf.inputs[k].default_value = v
    return m, nt, bsdf


def _bump(nt, bsdf, height_socket, strength, distance):
    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = strength
    bump.inputs["Distance"].default_value = distance
    nt.links.new(height_socket, bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    return bump


def _noise(nt, scale, detail=4.0, rough=0.5, coord="Object"):
    tc = nt.nodes.new("ShaderNodeTexCoord")
    n = nt.nodes.new("ShaderNodeTexNoise")
    n.inputs["Scale"].default_value = scale
    n.inputs["Detail"].default_value = detail
    n.inputs["Roughness"].default_value = rough
    nt.links.new(tc.outputs[coord], n.inputs["Vector"])
    return n


def _radial_tangent(nt, bsdf, axis="Z"):
    t = nt.nodes.new("ShaderNodeTangent")
    t.direction_type = "RADIAL"
    t.axis = axis
    nt.links.new(t.outputs["Tangent"], bsdf.inputs["Tangent"])


class Materials:
    """Created on first use so each render only builds what it needs."""

    _cache = {}

    @classmethod
    def get(cls, key):
        if key not in cls._cache:
            cls._cache[key] = getattr(cls, "_" + key)()
        return cls._cache[key]

    # Moulded black rubber: neutral, satin, with a fine moulding grain.
    @staticmethod
    def _rubber():
        return rubber_material("Rubber", (0.009, 0.009, 0.010))

    # Brushed steel, turned on a lathe: circular grain around the part's axis.
    @staticmethod
    def _steel():
        m, nt, b = _principled("Steel", **{
            "Base Color": (0.60, 0.61, 0.62, 1), "Metallic": 1.0, "Roughness": 0.30,
            "Anisotropic": 0.55})
        _radial_tangent(nt, b, "Z")
        return m

    # Bright hard chrome: the ferrules, end caps and the bar sleeve's ends.
    @staticmethod
    def _chrome():
        m, nt, b = _principled("Chrome", **{
            "Base Color": (0.80, 0.80, 0.81, 1), "Metallic": 1.0, "Roughness": 0.10})
        return m

    # Satin hard chrome sleeve: smoother than the handle, a soft turned grain.
    @staticmethod
    def _sleeve():
        m, nt, b = _principled("Sleeve", **{
            "Base Color": (0.70, 0.70, 0.71, 1), "Metallic": 1.0, "Roughness": 0.20,
            "Anisotropic": 0.35})
        _radial_tangent(nt, b, "Z")
        return m

    # Knurled steel: crossed helical grooves as a bump, grooves darker and
    # rougher. Object space, handle along local Z.
    @staticmethod
    def _knurl():
        m, nt, b = _principled("Knurl", **{
            "Base Color": (0.55, 0.56, 0.57, 1), "Metallic": 1.0, "Roughness": 0.36,
            "Anisotropic": 0.3})
        _radial_tangent(nt, b, "Z")
        tc = nt.nodes.new("ShaderNodeTexCoord")
        sep = nt.nodes.new("ShaderNodeSeparateXYZ")
        nt.links.new(tc.outputs["Object"], sep.inputs[0])
        at = nt.nodes.new("ShaderNodeMath"); at.operation = "ARCTAN2"
        nt.links.new(sep.outputs["Y"], at.inputs[0]); nt.links.new(sep.outputs["X"], at.inputs[1])

        def lin(src_a, ka, src_b, kb):
            ma = nt.nodes.new("ShaderNodeMath"); ma.operation = "MULTIPLY"
            ma.inputs[1].default_value = ka
            nt.links.new(src_a, ma.inputs[0])
            mb = nt.nodes.new("ShaderNodeMath"); mb.operation = "MULTIPLY_ADD"
            nt.links.new(src_b, mb.inputs[0]); mb.inputs[1].default_value = kb
            nt.links.new(ma.outputs[0], mb.inputs[2])
            return mb.outputs[0]

        turns = 20 / (2 * math.pi)       # 20 grooves around
        pitch = 1 / 0.0030               # one groove every 3 mm along the axis
        g = []
        for sgn in (1, -1):
            v = lin(at.outputs[0], turns, sep.outputs["Z"], sgn * pitch)
            fr = nt.nodes.new("ShaderNodeMath"); fr.operation = "PINGPONG"
            fr.inputs[1].default_value = 0.5
            nt.links.new(v, fr.inputs[0])
            g.append(fr.outputs[0])
        mn = nt.nodes.new("ShaderNodeMath"); mn.operation = "MINIMUM"
        nt.links.new(g[0], mn.inputs[0]); nt.links.new(g[1], mn.inputs[1])
        _bump(nt, b, mn.outputs[0], 0.9, 0.0006)
        # darker, rougher grooves
        ramp = nt.nodes.new("ShaderNodeMapRange")
        ramp.inputs["From Min"].default_value = 0.0
        ramp.inputs["From Max"].default_value = 0.25
        ramp.inputs["To Min"].default_value = 0.45
        ramp.inputs["To Max"].default_value = 1.0
        nt.links.new(mn.outputs[0], ramp.inputs["Value"])
        mul = nt.nodes.new("ShaderNodeMixRGB"); mul.blend_type = "MULTIPLY"
        mul.inputs["Fac"].default_value = 1.0
        mul.inputs["Color1"].default_value = (0.55, 0.56, 0.57, 1)
        nt.links.new(ramp.outputs[0], mul.inputs["Color2"])
        nt.links.new(mul.outputs[0], b.inputs["Base Color"])
        return m

    # Shaft: plain satin steel, no turned grain (it's ground).
    @staticmethod
    def _shaft():
        m, nt, b = _principled("Shaft", **{
            "Base Color": (0.50, 0.51, 0.52, 1), "Metallic": 1.0, "Roughness": 0.34})
        return m

    # Cast iron change plates: black satin powder coat over a cast surface.
    @staticmethod
    def _iron():
        m, nt, b = _principled("Iron", **{
            "Base Color": (0.014, 0.014, 0.015, 1), "Roughness": 0.50,
            "Specular IOR Level": 0.45, "Coat Weight": 0.10, "Coat Roughness": 0.35})
        n = _noise(nt, 260.0, detail=3.0, rough=0.6)
        _bump(nt, b, n.outputs["Fac"], 0.18, 0.0006)
        return m

    # Black anodised aluminium (collar body).
    @staticmethod
    def _anodised():
        m, nt, b = _principled("Anodised", **{
            "Base Color": (0.035, 0.036, 0.04, 1), "Metallic": 1.0, "Roughness": 0.34,
            "Anisotropic": 0.4})
        _radial_tangent(nt, b, "Z")
        return m

    # Brushed gold: lathe-turned, so the highlights fan out radially.
    @staticmethod
    def _gold():
        m, nt, b = _principled("Gold", **{
            "Base Color": (0.96, 0.62, 0.20, 1), "Metallic": 1.0, "Roughness": 0.24,
            "Anisotropic": 0.75})
        _radial_tangent(nt, b, "Z")
        # turned grain: fine concentric lines, slightly irregular
        tc = nt.nodes.new("ShaderNodeTexCoord")
        w = nt.nodes.new("ShaderNodeTexWave")
        w.wave_type = "RINGS"
        w.rings_direction = "Z"
        w.inputs["Scale"].default_value = 900.0
        w.inputs["Distortion"].default_value = 2.0
        w.inputs["Detail"].default_value = 2.0
        w.inputs["Detail Scale"].default_value = 1.5
        nt.links.new(tc.outputs["Object"], w.inputs["Vector"])
        _bump(nt, b, w.outputs["Fac"], 0.06, 0.0001)
        return m

    # Polished gold (the compact award's star): bright, tight highlights.
    @staticmethod
    def _gold_polished():
        m, nt, b = _principled("GoldPolished", **{
            "Base Color": (0.96, 0.64, 0.22, 1), "Metallic": 1.0, "Roughness": 0.22})
        return m

    # Satin gold field: un-turned, evenly rough, so text on it isn't fighting
    # a moving reflection.
    @staticmethod
    def _gold_satin():
        m, nt, b = _principled("GoldSatin", **{
            "Base Color": (0.88, 0.58, 0.19, 1), "Metallic": 1.0, "Roughness": 0.46})
        return m

    # Coin-milled edge: fine vertical reeds round the rim, as a bump.
    @staticmethod
    def _gold_reeded():
        m, nt, b = _principled("GoldReeded", **{
            "Base Color": (0.96, 0.62, 0.20, 1), "Metallic": 1.0, "Roughness": 0.22})
        tc = nt.nodes.new("ShaderNodeTexCoord")
        sep = nt.nodes.new("ShaderNodeSeparateXYZ")
        nt.links.new(tc.outputs["Object"], sep.inputs[0])
        at = nt.nodes.new("ShaderNodeMath"); at.operation = "ARCTAN2"
        nt.links.new(sep.outputs["Y"], at.inputs[0]); nt.links.new(sep.outputs["X"], at.inputs[1])
        mul = nt.nodes.new("ShaderNodeMath"); mul.operation = "MULTIPLY"
        mul.inputs[1].default_value = 180 / (2 * math.pi)
        nt.links.new(at.outputs[0], mul.inputs[0])
        pp = nt.nodes.new("ShaderNodeMath"); pp.operation = "PINGPONG"
        pp.inputs[1].default_value = 0.5
        nt.links.new(mul.outputs[0], pp.inputs[0])
        _bump(nt, b, pp.outputs[0], 1.0, 0.0012)
        return m

    # Dark satin enamel inlay: near-black with a warm cast, matte enough
    # that the softboxes don't wash over the text.
    @staticmethod
    def _enamel():
        m, nt, b = _principled("Enamel", **{
            "Base Color": (0.010, 0.008, 0.006, 1), "Roughness": 0.55,
            "Specular IOR Level": 0.35})
        return m

    # Darker gold for recessed grooves (same metal, rougher).
    @staticmethod
    def _gold_dark():
        m, nt, b = _principled("GoldDark", **{
            "Base Color": (0.70, 0.47, 0.18, 1), "Metallic": 1.0, "Roughness": 0.45})
        return m


def rubber_material(name, rgb, spec=0.30):
    """Moulded rubber in any colour (black heads, colour-coded bumpers):
    satin, roughness varying 0.46-0.62 across the moulding, fine grain."""
    m, nt, b = _principled(name, **{
        "Base Color": (*rgb, 1), "Roughness": 0.46,
        "Specular IOR Level": spec, "Coat Weight": 0.0})
    n = _noise(nt, 900.0, detail=2.0)
    n3 = _noise(nt, 7.0, detail=2.0)
    mix = nt.nodes.new("ShaderNodeMath"); mix.operation = "MULTIPLY_ADD"
    mix.inputs[1].default_value = 0.15
    nt.links.new(n3.outputs["Fac"], mix.inputs[0])
    nt.links.new(n.outputs["Fac"], mix.inputs[2])
    _bump(nt, b, mix.outputs[0], 0.12, 0.0004)
    n2 = _noise(nt, 18.0, detail=3.0)
    mr = nt.nodes.new("ShaderNodeMapRange")
    mr.inputs["To Min"].default_value = 0.46
    mr.inputs["To Max"].default_value = 0.62
    nt.links.new(n2.outputs["Fac"], mr.inputs["Value"])
    nt.links.new(mr.outputs[0], b.inputs["Roughness"])
    return m


def accent(name, rgb):
    """Restrained painted accent (denomination colour on rubber)."""
    m, nt, b = _principled("Accent" + name, **{
        "Base Color": (*rgb, 1), "Roughness": 0.55, "Specular IOR Level": 0.45})
    return m


def assign(ob, mat):
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    return ob


# ------------------------------------------------------------------ camera
def camera(target, azimuth_deg, elevation_deg, distance, ortho=False, lens=85):
    """Camera looking at `target` (metres). Azimuth 0 looks along +Y from -Y;
    positive azimuth swings the camera toward +X."""
    cd = bpy.data.cameras.new("Cam")
    cd.type = "ORTHO" if ortho else "PERSP"
    cd.lens = lens
    cd.sensor_fit = "AUTO"
    cd.sensor_width = 36
    cd.clip_start = 0.01
    cd.clip_end = 100
    cam = link(bpy.data.objects.new("Cam", cd))
    az, el = math.radians(azimuth_deg), math.radians(elevation_deg)
    d = Vector((math.sin(az) * math.cos(el), -math.cos(az) * math.cos(el), math.sin(el)))
    cam.location = Vector(target) + d * distance
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.camera = cam
    bpy.context.view_layer.update()
    return cam


def fit(cam, points, width_px, margin=0.02):
    """Frame `points` (world, metres) exactly: set lens/ortho scale, shift
    and the render resolution. Returns (width_px, height_px)."""
    scene = bpy.context.scene
    bpy.context.view_layer.update()
    inv = cam.matrix_world.inverted()
    xs, ys = [], []
    for p in points:
        c = inv @ Vector(p)
        if cam.data.type == "ORTHO":
            xs.append(c.x); ys.append(c.y)
        else:
            xs.append(c.x / -c.z); ys.append(c.y / -c.z)
    x0, x1, y0, y1 = min(xs), max(xs), min(ys), max(ys)
    w, h = (x1 - x0), (y1 - y0)
    w *= 1 + 2 * margin
    h *= 1 + 2 * margin * (w / h if h else 1)
    big = max(w, h)
    if cam.data.type == "ORTHO":
        cam.data.ortho_scale = big
    else:
        cam.data.lens = cam.data.sensor_width / big
    cam.data.shift_x = (x0 + x1) / 2 / big
    cam.data.shift_y = (y0 + y1) / 2 / big
    hp = int(round(width_px * h / w))
    scene.render.resolution_x = width_px
    scene.render.resolution_y = hp
    scene.render.resolution_percentage = 100
    scene.render.pixel_aspect_x = scene.render.pixel_aspect_y = 1
    bpy.context.view_layer.update()
    return width_px, hp


def project(cam, p):
    """World point -> render pixel (x right, y down)."""
    scene = bpy.context.scene
    v = world_to_camera_view(scene, cam, Vector(p))
    return (v.x * scene.render.resolution_x, (1 - v.y) * scene.render.resolution_y)


# ------------------------------------------------------------------ lights
def face_box(cam, center, normal, size, power, offset=(0.0, 0.0), dist=1.2):
    """A softbox in the mirror direction of a flat face (metres), so that
    face carries a soft sheen; `offset` (in box sizes, along the box's own
    x and y) slides the reflection so it falls off across the face."""
    c, n = Vector(center), Vector(normal).normalized()
    v = (cam.location - c).normalized()
    r = (2 * n.dot(v) * n - v).normalized()
    ld = bpy.data.lights.new("FaceBox", "AREA")
    ld.shape = "RECTANGLE"
    ld.size = ld.size_y = size
    ld.energy = power * size * size
    ob = link(bpy.data.objects.new("FaceBox", ld))
    ob.location = c + r * dist
    ob.rotation_euler = (-r).to_track_quat("-Z", "Y").to_euler()
    bpy.context.view_layer.update()
    m = ob.matrix_world.to_3x3()
    ob.location += (m.col[0] * offset[0] + m.col[1] * offset[1]) * size
    ob.visible_camera = False
    return ob


def studio(cam, target, size, power_scale=1.0, skip=(), extra=()):
    """The shared product rig, placed in camera space around `target`.
    `size` is the subject's size in metres. `extra` adds lights in the same
    format as RIG (the gold plate's face needs a box above the lens)."""
    m = cam.matrix_world.to_3x3()
    r, u, b = m.col[0].normalized(), m.col[1].normalized(), m.col[2].normalized()
    t = Vector(target)
    for name, (pr, pu, pb), (w, h), power, _ in list(RIG) + list(extra):
        if name in skip:
            continue
        ld = bpy.data.lights.new(name, "AREA")
        ld.shape = "RECTANGLE"
        ld.size = w * size
        ld.size_y = h * size
        ld.energy = power * size * size * power_scale
        ob = link(bpy.data.objects.new(name, ld))
        ob.location = t + (r * pr + u * pu + b * pb) * size * 1.6
        ob.visible_camera = False
        d = (t - ob.location).normalized()
        ob.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    world = bpy.data.worlds.new("Studio")
    bpy.context.scene.world = world
    world.use_nodes = True
    nt = world.node_tree
    bg = nt.nodes["Background"]
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(tc.outputs["Generated"], sep.inputs[0])
    mr = nt.nodes.new("ShaderNodeMapRange")
    mr.inputs["From Min"].default_value = -0.2
    mr.inputs["From Max"].default_value = 0.8
    mr.inputs["To Min"].default_value = WORLD_FLOOR
    mr.inputs["To Max"].default_value = WORLD_CEILING
    nt.links.new(sep.outputs["Z"], mr.inputs["Value"])
    nt.links.new(mr.outputs[0], bg.inputs["Strength"])
    bg.inputs["Color"].default_value = (1, 1, 1, 1)


# ------------------------------------------------------------------ render
def use_gpu(scene):
    """Cycles on the graphics card: OptiX, else CUDA. EQUIPMENT_CPU=1 asks
    for the processor instead, and a machine with no usable card gets it."""
    if not os.environ.get("EQUIPMENT_CPU"):
        prefs = bpy.context.preferences.addons["cycles"].preferences
        for kind in ("OPTIX", "CUDA"):
            try:
                prefs.compute_device_type = kind
            except TypeError:
                continue
            prefs.get_devices()
            cards = [d for d in prefs.devices if d.type == kind]
            for d in prefs.devices:
                d.use = d.type == kind
            if cards:
                scene.cycles.device = "GPU"
                print("Rendering on", kind, ", ".join(d.name for d in cards))
                return
    scene.cycles.device = "CPU"
    print("Rendering on the processor")


def render(out, samples=96, transparent=True):
    s = bpy.context.scene
    s.render.engine = "CYCLES"
    use_gpu(s)
    s.cycles.samples = samples
    s.cycles.use_adaptive_sampling = True
    s.cycles.adaptive_threshold = 0.02
    s.cycles.use_denoising = True
    s.cycles.denoiser = "OPENIMAGEDENOISE"
    s.cycles.max_bounces = 8
    s.cycles.glossy_bounces = 6
    s.cycles.diffuse_bounces = 3
    s.cycles.transmission_bounces = 2
    s.cycles.caustics_reflective = False
    s.cycles.caustics_refractive = False
    s.cycles.blur_glossy = 0.6
    s.cycles.sample_clamp_indirect = 4.0
    s.render.threads_mode = "FIXED"
    s.render.threads = 4
    s.view_settings.view_transform = VIEW_TRANSFORM
    s.view_settings.look = "None"
    s.view_settings.exposure = EXPOSURE
    s.render.film_transparent = transparent
    s.render.image_settings.file_format = "PNG"
    s.render.image_settings.color_mode = "RGBA" if transparent else "RGB"
    s.render.image_settings.color_depth = "16"
    s.render.filepath = out
    bpy.ops.render.render(write_still=True)
