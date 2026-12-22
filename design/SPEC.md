# BRUUT design spec

What the iPhone app looks like and how it behaves, checked against the source at commit 60b1b50 (0.2.0, build 29).
Each section names the files it was read from. If this document and the code disagree, the code is right.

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
| `grey2` | #909096 | Labels, captions, units |
| `grey3` | #5F5F65 | Chevrons, dashes and quiet marks. Not for text, except the small line on the pad's Next key |
| `red` | #FF2A14 | The brand, the primary button, the current tab |
| `redText` | #FF5843 | Red words, such as today's date |
| `green` | #2FD67B | Done, goal met; ink on it is #05230F |
| `gold` | #E8B34A | Records only; the medal has its own golds in `BruutGold` |
| `blue`, `blueText` | #4AA3FF, #8EC6FF | Water only |
| `ink` | #0A0A0A | Words on red and on white |
| `chip` | #F2F2F3 at 8% | Quiet fill for chips and secondary buttons |
| `upChip`, `waterChip` | `green` 13%, `blue` 16% | The increase chip, water's quick adds |

`Sprint` (`DesignSystem/Sprint.swift`), `HomeOpen` and `LiftTile` are older kits with some of their own greys and
edges. They are still in use, so a screen may not match this table everywhere.

## Surfaces and sizes

Source: `DesignSystem/BruutKit.swift` (`BruutSurface`), `DesignSystem/BruutTokens.swift` (`BruutMetrics`, `BruutRadius`),
`DesignSystem/Sprint.swift` (`Space`).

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
- Tab header: the logo mark, a title at 19 / 17 semibold and a line at 15 medium `grey2`, then the avatar. On
  Progress and Health the line is hidden on the small phone.
- Page titles: 30 / 26 with −4% tracking in `PrgTitleBlock`; 28 with −1.1 tracking in `ProgressDetailPage`.

## Buttons and chips

Source: `DesignSystem/BruutButtons.swift`.

| Kind | Look | Use |
|---|---|---|
| Primary | Red capsule, ink capitals, 17 heavy, 0.12 em tracking, 56 tall (36 and 13 pt in a header) | Start, Resume, Finish |
| Secondary | 8% fill (`heroKey` on a hero), no outline, sentence case, 16 semibold, 48 tall | Other actions |
| Strong secondary | White at 14%, 17 bold | A page's main quiet action, such as Done |
| Tertiary | 15 medium `grey1` words with a chevron, 44 tall tap area | A link to another page |
| Chip | 8% fill, 14 semibold, 32 tall | Small choices; a picked one is white with ink words |
| Water chip | Blue at 16%, `blueText` words; picked is solid blue | Water's quick adds |

Primary and secondary buttons scale to 0.97 while pressed.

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
- A switch between a few choices is drawn one way everywhere (`SwitchTrack` in `DesignSystem/ProgressKit.swift`): a
  32 pt track with one white pick, ink words on it, sliding on `change`.

## Navigation bar

Source: `DesignSystem/Shell.swift` (`BottomNav`, `NavGlyph`, `NavEdgeFade`), `App/GymMaxxApp.swift` (`RootView`),
`Features/Train/LgrRest.swift` (`RestPill`).

- Four tabs: Home, Train, Progress, Health. Profile opens from the avatar.
- A floating capsule 58 tall with 7 of padding, 4 above the bottom safe area.
- The current tab is a red capsule, 44 tall, with a near-black icon and its name at 14 bold. The others are icons only,
  white at 90%, in a 50 × 44 target.
- Icons: a filled house, a horizontal barbell, three rising bars, a heart with a pulse cut out.
- System Liquid Glass tinted #1C1C20 at 82%, with a black 45% shadow, radius 6, 2 down. The tint is dense so that colour
  passing underneath does not glow through.
- Behind it the page fades towards its own colour, from 28 above the bar to past the home indicator.
- While a workout is under way and off screen, a round pill (58 / 52) sits left of the tabs, 10 / 8 away. It shows the rest
  countdown in a ring, then "Go" with the set number on white, or the lift and progress when no rest is running. It
  opens the workout.
- The bar and pill are hidden while the keyboard or the set pad is up.
- Tapping another tab opens it at its root, at the top. Tapping the current one goes back to its root, or to the top if
  already there.
- Page content ends with `clearsNav()`, which leaves the bar's height, its lift and a 20 gap.

## Pushed pages

Source: `DesignSystem/ProgressComponents.swift` (`ProgressDetailPage`, `progressRest`), `Features/Progress/PrgKit.swift`
(`PrgBackRow`, `PrgBackKey`, `PrgTitleBlock`), `Features/Home/HomeRound34.swift` (`HomeGlance.adjustment`).

- The back button is a 40 circle in `raised` with a `rim2` outline and a 44 target. A text action can sit at the right.
- `ProgressDetailPage` has a fixed bar, 61 tall (53 where the top safe area is 24 or less). Its hairline appears once the
  page scrolls, and the title moves into the bar at 17 semibold once it has scrolled away. Below the title come facts
  at 15 medium `grey1`, then content 16 apart.
- On `ProgressDetailPage` only, the space around the title is adjusted once, after the page settles, so that the nav's top
  edge and the home indicator do not cut through a line marked with `progressLine()`. The resulting gap stays between 8
  and 32.

## Home

Source: `Features/Home/HomeView.swift`, `HomeCardViews.swift`, `HomeLineup.swift`, `HomeQuietLine.swift`; the week strip is
`TrnDayStrip` in `Features/Train/TrnTab.swift`.

From the top:

1. Header: today's date, with the program and week or a greeting under it.
2. Week strip: seven day tiles with the letter above and the date below. The selected day has a 2 pt white ring, and
   today's date is `redText`. Selecting a day changes the card.
3. Day card, the hero: the day's name in Unbounded 40 / 34, a quiet line at its right such as "5 lifts · 29 min", then the
   lineup, a hairline, the focus line and the button.
4. Quiet line: steps, water and supplements on the page itself, with no card. It opens Health.
5. This week: weight lifted and workouts done, with a link to Progress.

The lineup shows each lift as an icon with its weight under it. Up to six lifts share the width equally; from seven the row
scrolls sideways. A circle (56, or 50 on the small phone and at six or more lifts) appears only for a state: a white
ring for the next lift, green when done, white while previewed; a record adds a medal. The lift under way shows a dot
per set in place of its weight, and a short bar joins a superset. The focus line reads the next lift in full. Tapping
another lift previews it there for 6 seconds.

A day with no lineup, such as a missed day, shows the coach's line and plain rows, up to six (three on the small phone when
there is a button) and then "+N more". With no program, the card offers programs and routines.

The button is a red Start, or Resume with the rest countdown. "Train anyway" and "See workout" are secondary.

## Train

Source: `Features/Train/TrainTab.swift`, `TrnTab.swift`, `TrnKit.swift`.

- With a program: a header with the program's name and week, the week strip on the page, then the selected day's card.
  Without one, the strip sits inside the card, and the card's top row opens the programs.
- The card is the hero, padded 20. With a program and lifts to show, it has the day's name in Unbounded 40 / 34 on one line
  (it may shrink to 60%), and the plate art (`TodayHeroBar`, 150 square) running 44 past the top right corner.
- Lifts are listed in full up to 11. From 12, the first five show with an "N more lifts" row that opens the rest in place.
- The button follows the list: red Start or Resume, or a secondary such as "Train anyway", "Train now", "See workout" or
  "View program".
- Below the card: Coming up, a notice when there is one, Your routines, Library.

## Progress

Source: `Features/Progress/ProgressTab.swift`, `PrgData.swift`.

With history, from the top: the 1M / 3M / All range, the Volume card, the Workouts card, Main lifts, Records, More. The range
drives the cards. Volume opens its own page and Workouts opens the calendar.

## Health

Source: `Features/Health/HealthTab.swift`, `StepsView.swift`, `Features/Water/WaterTrackerView.swift`.

From the top:

1. Water, the hero, at least 250 tall: today's amount in Unbounded 64 / 54, a line with the goal and what is left, eight
   segments, up to two quick adds, and the bottle at the right (104 / 84 wide). Segments and line turn green at the goal.
2. Steps: the count, a meter and what is left. Without access it has a Connect chip, which opens a page that explains
   Apple Health; the tab itself never asks for access.
3. Supplements.
4. Body weight: the latest entry as typed, the trend in words, and a trend chart once there are two days.
5. Measurements.
6. One row that opens Calculators.

Steps and Water are pushed pages with a Goal action at the top right, the title, then the content.

## Logging sets

Source: `Components/SetPad.swift` (`SetPad`, `SetPadRules`), `Features/Train/LoggerView.swift`, `Features/Train/LgrRest.swift`,
`Features/Train/LgrKit.swift` (`LgrLook`).

- The logger's gutter is 16, a set row 48, and its boxes and tick 36 with a corner of 10. The tick is what logs a set.
- One pad serves the logger, Calculators, Body weight and Measurements. From the top: the fields being typed, one line that
  the screen owns (in the logger, the plates or the effort choice), and the keys.

```
1  2  3  delete
4  5  6  step down
7  8  9  step up
.  0  hide  Next
```

- Keys are 56 / 50 tall, 8 / 6 apart, corner 16. Digits are Unbounded 24 on `key`; function keys are 17 semibold on `raised`.
  Next is white with ink words, and a small line can say where it goes.
- Fields are 62 / 54 tall, corner 14, with the value in Unbounded 26 / 22. The active one has a 2 pt white ring and a caret.
- In the logger the point shows only for a weight in kilograms; pounds and reps are whole. Body weight and Measurements
  always show it, and Calculators shows it for fields that take decimals.
- In the logger, Next goes from weight to reps, to the right side's reps on a one-side lift, then to the next open set.
  In a superset it goes to the partner lift's set first.
- Resting shows a bar at the foot: a 3 pt line that drains, the countdown in Unbounded 34, −15, +15 and Skip. With the pad up
  it folds to a line 34 tall. When rest ends it becomes a white "Go: set N" button; white, because red is kept for Start,
  Resume and Finish.

## Lift figures

Source: `DesignSystem/LiftFigures.swift`, `LiftFiguresData.swift`, `ExerciseArt.swift` (`LiftThumb`).

Every lift in the library has a drawn figure on a 24-unit grid, which `LiftFiguresTests` checks. `LiftThumb` shows it in a
40 tile: white at 94%, a 1 pt #2E2E32 edge, no fill, corner 28% of the size.
