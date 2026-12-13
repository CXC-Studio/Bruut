"""Renders both owner-mark families, the small-size and shelf checks, the
appearances and earned alternates of the best of each, the lockups, and
stages drop-in asset catalog sources. Exploration only: writes nothing in
the repo.

    python3 refine.py OUT_DIR RIVALS_DIR OWNER_PLATES.png OWNER_BU.png

OUT_DIR gets <variant>.png (1024), sheet `owner-logo-refine.png` one level
up, and staging/<S|T>/ with AppIcons.xcassets, the watch icon set and layers.
"""
import os
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, ".."))
sys.path.insert(0, os.path.join(HERE, "..", "round2"))
import build  # noqa: E402
import bu  # noqa: E402
import mark  # noqa: E402
from flat import letter_d, letter_w  # noqa: E402
from sheet import font, mask, wallpaper  # noqa: E402

RIVALS = ["strava", "hevy", "ladder", "peloton", "oura", "liftoff", "fitbod", "strong", "macrofactor",
          "stronglifts", "rp"]
BEST = {"S": (mark, "plates"), "T": (bu, "bu")}
STYLE_NAMES = [("AppIcon", "Bruut"), ("AppIconBlackout", "Blackout"), ("AppIconGold", "Gold"),
               ("AppIconIron", "Iron"), ("AppIconChalk", "Chalk")]


# ------------------------------------------------------------ SVG sources
def ink_for(letter, module):
    """(fill, defs) for a style's letter colour or gradient stops."""
    if not isinstance(letter, list):
        return letter, ""
    stops = "".join(f'<stop offset="{o}" stop-color="{c}"/>' for o, c in letter)
    if module is mark:   # plain tile coordinates: one gradient across the whole mark
        g = f'<linearGradient id="ink" gradientUnits="userSpaceOnUse" x1="250" y1="250" x2="780" y2="790">{stops}</linearGradient>'
    else:                # one transformed path: its own bounding box
        g = f'<linearGradient id="ink" x1="0.2" y1="0" x2="0.8" y2="1">{stops}</linearGradient>'
    return "url(#ink)", g


def styled(module, v, look):
    fill, defs = ink_for(look["letter"], module)
    return module.tile(v, ink=fill, field=look["field"], defs=defs)


def sources(out):
    svgs = {}
    for module in (mark, bu):
        for key, _, v in module.VARIANTS:
            svgs[key] = module.tile(v)
    for best, (module, _) in BEST.items():
        v = next(v for k, _, v in module.VARIANTS if k == best)
        for name, _ in STYLE_NAMES:
            looks = build.STYLES[name]
            svgs[f"{best}-{name}-any"] = styled(module, v, looks["any"])
            svgs[f"{best}-{name}-dark"] = styled(module, v, looks["dark"])
            svgs[f"{best}-{name}-tinted"] = module.tile(v, ink="#ffffff", field=("#000000", "#000000"))
        layers = ["background", "plates", "letter"] if module is mark else ["background", "letter"]
        for layer in layers:
            svgs[f"{best}-layer-{layer}"] = module.tile(v, layer=layer)
            if layer != "background":
                svgs[f"{best}-layer-{layer}-mono"] = module.tile(v, ink="#ffffff", layer=layer)
        svgs[f"{best}-markonly"] = module.tile(v, layer="letter") if module is bu else \
            module.tile(v, layer="plates").replace("</svg>", "") + module.tile(v, layer="letter").split("</defs>", 1)[1]
    # the wordmark for the lockups: BRUUT and RUUT, splash colours
    for word in ("BRUUT", "RUUT"):
        h, gap = 400, 36
        cols = {"B": "#ffffff", "R": "#ffffff", "U": "#ff6b4a", "T": "#ffffff"}
        widths = [letter_w(c, h) for c in word]
        W = int(sum(widths) - (len(word) - 1) * 0.194 * h + gap * (len(word) - 1) + 20)
        x, body = 10, ""
        for c, w in zip(word, widths):
            body += f'<path fill-rule="evenodd" fill="{cols[c]}" d="{letter_d(c, h, x, 12)}"/>'
            x += w - 0.194 * h + gap
        svgs[f"word-{word}"] = (f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{h + 24}" '
                                f'viewBox="0 0 {W} {h + 24}">{body}</svg>')
    paths = []
    for k, s in svgs.items():
        p = os.path.join(out, k + ".svg")
        with open(p, "w") as f:
            f.write(s)
        paths.append(p)
    import subprocess
    subprocess.run(["node", os.path.join(HERE, "..", "svg2png.cjs"), *paths], check=True)


# ------------------------------------------------------------ sheet parts
def masked(im, size):
    ic = im.convert("RGBA").resize((size, size), Image.LANCZOS)
    o = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    o.paste(ic, (0, 0), mask(size))
    return o


def text(img, xy, s, px=34, fill=(240, 240, 240)):
    ImageDraw.Draw(img).text(xy, s, fill=fill, font=font(px))


def heading(width, s, px=52):
    h = Image.new("RGBA", (width, px + 40), (0, 0, 0, 255))
    text(h, (30, 18), s, px, (255, 255, 255))
    return h


def big_row(width, items, size=400):
    """[(label, image, premasked)] at `size` on dark wallpaper."""
    gap = 30
    h = size + 110
    row = wallpaper(width, h, True)
    x = 30
    for label, im, pre in items:
        ic = im.convert("RGBA").resize((size, size), Image.LANCZOS) if pre else masked(im, size)
        row.alpha_composite(ic, (x, 20))
        text(row, (x, size + 34), label, 30)
        x += size + gap
    return row


def small_block(label, im):
    sizes = [180, 120, 60, 40]
    w = sum(sizes) + 5 * 30 + 20
    blk = Image.new("RGBA", (w, 2 * 230 + 60), (14, 14, 14, 255))
    text(blk, (14, 10), label, 34)
    for r, dark in enumerate((True, False)):
        wp = wallpaper(w, 230, dark)
        x = 30
        for s in sizes:
            wp.alpha_composite(masked(im, s), (x, (230 - s) // 2))
            x += s + 30
        blk.alpha_composite(wp, (0, 60 + r * 230))
    return blk


def grid(width, blocks, cols):
    bw, bh = blocks[0].size
    gap = 24
    rows = (len(blocks) + cols - 1) // cols
    g = Image.new("RGBA", (width, rows * (bh + gap) + gap), (0, 0, 0, 255))
    for i, b in enumerate(blocks):
        g.alpha_composite(b, (30 + (i % cols) * (bw + gap), gap + (i // cols) * (bh + gap)))
    return g


def shelf(width, entries, rivals_dir, dark, size=60):
    """Each entry: a row of rivals with the concept in the middle (outlined)."""
    rivals = [Image.open(os.path.join(rivals_dir, k + ".png")).convert("RGBA").resize((size, size), Image.LANCZOS)
              for k in RIVALS]
    gap, row_h = 22, size + 34
    sh = wallpaper(width, len(entries) * row_h + 30, dark)
    ink = (235, 235, 235) if dark else (30, 30, 30)
    for i, (label, im) in enumerate(entries):
        y = 20 + i * row_h
        text(sh, (20, y + size // 2 - 18), label, 30, ink)
        x = 110
        row = rivals[:5] + [masked(im, size)] + rivals[5:]
        for j, ic in enumerate(row):
            sh.alpha_composite(ic, (x, y))
            if j == 5:
                ImageDraw.Draw(sh).rectangle((x - 5, y - 5, x + size + 4, y + size + 4), outline=(255, 107, 74), width=2)
            x += size + gap
    return sh


def shelves(width, entries, rivals_dir, size=60):
    if size > 100:   # too wide for two side by side: dark above light
        a = shelf(width - 60, entries, rivals_dir, True, size)
        b = shelf(width - 60, entries, rivals_dir, False, size)
        out = Image.new("RGBA", (width, a.size[1] + b.size[1] + 30), (0, 0, 0, 255))
        out.alpha_composite(a, (30, 10))
        out.alpha_composite(b, (30, 20 + a.size[1]))
        return out
    half = (width - 90) // 2
    a = shelf(half, entries, rivals_dir, True, size)
    b = shelf(half, entries, rivals_dir, False, size)
    out = Image.new("RGBA", (width, a.size[1] + 20), (0, 0, 0, 255))
    out.alpha_composite(a, (30, 10))
    out.alpha_composite(b, (60 + half, 10))
    return out


def lockup(markonly, word, mark_h=420, pad=60, field=(0, 0, 0)):
    m = Image.open(markonly).convert("RGBA")
    bbox = m.getbbox()
    m = m.crop(bbox)
    m = m.resize((int(m.size[0] * mark_h / m.size[1]), mark_h), Image.LANCZOS)
    w = Image.open(word).convert("RGBA")
    w = w.crop(w.getbbox())
    wh = int(mark_h * 0.62)
    w = w.resize((int(w.size[0] * wh / w.size[1]), wh), Image.LANCZOS)
    W = pad * 3 + m.size[0] + w.size[0]
    H = mark_h + 2 * pad
    out = Image.new("RGBA", (W, H), (*field, 255))
    out.alpha_composite(m, (pad, pad))
    out.alpha_composite(w, (2 * pad + m.size[0], pad + (mark_h - wh) // 2))
    return out


def mark_as_b(markonly, word, mark_h=300, pad=60):
    """The mark standing in for the wordmark's B: mark + RUUT, same height."""
    m = Image.open(markonly).convert("RGBA")
    m = m.crop(m.getbbox())
    m = m.resize((int(m.size[0] * mark_h / m.size[1]), mark_h), Image.LANCZOS)
    w = Image.open(word).convert("RGBA")
    w = w.crop(w.getbbox())
    w = w.resize((int(w.size[0] * mark_h / w.size[1]), mark_h), Image.LANCZOS)
    W = pad * 2 + m.size[0] + 30 + w.size[0]
    out = Image.new("RGBA", (W, mark_h + 2 * pad), (0, 0, 0, 255))
    out.alpha_composite(m, (pad, pad))
    out.alpha_composite(w, (pad + m.size[0] + 30, pad))
    return out


def stack(blocks, width):
    H = sum(b.size[1] for b in blocks) + 20 * len(blocks)
    s = Image.new("RGBA", (width, H), (0, 0, 0, 255))
    y = 0
    for b in blocks:
        if b.size[0] > width:
            b = b.resize((width, int(b.size[1] * width / b.size[0])), Image.LANCZOS)
        s.alpha_composite(b, (0, y))
        y += b.size[1] + 20
    return s


# ------------------------------------------------------------ staging
def stage(out):
    for best in BEST:
        root = os.path.join(out, "staging", best)
        build.CATALOG = os.path.join(root, "GymMaxx", "Resources", "AppIcons.xcassets")
        build.WATCH = os.path.join(root, "BruutWatch", "Assets.xcassets")
        build.write_json(os.path.join(build.CATALOG, "Contents.json"), {"info": build.INFO})
        for name, _ in STYLE_NAMES:
            build.appiconset(name, {k: os.path.join(out, f"{best}-{name}-{k}.png") for k in ("any", "dark", "tinted")})
            build.preview(build.PREVIEW_NAMES[name], os.path.join(out, f"{best}-{name}-any.png"))
        build.watch_icon(os.path.join(out, f"{best}-AppIcon-any.png"))
        ld = os.path.join(root, "layers")
        os.makedirs(ld, exist_ok=True)
        for f in os.listdir(out):
            if f.startswith(f"{best}-layer-"):
                src = os.path.join(out, f)
                dst = os.path.join(ld, f[len(best) + 7:])
                if f.endswith(".png"):
                    im = Image.open(src)
                    (im.convert("RGB") if "background" in f else im.convert("RGBA")).save(dst, optimize=True)
                else:
                    with open(src) as a, open(dst, "w") as b:
                        b.write(a.read())


# ------------------------------------------------------------ main
def main():
    out, rivals_dir, own1, own2 = sys.argv[1:5]
    os.makedirs(out, exist_ok=True)
    sources(out)
    png = lambda k: Image.open(os.path.join(out, k + ".png"))  # noqa: E731
    WIDTH = 3900
    o1 = Image.open(own1).convert("RGB").crop((122, 122, 1129, 1129))
    o2 = Image.open(own2).convert("RGB").crop((41, 42, 1214, 1202))
    blocks = [heading(WIDTH, "Bruut icon: the owner's two ideas, redrawn and refined", 64),
              big_row(WIDTH, [("Owner's idea 1 (plates + B)", o1, False), ("Owner's idea 2 (B + U)", o2, False)], 560)]
    for fam, module, title in (("1", mark, "Family 1: plates + B (A-F, S = recommended)"),
                               ("2", bu, "Family 2: B + U monogram (G-L, T = recommended)")):
        vs = module.VARIANTS
        blocks.append(heading(WIDTH, title))
        blocks.append(big_row(WIDTH, [(k, png(k), False) for k, _, _ in vs], 440))
        legend = Image.new("RGBA", (WIDTH, 40 * ((len(vs) + 1) // 2) + 20), (0, 0, 0, 255))
        for i, (k, t, _) in enumerate(vs):
            text(legend, (30 + (i % 2) * 1900, 10 + (i // 2) * 40), f"{k}: {t}", 30)
        blocks.append(legend)
        blocks.append(heading(WIDTH, "Small sizes: 180, 120, 60, 40 px, iOS mask, dark and light wallpaper", 40))
        blocks.append(grid(WIDTH, [small_block(k, png(k)) for k, _, _ in vs], 6))
        blocks.append(heading(WIDTH, "Shelf at 60 px: Strava, Hevy, Ladder, Peloton, Oura | concept | Liftoff, Fitbod, Strong, MacroFactor, StrongLifts, RP", 40))
        blocks.append(shelves(WIDTH, [(k, png(k)) for k, _, _ in vs], rivals_dir))
    for best, (module, fam) in BEST.items():
        blocks.append(heading(WIDTH, f"{best}: appearances (default, dark, tinted) and the earned alternates"))
        items = [("Default", png(f"{best}-AppIcon-any"), False), ("Dark", png(f"{best}-AppIcon-dark"), False),
                 ("Tinted", png(f"{best}-AppIcon-tinted"), False)]
        items += [(label, png(f"{best}-{name}-any"), False) for name, label in STYLE_NAMES[1:]]
        blocks.append(big_row(WIDTH, items, 400))
        blocks.append(heading(WIDTH, f"{best}: lockups (mark + BRUUT; the mark as the wordmark's B)", 40))
        lk = lockup(os.path.join(out, f"{best}-markonly.png"), os.path.join(out, "word-BRUUT.png"))
        lb = mark_as_b(os.path.join(out, f"{best}-markonly.png"), os.path.join(out, "word-RUUT.png"))
        row = Image.new("RGBA", (WIDTH, max(lk.size[1], lb.size[1]) + 40), (0, 0, 0, 255))
        row.alpha_composite(lk, (30, 20))
        row.alpha_composite(lb, (min(60 + lk.size[0], WIDTH - lb.size[0]), 20))
        blocks.append(row)
    blocks.append(heading(WIDTH, "Best of each, side by side: S (plates + B) and T (B + U) at 180 and 60 px on the shelf"))
    blocks.append(shelves(WIDTH, [("S", png("S")), ("T", png("T"))], rivals_dir, 180))
    blocks.append(shelves(WIDTH, [("S", png("S")), ("T", png("T"))], rivals_dir, 60))
    sheet = stack(blocks, WIDTH)
    sheet.convert("RGB").save(os.path.join(out, "..", "owner-logo-refine.png"), optimize=True)
    stage(out)


if __name__ == "__main__":
    main()
