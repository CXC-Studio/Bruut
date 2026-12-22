# App icon

> **Do not copy this folder's output into the app.** The scripts draw an older icon: the retired coral (`#ff6b4a`) with a
> wider mark, in only five of the app's nine styles. Copying their result over `AppIcons.xcassets` or the Watch app's
> `Assets.xcassets` replaces the shipped red icons, and the repository has no script that can draw those again. If it has
> happened, restore both folders from git.

## The shipped icon

The mark is the owner's own, version **S**: three slanted plate bars stepping down to the left into a heavy slanted B (a
barbell end seen side-on, the B's stem the innermost plate). It is brand red `#FF2A14` on black (`#101012` at the top to
`#050506` at the bottom), leaning 11° like the wordmark. It is 766 × 467 px of the 1024 tile, 75% of the width, 15 px left
of centre and 12 px high. Flat fills, no glow; iOS adds the glass and depth.

The shipped files are the PNGs in the app. They came from a design export (`design/bruut-ahead`) that is not in this
repository, so there is nothing here to rebuild them from:

- `GymMaxx/Resources/AppIcons.xcassets`: nine `AppIcon*.appiconset` (light, dark and tinted) and nine
  `IconPreview*.imageset`, which the picker shows.
- `BruutWatch/Assets.xcassets/AppIcon.appiconset`: the Watch app's icon.

The nine, in picker order. The picker is Profile > Appearance (`Features/Profile/AppIconPicker.swift`) and the rules are in
`Model/AppIconStore.swift`. They are never sold.

| Icon | Earned by |
| --- | --- |
| Bruut, Blackout | Always there |
| Inverse | 10 workouts |
| Gold | 10 records |
| Iron | 50 workouts |
| Emerald | 12 weeks in a row on the weekly target |
| Chalk | 100 workouts |
| Halftone | Every muscle on the map trained within a week |
| Platinum | The top rung of any lift badge |

Gold, Iron, Emerald and Platinum are drawn as materials, lit from the top left. They keep the material in dark mode and go
flat white when tinted.

A new export replaces the files of the same names in the two folders above. Every PNG in an icon set has to be 1024 × 1024
RGB with no alpha channel, because the App Store rejects transparent app icons.

## What is in this folder

Kept for the geometry, the code that writes asset catalogues and the record of what was tried.

| File | What it does |
| --- | --- |
| `owner/mark.py` | The plates + B geometry as clean vectors. `VARIANTS` holds the owner-faithful A, refinements B-F and **S**, whose shape shipped. Here S is still 78% of the tile wide and coral by default; the shipped one is 75% and red. `tile(v, ink=, field=, layer=)` draws a 1024 tile or one layer. |
| `owner/refine.py` | **Draws the older coral set.** Renders S (and the runner-up T from `owner/bu.py`) in every style and appearance, the comparison sheets, and stages drop-in folders: `OUT/staging/S/` holds `GymMaxx/Resources/AppIcons.xcassets` (Bruut, Blackout, Gold, Iron and Chalk only, with their `IconPreview*` images), `BruutWatch/Assets.xcassets/AppIcon.appiconset` and `layers/`. |
| `build.py` | **Retired generator** of the old B-with-plate-ring icon. Still imported by `refine.py` for the style colours (`STYLES`, `PREVIEW_NAMES`) and the catalog writers (`appiconset`, `preview`, `watch_icon`, which save every PNG opaque RGB). Running it refuses unless given `--retired-b-ring`, because it writes straight into the app and would overwrite the shipped icons. |
| `owner/bu.py` | The owner's second idea (a B whose counter spells a U), version T. Not shipped. |
| `brand.py` | The wordmark's B polygons (same as `BrandGlyph` in `Components/Splash.swift`), the 11° slant, the `Sprint` colours. |
| `svg2png.cjs` | SVG to PNG through Playwright's Chromium. |
| `sheet.py` | Contact sheet: each icon at 1024, 180 and 60 px under the iOS mask, on a dark and a light wallpaper. |
| `concepts.py`, `plate3d.py`, `round2/`, `research/` | Earlier rejected concepts and the competitor research, kept to revisit the choice. |
| `layers/` | The older S mark, coral and 78% wide, as separate layers (PNG and SVG): `background`, `plates`, `letter`, plus white `plates-mono` and `letter-mono` for a mono/tinted look. |

To look at the older set, or to try a change to the mark, without touching the app (needs Pillow, and Node with
Playwright):

```sh
cd ios/Scripts/app-icon/owner
python3 ../research/fetch_icons.py /tmp/rivals          # only for the shelf sheets
python3 refine.py /tmp/icon/owner /tmp/rivals OWNER_PLATES.png OWNER_BU.png
# OWNER_*.png are the owner's two original sketches (only used on the sheet; not in the repository)
```

Everything it makes stays in `/tmp/icon/owner`. Leave it there.

## Adding an alternate

1. An `AppIcon<Name>.appiconset` and an `IconPreview<Name>.imageset` in `AppIcons.xcassets`.
2. A case in `AppIconChoice` (`Model/AppIconStore.swift`) with its title, line and rule.
3. Its name in `ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES` in `project.yml`.

The unit test `builtAppListsEveryAlternateIcon` fails if the last step is missed, and `everyPreviewImageShips` if the
preview image is.

## Icon Composer later

The build uses a plain `.appiconset` (1024 single size, iOS 18+ dark and tinted
appearances) because nobody here has a Mac to check an Icon Composer file.
The files in `layers/` are the older coral mark, so a layered icon first needs
layers in the shipped red and size. With those, on a Mac: open Icon Composer,
set the background to a black fill, add the plates and the letter as two
groups (letter on top), use white versions of both for the mono/tinted look, save as `GymMaxx/AppIcon.icon` and remove
`AppIcon.appiconset`. Check that XcodeGen adds the `.icon` as a resource. The
alternates stay `.appiconset`s.
