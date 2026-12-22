# BRUUT design review 04: Progress, Profile, Settings, widgets, Watch

**How this was checked**
- I viewed all 29 screenshots in this slice at both sizes (standard and SE). I read the current code after 0df31e7.
- Nothing was compiled or run. Motion is judged from code. Contrast ratios are my estimates.
- There are no screenshots of the widgets or the Watch app. Those findings come from code and layout arithmetic only.
- I didn't review these closely: the Steps and Water widget faces, the Live Activity faces, and widget tinted modes.
- Paths are relative to `/home/user/Bruut/ios/GymMaxx/` unless they start with `GymMaxxWidgets/` or `BruutWatch/`, which are under `/home/user/Bruut/ios/`.
- Screenshot names (`progress.png` and so on) exist at both sizes. "SE" means the compact version.
- Effort: S is under an hour, M is half a day, L is a day or more.

## Ratings

| Screen | Grade | Why |
|---|---|---|
| progress | B- | Clean, but it leads with tonnage. "Am I getting stronger?" is below the fold on SE. |
| progressDoors | B | Tidy list; repeated icons and a clipped hairline. |
| calendar | C+ | Two white rings, a card inside a card, and a block of near-invisible future days. |
| allLifts | B+ | Fast to scan and searchable; no sense of direction per lift. |
| lift | B | Good chart, but the headline number ignores the two switches under it. |
| records | B (SE: C) | Strong gold hierarchy; on SE the record itself is cut off. |
| record | not graded | This is the logger with a record toast, which belongs to the Train review. |
| volume | B | Clear; the wording needs decoding. |
| muscles | B- | Lovely figure; an empty band above it and no key to the shades. |
| profile | A- | The best page in the slice: calm, clear groups. |
| profile-large | B | Works, but the three stats become a tall centred stack. |
| settings | B | Good rows; weak switch state. |
| units, units-large | C | Doubled and stray hairlines on a two-row page. |
| iconPicker | C | The oldest look in the slice; the icon name outweighs the page title. |
| equipment | B- | Works well; 24 white tiles shout over everything else. |
| setup | B- | Strong type; the disabled Continue key nearly disappears. |
| prfBody | C+ | Half of it repeats the page before. |
| prfData, prfExport | D+ | An unstyled system text block sits in the middle of a designed page. |
| prfEdit | B | Fine; Save is live with nothing changed. |
| prfErase | B- | Safe two-step; vague about what goes. |
| prfFeel, prfNotifications | B | Good; switch state and one misleading note. |
| prfHealth | C | Water settings in an older style, filed under Apple Health. |
| prfLessons | B- | Fourteen identical rows. |
| prfPrivacy | B | Good plain facts; wrong title. |
| prfTerms | B- | Redundant label over the title. |
| prfVoice | A- | Real sample lines make the choice obvious. |
| Widgets: Today, State, Week, Battle, Month, Heatmap, Record board | C- (code) | Good ideas; several layouts are taller than the widget. |
| Widgets: Steps, Water | not graded | Closest to the app's look; faces not reviewed closely. |
| Watch | C- (code) | An unstyled stopwatch. |

---

## A. Defects, ranked

### A1. Several Home Screen widgets don't fit their frame
- **Evidence:** no screenshot. The app's own gallery uses 338 x 158 (medium), 158 x 158 (small) and 338 x 354 (large). SE is 321 x 148. Adding up the fixed heights in code:

| Widget | Needs | Has (SE) |
|---|---|---|
| Today medium: planned / trained / record | 187 / 178 / 188 | 158 (148) |
| Today large, planned with 4 lifts | 370 | 354 (324) |
| Battle medium | 177 | 158 (148) |
| Week medium | 164 high, at least 344 wide | 158 x 338 (148 x 321) |
| Month small, 3 rows / 2 rows of dots | 183 / 164 | 158 (148) |
| Heatmap small | 175 high, 163 wide | 158 (148) |
| Plate load small | 168 | 158 (148) |
| Record board large | 378 | 354 (324) |

  The overflow is clipped evenly at top and bottom. On Today medium that is about 14 pt off each end: the wordmark hits the top edge and the Start button is cut. Text line heights are estimates, but the Today medium planned total uses fixed frames only.
- **Code:** header 48 at `Shared/WidgetStyle.swift:131`; `GymMaxxWidgets/TodayWidget.swift:161-203, 281-318`; `GymMaxxWidgets/ProgressWidgets.swift:279-300, 342-385, 512-539, 605-622, 679-707`; `GymMaxxWidgets/HeatmapWidget.swift:131-148`.
- **Change:**
  - Header 48 → 36 on every Home widget.
  - Medium: title 44 → 32, ring 60 → 48. Put the set track under the title, beside the ring. Button 40 → 36. Today medium planned then needs about 141.
  - Trained and record: put the stats under the state word, beside the mark.
  - Week: squares 30 → 26, gap 6 → 5.
  - Battle: centre number 56 → 44, padding 16 → 12.
  - Month: dots 13 → 11, gap 5, and one line "7 of 18 workouts" in place of number plus caption.
  - Heatmap small: 12 weeks at step 8.5, count at 22.
  - Plate load: drop the plate-list line; the drawing already shows it.
  - Large: rows 37 → 34 (Today) and 56 → 52 (Records), with one fewer row on SE.
  - Add these faces to the widget gallery at 158, 148 and 170 heights. Today it draws only Steps, Water and the Live Activity, which is probably why this was missed.
- **Benefit:** the most-seen surface stops looking broken. **Effort:** M-L. **Risk:** low; confirm one widget on a phone first.

### A2. The app reports two different streaks
- **Evidence:** progress.png says "11-week streak"; calendar.png and profile.png say 16.
- **Code:** Progress uses weeks that hit target (`Features/Progress/ProgressTab.swift:143`, rule in `Model/TrainingLog.swift:225-265`). History and Profile count any week with a workout (`Features/Progress/CalendarPage.swift:43`, `Features/Profile/ProfileView.swift:259-261`, `Features/Progress/TrainingCalendar.swift:49-58`). The Profile comment wrongly says it is "Progress's rule". Widgets use the target rule.
- **Change:** use `TrainingLog.summary(now:).streak` on History, Profile and the history detail page. Label it "11-week streak" everywhere.
- **Benefit:** trust in the number people care about most. **Effort:** S. **Risk:** some users see Profile's number drop. Owner should confirm the target rule is the right one.

### A3. SE cuts off the record on Records
- **Evidence:** records.png on SE: the Bench Press value reads "185…".
- **Code:** `Features/Progress/PrgKit.swift:407` gives the title priority, so the value (410-416) shrinks, then truncates. The long subtitle comes from `Features/Profile/PlateWall.swift:109`.
- **Change:** add `.fixedSize()` and `.layoutPriority(2)` to the value and `.minimumScaleFactor(0.85)` to the subtitle. In `PlateWall.swift:108`, drop the weekday so it reads "Nov 13 · Best est. max".
- **Benefit:** the gold number is always whole. **Effort:** S. **Risk:** low; check the longest value, such as "102.5 kg each × 12".

### A4. The lift page headline ignores its own switches
- **Evidence:** lift.png: choosing Top set, Volume, 1M or 3M still shows "Est. max 241, +13 lb since Aug 17". The number is the best ever, while the chart ends nearer 234.
- **Code:** `Features/Progress/LiftPage.swift:187-202, 250-258` use `series.heroMetric` and all history. The switches set `metric` and `span` (212, 243).
- **Change:** drive the headline from `metric` and `span`. Label it "Best est. max" (or "Best top set") and use "+13 lb in 3 months". Add `.contentTransition(.numericText())` with `BruutSpring.settle`.
- **Benefit:** the number and the line tell one story. **Effort:** M. **Risk:** low.

### A5. The export page contains an undesigned block
- **Evidence:** prfData.png: "Step goals and earlier health data" is 14 pt from the edge (gutter is 20, or 16 on SE), in the system font, with system red and no rows.
- **Code:** `Services/LegacyHealthControls.swift:27-51`, placed at `Features/Profile/SettingsView.swift:298`.
- **Change:** rebuild it with the page's kit and remove `.padding(14)`:
  - `PrfSection("Older health data")`
  - `PrfActionRow` "Export health archive", sub "Step goals, rest credits and sleep values, as JSON"
  - `PrfRedRow` "Erase older health files"
  - `PrfNote` "Files you save may sync outside this phone."
  - Show the section only when such data exists.
- **Benefit:** removes the least finished-looking part of the app. **Effort:** S-M. **Risk:** keep the accessibility IDs and the confirmation.

### A6. Chart motion is broken in two places
- **Evidence:** code only.
- **Bars never grow.** `Features/Progress/PrgKit.swift:529-570` captures `scale` in a `Canvas`, which SwiftUI doesn't interpolate, so bars jump from empty to full. Change: move the drawing into an inner `View, Animatable` with `animatableData = scale`, as `Features/Train/LgrKit.swift:161` does. Keep `BruutSpring.fill`; a 24 ms left-to-right stagger would suit it.
- **Lift chart tears.** On a metric or range change the medals and axis labels glide while the line snaps (`Features/Progress/PrgLiftChart.swift:26-55`, `LiftPage.swift:519-525`). Change: `.id("\(metric)-\(span)")` with `.transition(.opacity)`, so the whole chart crossfades in 0.2 s.
- **Benefit:** the intended signature motion on Progress actually plays. **Effort:** S-M. **Risk:** low; Reduce Motion stays instant.

### A7. Calendar state language is confused
- **Evidence:** calendar.png: today and the picked day both have white rings. The picked-day tile is an outlined card inside the card. Future days are a near-blank block that pushes the workout list under the nav.
- **Code:** `Features/Progress/CalendarPage.swift:206-212` (rings), `:227` (opacity 0.28, about 1.5:1), `:104, 307-316` (inner card).
- **Change:**
  - Remove the 1.5 pt today ring; the red number already marks today.
  - Future days: number only, no tile outline, opacity 0.55. Hide whole weeks after the current one.
  - Inner tile: no fill, no outline, no negative padding. Use a 1 pt hairline on top, on the card's own padding.
- **Benefit:** one ring means "selected", and the list moves up by up to a few rows early in a month. **Effort:** S-M. **Risk:** the card's height changes between months; animate it with `BruutSpring.settle`.

### A8. Units page has doubled and stray lines
- **Evidence:** units.png and units-large.png, both sizes.
- **Code:** `Features/Profile/PrfUnitsPage.swift:18` adds a second hairline; the last row (19) still draws its own; the tick inset is a fixed 20 (41).
- **Change:** delete line 18, pass `last: true` to the kg row, use `m.gutter`, and use the same bare check as Sounds (`ProfileView.swift:547-570`) in place of the disc.
- **Benefit:** a clean two-row page. **Effort:** S. **Risk:** none.

### A9. Edges and the back key shift between pages
- **Evidence:** units, prfHealth, prfPrivacy, prfTerms, iconPicker and equipment on SE: content sits at 20 while titles sit at 16.
- **Code:** fixed 20 at `Features/Profile/PrfPages.swift:27, 157`; `AppIconPicker.swift:53`; `PrfUnitsPage.swift:41`; `EquipmentSettings.swift:155, 171, 255, 279`. The back key is at 16 plus its own 2 pt inset on Progress pages (`PrgKit.swift:734`) but at the gutter on Profile pages (`PrfKit.swift:135-137`).
- **Change:** use `m.gutter` everywhere. Set `PrgPage` to `.padding(.horizontal, m.gutter - 2)` and match its top and bottom padding to `PrfPage`.
- **Benefit:** no jump when moving between tabs. **Effort:** S. **Risk:** low.

### A10. Switches barely look on
- **Evidence:** settings.png, prfFeel.png, prfNotifications.png: on is a grey track with a white knob, about 2:1.
- **Code:** `DesignSystem/BruutToggleStyle.swift:16`; `Features/Profile/PrfKit.swift:472`, which also overhangs the right gutter by about 2 pt.
- **Change:** draw the style: 51 x 31. On is a #F2F2F3 track with a #0A0A0A knob; off is #303033 with a #B3B3B8 knob. Slide with `.snappy(duration: 0.22)`. Stays neutral, as the owner decided, and matches the app's "picked is white with ink" rule.
- **Benefit:** state reads at a glance. **Effort:** M. **Risk:** a custom switch must keep VoiceOver switch behaviour, dragging and 44 pt targets.

### A11. Page names don't match, and Body repeats its parent
- **Evidence:** prfPrivacy.png and prfData.png are both titled "Your data". prfTerms.png shows "Terms" over "Terms of use".
- **Code:** `PrfPages.swift:135`; `SettingsView.swift:257-258`; `PrfPages.swift:73-74, 85-91` (Measurements and Calculators are also at `ProfileView.swift:130-135`).
- **Change:** title them "Privacy", "Export workouts" and "Height and weight", with no small label above. Remove Measurements and Calculators from the inner page.
- **Benefit:** the row you tap is the page you get. **Effort:** S. **Risk:** UI tests may look for old titles.

### A12. Muscles has an empty band and no key
- **Evidence:** muscles.png: about 50 pt of nothing between the segment and the figure. Swatches have three greys with no meaning given. The exercise line ends "Hack S…".
- **Code:** `Features/Home/MuscleMap.swift:926` always reserves 34 pt for a callout that shows only after a tap (930); `:966` joins four exercises on one line; swatches at `:1062`.
- **Change:**
  - Fill the band with a key at 11 pt grey2: "Under 5 · 5 to 9 · 10 or more", each beside its swatch. Fade it to the callout when a muscle is picked.
  - Show two exercises, then "+2 more".
- **Benefit:** the figure can be read without the paragraph at the bottom. **Effort:** S-M. **Risk:** low.

### A13. Two lines of copy are misleading
- **Rep maxes** (lift.png, `LiftPage.swift:325`): columns are headed by reps and show a weight, but the caption says "Most reps you've done at each weight". Change to "Heaviest weight for each rep count".
- **Notifications** (prfNotifications.png, `SettingsView.swift:153`): "Only between 7 AM and 9 PM" sits under Rest timer, which is exempt (`Services/Notifications.swift:193`). Change to "Reminders come between 7 AM and 9 PM. Rest alerts come any time."
- **Benefit:** no wrong expectations about late workouts. **Effort:** S. **Risk:** none.

### A14. App icon page is off the system
- **Evidence:** iconPicker.png: the icon's name is larger than the page title, the selection ring cuts through the lock badge, and progress is stated four times.
- **Code:** `Features/Profile/AppIconPicker.swift:111-162, 222-277, 281-307`.
- **Change:** name at 22 (20 on SE). One line: "57 of 100 workouts" with a bar. Remove the other three. Move the badge inside the tile by 6 pt, above the ring. Grid tiles use the plain surface with no outline; picked is the 2 pt white ring.
- **Benefit:** the reward page looks like a reward. **Effort:** M. **Risk:** low.

### A15. Dragging on the lift chart probably blocks page scroll
- **Evidence:** code only; not confirmed on a device.
- **Code:** `Features/Progress/PrgLiftChart.swift:58-62` uses `DragGesture(minimumDistance: 0)`. The muscle figures do the same (`DesignSystem/HomeLook.swift:601-606`).
- **Change:** test it. If it blocks, use `chartXSelection`-style behaviour: a tap picks, and a drag starts only after 10 pt of mostly horizontal movement.
- **Benefit:** a thumb landing on the chart can still scroll. **Effort:** S-M. **Risk:** gesture tuning needs a phone.

### A16. Small visual slips
- **Muscles row hairline stops about 8 pt short** (progressDoors.png): clipped by the zoom source at `ProgressTab.swift:343-344`. Set its corner radius to 0.
- **Widget text under the 11 pt floor set in `WidgetStyle.swift:101`:** 9 pt at `GymMaxxWidgets/HeatmapWidget.swift:325` and `Shared/WidgetFaces.swift:392`; 10 pt at `WidgetFaces.swift:537`. Raise to 11 and show fewer labels.
- **Record board, Milestone and Battle widgets open the calendar** (`ProgressWidgets.swift:420, 464, 559`). Use `BruutScreen.progress.url`.
- **Effort:** S. **Risk:** none.

---

## B. Upgrades, ranked

### B1. Lead Progress with strength
- **Evidence:** progress.png: Volume and Workouts fill the first screen with nearly flat bars. On SE no strength result is visible without scrolling.
- **Code:** order at `Features/Progress/ProgressTab.swift:83-105`. The number already exists: `ProgressMax.stronger()` at `:492-502`.
- **Change:** a first card, "Strength", with "+5%" at 30 (26 on SE) in green when up, the caption "across your main lifts, last 90 days", then the main lift rows. Then Records, Workouts, Volume. If the change is 0 or down, use white and "Holding" with no red.
- **Benefit:** answers "am I progressing?" in one second. **Effort:** M. **Risk:** `stronger()` uses a fixed 90 days; either pass the range in or keep the label as written. **Owner to confirm the order.**

### B2. Make sparklines honest
- **Evidence:** progress.png: small wobbles fill the full height and look like crashes. The end dot may not match the number beside it.
- **Code:** `Features/Progress/PrgKit.swift:583-594`; raw session points at `Features/Progress/PrgData.swift:222-230`.
- **Change:** plot the running best, with a minimum vertical span of 5% of the value. End dot is green if up in the range, white if flat.
- **Benefit:** a rising line means rising strength. **Effort:** S. **Risk:** hides a real decline; the lift page still shows every session.

### B3. Bring the older widgets into the app's look
- **Evidence:** code only. Today, State, Week, Battle and Records use slanted condensed capitals, compressed numerals, a warm gradient card and gold #FFC94D. The app uses sentence case, Unbounded and gold #E8B34A. Steps and Water widgets already use Unbounded.
- **Code:** `Shared/WidgetStyle.swift:13, 21, 63, 105`; `GymMaxxWidgets/WidgetParts.swift:202-210`. The font already ships with the extension (`ios/project.yml:89-104`).
- **Change:** numbers use `TileType.number`; titles are system semibold in sentence case; card is flat `FaceInk.surface`; gold is #E8B34A. Unbounded is much wider, so size heroes at about 32 instead of 44. Do it together with A1.
- **Benefit:** one brand on the Home Screen. **Effort:** L. **Risk:** medium; every face must be checked again for fit. **Taste: owner to confirm.**

### B4. Fewer, better-named widgets
- **Evidence:** the bundle has 18 kinds (`GymMaxxWidgets/RestLiveActivity.swift:43-69`). "Steps" appears three times and "Water" twice. "State" means nothing to a user. Today, Workout track and Next up overlap.
- **Change:** rename State to "Latest" and "Plate load" to "Next set". Keep installed kinds working. Consider dropping Workout track and Battle from the picker.
- **Benefit:** an easy choice in the iOS picker. **Effort:** S for names, M for merging. **Risk:** removing a kind breaks installed copies, so rename first. **Owner to decide.**

### B5. Animate the calendar
- **Code:** `Features/Progress/CalendarPage.swift:121-127, 193-195` change month and selection with no animation.
- **Change:** slide the grid 24 pt in the direction of travel with a fade, using `BruutSpring.page`. Move the ring with `matchedGeometryEffect` and `.snappy(duration: 0.22)`. Add a horizontal swipe to change month. Under Reduce Motion, fade only.
- **Benefit:** the page feels physical and direction is clear. **Effort:** M. **Risk:** the swipe must not fight edge-swipe back.

### B6. Give Water its own settings row
- **Evidence:** prfHealth.png: goal, unit, drink and Home tile sit under Apple Health, in an older segmented control and stepper.
- **Code:** `Features/Profile/PrfPages.swift:25-27`; `Features/Water/WaterSettings.swift:74-147`.
- **Change:** add a "Water" row to Profile with the value "100 oz". Rebuild with `PrfControlRow`, `PrfSegmented` and `PrfStepper`. Leave only "Save water to Apple Health" on the Health page. Delete "Optional personal setting".
- **Benefit:** settings are where people look. **Effort:** M. **Risk:** low; keep IDs.

### B7. Better first day on Progress
- **Evidence:** code only: `ProgressTab.swift:391-427` shows two bare zeros and "After your first workout" twice, with no action.
- **Change:** one card. Title "Your progress starts with one workout". Body "Log your first and your lifts, records and weekly volume show here." Secondary button "Go to Train". Keep the More list below.
- **Benefit:** a dead end becomes a next step. **Effort:** S. **Risk:** UI tests use the two card IDs.

### B8. Cut repetition on Progress
- **Evidence:** progress.png and progressDoors.png: "since Sep 7" appears on four cards. History, Last week and Year in Iron share one calendar icon.
- **Code:** `ProgressTab.swift:112, 338, 364, 372`.
- **Change:** say "Since Sep 7" once, 13 pt grey2, under the range switch. Remove it from cards. Give Last week and Year in Iron their own glyphs. Drop History from More, since the Workouts card opens it.
- **Benefit:** calmer cards, faster scanning. **Effort:** S. **Risk:** if History goes, make sure the Workouts card stays an obvious link.

### B9. Volume in plain words
- **Evidence:** volume.png: "−12.1k on last week by Sun"; "All 16".
- **Code:** `Features/Progress/PrgVolumePage.swift:86, 264-269`; axis "This wk" at `ProgressTab.swift:120` but "Now" on the page.
- **Change:** "12.1k lb less than last week by this point"; "All weeks"; "This week" in both places. Add a dashed average line with its value at 11 pt on the right.
- **Benefit:** bars gain a reference and copy needs no decoding. **Effort:** S-M. **Risk:** check the sentence fits on SE.

### B10. One title pattern
- **Evidence:** the line above a title is a breadcrumb on All lifts, a count on Records, and a range on Muscles. History puts facts below, and hides them on SE.
- **Code:** `AllLiftsPage.swift:118-122`; `PlateWall.swift:39`; `MuscleMap.swift:842`; `CalendarPage.swift:40-47`.
- **Change:** title first, then one facts line at 15 grey1, on both sizes. Nothing above the title.
- **Benefit:** every page opens the same way. **Effort:** S-M. **Risk:** low.

### B11. A clearer erase sheet
- **Evidence:** prfErase.png: a large gap, and "Everything on this phone".
- **Code:** `Features/Profile/SettingsView.swift:487-492`.
- **Change:** size the sheet to its content. Line: "57 workouts, your records, plan, body and water data. This can't be undone." Put a quiet "Export first" key above Erase. Keep the Apple Health and subscription notes.
- **Benefit:** informed consent for the one irreversible action. **Effort:** S. **Risk:** none.

### B12. Quieter equipment grid
- **Evidence:** equipment.png: 24 solid white tiles outweigh the bar and plates above. The rack's range is stated three times.
- **Code:** `Features/Profile/EquipmentSettings.swift:230, 242, 339-381`.
- **Change:** sizes you own use the raised fill #1B1B1D with white text; missing ones keep the dashed outline with a strike-through. Show the range once.
- **Benefit:** attention goes to what's missing, which is the thing you edit. **Effort:** S. **Risk:** departs from "picked is white". **Taste: owner to decide.**

### B13. Profile stats at large text
- **Evidence:** profile-large.png: three centred numbers take about 257 pt.
- **Code:** `Features/Profile/ProfileView.swift:377-397`.
- **Change:** at accessibility sizes, use three rows with the label on the left and the number on the right, 52 pt minimum each.
- **Benefit:** saves about 100 pt for people who need large text. **Effort:** S. **Risk:** none.

### B14. Style the Watch stopwatch or hold it back
- **Evidence:** code only: `BruutWatch/BruutWatchApp.swift:23-47` uses default fonts and two default buttons. The time is view state only, so it is lost if watchOS closes the app.
- **Change:** time in the watch numeral at 44, one white Start/Pause key 50 pt high, a quiet Reset shown only when time is above zero, and the start date saved in `AppStorage`. The debug-only logger in the same file already has the right look.
- **Benefit:** the first Watch impression matches the phone. **Effort:** S-M. **Risk:** low. **Owner to decide** whether a stopwatch should ship before real logging.

---

## The 8 changes I would make first

1. **A1:** make the widgets fit, and add them to the gallery so it stays fixed.
2. **A2:** one streak number everywhere.
3. **A3:** stop SE cutting off records.
4. **B1 with B2:** lead Progress with strength, with honest sparklines.
5. **A4 with A6:** the lift headline follows its switches, and the charts animate properly.
6. **A5 with A8:** fix the export page block and the Units lines.
7. **A7 with B5:** clean up the calendar's states, then animate it.
8. **A9 with A10:** align every page edge and make switches read as on.
