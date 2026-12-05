# Confirmed icon set, ready to install

Not yet in the app. To install:
1. Copy the nine `*.appiconset` folders into `ios/GymMaxx/Resources/AppIcons.xcassets/` (replacing the five there) and the nine `IconPreview*.imageset` folders into the same catalog.
2. Copy `BruutWatch-AppIcon.appiconset/` contents into `ios/BruutWatch/Assets.xcassets/AppIcon.appiconset/`.
3. `ios/project.yml`: `ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES: "AppIconBlackout AppIconInverse AppIconGold AppIconIron AppIconEmerald AppIconChalk AppIconHalftone AppIconPlatinum"`.
4. `AppIconChoice` (Model/AppIconStore.swift), in picker order, with lines and unlocks:
   - bruut: "Red on black. The house colours." always
   - blackout: "Grey on black. Says nothing, lifts anyway." always
   - inverse (new): "Black on red. Same mark, louder." 10 workouts
   - gold: "Gold is for records. You know the rule." 10 records
   - iron: "Bare metal, nothing polished." 50 workouts
   - emerald (new): "Green means done. Twelve weeks of it." 12 weeks in a row on the weekly target
   - chalk: "Black on chalk. A hundred sessions of dust." 100 workouts
   - halftone (new): "Every muscle, one dot at a time." all 18 muscle groups trained in one week (map's own crediting)
   - platinum (new): "The top rung. Not silver. Look again." top rung of any lift badge (not step awards)
5. New `IconUnlock` cases for the week run, every-muscle and top-rung rules, with their progress text.
6. Update `ios/Scripts/app-icon/README.md` (red, 75% mark width). Tests `builtAppListsEveryAlternateIcon` and `everyPreviewImageShips` catch missed names.
