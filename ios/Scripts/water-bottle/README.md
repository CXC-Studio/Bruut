# Water bottle shell

The water tracker's bottle (`WaterBottleView`, in
`GymMaxx/DesignSystem/WaterBottle.swift`) is two still images around
water drawn live in SwiftUI:

| Layer | What it is | Source |
| --- | --- | --- |
| `WaterBottleBack` | far half of the glass and base | Cycles render, this folder |
| liquid | water, surface, ripples, bubbles, splash | `WaterLiquidRenderer` + `WaterPhysics` |
| `WaterBottleFront` | near half of the glass, etched scale, cap and loop | Cycles render, this folder |

The images live in `GymMaxx/Resources/WaterBottle.xcassets` at @2x (720 px
tall) and @3x (1080 px tall). The Home card's small bottle reuses them.

## How the render works

`bottle.py` builds the bottle from code in Blender (no downloaded models or
HDRIs): the glass is a lathe of a closed (radius, height) profile, so it has
real wall thickness and a thick base; the cap is a lathe with a knurled grip
band; the loop is a bevelled curve. Lighting is a studio rig of area lights
on a black world: a broad softbox and a narrow strip on the left (the soft
and crisp vertical streaks), a dim fill on the right, two rim strips behind
(the fine outline), and a thin wide strip overhead (the arc on the shoulder).

The camera is orthographic and raised 6.9 degrees, so a circle of radius r at
height z lands on screen as an ellipse rx = r, ry = 0.12 r, centred at
y = 232.48 - 0.9928 z (design units, the 100 x 240 box, 1 unit = 1 mm). The
liquid code uses the same projection, so the drawn water sits exactly
inside the rendered glass.

The shell is split at the plane through the bottle's axis square to the
view: the far half renders into the back image, the near half (with the
scale and cap) into the front image. Both use transparent film with
"transparent glass", so the PNGs carry only the glass's reflections, with
alpha, and composite over anything. Each half stays in the scene, hidden
from the camera, while the other renders, so reflections between the two
halves stay in.

## Regenerating

Needs Blender's Python module (`import bpy`, built with Cycles and
OpenImageDenoise) and Pillow.

```sh
BPY=/opt/bpyenv/bin/python sh render_all.sh /tmp/bottle-out
```

That renders each layer at 2160 px tall (160 samples, denoised, about 5 to
10 minutes each on 4 CPU cores), then `downsample.py` scales them to 1080 and
720 px in premultiplied alpha (supersampling: clean edges, no grain). Copy
`WaterBottleBack@2x.png`, `@3x`, `WaterBottleFront@2x.png` and `@3x` over the
files in the asset catalog's two image sets.

Other modes:

```sh
# The whole bottle with physically shaded water at a fill, on black: the
# ground truth the liquid colours were tuned against.
$BPY bottle.py --mode reference --fill 0.5 --height 900 --samples 128 --out ref50.png
# The cavity and outer silhouettes as JSON.
$BPY bottle.py --mode profile --out profile.json
```

If you change the profile (anything in the geometry block at the top of
`bottle.py`), re-render both layers and update `WaterBottleGeometry` in
`WaterBottle.swift`: `cavity` comes from `profile.json`'s `cavity` list
(x, top, bottom per column, flattened), and `floorY`, `fullY`,
`cavityRadius` from the same file. `WaterPhysics.K.aspect` is
(floorY - fullY) / cavityRadius.
