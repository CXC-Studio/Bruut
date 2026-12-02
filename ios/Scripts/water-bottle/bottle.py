"""Bruut water bottle: procedural Cycles render of the bottle shell.

Run with the bpy module (no blender binary needed):

    /opt/bpyenv/bin/python bottle.py --mode front --height 1080 --samples 256 --out front@3x.png
    /opt/bpyenv/bin/python bottle.py --mode back  --height 1080 --samples 256 --out back@3x.png
    /opt/bpyenv/bin/python bottle.py --mode reference --fill 0.5 --height 900 --out ref50.png
    /opt/bpyenv/bin/python bottle.py --mode profile --out profile.json

Modes
  back       back half of the glass (the far wall and the far half of the
             base), film transparent, transmissive glass transparent: what
             sits BEHIND the liquid.
  front      near half of the glass, the etched scale and the cap with its
             loop, same film settings: what sits IN FRONT of the liquid.
  reference  the whole bottle with physically shaded water at --fill, on
             black, for tuning the procedural liquid against ground truth.
  profile    writes the cavity and outer silhouettes as JSON in the design
             box (100 x 240 units, y down), which the Swift code embeds.

Geometry is in millimetres (1 design unit = 1 mm); Blender units are metres.
The camera is orthographic, raised ELEV degrees, so every horizontal circle
of radius r at height z projects to an ellipse with rx = r, ry = r*sin(ELEV)
centred at y = YBASE - z*cos(ELEV). The Swift renderer uses that same model.
"""
import argparse
import json
import math
import sys

# ---------------------------------------------------------------- geometry
BOX_W, BOX_H = 100.0, 240.0          # design box, mm (aspect 5:12)
E = 0.12                              # sin(elevation): ellipse ry/rx
ELEV = math.asin(E)
COS = math.cos(ELEV)
R = 46.0                              # body outer radius
WALL = 2.2                            # side wall thickness
RI = R - WALL                         # cavity radius
FLOOR_Z = 9.0                         # top of the thick base
BODY_TOP_Z = 138.0                    # straight wall ends, shoulder starts
FULL_Z = 134.0                        # water surface at fill 1.0
NECK_R = 31.5
LIP_Z = 177.0
CAP_BOTTOM_Z, CAP_TOP_Z, CAP_R = 164.0, 208.0, 34.0
LOOP_TOP_Z = 226.0                    # loop centreline top
LOOP_HALF_W = 11.0
LOOP_TUBE = 3.0
YBASE = BOX_H - 2.0 - R * E           # bottom front point sits 2 mm above the box bottom


def bezier(p0, p1, p2, p3, n):
    out = []
    for i in range(n + 1):
        t = i / n
        a = (1 - t) ** 3
        b = 3 * (1 - t) ** 2 * t
        c = 3 * (1 - t) * t ** 2
        d = t ** 3
        out.append((a * p0[0] + b * p1[0] + c * p2[0] + d * p3[0],
                    a * p0[1] + b * p1[1] + c * p2[1] + d * p3[1]))
    return out


def arc(cx, cz, rad, a0, a1, n):
    return [(cx + rad * math.cos(a0 + (a1 - a0) * i / n), cz + rad * math.sin(a0 + (a1 - a0) * i / n)) for i in range(n + 1)]


def outer_profile():
    """(r, z) from the bottom centre up the outside to the lip."""
    pts = [(0.0, 0.6), (R - 9, 0.0)]                     # a hint of a punt
    pts += arc(R - 8, 8, 8, -math.pi / 2, 0, 10)[1:]      # bottom corner
    pts += [(R, BODY_TOP_Z)]
    pts += bezier((R, BODY_TOP_Z), (R, BODY_TOP_Z + 14), (NECK_R + 3, BODY_TOP_Z + 20), (NECK_R, BODY_TOP_Z + 25), 18)[1:]
    pts += [(NECK_R, LIP_Z - 1.5)]
    pts += arc(NECK_R - 1.5, LIP_Z - 1.5, 1.5, 0, math.pi / 2, 4)[1:]
    return pts


def inner_profile():
    """(r, z) from the lip down the cavity to the floor centre."""
    nr = NECK_R - 3.0
    pts = [(nr, LIP_Z), (nr, BODY_TOP_Z + 24)]
    pts += bezier((nr, BODY_TOP_Z + 24), (nr + 3, BODY_TOP_Z + 19), (RI, BODY_TOP_Z + 13), (RI, BODY_TOP_Z - 1), 18)[1:]
    pts += [(RI, FLOOR_Z + 6)]
    pts += arc(RI - 6, FLOOR_Z + 6, 6, 0, -math.pi / 2, 10)[1:]
    pts += [(0.0, FLOOR_Z)]
    return pts


def cavity_radius(z):
    """Cavity radius at height z (0 outside the cavity)."""
    prof = inner_profile()[::-1]  # floor centre -> lip, z increasing mostly
    best = 0.0
    for (r0, z0), (r1, z1) in zip(prof, prof[1:]):
        lo, hi = min(z0, z1), max(z0, z1)
        if lo <= z <= hi:
            r = r0 if hi == lo else r0 + (r1 - r0) * (z - z0) / (z1 - z0)
            best = max(best, r)
    return best


def silhouette(profile, samples=161):
    """Union of the projected rings as x -> (top, bottom), design coords."""
    rings = []
    for (r0, z0), (r1, z1) in zip(profile, profile[1:]):
        steps = max(1, int(abs(z1 - z0) / 0.25) + int(abs(r1 - r0) / 0.25))
        for i in range(steps + 1):
            t = i / steps
            rings.append((r0 + (r1 - r0) * t, z0 + (z1 - z0) * t))
    rmax = max(r for r, _ in rings)
    cols = []
    for i in range(samples):
        # cosine spacing: dense near the walls where the outline turns
        x = -rmax * math.cos(math.pi * i / (samples - 1))
        top, bot = 1e9, -1e9
        for r, z in rings:
            if r <= 1e-6 or abs(x) > r:
                continue
            dy = r * E * math.sqrt(max(0.0, 1 - (x / r) ** 2))
            yc = YBASE - z * COS
            top = min(top, yc - dy)
            bot = max(bot, yc + dy)
        cols.append((round(BOX_W / 2 + x, 3), round(top, 3), round(bot, 3)))
    return cols


def profile_json():
    cav = silhouette(inner_profile()[::-1])
    out = silhouette(outer_profile())
    return {
        "box": [BOX_W, BOX_H], "e": E, "ybase": round(YBASE, 4), "cos": round(COS, 6),
        "R": R, "RI": RI, "floorZ": FLOOR_Z, "fullZ": FULL_Z, "bodyTopZ": BODY_TOP_Z,
        "floorY": round(YBASE - FLOOR_Z * COS, 4), "fullY": round(YBASE - FULL_Z * COS, 4),
        "capBottomY": round(YBASE - CAP_BOTTOM_Z * COS, 4),
        "cavity": cav, "outer": out,
    }


# ---------------------------------------------------------------- blender
def build(mode, fill):
    import bpy
    import bmesh
    from mathutils import Vector

    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    MM = 0.001

    def lathe(name, prof, segs=192, radial=None, smooth=True):
        """Revolve an (r, z) profile around Z. radial(phi, r, z) -> r'."""
        mesh = bpy.data.meshes.new(name)
        bm = bmesh.new()
        rings = []
        for (r, z) in prof:
            ring = []
            if r < 1e-6:
                ring.append(bm.verts.new((0, 0, z * MM)))
            else:
                for s in range(segs):
                    phi = 2 * math.pi * s / segs
                    rr = radial(phi, r, z) if radial else r
                    ring.append(bm.verts.new((rr * math.cos(phi) * MM, rr * math.sin(phi) * MM, z * MM)))
            rings.append(ring)
        for a, b in zip(rings, rings[1:]):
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
        bm.to_mesh(mesh)
        bm.free()
        ob = bpy.data.objects.new(name, mesh)
        scene.collection.objects.link(ob)
        if smooth:
            for p in mesh.polygons:
                p.use_smooth = True
        return ob

    def half(ob, keep_front):
        """Cut along the y = 0 plane (through the axis, square to the view)."""
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        bmesh.ops.bisect_plane(bm, geom=geom, plane_co=(0, 0, 0), plane_no=(0, 1, 0),
                               clear_outer=keep_front, clear_inner=not keep_front)
        bm.to_mesh(ob.data)
        bm.free()
        for p in ob.data.polygons:
            p.use_smooth = True

    # ---- materials
    def principled(name, **kw):
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        bsdf = m.node_tree.nodes["Principled BSDF"]
        for k, v in kw.items():
            bsdf.inputs[k].default_value = v
        return m, bsdf

    glass, _ = principled("Glass", **{"Base Color": (0.97, 0.99, 1.0, 1), "Roughness": 0.015,
                                      "IOR": 1.49, "Transmission Weight": 1.0})
    anod, anod_bsdf = principled("Anodised", **{"Base Color": (0.032, 0.034, 0.038, 1), "Metallic": 1.0,
                                                "Roughness": 0.36, "Anisotropic": 0.5})
    rubber, _ = principled("Loop", **{"Base Color": (0.018, 0.019, 0.021, 1), "Roughness": 0.48,
                                      "Specular IOR Level": 0.5, "Coat Weight": 0.3, "Coat Roughness": 0.25})
    etch, _ = principled("Etch", **{"Base Color": (0.85, 0.87, 0.9, 1), "Roughness": 0.65,
                                    "Transmission Weight": 0.0, "Alpha": 0.55})

    # ---- glass body (one closed profile: outside up, inside down)
    prof = outer_profile() + inner_profile()
    body = lathe("Glass", prof)
    body.data.materials.append(glass)

    # ---- etched scale on the near side, right of centre: 1/8 steps
    ticks = []
    for i in range(1, 8):
        z = FLOOR_Z + (FULL_Z - FLOOR_Z) * i / 8
        major = i % 2 == 0
        span = math.radians(13 if major else 7)
        centre = math.radians(-90 + 34)          # -90 deg faces the camera
        a0 = centre - span / 2 if not major else centre - span / 2
        bm = bmesh.new()
        n = 10
        h = 0.55 if major else 0.45
        rr = R + 0.06
        vs = []
        for k in range(n + 1):
            a = a0 + span * k / n
            vs.append((bm.verts.new((rr * math.cos(a) * MM, rr * math.sin(a) * MM, (z - h / 2) * MM)),
                       bm.verts.new((rr * math.cos(a) * MM, rr * math.sin(a) * MM, (z + h / 2) * MM))))
        for (a, b), (c, d) in zip(vs, vs[1:]):
            bm.faces.new((a, c, d, b))
        me = bpy.data.meshes.new(f"tick{i}")
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new(f"tick{i}", me)
        scene.collection.objects.link(ob)
        me.materials.append(etch)
        ticks.append(ob)

    # ---- cap: anodised, knurled grip band
    def knurl(phi, r, z):
        if 169.0 <= z <= 199.0 and r > CAP_R - 0.5:
            w = 0.5 + 0.5 * math.cos(phi * 72)
            fade = min(1.0, (z - 169.0) / 1.5, (199.0 - z) / 1.5)
            return r - 0.55 * (1 - w ** 0.6) * fade
        return r

    cap_prof = [(0.0, CAP_BOTTOM_Z), (CAP_R - 1.2, CAP_BOTTOM_Z)]
    cap_prof += arc(CAP_R - 1.2, CAP_BOTTOM_Z + 1.2, 1.2, -math.pi / 2, 0, 4)[1:]
    cap_prof += [(CAP_R, 167.0), (CAP_R - 0.35, 167.6), (CAP_R - 0.35, 168.4), (CAP_R, 169.0)]   # groove
    for k in range(1, 61):
        cap_prof.append((CAP_R, 169.0 + 30.0 * k / 60))
    cap_prof += [(CAP_R, CAP_TOP_Z - 4.0)]
    cap_prof += arc(CAP_R - 4.0, CAP_TOP_Z - 4.0, 4.0, 0, math.pi / 2, 10)[1:]
    cap_prof += [(10.0, CAP_TOP_Z), (0.0, CAP_TOP_Z)]
    cap = lathe("Cap", cap_prof, segs=432, radial=knurl)
    cap.data.materials.append(anod)

    # ---- loop handle: a stadium arch in the x-z plane, round section
    cu = bpy.data.curves.new("LoopCurve", "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = LOOP_TUBE * MM
    cu.bevel_resolution = 8
    sp = cu.splines.new("POLY")
    pts = [(-LOOP_HALF_W, CAP_TOP_Z - 2.0)]
    pts += [(-LOOP_HALF_W, LOOP_TOP_Z - LOOP_HALF_W * 0.7)]
    for k in range(1, 24):
        a = math.pi - math.pi * k / 24
        pts.append((LOOP_HALF_W * math.cos(a), LOOP_TOP_Z - LOOP_HALF_W * 0.7 + LOOP_HALF_W * 0.7 * math.sin(a)))
    pts += [(LOOP_HALF_W, LOOP_TOP_Z - LOOP_HALF_W * 0.7), (LOOP_HALF_W, CAP_TOP_Z - 2.0)]
    sp.points.add(len(pts) - 1)
    for p, (x, z) in zip(sp.points, pts):
        p.co = (x * MM, 0, z * MM, 1)
    loop = bpy.data.objects.new("Loop", cu)
    scene.collection.objects.link(loop)
    cu.materials.append(rubber)

    # ---- water (reference only)
    water = None
    if mode == "reference" and fill > 0.001:
        lz = FLOOR_Z + (FULL_Z - FLOOR_Z) * fill
        wp = [(0.0, FLOOR_Z + 0.02)]
        for r, z in inner_profile()[::-1]:
            if FLOOR_Z < z < lz and r > 0:
                wp.append((r - 0.03, z))
        wp += [(RI - 0.03, lz), (0.0, lz)]
        water = lathe("Water", wp)
        wm = bpy.data.materials.new("Water")
        wm.use_nodes = True
        nt = wm.node_tree
        bsdf = nt.nodes["Principled BSDF"]
        bsdf.inputs["Transmission Weight"].default_value = 1.0
        bsdf.inputs["IOR"].default_value = 1.333
        bsdf.inputs["Roughness"].default_value = 0.0
        vol = nt.nodes.new("ShaderNodeVolumeAbsorption")
        vol.inputs["Color"].default_value = (0.30, 0.68, 0.98, 1)
        vol.inputs["Density"].default_value = 22.0
        nt.links.new(vol.outputs[0], nt.nodes["Material Output"].inputs["Volume"])
        water.data.materials.append(wm)

    # ---- split the glass for the shell layers
    if mode in ("front", "back"):
        half(body, keep_front=(mode == "front"))
        if mode == "back":
            for ob in [cap, loop] + ticks:
                ob.visible_camera = False
            # the near half still exists for light paths, not for the camera
            near = lathe("GlassNear", prof)
            near.data.materials.append(glass)
            half(near, keep_front=True)
            near.visible_camera = False
        else:
            far = lathe("GlassFar", prof)
            far.data.materials.append(glass)
            half(far, keep_front=False)
            far.visible_camera = False

    # ---- camera: orthographic, raised ELEV, framing the design box
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = BOX_H * MM
    cam = bpy.data.objects.new("Cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    aim = Vector((0, 0, (YBASE - BOX_H / 2) / COS * MM))
    view = Vector((0, COS, -E))
    cam.location = aim - view * 1.0
    cam.rotation_euler = (math.pi / 2 - ELEV, 0, 0)

    # ---- lights: studio on black
    def area(name, loc, size, power, shape="RECTANGLE", size_y=None, color=(1, 1, 1)):
        ld = bpy.data.lights.new(name, "AREA")
        ld.shape = shape
        ld.size = size
        if size_y is not None:
            ld.size_y = size_y
        ld.energy = power
        ld.color = color
        ob = bpy.data.objects.new(name, ld)
        scene.collection.objects.link(ob)
        ob.location = loc
        target = Vector((0, 0, 0.11))
        d = (target - Vector(loc)).normalized()
        ob.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
        return ob

    # key softbox, front left: the broad soft streak on the left
    area("Key", (-0.42, -0.30, 0.16), 0.20, 10, size_y=0.70)
    # narrow strip, front left: the crisp streak inside the soft one
    area("Strip", (-0.26, -0.40, 0.14), 0.010, 4.5, size_y=0.75)
    # fill strip, front right: the dim streak near the right edge
    area("Fill", (0.40, -0.18, 0.14), 0.03, 1.2, size_y=0.70)
    # rim strips behind: the fine bright outline on both edges
    area("RimL", (-0.30, 0.38, 0.14), 0.025, 3.0, size_y=0.75)
    area("RimR", (0.30, 0.38, 0.14), 0.025, 2.4, size_y=0.75)
    # overhead: the cap top, shoulder and the loop's top edge
    area("Top", (-0.04, -0.22, 0.52), 0.55, 3.2, size_y=0.035)
    # soft overhead wash for the cap top, no hard shape in the glass
    area("Wash", (0.0, 0.10, 0.70), 0.60, 2.0, shape="DISK")

    world = bpy.data.worlds.new("World")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0, 0, 0, 1)
    bg.inputs["Strength"].default_value = 0.0

    return scene


def render(scene, mode, height, samples, out):
    s = scene
    s.render.engine = "CYCLES"
    s.cycles.device = "CPU"
    s.cycles.samples = samples
    s.cycles.use_denoising = True
    s.cycles.denoiser = "OPENIMAGEDENOISE"
    s.cycles.max_bounces = 16
    s.cycles.transmission_bounces = 16
    s.cycles.transparent_max_bounces = 16
    s.cycles.glossy_bounces = 8
    s.cycles.caustics_reflective = False
    s.cycles.caustics_refractive = mode == "reference"
    s.render.resolution_y = height
    s.render.resolution_x = int(round(height * BOX_W / BOX_H))
    s.render.resolution_percentage = 100
    s.view_settings.view_transform = "Standard"
    s.view_settings.look = "None"
    s.render.image_settings.file_format = "PNG"
    if mode in ("front", "back"):
        s.render.film_transparent = True
        s.cycles.film_transparent_glass = True
        s.cycles.film_transparent_roughness = 0.1
        s.render.image_settings.color_mode = "RGBA"
    else:
        s.render.film_transparent = False
        s.render.image_settings.color_mode = "RGB"
    s.render.filepath = out
    import bpy
    bpy.ops.render.render(write_still=True)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    ap = argparse.ArgumentParser()
    ap.add_argument("--mode", required=True, choices=["front", "back", "reference", "profile"])
    ap.add_argument("--fill", type=float, default=0.5)
    ap.add_argument("--height", type=int, default=1080)
    ap.add_argument("--samples", type=int, default=128)
    ap.add_argument("--out", required=True)
    a = ap.parse_args(argv)
    if a.mode == "profile":
        with open(a.out, "w") as f:
            json.dump(profile_json(), f, indent=1)
        return
    scene = build(a.mode, a.fill)
    render(scene, a.mode, a.height, a.samples, a.out)


if __name__ == "__main__":
    main()
