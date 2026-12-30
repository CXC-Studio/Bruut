# BRUUT design spec

What the iPhone app looks like and how it behaves, checked against the source of build 30 (branch
`claude/nice-allen-m6ecnh`) by reading it. Its simulator screenshots were reviewed on 2026-12-23; the fixes made from
that review are described here and had not been compiled in Xcode when this was written. Each section names the files it
was read from. If this document and the code disagree, the code is right.

Paths are under `ios/GymMaxx/`. Sizes are points at the default text size. "Small" means a screen under 700 tall (the
iPhone SE); where two values are given as 20 / 16, the second is the small one.

## Colour

Source: `DesignSystem/BruutTokens.swift` (`BruutColor`, `BruutGold`).

| Token | Value | Use |
|---|---|---|
| `page` | #151515 | The page, on every screen, sheet and cover |
| `surface` | #202023 | Every container: cards, tiles, docked pads; no outline |
| `homePage`, `homeCard`, `hero` | `page`, `surface`, `surface` | Home's page, its day card, the one hero on a screen: names for the same two colours |
| `peekEdge` | White at 10% | Not used since build 33, when the days beside Home's card stopped showing |
| `homeTile` | #222224 | A day to come in Home's week strip |
| `heroKey`, `raised` | #2A2A2D | A key, chip or raised control on a container or on the page, pad function keys |
| `avatar` | #1B1B1D | The avatar's plate with no photo, on the page with a `rim2` ring |
| `track` | #2F2F33 | Unfilled meters and bars |
| `homeTrack` | #222224 | Unfilled meters where Home draws them, on its page, and the rest pill's ring on the nav's glass |
| `key` | #3C3C40 | Pad digits, the pad's active field, past weeks' bars |
| `pictureGround`, `pictureTile` | #09090A, #121213 | The ground and tiles of the pictures the app makes to share |
| `hair` | #BABABA at 10% | Hairlines between rows |
| `rim`, `rim2`, `rim3` | #D0D0D0 6%, #D9D9D9 13%, #DFDFDF 22% | Outlines: surface, key, small pill |
| `text` | #F2F2F3 | Text |
| `grey1` | #B3B3B8 | Secondary text, icons |
| `held` | #C8C8CC | On Home's card, a weight that held |
| `grey2` | #909096 | Labels, captions, units, a row's end chevron, a switch's knob when it is off |
| `grey3` | #5F5F65 | Some chevrons, dashes and quiet marks. Not for text, except the small line on the pad's white key |
| `red` | #FF2A14 | The brand, the primary button, the current tab, the name of the workout Home's Start opens |
| `redText` | #FF5843 | Red words, such as today's date |
| `green` | #2FD67B | Done, goal met, up on last time; ink on it is #05230F |
| `gold` | #E8B34A | Records only; the medal has its own golds in `BruutGold` |
| `blue`, `blueText` | #4AA3FF, #8EC6FF | Water only |
| `ink` | #0A0A0A | Words on red and on white |
| `chip` | #F2F2F3 at 8% | Quiet fill for chips and secondary buttons |
| `upChip`, `waterChip` | `green` 13%, `blue` 16% | The increase chip and logged rows, water's quick adds |
| `bestChip` | `gold` 15% | "Best" on Home's card |

One page and one container on the whole app: build 32 gave Home these greys, and on 2026-12-30 the owner asked for them
on every page (build 33). Each step up is lighter than what is under it: page, container, raised control, `key`; a
`track` is lighter than the container it is on. The lowest text is `grey2`: 5.7 to 1 on the page, 5.1 on a container and
4.5 on a raised control. On a `key` small words are `grey1` or lighter. The red title is 4.3 on Home's card
(`Build33GroundsTests`, `Build32ColoredTitleTests`).

Pictures made to share (the workout's story and square, a record, the week, the year, a badge) keep their near-black
ground: they leave the app. So do the dimming behind a moment (the 3-2-1, a badge earned) and the photo cropper.
The launch screen (`LaunchBlack` in `Resources/Launch.xcassets`) and the splash stand on `page`.

`Sprint` (`DesignSystem/Sprint.swift`), `HomeOpen`, `BoardPalette`, `Ahead`, `HealthLook` and `LiftTile` are older kits.
Their pages, cards, raised controls and tracks point at the tokens above; `Sprint.line` (#39393D) is their hairline and
outline. A few marks keep greys of their own.

## Surfaces and sizes

Source: `DesignSystem/BruutKit.swift` (`BruutSurface`), `DesignSystem/BruutTokens.swift` (`BruutMetrics`,
`BruutRadius`), `DesignSystem/Sprint.swift` (`Space`).

- Two fills: the page, and a container on it (radius 20, fill only). The one hero per screen is the same container at
  radius 28 with a 1 pt edge of #D0D0D0 at 7% and a 1 pt light along the top of white at 7.5%. No glow, gradient or shadow, and no card inside a card: groups
  within a card are rows with hairlines.
- The heroes are Home's day card and Health's water card.

| `BruutMetrics` | Phone / small |
|---|---|
| Page gutter | 20 / 16 |
| Card padding | 16 / 14 |
| Gap between cards | 10 / 9 |
| Page title | 30 / 26 |
| Card number | 22 / 20 |
| Week tile | 38 / 34, corner 30% of its side |
| Lift row | 44 / 44 |
| Avatar | 40 / 36 |

Spacing steps are 4, 8, 12, 16, 20, 24 and 32. The smallest tap target is 44.

## Type

Source: `DesignSystem/BruutTokens.swift` (`BruutFont`), `DesignSystem/BruutKit.swift` (`BruutEyebrow`, `BruutNumber`),
`Features/Progress/PrgKit.swift` (`PrgTitleBlock`, `PrgTabHeader`), `DesignSystem/ProgressComponents.swift`.

- Words are SF Pro (`BruutFont.text`) and follow Dynamic Type. Titles and numbers are Unbounded Bold (`BruutFont.wide`)
  and stop growing at 1.6 times. So do a few small words beside them (`BruutFont.capped`): Home's week strip, and a
  unit or a chip on its card.
- Usual word sizes: 17 header, 15 names and sentences, 13 captions, 11 small labels.
- A label over a number is sentence case, 13 medium, `grey2`. The set pad's field labels are still 11 semibold capitals
  with 0.88 tracking.
- A digit in Unbounded is always the same width, so a number that rolls does not shift what is beside it.
- Section heads (`BruutSectionHeader`) are 17 semibold with a link or a note at the right, 13 medium `grey2`.
- Tab header: the logo mark, a title at 19 / 17 semibold and a line at 15 medium `grey2`, then the avatar. On
  Progress and Health the title is the tab's name and the line is the date, which drops to 13 on the small phone.
- Page titles are 30 / 26 with −4% tracking (`BruutPageTitle`).
- Large Unbounded words are set tighter than the font through `Text.tight` (`Shared/HomeTileKit.swift`), which leaves the
  last letter untracked. Tracked whole, a word's box is narrower than its ink and the last letter loses its edge. The
  rest countdowns the system draws (Live Activity, widgets) can't use it.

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
  white pick inset 2, corner 8, and ink words on it. The words are 13 semibold and the tap area is 44 tall. The choices
  are equal columns until a word needs more; then it takes its width plus 6 a side and the others share the rest, so
  every word keeps one size (`SwitchFit`). If they are all too wide, they all shrink alike.
- An on/off switch is drawn (`BruutSwitchStyle`): 56 × 30 in a target 44 tall, white with an ink knob when on, `raised`
  with a `rim2` edge and a `grey2` knob when off. Only the switch takes the tap, and it plays the selection tick.
  VoiceOver gets a system switch in its place. Menus keep the system's check mark.
- A search field is one capsule everywhere (`BruutSearchField`, in `BruutKit.swift`): `raised`, 44 tall, with a clear
  key once there is something to clear.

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

- Three tabs: Home, Progress, Health. Profile opens from the avatar.
- A floating capsule 58 tall with 7 of padding, 4 above the bottom safe area.
- The current tab is a red capsule, 112 × 44, with a near-black icon and its name at 14 bold. The others are icons only,
  white at 90%, in a 52 × 44 target, 2 apart. The bar is 234 wide (`BottomNav.width`) whichever tab is
  current, so nothing in it moves but the red capsule, on `land`. The page changes at once.
- Icons: a filled house, three rising bars, a heart with a pulse cut out.
- System Liquid Glass tinted #18181C at 82%, as the rest pill beside it, with a black
  45% shadow, radius 6, 2 down. The tint is dense so that colour passing underneath does not glow through.
- Holding a tab shows its name large.
- Behind it the page fades towards its own colour (`ShellGround`), from 18 above the bar
  to past the home indicator. It is solid from 26 below the bar's top, so words resting there don't show beside the bar.
  A page with its own key docked at the foot (`docksKey()`) turns the fade off.
- With the page at its top, a section on Home, Progress or Health never rests half behind the bar (`NavFold`). Its
  head and first row are either readable above the bar, 8 clear of it, or the section starts where the fade is solid. On
  Home that holds for the day's numbers and This week too (`HomeRests`). The page is
  laid out in one pass (`NavFoldStack`) from the window's own safe areas: the bar's top is 716 down the page on a
  402 × 874 phone and 585 on a 375 × 667 one.
- A tab's page fades out over the 18 points under the status bar, only while it is scrolled (`statusFade`). A pushed
  page has its header there instead.
- While a workout is under way and off screen, a round pill (58 / 50) sits left of the tabs, 10 / 5 away, and
  the two are centred as one. It shows the rest countdown in a ring that drains without stopping, then "Go" with the set
  number on white, or the lift and progress when no rest is running. It opens the workout.
- The bar and pill are hidden while the keyboard or the set pad is up.
- Tapping another tab opens it at its root, at the top. Tapping the current one goes back to its root, or to the top if
  already there.
- Page content ends with `clearsNav()`, which leaves the bar's height, its lift and a 20 gap.

## Pushed pages

Source: `DesignSystem/BruutPageHeader.swift` (`BruutPageLayout`, `BruutPageHeader`, `BruutPageTitle`),
`Features/Progress/PrgKit.swift` (`PrgPage`, `PrgTitleBlock`), `Features/Health/HltPage.swift` (`HltRefreshPage`),
`Features/Profile/PrfKit.swift` (`PrfPage`), `Features/Train/TrnKit.swift` (`TrnPage`, `TrnHeaderBar`),
`DesignSystem/SwipeBack.swift`, `DesignSystem/ProgressComponents.swift` (`ProgressDetailPage`).

- Every pushed page has one top, so the back key and the title are at one place in the whole app.
- The back key is a 40 circle in `raised` with a `rim2` outline and a 44 target; the circle's edge is on the page's
  margin. At the right there can be a word (17 semibold, its last letter on the margin) or a round key like the back
  key's.
- The header is 50 tall under the status bar, a 44 row and 6 under it, and stays put. The title starts 12 below it.
- The title is Unbounded 30 / 26 with one line of facts under it, 15 medium `grey1`, the parts joined by dots. A title of
  several words wraps and keeps its size; one long word shrinks to its line.
- After 46 / 40 of scrolling, when the title is under the header, its words show there at 17 semibold.
- `PrgPage`, `PrfPage`, `TrnPage` and `ProgressDetailPage` (Badges) are the pages of Progress and Health, Profile, training
  and Badges on this one top. `HltRefreshPage` adds pull to refresh; Steps and Body weight use it.
- Save is in one place. A page that edits something has it as the word at the right of its header, grey until there is
  something to save (Measure) or saying what is missing when pressed (a new lift, the profile). A sheet, which has no
  header, has one key at its foot.
- A page with unsaved changes asks "Discard changes?" when you press Back, and does not swipe back.

## Home

Source: `Features/Home/HomeView.swift`, `HomeCardViews.swift`, `HomeLiftRows.swift`, `HomeLineup.swift`,
`HomeQuietLine.swift`, `HomeSections.swift` (the parts, their order and where they rest); the week strip is
`TrnDayStrip` in `Features/Train/TrnDayStrip.swift`, and Coming up, the notices, Your routines and Library are in
`Features/Train/TrainSections.swift`. Home is the one screen for today: what to lift, Start, and every way into training.

One margin (`gutter`, 20 or 16) holds every edge, and the spaces come from one grid (`HomeGrid` in
`DesignSystem/HomeLook.swift`), which has four sizes by the screen's height: 860 and up, 830, 700, and under 700. The
card's own margin is 24, 24, 20 and 16. The card's Start ends above the bar's fade on every iPhone, however many lifts
the day has. Below a card with six lifts, the most it lists folded, the day's numbers can still be read above the bar;
Coming up and what follows start wholly under it, until the page is scrolled.

From the top:

1. Header: today's date, with the program and week under it ("Push Pull Legs · week 3" and a small chevron), which opens
   the program's page, in a target 44 tall. With no program it is a greeting, plain words.
2. Week strip: seven day tiles with the letter above and the date below, the first and the last on the margins. Today is
   a solid white tile (green once it's done) and its date is `redText`. Another day selected has a 2 pt white edge; a
   missed day keeps its dashes, 2 pt and white. A record day has a medal on its corner. The edge moves at once for a tap
   and when the card settles after a swipe. Once a week, the first time Home is seen after
   the workout that completes the program's week, today's tile fills with green from its foot (a fade under Reduce
   Motion).
3. Day card, the hero, in the middle of the week's seven (below): the day's name in Unbounded 40 / 34, a quiet line at its right such as "5 lifts · 29 min", then
   the coach's line, a row for every lift and the button. The name is red only when the card's red key opens the workout
   it names: Start or Resume (`HomeCardRules.titleIsRed`). Any other day's is white, "Free day" over Start empty too.
4. The day's numbers, on the page itself with no card. Under a day's lifts they are one line from margin to margin,
   "2,310 steps", "24 oz water", "3 of 5 supplements", 15 pt with the numbers in white, in a target 44 tall. On a rest
   day, or one with no lifts, they are three equal columns, each a label, a number and a 4 pt bar, over a hairline; the
   numbers' row has one height whatever is in it, so the bars line up. Supplements are a dash with none added. Both open
   Health, and keep today's shape while another day is on the card.
5. Coming up: the program's next three workouts. A tap shows that day on the card, and the page goes back to
   its top. On a rest day it starts a workout later, since the card has the next one. A notice follows it when there is
   one ("Welcome back", "Wave 2 done").
6. This week: weight lifted ("55k lb lifted") and workouts done ("3 of 6 done"), with a link to Progress.
7. Your routines: each with its lifts and minutes, New routine, and a link to all of them.
8. Library: Programs, Exercises, Empty workout and Quick log. The last two aren't there while a workout is under way.

What these open is a page on Home's own stack, or the Quick log sheet. While a workout is under way the card stands over
the week strip, so Resume is first. The notices are read again each time Home shows.

A lift's row is 48 tall, 44 on a phone under 830 tall: its icon, 26 wide, its name over its sets, and at the right
today's weight in Unbounded 20 over a line of 13 pt with last time's best set, "last 160 × 5": the most reps at the
heaviest weight of the last workout with that lift. The names, the hairlines and the coach's words start 36 in
from the card's margin (`HomeGrid.names`).

- The weight went up: a green chip, "+5", and the weight in white. More reps at the same weight: "+1 rep".
- It held, weight and reps both: no chip, the weight and the icon are grey, and the line is the one word "same". The
  same weight for fewer reps held too, and its line is "last 95 × 10". An all-out set ("5+") counts only the reps it asks
  for.
- It came down: no chip, in white. Green is only for going up.
- No earlier sets of the lift: "first time". The first workout of all doesn't say it on every row.
- Body weight, a band and help from a machine: no line. A band is named by its level and a hold's sets are in seconds.

The chip is Home's own (`HomeRowChip`, 18 tall, 13 bold, a plus); the other pages' has an arrow (`BruutChip`). The card
never says which day the last time was.

The card has six places. Up to six lifts take one each. From seven, five show and the sixth place reads "2 more lifts",
which opens the rest inside the card and can fold them again, so Start stands in one place however long the day is.

Over the rows of a day that Start opens is the coach's line (`HomeCoachWords`), with Why at its right end when there is a
reason to show. It gives the reason and never a weight, which the rows have. The first of these that is true:

1. The engine's caution (`ProgramEngine.warning`): a setup that changed, a weight to repeat, the last miss, a first
   weight to feel out. It may take two lines, so a longer one is cut to its sentences that fit. "Unassigned machine. Log
   only." isn't one, since it would hold on any day with a cable; it is in Why.
2. "Lighter week. Keep sets easy."
3. "Bench goes up today.", or "2 lifts go up today." A rep gained counts. A name that doesn't fit, or could be another
   lift of the day, is "1 lift goes up today."
4. "Same weights as last time.", when every lift that can be compared held and none is a first.

Otherwise there is no line. Why opens a sheet with every lift's target and the reason for it. The small phone has no
room for the line, nor has a card whose name is so long that the quiet line went under it, nor the accessibility text
sizes; a day to come, done or under way doesn't have it. A lighter week is in the quiet line only where
the coach's line doesn't say it.

At the accessibility text sizes Start is 72 tall and stands over the lifts, right under the quiet line, with no coach's
line. A row's weight goes under its sets and grows to twice its size; its unit and chip stop at 1.6 times, as the week
strip's letters and dates do.

### The week's cards

Source: `Features/Home/HomePager.swift` (`HomePagerRules`, `HomePager`, `HomeCardPager`, `HomeStillCard`),
`NavFold.places` in `DesignSystem/Shell.swift`.

- Seven days, seven cards side by side, every day a stop, a rest day and a missed one too. They follow the finger; one
  swipe moves one day, and never leaves the week. It is the system's sideways scroll view, with the page's gutter as its
  margin and twice that between cards, so a day is as wide as the screen. It tells a swipe from a scroll, takes back a
  press that turns into a swipe, and bounces at Monday and Sunday.
- At rest there is one card, on the margins, and nothing of another day shows (build 33). The next one begins a margin
  past the screen's edge, 20 or 16, and comes in once a finger moves it: a card like any other, `homeCard` with all that
  is on it.
- No card changes size on the way. Each is as tall as its own day, whole from its title to the key at its foot, and the
  two are level at the top.
- The page under the cards goes from where it rests under the one card to where it rests under the other, in step with
  the finger, and a section the nav pushes down for one of the two goes there gradually. When the card settles there is
  nothing left to move. Between a short day and a longer one the longer card reaches past where the day's numbers begin:
  it slides over them, and they are never drawn on a card. The scroll view is as tall as the taller of the two, so a
  press on either is that card's, and after a tap across the week nothing is cut at its foot (`scrollClipDisabled`).
- The day changes when the card settles: the strip's edge, the selection haptic and what the keys do. A tap on a tile, or
  on a workout in Coming up, slides its card in at once on `travel`, however far; the newest tap wins.
- Only the card in the middle is there for VoiceOver, is what the logger grows out of, and plays a haptic. "2 more lifts"
  opened on it folds again when it leaves. A flick up or down on its title turns one day, says it ("Friday 11, planned,
  Pull, 6 lifts") and moves the focus to that day's title.
- While a workout is under way there is one card and no swipe. A tap on a tile fades another day in.
- Under Reduce Motion nothing follows the finger: a swipe of 48 or more, mostly sideways, fades the next day in when it
  ends (`HomeDaySwipe`). It is one card, which eases to the new day's height as
  what is on it fades.
- A day chosen is forgotten when the date changes, at midnight or on coming back to the app: Home opens on today.

### The other days

- The first workout: the rows without weights and with no line under where they would be. The coach's line is "Your first
  workout. Start light.", with no Why, and the first row's sets are "Pick a weight you could lift 15 times".
- A workout under way: the set you are on, Resume, and "Exercises", closed, which holds the same rows. The lift under way
  shows a dot per set under its weight, and a lift done has a green tick.
- A day done: every row has a green tick before its sets. A record's weight is gold with the "Best" medal chip, and its
  line says what it beat ("beat 225 × 5"). The others stand against the workout before, as on the day to do.
- Today at rest: "Rest", what is next at the title's right ("Pull tomorrow · 29 min"), that workout's first three lifts,
  in grey, and Train anyway.
- Another rest day of the week: the same with no button ("Push Monday · 55 min"). One already gone shows today's workout
  while it is still to do ("Push today · 55 min"), then the program's next.
- A missed day: "Not logged", which opens the calendar, over "No workout saved this day.", and nothing else. Days before
  the program began read "No workout".
- No program: "Free day", with Pick a program, Your routines and Quick log as rows, and "Start empty", which opens the page
  where you pick the lifts first. What the card offers isn't repeated under it: there is no Your routines section, and
  the Library is its Exercises row alone, under a hairline.
- Another day the program trains: its lifts and "6 lifts · 58 min", no date, since the week strip says which day it is,
  with "Train now" on the next one once today is done or a rest day, and "View program" on any other. Neither shows
  while a workout is under way.

The button is a red Start, or Resume with the rest countdown. "Train anyway", "Train now", "View program" and "See
workout" are secondary, 48 tall.

End workout in the logger silences alerts until the next Start, and nothing else (`NotificationPlanner.suppressAfterStop`).
Once it is saved the day is a finished day like any other, and the next has its Start. Until then the card stays, with
"See workout", which opens Save and Discard. A workout with one exercise ended goes on, so it keeps Resume.

## Training's pages

Source: `Features/Train/TrainView.swift` (`WorkoutPreview`), `ProgramPicker.swift`, `PlansView.swift`, `PlanEditor.swift`,
`ExerciseLibraryView.swift`, `TrnMoments.swift` (`TrnEmptyWorkout`), `TrnKit.swift`.

Training has no tab of its own since build 32. Its pages open from Home, on Home's stack:

- The workout's page: the name on the day's card, and whatever asks for today's plan (a widget, the shortcut, Progress
  before the first workout).
- A program's page: the header's line, the link beside Coming up, a workout there that is next week, and "View program".
- Programs, the exercise library and Empty workout: Library. Routines and the routine editor: Your routines.

A lift done with a dumbbell in each hand says "each hand" after its sets, on Home and on the workout's own page, because
its weight is for one hand (`Lift.eachHand`). A weight in a sentence reads "65 lb each hand" everywhere. Only a column's
head or the small word under a number is shorter: "LB EACH", "each".

The plan editor (`PlanEditor.swift`) and routines: the title is the plan's name, editable, with a pencil, at the
height of every other page's title; the facts line under it says how many lifts. "Hold a lift to move it" says how to
reorder. Each lift has a menu to swap it, join or split a superset, or remove it, and a routine keeps its supersets.

Programs has two switches, one for the kind and one for the days, both on the page's margins ("5+ days" is the last). A
program's page says its facts on one line: "Intermediate · 4 days a week · 65 min", or for the one you are on, "Your
program · wave 3 · 4 days · 60 min". A second line, in red, names equipment you don't have. The app says equipment,
never kit.

How to do a lift: the figure stands beside the muscles and your two numbers, and the setup and the steps don't repeat
each other. A lift of your own is named once, in its field.

The list that Swap opens leaves out the lifts already in the workout, the one going out among them
(`ExerciseLibrary.offered`); searching for one says it is already there. In the logger the list is a cover with
"Cancel" at its right.

## Progress

Source: `Features/Progress/ProgressTab.swift`, `PrgData.swift`, `PrgKit.swift`.

With history, from the top:

1. The 1M / 3M / All range, and one line under it that says where it starts, such as "Since Sep 23", with the year when it
   is another one. It drives every card but the strength figure. No range starts before the week of the first workout, so
   averages count only weeks since then; with no finished week the cards say "This week" in place of an average.
2. Strength, with a link to All lifts: one figure for the main lifts over the last 90 days ("+4%", green, or "Holding"),
   shown once a lift has two workouts, then a row for each main lift with its best set, a small chart, its estimated max
   and the change. The estimate is the lift's best, the number its own page opens on (`PrgLift.make`). It never lapses: a
   set from before the range carries its day ("225 × 5 · Dec 8"). "No set yet" means the log has none.
3. Records, with a link to all of them ("All records"): the newest three in the range. Opens Records.
4. Training: the Workouts card (count, this week against its goal, streak, bars), which opens History, then the Volume
   card, which opens its own page. The week is Home's count in Home's words, "3 of 6 done": days trained against the
   program's own days, or your weekly target with no program. Last week's recap uses the same goal for a week that was
   all on the program (`TrainingLog.recapTarget`). The streak is grey.
5. More: History, Muscles, Body weight, Time training, then Last week and Year in Iron when they have something to show.

The streak is the number of weeks in a row on the weekly target, `TrainingLog.summary(now:).streak`. Progress, History,
the profile, the receipt and the widgets all show that one number.

A lift's page: a medal and gold are for a session or a best that was saved as a record, and nothing else; another new
high is a larger white dot. A band is its level, "Band 3 × 10", with no estimated max and no volume. A goal can be set on
every main lift. A cable or machine lift with sets in the log and none on the machine picked for it says so, never "No
sets yet". All lifts shows each lift's best set of its last workout, "185 × 5", as Home's "last" does. On Volume only the
picked week is white, and All weeks scrolls sideways when a bar would be thinner than 8 pt, open on this week.

All lifts, Records, Library and Programs list their rows on the page, with no card. A lift's name is always written out,
on two lines when it needs them, and its set is never cut.

The calendar: a day picked in the month shows its workouts under the month, and the list below leaves them out ("Also in
December"). A workout is one row in both places, and a record is a small medal after its figures.

A finished workout is corrected on one page (`WorkoutEditPage.swift`), opened by Edit: when it started, its length, each
lift's sets with weight, reps and a Done tick, lifts added, moved or removed, and the note. Save is at the top right.
Delete workout is at the foot and asks first. Saving works the records out again. After a delete "Workout deleted · Undo"
stands at the foot of the page on top, for ten seconds from when the workout's page has closed: over the tabs, over the
home indicator in Profile, over the keys on Done (`WorkoutDeletedToast`). If Undo can't put it back it says so.

With no workouts there is one card, "Your progress starts with one workout", with "See today's workout", and a short
More.

Year in Iron stands on the page: the best month and day are white bars, the others `key`; the dots are green,
gold for a record day and `track` for a rest day, with nothing drawn before the first workout or after today (`YearInk`).
The share card's wordmark is red.

## Health

Source: `Features/Health/HealthTab.swift`, `HltSupplementCard.swift`, `StepsView.swift`, `BodyPage.swift`,
`MsrLogPage.swift`, `Features/Water/WaterTrackerView.swift`.

The header is "Health" with today's date under it. Then:

1. Water, the hero, at least 216 / 200 tall: today's amount in Unbounded 48 / 42, one line ("76 oz to go of 100", "Goal 100
   oz" before the first drink, "Goal met, 12 oz over"), up to two quick adds 44 tall, and the bottle at the right (76 / 68
   wide). The line turns green at the goal, which is met on the numbers as shown (`WaterUnit.reached`). With no goal the
   bottle fills against eight of your drink. The number rises with the bottle over 0.6 s.
2. Steps: the count, a meter and what is left. Without access it has a Connect chip, which opens a page that explains
   Apple Health, its keys clear of the nav; the tab itself never asks for access. The page ticks its rows only when steps
   came back. With none at all the card says "No steps came back"; "No reading today" is for a day alone.
3. Supplements, grouped by time of day, with "3 of 5" beside the title. One on its own is a single row that says when, with no head over it. When the
   dose and the time don't fit on one line they take a line each, without the dot. On its page This week is the week
   strip: letters above, and a tile that fills with emerald by how much was taken; today's is the white one.
4. Body weight: the latest entry as typed, the trend in words, and a trend chart once there are two days.
5. Measurements.
6. One row that opens Calculators.

Pull to refresh ends in the green tick only when Apple Health could be read; else it closes without one.

A supplement can be renamed and its dose changed at any time, and keeps its ticks. Deleting a supplement or a weigh-in from its
sheet asks first, as Delete workout does; a swipe on a row asks nothing. Either way "Creatine deleted · Undo" stands at the
page's foot for five seconds, as in Water.

The pages behind them:

- Steps: a Goal action at the top right and, under the title, where the count comes from ("Today · from Apple Health").
  Then the count against the goal and what is left, the week and awards. A streak reads "Met yesterday · 2 days in a
  row"; one day alone is not called a streak. Distances are in miles beside pounds and in
  kilometers beside kilograms. Averages leave today out, and a week or month under way is compared with as many days of the
  one before ("1,200 more a day than last week by this point"). A goal lowered after legs says so under the meter: "Legs
  yesterday. Goal is 5,500 until 7:12 PM." Nothing on the page is gold.
- Water: the amount against the goal, a row of glasses where the next empty one adds your drink, up to three sizes and
  Other, today's log (tap to edit, hold to delete), the last seven days and the settings.
- Body weight: the date of the latest weigh-in under the title, the number, the chart, then recent weigh-ins, each with
  the change on the one before. The page's key is "Log weight", and the pad is the whole screen on the small phone. The pad
  names the day over the time ("WHEN · DEC 2"), and a missed day is compared with the weigh-in before it. The chart counts
  back from today and its line ends on the last weigh-in's date; after two weeks without one the pace gives way to "last
  weighed Oct 20". Turning off Save to Apple Health stops the saving and keeps what was read from there.
- Measure: a row per part. An empty one shows "Last 15.7 in" in grey, and the pad shows the same number as a hint until
  something is typed. Leaving with something typed asks first. Under Add photo: "Stays on this phone. Not in your backup."
- A percent sign sits against its number at the number's size ("17.8%"). Other units stand apart, smaller.
  That holds in the boxes you type in, too.

## Calculators

Source: `Features/Calculators/CalcKit.swift` (`CalcPage`, `CalcResult`), `CalcPages.swift`, `CalcStrength.swift`,
`CalcHub.swift`.

- Eight: Maintenance, Protein, Macros, BMI, Body fat, FFMI, One-rep max and Strength score. The hub is a grid of tiles
  under "Rough estimates".
- A page leads with its result card, then the inputs. Maintenance, Protein and Macros lead with a range ("2,450–2,850
  kcal"), with the single figure second, in the caption. The number is Unbounded 38 / 32. For a lean bulk, Protein
  draws the low end of its range in grey, because the target is the top end.
- One-rep max names no formula: the caption gives the other estimate "by a second formula". Each weight's plates read
  "45 + 45 + 2.5 a side", as in the logger.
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
- A logged row is solid green and stays green, with dark numbers (build 31: no sweep and no tint).
- A record puts the gold medal beside the set number, with a dark halo so it reads on the green row (build 32; build 31
  drew it in dark ink). Under the row that set the lift's last record, for the rest of the workout, a line says what it
  beat: "New record · est. max 276, was 270", 13 pt with "New record" in gold (`RecordLine`, 30 tall, 44 to tap). It
  stands on the page under the green, never on it. A tap on the line, or on the set number, opens the record. The banner
  in the dock says the same thing, so it shows only when that line can't be read: scrolled out of the list, or another
  lift on screen (`RecordSeen`).
- The chips under the lift's name are the rest time, the bar and the plates. The plate dock has a "Plates you
  have" key, which turns it into the list of plates to tap on and off, then reads Done.
- The list moves by itself only after something you did, such as logging a set or opening a box, and not once you have
  scrolled. When the lift's name has scrolled away the header shows it in place of the workout's name, at every text
  size. The list never rests with a sliver of a line showing under the header.
- On the small phone the plate and dumbbell dock is shorter (its key is 50 tall, not 56), so the set after the one being
  loaded stays readable.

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

The pad's keys, its fields and the rest line end on the page's margins.

The receipt after Finish leads with three numbers at one size, the largest that fits (34 / 28 at most): minutes, sets
and weight. Share and Done sit at the foot; Done is the strong secondary. On the small phone at the accessibility text
sizes only Done is docked, and Share is at the receipt's end, so the numbers are on the first screen.
There the numbers also come before the record and the week, minutes and sets on one line and the weight under them, and
the words about the week move with its strip. A first workout's lifts stand in a row of circles from the left. The Share
page keeps the page's margin (20 / 16). The week is Home's strip, the same tiles from margin to margin, but its days are
not buttons.

## Onboarding

Source: `Features/Onboarding/OnboardingFlow.swift`, `HealthStepsAsk.swift`, `OnboardingPayoff.swift`,
`DesignSystem/OnboardKit.swift` (`ObGo`), `Features/Home/HomeCardStrip.swift`.

- Name, goal, experience, days, equipment, Apple Health (left out where the phone has none), then the first workout. A
  row of bars, 4 tall, counts the steps up to the last page, which has none.
- The first page says "Four questions, then your first workout." With no name typed its key reads "Continue without a
  name". There is no Skip.
- Continue is white and 56 tall, at one height on every step. Until a question is answered it is inert: an 8% fill with
  `grey2` words. The one time it moves is on the small phone, down 52 while an equipment choice is open, to give its
  chips room. The answers there are also closer, so two rows of chips are clear of the fade. On a taller phone Continue
  stays, and an open choice makes the answers shorter (64 to 50) and closer (8 to 4), so three rows of chips are clear.
- Apple Health has a white "Connect Apple Health" key and "Not now".
- The last page shows day one as Home's card, the program and the units, with a red Start and "Go to Home".
- The paywall (`PaywallView.swift`) is built but not shown while `Store.offersPro` is false.

## Profile

Source: `Features/Profile/ProfileView.swift`, `PrfPages.swift`, `PrfUnitsPage.swift`, `SettingsView.swift`,
`AppIconPicker.swift`.

One page of rows, each opening a full page:

- Your name and three numbers: workouts, streak and records.
- Training: Units, Weekly target, Workout, Equipment. In Equipment, a plate or a dumbbell you have is
  filled (white at 14%) with white words and a small check in its corner; one you don't have has a dashed `grey3` edge
  and `grey2` words. The picked bar is the one white thing on the page.
- Body: Height and weight, Measurements, Water, Calculators. Water is a page with the daily goal, the unit and your
  drink. The goal is one row: minus and plus, and a tap on the number types it.
- App: Apple Health, Notifications, Sounds and haptics, Appearance (nine app icons, earned by training).
- Your data: Export workouts, a page with three figures (workouts, sets, "CSV file"), a line on what is in the file, and
  an Export key. With no sets the key reads "Nothing to export yet".
- About: Privacy, Terms of use, Restore purchases.
- Erase all data, last and in red. It asks before it does anything, and says that Apple Health keeps its copy.
  The sheet is as tall as its words, with 24 between them and the keys.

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
- A widget works out its own day from what the app saved, with a timeline entry at every midnight for a week. The plan is
  the workout Start opens, whichever of the seven days it is, because only the app logs one; a day the program rests says
  "Rest" with the workout after it. The streak and the week follow the calendar, records, Battle and Milestone stay until
  something is logged, and the month starts again on the 1st. On the eighth day Today says it has no summary. A number
  that isn't known is a dash, never a zero.
- There are three controls (Start Workout, Log Water, Remove Water) and a Live Activity for the workout.
- The journal-only build (`BRUUT_LOG_ONLY`) has one small widget, "Workout log".

## Lift figures

Source: `DesignSystem/LiftFigures.swift`, `LiftFiguresData.swift`, `ExerciseArt.swift` (`LiftThumb`).

Every lift in the library has a drawn figure on a 24-unit grid, which `LiftFiguresTests` checks. `LiftThumb` shows it in
a 40 tile: white at 94%, a 1 pt `Sprint.line` edge, no fill, corner 28% of the size.
