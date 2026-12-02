# App icon

Bruut's icon: a black field, the brand B slanted 11° in coral, and the raised
lip of a bumper plate behind it, lit from the top left. Flat fills, no glow;
iOS adds the glass and depth. At 60 px only the B reads, which is the point.

Earned alternates (Settings > App icon, `AppIconPicker.swift`, rules in
`Model/AppIconStore.swift`): **Blackout** (always), **Gold** (10 records),
**Iron** (50 workouts), **Chalk** (100 workouts). Never sold.

| File | What it does |
| --- | --- |
| `brand.py` | The B polygons (same as `BrandGlyph` in `Components/Splash.swift`), the 11° slant, the `Sprint` colours. |
| `build.py` | **The shipped art.** Writes every app icon set (any, dark and tinted appearances), the 60 pt previews the picker shows, the watch icon, and `layers/`. Tune styles here. |
| `svg2png.cjs` | SVG to PNG through Playwright's Chromium. |
| `sheet.py` | Contact sheet: each icon at 1024, 180 and 60 px under the iOS mask, on a dark and a light wallpaper. |
| `concepts.py`, `plate3d.py` | The rejected concepts (flat ones, and 3D ones in Blender with `../equipment/kit.py`), kept to revisit the choice. |
| `layers/<set>/` | Background, plate and letter as separate layers (PNG and SVG), plus a white letter for a mono layer. |

```sh
cd ios/Scripts/app-icon
python3 build.py /tmp/icon-work          # needs Pillow, Node + Playwright
python3 sheet.py /tmp/icons.png 3 "Main=/tmp/icon-work/AppIcon-any.png" "Gold=/tmp/icon-work/AppIconGold-any.png"
# concepts: python3 concepts.py /tmp/c && node svg2png.cjs /tmp/c/*.svg
#           /opt/bpyenv/bin/python plate3d.py plate /tmp/c/plate.png
```

Adding an alternate: a style in `build.py` (`STYLES`, `PREVIEW_NAMES`), a case
in `AppIconChoice`, and its name in `ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES`
in `project.yml`. The unit test `builtAppListsEveryAlternateIcon` fails if the
last step is missed.

## Icon Composer later

The build uses a plain `.appiconset` (1024 single size, iOS 18+ dark and tinted
appearances) because nobody here has a Mac to check an Icon Composer file.
To make a layered Liquid Glass `AppIcon.icon` on a Mac: open Icon Composer,
set the background to `layers/AppIcon/background` (or a black fill), add
`plate` and `letter` as two groups (letter on top), use `letter-mono` for the
mono/tinted look, save as `GymMaxx/AppIcon.icon` and remove
`AppIcon.appiconset`. Check that XcodeGen adds the `.icon` as a resource.
