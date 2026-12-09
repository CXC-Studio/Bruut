# Bruut AHEAD: independent audit

Audited 8 Dec 2026, branch `claude/bruut-ahead-progress-finish`, app code as of 0bef4cb (HEAD aa535e0 is a screenshots commit, no code change).

**Screenshot set.** One full Screens run on HEAD: run [48045722219](https://github.com/SkyHuddle/body-intelligence/actions/runs/48045722219), committed as 3bef96e, folder `ios/Review/aa535e0/` (220 JPEGs, regular iPhone 18 Pro and iPhone SE 3rd gen). The Train JPEGs are pixel-identical to `0bef4cb/` except for Done.

**Missing or wrongly staged shots in this run.**
- `s04-done.jpg` (regular) and `s110-iPhone-SE-3rd-generation-done.jpg` both show the launch screen. The walk's log has `stuck … done (try 1)` and `(try 2)` for both phones, and nothing after them. Fallbacks used: `0bef4cb/s04-done.jpg` for the regular phone and `d902312/s110-iPhone-SE-3rd-generation-done.jpg`, the last SE Done that drew.
- `s57b-ob-name-keyboard.jpg` shows iOS's first-run keyboard tip ("Speed up your typing…") instead of the keyboard. The SE version (`s171…`) is fine.
- Other staging problems inside the shots are listed under finding 13.

**Fix round (8 Dec 2026).** Each finding below carries a **Status** line. Final code commit c8102fe: build and unit tests (902 tests), the Done UI test on the regular iPhone and the SE, the Watch build and the Release archive all green; full Screens run on c8102fe, folder `ios/Review/c8102fe/`. Still open and waiting on the owner: 2, 3, 4, 17 and 23; 8 is approved and is a separate job.

Severity scale: **Bug** (wrong behaviour, a crash or hang, or an accessibility failure), **Wrong information** (a number or sentence that is false or contradicts another), **Layout**, **Mismatch with mockup** (and not a documented departure), **Polish**.

---

## Findings, most serious first

### 1. Bug: the Done stop hangs before its first frame, now on both phone sizes
- **Status:** **Fixed** (a9af536; diagnostics fe4488a). Cause found from the walk's own evidence (run 48063407869): the app's notes stopped at `staged sets` and a `sample` of the stuck SE launch shows the main thread inside `WorkoutSession.finish()` → `RestAlerts.endActivity()` → `disarmBackgroundAlert()` → `UNUserNotificationCenter.removePendingNotificationRequests`, waiting forever on a synchronous XPC reply from the Simulator's notification daemon. It was not Done's layout (its summary took 0–43 ms). Every notification remove (and the rest alert's add) now runs on a serial background queue (`NotificationQueue`), Done's numbers are built once in `finish()` (`DoneSummary`, with the badge list), and the walk's sampler works (`stack_of`, reports under `stacks/` in the run's artifact). Real users run the same `finish()` path: a slow notification daemon would have frozen Finish; not observed on a device, and the real logger → cover → Done UI test passed on both iPhones (Done 1.1–1.3 s after Finish and save, every run since). Regression checks: `DoneFlowTests` (UI, every push, regular iPhone and SE) and `DoneFlowModelTests` (unit). Shots: `c8102fe/s04-done.jpg`, `c8102fe/s110-iPhone-SE-3rd-generation-done.jpg`.
- **Screen:** Workout done. **Shots:** `aa535e0/s04-done.jpg`, `aa535e0/s110-iPhone-SE-3rd-generation-done.jpg` (both the launch screen), compared with `0bef4cb/s04-done.jpg` (drawn). **Mockup:** `train-page-done.png`.
- **What's wrong:** The app logs `root done` 5–7 s after launch, so `RootView.onAppear` ran, but `ready done` never follows in the next 40 s, on two launches per phone. The window never commits a frame. The SE has failed on 2dc5c74, 457ee8f, 289e316, 0bef4cb and aa535e0, and drew only on d902312. In this run the **regular phone failed as well**, so this is not a narrow-screen problem, and the builder's theory is wrong.
- **What I checked and cleared:** `DoneView` has no GeometryReader, ViewThatFits, preference feedback, `onGeometryChange` or `while` loop. None of the files changed between d902312 (SE drew) and 2dc5c74 (first SE hang) is in Done's view tree. The only changes were LoggerView's switcher, TrainDayCard and the program page.
- **Cause:** not found by reading. The stall is somewhere between the synchronous staging and Done's first `onAppear`. The staging (`GymMaxxApp.swift:394-408`) calls `session.start()`, `log` three times and `finish()` inside the root's `onAppear`. Two things in the code make that first pass much heavier than it needs to be:
  - Until `onAppear` stores `kept`, `DoneView.current` (`DoneView.swift:62-94`) rebuilds the whole summary on every read. Each rebuild runs `CompletionReport.make`, `StoryWorkout.finished`, `LiftBadge.all` (which is `LiftBadgeRules.fromPhone()` over the whole history) and `lastVolume`. The first body reads it 2 + N times: once at `:100`, then `current.glyphs` and once per key for `current.shares` at `:881-882`.
  - Once the entrance ends, `.badgeMoments(LiftBadge.all…)` (`:163`) recomputes every badge on every body pass, and `week` reruns `TrainingLog.summary()` on every pass.
- **Diagnostics are broken:** the walk's sampler (`Scripts/screens.sh:76-81`, `sample … | awk '/com.apple.main-thread/…'`) printed nothing in either run, so the hang's stack has never been seen.
- **Real users:** they reach Done through the logger and a `fullScreenCover`, not through the first-frame staging, so I can't say that users hang. I can't rule it out either: `finish()` plus Done's first layout are the same code.
- **Fix:**
  1. Build `Kept` once, in `WorkoutSession.finish()` or in Done's `init`, and pass it in.
  2. Compute the badges once.
  3. Make the sampler work (`sample $pid 3 -file out.txt`, uploaded as an artifact) or use `log collect`, so the next stuck stop shows its stack.
  4. Add one UI test that finishes a workout through the real logger and Done cover on an SE.
- **Size:** medium.

### 2. Wrong information: the waves heavy week asks for "1+" while the tile says "3+", and 1 or 2 reps lowers the max
- **Status:** Waiting on owner (decision 1).
- **Screen:** Train with Training Max Waves. **Shots:** `s99-train-waves.jpg` (row "3 sets · top set 1+", tile "Hit **235 × 3+** today: bench max goes 245 → 250"), `s04-train-rest.jpg` (on one card, the row "Bench day 235 × 1+" sits under the tile's "235 × 3+"), `s111-program.jpg` ("top 235 × 1+"). **Mockup:** `train-tab-today.png`.
- **Which is right for week 3:**
  - The program prescribes 95% × **1+** (`ProgramMath.waveWeek(2)`, `Programs.swift:160`), so the card's "top set 1+" is the true prescription.
  - The tile's "3+" is hard-coded in `TrainTileRules.wavesLine` (`TrainDays.swift:294-297`, `topReps: 3`) and describes `ProgramMath.endWave` (`Programs.swift:241-251`), which raises the max only at 3 reps or more.
- **Why it matters:** below 3 reps, `endWave` *re-estimates and lowers* the training max. With a 245 max, 2 reps at 235 gives 225 next wave and 1 rep gives 215. A lifter who does what the card asks (1+) loses weight off the max.
- **Also:** "bench max" is the training max (245), not the lifter's max.
- **Fix:** put the rule on the row and the program page ("top set 1+ · 3 moves the max up") and say "training max" in the tile line. **Size:** small.

### 3. Bug: "Bands and bodyweight" gets a dumbbell program
- **Status:** Waiting on owner (decision 3).
- **Screen:** Onboarding, Kit. **Shot:** `s67-ob-kit-bands.jpg`. With "No weights, or nearly none" picked, the strip shows "First workout · 42 min · 5 lifts · **DB Floor Press**". **Mockup:** `onboarding-r1-5-kit.png`.
- **Cause:** `KitFit.fits` returns true for every dumbbell program (`TrainData.swift:49-51`, "dumbbell programs fit any kit"). Kit choice 2 (`gymKind` 2, bands) only empties the stations (`:42`). There is no bodyweight or band program, so the payoff, Home and Train all plan dumbbell lifts for someone who said they have none.
- **Fix:** add a bodyweight/bands program, or make dumbbell programs require dumbbells and ask for a pair on this answer. This needs the owner (see decisions). **Size:** medium–large.

### 4. Wrong information: the waves day is "about an hour" on four screens and "20 min" on four others
- **Status:** Waiting on owner (decision 2).
- **Screens:** Onboarding Days `s60-ob-days.jpg` ("Four days, about an hour each.") and Kit `s61-ob-kit.jpg` (strip "20 min · 2 exercises"); payoff `s64-ob-payoff.jpg` (20 min); Programs `s109-programs.jpg` and Program `s111-program.jpg` ("4 days a week · 60 min"); Train `s99-train-waves.jpg` and Home `s90-home-early-week.jpg` (20 min). **Mockups:** `onboarding-r1-7-payoff.png` (60 min), `train-page-program.png`.
- **Cause:** the catalogue says `minutes: 60` (`Programs.swift:42`), and that feeds `OnboardingWords.daysLine` (`OnboardingCard.swift:131-142`) and the program pages. The day itself is only two lifts (`TodayWorkout.swift:146-151`): 3 main sets with 180 s rest, then 5 × 10 with 90 s.
- **Is "20 min" believable?** `WorkoutEstimate.minutes` (`Voice.swift:204-216`) gives 3 × (40 + 180) + 5 × (40 + 90) − 90 = 1,220 s, about 20 min. The sum is correct for the work and rest it counts. It leaves out warm-ups, though, and a 95% top set needs four or five of them, so as a real session length it is low. The payoff listing "Back Squat" and "Back Squat, volume" for 20 min is consistent with the code but not with the hour the Days step just promised.
- **Fix:** count warm-up sets for top-set lifts in `WorkoutEstimate`, and derive the catalogue minutes from the computed day (or give the waves day its assistance work: owner). **Size:** medium.

### 5. Layout: Done loses its side margins on the iPhone SE
- **Status:** **Fixed** (a9af536). Done's lift keys use the logger's `ViewThatFits`: 46 pt keys, else 41 pt keys 4 apart, else a scrolling row. Shot: `c8102fe/s110-iPhone-SE-3rd-generation-done.jpg`.
- **Screen:** Done, SE. **Shot:** `d902312/s110-iPhone-SE-3rd-generation-done.jpg` (the last SE Done that drew). The header text touches the left edge, and the cards, the Done button and the key pill run edge to edge with about 2 pt margins. **Mockup:** `train-page-done.png`.
- **Cause:** the lift keys at the foot are a fixed row: 6 × 46 + 6 × 6 + 44 + 16 = 372 pt (`DoneView.swift:879-902`). That is wider than the 343 pt between the gutters, so the outer VStack, padded by `.sprintScreen()` (`Sprint.swift:295-297`), becomes about 404 pt wide and is centred. The logger got a compact key row for this case in 2dc5c74 (`LoggerView.switcherKeys(compact:)`); Done did not.
- **Fix:** reuse the logger's ViewThatFits with compact keys. **Size:** small.

### 6. Layout: Train's day initials overflow on a 5- or 6-day program
- **Status:** **Fixed** (9bcc467). The initials spread when every day fits at 44 pt, and otherwise scroll sideways with the day in view kept centred. Shots: `c8102fe/s101-train-under-way.jpg` (6-day PPL), `c8102fe/s04-train.jpg`.
- **Screen:** Train under way (6-Day PPL). **Shot:** `s101-train-under-way.jpg`. The TODAY pill covers the M and W initials, and the last S is cut at the screen edge. **Mockup:** `train-tab-states.png`.
- **Cause:** `TrainInitials` (`TrainLook.swift:192-207`) is a plain HStack: 13 items at least 30 wide, a fixed-size pill, and 2 pt spacers, with no fitting and no scrolling. This happens to any lifter on a 6-day program, not only in the demo.
- **Fix:** let the row scroll, or narrow the items and drop next week's rest days when it doesn't fit. **Size:** small–medium.

### 7. Layout: the slot on the Program page and the preview has no backdrop
- **Status:** **Fixed** (9bcc467). The slot has a fade-to-black backdrop (`SlotBackdrop`) on the program page, the preview and Plans; on a 667 pt screen the program card drops its blurb and THE WEEK's rows are 26 pt, so Sunday's row is above the strip. Shots: `c8102fe/s111-program.jpg`, `c8102fe/s110-iPhone-SE-3rd-generation-program.jpg`, `c8102fe/s04-preview.jpg`.
- **Screens:** Program `s111-program.jpg`, `s110-iPhone-SE-3rd-generation-program.jpg`; Preview `s04-preview.jpg`, `s110-iPhone-SE-3rd-generation-preview.jpg`. **Mockups:** `train-page-program.png`, `train-page-preview.png`.
- **What's wrong:**
  - On the regular phone, the page scrolls behind the "On it" strip, and the white "Wave/load" segmented control and the "65% … 160 × 5" row show in the gap between the strip and the nav.
  - On the SE, the strip covers THE WEEK's SAT and SUN rows, so today's row is not on the first screen, and the grey pills sit under the nav.
  - The preview does the same: Tricep Pushdown is cut by Start, and "Add a lift" and "About 51 min" show either side of the nav.
- **Cause:** the strip is a `safeAreaInset` with no background (`ProgramPicker.swift:545-552`).
- **Fix:** give the slot band a wash-to-black fade backdrop, as the nav has, and fit the SE first screen to end at THE WEEK. **Size:** small.

### 8. Bug (accessibility): most text on the AHEAD screens ignores Dynamic Type
- **Status:** Waiting: approved by the owner on 8 Dec 2026, to be done as a separate job.
- **Screens:** Home, Train, Progress, Health and their pages.
- **Cause:** the text tokens are fixed `.system(size:)` with no `relativeTo:` (`TrainLook.swift`, `HomeLook.swift`, `HealthLook.swift`, `ProgressLook.swift`; 268 uses in 43 files). Only the Unbounded numbers scale (`Sprint.swift:137,170`, `Ahead.swift:84`) and the onboarding tiles (`OnboardKit.swift:193-194`). Labels, rows and sentences stay the same size at accessibility text sizes, while titles grow.
- **Fix:** scale the text tokens with `UIFontMetrics`, as the numbers already do, and check the fitted first screens at XL sizes. **Size:** large.

### 9. Wrong information: the monthly recap's weekly bars don't add up to its total
- **Status:** **Fixed** (9bcc467, 2ca4820). The board shows every week the month touches (`MonthRecap.weekVolumes`), partial edge weeks faint, and the labels are rounded so they add up to the hero (`MonthRecap.thousands`). The hero bars and Progress's tile keep the month's own weeks. Tests: `MonthRecapTests`. Shot: `c8102fe/s26-recap.jpg`.
- **Screen:** Recap, November. **Shot:** `s26-recap.jpg`. The hero says 294k lb; the bars read 67k + 68k + 67k + 67k = 269k. **Mockup:** `progress-page-recap.png`, which draws the partial week ("Nov 30 · 15k") as a faint bar.
- **Cause:** `MonthRecap.weeks(of:)` keeps only weeks with at least four days in the month (`MonthlyRecapView.swift:151-166`). Nov 30 (Leg Day, 25.6k) counts in the total but not in the bars.
- **Fix:** keep partial edge weeks and draw them at 18% as the spec says. **Size:** small.

### 10. Wrong information: on day one, Progress says Year in Iron "Opens in December." on December 6
- **Status:** **Fixed** (9bcc467). With nothing logged in December the tile says "8 workouts this month open it."; outside December it still says "Opens in December." Test: `ProgressTileTests.yearLineOnDayOneInDecember`. Shot: `c8102fe/s112-progress-day-one.jpg`.
- **Screen:** Progress, day one. **Shot:** `s112-progress-day-one.jpg`. **Mockup:** `progress-tab-bento.png` (quiet states).
- **Cause:** with no workouts the status is `.hidden`, and `.hidden` always prints "Opens in December." (`ProgressTiles.swift:352`), even in December.
- **Fix:** in December say "8 workouts this month open it", and otherwise "Opens in December". **Size:** small.

### 11. Mismatch: a planned rest day is red on Home and violet on Train
- **Status:** **Fixed** (14c9f9f, owner's decision 8). Home's wash is violet on any rest day, planned or asked for by readiness (`today == .rest`), as Train and Progress; the splash's plane takes the same colour (`SplashHome.rest`). Shots: `c8102fe/s88-home-rest-planned.jpg`, `c8102fe/s98-iPhone-SE-3rd-generation-home-rest-planned.jpg`, `c8102fe/s154-splash-rest-105.jpg`.
- **Screens:** Home `s88-home-rest-planned.jpg`, `s89-home-week-done-rest.jpg`, `s98-iPhone-SE-3rd-generation-home-rest-planned.jpg`, all red with "Rest". **Spec:** DESIGN.md "Rest days: same wash in violet".
- **Cause:** Home turns violet only when readiness asked for rest (`HomeView.swift:122`, `restRecommended`). Train and Progress turn violet for any rest day (`TrainTab.swift:51`, `ProgressTab.swift:90`), so the same day shows two colours across the tabs.
- **Fix:** take `rest` from the card's rest state on Home. **Size:** small.

### 12. Layout: the Train day card leaves empty bands
- **Status:** **Fixed** (9bcc467, 2ca4820). A day of three lifts or fewer grows its rows to 84 pt and shows each set ("185 × 5 · 210 × 3 · 235 × 1+") when the weights climb; a tight card tries 32 pt rows before "+ n more", and the rows left share the room so their schemes come back. Tests: `TrainRulesTests.shortDaysFillTheCardAndTightDaysKeepTheirRows`, `aClimbingLiftShowsEachSet`. Shots: `c8102fe/s99-train-waves.jpg`, `c8102fe/s110-iPhone-SE-3rd-generation-train.jpg`, `…-train-rest.jpg`.
- **Screens:** `s99-train-waves.jpg`, a two-lift day with about 100 pt empty above the rows and about 100 pt below; `s110-iPhone-SE-3rd-generation-train.jpg` and `…-train-rest.jpg`, where the rows lose their schemes or collapse to "+ 2 more" while an empty band stays at the card's foot. **Mockup:** `train-tab-today.png`.
- **Cause:**
  - Rows grow at most 14 pt (`TrainTab.swift:889-891`), and half of what's left goes above the rows (`:893-897`, `:944`), so a short day shows two bands.
  - `TrainRowFit.fit` (`TrainTab.swift:864-871`) floors the row count and keeps a whole row for "+ n more". On the SE that hides rows that would fit at 32 pt.
- **Fix:**
  - Short days: let the card shrink to its rows and give the room to the tile, or show each lift's sets.
  - Tight days: try a 32 pt row before dropping rows.
- **Size:** medium.

### 13. Wrong information (demo staging): the walk's numbers contradict each other
- **Status:** **Partly fixed** (a9af536, 9bcc467, 2ca4820), staging only: the walk's workouts finish at its moment (Done reads Sun, Dec 6, 32 min); Steps' hours, count (7,412 on both phones) and last seven days follow `-homeNow`; the Sleep strip ends on the walk's day; the hand-off and first Home stage a new lifter's first waves day (`-waveDay 0 -waveWeek 0 -waveNumber 1`), so they show Squat like the payoff. Not done: `s101`/`s87` (staged without `-homeNow`, kept so s101 shows a 6-day program), the log sheet's time, `Mock.lifts` vs the demo log, the Library's PlateWall demo, Home vs Train's trained-today, the waves week on the program page, the icon, Health's hold/back-off stats, steps without Health access, the new-user splash, the stall card: each needs a new demo source, not a staging fix.
None of these reach a real user, but they make the screenshots untrustworthy for review. Each comes from a demo source that ignores the walk's one clock (`-homeNow`) or the demo log.
- **Real date (Dec 8) on screens staged for Sun, Dec 6:**
  - Done's header: "Tue, Dec 8" (`0bef4cb/s04-done.jpg`, `DoneView.swift:173` uses `s.finished`).
  - `s101` and `s87`: "Tue, Dec 8".
  - Steps' LAST 7 DAYS ends on Tuesday, and its hours peak at 5 AM (`s36-steps.jpg`; `StepChart.swift:44-121` uses `.now`).
  - The Sleep strip starts at NOV 25, so 14 nights end on Dec 8 (`s136-sleep.jpg`).
  - The log sheet's "Today, 11:40 AM" (`s31`).
  - The steps count differs between the phones for the same arguments (7,352 vs 7,412).
- **Two demo lifters:**
  - The logger shows "BEST 245", and the record says "was 245 × 1 · Nov 18" (`s04-logger.jpg`, `s105-record.jpg`, from `Mock.lifts`).
  - The Library, the Lift page and Records have no 245 bench: the heaviest is 190 × 5, and Nov 18 was a deadlift day (`s107-library.jpg`, `s21-lift.jpg`, `s22-records.jpg`).
  - The Library marks Deadlift, Barbell Row, Lat Pulldown and Face Pull as done "Today" while Home and Train say Pull is not started (`PlateWall` demo not pinned).
- **Trained today:** Home says "Pull · done 8:31 AM · 17,790 lb" (`s77`, `s86`), but Train and Health say "Push Day · 7:22 PM · 14,560 lb" (`s04-train-trained.jpg`, `s134-health-trained.jpg`).
- **The waves program uses the demo's week, not the program's:**
  - The Program page week shows the demo log's "Leg/Pull/Push Day", SAT Rest and SUN Bench (S-B-DP- trains Saturday). Cause: `TrainTab.swift:487`, the demo week overrides the plan.
  - Under UI tests `ProgramState.day` is fixed at 1 (`ProgramPicker.swift:97-99`), so Monday is "Bench day" (`s90`).
  - The payoff shows Squat (`s64`), but the hand-off and first Home show "Bench Press" (`s69-ob-handoff.jpg`, `s69b`), because the payoff uses day 0 (`OnboardingPayoff.swift:282`). It looks like a hand-off bug and is not one.
- **App icon:** Emerald shows "Earned" while Profile says an 11-week streak (`s37-icon-picker.jpg`, `s09-profile.jpg`). `IconProgress.fromPhone` uses the real date (`AppIconStore.swift:186-189`), where the demo's 3-of-4 week counts as a freeze and completes a 12-week run.
- **Health:**
  - Hold and Back off show "7:02 sleep" and "5:06 sleep" in the stats over a Sleep row reading "7:24 LAST" (`s131`, `s132`): the `-verdict` override changes only the stats.
  - With no Apple Health access, Health still shows 7,352 steps (`s130`).
- **Splash for a new user:** shows "DAY ONE · First workout" with "3 of 4 this week" (`s155-splash-new-*`): `-homeWeek` is applied to a new user.
- **Preview:** the stall card says "Seated OHP … 135 × 8 four sessions running", while Friday logged a 140 × 8 record (`s04-preview.jpg`; hard-coded `Stall.all`, `Coaching.swift:91-104`).
- **Fix:** read the walk's one clock (`HomeDemo.now`) everywhere, build `Mock.lifts` and the PlateWall demo from `DemoLog`, and skip `-homeWeek` for a new user.
- **Size:** medium.

### 14. Bug: Train's tool pills stack pages
- **Status:** **Fixed** (9bcc467). On Programs, Plans and Exercises the unlit pills replace the page on top of the tab's stack (no animation) instead of pushing, so Back goes straight to Train. Judged from code; a still can't show stacking.
- **Screens:** Programs, Plans, Exercises (`s102-plans.jpg`, `s107-library.jpg`, `s109-programs.jpg`).
- **Cause:** every unlit pill is a `NavigationLink(value:)` (`PlansView.swift:24-35`). Going Plans → Programs → Exercises → Plans pushes four pages, and Back walks through all of them. The pills read as a switcher, not as links that push.
- **Fix:** replace the top page instead of pushing. **Size:** small.

### 15. Layout: on the SE, the Kit step's fourth picked station is cut off by Continue
- **Status:** **Fixed** (9bcc467): the step's scroll fades out over its last 28 pt above Continue instead of cutting a pill. The fourth ticked station is still below the fold on the SE (it reads as more to scroll to). Shot: `c8102fe/s176-iPhone-SE-3rd-generation-ob-kit-home-gym.jpg`.
- **Screen:** Onboarding Kit, Home gym, SE. **Shot:** `s176-iPhone-SE-3rd-generation-ob-kit-home-gym.jpg`. The header says "4 of 9" but only three ticked pills show; the fourth (Lifting belt) is clipped mid-pill by the button, with no fade. **Mockup:** `onboarding-r1-kit-homegym.png`, `onboarding-r1-se-kit.png`.
- **Fix:** fade the scroll at the button, or tighten the pills to fit. **Size:** small.

### 16. Layout: Year in Iron's last page hides half of "Your year in four" on the SE
- **Status:** **Fixed** (9bcc467). Under 560 pt for the page, the last page uses a 64 hero, 2 pt between the months' rows and tighter cells, so the whole tile sits above Share. Shot: `c8102fe/s117-iPhone-SE-3rd-generation-year.jpg`.
- **Screen:** Year in Iron, page 7, SE. **Shot:** `s117-iPhone-SE-3rd-generation-year.jpg`. The Share button covers the records and weeks cells. **Mockup:** `progress-page-year-7.png`.
- **Fix:** shrink the dot grid on a short screen, or scroll above a fixed button. **Size:** small.

### 17. Mismatch: the logger's lift card has no target line
- **Status:** Not in this round (left for the owner).
- **Screen:** Logger, pad and rest. **Shots:** `s04-logger.jpg`, `s04-logger-pad.jpg`, SE versions. **Mockups:** `train-page-logger.png`, `train-page-logger-pad.png`.
- **What's wrong:**
  - Under the name the app prints the kit ("Barbell") where the spec puts the one line that matters: "**90% today.** Last time …", "**Typing the weight.** Was 365.", "**Top set.** …".
  - An extra "First up · Bench Press, 4 sets" line sits under the header.
  - "BEST 245" has lost its reps.
  - The last-set verdict reads "5 lb over last time" on the pad but "Up on last time · +5 lb" on the SE rest tile.
  - The regular phone's rest tile has no verdict line at all.
  - With four sets, the card's "+ Add set / + Warm-up / Swap" pills are cut by the tile even on the regular phone.
- **Size:** small–medium.

### 18. Layout: Steps' "250 an hour" guide label is drawn under the bars
- **Status:** **Fixed** (9bcc467). The label sits at the right end on a chip of the tile's black. Shot: `c8102fe/s36-steps.jpg`.
- **Screen:** Steps. **Shot:** `s36-steps.jpg`; the label is unreadable where the early-hour bars cover it. **Mockup:** `health-page-steps.png`.
- **Fix:** put the label at the right end, or on a chip above the line. **Size:** small.

### 19. Wrong information: last night's sleep stages don't add up to the hero
- **Status:** **Fixed** (9bcc467). A night with stages reads as its deep + core + REM on the Sleep page (`SleepBoard.reconciled`; readiness keeps Health's total), and the demo night's stages add to 7:24. Test: `HealthVerdictTests.lastNightsStagesAddUpToTheHero`. Shot: `c8102fe/s136-sleep.jpg`.
- **Screen:** Sleep. **Shot:** `s136-sleep.jpg`. The hero says 7:24, but 1:02 deep + 4:20 core + 2:05 REM = 7:27. **Mockup:** `health-page-sleep.png` (adds up).
- **Cause:** the hero is `night.sleep` and the stages come from a separate sample set (`SleepPage.swift:44`, `:90-94`). Probably demo data, but real Apple Health data can disagree the same way when sources overlap.
- **Fix:** when stages exist, show their sum as the hero, or reconcile the two. **Size:** small.

### 20. Mismatch: on day one, Progress shows a medal and "6 of 46"
- **Status:** **Closed** (owner's decision 5): step awards count before the first workout, so day one's "6 of 46" with the medal stays. The tile and the Badges page both count lift badges and step awards (no code change); DESIGN.md's day-one wording now says so.
- **Screen:** Progress, day one. **Shot:** `s112-progress-day-one.jpg`. **Spec:** "Badges shows the empty ring and '46 to earn'".
- **Cause:** the 6 are step awards from Apple Health steps (the "1M" medal). Counting them follows the spec's own rule ("lift badges and step awards"), so the rule and the quiet state disagree. Owner decision.
- **Size:** small.

### 21. Mismatch: the app uses SF Pro instead of Inter
- **Status:** **Closed** (owner's decision 4): SF Pro, as built. DESIGN.md names SF Pro for all body text (Unbounded stays for display); no code change.
- **Spec:** "Everything else: Inter".
- **What's wrong:** Inter isn't bundled (only `Unbounded-Bold.ttf` is in `Resources/Fonts`). Every text token is `.system` (SF Pro), while comments still say Inter (`HealthLook.swift:11-19`). This departure isn't documented.
- **Size:** small to bundle the font, but owner first.

### 22. Mismatch: the preview header has an undocumented third circle
- **Status:** **Fixed** (14c9f9f, owner's decision 7). The preview's Train together circle is gone; Edit and Share remain. The Train together page and `Route.together` stay. Shot: `c8102fe/s04-preview.jpg`.
- **Screen:** Preview. **Shots:** `s04-preview.jpg`, `s103-preview-program-day.jpg`. A people (Train together) circle sits beside Edit and Share. **Spec:** "Edit … and Share … as circles at the right".
- **Size:** small (owner).

### 23. Polish: three different "gold plates"
- **Status:** Not in this round (left for the owner).
- The star coin (`GoldPlateView`) on the Records tile and Done's record tile.
- A plain gold disc (`HomeGoldPlate`) on rows and the Home strip.
- A thin ring "◎" (`BoardPlate`) as Done's record mark (`0bef4cb/s04-done.jpg`, "Each lift against last time").
- The spec has one gold plate. On the Records tile itself the star coin is what DESIGN.md asks for ("the gold plate 40"), so that part of the suspect is cleared; the problem is the three styles.
- **Size:** small.

### 24. Polish: pull to refresh shows the white Start as two bars beside the nav
- **Status:** **Fixed** (14c9f9f, c8102fe, owner's decision 9). Home's and Train's Start slot fades out over the first 24 pt of a pull's gap, stays out while loading, and fades back in once the closing gap is under 24 pt; it takes taps only when fully back, i.e. at rest. A fade in place, so no layout jump (`RefreshWalk.slotOpacity`, `refreshSlot()`). Test: `RefreshWalkTests.theStartSlotFadesWithTheGap`. New walk frames `c8102fe/s160-ptr-home-2a-pull12.jpg`, `…-8-closing.jpg` and `…-9-settled.jpg` beside the existing ones, on both phones (`s160-iPhone-SE-3rd-generation-ptr-home-*`).
- **Shots:** `s160-ptr-home-5-loading-a.jpg`, `-6-loading-b.jpg`, `-7-done.jpg`. **Mockup:** `pull-to-refresh.png`.
- **What's wrong:** while the gap holds at 76 pt for at least 0.9 s, the pushed-down Start button shows as white bars either side of the frosted nav. The mockup shows this band only in the brief pulling frame.
- **Suspects cleared:**
  - The dashed lane is the specified loading treadmill (8 on, 7 off).
  - The "stiff" walker is staging: the two loading stills at 0.7 s and 1.06 s land at 0.98 and 1.48 strides (1.4 strides a second), both passing poses. A still at about 0.88 s would show a stride.
- **Fix:** fade the slot out while the gap is open. **Size:** small.

### 25. Polish: features that exist only in screenshots
- **Status:** **Fixed** (14c9f9f, owner's decision 6). Removed from the app: the preview's stall card and its swap sheet (`Stall`, `SwapSheet`, `CoachVoice.stalled`), and Home's "Bruut noticed" (`Insights.swift`: `Insight`, `InsightCard`, `WhySheet`, `InsightsListView`), which only UI tests ever showed. Shots: `c8102fe/s04-preview.jpg`, Home's shots.
- The preview's stall card (`TrainView.swift:32`, `Stall.all`).
- Home's "Bruut noticed" insights (`Insights.swift:20-28`). Its copy talks about protein and food, which the spec bans, and carries dates after "today" (Dec 14, Dec 10).
- Both render only under `-uiTesting`, so the reviewed shots show features real users never get.
- **Fix:** remove them from the walk, or build them (owner). **Size:** small.

### 26. Polish: dead code from earlier designs
- **Status:** **Fixed** (a9af536, 9bcc467). Removed `MonthRecap.demo` and Done's unused `totals`, `stats`, `heroVolume`, `volumeSentence`, `spokenVolume`, `liftsWord`, `shortLine` and roll-up state.
- `MonthRecap.demo` (`MonthlyRecapView.swift:170-195`) is unused. It holds the old hard-coded "November 16 workouts / 182k".
- `DoneView.totals`, `heroVolume`, `stats`, `volumeSentence` and `spokenVolume` (`DoneView.swift:335-393`) are unused leftovers of the old big-number Done.
- **Size:** small.

### 27. Polish: lift names lose their kit or show an internal suffix
- **Status:** **Fixed** (9bcc467). Shorter lift names never drop a leading kit word ("DB Bench Press" stays), and volume sets read "Back Squat · volume" on Train, the payoff and the logger (the stored name is unchanged). Test: `HomeTodayTests.liftNamesKeepTheirKitAndHideTheVolumeKey`; the existing expectation for "Single-Leg DB Calf Raise" now ends at "DB Calf Raise" instead of "Calf Raise". Shots: `c8102fe/s65-ob-payoff-dumbbells.jpg`, `c8102fe/s64-ob-payoff.jpg`, `c8102fe/s99-train-waves.jpg`.
- The payoff's dumbbell plan shortens "DB Bench Press" to "Bench Press" on the regular phone (`s65-ob-payoff-dumbbells.jpg`) but not on the SE (`s181…`). For a dumbbells-only user the regular phone reads as a barbell lift.
- The waves volume lift is shown to users as "Back Squat, volume" (`s64`, `s99`). That reads like an internal key; "Back Squat · 5 × 10 volume" would read as a lift.
- **Size:** small.

### 28. Polish (accessibility): the unpicked day initials are 30 pt wide
- **Status:** **Fixed** (9bcc467). Every day initial is a 44 × 44 pt target (the row scrolls when they don't all fit).
- `TrainLook.swift:240-241`, `.frame(minWidth: 30, minHeight: 44)`: below the 44 pt minimum tap target.
- **Size:** small.

### 29. Polish: Supplements' "32 of 35 this week" wraps to "this / week"
- **Status:** **Fixed** (9bcc467). "this week" is one line; the day squares narrow first. Shot: `c8102fe/s32-supplements.jpg`.
- **Shot:** `s32-supplements.jpg`. **Mockup:** `health-page-supplements.png` (one line).
- **Size:** small.

---

## Known suspects: verdicts
- **SE Done shows the launch screen:** confirmed, but now on both phone sizes, so it isn't width (finding 1). The SE layout problem is separate and real: no side margins (finding 5).
- **Waves 1+ vs 3+:** both come from the code. 1+ is the prescription; 3+ is the progression rule, and the gap between them lowers the max (finding 2). Empty bands confirmed (finding 12).
- **Year in Iron half behind the nav:** the spec puts the tile below the fold, so a peek on the first screen is by design, not a defect. The gold plate with a star on Records is what DESIGN.md asks for ("the gold plate 40"); the inconsistency is with the other plate styles (finding 23). **"It's ready"** is true: the rule is December and 8 or more workouts in the year (`YearInIronModel.swift:250-261`), and the demo has 57.
- **Pull to refresh:** the white band is real but short of a bug (finding 24). Dashed lane and stiff walker cleared.
- **Program page content behind the nav:** confirmed, with the cause (finding 7).
- **Calendar vs recap:** cleared for this build. The recap reads the log (`MonthlyRecapView.swift:64`) and shows November as 17 workouts and 294k, matching Progress's month tile (17) and Year in Iron (Nov 294k, Oct 18). The old 16 / 182k is the unused `MonthRecap.demo` (finding 26). One real recap error remains: finding 9.
- **Step charts follow the machine's date:** confirmed, demo only. In production `HomeDemo.now` is `.now` (finding 13).
- **Payoff "20 min":** it is exactly what the estimator gives for 3 heavy sets and 5 × 10 with their rests; it ignores warm-ups and contradicts "about an hour" (finding 4).

## Checked and clean
- **Home:** D2 header (centred wordmark, date stack) on both phones; morning Pull, Push upper, long lift, long title, comeback, extra session, early week, day one, no program, under way, trained, and trained with record (`s73-s94`, `s80-s98` SE). Everything fits above the nav on the SE.
- **Home tiles in every style** (`s38-s42`).
- **Health tab** with data and every verdict's words; Readiness and its no-data page; Labs and Labs none; Supplements none; Body and Body none; the log sheet on both phones; Water and the drink sheet; Profile on both phones; the icon picker's layout; the Pro sheet (wording, prices, "SAVE 58%" and "$4.17/mo" arithmetic, brand-red ring, white button).
- **Progress:**
  - Tab layout and every tile; first-week quiet state.
  - Calendar grid on both phones; Lift page on both phones; All lifts; Records wall; Badges and the badge detail; Muscles and the callout.
  - Year in Iron pages 1–7 and the share card. Cross-checked: 57 workouts in all places; 945k equals the monthly dots (92 + 239 + 290 + 294 + 29); 13 records on 6 lifts on Records, All lifts and the book; the 11-week streak on the hero, the book and Profile; "15 sessions" on the Lift page and the book.
- **Splash S-AE:** every frame for 3 of 4, 0 of 4, 1 of 4, 4 of 4, rest (violet) and the Stamp fallback. The last frame matches Home; Reduce Motion cross-fades.
- **Onboarding:** steps 1–6 (regular and SE), payoff for gym and dumbbells, the "tomorrow" payoff, the hand-off frame.
- **Train:** today, past, next and trained cards and the rest card on both phones; editor; empty workout; plans; library; how-to; programs; record moment.

## Could not check
- **Done** in this run, on either phone (finding 1). I used the 0bef4cb and d902312 frames instead.
- **The name step's keyboard on the regular phone:** the iOS keyboard tip covered it (`s57b`).
- **Motion itself:** the pull-to-refresh walk cycle, hop and spring, and the splash's timing between frames. Stills only, and no device or Xcode on this machine.
- **VoiceOver reading order and labels, and Dynamic Type rendering:** no shots at accessibility sizes. Finding 8 is from code.
- **Real Apple Health paths** (permission flows, real sleep stages, real steps): the walk only uses demo data.
- **SE shots that the walk doesn't take:** Home under way, Train with no program, the Plans, Library and Programs pages, Badges, Recap and Muscles.
- **The Calendar's November tile header:** scrolled off in `s119`.
- **Interactions:** the editor's swipe and drag, the logger's drop-set drag, and the switcher's reorder.

## Decisions for the owner (not fixes)
Decided 8 Dec 2026: 4 (SF Pro, as built), 5 (step awards count on day one), 6 (demo-only features out of the walk), 7 (remove the circle), 8 (violet) and 9 (hide the slot); see findings 21, 20, 25, 22, 11 and 24. Still open: 1, 2 and 3.
1. **Waves heavy week:** keep 1+ and teach "3 moves the max up", or prescribe 3+ outright? Say "training max" in the UI?
2. **Waves day length:** two lifts and about 20 minutes against the advertised 60. Add assistance work, or change the catalogue to the computed time?
3. **Bands and bodyweight:** there is no program for it today. Add a bodyweight program, or drop or reword the answer?
4. **Font:** Inter, as specified, or SF Pro, as built?
5. **Day-one Badges tile:** should step awards from Apple Health count before the first workout ("6 of 46"), or should day one read "46 to earn"?
6. **Demo-only features in the walk** (the stall card, "Bruut noticed" with food copy): build them, or take them out of the screenshots?
7. **The preview's "Train together" circle:** keep it (then document it) or remove it?
8. **A planned rest day on Home:** violet, as the spec and Train have it, or red?
9. **Pull to refresh:** hide the Start slot while the gap is open?
