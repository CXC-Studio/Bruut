"""Crop, downsample and catalogue the equipment renders, and write the
geometry the Swift views use.

    python3 export.py <raw dir> <Equipment.xcassets> <EquipmentGeometry.swift> <geometry.json>

Reads the raw renders and their .json sidecars from equipment.py, then:
  * crops each family to one shared box (all dumbbell classes of a view share
    a frame, so a light dumbbell really is smaller than a heavy one; bar
    layers keep their place on the shared bar canvas),
  * downsamples to @3x and @2x for the design size in points, in
    premultiplied alpha (clean edges, no dark fringes),
  * writes the image sets, a Swift file of normalised constants, and the
    same constants as JSON for the browser check (check/contact.html).

Needs Pillow (python3, not the bpy interpreter).
"""
import json
import math
import os
import shutil
import sys

from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import palette  # noqa: E402

# 8-bit palette PNGs (about 40% of the size). LOSSLESS=1 keeps full RGBA.
LOSSLESS = bool(os.environ.get("LOSSLESS"))

RAW, CAT, SWIFT, GEO = sys.argv[1:5]

# design sizes in points (the widest each image is drawn)
DB_PT = {"hero": 220, "pair": 220, "rack": 96}
BAR_PT = 320
GOLD_PT = {"large": 260, "small": 56}
CLASSES = ["light", "medium", "heavy"]
PLATE_KEYS = [("p45", 45.0), ("p35", 35.0), ("p25", 25.0), ("p10", 10.0), ("p5", 5.0), ("p2_5", 2.5)]
ALPHA_T = 3


def load(name):
    im = Image.open(os.path.join(RAW, name + ".png")).convert("RGBA")
    with open(os.path.join(RAW, name + ".png.json")) as f:
        meta = json.load(f)
    return im, meta


def bbox(im):
    a = im.getchannel("A").point(lambda v: 255 if v > ALPHA_T else 0)
    return a.getbbox()


def union(boxes, pad, size):
    x0 = max(0, min(b[0] for b in boxes) - pad)
    y0 = max(0, min(b[1] for b in boxes) - pad)
    x1 = min(size[0], max(b[2] for b in boxes) + pad)
    y1 = min(size[1], max(b[3] for b in boxes) + pad)
    return (x0, y0, x1, y1)


sizes = {}


def imageset(name, crop, w3):
    """Write name@3x/@2x from a raw crop, @3x width w3 px."""
    d = os.path.join(CAT, name + ".imageset")
    os.makedirs(d, exist_ok=True)
    h3 = max(1, round(crop.height * w3 / crop.width))
    pm = crop.convert("RGBa")
    files = []
    for scale, f in (("3x", 1.0), ("2x", 2.0 / 3.0)):
        w, h = max(1, round(w3 * f)), max(1, round(h3 * f))
        out = pm.resize((w, h), Image.LANCZOS).convert("RGBA")
        fn = f"{name}@{scale}.png"
        p = os.path.join(d, fn)
        if not LOSSLESS:
            q = palette.quantize(out)
            mean, p99 = palette.error(out, q)
            if p99 <= 24:
                out = q
            else:
                print(f"  {fn}: palette error too high ({mean:.1f}/{p99:.0f}), kept lossless")
        out.save(p, optimize=True)
        sizes[fn] = os.path.getsize(p)
        files.append((scale, fn))
    contents = {"images": [{"idiom": "universal", "scale": "1x"}]
                + [{"filename": fn, "idiom": "universal", "scale": s} for s, fn in sorted(files)],
                "info": {"author": "xcode", "version": 1}}
    with open(os.path.join(d, "Contents.json"), "w") as f:
        json.dump(contents, f, indent=2)
        f.write("\n")
    return (w3, h3)


def norm(p, box):
    return [(p[0] - box[0]) / (box[2] - box[0]), (p[1] - box[1]) / (box[3] - box[1])]


if os.path.isdir(CAT):
    shutil.rmtree(CAT)
os.makedirs(CAT)
with open(os.path.join(CAT, "Contents.json"), "w") as f:
    f.write('{\n  "info" : { "author" : "xcode", "version" : 1 }\n}\n')

geo = {"dumbbell": {}, "bar": {}, "gold": {}}

# ---------------------------------------------------------------- dumbbells
# Each class of a view gets the same aspect and floor line. Real sizes would
# make a 15 lb dumbbell half the width of a 90 and its number unreadable in a
# 96 pt slot, so the classes fill 80, 90 and 100% of the frame instead: the
# size order still reads, the label stays legible.
CLASS_FILL = {"light": 0.80, "medium": 0.90, "heavy": 1.0}
PAD = 6

for view in ("hero", "pair", "rack"):
    ims = {c: load(f"db_{c}_{view}") for c in CLASSES}
    boxes = {c: bbox(ims[c][0]) for c in CLASSES}
    hb = boxes["heavy"]
    hw, hh = hb[2] - hb[0] + 2 * PAD, hb[3] - hb[1] + 2 * PAD
    entry = {"aspect": hw / hh, "classes": {}}
    for c in CLASSES:
        im, meta = ims[c]
        b = boxes[c]
        s = ((b[2] - b[0]) / (hb[2] - hb[0])) / CLASS_FILL[c]
        cw, ch = hw * s, hh * s
        cx = (b[0] + b[2]) / 2
        box = (round(cx - cw / 2), round(b[3] + PAD * s - ch), round(cx + cw / 2), round(b[3] + PAD * s))
        name = f"Dumbbell{view.title()}{c.title()}"
        imageset(name, im.crop(box), DB_PT[view] * 3)
        entry["classes"][c] = {"asset": name, "quad": [norm(p, box) for p in meta["quad"]]}
    geo["dumbbell"][view] = entry

# ---------------------------------------------------------------- barbell
bar, bmeta = load("bar_bar")
W, H = bar.size
k3 = BAR_PT * 3 / W
L = bmeta["sleeve_mm"]
p0, pL = bmeta["axis"]
canvas = (0, 0, W, H)
layers = {}


def layer(name, im):
    b = bbox(im)
    b = (max(0, b[0] - 2), max(0, b[1] - 2), min(W, b[2] + 2), min(H, b[3] + 2))
    imageset(name, im.crop(b), max(1, round((b[2] - b[0]) * k3)))
    return [b[0] / W, b[1] / H, (b[2] - b[0]) / W, (b[3] - b[1]) / H]


geo["bar"]["aspect"] = W / H
geo["bar"]["sleeveMM"] = L
geo["bar"]["axisStart"] = [p0[0] / W, p0[1] / H]
geo["bar"]["axisEnd"] = [pL[0] / W, pL[1] / H]
ring = bmeta["sleeve_ring"]
geo["bar"]["sleeveRadius"] = [max(abs(x - p0[0]) for x, _ in ring) / W, max(abs(y - p0[1]) for _, y in ring) / H]
geo["bar"]["bar"] = {"asset": "BarEnd", "rect": layer("BarEnd", bar)}
col, cmeta = load("bar_collar")
geo["bar"]["collar"] = {"asset": "BarCollar", "rect": layer("BarCollar", col), "thickness": bmeta["collar_w"] / L}
geo["bar"]["plates"] = []
for key, wt in PLATE_KEYS:
    im, m = load(f"bar_{key}")
    # Keep the two-and-a-half plate distinct from the generated symbol for 25.
    name = "BarPlateTwoAndHalf" if key == "p2_5" else "BarPlate" + key[1:]
    t = m["plates"][key]["t"]
    rims = m["rims"][key]
    geo["bar"]["plates"].append({
        "weight": wt, "asset": name, "rect": layer(name, im), "thickness": t / L,
        "radius": [max(abs(x - p0[0]) for x, _ in rims) / W, max(abs(y - p0[1]) for _, y in rims) / H],
    })

# ---------------------------------------------------------------- gold
for size_key in ("large", "small"):
    im, m = load(f"gold_{size_key}")
    b = bbox(im)
    b = (max(0, b[0] - 2), max(0, b[1] - 2), min(im.width, b[2] + 2), min(im.height, b[3] + 2))
    name = "GoldPlate" if size_key == "large" else "GoldPlateSmall"
    imageset(name, im.crop(b), GOLD_PT[size_key] * 3)
    bw, bh = b[2] - b[0], b[3] - b[1]

    def radii(pts):
        xs = [p[0] for p in pts]
        ys = [p[1] for p in pts]
        return [(max(xs) - min(xs)) / 2 / bw, (max(ys) - min(ys)) / 2 / bh]

    c = m["center"]
    geo["gold"][size_key] = {
        "asset": name, "aspect": bw / bh, "center": norm(c, b),
        "bandInner": radii(m["band"][0]), "bandOuter": radii(m["band"][1]),
        "hub": radii(m["hub"]), "dish": radii(m["dish"]), "field": radii(m["field"]),
    }

with open(GEO, "w") as f:
    json.dump(geo, f, indent=1)


# ---------------------------------------------------------------- swift
def n(v):
    return f"{v:.5f}"


def pt(p):
    return f"CGPoint(x: {n(p[0])}, y: {n(p[1])})"


def sz(p):
    return f"CGSize(width: {n(p[0])}, height: {n(p[1])})"


def rc(r):
    return f"CGRect(x: {n(r[0])}, y: {n(r[1])}, width: {n(r[2])}, height: {n(r[3])})"


out = []
w = out.append
w("// Generated by ios/Scripts/equipment/export.py from the Blender renders.")
w("// Do not edit by hand: re-run the script (see ios/Scripts/equipment/README.md).")
w("// All points and sizes are unit coordinates of the image or canvas they")
w("// belong to: x and y in 0...1 from the top-left corner.")
w("import CoreGraphics")
w("")
w("nonisolated enum EquipmentGeometry {")
w("    /// The four corners of a head's label panel, as seen on screen.")
w("    nonisolated struct Quad: Sendable, Equatable {")
w("        let topLeft: CGPoint, topRight: CGPoint, bottomRight: CGPoint, bottomLeft: CGPoint")
w("    }")
w("")
w("    /// One rendered dumbbell: its asset and the label panel on the near head's end face.")
w("    nonisolated struct DumbbellArt: Sendable {")
w("        let asset: String")
w("        let aspect: CGFloat")
w("        let quad: Quad")
w("    }")
w("")
w("    /// One bar layer on the shared bar canvas. `rect` is where the image sits")
w("    /// with the layer's inner face on the shoulder; `thickness` is its length")
w("    /// along the sleeve as a fraction of the axis line (axisStart to axisEnd).")
w("    nonisolated struct BarLayer: Sendable {")
w("        let weight: Double")
w("        let asset: String")
w("        let rect: CGRect")
w("        let thickness: CGFloat")
w("        /// Half the plate's on-screen width and height, for the vector fallback.")
w("        let radius: CGSize")
w("    }")
w("")
w("    nonisolated struct GoldArt: Sendable {")
w("        let asset: String")
w("        let aspect: CGFloat")
w("        /// Centre of the face, and the face's ellipses as radii in unit width")
w("        /// and unit height. `field` is the dark enamel text field (`dish` is")
w("        /// the same ellipse); bandInner...bandOuter is the toothed rim band;")
w("        /// `hub` is the star emblem on the compact award.")
w("        let center: CGPoint")
w("        let bandInner: CGSize")
w("        let bandOuter: CGSize")
w("        let hub: CGSize")
w("        let dish: CGSize")
w("        let field: CGSize")
w("    }")
w("")
w("    nonisolated enum DumbbellView: Sendable { case hero, pair, rack }")
w("    nonisolated enum HeadClass: Sendable { case light, medium, heavy }")
w("")
w("    static func dumbbell(_ view: DumbbellView, _ head: HeadClass) -> DumbbellArt {")
w("        switch (view, head) {")
for view in ("hero", "pair", "rack"):
    e = geo["dumbbell"][view]
    for c in CLASSES:
        q = e["classes"][c]["quad"]
        w(f"        case (.{view}, .{c}):")
        w(f"            DumbbellArt(asset: \"{e['classes'][c]['asset']}\", aspect: {n(e['aspect'])},")
        w(f"                        quad: Quad(topLeft: {pt(q[0])}, topRight: {pt(q[1])},")
        w(f"                                   bottomRight: {pt(q[2])}, bottomLeft: {pt(q[3])}))")
w("        }")
w("    }")
w("")
b = geo["bar"]
w("    nonisolated enum Bar {")
w("        /// Width over height of the bar canvas (shaft stub to sleeve end).")
w(f"        static let aspect: CGFloat = {n(b['aspect'])}")
w("        /// Loadable sleeve length in millimetres, shoulder face to sleeve end.")
w(f"        static let sleeveMM: CGFloat = {n(b['sleeveMM'])}")
w("        /// The sleeve axis on the canvas: the shoulder face's centre, and the")
w("        /// centre of the sleeve's end. A plate slides along this line.")
w(f"        static let axisStart = {pt(b['axisStart'])}")
w(f"        static let axisEnd = {pt(b['axisEnd'])}")
w("        /// The sleeve's cross-section on screen (half width, half height).")
w(f"        static let sleeveRadius = {sz(b['sleeveRadius'])}")
w(f"        static let bar = BarLayer(weight: 0, asset: \"{b['bar']['asset']}\", rect: {rc(b['bar']['rect'])}, thickness: 0, radius: .zero)")
c = b["collar"]
w(f"        static let collar = BarLayer(weight: 0, asset: \"{c['asset']}\", rect: {rc(c['rect'])}, thickness: {n(c['thickness'])}, radius: .zero)")
w("        /// Heaviest first: 45, 35, 25 bumpers, 10, 5, 2.5 iron.")
w("        static let plates: [BarLayer] = [")
for p in b["plates"]:
    w(f"            BarLayer(weight: {p['weight']}, asset: \"{p['asset']}\", rect: {rc(p['rect'])},")
    w(f"                     thickness: {n(p['thickness'])}, radius: {sz(p['radius'])}),")
w("        ]")
w("    }")
w("")
for key, label in (("large", "gold"), ("small", "goldSmall")):
    g = geo["gold"][key]
    w(f"    static let {label} = GoldArt(asset: \"{g['asset']}\", aspect: {n(g['aspect'])}, center: {pt(g['center'])},")
    w(f"                               bandInner: {sz(g['bandInner'])}, bandOuter: {sz(g['bandOuter'])},")
    w(f"                               hub: {sz(g['hub'])}, dish: {sz(g['dish'])}, field: {sz(g['field'])})")
w("}")
with open(SWIFT, "w") as f:
    f.write("\n".join(out) + "\n")

total = 0
for k in sorted(sizes):
    total += sizes[k]
    print(f"{sizes[k] / 1024:8.1f} KB  {k}")
print(f"{total / 1024:8.1f} KB  total ({len(sizes)} files)")
