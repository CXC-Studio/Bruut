# BRUUT design spec

What the iPhone app looks like and how it behaves, checked against the source of build 30 (branch
`claude/nice-allen-m6ecnh`, commit 6f0f1a9), by reading it: no build 30 has run on a phone or a simulator yet. Each
section names the files it was read from. If this document and the code disagree, the code is right.

Paths are under `ios/GymMaxx/`. Sizes are points at the default text size. "Small" means a screen under 700 tall (the
iPhone SE); where two values are given as 20 / 16, the second is the small one.

## Colour

Source: `DesignSystem/BruutTokens.swift` (`BruutColor`, `BruutGold`).

| Token | Value | Use |
|---|---|---|
| `page`, `homePage` | #09090A | The page |
| `surface` | #121213 | Cards; no outline |
| `hero` | #1C1C1F | The one hero on a screen |
| `heroKey` | #2A2A2D | A key or chip on the hero |
| `raised` | #1B1B1D | Raised controls on a card, the avatar, pad function keys |
| `track` | #222224 | Unfilled meters and bars |
| `key` | #303033 | Pad digits, past weeks' bars |
| `hair` | #BABABA at 10% | Hairlines between rows |
| `rim`, `rim2`, `rim3` | #D0D0D0 6%, #D9D9D9 13%, #DFDFDF 22% | Outlines: surface, key, small pill |
| `text` | #F2F2F3 | Text |
| `grey1` | #B3B3B8 | Secondary text, icons |
| `grey2` | #909096 | Labels, captions, units, a row's end chevron, a toggle that is on |
| `grey3` | #5F5F65 | Some chevrons, dashes and quiet marks. Not for text, except the small line on the pad's white key |
| `red` | #FF2A14 | The brand, the primary button, the current tab |
| `redText` | #FF5843 | Red words, such as today's date |
| `green` | #2FD67B | Done, goal met, up on last time; ink on it is #05230F |
| `gold` | #E8B34A | Records only; the medal has its own golds in `BruutGold` |
| `blue`, `blueText` | #4AA3FF, #8EC6FF | Water only |
| `ink` | #0A0A0A | Words on red and on white |
| `chip` | #F2F2F3 at 8% | Quiet fill for chips and secondary buttons |
| `upChip`, `waterChip` | `green` 13%, `blue` 16% | The increase chip and logged rows, water's quick adds |

`Sprint` (`DesignSystem/Sprint.swift`), `HomeOpen` and `LiftTile` are older kits with some of their own greys and
edges. They are still in use, so a screen may not match this table everywhere.

## Surfaces and sizes

Source: `DesignSystem/BruutKit.swift` (`BruutSurface`), `DesignSystem/BruutTokens.swift` (`BruutMetrics`,
`BruutRadius`), `DesignSystem/Sprint.swift` (`Space`).

- Three levels: the page, a card (radius 20, fill only), and one hero per screen (radius 28, a 1 pt edge of #D0D0D0 at
  7%, a 1 pt light along the top of white at 7.5%). No glow, gradient or shadow, and no card inside a card: groups
  within a card are rows with hairlines.
- The heroes are Home's day card, Train's today card and Health's water card.

| `BruutMetrics` | Phone / small |
|---|---|
| Page gutter | 20 / 16 |
| Card padding | 16 / 14 |
| Gap between cards | 10 / 9 |
| Page title | 30 / 26 |
| Card number | 22 / 20 |
| Week tile | 38 / 34, corner 30% of its side |
| Lift row | 44 / 44 |
| Avatar | 36 / 32 |

Spacing steps are 4, 8, 12, 16, 20, 24 and 32. The smallest tap target is 44.

## Type

Source: `DesignSystem/BruutTokens.swift` (`BruutFont`), `DesignSystem/BruutKit.swift` (`BruutEyebrow`, `BruutNumber`),
`Features/Progress/PrgKit.swift` (`PrgTitleBlock`, `PrgTabHeader`), `DesignSystem/ProgressComponents.swift`.

- Words are SF Pro (`BruutFont.text`) and follow Dynamic Type. Titles and numbers are Unbounded Bold (`BruutFont.wide`)
  and stop growing at 1.6 times.
- Usual word sizes: 17 header, 15 names and sentences, 13 captions, 11 small labels.
- A label over a number is sentence case, 13 medium, `grey2`. The set pad's field labels are still 11 semibold capitals
  with 0.88 tracking.
- A digit in Unbounded is always the same width, so a number that rolls does not shift what is beside it.
- Section heads (`BruutSectionHeader`) are 17 semibold with a link or a note at the right, 13 medium `grey2`.
- Tab header: the logo mark, a title at 19 / 17 semibold and a line at 15 medium `grey2`, then the avatar. On
  Progress and Health the title is the tab's name and the line is the date, which drops to 13 on the small phone.
- Page titles: 30 / 26 with −4% tracking in `PrgTitleBlock`; 28 with −1.1 tracking in `ProgressDetailPage`.

## Buttons and chips

Source: `DesignSystem/BruutButtons.swift`, `DesignSystem/ProgressKit.swift` (`SwitchTrack`),
`DesignSystem/BruutToggleStyle.swift`, `DesignSystem/OnboardKit.swift` (`ObGo`).

| Kind | Look | Use |
|---|---|---|
| Primary | Red capsule, ink capitals, 17 heavy, 0.12 em tracking, 56 tall (36 and 13 pt in a header) | Start, Resume, Finish |
| Forward | White with ink words, 56 tall | The one key that goes on: onboarding's Continue, the set pad's wide key, "Add a lift" in an empty workout, Go when a rest is over |
| Secondary | 8% fill (`heroKey` on a hero), no outline, sentence case, 16 semibold, 48 tall | Other actions |
| Strong secondary | White at 14%, 17 bold | A page's main quiet action, such as Done |
| Tertiary | 15 medium `grey1` words with a chevron, 44 tall tap area | A link to another page |
| Chip | 8% fill, 14 semibold, 32 tall, taller at the accessibility text sizes | Small choices; a picked one is white with ink words |
| Water chip | Blue at 16%, `blueText` words; picked is solid blue | Water's quick adds |

- Every Start and Resume has the same label (`BruutPlayLabel`): a triangle 15 tall, 12 before the word.
- Anything that can be tapped dips to 0.97 while pressed (`BruutPressStyle`); cards dip less, 0.98. Under Reduce Motion
  it dims to 60% instead.
- A switch between a few choices is one control everywhere (`SwitchTrack`): a `raised` track 32 tall, corner 10, with a
  white pick inset 2, corner 8, and ink words on it. The words are 13 semibold and the tap area is 44 tall.
- A toggle is the system switch, `grey2` when on.

## Motion

Source: `DesignSystem/Motion.swift` (`Motion`). One set of tokens, picked by what the thing is doing.

| Token | Value | For |
|---|---|---|
| `press` | Spring 0.20 s | A finger going down on a control and lifting |
| `change` | Spring 0.30 s | A row, chip, toggle or switch changing in place |
| `travel` | Spring 0.35 s | A page, pad, rest bar or list crossing the screen |
| `roll` | Spring 0.32 s | A number rolling to its new value |
| `rollFast` | Spring 0.14 s | A number stepped by a key; a rest's last three seconds |
| `sweep` | Spring 0.26 s | The green band across a set as it's logged |
| `fill` | Spring 0.40 s | Meters, bars and segments |
| `land` | Spring 0.30 s, bounce 0.25 | A plate or medal set down; the nav's pill |
| `celebrate` | Spring 0.60 s, bounce 0.30 | A record or a goal met, never UI |
| `swing` | Response 0.62, damping 0.30 | The hanging medal only |
| `draw` | Ease out 0.60 s | One-time draws: a chart line, a count-up |
| `fade` | Ease out 0.20 s | Small appear and disappear; the Reduce Motion stand-in |
| `drain` | Linear 1 s | A rest's line and ring, one second at a time |
| `stagger` | 0.04 s | The gap between items that arrive together |

- Springs with no bounce listed don't overshoot.
- The names in `BruutSpring` (`DesignSystem/BruutTokens.swift`), `EquipmentMotion` (`DesignSystem/EquipmentArt.swift`)
  and the older ones in `Motion` (`snap`, `settle`, `glide`, `reveal` and others) forward to these. New code uses the
  names in the table.
- Named sequences keep their own timings: the record moment, the medal's fall, the pull-to-refresh pulley, the water
  bottle, the exercise demo and the set tick's swell.
- Under Reduce Motion a token becomes `fade`, and nothing animates in UI tests. Views use `Motion.animation`,
  `Motion.perform` or `.sprintAnimation`; the model uses `Motion.run`, which asks the system itself.
- The pick of a `SwitchTrack` slides on `change`.

## Navigation bar

Source: `DesignSystem/Shell.swift` (`BottomNav`, `NavGlyph`, `NavEdgeFade`), `App/GymMaxxApp.swift` (`RootView`),
`Features/Train/LgrRest.swift` (`RestPill`).

- Four tabs: Home, Train, Progress, Health. Profile opens from the avatar.
- A floating capsule 58 tall with 7 of padding, 4 above the bottom safe area.
- The current tab is a red capsule, 112 × 44, with a near-black icon and its name at 14 bold. The others are icons only,
  white at 90%, in a 52 × 44 target, 2 apart. The bar is 288 wide whichever tab is current, so nothing in it moves but
  the red capsule, on `land`. The page changes at once.
- Icons: a filled house, a horizontal barbell, three rising bars, a heart with a pulse cut out.
- System Liquid Glass tinted #1C1C20 at 82%, with a black 45% shadow, radius 6, 2 down. The tint is dense so that colour
  passing underneath does not glow through.
- Holding a tab shows its name large.
- Behind it the page fades towards its own colour, from 28 above the bar to past the home indicator. It is nearly solid
  26 below the bar's top. A page with its own key docked at the foot (`docksKey()`) turns the fade off.
- On Progress, a "Training" head that would rest half behind the bar starts just low enough to be out of sight
  (`NavFold`). That happens with two records on most iPhones.
- While a workout is under way and off screen, a round pill (58 / 52) sits left of the tabs, 10 / 8 away. It shows the
  rest countdown in a ring that drains without stopping, then "Go" with the set number on white, or the lift and
  progress when no rest is running. It opens the workout.
- The bar and pill are hidden while the keyboard or the set pad is up.
- Tapping another tab opens it at its root, at the top. Tapping the current one goes back to its root, or to the top if
  already there.
- Page content ends with `clearsNav()`, which leaves the bar's height, its lift and a 20 gap.

## Pushed pages

Source: `Features/Progress/PrgKit.swift` (`PrgPage`, `PrgBackKey`, `PrgTitleBlock`), `Features/Health/HltPage.swift`
(`HltRefreshPage`), `Features/Profile/PrfKit.swift` (`PrfPage`), `DesignSystem/SwipeBack.swift`,
`DesignSystem/ProgressComponents.swift` (`ProgressDetailPage`).

- The back button is a 40 circle in `raised` with a `rim2` outline and a 44 target. A text action can sit at the right.
- `PrgPage` is the usual page: a header 44 tall that stays put, then the title with an optional small line over it.
  Once the title has scrolled away it shows in the header at 17 semibold. `HltRefreshPage` is the same page with
  pull to refresh; Steps and Body weight use it. `PrfPage` is the profile's version.
- A page with unsaved changes asks "Discard changes?" when you press Back, and does not swipe back.
- `ProgressDetailPage` is an older page, used only by Badges: a bar 61 tall (53 where the top safe area is 24 or less)
  and a hairline under it once the page scrolls. It adjusts the space around its title once so that the nav does not cut
  through a line marked with `progressLine()`; the gap stays between 8 and 32.

## Home

Source: `Features/Home/HomeView.swift`, `HomeCardViews.swift`, `HomeLineup.swift`, `HomeQuietLine.swift`; the week strip
is `TrnDayStrip` in `Features/Train/TrnTab.swift`.

From the top:

1. Header: today's date, with the program and week or a greeting under it.
2. Week strip: seven day tiles with the letter above and the date below. The selected day has a 2 pt white ring, and
   today's date is `redText`. A record day has a medal on its corner. Selecting a day slides the card's content 24
   sideways, later days from the right; the hero behind it stays still. The last day tapped always wins.
3. Day card, the hero: the day's name in Unbounded 40 / 34, a quiet line at its right such as "5 lifts · 29 min", then
   the lineup, a hairline, the focus line and the button.
4. Quiet line, 52 tall: steps, water and supplements on the page itself, with no card. Supplements read "3 of 5 taken",
   or "none added". It opens Health.
5. This week: weight lifted ("55k lb lifted") and workouts done ("3 of 6 done"), with a link to Progress.

The lineup shows each lift as an icon with its weight under it. Up to six lifts share the width equally; from seven the
row scrolls sideways. A circle (56, or 50 on the small phone and at six or more lifts) appears only for a state: a white
ring for the next lift, green when done, white while previewed; a record adds a medal. The lift under way shows a dot
per set in place of its weight, and a short bar joins a superset. The focus line reads the next lift in full: "Deadlift
· 1 × 5" over "2×45 + 25 + 5 a side", with the weight in Unbounded 44 / 38 at the right (26 / 22 each for a superset's
two). Tapping another lift previews it there for 6 seconds.

A rest day shows one sentence, such as "Next: Pull tomorrow, 29 min.", and the next day's lifts without weights. No lift
is in focus until one is tapped.

A day with no lineup, such as a missed day, shows the coach's line and plain rows, up to six (three on the small phone
when there is a button) and then "+N more". On the small phone a lift's sets sit on its name's line when both fit. With
no program, the card offers programs and routines, and its button reads "Start empty". Days before the program began
read "No workout".

The button is a red Start, or Resume with the rest countdown. "Train anyway" and "See workout" are secondary, 48 tall.

## Train

Source: `Features/Train/TrainTab.swift`, `TrnTab.swift`, `TrnKit.swift`.

- With a program: a header with the program's name and week, the week strip on the page, then the selected day's card.
  Without one, the strip sits inside the card, and the card's top row opens the programs.
- The card is the hero, padded 20. With a program and lifts to show, it has the day's name in Unbounded 40 / 34 on one
  line (it may shrink to 60%), and the plate art (`TodayHeroBar`, 150 square) running 44 past the top right corner.
- Lifts are listed in full up to 11. From 12, the first five show with an "N more lifts" row that opens the rest in
  place.
- The button follows the list: red Start or Resume, or a secondary such as "Train anyway", "Train now", "See workout" or
  "View program".
- Below the card: Coming up, a notice when there is one, Your routines, Library.
- Changing the day slides the card's content sideways, as on Home.

The plan editor (`PlanEditor.swift`) and routines: the title is the plan's name, editable, with a pencil. "Hold a lift
to move it" says how to reorder. Each lift has a menu to swap it, join or split a superset, or remove it, and a routine
keeps its supersets.

## Progress

Source: `Features/Progress/ProgressTab.swift`, `PrgData.swift`, `PrgKit.swift`.

With history, from the top:

1. The 1M / 3M / All range, and one line under it that says where it starts, such as "Since Sep 23". It drives every
   card but the strength figure.
2. Strength, with a link to All lifts: one figure for the main lifts over the last 90 days ("+4%", green, or "Holding"),
   then a row for each main lift with its best set, a small chart, its estimated max and the change.
3. Records, with a link to all of them: how many in the range and the newest three. Opens Records.
4. Training: the Workouts card (count, target, streak, bars), which opens History, then the Volume card, which opens its
   own page.
5. More: History, Muscles, Body weight, Time training, then Last week and Year in Iron when they have something to show.

The streak is the number of weeks in a row on the weekly target, `TrainingLog.summary(now:).streak`. Progress, History,
the profile, the receipt and the widgets all show that one number.

With no workouts there is one card, "Your progress starts with one workout", with "See today's workout", and a short
More.

## Health

Source: `Features/Health/HealthTab.swift`, `HltSupplementCard.swift`, `StepsView.swift`, `BodyPage.swift`,
`MsrLogPage.swift`, `Features/Water/WaterTrackerView.swift`.

The header is "Health" with today's date under it. Then:

1. Water, the hero, at least 250 tall: today's amount in Unbounded 64 / 54, a line with the goal and what is left, eight
   segments, up to two quick adds 44 tall, and the bottle at the right (96 / 84 wide). Segments and line turn green at the
   goal. The number and segments rise with the bottle over 0.6 s.
2. Steps: the count, a meter and what is left. Without access it has a Connect chip, which opens a page that explains
   Apple Health; the tab itself never asks for access.
3. Supplements, grouped by time of day. One on its own is a single row that says when, with no head over it.
4. Body weight: the latest entry as typed, the trend in words, and a trend chart once there are two days.
5. Measurements.
6. One row that opens Calculators.

The pages behind them:

- Steps: a Goal action at the top right and, over the title, where the count comes from ("Today · from Apple Health").
  Then the count against the goal and what is left, the week and awards. Distances are in miles beside pounds and in
  kilometers beside kilograms.
- Water: the amount against the goal, a row of glasses where the next empty one adds your drink, up to three sizes and
  Other, today's log (tap to edit, hold to delete), the last seven days and the settings.
- Body weight: the date of the latest weigh-in over the title, the number, the chart, then recent weigh-ins, each with
  the change on the one before.
- Measure: a row per part. An empty one shows "Last 15.7 in" in grey, and the pad shows the same number as a hint until
  something is typed. Leaving with something typed asks first.

## Calculators

Source: `Features/Calculators/CalcKit.swift` (`CalcPage`, `CalcResult`), `CalcPages.swift`, `CalcStrength.swift`,
`CalcHub.swift`.

- Eight: Maintenance, Protein, Macros, BMI, Body fat, FFMI, One-rep max and Strength score. The hub is a grid of tiles
  under "Rough estimates".
- A page leads with its result card, then the inputs. Maintenance, Protein and Macros lead with a range ("2,450–2,850
  kcal"), with the single figure second, in the caption. The number is Unbounded 38 / 32.
- The goals are always Cut, Maintain and Lean bulk, in that order.
- Tapping a value docks the set pad and scrolls the result back into view, so it moves as you type. Once the card has
  scrolled away the header shows the result in place of the page's name.

## Logging sets

Source: `Components/SetPad.swift` (`SetPad`, `SetPadRules`, `padAdvance`), `Features/Train/LoggerView.swift`
(`SetGrid`), `Features/Train/LgrRest.swift`, `LgrKit.swift` (`LgrLook`), `LoadDock.swift`, `LoggerScroll.swift`,
`DoneView.swift`.

The rows:

- The gutter is 16. A set row is 48, with its boxes and tick drawn 36 tall, corner 10; the whole row's height takes the
  tap.
- The next set is the largest thing on the page: its row is 60, its boxes 48, its tick 44, and its numbers Unbounded 24
  against 17. They are 20 when the weight has four figures or the lift is one-sided.
- The columns are the set number (30), last time's set (92), the weight and reps, then the tick in a fixed column 56
  wide, so it is in the same place on every lift.
- An open tick is an empty box, brighter on the next set. A check only ever means done.
- Logging a set sweeps solid green across the row from the left. After a quarter of a second it settles to the `upChip`
  tint, with white numbers and a solid green tick. Under Reduce Motion it fades to the tint.
- A record puts a medal in the set number's place and one line under the row: "New record · est. max 276, was 270".
- The chips under the lift's name are the rest time, the bar and the plates. The plate dock has a "Plates you
  have" key, which turns it into the list of plates to tap on and off, then reads Done.
- The list moves by itself only after something you did, such as logging a set or opening a box, and not once you have
  scrolled. When the lift's name has scrolled away the header shows it in place of the workout's name.

An empty workout says "Add your first lift" with one white key, "Add a lift", and then "Or start from" with rows for
today's plan, your plans and the last workout. The header has a quiet Discard, which asks first, until there is a
lift; then it is Finish.

The pad serves the logger, Calculators, Body weight and Measurements. From the top: the fields being typed, one line
that the screen owns (in the logger, the plates or the effort choice), and the keys.

```
1  2  3  delete
4  5  6  step down
7  8  9  step up
.  0  hide  Next
```

- Keys are 56 / 50 tall, 8 / 6 apart, corner 16. Digits are Unbounded 24 on `key`; function keys are 17 semibold on
  `raised`. Next is white with ink words and a small line that says where it goes. Where there is no hide key it takes
  both places.
- Fields are 62 / 54 tall, corner 14, with the value in Unbounded 26 / 22. The active one has a 2 pt white ring, which
  slides from field to field, and a caret. A hint stays grey until something is typed.
- In the logger the point shows only for a weight in kilograms; pounds and reps are whole. Body weight and Measurements
  always show it, and Calculators shows it for fields that take decimals.
- In the logger the wide key reads "Next / Reps" and goes from weight to reps, then to the right side's reps on a
  one-side lift. On the last field it reads "Log / Set 2" and logs the set as the tick would, then the pad goes away and
  the rest starts. Warm-ups ("Log / Warm-up 1") and drop sets ("Log / Drop set") work the same way, but start no rest.

Resting:

- A bar at the foot, at least 68 tall: a 3 pt line that drains without stopping, the countdown in Unbounded 34 over the
  set that is next ("Next: 230 × 6", with the lift's name when it is another lift), then −15, +15 and Skip, which look
  alike.
- With the pad up it folds to a line 34 tall.
- When rest ends it becomes a white "Go: set N" button; white, because red is kept for Start, Resume and Finish.

The receipt after Finish leads with three numbers at one size, the largest that fits (34 / 28 at most): minutes, sets
and weight. Share and Done sit at the foot; Done is the strong secondary.

## Onboarding

Source: `Features/Onboarding/OnboardingFlow.swift`, `HealthStepsAsk.swift`, `OnboardingPayoff.swift`,
`DesignSystem/OnboardKit.swift` (`ObGo`), `Features/Home/HomeCardStrip.swift`.

- Name, goal, experience, days, equipment, Apple Health (left out where the phone has none), then the first workout. A
  row of bars, 4 tall, counts the steps up to the last page, which has none.
- The first page says "Four questions, then your first workout." With no name typed its key reads "Continue without a
  name". There is no Skip.
- Continue is white and 56 tall. Until a question is answered it is inert: an 8% fill with `grey2` words.
- Apple Health has a white "Connect Apple Health" key and "Not now".
- The last page shows day one as Home's card, the program and the units, with a red Start and "Go to Home".
- The paywall (`PaywallView.swift`) is built but not shown while `Store.offersPro` is false.

## Profile

Source: `Features/Profile/ProfileView.swift`, `PrfPages.swift`, `PrfUnitsPage.swift`, `SettingsView.swift`,
`AppIconPicker.swift`.

One page of rows, each opening a full page:

- Your name and three numbers: workouts, streak and records.
- Training: Units, Weekly target, Workout, Equipment.
- Body: Height and weight, Measurements, Water, Calculators. Water is a page with the daily goal, the unit and your
  drink.
- App: Apple Health, Notifications, Sounds and haptics, Appearance (nine app icons, earned by training).
- Your data: Export workouts, a page with how many workouts and sets are in the file and an Export key.
- About: Privacy, Terms of use, Restore purchases.
- Erase all data, last and in red. It asks before it does anything.

Units go together: pounds, inches and miles, or kilograms, centimeters and kilometers.

## Widgets

Source: `ios/GymMaxxWidgets/`, `Shared/WidgetStyle.swift`, `Shared/WidgetFaces.swift`, `Shared/LiveFaces.swift`.

| Name in the gallery | Home Screen | Lock Screen |
|---|---|---|
| Today | Medium, large | |
| Latest | Small, medium | |
| Water | Small (Bottle, Loop or Glasses), medium | Circular, rectangular, inline |
| Steps | Small (Track, Hourly or Stride), medium, large | Circular, rectangular, inline |
| Heatmap | Small, medium, large | |
| Week | Medium | |
| Milestone | Small | |
| Record board | Large | Circular, rectangular |
| Battle | Medium | Rectangular |
| Workout track | Medium | |
| Next set | Small | |
| Month | Small | Circular |
| Next up | Small | Rectangular, inline |
| This week | | Circular, rectangular, inline |
| Steps (a shortcut) | | Circular, rectangular, inline |
| Streak | | Circular |

- Numbers are Unbounded and titles are the system face, semibold, as in the app; nothing is under 11 pt on the Home
  Screen. The card is flat #0C0C0D with a header 36 tall. Gold is `BruutColor.gold`, for records only.
- There are three controls (Start Workout, Log Water, Remove Water) and a Live Activity for the workout.
- The journal-only build (`BRUUT_LOG_ONLY`) has one small widget, "Workout log".

## Lift figures

Source: `DesignSystem/LiftFigures.swift`, `LiftFiguresData.swift`, `ExerciseArt.swift` (`LiftThumb`).

Every lift in the library has a drawn figure on a 24-unit grid, which `LiftFiguresTests` checks. `LiftThumb` shows it in
a 40 tile: white at 94%, a 1 pt #2E2E32 edge, no fill, corner 28% of the size.
