# Rendered equipment

> **`render_all.sh` deletes art the app uses.** Its `export.py` removes the whole of `Equipment.xcassets` before it writes
> its own images, a draft run included. Fifteen image sets in use have no generator in this repository and would be lost:
> `TodayHeroBar`, `RefreshLatBar`, `RefreshCable` and `RefreshPulley00` to `RefreshPulley11`. (`MachineStack` would go too;
> nothing uses it.) Commit first, and afterwards restore those folders with
> `git checkout -- <folder>`. `export_bars.py` on its own is safe: it only writes its own ten image sets.

Bruut's physical equipment art: a hex dumbbell, an Olympic bar end with
colour-coded bumper plates and a collar, and the gold record award. Everything comes from one
Blender scene setup (same materials, same studio lights, same colour
management), rendered to transparent PNGs. Numbers and text are not baked
in: the Swift views draw them, so any weight works.

| Swift view (`GymMaxx/DesignSystem/EquipmentArt.swift`) | Images | Drawn live |
| --- | --- | --- |
| `DumbbellArtView(weight:unit:pair:compact:)` | `DumbbellHero*`, `DumbbellPair*`, `DumbbellRack*`, each Light / Medium / Heavy | the weight, engraved on the near head's end face in perspective |
| `BarbellLoadView(perSide:barWeight:bar:animated:)` | `BarEnd`, `BarEndShort`, `BarEndEZ`, `BarEndTrap`, `BarCollar`, `BarPlate45/35/25/10/5/TwoAndHalf`, `BarKilo*` (25 to 1.25 kg) | the stack: plates slide along the sleeve axis, the collar follows, the sleeve tip is redrawn in front |
| `GoldPlateView(title:detail:compact:)` | `GoldPlate`, `GoldPlateSmall` | "NEW RECORD", the set and the lift, straight and centred in the enamel field |

Images live in `GymMaxx/Resources/Equipment.xcassets` at @2x and @3x for the
largest size each is drawn (hero and pair dumbbell 220 pt wide, rack slot
96 pt, bar canvas 320 pt, gold plate 260 pt and 56 pt). The geometry the
views need is generated into `GymMaxx/DesignSystem/EquipmentGeometry.swift`.

## Files

| File | What it does |
| --- | --- |
| `kit.py` | Shared materials, the studio light rig, camera fitting, render settings. **Tune the look here.** |
| `equipment.py` | Builds and renders each piece (modes `dumbbell`, `bar`, `gold`), and writes a `.json` beside each PNG with projected geometry in render pixels. |
| `export.py` | **Deletes the whole catalogue it is given**, then crops, downsamples (premultiplied, Lanczos) and writes the image sets, `EquipmentGeometry.swift` and `geometry.json`. |
| `export_bars.py` | Adds the short, EZ and trap bars and the kilogram plates, with `EquipmentBars.swift`, and touches nothing else. |
| `render_all.sh` | Runs all of the above. |
| `palette.py` | 8-bit palette PNGs with alpha (Pillow and numpy only), about 40% of the lossless size. |
| `check/contact.html`, `check/shoot.cjs` | Browser check: composites the exported layers exactly as the Swift views do, on black at phone scale, and screenshots it (`--debug` for the geometry overlay, `--gold` for the award close-up with real strings). |

## Regenerating

Needs Blender's Python module (`import bpy`, with Cycles and
OpenImageDenoise), and Pillow for `export.py` (plain `python3`). No network:
models are procedural, lights are area lights on a procedural world, and the
only font is Blender's built-in one.

Read the warning at the top first: both commands below write into the app, and
the draft replaces the shipped images with small, rough ones.

```sh
cd ios/Scripts/equipment
BPY=/opt/bpyenv/bin/python sh render_all.sh /tmp/equipment-raw
# quick look first: 40% size, 16 samples (about a minute)
DRAFT=1 sh render_all.sh /tmp/equipment-draft
```

The full run renders 29 layers (19 for `export.py`, 10 for `export_bars.py`) at twice their @3x size (64 samples by
default, `SAMPLES=` to change, denoised) and takes roughly 20-40 minutes on
4 CPU cores. It deletes and rewrites
`Equipment.xcassets`, and overwrites `EquipmentGeometry.swift` and
`EquipmentBars.swift` in the app; review the diff of the Swift files (the
constants move a little whenever a camera or a size changes).

Then check the composite:

```sh
node check/shoot.cjs ../../GymMaxx/Resources/Equipment.xcassets /tmp/equipment-raw/geometry.json /tmp/contact.png
node check/shoot.cjs ../../GymMaxx/Resources/Equipment.xcassets /tmp/equipment-raw/geometry.json /tmp/contact-debug.png --debug
```

The debug sheet outlines the label quads, the sleeve axis, every plate's two
faces and the gold text band. They must sit on the rendered edges.

The portable Blender app works too, and renders on the graphics card (OptiX,
then CUDA; `EQUIPMENT_CPU=1` keeps it on the CPU). About 15 seconds a layer:

```sh
blender -b -P equipment.py -- bar --layer ez --width 1920 --samples 64 --out /tmp/equipment-raw/bar_ez.png
python3 export_bars.py /tmp/equipment-raw ../../GymMaxx/Resources/Equipment.xcassets ../../GymMaxx/DesignSystem/EquipmentBars.swift
```

A single piece, for tuning:

```sh
$BPY equipment.py dumbbell --cls medium --view hero --width 640 --samples 24 --out /tmp/db.png
$BPY equipment.py bar --layer p45 --width 800 --samples 24 --out /tmp/p45.png
$BPY equipment.py gold --size large --width 600 --samples 24 --out /tmp/gold.png
```

## Where to tune

- **Materials** (`kit.py`, `Materials`): `rubber` (heads and bumpers: base
  colour, roughness range, moulding grain), `steel` / `sleeve` / `chrome` /
  `shaft` (metal finishes, turned grain via a radial tangent), `knurl` (the
  crossed helical grooves: count around and pitch along), `iron` (change
  plates), `anodised` (collar), `gold` (base colour, roughness, anisotropy,
  turned rings), `gold_reeded` (milled edge), `enamel` (the award's text
  field), `gold_polished` (the compact award's star). Bumper colours and
  lettering ink are in `PLATES` in `equipment.py` (lb convention: 45 blue,
  35 yellow, 25 green, 10 grey; 5 and 2.5 are black change plates; the
  app has no 55).
- **Lighting** (`kit.py`, `RIG`): one list of area lights placed in camera
  space around the subject, scaled to its size, so every view is lit the
  same way on screen (the bar skips the right rim strip, which mirrors off
  the plates' faces from its angle). Key upper left, a narrow strip inside it for crisp
  metal edges, a dim fill and a side box on the right, rim strips behind for
  the silhouette, an overhead strip, a floor bounce. The gold plate adds two
  boxes near the lens (`GOLD_LIGHTS` in `equipment.py`), since its face
  mirrors what's behind the camera. No emission, no bloom, no glare.
  Rim lights sit well behind the subject: anywhere near a mirror angle they
  light whole faces grey.
- **Colour** (`kit.py`): Khronos PBR Neutral view transform, so the black
  stays neutral and the gold stays gold.
- **Cameras** (`equipment.py`): `DB_VIEWS` (azimuth, elevation; the rack
  view is more end-on and from higher, like standing at a rack), `BAR_VIEW`
  (orthographic, 11 degrees off side-on, 9 down: close enough to side-on
  that the bar reads as one rod through the hubs, open enough that the outer
  plate's lettering reads), `GOLD_VIEW`.
- **Sizes** (`equipment.py`): `DB_CLASSES` (hex across flats, head length,
  handle diameter), `PLATES` (diameter and thickness in mm), sleeve length.
  `export.py` `CLASS_FILL` sets how much of the frame each dumbbell class
  fills (80 / 90 / 100%), so a light dumbbell still reads smaller but its
  number stays legible.

## How the geometry works

**Dumbbell.** The label rectangle is centred on the hexagon's centre (the
end face's optical centre), 1.1 Rc wide and 0.76 F tall, which just fits
inside the hexagon. The number sits dead centre in it, the unit small
below on the same centre line. Every class of a view is rendered with one camera framed on
the heavy dumbbell, resting on the same floor, and cropped to the same aspect
and floor line. `equipment.py` projects the corners of a label rectangle on
the near head's end face (inside the recessed panel), and `export.py`
normalises them to the cropped image (top-left, top-right, bottom-right,
bottom-left). `EquipmentProjection.map` builds the projective transform
(square-to-quad homography) that maps a flat label onto those four points,
so the number sits in the face's perspective.

**Bar.** The bar camera is orthographic, so moving a plate along the sleeve
is an exact 2D translation of its image: no re-render per position. Every
layer is rendered on the same canvas with its inner face on the shoulder
(x = 0), then cropped; `rect` says where the crop sits on the canvas. The
sleeve axis runs from `axisStart` (shoulder face centre) to `axisEnd`
(sleeve end centre, 415 mm), and each layer's `thickness` is its length in
fractions of that line. A plate at sleeve position s is drawn at
`rect + (axisEnd - axisStart) * s`.

The camera looks from slightly outboard, so it sees the plates' outer faces
and the sleeve tip passes in front of the outermost face. The view draws the
bar first, then plates inside out, then the collar, then the bar image again
masked to the sleeve beyond the collar's outer face (the sleeve's
cross-section ellipse there, `sleeveRadius`, plus everything further along
the axis). Plates rendered alone have the bar in the scene but hidden from
the camera, so its shadows and reflections still land on them.

**Gold award.** Not a weight plate: a thick turned-gold medallion, no hole,
with a reeded edge, a band of raised plate-style teeth, a polished bead and
a dark satin enamel field. Polished gold text on the enamel beat dark
engraving on satin gold for legibility at 260 and 120 pt (both were tried
with real strings). Orthographic, tilted 8 degrees, so circles are
axis-aligned ellipses. `center` is the face centre, `field` (same as
`dish`) the enamel field, `bandInner` / `bandOuter` the toothed band, `hub`
the compact award's star, all as radii in unit width and unit height. The
view lays text out in straight centred lines, each kept inside the circle's
chord at its height, and squashes the block by the field's height-to-width
ratio.

## Known limits

- Plates are lit alone, so there is no contact shadow where two plates
  touch; the outer plate covers most of that seam.
- Plate denominations are the app's lb set (45, 35, 25, 10, 5, 2.5) and kg
  set (25, 20, 15, 10, 5, 2.5, 1.25). Any other weight uses the nearest
  plate's image (VoiceOver still says the real weight).
- The dumbbell label is drawn by SwiftUI with the display face, not
  rendered, so it has no real depth: the engraving is two offset copies.
