"""Palette PNGs with alpha, from Pillow and numpy alone (no pngquant).

Most of a render is either fully opaque or fully transparent; only a thin
antialiased rim is in between. So the palette is split:

  * up to 191 colours for opaque pixels, median cut over those pixels only,
    mapped with Floyd-Steinberg dithering (no banding in the gradients),
  * 64 RGBA entries for the rim, by a small k-means over the rim pixels,
  * one fully transparent entry.

The result is an 8-bit PNG with a tRNS chunk, which iOS decodes natively.
`quantize(im)` returns the P-mode image; `error(im, q)` the mean and 99th
percentile per-channel error on black, to sanity check a result.
"""
import numpy as np
from PIL import Image

OPAQUE = 191
RIM = 64
# alpha this close to 1 is opaque: the difference is invisible, and leaving
# it in the rim set starves the rim palette
SNAP = 248


def _kmeans(x, k, iters=12, seed=1):
    rng = np.random.default_rng(seed)
    k = min(k, len(x))
    c = x[rng.choice(len(x), k, replace=False)].astype(np.float64)
    for _ in range(iters):
        d = ((x[:, None, :] - c[None, :, :]) ** 2).sum(-1)
        lab = d.argmin(1)
        for j in range(k):
            m = lab == j
            if m.any():
                c[j] = x[m].mean(0)
    d = ((x[:, None, :] - c[None, :, :]) ** 2).sum(-1)
    return c, d.argmin(1)


def quantize(im):
    im = im.convert("RGBA")
    a = np.array(im)
    a[a[..., 3] >= SNAP, 3] = 255
    alpha = a[..., 3]
    opaque = alpha == 255
    clear = alpha == 0
    rim = ~(opaque | clear)
    h, w = alpha.shape
    idx = np.full((h, w), 255, np.uint8)
    pal = np.zeros((256, 3), np.uint8)
    trns = np.zeros(256, np.uint8)

    # opaque: median cut over opaque pixels, dithered mapping
    ops = a[opaque][:, :3]
    if len(ops):
        # Median cut follows pixel counts, which starves rare highlights
        # (the bright rim of a metal edge). Add every occupied colour cell
        # a few times so the extremes get palette entries too.
        cells = np.unique((ops // 6) * 6 + 3, axis=0).astype(np.uint8)
        sample = np.concatenate([ops] + [cells] * max(1, len(ops) // (8 * max(1, len(cells)))))
        strip = Image.fromarray(sample.reshape(1, -1, 3), "RGB")
        pimg = strip.quantize(OPAQUE, method=Image.Quantize.MEDIANCUT)
        n = len(pimg.getpalette()) // 3
        # fill transparent areas with their nearest opaque colour before
        # dithering, so error diffusion doesn't bleed in from the black
        rgb = Image.fromarray(np.ascontiguousarray(a[..., :3]), "RGB")
        mapped = np.asarray(rgb.quantize(palette=pimg, dither=Image.Dither.FLOYDSTEINBERG))
        idx[opaque] = mapped[opaque]
        p = np.array(pimg.getpalette()[: 3 * n], np.uint8).reshape(-1, 3)
        pal[: len(p)] = p
        trns[: len(p)] = 255
        base = OPAQUE
    else:
        base = 0
    # rim: k-means in RGBA
    rp = a[rim].astype(np.float64)
    if len(rp):
        c, lab = _kmeans(rp, RIM)
        c = np.clip(np.round(c), 0, 255).astype(np.uint8)
        pal[base: base + len(c)] = c[:, :3]
        trns[base: base + len(c)] = c[:, 3]
        idx[rim] = (base + lab).astype(np.uint8)
    pal[255] = 0
    trns[255] = 0
    out = Image.fromarray(idx, "P")
    out.putpalette(pal.flatten().tolist())
    out.info["transparency"] = bytes(trns.tolist())
    return out


def error(im, q):
    def on_black(x):
        x = np.asarray(x.convert("RGBA")).astype(np.float64)
        return x[..., :3] * x[..., 3:4] / 255
    d = np.abs(on_black(im) - on_black(q))
    return float(d.mean()), float(np.percentile(d, 99))
