# Water bottle shell

The app's water bottle (`WaterSceneView`, in
`GymMaxx/DesignSystem/WaterBottle.swift`) is the gym bottle with its lid
off, drawn as two still images with water drawn live in SwiftUI between
and over them:

| Layer | What it is | Source |
| --- | --- | --- |
| `WaterBottleBack` | far half of the glass, its lip and base | Cycles render, this folder |
| water | water, surface, ripples, bubbles, the stream pouring in | `WaterLiquidRenderer` + `WaterPhysics` |
| `WaterBottleFront` | near half of the glass, its lip and the etched scale | Cycles render, this folder |
| spill | the film over the lip and the runs down the outside | `WaterSpillRenderer` + `WaterPhysics` |

It shows in one place: the water card on the Health tab, 96 pt wide (84 on the
small iPhone). That card uses `WaterBottleView`, the bottle on its own, in its
compact style with tilt off. The Water page draws a row of glasses instead.

The places it was first made for are gone: the card on Home and the large
bottle in the tracker. Their code is still in the source but no screen shows
it: `WaterCard` (`Features/Water/WaterCard.swift`), `HomeTilePair`
(`Features/Home/HomeTiles.swift`) and the empty bottle in
`GymMaxx/DesignSystem/EmptyState.swift`. There the bottle was the card's background
and the overflow past the goal flooded the card from the bottom up, behind the
text (`WaterPool` in `GymMaxx/DesignSystem/WaterPool.swift`).

The images live in `GymMaxx/Resources/WaterBottle.xcassets` at @2x (720 px
tall) and @3x (1080 px tall).

## The bottle

A heavy glass body 92 mm across with a 9 mm base, a rounded shoulder, and
a short neck ending in a rolled lip (1.2 mm proud of the neck, rounded over
into the mouth) around a 57 mm open mouth. The etched scale marks eighths
of the volume on the straight part of the body.

Fill is volume: 0 is empty, 1 is full to the brim (the mouth's inner
edge). Because the shoulder and neck narrow, the surface's height is not
proportional to the volume, so `profile` mode exports the cavity's radius
at 121 heights and a table of where the surface stands for 49 volumes at 11
leans (0 to 0.5 rad), solved against a slab-and-column sum of the real
profile; `WaterBottleShape` in `WaterPhysics.swift` interpolates the
table and has the same sum for the tests. It also exports how much stays
in at each lean (the surface touching the lip on the low side), which is
where a tilted, nearly full bottle starts to run over. The 48 mm above the
lip are left clear for the stream that pours in when a drink is logged.

## How the render works

`bottle.py` builds the bottle from code in Blender (no downloaded models or
HDRIs): it is a lathe of one closed (radius, height) profile, up the
outside, over the rolled lip and down the inside, so it has real wall
thickness, a thick base and a believable lip. Lighting is a studio rig of
area lights on a black world: a broad softbox and a narrow strip on the
left (the soft and crisp vertical streaks), a dim fill on the right, two
rim strips behind (the fine outline), a thin strip overhead in front (the
arc on the shoulder and the light along the near lip) and one behind (the
far lip and the inside of the mouth).

The camera is orthographic and raised 6.9 degrees, so a circle of radius r
at height z lands on screen as an ellipse rx = r, ry = 0.12 r, centred at
y = 232.48 - 0.9928 z (design units, the 100 x 240 box, 1 unit = 1 mm). The
Swift code uses the same projection, so the drawn water sits exactly
inside the rendered glass and the runs follow its outside down the neck,
over the shoulder and down the body.

The shell is split at the plane through the axis square to the view: the
far half renders into the back image, the near half (with the scale) into
the front image. Both use transparent film with "transparent glass", so
the PNGs carry only the glass's reflections, with alpha, and composite
over anything. Each half stays in the scene, hidden from the camera, while
the other renders, so reflections between the two halves stay in.

## Regenerating

Needs Blender's Python module (`import bpy`, built with Cycles and
OpenImageDenoise), NumPy (for the volume tables) and Pillow.

```sh
BPY=/opt/bpyenv/bin/python sh render_all.sh /tmp/bottle-out
```

That renders each layer at 2160 px tall (160 samples, denoised, a few
minutes each on 4 CPU cores), writes `profile.json`, then `downsample.py`
scales the layers to 1080 and 720 px in premultiplied alpha (supersampling:
clean edges, no grain). Copy `WaterBottleBack@2x.png`, `@3x`,
`WaterBottleFront@2x.png` and `@3x` over the files in the asset catalog's
two image sets. `RIM_POWER` (default 3.0) sets the back rim strips, which
draw the outline.

Other modes:

```sh
# The whole bottle with physically shaded water at a fill (a share of the
# volume), on black: the ground truth the liquid colours were tuned against.
$BPY bottle.py --mode reference --fill 0.5 --height 900 --samples 128 --out ref50.png
# The bottle's numbers, silhouettes and volume tables as JSON.
$BPY bottle.py --mode profile --out profile.json
```

If you change the profile (anything in the geometry block at the top of
`bottle.py`), re-render both layers and update the Swift side from
`profile.json`:

- `WaterBottleGeometry` in `WaterBottle.swift`: `cavity` from the
  `cavity` list ((x, top, bottom) per column, flattened), `outerRadii`
  from `outerR`, and `floorY`, `fullY`, `rimY` (`lipY`), `baseY`
  (`ybase`), `cavityRadius` (`RI`), `outerRadius` (`R`), `mouthRadius`,
  `lipRadius` (`lipR`), `ellipse` (`e`), `cosElevation` (`cos`), `rimZ`
  (`lipZ`) and `fillHeight` (`fullZ - floorZ`).
- `WaterBottleShape` in `WaterPhysics.swift`: `radii`, `heights`
  (row by row) and `capacities` (`capacity`).
- `WaterPhysics.K`: `aspect`, `rimFill` (`lipFill`), `topFill`,
  `outsideRun` and `mouth`.
