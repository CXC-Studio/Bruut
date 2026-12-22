# Design review 02: Train and the workout logger

Read at HEAD 0df31e7 (iPhone and iPhone SE screenshots, plus code). Read-only: nothing in the repo was changed. The app was not run, so every point about animation comes from code. Line numbers are at 0df31e7.

- Screenshots: `screens/` = `/tmp/claude-0/s/346013115643/scratchpad/shots/screens/`, `compact/` = the same path with `compact/` (SE).
- Code: paths are under `/home/user/Bruut/ios/GymMaxx/`.
- "OWNER" marks a change that reverses a decision recorded in code comments, or a matter of taste. Ask before building it.
- Effort: S = under half a day, M = about a day, L = more.

## Verdict

The visual language is strong: one numeral face, disciplined colour, a good receipt. The weak points:

1. The logging loop makes the thumb travel, and one key invites a wrong assumption.
2. The logger's list moves by itself.
3. SE and large text break several screens, Share worst of all.
4. The empty workout still has the old look.

## Ratings

| Screen | Rating | Why |
|---|---|---|
| train | B+ (SE: C) | Clear hierarchy; on SE, START sits under the nav |
| train-scroll | B | Calm and readable |
| train-live | B- | Same SE collision on RESUME |
| train-done | B | Selected ring cuts the medal |
| train-dumbbells | B | Same card, same SE collision |
| plans | B | Third line truncates on SE |
| programs | B | Clear rows, plain |
| program | B- | Facts printed twice, docked key dimmed by the fade |
| programWaves | B- (SE: C) | Docked keys and nav take over a third of the SE screen |
| preview | B | Minutes shown twice |
| editor | C+ | Two identical minus keys side by side |
| library | B+ | Fast to scan |
| customExercise | B- | Loose chip rows, unexplained dim chips |
| howto | B | Good content; kit line printed twice |
| lift | B+ | Best detail page in the slice |
| equipment | C+ | Wall of white tiles |
| logger | B+ | Fast, even grid; the current set barely stands out |
| loggerMid | B- | Lift name scrolled away while resting |
| loggerGreen | C+ | Name gone, gold line sliced, finished work is loudest |
| loggerEmpty | D | Old design, crowded, FINISH is the loudest thing |
| loggerPad, pad-kg, pad-rest | B | Good pad; it can't log |
| pad-reps | B- | "Next" on the last field looks like it logs |
| pad-large | C | Clipped label on SE |
| loggerPlates, Odd, EZ, plates-kg | B | Good bar picture; plate chips read as "load this" |
| plates-large | B- | Text fills its capsules |
| loggerDumbbells, dumbbells-kg | B+ | Clear |
| logger-large | B- | Chips don't grow with text |
| table-kg | B | Holds up in kg |
| table-superset, table-bodyweight | B- | Tick column moves between lifts |
| rest-go | B- | Go opens the pad instead of helping you log |
| done, doneNormal, doneShort | A- | Best screens in the slice |
| done-first | B+ | Warm, slightly sparse |
| done-large | D | Volume truncates to "4,5..." |
| record | B | Strong award; the record is repeated around it |
| share | C (SE: D) | On SE, Save and Share are cut off |
| share-large (SE) | D | No header, no buttons |
| muscles | B | About 50 pt of dead space above the figures |
| volume | B | Clear |
| workoutEdit | C+ | Headers don't line up with their boxes |
| workout-edit-large | D | "Started" breaks as "Starte / d" |

---

# A. Defects

### A1. Share: Save and Share can't be reached on SE
- **See:** `compact/share.png`, `compact/share-large.png`
- **Code:** `Features/Train/ShareCardView.swift:139-160` (`storyPane`, fixed width 276), `:216` (`weightsToggle`), `:239` (`actions`)
- **Problem:** the fixed 276 x 490 card pushes the header under the status bar and the buttons off the bottom. At large text both are gone completely. Audit item 8 predicted an overlap from source; the screenshots show it is worse.
- **Change:** size the card from its pane: `width = min(276, (paneHeight - 16) * 9 / 16)`. Give the header, formats and actions `.layoutPriority(1)` and `.fixedSize(vertical: true)`. When height is under 700 or text is at an accessibility size, drop the toggle's second line. At accessibility sizes wrap the controls below the card in a scroll view, with `actions` pinned.
- **Benefit:** sharing works on every phone. **Effort:** S-M. **Risk:** low. The exported image is rendered separately; check that `seated` still animates.

### A2. The logger scrolls the current lift's name away
- **See:** `screens/loggerMid.png`, `screens/loggerGreen.png`, `compact/loggerPad.png`, `compact/loggerPlates.png`
- **Code:** `Features/Train/LoggerScroll.swift`, the `farther` fallback; `Features/Train/LoggerView.swift:663` (`names`), `:1674-1681`
- **Problem:** to avoid a half-cut row at the bottom, the fallback accepts any later offset, even one that removes the lift's name. The record line has no `loggerFrame`, so the rule can't see it and slices it under the header.
- **Change:** when an ideal start exists, limit the search to `ideal + 24` and return `ideal` if nothing is clean. A half row at the bottom is a fine "more below" cue. Add `.loggerFrame("record-\(lift.id)")`. With the pad up on SE the name can't always fit, so cross-fade the top bar title from the workout's name to the lift's name when `name-<id>` is off screen.
- **Benefit:** you always know which lift you are on. **Effort:** S-M. **Risk:** low. Add tests beside `LoggerFlowTests.swift:67-82`.

### A3. The list jumps back while you rest (from code)
- **Code:** `Features/Train/LoggerView.swift:289` (`onChange(of: panelHeight)`), `:631-635` (viewport change), `:994-1035` (`dock`)
- **Problem:** the "Up on last time" note (3 s) and record banner (5 s) take layout space. When they come and go, the viewport changes and the list settles again. If you scrolled to look at the next lift, it pulls you back.
- **Change:** draw both as an overlay on the rest bar's top edge, with `.transition(.move(edge: .bottom).combined(with: .opacity))` on `BruutSpring.settle`. Settle only when the active set, lift, focus target or pad changes, never on a bare height change. Skip a settle if the user dragged since the last log.
- **Benefit:** the screen holds still; the biggest gain in feel. **Effort:** M. **Risk:** medium. Confirm on a device that the pad still reveals its row.

### A4. The record line reads as wrong, and pushes the table down
- **See:** `screens/loggerMid.png`, `screens/rest-go.png`: "New record · 230 × 6 was 245 × 1"
- **Code:** `Features/Train/LoggerView.swift:1675-1678`, `:1732`; `App/WorkoutSession.swift:2023` (`bestBefore`). The banner already has the right words: `Features/Train/RecordMomentView.swift:148`, `:198`.
- **Problem:** the set beat the estimated max, not the 245 single, so the line looks false. It is also inserted above the chips with no animation, moving every row about 24 pt just after a tap.
- **Change:** say what was beaten, using `RecordWording.describe(...).was`: "New record · 230 × 6 · est. max 276, was 270". Move it out of the header to directly under the record's own row, like the set note, and insert it with `BruutSpring.settle`. The row's medal and the banner stay.
- **Benefit:** records are believable and rows stay under the thumb. **Effort:** S. **Risk:** low.

### A5. Done at large text cuts off the result
- **See:** `compact/done-large.png`: "4,5...", "Sh...", three numbers at three sizes
- **Code:** `Features/Train/DoneView.swift:312-343` (each number shrinks alone), `:553-560` (Share fixed at 128)
- **Change:** at accessibility sizes stack the three stats as rows (unit left, number right). Below that, wrap the row in `ViewThatFits`, so all three change together. Stack the buttons, Done above Share, both full width.
- **Benefit:** the payoff screen is readable. **Effort:** S. **Risk:** low.

### A6. START sits under the nav on SE
- **See:** `compact/train.png`, `compact/train-live.png`, `compact/train-dumbbells.png`
- **Code:** `Features/Home/HomeCardViews.swift:547-612` (`HomeLiftRow`, about 51 pt a row; shared with Home), `Features/Train/TrnTab.swift:568-607` (`heroHead`)
- **Problem:** the red button touches the nav pill and its lower part is dimmed by the fade.
- **Change:** on small phones, put sets on the name line ("Deadlift  1 × 5", in 13 medium grey1), use 4 pt vertical padding instead of 7, and keep the 44 pt minimum. That saves about 35 pt over five rows. Also cut `heroHead`'s bottom padding from 10 to 6. Aim for START to end at least 12 pt above the nav.
- **Benefit:** the main action is clear on the smallest phone. **Effort:** S-M. **Risk:** low, but recheck Home on SE.

### A7. The nav fade dirties docked keys
- **See:** `program.png`, `preview.png`, `customExercise.png`, both sizes: the red pill's foot turns brown
- **Code:** `DesignSystem/Shell.swift:64-79` (`reach` 28), drawn at `App/GymMaxxApp.swift:497`; the key's foot is about 12 pt above the nav, `Features/Train/TrnKit.swift:100`
- **Change:** pages with a docked foot already have a solid page background, so set a preference that drops the fade's reach to 0 there. Add a 24 pt page-colour gradient above the foot so rows don't end in a hard cut.
- **Benefit:** clean brand red on the most important buttons. **Effort:** S. **Risk:** low.

### A8. The empty workout is off-system
- **See:** `screens/loggerEmpty.png`, `compact/loggerEmpty.png`
- **Code:** `Features/Train/LoggerView.swift:827-950` (`emptyPrompt`, `emptyPill`, `startFrom`, `startRow`)
- **Problem:** two outlined cards touch, the Dumbbell pill runs out of its card, the heading is a cryptic "Just the bar", four controls compete to add a lift, and a red FINISH is the loudest thing on a workout with nothing in it.
- **Change:** a plain page:
  - Title "Add your first lift" (`BruutFont.wide(24)`), then "The workout takes its name from what you train." in 15 medium grey1.
  - One full-width 56 pt white key, "Add a lift". The library already filters by kit, so the pills go.
  - `TrnSection` "Or start from", then `TrnRow`s, the whole row tappable. Drop a recent workout whose name matches a plan already listed.
  - Hide FINISH until something is logged; put "Discard" in its place as a quiet key.
- **Benefit:** one obvious first step. **Effort:** M. **Risk:** low. UI tests use `emptySearch`, `useToday` and similar ids, so keep or update them.

### A9. Pad labels clip at large text
- **See:** `compact/pad-large.png` ("Reps" cut by Next's edge), nearly clipped in `screens/pad-large.png`
- **Code:** `Components/SetPad.swift:73` (cap at xxxLarge), `:99` (fixed field height), `:206-219` (`nextKey`)
- **Change:** cap the field labels and Next's detail at `.xLarge`, keep the numbers scaling, and use `minHeight: fieldHeight` with 6 pt top padding.
- **Benefit:** nothing is clipped where people type most. **Effort:** S. **Risk:** low.

### A10. Editing a past workout: misaligned headers, broken word
- **See:** `workoutEdit.png`, `compact/workout-edit-large.png`
- **Code:** `Features/Progress/WorkoutEditPage.swift:136` (DatePicker), `:184-195` (headers are leading, each box is capped at 76 in its column), `:371-401`
- **Change:** centre headers and values over their boxes, as the logger's table does. Use `BruutFont.wide(17)` for the values and `LgrTick` for done. At accessibility sizes put "Started" on its own line above the pickers, the way Time already does at `:141`.
- **Benefit:** editing a set looks like logging one. **Effort:** S for alignment, M for the shared pieces. **Risk:** low.

### A11. Chips don't grow with their text
- **See:** `logger-large.png`, `plates-large.png`, `share-large.png`
- **Code:** `Features/Train/LgrRest.swift:348` (`.frame(height: 30)`), plus the bar chips in `LoadDock.swift` and the formats in `ShareCardView.swift`
- **Change:** `.padding(.vertical, 6).frame(minHeight: 30)`; the same for the 34 pt chips.
- **Benefit:** words get breathing room at large sizes. **Effort:** S. **Risk:** low.

### A12. Plan editor: two identical minus keys
- **See:** `screens/editor.png`, `compact/editor.png`
- **Code:** `Features/Train/PlanEditor.swift:496-503`, `Features/Train/TrnKit.swift:773` (`TrnRemoveKey`)
- **Problem:** "one set fewer" and "delete this lift" are the same mark, side by side. The remove key also squeezes names: "Single-Arm DB R..." on SE.
- **Change:** replace the remove key with a "..." menu in the same 44 pt: Swap, Superset with the next lift, Remove. Those actions exist today, but Swap and Superset only show on a swipe or a long press (`:160`, `:514`). Reordering is `.onMove` (`:168`) with nothing on screen to suggest it, so add "Hold a lift to move it" in 13 medium grey2 under the list.
- **Benefit:** no accidental deletes, and hidden features become findable. **Effort:** S. **Risk:** low. Check UI tests that use the remove key.

### A13. The selected ring is drawn over the record medal
- **See:** `train-done.png`, both sizes. `done.png` draws it correctly.
- **Code:** `Features/Train/TrnTab.swift:397-407` puts the ring over a tile that already carries its medal; `DesignSystem/BruutKit.swift:648-656` has the right order.
- **Change:** pass `record: false` to the tile and pin the medal after the ring overlay.
- **Benefit:** the record looks whole on the day you set it. **Effort:** S. **Risk:** low. Keep the ring's `matchedGeometryEffect`.

### A14. Header actions overhang the margin, and section heads crowd their cards
- **See:** `editor.png`, `workoutEdit.png`, `howto.png`, `program.png`
- **Code:** `Features/Train/TrnKit.swift:171`, `:180` (`gutter - 6`), `:290-332` (`TrnSection`, no space below), `:465`; `Features/Train/ProgramPicker.swift` (`theWeek` uses 6/6 padding, `workload` the default)
- **Change:** `.frame(minWidth: 44, minHeight: 44, alignment: .trailing)` with `.padding(.trailing, k.gutter)`. Add `bottom: CGFloat = 0` to `TrnSection` and pass 10 where a card follows. Give sibling cards the same inner padding.
- **Benefit:** one clean right edge and steady rhythm. **Effort:** S. **Risk:** low.

### A15. The tick column moves from lift to lift (OWNER: the even grid)
- **See:** `table-bodyweight.png` against `logger.png`: tick centre at about 324 pt, then 345 pt
- **Code:** `Features/Train/LoggerView.swift:2095-2145` (`SetGrid`)
- **Problem:** the tick shares the flexible space, so the most-tapped control changes place between bodyweight and weighted lifts.
- **Change:** a fixed 56 pt trailing column for the tick; weight and reps still share the rest evenly.
- **Benefit:** the thumb learns one spot. **Effort:** S-M. **Risk:** medium: `SetGrid.centres` and `SetTableUITests` need updating.

---

# B. Upgrades

### B1. Let the pad log the set (OWNER: reverses "Next never logs")
- **See:** `pad-reps.png`, `loggerPad.png`
- **Code:** `Features/Train/LoggerView.swift:1160-1195` (pad's next, `nextSpot`), `Components/SetPad.swift:206`
- **Problem:** after the reps, the big white key says "Next / Set 2" and moves on without logging. Many people will believe the set was saved. To log it they must reach the 36 pt tick higher up.
- **Change:** on a set's last field the key reads "Log" with "Set 1" under it. It logs, closes the pad and starts rest. On the weight field it stays "Next / Reps". To skip ahead, tap another row. Undo stays the green tick.
- **Benefit:** one tap and one long reach fewer on every edited set, and no silent missed sets. **Effort:** M. **Risk:** medium: UI tests rely on `key-next`; superset hand-off needs care.

### B2. One key at the foot for the whole loop (OWNER: build 29 removed the Next bar)
- **See:** `logger.png` (empty foot), `rest-go.png`
- **Code:** `Features/Train/LoggerView.swift:1052-1072` (`restDock`, `goToSet`), `Features/Train/LgrRest.swift:117`
- **Problem:** when nothing is resting the thumb zone is empty. When rest ends, "Go" opens the pad over the set, though most sets need no edit.
- **Change:** a 56 pt white key where Go sits: "Log set 3 · 230 × 6". Tap to log and rest starts in the same spot. When rest ends it becomes the Log key for the next set, in place of Go. To edit, tap a number. The row's tick still works.
- **Benefit:** a normal set is one thumb tap with no reach. **Effort:** M. **Risk:** medium. If the owner wants only one of B1 and B2, choose B2 for speed or B1 to prevent mistakes.

### B3. The rest bar says what's next
- **See:** `loggerMid.png`, `rest-go.png`
- **Code:** `Features/Train/LgrRest.swift:54-95`; `session.upNext` already holds the lift, set and numbers
- **Change:** under the countdown, "Next: 230 × 6" in 13 semibold grey1, or the lift's name when it changes ("Next: Incline DB Press · 80 × 10"). Move the keys to a second line on SE if it doesn't fit. Make Skip key grey like -15 and +15: it is now the brightest key on screen, and a slip ends your rest.
- **Benefit:** rest is when plates get changed, so the number belongs there. **Effort:** S. **Risk:** low.

### B4. Quieter logged rows (OWNER: "set tick B", solid emerald)
- **See:** `loggerGreen.png`, `loggerMid.png`
- **Code:** `Features/Train/LoggerView.swift:2070-2090` (`LoggedBand`), `:2320-2335` (badge), `:2489` (`cell`)
- **Problem:** a full-width solid green block makes finished sets the loudest thing on screen, and the gold medal sinks into it.
- **Change:** keep the left-to-right sweep in solid green, then after 0.25 s settle to `BruutColor.upChip` (green 13%) on `BruutSpring.fade`. Rest state: `text` numbers, `grey1` previous, a solid green tick box. The satisfying moment stays; the wall of green goes.
- **Benefit:** the eye lands on the next set. **Effort:** S. **Risk:** low.

### B5. Make the current set the biggest thing (OWNER, with the even grid)
- **See:** `logger.png`
- **Code:** `Features/Train/LoggerView.swift:2489-2525`; `LgrLook` row 48, box 36, number 17
- **Problem:** today's weight, the one number that matters under a bar, is 17 pt, the same as every other row.
- **Change:** active row 60 pt, boxes 48, numbers 24, tick 44. Other rows stay as they are. Columns don't move. Animate the change with `BruutSpring.settle`. For four digits or one-side lifts use 20.
- **Benefit:** readable at arm's length. **Effort:** M. **Risk:** medium: check SE height, kg decimals and one-side lifts.

### B6. No check in the box until it's done (taste)
- **See:** `logger.png`
- **Code:** `Features/Train/LgrKit.swift:49-53`
- **Problem:** open sets already show a check, white on the next set, so done and not done differ only by colour.
- **Change:** leave the box empty when open; keep the bright outline on the next set and the existing draw-on check when logged.
- **Benefit:** done is clear without colour, and the check draw means more. **Effort:** S. **Risk:** low.

### B7. Make the rest countdown glide
- **Code:** `Features/Train/LgrRest.swift:188` (0.25 s move, then 0.75 s still), `:403-407` (the pill's ring has no animation)
- **Change:** use `.linear(duration: 1)` on both, so the line and ring drain continuously between ticks. Keep plain steps under Reduce Motion. After +15 or -15, move with `BruutSpring.fill` instead.
- **Benefit:** the animation people watch most stops ticking. **Effort:** S. **Risk:** low; check battery and hitches on a device.

### B8. Take the white ring off the rest chip (taste)
- **See:** every logger screen
- **Code:** `Features/Train/LoggerView.swift:1762` (`ringed: true`), `LgrRest.swift:349`
- **Problem:** the same white outline means "you're typing here" on number boxes, so the chip looks selected on every lift.
- **Change:** drop the ring; add a 9 pt grey2 chevron if it needs to look tappable.
- **Benefit:** white outline means one thing. **Effort:** S. **Risk:** none.

### B9. Say each fact once
- **See:** `program.png`, `preview.png`, `howto.png`, `editor.png`
- **Code:** `Features/Train/ProgramPicker.swift:545-554`; `Features/Train/TrainView.swift:338-346` (`mathsLine`); `Features/Train/LiftHowToPage.swift:34` and `:38`; `Features/Train/PlanEditor.swift:141-144`
- **Change:**
  - Program: drop minutes from the title note and days from its label; keep "4 days a week · about 65 min · fits your kit".
  - Preview: only the "done by" time, since the minutes are in the header.
  - How-to: remove the kit line from "Setup".
  - Editor: make the title itself the name field with a small pencil, and remove the box under it (saves about 60 pt).
- **Benefit:** shorter pages, lifts higher up. **Effort:** S. **Risk:** low.

### B10. One wording for body weight
- **See:** `train.png` "BW", `preview.png` "body weight", `customExercise.png` "Bodyweight"
- **Code:** `Model/Equipment.swift:11` and its `label`, shown by `Features/Train/CustomExerciseSheet.swift:57` (change the label only, never the saved raw value); `Features/Profile/EquipmentSettings.swift:80`, `Features/Train/TrnRoutine.swift:13`
- **Change:** "Body weight" wherever it is words; "BW" only in a number's place.
- **Benefit:** consistency. **Effort:** S. **Risk:** none.

### B11. Equipment: calm the owned dumbbells
- **See:** `screens/equipment.png`
- **Code:** `Features/Profile/EquipmentSettings.swift:340-362` (`sizeChip`)
- **Problem:** white means "the chosen one" elsewhere. Here about 30 tiles are white, making this the brightest screen in the app.
- **Change:** owned = `BruutColor.key` fill with `text`; missing stays dashed, with `grey2` text. Match `LoadDisc`'s owned state in the plate panel.
- **Benefit:** the missing ones stand out, which is what you check. **Effort:** S. **Risk:** low.

### B12. How-to: light the helper muscles
- **See:** `screens/howto.png`: only the chest is lit, though the text names helpers
- **Code:** `Features/Train/LiftHowToPage.swift:98`
- **Change:** pass the helpers as a second level at 45%, with a small key: "Main" and "Helps".
- **Benefit:** the figure matches the words beside it. **Effort:** S-M: `HalftoneBody` takes one flat `lit` set today (`DesignSystem/HomeLook.swift:305`). **Risk:** low.

### B13. Custom exercise: tighter chips, explained dimming
- **See:** `screens/customExercise.png`
- **Code:** `Features/Train/TrnKit.swift:616-619` (32 pt chip in a 44 pt frame), `Features/Train/CustomExerciseSheet.swift:146-160`
- **Change:** row pitch about 40 pt (a small overlap of tap areas). Under "Also works" add "Dim ones are already in Works most. Tap to move one."
- **Benefit:** the form fits with less scrolling and the dim chips make sense. **Effort:** S. **Risk:** low.

### B14. Plate panel: separate "own" from "load"
- **See:** `loggerPlates.png`, `loggerPlatesOdd.png`
- **Code:** `Features/Train/LoadDock.swift:117-145` (a tap edits the plates saved in Settings)
- **Problem:** a row of plate discs under a drawn bar looks like "tap to add this plate". A tap changes your gym's equipment instead.
- **Change:** hide the row behind a quiet "Plates you have" chip that opens it, as an edit mode.
- **Benefit:** no accidental equipment changes; a shorter panel on SE. **Effort:** S. **Risk:** low.

### B15. Hero plate art (taste)
- **See:** `train.png`, both sizes
- **Code:** `Features/Train/TrnTab.swift:739-757` (`TodayHeroBar`)
- **Problem:** a near-black plate on a near-black card, with a sliver of bar poking out at the top edge.
- **Change:** re-render with a brighter rim light, or use the blue plate from the Done and Share screens. Shift the crop so the sliver goes.
- **Benefit:** the first thing you see on Train matches the quality of Done. **Effort:** S plus a render. **Risk:** low.

---

## Checked and left alone

- **Story card's empty top and bottom:** deliberate. Instagram covers those bands (`StoryCards.swift:20-37`).
- **Dumbbell glyphs in Done's week row:** the staged data has no workout names (`DoneView.swift:865`), so they are not evidence of a bug. Real names other than push, pull or legs do still fall back to that glyph (`BruutKit.swift:236`), and missed days always use it.
- **Done's entrance, the check draw, the box "breathing" at rest's end, the weight roll-up:** well built in code, with Reduce Motion handled. No change proposed.

## Not verified

- Nothing was run. A3 and B7 especially need a look on a device.
- Pixel positions are measured from the screenshots.
- Any change under `ios/` needs the CI pins regenerated, so batch them.

---

# The 8 changes I would make first

1. **Share on SE (A1).** Save and Share are off the screen.
2. **Stop the logger moving by itself (A2, A3).** Keep the lift's name, draw banners over the rest bar.
3. **Correct the record line and move it under its row (A4).**
4. **Let the pad log the set (B1).** Owner's yes needed. Biggest gain in trust.
5. **One Log key at the foot, and "Next: 230 × 6" in the rest bar (B2, B3).** Owner's yes needed for B2; B3 can go in now.
6. **Clean primary buttons (A6, A7).** START clear of the nav on SE, no fade over docked keys.
7. **Large text on Done, the pad and workout edit (A5, A9, A10, A11).**
8. **Put the eye on the current set (B4, B5, B6).** Tinted logged rows, a bigger current set, empty boxes. Owner's yes needed; mock up side by side first.

Next after those: the empty workout (A8) and the editor's double minus (A12).
