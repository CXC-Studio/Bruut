import sys, math, bpy
sys.path.insert(0, sys.argv[-2]); OUT = sys.argv[-1]
from common import *
from mathutils import Vector

s = reset()
s.view_settings.look = 'AgX - Punchy'
FR = 48
s.frame_start, s.frame_end = 1, FR
s.render.fps = 24
s.render.resolution_x, s.render.resolution_y = 720, 400

SKIN = mat("skin", srgb('#2f2f31'), rough=0.5)
PRIME = mat("prime", srgb("#ff5a3c"), rough=0.7, emit=0.05)
SECOND = mat("second", srgb('#8a3426'), rough=0.5)
JOINT = mat("joint", srgb('#252527'), rough=0.5)
BENCH = mat("bench", srgb('#161616'), rough=0.7)
STEEL = mat("steel", srgb('#c8c8c8'), rough=0.25)
PLATE = mat("plate", srgb('#1e1e1e'), rough=0.4, coat=0.5)
FLOOR = mat("floor", srgb('#050505'), rough=0.6)

# floor and bench
bpy.ops.mesh.primitive_plane_add(size=20); bpy.context.object.data.materials.append(FLOOR)
bpy.ops.mesh.primitive_cube_add(); pad = bpy.context.object; pad.data.materials.append(BENCH)
pad.location = (-0.15, 0, 0.41); pad.scale = (0.62, 0.14, 0.04)
bpy.ops.object.modifier_add(type='BEVEL'); pad.modifiers[0].width = 0.03; pad.modifiers[0].segments = 4
for x in (-0.6, 0.3):
    bpy.ops.mesh.primitive_cube_add(); l = bpy.context.object; l.data.materials.append(BENCH)
    l.location = (x, 0, 0.19); l.scale = (0.04, 0.12, 0.19)

# fixed body: torso, pelvis, head, legs
torso = ellipsoid("torso", SKIN); at(torso, (-0.1, 0, 0.575), (0.24, 0.2, 0.115))
abs_ = ellipsoid("abs", SKIN); at(abs_, (0.16, 0, 0.55), (0.2, 0.15, 0.095))
pelvis = ellipsoid("pelvis", SKIN); at(pelvis, (0.33, 0, 0.55), (0.14, 0.17, 0.1))
neck = ellipsoid("neck", SKIN); at(neck, (-0.42, 0, 0.56), (0.07, 0.06, 0.06))
head = ellipsoid("head", SKIN); at(head, (-0.55, 0, 0.6), (0.11, 0.09, 0.1))
for sy in (-1, 1):
    hip = (0.36, 0.1 * sy, 0.52); knee = (0.72, 0.2 * sy, 0.55); foot = (0.62, 0.3 * sy, 0.07)
    place(ellipsoid("thigh", SKIN), hip, knee, 0.085, 0.08)
    place(ellipsoid("shin", SKIN), knee, foot, 0.055)
    at(ellipsoid("foot", JOINT), (0.68, 0.31 * sy, 0.04), (0.11, 0.045, 0.035))
    # working muscles: chest (primary), front delts (secondary)
    p = ellipsoid("pec", PRIME); at(p, (-0.13, 0.1 * sy, 0.655), (0.13, 0.1, 0.05))
    at(ellipsoid("delt", SECOND), (-0.27, 0.2 * sy, 0.62), (0.075, 0.075, 0.07))

# moving parts
L = {}
for sy in (-1, 1):
    L[sy] = dict(up=ellipsoid("upper", SECOND), fore=ellipsoid("fore", SKIN), elbow=ellipsoid("elbow", JOINT), hand=ellipsoid("hand", JOINT))
bar = None
bpy.ops.mesh.primitive_cylinder_add(radius=0.014, depth=2.1, vertices=32); bar = bpy.context.object
bar.data.materials.append(STEEL); bar.rotation_mode = 'XYZ'; bar.rotation_euler = (math.pi / 2, 0, 0)
plates = []
for y in (-0.82, -0.74, 0.74, 0.82):
    bpy.ops.mesh.primitive_cylinder_add(radius=0.225 if abs(y) < 0.8 else 0.2, depth=0.06, vertices=64); pl = bpy.context.object
    pl.data.materials.append(PLATE); pl.rotation_euler = (math.pi / 2, 0, 0)
    bpy.ops.object.modifier_add(type='BEVEL'); pl.modifiers[0].width = 0.008; pl.modifiers[0].segments = 3
    bpy.ops.object.shade_smooth()
    plates.append((pl, y))

def ease(t): return 0.5 - 0.5 * math.cos(math.pi * t)
TOP, BOT = 1.17, 0.76
def bar_z(f):
    # down 1-20, pause, press 25-40, hold
    if f <= 20: return TOP + (BOT - TOP) * ease((f - 1) / 19)
    if f <= 24: return BOT
    if f <= 40: return BOT + (TOP - BOT) * ease((f - 24) / 16)
    return TOP

for f in range(1, FR + 1):
    z = bar_z(f); bx = -0.14 + 0.06 * (z - BOT) / (TOP - BOT) * -1  # bar drifts toward face at lockout
    bar.location = (bx, 0, z); bar.keyframe_insert("location", frame=f)
    for pl, y in plates:
        pl.location = (bx, y, z); pl.keyframe_insert("location", frame=f)
    for sy in (-1, 1):
        S = Vector((-0.25, 0.2 * sy, 0.6)); H = Vector((bx, 0.4 * sy, z))
        E = ik(S, H, 0.31, 0.32, (0.35, 1.0 * sy, -0.9))
        p = L[sy]
        place(p["up"], S, E, 0.06, 0.055, frame=f)
        place(p["fore"], E, H, 0.045, frame=f)
        at(p["elbow"], E, (0.05, 0.05, 0.05), frame=f)
        at(p["hand"], H, (0.05, 0.04, 0.05), frame=f)
    # chest glows a touch more on the press
    PRIME.node_tree.nodes["Principled BSDF"].inputs["Emission Strength"].default_value = 0.05 + (0.12 if 24 < f <= 40 else 0)
    PRIME.node_tree.nodes["Principled BSDF"].inputs["Emission Strength"].keyframe_insert("default_value", frame=f)

for fc in [fc for a in bpy.data.actions for fc in getattr(a, "fcurves", [])]:
    for k in fc.keyframe_points: k.interpolation = 'LINEAR'

area_light("key", (0.2, 0.6, 2.6), (-0.1, 0, 0.6), 170, 1.2)
area_light("fill", (2.2, -1.0, 1.6), (-0.1, 0, 0.7), 40, 2.0)
area_light("rim", (-1.8, -1.2, 1.6), (-0.1, 0, 0.7), 420, 0.8)
area_light("rim2", (-1.2, 2.2, 0.9), (-0.1, 0, 0.7), 160, 0.8)
camera((2.7, 1.35, 2.3), (-0.14, 0, 0.8), lens=36)

s.render.filepath = OUT + "/bench_"
s.render.image_settings.file_format = 'PNG'
if "--still" in sys.argv:
    s.frame_set(int(sys.argv[sys.argv.index("--still") + 1])); s.render.filepath = OUT + "/still.png"
    bpy.ops.render.render(write_still=True)
else:
    bpy.ops.render.render(animation=True)
