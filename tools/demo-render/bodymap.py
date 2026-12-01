import sys, math, bpy
sys.path.insert(0, sys.argv[-2]); OUT = sys.argv[-1]
from common import *
from mathutils import Vector

s = reset(); s.view_settings.look = 'AgX - Punchy'
s.render.resolution_x, s.render.resolution_y = 720, 720
s.render.film_transparent = True
SKIN = mat("skin", srgb('#2f2f31'), rough=0.5)
JOINT = mat("joint", srgb('#262628'), rough=0.5)
LV = {3: mat("l3", srgb('#ff5a3c'), rough=0.65, emit=0.05), 2: mat("l2", srgb('#c0442e'), rough=0.6), 1: mat("l1", srgb('#6e3127'), rough=0.6)}
# this week: push-heavy
VOL = dict(pecs=3, delts=3, triceps=2, quads=2, abs=1, lats=1, biceps=1, traps=1, glutes=0, hams=0, calves=0, lowback=0)
def M(k): return LV.get(VOL[k], SKIN)

def figure(ox, flip):
    objs = []
    def E(name, m): o = ellipsoid(name, m, 40); objs.append(o); return o
    def seg(m, a, b, r, r2=None): place(E("seg", m), a, b, r, r2)
    def blob(m, c, sc): at(E("blob", m), c, sc)
    blob(SKIN, (0, 0, 0.96), (0.165, 0.11, 0.12))
    blob(SKIN, (0, 0, 1.13), (0.145, 0.095, 0.15))
    blob(SKIN, (0, 0, 1.34), (0.2, 0.115, 0.16))
    blob(SKIN, (0, 0, 1.52), (0.06, 0.06, 0.07))
    blob(SKIN, (0, 0, 1.67), (0.095, 0.105, 0.12))
    for sx in (-1, 1):
        S, El, H = (0.23 * sx, 0, 1.42), (0.3 * sx, 0.01, 1.15), (0.33 * sx, -0.02, 0.88)
        Hp, K, A = (0.1 * sx, 0, 0.9), (0.12 * sx, -0.01, 0.5), (0.13 * sx, 0.01, 0.09)
        seg(SKIN, S, El, 0.05); seg(SKIN, El, H, 0.04)
        blob(JOINT, H, (0.04, 0.03, 0.06))
        seg(SKIN, Hp, K, 0.075); seg(SKIN, K, A, 0.05)
        blob(JOINT, (0.13 * sx, -0.06, 0.04), (0.045, 0.1, 0.035))
        # muscles, front (y-)
        blob(M("pecs"), (0.095 * sx, -0.095, 1.37), (0.1, 0.045, 0.075))
        blob(M("delts"), (0.235 * sx, 0, 1.405), (0.08, 0.08, 0.075))
        seg(M("biceps"), (0.245 * sx, -0.03, 1.33), (0.29 * sx, -0.025, 1.19), 0.04, 0.035)
        seg(M("quads"), (0.105 * sx, -0.035, 0.84), (0.12 * sx, -0.045, 0.57), 0.068, 0.06)
        # back (y+)
        seg(M("triceps"), (0.245 * sx, 0.03, 1.34), (0.295 * sx, 0.035, 1.19), 0.042, 0.038)
        blob(M("lats"), (0.12 * sx, 0.075, 1.26), (0.085, 0.045, 0.13))
        blob(M("glutes"), (0.08 * sx, 0.075, 0.93), (0.09, 0.055, 0.09))
        seg(M("hams"), (0.105 * sx, 0.035, 0.84), (0.12 * sx, 0.04, 0.58), 0.064, 0.055)
        seg(M("calves"), (0.122 * sx, 0.03, 0.44), (0.127 * sx, 0.03, 0.24), 0.05, 0.045)
    blob(M("abs"), (0, -0.08, 1.13), (0.085, 0.04, 0.13))
    blob(M("traps"), (0, 0.06, 1.47), (0.14, 0.05, 0.07))
    blob(M("lowback"), (0, 0.075, 1.1), (0.08, 0.04, 0.1))
    root = bpy.data.objects.new("root", None); bpy.context.collection.objects.link(root)
    for o in objs: o.parent = root
    root.rotation_euler = (0, 0, math.pi if flip else 0); root.location = (ox, 0, 0)

figure(-0.42, False)
figure(0.42, True)
area_light("key", (0, -3, 2.2), (0, 0, 1), 240, 2.5)
area_light("rimL", (-2.5, 1.5, 1.8), (0, 0, 1), 260, 1.2)
area_light("rimR", (2.5, 1.5, 1.8), (0, 0, 1), 260, 1.2)
area_light("back", (0, 3, 2.2), (0, 0, 1), 120, 2.5)
camera((0, -6, 0.9), (0, 0, 0.9), ortho=1.9)
s.render.filepath = OUT + "/bodymap.png"
bpy.ops.render.render(write_still=True)
