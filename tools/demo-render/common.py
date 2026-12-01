import bpy, math
from mathutils import Vector, Quaternion

CORAL = (1.0, 0.36, 0.24, 1)
def srgb(h):
    h = h.lstrip('#'); c = [int(h[i:i+2], 16) / 255 for i in (0, 2, 4)]
    return tuple(((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in c) + (1,)

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = bpy.context.scene
    s.render.engine = 'CYCLES'
    s.cycles.device = 'CPU'
    s.cycles.samples = 32
    s.cycles.use_denoising = True
    try: s.cycles.denoiser = 'OPENIMAGEDENOISE'
    except Exception: pass
    s.render.film_transparent = False
    w = bpy.data.worlds.new("w"); s.world = w; w.use_nodes = True
    bg = w.node_tree.nodes["Background"]; bg.inputs[0].default_value = srgb('#000000'); bg.inputs[1].default_value = 1
    s.view_settings.view_transform = 'AgX'
    s.view_settings.look = 'AgX - Medium High Contrast'
    return s

_mats = {}
def mat(name, color, rough=0.55, emit=0.0, coat=0.0):
    if name in _mats: return _mats[name]
    m = bpy.data.materials.new(name); m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = color
    b.inputs["Roughness"].default_value = rough
    if coat: b.inputs["Coat Weight"].default_value = coat
    if emit:
        b.inputs["Emission Color"].default_value = color
        b.inputs["Emission Strength"].default_value = emit
    _mats[name] = m; return m

def ellipsoid(name, m, seg=32):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=seg // 2, radius=1)
    o = bpy.context.object; o.name = name
    bpy.ops.object.shade_smooth()
    o.data.materials.append(m); o.rotation_mode = 'QUATERNION'
    return o

def place(o, a, b, r_x, r_y=None, frame=None):
    """Ellipsoid spanning points a..b, radii r_x, r_y across."""
    a, b = Vector(a), Vector(b)
    d = b - a
    o.location = (a + b) / 2
    o.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(d.normalized())
    o.scale = (r_x, r_y or r_x, d.length / 2 + r_x * 0.35)
    if frame is not None:
        for p in ("location", "rotation_quaternion", "scale"): o.keyframe_insert(p, frame=frame)

def at(o, c, s, frame=None, q=None):
    o.location = c; o.scale = s
    if q is not None: o.rotation_quaternion = q
    if frame is not None:
        for p in ("location", "scale", "rotation_quaternion"): o.keyframe_insert(p, frame=frame)

def ik(S, H, a, b, pole):
    S, H, pole = Vector(S), Vector(H), Vector(pole)
    d = min((H - S).length, a + b - 1e-4)
    u = (H - S).normalized()
    cosA = (a * a + d * d - b * b) / (2 * a * d)
    sinA = math.sqrt(max(0, 1 - cosA * cosA))
    v = (pole - u * pole.dot(u)).normalized()
    return S + u * a * cosA + v * a * sinA

def area_light(name, loc, target, power, size, color=(1, 1, 1)):
    l = bpy.data.lights.new(name, 'AREA'); l.energy = power; l.size = size; l.color = color
    o = bpy.data.objects.new(name, l); bpy.context.collection.objects.link(o)
    o.location = loc
    o.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    return o

def camera(loc, target, lens=50, ortho=None):
    c = bpy.data.cameras.new("cam"); c.lens = lens
    if ortho: c.type = 'ORTHO'; c.ortho_scale = ortho
    o = bpy.data.objects.new("cam", c); bpy.context.collection.objects.link(o)
    o.location = loc
    o.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    bpy.context.scene.camera = o
    return o
