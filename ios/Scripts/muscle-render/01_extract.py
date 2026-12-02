"""Step 1: pull the meshes we need out of the Z-Anatomy Startup.blend.

Run:  /opt/bpyenv/bin/python -I 01_extract.py <Startup.blend> <out/za_slim.blend>

The source file is untrusted third-party data. It is opened with embedded
Python auto-run disabled and nothing from it is executed. We copy the mesh
data of three collections into a fresh collection, bake each object's world
transform into its vertices, remember any subdivision level as a custom
property, and write just that collection to a small library file:

  "4: Muscular system"        muscles, tendons, fascia (bursae dropped)
  "1: Skeletal system"        bones and cartilage (used for knees, shins, ...)
  "9: Regions of human body"  low-poly skin patches (head, hands, feet)
  "7: Nervous system & ..."   only the sclera, iris and cornea (eyes)
"""
import sys
import time

import bpy

src, dst = sys.argv[-2], sys.argv[-1]
bpy.context.preferences.filepaths.use_scripts_auto_execute = False
t0 = time.time()
bpy.ops.wm.open_mainfile(filepath=src, use_scripts=False)
print(f"opened in {time.time() - t0:.1f}s")

GROUPS = {
    "4: Muscular system": "M",
    "1: Skeletal system": "B",
    "9: Regions of human body": "S",
    "7: Nervous system & Sense organs": "E",  # eyes only, see EYE
}
EYE = {"Sclera", "Iris", "Cornea"}
SKIP_MATS = {"Bursa", "Text"}

out = bpy.data.collections.new("BRUUT")
n = 0
for cname, tag in GROUPS.items():
    for o in list(bpy.data.collections[cname].objects):
        if o.type != "MESH" or len(o.data.vertices) < 8:
            continue
        mats = [m.name if m else "" for m in o.data.materials]
        if mats and mats[0] in SKIP_MATS:
            continue
        if tag == "S" and not (mats and mats[0].startswith(("Skin", "Nail", "Black"))):
            continue
        if tag == "E" and o.name.split(".")[0] not in EYE:
            continue
        name = o.name
        o.name = name + "__src"  # free the name for the copy
        me = o.data.copy()
        me.transform(o.matrix_world)
        me.name = "me_" + name
        ob = bpy.data.objects.new(name, me)
        ob["za_tag"] = tag
        ob["za_mat0"] = mats[0] if mats else ""
        sub = [m for m in o.modifiers if m.type == "SUBSURF"]
        ob["za_subsurf"] = sub[0].render_levels if sub else 0
        out.objects.link(ob)
        n += 1
print(f"copied {n} objects")
bpy.data.libraries.write(dst, {out}, fake_user=True, compress=True)
print(f"wrote {dst} in {time.time() - t0:.1f}s")
