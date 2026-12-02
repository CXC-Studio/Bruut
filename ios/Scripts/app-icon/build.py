"""RETIRED as the icon generator. The shipped icon is now the owner's
plates-and-B mark ("S"), drawn by owner/mark.py and staged by owner/refine.py,
which still imports this module for its STYLES colours and its asset-catalog
writers (appiconset, preview, watch_icon). See README.md.

Running this file draws the old B-with-plate-ring icon and would overwrite the
shipped S icons, so it refuses unless given --retired-b-ring:

    python3 build.py --retired-b-ring [WORK_DIR]

Old description: Bruut's app icons: the main icon, the earned alternates,
their dark and tinted versions, the separate layers, the in-app previews and
the watch icon.

Writes, relative to ios/:
  GymMaxx/Resources/AppIcons.xcassets/AppIcon*.appiconset   single 1024 icons
      with iOS 18+ dark and tinted appearances
  GymMaxx/Resources/AppIcons.xcassets/IconPreview*.imageset 60 pt previews
      for Settings > App icon (app icon sets can't be loaded as images)
  BruutWatch/Assets.xcassets/AppIcon.appiconset             the watch icon
  Scripts/app-icon/layers/<style>/                          background, plate
      and letter as separate transparent layers (PNG and SVG), plus a white
      letter for a mono/tinted layer, for an Icon Composer .icon later

The design: a black field, the brand B slanted 11 degrees, and the raised lip
of a bumper plate behind it, lit from the top left like Liquid Glass. The
plate lip is quiet on purpose: at 60 px only the B reads. Flat fills, no glow;
iOS adds the depth. Needs Pillow and Node with Playwright (svg2png.cjs).
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile

from PIL import Image

from brand import b_polys, svg_path

HERE = os.path.dirname(os.path.abspath(__file__))
IOS = os.path.normpath(os.path.join(HERE, "..", ".."))
CATALOG = os.path.join(IOS, "GymMaxx", "Resources", "AppIcons.xcassets")
WATCH = os.path.join(IOS, "BruutWatch", "Assets.xcassets")
LAYERS = os.path.join(HERE, "layers")

N = 1024
B_HEIGHT = 560
RING_R, RING_W = 420, 22      # the plate's raised lip
HAIR_R, HAIR_W = 388, 6       # the step inside the lip

# Each style: the field (top, bottom), the lip (highlight, mid, shadow), the
# hairline, and the letter (a flat colour or gradient stops, top left to
# bottom right).
STYLES = {
    "AppIcon": {
        "any": dict(field=("#161616", "#000000"), lip=("#4a4a4a", "#202020", "#141414"), hair="#1a1a1a", letter="#ff6b4a"),
        "dark": dict(field=("#0b0b0b", "#000000"), lip=("#383838", "#1a1a1a", "#0f0f0f"), hair="#141414", letter="#ff6b4a"),
    },
    "AppIconBlackout": {
        "any": dict(field=("#101010", "#000000"), lip=("#2e2e2e", "#161616", "#0c0c0c"), hair="#141414",
                    letter=[("0", "#6a6a6a"), ("1", "#3a3a3a")]),
        "dark": dict(field=("#080808", "#000000"), lip=("#262626", "#121212", "#0a0a0a"), hair="#101010",
                     letter=[("0", "#5e5e5e"), ("1", "#333333")]),
    },
    "AppIconGold": {
        "any": dict(field=("#17130b", "#000000"), lip=("#8c6b25", "#3a2c0e", "#1a1406"), hair="#211a0a",
                    letter=[("0", "#ffe6a3"), ("0.45", "#ffc94d"), ("1", "#c98a22")]),
        "dark": dict(field=("#0c0a06", "#000000"), lip=("#6e5420", "#2c220b", "#140f05"), hair="#1a1408",
                     letter=[("0", "#ffe09a"), ("0.45", "#f5bd45"), ("1", "#b97c1c")]),
    },
    "AppIconIron": {
        "any": dict(field=("#15171a", "#000000"), lip=("#6b6f75", "#26282c", "#141518"), hair="#1c1e21",
                    letter=[("0", "#eef0f2"), ("0.5", "#a8acb2"), ("1", "#676b71")]),
        "dark": dict(field=("#0b0c0d", "#000000"), lip=("#55585d", "#1f2124", "#101113"), hair="#16181a",
                     letter=[("0", "#dfe1e4"), ("0.5", "#9a9ea4"), ("1", "#5c6066")]),
    },
    "AppIconChalk": {
        "any": dict(field=("#f4f2ed", "#d9d5cc"), lip=("#ffffff", "#e2ded6", "#bcb6aa"), hair="#d3cec5",
                    letter="#141414"),
        "dark": dict(field=("#121212", "#000000"), lip=("#3a3a3a", "#1c1c1c", "#101010"), hair="#181818",
                     letter="#ece9e2"),
    },
}
# Tinted: iOS takes a greyscale icon and tints it, so every style shares one.
TINTED = dict(field=("#000000", "#000000"), lip=("#5a5a5a", "#2e2e2e", "#1e1e1e"), hair="#141414", letter="#ffffff")

# What each alternate is called in the app (the main icon is "Bruut").
PREVIEW_NAMES = {"AppIcon": "IconPreview", "AppIconBlackout": "IconPreviewBlackout",
                 "AppIconGold": "IconPreviewGold", "AppIconIron": "IconPreviewIron",
                 "AppIconChalk": "IconPreviewChalk"}


def svg(body, defs=""):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{N}" height="{N}" viewBox="0 0 {N} {N}">'
            f"<defs>{defs}</defs>{body}</svg>")


def field(s):
    top, bottom = s["field"]
    d = (f'<linearGradient id="field" x1="0" y1="0" x2="0" y2="1">'
         f'<stop offset="0" stop-color="{top}"/><stop offset="1" stop-color="{bottom}"/></linearGradient>')
    return d, f'<rect width="{N}" height="{N}" fill="url(#field)"/>'


def plate(s):
    hi, mid, lo = s["lip"]
    d = (f'<linearGradient id="lip" x1="0.15" y1="0.1" x2="0.85" y2="0.9">'
         f'<stop offset="0" stop-color="{hi}"/><stop offset="0.5" stop-color="{mid}"/>'
         f'<stop offset="1" stop-color="{lo}"/></linearGradient>')
    c = N / 2
    return d, (f'<circle cx="{c}" cy="{c}" r="{RING_R}" fill="none" stroke="url(#lip)" stroke-width="{RING_W}"/>'
               f'<circle cx="{c}" cy="{c}" r="{HAIR_R}" fill="none" stroke="{s["hair"]}" stroke-width="{HAIR_W}"/>')


def letter(s, fill=None):
    fill = fill or s["letter"]
    d = ""
    if isinstance(fill, list):
        stops = "".join(f'<stop offset="{o}" stop-color="{col}"/>' for o, col in fill)
        d = f'<linearGradient id="ink" x1="0.2" y1="0" x2="0.8" y2="1">{stops}</linearGradient>'
        fill = "url(#ink)"
    path = svg_path(b_polys(B_HEIGHT, N / 2, N / 2))
    return d, f'<path fill-rule="evenodd" fill="{fill}" d="{path}"/>'


def full(s):
    parts = [field(s), plate(s), letter(s)]
    return svg("".join(p[1] for p in parts), "".join(p[0] for p in parts))


def render(svgs, work):
    """{name: svg text} -> {name: PNG path}, through Chromium."""
    paths = []
    for name, text in svgs.items():
        p = os.path.join(work, name + ".svg")
        with open(p, "w") as f:
            f.write(text)
        paths.append(p)
    subprocess.run(["node", os.path.join(HERE, "svg2png.cjs"), *paths], check=True)
    return {n: os.path.join(work, n + ".png") for n in svgs}


def save_opaque(src, dst, size=N):
    im = Image.open(src).convert("RGB")  # icons must have no alpha channel
    if size != im.size[0]:
        im = im.resize((size, size), Image.LANCZOS)
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    im.save(dst, optimize=True)


def write_json(path, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        json.dump(data, f, indent=2)
        f.write("\n")


INFO = {"author": "xcode", "version": 1}


def appiconset(name, files):
    """A single-size iOS app icon set with dark and tinted appearances (the
    format Xcode 16+ writes)."""
    def entry(fn, appearance=None):
        e = {"filename": fn, "idiom": "universal", "platform": "ios", "size": "1024x1024"}
        if appearance:
            e = {"appearances": [{"appearance": "luminosity", "value": appearance}], **e}
        return e
    folder = os.path.join(CATALOG, name + ".appiconset")
    shutil.rmtree(folder, ignore_errors=True)
    for key, src in files.items():
        save_opaque(src, os.path.join(folder, f"{name}-{key}.png" if key != "any" else f"{name}.png"))
    write_json(os.path.join(folder, "Contents.json"), {"images": [
        entry(f"{name}.png"),
        entry(f"{name}-dark.png", "dark"),
        entry(f"{name}-tinted.png", "tinted"),
    ], "info": INFO})


def preview(name, src):
    folder = os.path.join(CATALOG, name + ".imageset")
    shutil.rmtree(folder, ignore_errors=True)
    save_opaque(src, os.path.join(folder, f"{name}@2x.png"), 120)
    save_opaque(src, os.path.join(folder, f"{name}@3x.png"), 180)
    write_json(os.path.join(folder, "Contents.json"), {"images": [
        {"idiom": "universal", "scale": "1x"},
        {"filename": f"{name}@2x.png", "idiom": "universal", "scale": "2x"},
        {"filename": f"{name}@3x.png", "idiom": "universal", "scale": "3x"},
    ], "info": INFO})


def watch_icon(src):
    folder = os.path.join(WATCH, "AppIcon.appiconset")
    shutil.rmtree(folder, ignore_errors=True)
    save_opaque(src, os.path.join(folder, "AppIcon.png"))
    write_json(os.path.join(folder, "Contents.json"), {"images": [
        {"filename": "AppIcon.png", "idiom": "universal", "platform": "watchos", "size": "1024x1024"},
    ], "info": INFO})
    write_json(os.path.join(WATCH, "Contents.json"), {"info": INFO})


def main():
    args = sys.argv[1:]
    if "--retired-b-ring" not in args:
        sys.exit("build.py draws the retired B-with-ring icon and would overwrite the shipped one.\n"
                 "The shipped icon comes from owner/mark.py + owner/refine.py (see README.md).\n"
                 "To draw the old icon anyway: python3 build.py --retired-b-ring [WORK_DIR]")
    args.remove("--retired-b-ring")
    work = args[0] if args else tempfile.mkdtemp(prefix="bruut-icon-")
    os.makedirs(work, exist_ok=True)
    svgs = {}
    for name, looks in STYLES.items():
        svgs[f"{name}-any"] = full(looks["any"])
        svgs[f"{name}-dark"] = full(looks["dark"])
        svgs[f"{name}-tinted"] = full(TINTED)
        # separate layers, light appearance, for Icon Composer
        s = looks["any"]
        for layer, fn in (("background", field), ("plate", plate), ("letter", letter)):
            d, body = fn(s)
            svgs[f"{name}-layer-{layer}"] = svg(body, d)
        d, body = letter(s, fill="#ffffff")
        svgs[f"{name}-layer-letter-mono"] = svg(body, d)
    pngs = render(svgs, work)

    write_json(os.path.join(CATALOG, "Contents.json"), {"info": INFO})
    for name in STYLES:
        appiconset(name, {k: pngs[f"{name}-{k}"] for k in ("any", "dark", "tinted")})
        preview(PREVIEW_NAMES[name], pngs[f"{name}-any"])
        out = os.path.join(LAYERS, name)
        shutil.rmtree(out, ignore_errors=True)
        os.makedirs(out)
        for layer in ("background", "plate", "letter", "letter-mono"):
            key = f"{name}-layer-{layer}"
            im = Image.open(pngs[key])
            (im.convert("RGB") if layer == "background" else im.convert("RGBA")).save(
                os.path.join(out, layer + ".png"), optimize=True)
            shutil.copy(os.path.join(work, key + ".svg"), os.path.join(out, layer + ".svg"))
    watch_icon(pngs["AppIcon-any"])
    print("work files in", work)


if __name__ == "__main__":
    main()
