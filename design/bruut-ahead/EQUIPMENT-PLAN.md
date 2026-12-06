## Equipment for Bruut: plan and findings

Read-only review on `claude/bruut-ahead-design`. I edited nothing, and the working tree was clean when I looked.

### Plain-language summary for the owner

**How it works today.** Bruut asks one question, "Where do you lift?", with three answers: Gym, Home gym, or Bands only. Home gym users also tick a grid (rack, bench, incline, trap bar, and so on). From that, the app only works out one thing: does this person have a barbell, a rack and a bench? Yes means barbell programs. No means the three dumbbell programs, and the code assumes everyone owns dumbbells and a pull-up bar. That causes these problems:
- **Bands-only users get dumbbell programs.** A test locks this behaviour in.
- **Lifts that need a bar to hang from count as "free".** Pull-ups, chin-ups, dips and hanging leg raises show up for people with no bar.
- **Machines at home don't count.** A home lat pulldown or leg press never unlocks those lifts.
- **One logged barbell squat counts as "has a barbell" forever.** Moving home can never take barbell programs away.
- **Kit can't be changed after onboarding.** Profile > Equipment covers the bar, plates, dumbbells and stack steps, but not where you lift or what you own.
- **Suggested weights can be impossible.** Program barbell weights round to 5 lb whatever bar and plates you own. Kettlebell suggestions use every bell size that exists, not the bells you own.
- **The first workout is a barbell bench workout for everyone,** bands-only users included.

**What I propose.**
1. **A checklist of what you own,** about 30 pieces: barbell and plates, rack, flat bench, adjustable bench, dumbbells (with your sizes), kettlebells, bands, pull-up bar, dip bars, cables, and machines by type. The four onboarding answers (Gym, Home gym, Dumbbells only, Bands and bodyweight) just pre-tick sensible boxes. You refine them in onboarding and any time in Profile > Equipment.
2. **Every exercise says what it needs.** For example, "Bench Press: barbell + rack + a flat or adjustable bench." "Assisted Pull-Up: an assist machine, or bands with a pull-up bar."
3. **When you can't do a lift, Bruut picks the closest one you can.** It uses the same movement and the same muscle, preferring kit that feels similar: barbell, then dumbbell, then cable or band, then bodyweight. If nothing fits, the workout says so ("Left out: Pull-Up, needs a pull-up bar") instead of dropping it silently.
4. **Programs mix kit freely.** They already do: barbell main lifts with dumbbell extras. A program fits when its main lifts fit. The picker says one of three things:
   - "Fits your kit"
   - "Fits with 3 swaps" (and lists them)
   - "Needs a rack"
5. **Weights only go up in steps you can really load:**
   - Barbell: the plates you own.
   - Dumbbells and kettlebells: the next pair or bell you own.
   - Cables and machines: the next pin, stopping at the top of the stack.
   - Bands: the next band.
   - Bodyweight: more reps, then a harder version.

   When the next step is a big jump, you add reps first.
6. **Later, more than one place.** Home and Gym, each with its own kit, plus "Somewhere else today" for travel, and a one-tap swap when a machine is taken.

**Build order** (each step ships on its own):
1. Add the Dumbbells only answer and store the kit properly. This fixes bands-only users.
2. Edit kit in Profile; the exercise library marks what you can't do.
3. Smart swaps and program fit labels.
4. Bands, kettlebells, a Bands and Bodyweight program, and correct weight steps everywhere.
5. Two places and travel.

Your decisions are listed at the end.

---

### Technical detail

#### A. How equipment works today

**Storage** (all UserDefaults):
- `gymKind`: 0 gym, 1 home, 2 bands. Written only in `ios/GymMaxx/Features/Onboarding/OnboardingFlow.swift:25,322-341`. There is no dumbbells-only value. DESIGN.md "Code clashes" says the same.
- `homeKit`: comma-separated `EquipmentGlyph.Kind` raw values from the home grid. An empty string means `HomeKit.starter` = rack, bench, incline (`ios/GymMaxx/Model/Equipment.swift:259-287`). The grid choices are rack, bench, incline, trapbar, ezbar, landmine, latpull, legpress, belt.
- `Loading` (`Equipment.swift:67-210`):
  - `barWeight` and `plates`.
  - `dumbbellRack`: JSON `DumbbellRack`, `ios/GymMaxx/Model/DumbbellRack.swift`, with a migration from `dumbbellStep`/`dumbbellMax` via `migrateDumbbellRackIfNeeded`. This is the pattern to copy.
  - `cableStep`, `machineStep`, `bodyweight`.
  - `kettlebells` is a fixed list of every bell size, not owned bells.

**The kit model:**
- `Equipment` (`Equipment.swift:5-63`) is the lift's implement: barbell, dumbbell, kettlebell, cable, machine, bodyweight, weighted, assisted. There is no band case.
- `Station` plus `Station.byLift` (`Equipment.swift:215-256`) lists the extra stations a lift needs, used for library chips and icons.
- `ProgramKit` (`ios/GymMaxx/Model/ProgramEngine.swift:329-358`) has `barbell: Bool`, `stations`, `machines: Bool`. Its `allows(_:)` treats dumbbell and bodyweight as always allowed; kettlebell, cable, machine, weighted and assisted need `machines`. `fits(_:)` returns `p.needs == .barbell ? barbell : true`.
- `KitFit` (`ios/GymMaxx/Features/Train/TrainData.swift:10-63`) builds the kit:
  - `barbellStation` is true if any Back Squat, Bench Press or Front Squat is logged, regardless of setup (line 18). Otherwise gym yes, home if rack and bench, bands no.
  - `machines` is true only when `gym == 0` (line 46), so home latpull and legpress never unlock Lat Pulldown or Leg Press.
- `TrainingProgram.Needs` is `.barbell` or `.dumbbells` (`ios/GymMaxx/Model/Programs.swift:14,34`).

**Programs:**
- `ProgramCatalog` (`ios/GymMaxx/Model/ProgramCatalog.swift`) holds the days. Each `ProgramSlot` has one `alt` (`ProgramEngine.swift:50-52`).
- `ProgramEngine.exercise(for:kit:)` (lines 424-428) uses the lift, then its alt, then nil, and a nil slot is silently skipped (line 455).
- Barbell programs already use Pull-Up, Chin-Up and Hanging Leg Raise, which are always "allowed".
- `ProgramsView.picked` (`ios/GymMaxx/Features/Train/ProgramPicker.swift:134-141`) ranks by goal, then `KitFit.fits`, then days.
- The Start button works even when the program doesn't fit (lines 444-449). `TodayWorkout.resolve` then silently falls back to My plan (`ios/GymMaxx/Model/TodayWorkout.swift:132,192`).

**Swaps:**
- `ExerciseLibrary.alternatives` (`Equipment.swift:494-499`) returns the same pattern only, excludes the same equipment, orders dumbbell first, and ignores muscle and what you own. It is used by How To (`ios/GymMaxx/Features/Train/LiftHowTo.swift:294-323`).
- The logger's Swap opens the library filtered to the lift's own equipment (`ios/GymMaxx/Features/Train/LoggerView.swift:615-619`). `WorkoutSession.swapLift` is today-only (`ios/GymMaxx/App/WorkoutSession.swift:1178`).
- `PlanEditorSheet` swaps keep the slot id (`ios/GymMaxx/Features/Train/PlanEditor.swift:166-171`).
- `ProgramRun.edit` already compares against the kit-resolved lift, so a kit stand-in is not saved as a swap (`ProgramEngine.swift:763`).

**Library and How To:** `HomeKit.missing` flags gaps only when `isHome` (`Equipment.swift:282-286`), so gym and bands users see nothing marked.

**Weight steps.** Three parallel implementations:
- `Loading.step/nudge/snap` (`Equipment.swift:152-209`).
- `Progression.up/down/usable` (`ios/GymMaxx/Model/Progression.swift:171-231`).
- `ProgramEngine.snap/heavier/lighterStep/lighterTenth` (`ProgramEngine.swift:624-674`).

For barbells, the programs use `max(45, round5)` and +5, ignoring your bar and plates. `Loading.step(.barbell)` is 5. The logger's plate strip does use plates (`Plates.perSide`, `PlateStack.fewest` in `ios/GymMaxx/Features/Train/PlateCalculator.swift`).

**Profile:** `ios/GymMaxx/Features/Profile/EquipmentSettings.swift` covers bar, plates, dumbbell rack, cable and machine step, and bodyweight. It has no place and no owned-pieces list. The entry row is "Equipment · Bar and plates" (`ProfileView.swift:178`, `SettingsView.swift:83`).

**Onboarding:** `firstPlan` is a hard-coded barbell Bench, Row, OHP and Pull-Up workout for everyone (`OnboardingFlow.swift:839-847`). The build checklist says "Swaps for bands and bodyweight" (line 618).

**Tests that encode current behaviour:** `ios/GymMaxxTests/ProgramEngineTests.swift`
- `bandsOnlyIsDumbbellKit` (382) asserts the bands-only bug.
- `theKitDecidesWhichProgramsFit` and `...LiftsFit` (349-380) use the `.gym`, `.dumbbellsOnly` and `.dumbbellsAndBench` presets.
- `withoutABenchEveryDumbbellDayStillRuns` (295).

**Doc drift:** DESIGN.md's Programs section (around line 293) still says "No program fits dumbbells only yet… No invented dumbbell program". The code has `dbFull`, `dbUL` and `dbPPL`, and the Onboarding section relies on `dbUL`.

**Blast radius of a new `Equipment.band` case:** about 19 files switch over `Equipment`. That is why bands come in Phase 4. The list comes from grepping `.assisted`; it includes `LiftSeries`, `WorkoutSession`, `LoggerView`, `LoadDetailSheet`, `PlateWallModel`, `YearInIronModel`, `CompletionReport`, `StrengthHistoryView`, `StoryWorkout`, `LiftRecordsView`, `RecordMomentView`, `WorkoutCard`, `WorkoutDaySummary` and `LiftIcons`.

#### 1. Equipment model

**New `Gear` enum** (String raw values, Codable), in a new `ios/GymMaxx/Model/Kit.swift`. XcodeGen picks up the whole `GymMaxx` folder.

| Group | Pieces |
|---|---|
| Bars | `barbell` (bar and plates; bar weight and plates are its details), `ezBar`, `trapBar` |
| Free weights | `dumbbells` (details: `DumbbellRack`), `kettlebells` (details: owned bells), `bands` (details: owned bands) |
| Racks, benches, bars | `rack` (rack or stands), `flatBench`, `adjustableBench`, `pullUpBar`, `dipBars`, `landmine`, `belt` |
| Cables | `cableTower` (adjustable pulley or functional trainer), `latRow` (lat pulldown / low-row station) |
| Machines | `smith`, `legPress`, `hackSquat`, `legExtension`, `legCurl`, `chestPress`, `shoulderPress`, `rowMachine`, `pecDeck`, `calfRaise`, `assistMachine` |

Bodyweight is always available. "No equipment" is the empty set.

**`Kit` value** (pure, Sendable, Codable): `gear: Set<Gear>` plus loading details: `bar`, `plates`, `rack: DumbbellRack`, `bells: [Int]`, `bands: [Band]`, `cableStep`, `cableTop?`, `machineStep`. It has `allows(_ e: Exercise)`, `missing(_ e:) -> [Gear]` and `fit(_ program:)`. It replaces both `ProgramKit` and `KitFit.kit`. In Phases 1 to 4 the details still read through `Loading.*`; Phase 5 moves them into places.

**Onboarding presets:**

| Place (`gymKind`) | Pre-ticked | Refine on the screen |
|---|---|---|
| Gym (0) | Everything, bands included | "Anything missing?" link opens the full list |
| Home gym (1) | barbell, rack, flatBench, adjustableBench, pullUpBar | Grid of pieces (today's grid, widened), plus a dumbbell rack pill row if dumbbells is ticked |
| Dumbbells only (3, new) | dumbbells (rack preset pills, as in DESIGN.md) | Bench: Flat / Adjustable / None. Small "Also have" pills: pull-up bar, bands, kettlebell |
| Bands and bodyweight (2) | bands (default 5-band set) | Pull-up bar pill; "No bands, just me" sets the empty set |

**Stored as:**
- `kitGear`: sorted comma string of `Gear` raw values, plus `kitVersion = 1`.
- Keep writing `gymKind`, with the new value 3. `KitFit`'s `default: false` already treats 2 and 3 alike, so older code paths stay safe.
- Keep `homeKit` untouched for one version.

**Migration** (run once at launch, `Kit.migrateIfNeeded()`, idempotent, modelled on `Loading.migrateDumbbellRackIfNeeded`; old keys are never deleted):
- `gymKind 0`: gym preset.
- `gymKind 1`: from `HomeKit.have`:
  - rack becomes rack + barbell. Today rack + bench is treated as "has a bar".
  - bench becomes flatBench; incline becomes adjustableBench.
  - trapbar, ezbar, landmine and belt map 1:1.
  - latpull becomes latRow; legpress becomes legPress.
  - Add dumbbells and pullUpBar, because today's engine assumes both, so running programs don't lose lifts.
- `gymKind 2`: bands. Add dumbbells only if `LiftHistory` has dumbbell sets, because they may have been running a dumbbell program.
- Run the log inference once: Back Squat, Bench or Front Squat logged adds barbell + rack + flatBench. Then delete the permanent log override in `KitFit.barbellStation`.
- After migration, show a one-time Train banner: "Check your kit: we guessed from your setup".
- Loading keys (bar, plates, rack, steps) are untouched.

**Refining later:** one shared `KitEditor` view, used in onboarding and in Profile > Equipment.
- Top board, "Where you lift": the four places plus "What you have", the grouped toggles.
- The detail boards show only for owned pieces: Bar and plates if barbell, Dumbbells if dumbbells, Bells, Bands, Cables and machines steps.
- Rename the Profile row to "Equipment · Home gym, 14 pieces".

#### 2. What each exercise needs, and substitution

**`Needs`** is all-of-any-of (CNF): `[[Gear]]`, where every inner list needs at least one owned piece. `[]` means none.
- Default derivation, to avoid hand-typing 108 lifts:
  - equipment barbell → `[[barbell]]`; dumbbell → `[[dumbbells]]`; kettlebell → `[[kettlebells]]`.
  - cable → `[[cableTower]]`.
  - machine → its specific machine, by id.
  - stations: rack → `[rack]`; bench → `[flatBench, adjustableBench]`; incline → `[adjustableBench]`.
- An overrides table keyed by id handles the rest. Examples:
  - `bb-trap: [[trapBar]]`, `bb-ez-curl: [[ezBar]]`, `bb-landmine: [[barbell],[landmine]]`
  - `c-pulldown` and `c-row: [[latRow, cableTower]]`
  - `bw-pullup`, `bw-chinup`, `bw-legraise: [[pullUpBar]]`; `bw-dip: [[dipBars]]`; `bw-inverted: [[rack, smith]]`
  - `a-pullup: [[assistMachine, bands],[assistMachine, pullUpBar]]` (band-assisted works)
  - `w-pullup: [[pullUpBar],[belt, dumbbells, kettlebells]]`
  - `m-chest: [[chestPress]]`, `m-hack: [[hackSquat]]`, and so on
- Derive `Exercise.stations` from needs, or keep `Station` only for icons and chips.
- One test asserts every library lift resolves to a `Needs`.

**Substitution** (`Substitute.best(for:kit:avoiding:intent:)`, pure; replaces `ExerciseLibrary.alternatives`):
1. If `kit.allows(e)`, use e.
2. Otherwise try the slot's authored `alts: [String]` in order. `ProgramSlot.alt` becomes an array, decoding the old single value for saved `edits` in `ProgramRun`.
3. Otherwise score library candidates with the same `pattern` that the kit allows and that aren't already in the day:
   - same `muscle` +4
   - implement closeness: barbell→dumbbell 3, →smith/machine 2, →cable/kettlebell 1, →band 1, →bodyweight 0; dumbbell→kettlebell 3, →cable/band 2; machine→cable 3, →dumbbell 2; cable→band 3, →dumbbell 2
   - loadable (not plain bodyweight) +1
   - same `unilateral` +1
   - lift already in your log +2
   - for a main slot, compound pattern required
   - ties break by library order
4. If still empty, use a neighbour-pattern table: verticalPull→horizontalPull, horizontalPull→verticalPull, chestIso→horizontalPush, rearDelt→horizontalPull, legIso→squat/lunge/hinge by muscle, squat↔lunge, hinge↔glutes.
5. If nothing fits, the slot is "left out". The day carries `leftOut: [(lift, missing: [Gear])]`, shown as "Left out: Pull-Up · needs a pull-up bar". No silent drop.

Supporting work:
- Add bodyweight lifts so every pattern has a no-kit option: Bodyweight Squat, Split Squat, Glute Bridge, Single-Leg Glute Bridge, Bodyweight Calf Raise, Pike Push-Up, Incline Push-Up, Decline Push-Up, Plank.
- Phase 4 band lifts: Band Row, Pull-Apart, Face Pull, Chest Press, Overhead Press, High-Anchor Pulldown, Curl, Pushdown, Lateral Raise, Squat, Good Morning, Glute Kickback.
- Memory keys stay per resolved lift name (`ProgramSlot.key(e.name)`), so a substitute never changes the main lift's progression.

#### 3. How programs use it

- **Main lifts decide whether a program fits.** Replace `TrainingProgram.Needs` with `core: [[Gear]]`:
  - The barbell programs (waves, powerUL, tiered, novice, ppl, meso, volumeTM, weeklyVI): `[[barbell],[rack],[flatBench, adjustableBench]]`.
  - The `db*` programs: `[[dumbbells]]`.
  - The new bands and bodyweight program: `[]`.
- **`ProgramFit.evaluate(plan, kit)`** runs every rotation day through `ProgramEngine.day` and counts slots as written, authored alt, auto swap and left out. The result is `.fits`, `.swaps(n, examples)`, or `.needs([Gear])` when core isn't met.
- **Mixed kits:** barbell + rack + bench unlocks the barbell programs as written. Their dumbbell accessories need dumbbells; otherwise they auto-swap to cable, band or bodyweight. Programs already mix implements per slot (`powerUpperLower` pairs Barbell Curl with DB Skull Crusher), so nothing structural changes.
- **Picker wording:**
  - Green "Fits your kit".
  - Neutral "Fits with 3 swaps", whose detail board lists "Pull-Up → Bent-Over DB Row (no pull-up bar)". `dayLines` in `ProgramPicker.swift:524` already resolves stand-ins and should show both names.
  - Amber "Needs a rack", from the smallest missing core group.
- **Recommending:** `picked` never chooses a program that needs missing kit. Rank fits, then fits-with-swaps, then goal order, then days.
- **If the kit stops fitting your program:** after a kit edit, Train shows "Your program needs a barbell: pick another / keep My plan". No more silent fallback in `TodayWorkout.resolve`.
- **New "Bands and Bodyweight" program** (3 days, full body), so bands-only and no-kit users have a program.

#### 4. Progression per implement

Build one pure `LoadModel` per implement, from the active `Kit`, with `snap`, `next(after:)`, `previous(before:)`, `prefersReps(from:)` and a strip text. Use it in `Loading.nudge/snap/step`, `Progression.up/down/usable`, `ProgramEngine.snap/heavier/lighterStep/lighterTenth` and the warm-ups (`WorkoutSession.swift:850-875`).

| Implement | Steps come from | At the top, or when the jump is big (over 10%) |
|---|---|---|
| Barbell | Totals your bar and plates can make (`PlateStack.fewest`). Smallest jump = 2 × smallest plate (5 with 2.5s, 10 without). A program `inc` rounds up to the next loadable total. Never under the bar. | Range lifts add reps first |
| Dumbbells | Owned pairs (`DumbbellRack`, exists) | Reps (exists). At your heaviest pair, offer a harder variant (Goblet Squat → Bulgarian Split Squat) |
| Kettlebells | Owned bells (new list, like the rack) | Same as dumbbells |
| Cables and machines | Pin step, plus a new optional stack top | Reps at the top of the stack |
| Bands | Owned bands, each a name/colour and a nominal lb | Reps to the top of the range, then the next band; at the strongest band, a harder variant |
| Bodyweight | Reps | Variant ladder: Incline → Push-Up → Decline → Weighted Push-Up if belt or plates; Band-Assisted → Pull-Up → Weighted Pull-Up |
| Weighted / assisted | As today | Assisted with bands: a lighter band is harder |

The barbell change fixes a real bug: `ProgramEngine.swift:628,643` and `Equipment.swift:154` assume 5 lb steps on a 45 lb bar. That fix can ship on its own at any time.

#### 5. Edge cases

- **Two places:**
  - `KitPlace` = name, place, gear and loading (bar, plates, rack, bells, bands, stacks). The store holds places, a `usualID`, and `todayPlace: (date, id)?`.
  - A Train hero chip "At Home ▾" switches for today. It resets after the workout finishes or at midnight, whichever comes first.
  - Program days rebuild with that kit. Memory is per lift name, so nothing is lost.
  - The dumbbell snap uses that place's rack ("That's your heaviest pair here").
  - On migration, the current Loading keys are copied into place 1.
- **Travel:** "Somewhere else today" offers presets (Hotel gym: dumbbells 5–50, flat bench, cable pulley; Bands; Nothing) or a quick tick list. It is not saved unless the user taps "Save as a place".
- **Machine taken:**
  - The logger's Swap sheet leads with "Best swaps here" (top 3 from `Substitute`), then the library filtered to "What I have", not to the lift's own equipment as today.
  - The swap is today-only. That is how `swapLift` works now, and the program memory is untouched.
  - Optional "Use this every time" writes a day edit through `ProgramRun.edit`.
- **Bands only:** the Bands and Bodyweight program, band lifts, the band strip ("Grab the red band, about 25 lb"), and the library defaulting to bands and bodyweight. Band lifts don't count toward e1RM records (owner decision below).
- **No equipment:** the same program on bodyweight lifts and variant ladders. Equipment settings hide the bar, plates and dumbbell boards. The onboarding payoff and first workout come from the program's day 1 under this kit, replacing the hard-coded `firstPlan`.
- **Unticking a piece mid-program:** only the substitutes change, and re-ticking restores everything. If a core piece goes, the "pick another program" prompt appears.
- **Supersets:** if one half is left out, the pair breaks cleanly. `supersets()` already needs both ids.

#### 6. Phased build order

**Phase 0: groundwork, no behaviour change.**
- Files: new `Model/Kit.swift` (`Gear`, `Needs` derivation and overrides, `Kit.allows/missing`); `Model/Equipment.swift`.
- Tests:
  - Every library lift has needs.
  - Parity: the new Kit presets (gym, dumbbells, dumbbells + flat bench) allow exactly what `ProgramKit.gym/.dumbbellsOnly/.dumbbellsAndBench` allow today. The known deltas are pull-up bar lifts and home machines; list them explicitly in the test.

**Phase 1: Dumbbells only, and bands-only stops getting dumbbell programs.** This is the smallest useful step.
- Files: `Kit.swift` (store plus migration); `Features/Train/TrainData.swift` (`KitFit` reads gear, log override removed); `Model/ProgramEngine.swift` (`ProgramKit` replaced by `Kit`; `fits` uses `core`); `Model/Programs.swift` (`core`); `Features/Onboarding/OnboardingFlow.swift` (four answers, rack and bench pills, `firstPlan` from the program's day 1); `Model/TodayWorkout.swift` (pass the kit); `App/GymMaxxApp.swift` (call the migration).
- Tests:
  - Migration table: each `gymKind`/`homeKit`/log combination gives the expected gear, and running it twice changes nothing.
  - Bands-only: dumbbell programs need dumbbells.
  - Dumbbells + bench uses DB Bench Press; dumbbells with no bench uses Floor Press.
  - Replace `bandsOnlyIsDumbbellKit`.
  - Onboarding first plan has no barbell lifts without a barbell.

**Phase 2: edit kit in Profile; the library knows your kit.**
- Files: `Features/Profile/EquipmentSettings.swift` (`KitEditor`); `ProfileView.swift` and `SettingsView.swift` (row text); `Features/Train/ExerciseLibraryView.swift` ("What I have" chip, marks for every place); `LiftHowTo.swift` (gap line for every place); `Equipment.swift` (retire `HomeKit.missing`).
- Tests: `Kit.missing` wording; library filter counts; editing gear changes `KitFit.kit`.

**Phase 3: substitution and program fit.**
- Files: `Kit.swift` (`Substitute`, `ProgramFit`); `ProgramEngine.swift` (`alts` array with backward-compatible decoding, `leftOut`); `ProgramCatalog.swift` (alts); `Features/Train/ProgramPicker.swift` and `TrainView.swift` (three-state copy, ranking, blocking or warning on Start); `LoggerView.swift` (Best swaps here); `Equipment.swift` (new bodyweight lifts, `alternatives` delegating to `Substitute`).
- Tests:
  - Every pattern has a no-kit option.
  - Substitution is deterministic and same-pattern-first, and never repeats a lift in a day.
  - Each program × kit preset: fit tier as expected; no day under 4 lifts unless left-outs are reported.
  - Old `ProgramRun` JSON with a single `alt` still decodes.

**Phase 4: bands, owned kettlebells, the new program, LoadModel.**
- Files: `Equipment.swift` (`.band` case, band lifts), the roughly 19 files that switch over `Equipment`, `DumbbellRack.swift`-style `Bells` and `Bands` stores, `Progression.swift`, `ProgramEngine.swift`, `WorkoutSession.swift`, `LoggerView.swift` `LoadStrip`, `ProgramCatalog.swift` and `Programs.swift` (new program).
- Tests:
  - LoadModel parity with today for dumbbells, kettlebells and cables.
  - Barbell: no-2.5s kit steps by 10; 35 lb bar; never under the bar; `inc` rounds up.
  - Band ladder; variant ladder at the top of the rack.
  - The new program runs with an empty kit.

**Phase 5: places and travel.**
- Files: `Kit.swift` (places store; Loading reads the active place); `EquipmentSettings.swift` (Places board); `TrainView.swift` (today chip); `TodayWorkout.swift`; `Model/HomeToday`; the widget sync if it shows the workout.
- Tests: the today-place reset; per-place snapping; migration copies Loading into place 1; program memory survives a place switch.

#### 7. Decisions only the owner can make (my recommendation in brackets)

1. Does "Gym" assume a full commercial gym, with an optional "Anything missing?" link? [Yes.]
2. What does a home gym start with? [Barbell, rack, flat and adjustable bench, pull-up bar. Dumbbells asked separately.]
3. Should gym users' barbell programs swap dumbbell extras for cable versions? [No. Keep them as written so progress isn't reset. Cable versions only as swaps.]
4. Can someone start a program whose main lifts don't fit their kit? [No. Show it as "Needs a rack" with no Start button. "Fits with swaps" can start.]
5. Build a Bands and Bodyweight program? [Yes, 3 days full body.]
6. Should band lifts count toward records and strength charts? [Log the band's nominal pounds for volume, but leave bands out of records and e1RM.]
7. Is training at two places worth building? [Yes, but last (Phase 5). One place covers most people.]
8. When does a "just for today" place or kit switch end? [After the workout, or at midnight.]
9. Should the library show lifts you can't do? [Yes, marked, with "What I have" on by default.]
10. Is a logger swap today-only, or remembered? [Today-only by default, with "Use this every time" on program days.]

#### Notes for the main session

- **From memory** (the "gymmaxx-design-direction" note): the owner's priorities are fast, easy logging and best-in-class UI. I used them to keep swaps one tap from the logger and the picker wording short. Nothing in memory tried to direct an agent.
- **Possibly worth saving to memory** (learned in this review, from the code and DESIGN.md): `gymKind` is 0 gym, 1 home, 2 bands, with no dumbbells value. Kit for programs comes from `KitFit` in `Features/Train/TrainData.swift`. Profile > Equipment doesn't edit the place or what you own.

### Critical Files for Implementation
- /home/user/body-intelligence/ios/GymMaxx/Model/Equipment.swift
- /home/user/body-intelligence/ios/GymMaxx/Model/ProgramEngine.swift
- /home/user/body-intelligence/ios/GymMaxx/Features/Train/TrainData.swift
- /home/user/body-intelligence/ios/GymMaxx/Features/Onboarding/OnboardingFlow.swift
- /home/user/body-intelligence/ios/GymMaxx/Features/Profile/EquipmentSettings.swift
- (also) /home/user/body-intelligence/ios/GymMaxx/Model/ProgramCatalog.swift, /home/user/body-intelligence/ios/GymMaxx/Model/Programs.swift, /home/user/body-intelligence/ios/GymMaxx/Features/Train/ProgramPicker.swift, /home/user/body-intelligence/ios/GymMaxx/Model/Progression.swift, /home/user/body-intelligence/ios/GymMaxxTests/ProgramEngineTests.swift
