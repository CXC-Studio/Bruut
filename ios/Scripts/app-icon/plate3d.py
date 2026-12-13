"""3D icon concepts in Blender, with the equipment kit's materials and light
rig (../equipment/kit.py), rendered square on a transparent background.

    /opt/bpyenv/bin/python plate3d.py MODE OUT.png [SIZE] [SAMPLES]

MODE: plate   a coral bumper plate, face on, the slanted B cut through it
      sleeve  a loaded bar seen end on: sleeve, coral plate, black plate
      b3d     the slanted B as a solid, bevelled coral block
Exploration only: the shipped icon is flat (see build.py), as iOS adds the
depth and light itself.
"""
import math
import os
import sys

import bpy  # first: bmesh is only importable once bpy is loaded
import bmesh  # noqa: E402
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "equipment"))
sys.path.insert(0, HERE)
import kit  # noqa: E402
from brand import B_HOLES, B_OUTER, B_WIDTH, SLANT  # noqa: E402

MM = kit.MM
CORAL_LIN = (1.0, 0.147, 0.0685)  # Sprint.coral in linear sRGB


def b_prism(name, height_mm, depth_mm, y0_mm):
    """The slanted B's outline (no counters) in the XZ plane (x right,
    z up), centred, extruded along +Y from y0 by depth."""
    s = height_mm / 100.0
    w = (B_WIDTH + SLANT * 100) * s
    bm = bmesh.new()

    def ring(pts):
        out = []
        for x, y in pts:
            X = (x + SLANT * (100 - y)) * s - w / 2
            Z = (50 - y) * s
            out.append((X * MM, Z * MM))
        return out

    a = [bm.verts.new((x, y0_mm * MM, z)) for x, z in ring(B_OUTER)]
    bm.faces.new(a)
    bm.normal_update()
    geom = bmesh.ops.extrude_face_region(bm, geom=list(bm.faces))
    verts = [v for v in geom["geom"] if isinstance(v, bmesh.types.BMVert)]
    bmesh.ops.translate(bm, verts=verts, vec=(0, depth_mm * MM, 0))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return kit.mesh_object(name, bm, smooth=False)


def b_solid(name, height_mm, depth_mm, y0_mm):
    """A closed B solid: the outline prism minus the two hole prisms."""
    s = height_mm / 100.0
    w = (B_WIDTH + SLANT * 100) * s

    def prism(nm, poly, extra=0.0):
        bm = bmesh.new()
        pts = [(((x + SLANT * (100 - y)) * s - w / 2) * MM, ((50 - y) * s) * MM) for x, y in poly]
        a = [bm.verts.new((x, (y0_mm - extra) * MM, z)) for x, z in pts]
        f = bm.faces.new(a)
        bm.normal_update()
        r = bmesh.ops.extrude_face_region(bm, geom=[f])
        vs = [v for v in r["geom"] if isinstance(v, bmesh.types.BMVert)]
        bmesh.ops.translate(bm, verts=vs, vec=(0, (depth_mm + 2 * extra) * MM, 0))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        return kit.mesh_object(nm, bm, smooth=False)

    ob = prism(name, B_OUTER)
    for i, h in enumerate(B_HOLES):
        cut = prism(f"{name}Hole{i}", h, extra=5)
        mod = ob.modifiers.new("hole", "BOOLEAN")
        mod.operation = "DIFFERENCE"
        mod.solver = "EXACT"
        mod.object = cut
        cut.hide_render = True
    bpy.context.view_layer.objects.active = ob
    for m in list(ob.modifiers):
        bpy.ops.object.modifier_apply(modifier=m.name)
    return ob


def face_y(ob):
    """Turn a lathe (axis Z) so its axis runs along Y (front face to -Y)."""
    ob.rotation_euler = (math.radians(90), 0, 0)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.transform_apply(rotation=True)
    ob.select_set(False)
    return ob


def bumper(name, r_out, r_hole, thick, lip=8.0, mat=None):
    """Bumper plate section: a raised outer lip on both faces."""
    t = thick / 2
    prof = [(r_hole, -t + lip * 0.4), (r_out - 34, -t + lip * 0.4), (r_out - 26, -t), (r_out - 3, -t),
            (r_out, -t + 3), (r_out, t - 3), (r_out - 3, t), (r_out - 26, t), (r_out - 34, t - lip * 0.4),
            (r_hole, t - lip * 0.4)]
    ob = kit.lathe(name, prof, segs=192)
    face_y(ob)
    if mat:
        kit.assign(ob, mat)
    return ob


def square_fit(cam, points, fill):
    """Frame the points centred in a 1024 square, the larger side `fill` of it."""
    bpy.context.view_layer.update()
    inv = cam.matrix_world.inverted()
    xs, ys = [], []
    for p in points:
        c = inv @ Vector(p)
        xs.append(c.x / -c.z)
        ys.append(c.y / -c.z)
    x0, x1, y0, y1 = min(xs), max(xs), min(ys), max(ys)
    big = max(x1 - x0, y1 - y0) / fill
    cam.data.lens = cam.data.sensor_width / big
    cam.data.shift_x = (x0 + x1) / 2 / big
    cam.data.shift_y = (y0 + y1) / 2 / big


def bbox_points(objs):
    pts = []
    for ob in objs:
        pts += [ob.matrix_world @ Vector(c) for c in ob.bound_box]
    return pts


def mode_plate():
    coral = kit.rubber_material("Coral", CORAL_LIN, spec=0.35)
    plate = bumper("Plate", 225, 0.5, 60, mat=coral)
    cut = b_prism("BCut", 250, 120, -60)
    cut.hide_render = True
    mod = plate.modifiers.new("b", "BOOLEAN")
    mod.operation = "DIFFERENCE"
    mod.solver = "EXACT"
    mod.object = cut
    bpy.context.view_layer.objects.active = plate
    bpy.ops.object.modifier_apply(modifier="b")
    # the B's two counters stay, as islands of plate inside the cut
    for i, h in enumerate(B_HOLES):
        s = 250 / 100.0
        w = (B_WIDTH + SLANT * 100) * s
        bm = bmesh.new()
        pts = [(((x + SLANT * (100 - y)) * s - w / 2) * MM, ((50 - y) * s) * MM) for x, y in h]
        a = [bm.verts.new((x, -26 * MM, z)) for x, z in pts]
        f = bm.faces.new(a)
        r = bmesh.ops.extrude_face_region(bm, geom=[f])
        vs = [v for v in r["geom"] if isinstance(v, bmesh.types.BMVert)]
        bmesh.ops.translate(bm, verts=vs, vec=(0, 52 * MM, 0))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        kit.assign(kit.mesh_object(f"Counter{i}", bm, smooth=False), coral)
    kit.bevel(plate, 1.5, segments=2, angle=40)
    cam = kit.camera((0, 0, 0), 16, 11, 2.4)
    square_fit(cam, bbox_points([plate]), 0.84)
    kit.studio(cam, (0, 0, 0), 0.45)
    return cam


def mode_sleeve():
    coral = kit.rubber_material("Coral", CORAL_LIN, spec=0.35)
    rubber = kit.Materials.get("rubber")
    front = bumper("Front", 225, 26, 60, mat=coral)
    front.location.y = 0
    back = bumper("Back", 225, 26, 60, mat=rubber)
    back.location.y = 64 * MM
    sleeve = kit.lathe("Sleeve", [(0, -110), (23, -110), (25, -107), (25, 200), (0, 200)], segs=96)
    face_y(sleeve)
    kit.assign(sleeve, kit.Materials.get("sleeve"))
    kit.bevel(front, 1.5)
    cam = kit.camera((0, 0, 0), 14, 10, 2.4)
    square_fit(cam, bbox_points([front, back, sleeve]), 0.86)
    kit.studio(cam, (0, 0, 0), 0.45)
    return cam


def mode_b3d():
    paint = kit.accent("Coral", CORAL_LIN)
    ob = b_solid("B", 300, 48, -24)
    kit.assign(ob, paint)
    kit.bevel(ob, 4, segments=4, angle=30)
    cam = kit.camera((0, 0, 0), -14, 9, 2.4)
    square_fit(cam, bbox_points([ob]), 0.62)
    kit.studio(cam, (0, 0, 0), 0.35)
    return cam


if __name__ == "__main__":
    mode, out = sys.argv[1], os.path.abspath(sys.argv[2])
    size = int(sys.argv[3]) if len(sys.argv) > 3 else 1024
    samples = int(sys.argv[4]) if len(sys.argv) > 4 else 64
    kit.reset()
    {"plate": mode_plate, "sleeve": mode_sleeve, "b3d": mode_b3d}[mode]()
    s = bpy.context.scene
    s.render.resolution_x = s.render.resolution_y = size
    s.render.resolution_percentage = 100
    kit.render(out, samples=samples)
