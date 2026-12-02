"""Bruut water bottle: procedural Cycles render of the open glass vessel.

An open-mouthed, straight-walled glass with a heavy base and a rounded,
fire-polished rim: no lid, so the app can pour water in through the mouth
and let it overflow over the rim.

Run with the bpy module (no blender binary needed):

    /opt/bpyenv/bin/python bottle.py --mode front --height 1080 --samples 256 --out front@3x.png
    /opt/bpyenv/bin/python bottle.py --mode back  --height 1080 --samples 256 --out back@3x.png
    /opt/bpyenv/bin/python bottle.py --mode reference --fill 0.5 --height 900 --out ref50.png
    /opt/bpyenv/bin/python bottle.py --mode profile --out profile.json

Modes
  back       back half of the glass (the far wall, the far half of the rim
             and of the base), film transparent, transmissive glass
             transparent: what sits BEHIND the liquid.
  front      near half of the glass, the near half of the rim and the
             etched scale, same film settings: what sits IN FRONT of the
             liquid.
  reference  the whole glass with physically shaded water at --fill, on
             black, for tuning the procedural liquid against ground truth.
  profile    writes the vessel's numbers and silhouettes as JSON in the
             design box (100 x 240 units, y down), which the Swift code
             embeds.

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
E = 0.15                              # sin(elevation): ellipse ry/rx
ELEV = math.asin(E)
COS = math.cos(ELEV)
R = 44.0                              # outer radius
WALL = 3.0                            # side wall thickness
RI = R - WALL                         # cavity radius
BEAD = 1.0                            # the rolled lip stands this far proud of the wall
LIP = (WALL + BEAD) / 2               # rim roundover radius: a full round over the lip
FLOOR_Z = 12.0                        # top of the thick base
RIM_Z = 188.0                         # top of the rim
FULL_Z = RIM_Z - LIP                  # brim: water flush with the rim's inner edge
CAP_CUT = True
YBASE = BOX_H - 2.0 - R * E           # bottom front point sits 2 mm above the box bottom


def bezier(p0, p1, p2, p3, n):
    out = []
    for i in range(n + 1):
        t = i / n
        a, b, c, d = (1 - t) ** 3, 3 * (1 - t) ** 2 * t, 3 * (1 - t) * t ** 2, t ** 3
        out.append((a * p0[0] + b * p1[0] + c * p2[0] + d * p3[0],
                    a * p0[1] + b * p1[1] + c * p2[1] + d * p3[1]))
    return out


def arc(cx, cz, rad, a0, a1, n):
    return [(cx + rad * math.cos(a0 + (a1 - a0) * i / n), cz + rad * math.sin(a0 + (a1 - a0) * i / n)) for i in range(n + 1)]


def outer_profile():
    """(r, z) from the bottom centre up the outside to the top of the rim."""
    pts = [(0.0, 0.8), (R - 10, 0.0)]                     # a shallow punt
    pts += arc(R - 7, 7, 7, -math.pi / 2, 0, 12)[1:]      # bottom corner
    pts += [(R, RIM_Z - 10.0)]
    # the rolled lip: swells out by BEAD, then rounds over into the mouth
    pts += bezier((R, RIM_Z - 10.0), (R, RIM_Z - 7.5), (R + BEAD, RIM_Z - 6.5), (R + BEAD, RIM_Z - 4.5), 10)[1:]
    pts += [(R + BEAD, RIM_Z - LIP)]
    pts += arc(RI + LIP, RIM_Z - LIP, LIP, 0, math.pi / 2, 12)[1:]
    return pts


def inner_profile():
    """(r, z) from the top of the rim down the cavity to the floor centre."""
    pts = arc(RI + LIP, RIM_Z - LIP, LIP, math.pi / 2, math.pi, 12)[1:]
    pts += [(RI, FLOOR_Z + 5)]
    pts += arc(RI - 5, FLOOR_Z + 5, 5, 0, -math.pi / 2, 10)[1:]
    pts += [(0.0, FLOOR_Z)]
    return pts


def silhouette(profile, samples=161, open_top=False):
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
    # The cavity below the brim: the liquid is clipped to its walls and floor
    # (the mouth is open, so the Swift side ignores its top).
    cav_prof = [(RI, FULL_Z)] + [(r, z) for r, z in inner_profile() if z <= FULL_Z]
    cav = silhouette(cav_prof[::-1])
    out = silhouette(outer_profile())
    y = lambda z: round(YBASE - z * COS, 4)
    return {
        "box": [BOX_W, BOX_H], "e": E, "ybase": round(YBASE, 4), "cos": round(COS, 6),
        "R": R, "RI": RI, "floorZ": FLOOR_Z, "fullZ": FULL_Z, "rimZ": RIM_Z,
        "floorY": y(FLOOR_Z), "fullY": y(FULL_Z), "rimY": y(RIM_Z), "baseY": y(4.0),
        "aspect": round((FULL_Z - FLOOR_Z) / RI, 4),
        "rimFill": round((RIM_Z - FLOOR_Z) / (FULL_Z - FLOOR_Z), 4),
        "outsideRun": round((RIM_Z - 4.0) / (FULL_Z - FLOOR_Z), 4),
        "topFill": round((y(FLOOR_Z) + 6.0) / (y(FLOOR_Z) - y(FULL_Z)), 4),
        "cavity": [(x, b) for x, _, b in cav], "outer": out,
    }


# ---------------------------------------------------------------- blender
def build(mode, fill):
    import bpy
    import bmesh
    from mathutils import Vector

    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    MM = 0.001

    def lathe(name, prof, segs=192, smooth=True):
        """Revolve an (r, z) profile around Z."""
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
                    ring.append(bm.verts.new((r * math.cos(phi) * MM, r * math.sin(phi) * MM, z * MM)))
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
        if CAP_CUT:
            # Close the cut, so the wall's cross-section at the silhouette is
            # solid glass rather than an open edge.
            bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary], sides=0)
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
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

    glass, _ = principled("Glass", **{"Base Color": (0.97, 0.99, 1.0, 1), "Roughness": 0.012,
                                      "IOR": 1.50, "Transmission Weight": 1.0})
    etch, _ = principled("Etch", **{"Base Color": (0.85, 0.87, 0.9, 1), "Roughness": 0.65,
                                    "Transmission Weight": 0.0, "Alpha": 0.55})

    # ---- glass (one closed profile: outside up, over the rim, inside down)
    prof = outer_profile() + inner_profile()
    body = lathe("Glass", prof, segs=256)
    body.data.materials.append(glass)

    # ---- etched scale on the near side, right of centre: 1/8 steps
    ticks = []
    for i in range(1, 8):
        z = FLOOR_Z + (FULL_Z - FLOOR_Z) * i / 8
        major = i % 2 == 0
        span = math.radians(13 if major else 7)
        centre = math.radians(-90 + 34)          # -90 deg faces the camera
        a0 = centre - span / 2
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

    # ---- water (reference only)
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
            for ob in ticks:
                ob.visible_camera = False
            # the near half still exists for light paths, not for the camera
            near = lathe("GlassNear", prof, segs=256)
            near.data.materials.append(glass)
            half(near, keep_front=True)
            near.visible_camera = False
        else:
            far = lathe("GlassFar", prof, segs=256)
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
    def area(name, loc, size, power, shape="RECTANGLE", size_y=None, color=(1, 1, 1), target=(0, 0, 0.10)):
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
        d = (Vector(target) - Vector(loc)).normalized()
        ob.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
        return ob

    # key softbox, front left: the broad soft streak on the left
    area("Key", (-0.42, -0.30, 0.14), 0.20, 10, size_y=0.70)
    # narrow strip, front left: the crisp streak inside the soft one
    area("Strip", (-0.26, -0.40, 0.12), 0.010, 4.5, size_y=0.75)
    # fill strip, front right: the dim streak near the right edge
    area("Fill", (0.40, -0.18, 0.12), 0.03, 1.2, size_y=0.70)
    # rim strips behind: the fine bright outline on both edges
    area("RimL", (-0.30, 0.38, 0.12), 0.025, 3.0, size_y=0.75)
    area("RimR", (0.30, 0.38, 0.12), 0.025, 2.4, size_y=0.75)
    # overhead strip in front: the bright bead along the near rim
    area("Top", (-0.04, -0.20, 0.50), 0.55, 3.0, size_y=0.035, target=(0, 0, 0.18))
    # overhead strip behind: the far rim and the inside of the mouth
    area("TopBack", (0.03, 0.22, 0.48), 0.45, 1.6, size_y=0.03, target=(0, 0, 0.18))
    # soft overhead wash: the floor and the base through the mouth
    area("Wash", (0.0, 0.10, 0.70), 0.60, 1.4, shape="DISK")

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
