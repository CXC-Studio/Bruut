# Water bottle shell

The water tracker's bottle (`WaterBottleView`, in
`GymMaxx/DesignSystem/WaterBottle.swift`) is an open glass, no lid, drawn
as two still images with water drawn live in SwiftUI between and over
them:

| Layer | What it is | Source |
| --- | --- | --- |
| `WaterBottleBack` | far half of the glass, its rim and base | Cycles render, this folder |
| water | water, surface, ripples, bubbles, the stream pouring in | `WaterLiquidRenderer` + `WaterPhysics` |
| `WaterBottleFront` | near half of the glass, its rim and the etched scale | Cycles render, this folder |
| spill | the film over the rim and the runs down the outside | `WaterSpillRenderer` + `WaterPhysics` |

The images live in `GymMaxx/Resources/WaterBottle.xcassets` at @2x (720 px
tall) and @3x (1080 px tall). The Home card's small bottle reuses them.

## The glass

A straight-walled glass, 88 mm across, with a heavy 12 mm base and a
rolled lip that stands 1 mm proud of the wall and rounds over into the
mouth. It is a cylinder on purpose: a tilted plane through a cylinder
holds the same volume, so the water can stay level with the world as the
phone tilts without the amount changing, and "full" is simply the brim.
Fill 0 is the floor, fill 1 the brim (water flush with the rim's inner
edge); past the goal the water stands a little proud of the rim and runs
over it. The 40 mm above the rim are left clear for the stream that pours
in when a drink is logged.

## How the render works

`bottle.py` builds the glass from code in Blender (no downloaded models or
HDRIs): it is a lathe of one closed (radius, height) profile, up the
outside, over the rounded lip and down the inside, so it has real wall
thickness, a thick base and a believable rim. Lighting is a studio rig of
area lights on a black world: a broad softbox and a narrow strip on the
left (the soft and crisp vertical streaks), a dim fill on the right, two
rim strips behind (the fine outline), a thin strip overhead in front (the
bead of light along the near rim) and one behind (the far rim and the
inside of the mouth).

The camera is orthographic and raised 8.6 degrees, so a circle of radius r
at height z lands on screen as an ellipse rx = r, ry = 0.15 r, centred at
y = 231.4 - 0.9887 z (design units, the 100 x 240 box, 1 unit = 1 mm). The
Swift code uses the same projection, so the drawn water sits exactly
inside the rendered glass and the runs follow its outside.

The shell is split at the plane through the axis square to the view: the
far half renders into the back image, the near half (with the scale) into
the front image. Both use transparent film with "transparent glass", so
the PNGs carry only the glass's reflections, with alpha, and composite
over anything. Each half stays in the scene, hidden from the camera, while
the other renders, so reflections between the two halves stay in.

## Regenerating

Needs Blender's Python module (`import bpy`, built with Cycles and
OpenImageDenoise) and Pillow.

```sh
BPY=/opt/bpyenv/bin/python sh render_all.sh /tmp/bottle-out
```

That renders each layer at 2160 px tall (160 samples, denoised, a few
minutes each on 4 CPU cores), writes `profile.json`, then `downsample.py`
scales the layers to 1080 and 720 px in premultiplied alpha (supersampling:
clean edges, no grain). Copy `WaterBottleBack@2x.png`, `@3x`,
`WaterBottleFront@2x.png` and `@3x` over the files in the asset catalog's
two image sets. `RIM_POWER` (default 1.6) sets the back rim strips, which
draw the outline.

Other modes:

```sh
# The whole glass with physically shaded water at a fill, on black: the
# ground truth the liquid colours were tuned against.
$BPY bottle.py --mode reference --fill 0.5 --height 900 --samples 128 --out ref50.png
# The glass's numbers and silhouettes as JSON.
$BPY bottle.py --mode profile --out profile.json
```

If you change the profile (anything in the geometry block at the top of
`bottle.py`), re-render both layers and update the Swift side from
`profile.json`:

- `WaterBottleGeometry` in `WaterBottle.swift`: `cavity` from the
  `cavity` list ((x, bottom) per column, flattened), and `floorY`,
  `fullY`, `rimY`, `baseY` (`ybase`), `cavityRadius` (`RI`),
  `outerRadius` (`R`), `ellipse` (`e`), `cosElevation` (`cos`), `rimZ`
  and `fillHeight` (`fullZ - floorZ`).
- `WaterPhysics.K`: `aspect`, `rimFill`, `topFill` and `outsideRun`.
