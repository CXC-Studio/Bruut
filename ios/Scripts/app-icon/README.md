# App icon

Bruut's icon is the owner's own mark, version **S**: three slanted plate bars
stepping down to the left into a heavy slanted B (a barbell end seen side-on,
the B's stem the innermost plate), brand red `#FF2A14` on black (`#101012` at
the top to `#050506` at the bottom), leaning 11° like the wordmark. The mark's
ink spans **75% of the tile width** (768 × 466 px of 1024; it was 78%, where the
plates touched the squircle's shoulders), sitting 15 px left of centre and
12 px high. Every alternate uses the same scale. Flat fills, no glow; iOS adds
the glass and depth. Coral (`#ff6b4a`) is retired.

The shipped set is the owner-confirmed one in
`design/bruut-ahead/icon-export/` (how each was made, the colours and the
material construction are in `design/bruut-ahead/DESIGN.md`, "App icon").
Earned alternates, in picker order (Settings > App icon, `AppIconPicker.swift`,
rules in `Model/AppIconStore.swift`): **Blackout** (always), **Inverse**
(10 workouts), **Gold** (10 records), **Iron** (50 workouts), **Emerald**
(12 weeks running on the weekly target), **Chalk** (100 workouts),
**Halftone** (all 18 muscle groups trained in the map's 7-day window),
**Platinum** (the top rung of any lift badge). Never sold. Each is the same S
mark in that style's colours, with dark and tinted appearances. Gold, Iron,
Emerald and Platinum are material marks (a body ramp per piece, a hotspot,
grain on the metals, a gloss on Emerald, one diagonal glint and chamfered
edges, all from one top-left light); they keep the material in dark mode and
go flat white when tinted.

Installing a new export: copy each `*.appiconset` and `IconPreview*.imageset`
from `design/bruut-ahead/icon-export/` into `GymMaxx/Resources/AppIcons.xcassets/`
and `BruutWatch-AppIcon.appiconset/`'s files into
`BruutWatch/Assets.xcassets/AppIcon.appiconset/`. The scripts below made the
earlier coral sets and are kept for the geometry and the catalog writers.

| File | What it does |
| --- | --- |
| `owner/mark.py` | **The shipped mark.** The plates + B geometry as clean vectors; `VARIANTS` holds the owner-faithful A, refinements B-F and **S**, the shipped one. `tile(v, ink=, field=, layer=)` draws a 1024 tile or one layer. |
| `owner/refine.py` | **Builds the shipped art.** Renders S (and the runner-up T from `owner/bu.py`) in every style and appearance, the comparison sheets, and stages drop-in folders: `OUT/staging/S/` holds `GymMaxx/Resources/AppIcons.xcassets` (every icon set plus the `IconPreview*` images the picker shows), `BruutWatch/Assets.xcassets/AppIcon.appiconset` and `layers/`. |
| `build.py` | **Retired generator** of the old B-with-plate-ring icon. Still imported by `refine.py` for the style colours (`STYLES`, `PREVIEW_NAMES`) and the catalog writers (`appiconset`, `preview`, `watch_icon`, which save every PNG opaque RGB). Running it refuses unless given `--retired-b-ring`, because it would overwrite the shipped icon. |
| `owner/bu.py` | The owner's second idea (a B whose counter spells a U), version T. Not shipped. |
| `brand.py` | The wordmark's B polygons (same as `BrandGlyph` in `Components/Splash.swift`), the 11° slant, the `Sprint` colours. |
| `svg2png.cjs` | SVG to PNG through Playwright's Chromium. |
| `sheet.py` | Contact sheet: each icon at 1024, 180 and 60 px under the iOS mask, on a dark and a light wallpaper. |
| `concepts.py`, `plate3d.py`, `round2/`, `research/` | Earlier rejected concepts and the competitor research, kept to revisit the choice. |
| `layers/` | The S mark as separate layers (PNG and SVG): `background`, `plates`, `letter`, plus white `plates-mono` and `letter-mono` for a mono/tinted look. |

Rebuilding the shipped icon (needs Pillow, Node + Playwright):

```sh
cd ios/Scripts/app-icon/owner
python3 ../research/fetch_icons.py /tmp/rivals          # only for the shelf sheets
python3 refine.py /tmp/icon/owner /tmp/rivals OWNER_PLATES.png OWNER_BU.png
# OWNER_*.png are the owner's two original sketches (only used on the sheet)
cp -R /tmp/icon/owner/staging/S/GymMaxx/Resources/AppIcons.xcassets ../../../GymMaxx/Resources/
cp -R /tmp/icon/owner/staging/S/BruutWatch/Assets.xcassets ../../../BruutWatch/
cp /tmp/icon/owner/staging/S/layers/* ../layers/
```

Every PNG in the icon sets must be 1024x1024 RGB with no alpha channel (the
App Store rejects transparent app icons); the writers in `build.py` flatten
them.

Adding an alternate: a style in `build.py` (`STYLES`, `PREVIEW_NAMES`) and in
`owner/refine.py` (`STYLE_NAMES`), a case in `AppIconChoice`, and its name in
`ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES` in `project.yml`. The unit test
`builtAppListsEveryAlternateIcon` fails if the last step is missed, and
`everyPreviewImageShips` if the preview image is.

## Icon Composer later

The build uses a plain `.appiconset` (1024 single size, iOS 18+ dark and tinted
appearances) because nobody here has a Mac to check an Icon Composer file.
To make a layered Liquid Glass `AppIcon.icon` on a Mac: open Icon Composer,
set the background to `layers/background` (or a black fill), add `plates` and
`letter` as two groups (letter on top), use `plates-mono` and `letter-mono`
for the mono/tinted look, save as `GymMaxx/AppIcon.icon` and remove
`AppIcon.appiconset`. Check that XcodeGen adds the `.icon` as a resource. The
alternates stay `.appiconset`s.
