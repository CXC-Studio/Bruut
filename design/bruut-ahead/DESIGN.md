# Bruut AHEAD style: design spec

Open `mockup.html` in a browser to see every screen in a phone frame. This file lists the values to build it in SwiftUI. Points below are for a 340 x 736 pt mockup screen; scale to the device.

## Look
- Background: flat black `#070708`. No glows.
- Training days: red wash from the top, about 580 pt tall, fading smoothly to black (eased gradient, no hard line). Top `#FF2A14`, through `#D61B0C`, `#920D08`, `#400707`, to transparent.
- Rest days: same wash in violet, top `#4A33FF`.
- Cards/tiles: `#151517`, corner radius 26, 1 pt inner stroke white at 6%.
- Primary button (only one per screen): white `#F4F4F5`, text `#0A0A0B`, height 56, fully rounded. Red stays the brand and the tab selector, never a button (`primary-button.jpg`).
- No lilac anywhere.
- Done: green `#2FD67B`. No lime anywhere. Water: blue `#4AA3FF` on `#1D2733`.
- Brand red: `#FF2A14` (logo, icon, wordmark off the wash). Replaces coral.
- State words on a wash are white (with a green mark); green words only on black or tiles.
- Grey text: `#B9B9BF` labels, `#8D8D94` captions.

## Type
- Titles and big numbers: Unbounded Bold, tracking about -3.5%.
- Everything else: Inter.
- Wordmark: "BRUUT" in the app's display font (SF Pro condensed, black weight, italic). On Home it is black `#0A0A0B` on the red, 32 pt, top left.

## Home: CE2, the workout card (`home.html`, `home-1.png` morning, `home-2.png` trained)
The owner chose CE2 from round 2 of the Home mockups (Dec 2026); it replaces the earlier Push day Home and its TestFlight changes. Points are the mockup's 393 x 852 pt screen; the app keeps its 16 pt gutter. Top to bottom:
1. BRUUT wordmark top left, avatar "S" top right.
2. One line: "Sun, Dec 6 · Good morning, Sam", Inter Medium 15, white 88%. 12 pt under it, the card.
3. **The workout card**: one `#151517` tile (radius 26, 1 pt white 6% inner line) on the red wash, 366 tall in the mockup, holding today:
   - Eyebrow at 22: caps, Inter Bold 10.5, 9% tracking, `#8D8D94`. "TODAY · 4TH OF 4": today's workout's place in the week (the days trained this week plus one, of the weekly target); past the target "TODAY · 5TH THIS WEEK". Trained: "TODAY · DONE 8:31 AM" (the last finish time today). Others: "LIGHTER WEEK · 4TH OF 4" (deload), "UNDER WAY · 4TH OF 4", "TODAY · REST DAY", "DAY ONE", "WELCOME BACK · 12 DAYS OFF".
   - Title: the day's short name ("Pull · deadlift" is "Pull"), Unbounded Bold 86, -5% tracking, line height 0.8, its box at 46. It fits beside the figure (about 60% of the card's inside): a slightly long name shrinks on one line (to 72% of the size); a longer one with two words or more wraps to two balanced lines as large as fit ("Press and / deadlift", "First / workout"); never under 26. It never runs into the figure.
   - Stats down the left from 140, 150 wide, hairlines between them (white 10% over the first, 7% between): "49 min", "5 exercises" (Unbounded 21, the word Inter Medium 14 `#8D8D94`, rows 46 tall), then the main lift alone ("Deadlift"), which takes its short words, then drops its leading words ("Bulgarian Split Squat" is "Split Squat"), never below two. Trained: a green "Trained" line (the green mark and Inter Bold 14 in `#2FD67B`), then rows 38 tall, Unbounded 19: "52 min", "17,790 lb", "1 record" (gold); the sets fill in for a missing one.
   - The dotted figure on the card's right half, from under the eyebrow to 6 over the week's hairline: the whole figure on a day that trains legs, the upper body on a day that doesn't; today's muscles lit. Tap opens the muscle map.
   - The week along the foot: a full-width hairline 74 from the bottom, then seven squares (30 x 34, r10, 6 apart; narrower on a narrow card) 54 from the bottom: green with a dark tick on a day trained, `#232327` with its white letter and a dot on a day the picked program trains that's still to come, white 5% with the letter at 42% otherwise; today a 2 pt white ring. On the right "3 of 4" (Unbounded 17; green once the target is met) over "this week" (Inter 11.5, `#8D8D94`). The days trained come from the log, the planned days from the program you picked (Train's week), the target from the weekly target (Train's and Progress's, lowered by rest days readiness asked for). No program: no planned days. The week opens the calendar.
   - The eyebrow, title and stats open today's lifts.
4. Steps and Water tiles side by side, 16 under the card, at their approved shape (Water with no "of 100 oz" line; the Steps walker upright on the lane, and at a low count the walked lane is his fading trail: see Widgets).
5. The slot, 18 under the tiles, ending 20 pt above the floating nav:
   - White "▶ Start Pull" when training is next ("▶ Resume" under way, "▶ Start Comeback"). Day one: "▶ Start" with a quiet "Pick a program" beside it.
   - Rest day (readiness asked for rest, or the program has no workout today and the week still reaches its target on the days it plans): the card says "Rest", then a grey "Next · tomorrow" line over the next workout's name, then the readiness and sleep when readiness asked; the figure is quiet; the slot is a quiet grey "Train anyway" (`#1D1D20`, 1 pt white 8% ring, `#E8E8EC` words). A day off the plan the week needs to catch up on is a training day.
   - **Once today is trained there is no button at all** (the owner's rule; `later-button-options.png` rule (a)): no white Start and no "Start another". When today set a record the slot holds the gold strip, "New record · Barbell Row" and "160 × 8" in gold on the tile colour with a gold 24% ring (it opens the records); with no record the slot is left out and the tiles close the screen (the card takes the room). A second workout starts from Train, whose trained hero keeps "Start another".
6. Bottom nav (below). With a workout under way its bar sits over the nav and the first screen ends 20 pt above the bar.

The first screen is fitted from the window and the nav's own sizes: the card takes what the top row, the tiles and the slot leave. On a short phone the card gives in this order: first the figure (it only ever takes what the stats leave, and the room under the stats goes first), then the title's size (86 down to 60), then the padding and the rows (rows 46 down to 30, 26 when trained), then the title again (down to 44); the gaps around the tiles drop to 12 on a phone with under 600 pt of room. On an iPhone SE everything fits above the nav with the button's 20 pt gap. No readiness card on Home; the weekly recap and "Bruut noticed" start below the screen's bottom edge and are reached by scrolling. No calories or protein anywhere.

## Bottom nav: expanding tab
- Floating frosted pill, centred, 20 pt above the bottom, 58 tall, fully rounded. Fill dark grey at 82% with blur, 1 pt white 9% stroke.
- Tabs: Home, Train, Progress, Health (heart icon). Profile opens from the avatar. No Eat tab.
- The current tab is a brand red `#FF2A14` pill (44 tall) with a black `#0A0A0B` icon and its name, Inter Bold 14 (5.2:1 on the red, like the wordmark on the wash; white would be 3.8:1). The heart's pulse line takes the pill's red. The others are grey `#7D7D84` icons only, 50 x 44.
- Same nav on every screen that shows it, identical in every file: four tabs, same order, icons and sizes. Pages opened from a tab (Water, Steps) keep that tab lit.

## Other screens in the mockup
Steps (tapped in), Water (tapped in), rest day Home (violet), workout preview, logging a set. Each uses the same one-line date header style, e.g. "Fri, Dec 4 · Steps".

## Water (top to bottom; `water-steps.html`)
- Blue wash from the top, 470 pt, `#1F6BFF` fading to black (same easing as the day washes). The only page besides Home with a wash: water is the one page with its own colour.
- Header, one line: back button 40 pt circle (black 30% on the wash) at 20, 56; "Fri, Dec 4 · Water" Inter Medium 14, white 86%, beside it at x 72. No separate title row. Scrolled: black behind the header and today's number on the right ("58 of 100 oz", Unbounded Bold 15 + Inter 12 grey).
1. Hero tile 308 x 314 (16 pt from edges, top 106), r26. The tile is the bottle's container.
   - Bottle on the tile's floor, 128 pt wide (5:12 box), left inset 8. Open glass bottle, no lid: heavy body, rounded shoulder, short neck, rolled lip drawn as a ring around the open mouth, etched scale on the right, thick base, soft floor shadow. Water `#174FA6` centre to `#4EA3F7` walls, darker toward the floor, a bright waterline ellipse. Water stays level with the world as the phone tilts.
   - Right column from x 150: number Unbounded Bold 64 (shrinks to fit at four digits), "of 100 oz" Inter Medium 15 `#B9B9BF`, then the maths, Inter Semibold 18: "**42 oz** to go." / "**62 oz** over.", a grey line under it ("That's 3½ of your 12 oz glasses."), and "LAST DRINK / 5:40 PM · 6 oz" at the bottom.
   - At the goal: "Goal reached" Inter Bold 15 green above the number. Past it: the bottle brims, runs over the lip and down the outside, and the card floods from the floor up behind the bottle and the words (25% of the card at 150%, 50% at 200%, full from 300%). Flood `#3B8FF0` to `#11387F`, light surface line `#B4DCFF`, tilts with the phone.
2. Quick add, 4 chips in a row (44 tall, `#1D1D20`, 8 pt gap): "+8 oz", "+16 oz", "+24 oz", "Other" (custom amount, either way).
3. Action row (56 tall): "−" circle 56 (takes 12 oz off the newest drinks, never below zero) and the one white button "Add 12 oz" (the usual glass, set in Water settings).
4. Undo slot under it: "Added 12 oz · Undo" pill for 5 s after any change; the slot keeps its height.
5. By hour (scrolls up from under the nav): label + "58 oz · 6 drinks". 24 bars `#4AA3FF` on slots blue 9%, the hour now dashed. Drag across: one haptic tick per bar, the bar turns white, the others dim to 30%, a callout above it ("2 PM / 12 oz", white `#F4F3F7`, r12). Under it one sentence of maths: "**An hour** since your last drink."
6. Today's drinks, one row per hour, 52 tall: hour stacked (PM / 5, Unbounded 19), a dot per drink (6–9 pt by size), the hour's oz (Unbounded 16) and drinks or time under it. A single drink has × to remove it; a group has a chevron that opens it into chips, 2 per row, 36 tall ("5:50 · 24 oz ×"). Newest 4 hours, then "Show N earlier hours · M drinks". 100 drinks = about 13 rows.
7. Last 7 days: the goal chart (green met, blue short, today dashed, goal a dashed line), scrubbed like Steps, then a row a day (date stacked, state word coloured, detail grey). Then Water settings.
8. Bottom nav (Home tab on).

## Steps (top to bottom; `water-steps.html`)
- No wash: flat black. White bars and the green "done" carry the page; a fourth wash hue would fight the green. No white button (nothing to add).
- Header as Water, back button `#1D1D20`.
1. Today's steps, Unbounded Bold 72, white; green `#2FD67B` once the goal is met.
2. The maths, Inter Semibold 18: "**2,588** short of 10,000." / "**Goal met.** **1,206** past 10,000." ("Goal met." in green).
3. Stats in one row like Home: "3.4 mi   6 floors   ▲ 640 vs usual" (numbers Unbounded 18, words Inter 13 grey; vs usual only with 4 weeks of history; no calories).
4. Chart row: "TODAY BY HOUR" label left, D / W / M / Y switch right (32 tall, current a white pill). While a finger is on the chart the switch steps aside for the callout.
5. Chart, full width minus 22 each side, 112 tall. Day: 24 bars, white `#F4F4F5` from 250 steps an hour, grey `#4A4A52` below, the hour now dashed, a dashed "250 an hour" line. Week: 7 bars 26 wide r8, green met, white short, today dashed, days to come empty slots, goal a dashed line labelled "10K". Month and Year the same language. Drag: haptic tick per bar (firmer on a goal-met or best bar), callout "4 – 5 PM / 910 steps", other bars 30%.
6. Insights, over a hairline, 3 columns: best hour or day, the goal streak (green when it includes today), awards (the 3 newest, newest first, as 40 pt spun-coin medals 43 apart; see "Badges: medals"). Columns are 0.9 : 0.8 : 1.45 so the coins fit; the coins sit 10 pt above the numbers' line. Each award keeps its family shape from `StepAwards.swift`: rosette with tails for big days, flame for perfect week and month, swallowtail banner for distance, octagon for lifetime. Its metal comes from its rung on the badge ladder, with platinum at the top: 15K, 20K and 30K days are bronze, silver and platinum; Perfect week silver, Perfect month platinum; Marathon week, Century month and Ultra week bronze, silver and platinum; 1M, 5M and 10M steps bronze, silver and platinum. Best day is a record, so it is gold. The mark is struck and centred on its ink ("K", "M" and "." are Unbounded Bold outlines, like the digits); the banner and rosette let the mark run 1.3× and 1.12× wider than their inscribed circle. A new award gets a 2 pt green ring, 48 across. Tap opens All badges.
7. Last 7 days, a row a day, 52 tall: weekday caps over date (Unbounded 19), the state as a coloured word ("Goal met" green, "2,588 to go" / "3,790 short" white, "Excused" grey), detail Inter 12 grey ("10,340 · 4.7 mi").
8. Step goal row, then the bottom nav (Home tab on).
- Week (and Month, Year): the chart row adds the period in one number, "THIS WEEK · A DAY / 8,912" (Unbounded 36) and "**2 of 5** days at 10,000 · ▲ 6% on last week". Today's steps stay on the scrolled header.

## Train: AD1, the card swipes (`train-tab.html` `?shot=AD1`; `train-tab-today.png`, `-past`, `-next`, `-trained`, `-rest`, `-states`)
The owner chose AD1 from round 2 of the Train mockups (Dec 2026); it replaces the week squares, the big title and the scrolling Train. Points are the mockup's 393 x 852 screen, 20 pt gutter (the app keeps its 16). One screen, no scrolling list under it. Top to bottom:
- The day's wash (red; violet when today is a rest day). Header as Home's line: "Sun, Dec 6 · Train", Inter Medium 15, white 88%, at 66; the avatar right (38 pt, black 26%, 1 pt white 12% ring). The avatar is top right on the tab only.
1. **Tool pills** at 102, 8 apart: Programs, Plans, Exercises, "+ Empty". 34 tall, black 26% on the wash, 1 pt white 8% ring, Inter Semibold 13.5. They open Programs, Plans, the library, and an empty workout. On the pages they open, the same row stays at the top with that page's pill lit white (`#F4F4F5`, dark words).
2. **Day initials** at 150, one row 30 tall spread across the gutter: one initial per day that has a card (Inter Bold 11.5, white 66%; today white) over a 6 pt dot: green on a day trained, white on today, a white ring on today's rest day, white 32% on a day to come. The day in view is a white pill (30 tall, Inter ExtraBold 11.5, 6% tracking, "TODAY" or "FRI 4", a small green dot inside when it was trained). A 1 x 18 white 22% divider sits between this week and next. Tap an initial to swipe to it.
3. **The day card**, one `#151517` tile (radius 26) 30 in from each screen edge, 338 tall in the mockup, paged horizontally: the cards either side peek 20 pt at the edges, 16 shorter and at 50%. Swipe it, or tap an initial. Which days have a card (`TrainDays`):
   - this week's days already trained (from the log), today always, then the days the program you picked trains (its `week`) for the rest of this week and all of next. No program: the trained days and today.
   - the program's days are counted, not dated: the next day to come takes the workout Start would open next (`TodayWorkout`), the one after the one after that (`ProgramEngine` one day on, or the waves' week and day one on), with today's maxes and memory.
   - Card faces, all with the caps eyebrow at 18 (Inter Bold 10.5, 9% tracking, `#8D8D94`), a right caps or chip, the title Unbounded Bold 40 (-4.5%) at 40, rows from 96 (44 tall, hairline white 6% between):
     - **Today, to do**: "SUN 6 · TODAY", right "WEEK 3 · 95%" (`#B9B9BF`; a program's week, the waves' percent of the top set) or "LIGHTER WEEK"; title the day's short name (`HomeName.short`); "49 min  16 sets" right of it (Unbounded 16 + Inter 12.5 grey); a row per lift: kit tile 30 (r9, `#1D1D20`), name Inter Semibold 14.5 over its scheme (12 grey: "3 sets · top set 3+", "4 × 8"), the weight Unbounded 16 with "LB"/"EACH" caps 9.5. Tap the card: the preview.
     - **A day trained** (past, or today once saved): "FRI 4 · 6:12 PM" (the finish time), a green "Trained" chip (24 tall, green 13%, disc 16, Inter Bold 12 green); the workout's name; stats under the title at 86 ("54 min  12,480 lb  1 record", the record count gold); rows from 114, 42 tall: a green disc, the lift over its scheme ("3 sets · top set", or "New record" in gold), and what was lifted, the top set "385 × 5" (gold with the gold plate on a record, "ea" for a pair). From the log (`WorkoutLog`, `LiftHistory`), never planned numbers.
     - **A day to come**: "MON 7 · LIGHTER WEEK" or "WED 9", right the week's percent or nothing; the day's name; its minutes and sets; its lifts with their targets as today's card.
     - **Rest day (today)**: "SAT 5 · TODAY", right a moon and "Recovery" when readiness asked for it; "Rest day"; one sentence at 94 (Inter Medium 13.5 `#B9B9BF`, the count white bold): "**3 of 4** this week. Pull tomorrow closes it."; then the week's days as rows: a green disc and "MON 30" grey caps, name, top set right (gold with a plate on a record) for days trained, a kit tile and white caps for the day to come.
   - Too many lifts for the card: rows tighten from 44 to 34, then the last row says "+ 2 more".
4. **The program tile**, 16 under the card, 118 tall in the mockup: caps "TRAINING MAX WAVES · WAVE 3" and "Change ›" (Inter Semibold 12.5 `#B9B9BF`) at the top; the four weeks as bars 8 tall, 6 apart (green done, `#F4F4F5` this week, `#2C2C31` to come; WEEK 1, WEEK 2, WEEK 3, LIGHTER under them, Inter Bold 9.5, the current white); one line at the foot, Inter Medium 13 grey with white bold numbers (`TrainProgramTile`):
   - The waves' heavy week: "Hit **385 × 3+** today: deadlift max goes **405 → 415**." (the top set is 95% of the training max; 3 reps or more on it raises the max at the end of the wave, +10 lower body, +5 upper: `ProgramMath.endWave`).
   - Other waves weeks: "Top set today: **345 × 5+** on a **405** deadlift max."; the lighter week: "**Lighter week.** Maxes go up when it's done."; after training on a heavy day, the result: "**Week 3 done.** Deadlift max: **405 → 415** next wave."
   - A program without waves: its name, then a bar per week of its block ("Week 2 of 5", the last labelled LIGHTER on a block) or, for a program that runs on, "Week 3 · 4 days a week"; the line: "Next: **Pull** on Wed." (the next day it trains).
   - Your own plan (no program): "MY PLAN", "Pick a program ›" in place of Change, the plan's name and "5 lifts · 16 sets"; the line "The same lifts each time, weights from your log."
   - Tap: Programs.
5. **The slot**, 56 tall, 20 over the nav. It always matches the card in view (`TrainSlot`; owner-approved as drawn):
   - White "▶ Start Pull" only when the card in view is today and today is not done (and not a rest day). Under way it reads "▶ Resume".
   - A past day never offers a start. A day to come gets no "Start early" while today is still to do.
   - Any card that is not actionable shows a **dark strip** (`#151517`, 1 pt white 8% ring, caps label, Inter 15 semibold words with grey detail): while today is still to do, "TODAY  Pull · not started" with a small white chip, "Today ›" on a past card or "‹ Today" on a day to come (tap: back to today); once today is done (or it's a rest day), "NEXT  Push · Mon · lighter week ›" (tap: swipes to that card; on that card itself the chevron goes).
   - After training today there is no Start (the same ruling as Home), on today's card or any other.
   - Today's rest day: a grey "▶ Train anyway · Pull" (`#1D1D20`, 1 pt white 10% ring, Inter 16 `#E8E8EC`), never the white button. It starts the next workout.
6. The nav (Train lit). With a workout under way its bar sits over the nav as everywhere.

The first screen fits above the nav on every phone: the card takes what the header, pills, initials, tile and slot leave; on a short phone the tile's foot line goes first, then the rows tighten.

## Workout preview (`train-pages.html` `?shot=preview`, `train-page-preview.png`; option A)
- The day card opened, on the red wash. Header: back top LEFT (40 circle, black 26%), "Sun, Dec 6 · Today"; Edit (opens the editor sheet) and Share (the routine share) as circles at the right, where the mockup's back was.
1. One card: the eyebrow and "WEEK 3 · 95%", the title, "49 min  16 sets"; then every lift as AD1's row, 52 tall, with a 28 pt link circle at the right that pairs it with its neighbour; a superset is a block on white 3.5% with "SUPERSET · REST 1:30 AFTER BOTH" caps and Break, A1/A2 tags and the 2 pt white 28% bracket; "+ Add a lift" ends the card ("from 107" grey right). Tap a row: the lift's history, records and how to.
2. Under the card, centred, Inter Medium 13.5 white 66% with white bold: "About **49 min**. Done by **5:35 PM**. Deadlift first." The minutes are `TrainPace.estimate`; "done by" is now plus those minutes (`TrainFinish`).
3. Start in the slot (white "▶ Start Pull"), then the nav. A program day that isn't edited here says so under the card.

## Plan editor (`?shot=editor`, `train-page-editor.png`)
- A sheet over Train (`#111113`, grabber), "Edit today" Inter Bold 17 and × (36 circle) top right of the sheet.
1. The same card: "SUN 6 · TODAY" and "HOLD TO DRAG", the name with a pencil (tap to rename), "5 lifts  16 sets" right. A row per lift, 58 tall: grip (≡), name over "sets of 8 · 155 lb" (or "top 385 × 3+"), a set stepper "− 3 +" (32 tall, `#232327`, Unbounded 15, 1 to 12) and the link circle. A superset is the preview's block with Break.
2. Swipe a row left for Swap and Remove (a workout keeps one lift). Hold to drag.
3. "+ Add a lift" ("from 107") ends the card. Grey under it: "Swipe a lift left to swap or remove it."
4. The slot: "Routine" (a grey pill, 132 wide, saves it as a plan) and "Save 5 lifts", the white button; under them "Start opens this plan, today and next time."

## Logger (`?shot=logger`, `logger-pad`, `logger-rest`; option A)
- Flat black. Header: minimise (⌄, 40 circle `#1D1D20`) top LEFT, then "Sun, Dec 6 · Pull · 12:48" (the clock live; tap opens the whole workout), Finish a grey pill (34 tall) at the right. No tab bar: **during a workout the nav pill becomes the lift switcher.**
1. **The lift card**, AD1's card holding the lift you're on: caps "LIFT 1 OF 5 · SET 2 OF 3", right "BEST 405 × 2" (`#B9B9BF`) and a 32 pt ••• circle (Targets, warm-ups, Swap, Skip for today, Move up/down); the name Unbounded 40, two lines rather than shrinking; one line at 88, Inter 13.5 grey with a white bold head: the target ("**90% today.** Last time 360 × 3, then 375 × 4."), while typing "**Typing the weight.** Was 365.", on the top set "**Top set.** 385 for as many as you can, 3 or more." Tap the name: history; tap the art (on its kit tile in the eyebrow row) for how to.
   - The table: SET · PREVIOUS · LB · REPS · ✓ caps (Inter Bold 10, 8% tracking, `#6D6D74`), columns 40 / flex / 78 / 58 / 44, 7 apart. Rows 56 tall, 6 apart, r16. Boxes 44 tall r12 `#232327`, Unbounded 19. The set number Unbounded 16 on a 44 square: white with dark ink on the set the slot logs.
   - The set you're on: the row white 5% with a 1 pt white 13% ring. The box being typed: 2 pt white ring and caret. Done: the row green 7%, boxes lose their fill, numbers white 62%, the check tile green 18% with a green tick. Record: row gold 13%, numbers gold, the gold plate on a gold 22% tile, and the row stays gold.
   - Warm-ups fold above set 1, drop sets indent under their set, swipe a set left to remove, hold and drag onto the set above for a drop set (as before).
   - The footer: "+ Add set", "+ Warm-up", and "Swap" at the right, 34 tall grey pills.
   - A superset keeps its partner's card open under it, with the A1 / A2 switch.
2. **The tile** under the card, filling to 14 over the slot:
   - Idle: "PLATES · A SIDE" and a "BAR 45" tag; one side of the bar drawn and "45 + 45 + 45 + 25" Unbounded 18 (tap: the plate loader; dumbbells open the rack here); a hairline; "UP NEXT" and the next lift as AD1's row.
   - Resting: the verdict on the last set ("▲ 5 lb **over** last time · set 2, 365 × 3"); "REST" and the time Unbounded 34, "next · set 3 · 385 × 3+" under it, −15 / +15 / Skip keys (40 tall, white 8%, r12) right, a 4 pt drain line; "Up next · **Barbell Row** 4 × 8 · 155 lb" at the foot. Rest starts itself when a set is logged.
   - Record: the verdict line becomes the gold plate, "New record" gold and "160 × 8 · was 155 × 8", tap for the record.
   - Effort (RPE), with Log effort on in Settings, sits in the tile under the verdict.
3. **The slot**: white "Log set 2 · 365 lb × 3", 56 tall, left aligned, this lift's sets as a ring round a check at the right. Then "Next: Barbell Row" once a lift is done, and "Finish workout" once every set is in.
4. **The lift switcher** in the nav's place (58 tall frosted pill): a 46 x 44 key per lift (r14) with its kit glyph and a 3 pt progress line along its foot (green with the sets done); the lift you're on `#2A2A2F` with a 2 pt white ring; a finished lift's glyph green; "+" adds a lift. Tap to jump, hold and drag to reorder. On a phone with many lifts it scrolls sideways.
- **Number pad**: tap a box and the pad rises over the slot and the switcher, on a tile from 12 in: the plates on top ("45 + 45 + 45 + 25 A SIDE", "At 370: + 2.5 a side"), then 4 x 4 keys 50 tall, 6 apart: digits Unbounded 22 on `#26262A`; −5 / +5 (Lighter / Heavier on dumbbells), Previous, hide ⌄, ⌫ on `#1B1B1E`; the go key white, "Next", then "Log ✓" on the set's last box.
- Minimise puts the logger away to the workout bar over the nav; Finish asks (Finish and save, Discard, Keep going) unless every set is in.

## Record (`?shot=record`, `train-page-record.png`)
- The page dims to black 90%; the gold plate (the app's spun gold coin) drops in with "160 / LB × 8"; under it on black 90% r20 with a gold 20% ring: "HEAVIEST YET" gold caps, the lift Unbounded 24, "**5 lb** over your best of 155 × 8." The row stays gold; the tile shows the record line and the rest; Log set 3 stays in the slot.

## Workout done (`?shot=done`, `train-page-done.png`)
- The red wash again. Header: "Sun, Dec 6 · Pull", Share as a circle at the right (no back: Done closes it).
1. The day card turned to Trained, exactly as Train will show it: "SUN 6 · 8:31 AM" and the Trained chip, the name, "52 min  17,790 lb  1 record", a row per lift with what was lifted (gold on a record). A short session says "Saved" in place of the chip.
2. The record tile: the gold plate 56, "NEW RECORD" gold caps, "Barbell Row **160 × 8** · was 155 × 8", chevron; tap opens it.
3. The program tile, the week just done marked green: "**Week 3 done.** 1,240 lb more than last Pull." (against the last workout with the same name, from the log), or for a plan "**Saved.** 1,240 lb more than last time."
4. Scrolling below: muscles worked, badges, the week, next time's weights, where it saved, as before.
5. The slot: "✓ Done", white. The nav place shows the workout's lifts, all green.

## Empty workout (`?shot=empty`, `train-page-empty.png`)
- The logger before its first lift: header "Sun, Dec 6 · Workout · 0:42", the card "FIRST LIFT" / "NOTHING LOGGED YET", "Just the bar" Unbounded 40, the bare bar drawn, "Add your first lift, then the rest as you go. The workout is named after what you train." and three pills: Search lifts, Barbell, Dumbbell.
- "OR START FROM": today's plan, your saved plans and the last workouts, each with "Use" (a 34 grey pill).
- The slot: "+ Add first lift", white. The switcher holds only "+".

## Plans (`?shot=plans`, `train-page-plans.png`): new
- Red wash, back top left, "Sun, Dec 6 · Plans", the tool pills with Plans lit.
1. "YOUR PLANS · 3" and "HOLD TO EDIT": a row per saved plan (`SavedRoutines`): kit tile, name over "6 lifts · 45 min · last Nov 12" (the last time a workout of that name is in the log), "▶ Start" pill. Hold: Edit, Delete.
2. "REPEAT A RECENT WORKOUT": the last workouts (`PastWorkout.recent`): a green disc, "FRI 4" caps, the name (a gold plate when it set a record) over "54 min · 12,480 lb", "Repeat" pill.
3. The slot: a grey "+ New plan" (no white button on this page): it opens the editor on an empty plan, saved as a plan.

## Exercise library (`?shot=library`, `train-page-library.png`)
- Red wash, back top left, "Sun, Dec 6 · Exercises", the tool pills with Exercises lit. Search, 44 tall black 26% capsule, "Search 107 lifts or a muscle"; muscle chips (All, Chest, Back, Shoulders, Arms, Legs, Core; on is white), then the kit and station chips as before.
- One card per muscle: "BACK · 16 LIFTS" and "YOUR BEST"; rows 50 tall: kit tile, name over its kit ("Dumbbells · a pair"), and your best set from this phone ("385 × 5" Unbounded 14, gold with a plate when it was set in the last week, over the day it was done) or a chevron. Searching and Swap work as before.

## How-to (`?shot=howto`, `train-page-howto.png`)
- Black, back top left, "Sun, Dec 6 · How to", a "History" pill (chart glyph) at the right; the nav (Train lit).
1. The lift card: kit and setup caps ("BARBELL · FROM THE FLOOR"), the name Unbounded 40, "**Hamstrings, glutes and lower back**, with quads, upper back…", "YOUR BEST / TODAY" caps over "405 × 2  385 × 5" (Unbounded 17), the halftone figure on the right with its muscles lit.
2. Section cards in the same row style: "SETUP" with its kit note right, numbered rows (number Unbounded 13 grey, text Inter 15 white 88%), "HOW TO DO IT · 4 STEPS", then cues, mistakes, safety, swaps and the source below. All text `LiftHowToData`, word for word.

## Programs (`?shot=programs`, `train-page-programs.png`)
- Red wash, back top left, "Sun, Dec 6 · Programs", the tool pills with Programs lit.
1. Your program tile on top, the one from Train ("Yours ›" in place of Change; tap: its page).
2. Grey pills on the wash: "Check your maxes" (waves only), "Use my own plan".
3. "MORE PROGRAMS · 7" and the days filter ("ALL DAYS ▾"), one card: rows 58: name Inter Semibold 16 over who it's for (12.5 grey), days right ("4" Unbounded 20 + "DAYS" caps) over minutes, chevron. Kit fit first; a program your kit can't run says so in amber.

## Program (`?shot=program`, `train-page-program.png`)
- Red wash, back top left, "Sun, Dec 6 · Program".
1. The program card: "INTERMEDIATE · 4-WEEK WAVES" and "WAVE 3", the name Unbounded 40 on two lines, the blurb (Inter 15 white 88%), the wave bars (waves) and "**4 days** a week · 60 min  ✓ Fits your kit".
2. "THE WEEK" card ("WEEK 3 · 95%"): a row a day, Monday first: day caps, the day's name, its top set ("Bench Press · top 220 × 3+"), a green disc on a day trained this week, "TODAY" on today; rest days grey.
3. Grey pills: "Your maxes", "How it moves", "Own plan".
4. The slot on the program you're on: a dark strip, green disc "**On it** · week 3 of 4" and a grey "Restart from day 1" pill inside it; Restart asks first ("Restart Training Max Waves from day 1? Your maxes and log stay."). On any other program: "Start program", the white button, with "Replaces **Training Max Waves** from your next workout. Your log stays as it is." over it.

## Back, close and minimise
The page mockups draw the back control top right in the avatar's circle; the owner rejected that. Back, close and minimise go top LEFT, the standard iOS place, on every page; the avatar stays top right on the Train tab only. The edge swipe back works on every pushed page.

## Health (top to bottom; `health.html`)
- No wash: flat black, on the tab and on every page behind it except Water. Readiness carries the colour (green Ready, amber Hold or Back off). A wash would either fight that word or repeat it, and it must not echo Water's blue or the red and violet days.
- Header as Train: "Fri, Dec 4 · Health" at 22, 67, avatar right (36 pt, `#1D1D20` on black). No back.
1. Readiness, the hero. The score Unbounded Bold 96 at 17, 98 (tracking -6%). Right of it, from x 172: "READINESS ›" caps 11, the band word Inter ExtraBold 24 in its colour ("Ready" green `#2FD67B`, "Hold" / "Back off" amber `#FFB340`), then "▲ 6 on yesterday" Inter 13 grey. Tap opens Readiness.
2. The gauge at y 212: 32 segments across 296 pt, 5.2 wide, 16 tall, r2.5. The band the score is in is lit in its colour (92%); the other bands are white 13%. A white needle 5 x 30 at the score with a 2.5 pt black ring. Under it the band names, Inter Bold 9.5 caps: BACK OFF at 0, HOLD at 50, READY at 70; the current one coloured. Never a ring: a score is not progress. Same 70 / 50 thresholds as `ReadinessBand`.
3. The sentence, Inter Semibold 18: "**Push Day** runs as written." (Hold: "**Push Day** keeps its weights, one set lighter." Back off: "**Swap to a technique day.**").
4. Stats row like Home: "7:24 sleep · 64 HRV · 58 resting HR".
5. Home's steps and water tiles, identical to Home item 6 (same tile, chip, numbers, 20 segments, `+8 oz`). Tapping opens Steps and Water as designed.
6. One tile, three rows 52 tall (glyph tile 34, name Inter Semibold 15 over a grey line, the number right):
   - Body: "▼ 0.6 lb a week", "184.2 LB", and a 32 pt + circle (white 8%) that opens the log sheet.
   - Supplements: "Caffeine next", "3 of 5" Unbounded 15 over five 7 pt dots (green taken, grey ring not yet), chevron.
   - Labs: "Nov 18 · 8 markers", "2 high" Inter Bold 13 amber (or "All in range" grey), chevron.
7. Scrolling: sleep (two weeks against the 8 h line), "From Apple Health · stays on this phone". A deload suggestion, when it comes, sits above the hero. No white button on the tab.
- No readiness yet: the hero says "No reading yet" in grey with why and "Connect Apple Health" as a grey pill; never a number.

## Readiness (`health.html`)
- Pushed from the hero. Header back `#1D1D20`, "Fri, Dec 4 · Readiness".
1. Score 96 and the band word as on the tab; under the word "▲ 6 on yesterday" and "7-day average 73" (13, grey, numbers white). The same gauge at 212.
2. "**Run Push Day** as written." 18, then the why in grey 13: "Sleep and HRV are inside your normal. Breathing is a touch high, but one reading never changes the plan."
3. LAST NIGHT, "vs your 30-day normal" right. A row each, 50 tall: glyph tile 30, name over "Normal 6:50 – 7:40" (11.5 grey), a 52 pt range bar (track `#26262A`, your normal white 34%, the value a 9 pt dot: white inside, amber outside), the value Unbounded 16 with its unit caps, the change under it: "▲ 9 min" green when it is the better way, "Above normal" amber when outside. Order: Sleep, HRV, Resting HR, Breathing.
4. THIS WEEK: Train's 36 pt squares with the score inside (Unbounded 13), green or amber at 14% with the number in the colour, today ringed white, days to come faint.
5. Scrolling: sleep score, "Guidance from your sleep, HRV and resting heart rate. Not a diagnosis."

## Body (`health.html`)
- Header back, "Fri, Dec 4 · Body", a "?" circle right (what trend weight means).
1. Trend weight Unbounded 72 ("184.2", "lb" Inter 20 grey).
2. "**Down 0.6 lb** a week. **6.2 lb** to 178." The rate is green only when it heads toward the goal; otherwise white. Nothing is ever red.
3. Stats: "−2.5 lb in 30 days · −6.8 lb in 90 days".
4. "Log weight", the one white button (scale glyph).
5. TREND · 3 MONTHS with a 1M / 3M / 6M / 1Y / All switch right. Chart 88 tall: each weigh-in a 2 pt grey dot, the trend a white `#F4F4F5` line 2.8, today's end a 4 pt white dot, the goal a dashed white 42% line labelled "Goal 178" (only when it is near the data), faint 180 / 185 / 190 rules. Drag: one tick per day, a white rule, the day's weigh-in a 5 pt white dot, the other dots 35%, callout "Tue, Nov 10 · trend 185.6 / 186.4 lb". The switch steps aside for the callout.
6. MEASUREMENTS · NOV 29 and "+ Log tape" right. Tiles 2 x 2, 60 tall r20: name, the change right ("▼ 0.5", always white: a bigger arm and a smaller waist are both up to you), the value Unbounded 18 with "in" or "%", a 46 pt sparkline. Pairs read "15.3 · 15.4" (left · right) and drop the sparkline. Tap a tile for its history.
7. Scrolling: the five newest weigh-ins (tap to edit, hold to delete, Show all), Save to Apple Health.

## Log sheet (`health.html`)
- A sheet from y 54, `#111113`, top corners 34, grabber; the page behind at black 62%. Status bar stays white. No nav.
- Top row: "Log" Inter Bold 17, a Weight / Measurements switch, × 36 pt right.
- The number Unbounded 84, left-aligned, "lb" 22 grey, a white caret while typing. It opens on the last weight; the first digit replaces it.
- The maths under it, 17: "**0.8 lb** down since yesterday." and grey "Last 184.6 · Thu, 7:38 AM. Type to replace." Out of range: the number and the line turn amber and Save is off.
- Nudges: −1, −0.1, +0.1, +1 as Water's chips (44 tall).
- When row between hairlines: "When · Today, 7:42 AM ›".
- The pad: 3 x 4, keys 48 tall, 6 apart, digits Unbounded 22 on `#26262A`; "." and ⌫ on `#1B1B1E`.
- "Save 183.8 lb", the one white button; "Saved to Apple Health too" 11 grey under it.
- Measurements uses the same sheet and pad a field at a time (body fat, neck, shoulders, chest, arms, forearms, waist, hips, thighs, calves; left and right linkable), with the figure showing where to measure. Goal weight and edit use it too.

## Supplements (`health.html`)
- Header back, "Fri, Dec 4 · Supplements", + circle right (add one).
1. "3 of 5" Unbounded 64.
2. "**2 to go:** caffeine before training, magnesium tonight." ("**All taken.**" green when done.)
3. The week as Train's squares, 26 pt, Monday first: green with a dark tick when every dose was taken, filled from the floor in green 32% by the share taken, today ringed white, days to come faint. "22 of 25 / this week" beside it.
4. One tile, TODAY'S STACK: a row each, 50 tall, in the day's order (morning, before training, night, any time): pill tile 30, name over "5 g · Morning", the evidence tag ("Strong", "Some", "Weak"; Bruut's read of the research, never advice; none if unknown), the check tile 36 r11: green with a dark tick once taken, white 8% with a grey tick before. Tap the check to tick; tap the row to edit (name, dose, when; delete). "+ Add supplement" ends the tile.
5. Scrolling: the evidence guide (graded, "I take this" adds one). No white button.

## Labs (`health.html`)
- Header back, "Fri, Dec 4 · Labs", + circle right: add a panel from a PDF, a photo of a paper report, or Apple Health. Read on the phone; every value is checked before "Save 8 markers" (that sheet's one white button).
1. "6 of 8" Unbounded 64, then "in range. **2 high:** CK and creatinine." ("2 high:" amber). "All 8 in range." when clean.
2. One grey line of advice, 13: why they are high and what to do before the next draw.
3. The panel on one tile: "NOV 18 · QUEST" caps and "✓ Read on this phone" right. A row per marker, 37 tall, out of range first: name Inter Semibold 13.5 with an amber "HIGH" / "LOW" tag (amber 16%), a 50 pt range bar (the printed range white 34%, the dot white inside, amber outside), the value Unbounded 14.5 (amber when out) and the unit 10.5 grey.
4. Tap a marker: it across your panels (the range a band, the values a white line, points amber outside). Scrolling: "Bruut explains. Your doctor interprets.", Delete this panel.

## Profile (`health.html`)
- Opens from the avatar on any tab as one full screen. Flat black, no nav. Header "Fri, Dec 4 · Profile" at 22, 67; × 40 pt `#1D1D20` at the right, exactly where the avatar was.
1. The photo, 80 pt circle at 22, 100 (the monogram plate when there is none: initial Unbounded 32 on dark grey with a faint inner ring). A 28 pt white disc with a photo glyph on its corner: tap to pick from the photo library (no camera), then crop.
2. The name Unbounded 36 at x 118, "Lifting with Bruut / since Oct 2026" Inter 13 grey under it.
3. Stats row: "38 workouts · 9 records · 6 week streak" (records gold).
4. Three short groups, tiles r22, rows 42 tall: glyph tile 28, name Inter Semibold 14.5, the value grey right, chevron.
   - Equipment (45 lb bar · 7 plates), Units (lb · in · oz), Goals (4 a week · 10K · 100 oz), Workout (rest timer, auto-start, countdown, warm-ups, RPE, strength levels, sounds and haptics).
   - Coach voice (Plain / Raw), App icon (the icon's 22 pt thumb and name), Notifications (5 on).
   - Apple Health (On), Your data (Export CSV, Erase all data), Bruut Pro (7 days free), About (version, privacy).
- No white button. Records, badges, the heatmap, maxes and recaps live on Progress, not here.

## App icon (`health.html`)
- Pushed from Profile. Header back, "Fri, Dec 4 · App icon".
1. The carousel: each icon on a drawn phone 250 wide (grey body, black screen with a faint top light, island, 9:41), the icon at its real 60 pt in the middle of a 3 x 3 home grid of faint tiles, "Bruut" under it. The neighbours peek at both edges at 90% and 45%. The phone fades into a hairline at y 398. Swipe: it snaps with a tick.
2. Dots under it, the current one a white 18 pt pill.
3. The name Unbounded 48, its one line Inter 15 grey ("Gold is for records. You know the rule.").
4. Over a hairline, the state: locked, the maths ("**1 more record** and it's yours." with the count in gold for Gold, white for the workout icons), a 10 segment bar, "9 of 10 records. The newest was tonight: …". Earned and not in use: the one white button "Use Blackout". In use: "In use" green.
5. Footer, 12.5 grey: "Earn new icons by training. They're never for sale."

## Progress (top to bottom; `progress.html`)
- A main tab, so it wears the day's wash like Home and Train (red on a training day, violet on a rest day). Every page behind it is flat black: gold, green and the dot body carry those pages.
- The pattern on every Progress page: a huge numeral (Unbounded Bold 112, tracking -6%), the noun beside it (Unbounded 24) and its state under the noun as a coloured word (Inter Bold 15). Gap between numeral and noun 12% of the numeral's size, noun top at 29% of it.
- Header as Train: "Fri, Dec 4 · Progress" at 22, 67; avatar right. Scrolled: black behind it, "11 weeks on target" on the right.
1. Hero: the streak, "11" + "weeks" + "on target" (white, after a 16 pt green tick disc: it sits on the wash). Under it the maths, Inter Semibold 18: "**3 of 4** this week. One more by Sunday makes it 12."
2. Twelve weeks, oldest left: a column per week, 18 wide, of 4 bars 7 tall (3 apart, r2.5), one per workout of the target, green when done; this week's still-to-come bars dashed white. "Sep 14" left and "This week" right, 11 pt.
3. Stats row as Home: "44 workouts · 9 records · ▲6% stronger" (records gold), 13 pt gaps.
4. Estimated maxes, one tile, 2 × 2 cells split by hairlines: the four main lifts (Bench Press, Back Squat, Deadlift, Overhead Press). Name 12.5 grey, the max Unbounded 28 + "LB", "▲ 18 lb" green (over 90 days, said in the tile's label), a 50 × 22 white-white line of the 90 days ending in a white dot. A cell opens the lift. "All lifts ›" opens the lift list.
5. Scrolling: the doors (below), then the nav (Progress on).
- Doors, in this order, nothing else on the tab:
  - Calendar tile, 164 tall: "19" Unbounded 44, "workouts in 5 weeks", "5 record days" gold; the last 5 weeks as 18 pt squares (r5) on the right with weekday letters.
  - Records, Badges, Muscles: three tiles in a row, 136 tall. Title + chevron, a picture of what is behind (the gold plate 56; the newest medal, 48 (today The 100s in platinum), with two earned ones fanned behind at 32; this week's dot body, chest up), the count (9 plates in gold, 14 of 32, 82 sets).
  - Monthly recap tile: "November" Unbounded 24, "**17 workouts** · ▲ 1 on October", four week bars (the latest white).
  - Year in Iron row, 66 tall: a "2026" tile, "Your year, page by page. Opens Dec 26." It opens the pages when the year is ready.

## Calendar (`progress.html`)
- Black. Header with back: "Fri, Dec 4 · Calendar".
1. The month, Unbounded Bold 34, ‹ › as 36 pt circles at the right. A sideways swipe also pages.
2. The month in one stats row: "17 workouts · 331k lb · 4 records" (records gold).
3. Weekday letters, then the month's squares, 32 pt, r11, 5 pt row gap, the number inside (Inter 12.5). Trained: green with a dark number. Record day: gold. Rest: white 4.5% with a grey number. Today: a 2 pt white ring inside. Picked: a white ring outside (black 2 pt gap, then 2 pt white). Planned: black with a white dot. One green for every trained day: the current app's three greens by volume become one green.
4. The picked day's state as a word: the gold plate 20 and "New record" gold (or "Trained" green, "Rest day" grey), then "· Fri, Nov 13".
5. The day's workout on a tile: name Unbounded 19, "6:31 – 7:22 PM · 51 min" right, a row per lift (tile, name, "4 × 8 · 180 lb · ↳ D1 135 × 10", the weight right, a gold plate and gold weight on a record). "+ N more lifts", the battle strip and totals follow. Tap: the whole workout, every set, Share.
6. Scrolling: the month's trained days as rows (date stacked, state word coloured, detail grey). A row picks its day.

## A lift (`progress.html`)
- Black. Header with back: "Fri, Dec 4 · Bench Press"; the lift's drawing as a 40 pt tile at the right opens How to. Opened from a max, a lift row anywhere, or the logger (which keeps rest running in the header).
1. The estimated max, Unbounded 64, "LB / EST. MAX" caps beside it. Lifts that don't move a load show their best top set instead.
2. "▲ 18 lb in 90 days." Inter Semibold 16, the change green when up ("Held" grey when not). The span switch (1M 3M 1Y All) on the same line, right.
3. What the chart shows: Est. max, Top set, Volume, Reps at, as a full-width switch.
4. The chart, 86 tall: a 10 pt dot per session, white, gold where it set a new best; nothing drawn between them. Dashed guides at two round values, labelled right. Months under it. Drag: one tick per session, the session's dot gets a gold ring if it was a best (else white), a line up to the callout ("Fri, Nov 6 · 185 × 9 / 241 lb"), the other dots dim to 30%. Letting go keeps that session.
5. One sentence of maths for the session held: "**Your best.** 7 lb over today's 185 × 8." ("Your best." gold), or the change on the session before.
6. Records, over a hairline, three columns: heaviest set (gold), most reps at the working weight, and the gold plate with its count, "On the wall ›" (the Records section: record board, rep records, timeline, strength level).
7. Sessions, newest first, rows 50 tall: date stacked; the sets "**185 × 8** · 8 · 8 · 8" (top set Unbounded); under it the sets and volume, or the drop set ("**↳ D1** 135 × 10 · 7,110 lb"); the top set against last time right ("▲ +5 lb" green, "−5 lb" white, "Same" grey, the gold plate on a record). Five, then "Show all". Tap a session to hold it on the chart.

## Records, the Plate Wall (`progress.html`)
- Black; gold is the page's colour because every number on it is a record. No glow here (the glow stays the record moment's).
1. Hero: "9" gold + "records" + "on 5 lifts" grey. Then "Newest today: **140 × 8** on the seated overhead press."
2. A tile per lift, newest record first: the name, "2 plates" right. A steel bar, 9 tall, across the tile at 48 (light top edge, dark under). Pegs 6 × 22 hang from it, 96 apart. On each peg a gold plate, 76, hung from a steel pin near its rim and tilted a degree or two; the set engraved (Unbounded 18 gold, "LB × 8" caps); under it a 12 pt string and a steel date tag (44 × 17, "DEC 4"). A free peg on the bar shows a dashed "Next one" slot.
3. Flick a bar sideways: it snaps plate by plate with a tick; the plates lean against the motion and swing back. Tap a plate: it drops into its sheet (the set, the day, what it beat and by how much, Replay, Share as a story card).
- No records yet: a bare peg and "Your first record lands here".

## Badges (`progress.html`)
- Black. Hero: "14" + "badges" + "of 32 earned". Then a board per family with "2 of 6" right: medals 52 in a row of 4, the name on two lines, the date or progress under it.
- The family is the shape: a hanging medal on a peg tab (records), round (barbell weight), hex (dumbbells), shield (body weight), flame (weeks on target), octagon (workouts). Only the numeral is on the face, centred on its ink; no caps or pips on the medal.
- Colour (owner's call, option C in `badges-compare.html`): steel, bronze, silver up each ladder and platinum at the top; gold only for records. Locked is a gunmetal blank; in progress is the same blank with a white arc. How the medal is built: "Badges: medals" below.
- Detail sheet (r34, `#151517`, grabber, ×): the medal 92, "PLATES · RUNG 4 OF 4" caps, the name Unbounded 26, "Not earned yet" or the date. The maths: "**20 lb** to go. Your heaviest is deadlift 385 × 3." A 20-segment white bar and "95%". The ladder as four small medals with their dates (the current one on white 7%). What it is, then how it's counted, grey. Share appears only once earned; no white button before.

## Muscles (`progress.html`)
- Black. Hero: "82" + "sets" + "this week". "**13 of 15** muscle groups trained."
- Switches in one row: Trained / Recovery, and 7 days / 4 wks.
- The halftone dot body as on Home, front and back side by side, 156 × 240 each, "FRONT" and "BACK" caps under. Dot brightness by sets: none 17%, 1–4 42%, 5–9 70%, 10+ 100% and slightly larger dots. Recovery shows recently worked and recovering muscles instead.
- Tap or drag across the body: the muscle under the finger stays bright, the rest dim to 45%, a callout ("Chest / 16 sets") sits above the figure. The row under the figures says it: "Chest **On target**" (green; "Building", "Low" white or grey, "Very high" white), the lifts that made the sets ("Bench 4 · Incline 3 · Fly 4 + D1 · Dips 4"), the number right. Every muscle follows as a row (the way in without tapping the body); a row opens the muscle's sheet.

## Monthly recap (`progress.html`)
- Black. Header with back: "Fri, Dec 4 · Monthly recap"; Share as a 40 pt circle right, so no white button on the page.
1. "NOVEMBER 2026" caps, ‹ › 32 pt circles right (the next month greyed until it's over).
2. Hero: "17" + "workouts" + "▲ 1 on October" green. Always against your own month before, never other people. Once the strength score exists it can lead instead.
3. "Every week on target, and **4 records**." (records gold). Stats row: "14h 10m · 331k lb · 356 sets".
4. Volume by week: "▲ 6% on October" green right; a bar a week, 44 wide, r10, white 42%, the latest white, the value over each (Unbounded 12), the week under.
5. Records: a row per record, 46 tall: gold plate 28, the lift over its day, the set gold right.
6. Overview, Body and Strength as tabs further down (Body and Strength as in the app, with their "on the way" notes).

## Splash (`splash.html`, `splash-final.jpg`; earlier `splash-1.jpg`, `splash-2.jpg`)
- **Chosen: D, Through the B, with the icon field** (owner's call). It takes 1.2 s and lands on the push day Home with no cut. Same rules as `SplashPlan`: cold launch only, nothing on a warm return, a tap plays out the rest in 0.2 s, and the 0 s frame is also the static launch screen. Brand red `#FF2A14` only; no lime, no other colour.
- **The mark.** The app icon's mark, traced from `ios/Scripts/app-icon/owner/mark.py` variant S (the shipped icon: 11°, three plates and the B, rounded corners), 180 pt wide, centred 360 pt down, red `#FF2A14` on black `#070708`, plates apart (launch screen).
- **The icon field.** Bruut's own equipment glyphs (`EquipmentGlyph`, stroke ops from `GlyphData.swift`: barbell, dumbbell, kettlebell, cable, machine, bands, bodyweight, trap bar, EZ bar, rack, Smith, leg press, lat pulldown, pec deck, landmine, bench, incline, belt, plate), outlines only, on the 24 grid at stroke 1.7 with round caps and joins, drawn at 30 pt. White at 7% on black. A staggered grid 68 pt apart (rows 62.6 pt apart, odd rows offset half a step), leaning 11° like the wordmark; kinds picked by a hash so no column repeats. Clear zone: nothing inside an ellipse 125 × 85 pt round the mark, fading back in over the next half of that size; icons also fade out under the status bar (y 46–70).
- **Timeline.**
  - 0–0.22 s: the field settles in from the centre outward. Each icon fades up and grows from 86% over 0.12 s, starting up to 0.1 s late by its distance from the centre.
  - 0–0.34: the plates slide right and clack onto the B at 0.12, 0.23 and 0.34 (inner plate first). Each clack nudges the B 2 pt (a damped 9 Hz ring) and sends one 1.6 pt sideways shudder (11 Hz, damped) out through the field, reaching the edge about 0.25 s later.
  - 0.34–0.46: a wind-up; the mark tightens to 94% and the field draws in with it.
  - 0.44–0.98: the mark grows 60 times (progress to the power 2.4: slow, then a rush), aimed at the middle of the B's thick bottom bar, which drifts to the screen's centre. It is a window: black outside, Home inside. The mark's red fill clears 0.50–0.74 into the wash's red, the same colour. The B's edges sweep off the screen by about 0.93; any last black melts out 0.92–0.97.
  - 0.44–0.90: the icons fly outward past the camera, slower than the mark (scaled by the zoom to the power 0.6, about the same zoom point), and fade out 0.60–0.90, before the B's edges leave the screen.
  - 0.44–1.20: Home settles from 112% to full size (ease out), seen only through the window until it fills the screen.
- **Reduce Motion.** The static field (white 7%) and the loaded red mark fade in over 0.2 s, hold to 0.6, and cross-fade into Home by 0.85. No clacks, shudder, zoom or parallax.
- **Field variants tried** (all in `splash.html` and `splash-final.jpg`). Chosen: white 7% on the 11° grid, 68 pt, icons 30 pt; it reads as texture, not as a second logo. Red 9% on the same grid pulls the eye off the mark. White 6% on a straight grid, 78 pt apart, icons 32 pt, looks like wallpaper.
- **Not chosen** (still in `splash.html` under "Not chosen"; `splash-1.jpg` and `splash-2.jpg` show all four, with D before the icon field): **A · Load and slam** (a red-plated bar slams down, BRUUT punches in and rises into Home's wordmark, the wash uncovered by an ellipse from the hit), **B · Dot swarm** (about 600 red dots lock into a halftone BRUUT, then fuse into the wordmark and Home's halftone body), **C · Racked** (BRUUT drops, lands with a squash and a bloom, rises into place as the wash pours down; the letters flip from red to black where the wash's front meets them).
- **Build notes.** One `Canvas` (or `TimelineView` + `Canvas`) above Home. Each frame: fill the screen black with the mark cut out (even-odd), draw the field clipped to outside the mark, then the mark's red fill. Home underneath is scaled about (170, 330) and, while the mark is smaller than the screen, clipped to the mark's bounds so its red never fringes the screen's rounded edge. The mark's paths come from `mark.py` (`mark_paths` for variant S); the glyphs reuse `EquipmentGlyph` paths stroked at 30 pt / 24 × 1.7. The field's layout is computed once; per icon the frame needs its settle-in delay, its distance (for the shudder delay), and its position scaled from the zoom point.

## Badges: medals (`badges-metal.html`, `badges-metal.jpg`, `badges-final.jpg`)
- **Chosen: T1, the spun coin.** It is the only treatment that still reads as metal at 32 pt: the whole face carries the colour, and the struck number is part of the metal. It also keeps the record plate special. **T2, the plate** (reeded edge, fluted band, dark centre, raised metal number, built like the gold record plate) has the most legible number, but badges then look like record plates and at 32 pt the metal is only a ring. **T3, the polished bezel** (mirror bezel, matte face, raised number) is busy at 32 pt and its matte faces look like plastic. All three are in `badges-metal.html`.
- **One light, top-left, on every medal.** No glow anywhere. A small contact shadow sits under each medal: y 2% of the size, blur 2.4%, black 65%.
- **Construction.** Each layer is the family's outline scaled about its centre c; the numbers below are fractions of the outline.
  1. **Rim, 1.00.** The turned edge: an angular gradient forming a bow-tie, brightest at 300° (clockwise from 12) and opposite, darkest at 90° from those. Values run 0.20 to 0.97 on the metal's ramp, with the back lobe at 70%, a stop every 6° and ±3.5% jitter for streaks. A linear sheen lies over it at 135°: white 22%, clear at 45%, black 28%.
  2. **Outer chamfer, 1.00.** A 1 px stroke, white 85% at the top-left fading through clear to the deep tone at the bottom-right.
  3. **Groove, 0.835 to 0.79.** A linear fill from deep mixed 25% toward dark, to deep mixed 60% toward dark. Its two walls are 1 px chamfer pairs, dark at the top-left and light at the bottom-right, because the groove is recessed.
  4. **Face, 0.79.** The spun face: an angular gradient brightest at 315° and opposite, values 0.32 to 1.0, back lobe 82%. Over it go fine turning rings (a repeating radial of white and black at 7%, period 2% of the size, never under 1.2 px), the 135° sheen in soft-light, and a fine grain (fractal noise, tile 70 px, overlay at about 22%).
  5. **Number, struck in.** Fill is the metal's numeral colour; under 50 pt it is mixed 50% toward deep. An inner shadow runs along the top-left wall (offset o, deep at 85%) and a light catch along the bottom-right wall (offset 0.8 o, high at 75%). o = 1.2% of the size, clamped to 0.6–1.2 pt.
  6. **In progress.** A white 12% track and a white 95% arc on 0.92, width max(1.6 pt, 3.2%), round caps, starting at 12 o'clock and running clockwise.
- **Locked and in progress.** Both use the same blank in gunmetal. The number is barely struck: fill is 85% mid and 15% dark, shadow 45%, light catch 30%.
- **Platinum has two cues besides colour,** so it still differs from silver at 32 pt:
  - A mirror face replaces the spun one: a linear gradient at 172° running high, light at 40%, mid at 66%, a dark horizon at 69%, then light again at 88%.
  - A second bead: a 1 px white 85% ring at 0.912.
  - Its rim and shadows are a neutral cool grey, from its colour ramp, with only a touch of blue in the darkest stops. No white.
- **Colour ramps.** Each metal's ramp runs deep, dark, mid, light, high; the last column is the struck numeral's fill.

  | Metal | Deep | Dark | Mid | Light | High | Numeral |
  |---|---|---|---|---|---|---|
  | Steel | `#1C232B` | `#46515E` | `#7C8897` | `#B6C0CC` | `#EEF3F8` | `#4F5A68` |
  | Bronze | `#2B1205` | `#6B3717` | `#A8643A` | `#DC9D6E` | `#FFD8B8` | `#74401C` |
  | Silver | `#34373C` | `#80868E` | `#BCC1C7` | `#E4E6EA` | `#FFFFFF` | `#858B93` |
  | Platinum | `#252A31` | `#6C747E` | `#C9CED4` | `#F3F5F7` | `#FFFFFF` | `#7A828C` |
  | Gold (records only) | `#432905` | `#946112` | `#D79E30` | `#F6CB66` | `#FFF2C6` | `#9A6614` |
  | Gunmetal (locked) | `#08090A` | `#131416` | `#1D1F22` | `#2A2C30` | `#3D4046` | — |

  - Steel is the cool grey with blue in its shadows. Bronze is warm, with umber shadows and a peach highlight. Silver is brighter and has more contrast than steel. Platinum is the brightest, a neutral cool white-silver; at 32 pt it is told from silver by the brighter mirror face and the second bead more than by colour.
- **Families.** The table gives each family's centre in the 100 box and its inscribed radius, which is the room the number has.

  | Family | Centre | Inscribed radius | Notes |
  |---|---|---|---|
  | Round (barbell plates) | 50, 50 | 47 | |
  | Record | 50, 57 | 41 | Peg tab 39–61 × 4–22, with a 3.6 hole at 50, 12.5 |
  | Hex (dumbbells) | 50, 50 | 41 | |
  | Octagon (workouts) | 50, 50 | 47 | |
  | Shield (body weight) | 50, 47 | 37 | |
  | Flame (weeks on target) | 50, 63 | 33 | |
  | Rosette (step days) | 50, 41 | 36 | 16 lobes at r 39, depth 7.5%; ribbon tails 27–52 × 60–98 behind; the mark may run 1.12× wider |
  | Banner (distance) | 50, 42 | 37 | Swallowtail, notch at 80; the mark may run 1.3× wider |

- **Number size by digit count.** The face's room is D = 2 × the inscribed radius × 0.79. Take the smaller of the two sizes:

  | Digits | Max ink height | Max ink width |
  |---|---|---|
  | 1 | 0.46 D | — |
  | 2 | 0.42 D | 0.60 D |
  | 3 | 0.38 D | 0.66 D |
  | 4 | 0.31 D | 0.70 D |

  - The type is Unbounded Bold with tracking −30/1000 em and the font's kerning.
  - The figures are proportional on purpose. Unbounded has tabular figures, but its tabular 1 is padded, so "100" and "1000" look gappy, and a single centred number gains nothing from tabular widths.
- **Centring.** The number is centred on its ink: the outline's real bounds, overshoot included, not the font box.
  - The mockup draws the digits from Unbounded's own outlines. Live text was snapped to the pixel grid by the browser and landed up to 2 px off.
  - Check: all 96 numbers on `badges-metal.html` (32 to 220 pt, every family) were scanned at 2x against the face's inscribed disc. The largest left/right or top/bottom margin difference is 0.81 px; the mean is 0.0.
- **SwiftUI.**
  - The medal is a `ZStack` of the family `Shape` (a 100-box `Path`, scaled), one layer per band. Bands are an even-odd path of two scaled outlines.
  - Rim and face are each an `AngularGradient(stops:center:angle:)`. Precompute the 60 stops per metal once. SwiftUI's angle 0 is at 3 o'clock, so the angles above are measured from 12 o'clock and need offsetting by 90°. The centre is `UnitPoint(c / 100)`.
  - Turning rings: a `Canvas` of concentric strokes, cached. Drop them below 40 pt.
  - Grain: a small pre-made noise image tiled over the face with `.blendMode(.overlay)`, masked to the face.
  - Chamfers: `.stroke(LinearGradient(...), lineWidth: 1 / displayScale)` on the scaled outlines.
  - Number: build the outline from CoreText (`CTFontCreatePathForGlyph`, advances and kerning), centre its `boundingRect` on c, and scale it with the table above. Struck: `.fill(color.shadow(.inner(color: deep.opacity(0.85), radius: 0, x: o, y: o)).shadow(.inner(color: high.opacity(0.75), radius: 0, x: -0.8 * o, y: -0.8 * o)))`, using iOS 16 `ShapeStyle` inner shadows. `Text` works too if it is offset by the glyph bounds from `CTFontGetBoundingRectsForGlyphs`.
  - Progress: `shape.trim(from: 0, to: p).stroke(.white.opacity(0.95), style: StrokeStyle(lineWidth: w, lineCap: .round))`, rotated −90° so it starts at 12 o'clock.
  - Contact shadow: `.shadow(color: .black.opacity(0.65), radius: s * 0.012, y: s * 0.02)`.
  - Use `.drawingGroup()` per medal in grids.
- **Where it is used.** In `progress.html`: the Badges page and its sheet (the ladder is steel, bronze, silver, then the platinum blank in progress) and the Progress tab's Badges door (The 100s in platinum in front, beside the gold plate). C1 and C2 in `badges-final.jpg`. `badges-compare.html` keeps the A/B/C colour comparison as it was decided.

## App icon (`icons.html`, `icons-final.jpg`, `icons-1.jpg`, `icons-2.jpg`, `icons-metal.jpg`, `icons-noline.jpg`)
- **Confirmed by the owner** (`icons-final.jpg`). Main icon: **Bruut, a: the red mark on black**. Alternates: **Blackout, Inverse, Gold, Iron, Emerald, Chalk, Halftone, Platinum**. The four material marks (Gold, Iron, Emerald, Platinum) keep their glint. Chalk is unchanged.
- **Main icon.** The owner's mark S (`ios/Scripts/app-icon/owner/mark.py`, unchanged geometry: 11°, three plates and the B) in brand red `#FF2A14` on the app's black. It is the logo itself in red, the clearest red at 40 px, the same picture in dark mode, and the splash's first frame, so iOS's launch zoom lands on the same image. Flat fills only; iOS adds the glass.
- **Not chosen** (all in `icons.html`): **b** black on red (loudest, but the logo turns black, the tile melts into warm wallpapers and red neighbours, and dark mode has to flip it back to a; kept as the Inverse alternate). **c1** red halftone dots fading from the top (good above 120 px, a dirty band at 60 and 40). **c2** a soft red wash from the top (close second; at 60 px the top reads as a brown haze, a glow by another name). **d** black on Home's wash (the B's bottom sinks into the dark red; looks like any red gradient app).
- **Colours.** Field: a barely-there lift, `#101012` at the top to `#050506` at the bottom. Mark: `#FF2A14`, one flat fill. Red on that field is 5.1–5.4 : 1 (coral was 7.2 : 1); it holds at 40 px on dark, light and warm wallpapers because the tile is always black around it.
- **Mark scale and centring.** The ink spans 75% of the tile width (was 78%): 768 × 466 px of 1024. Margins left 113, right 143, top 267, bottom 291: 15 px left of centre (the plates are lighter than the B) and 12 px high (optical lift), both from `mark.fit`. At 78% the plates touch the squircle's shoulders once iOS adds its glass edge. Every alternate uses the same scale.
- **Appearances (iOS 18+).** Default as above. Dark: the same mark on `#0A0A0B` to `#000000`. Tinted: a flat white mark on black, which iOS colours with the person's tint. Every alternate ships the same three files; the material icons keep their material in dark mode (on the deeper black, floor of light at 80%) and go flat white when tinted.
- **The set, in picker order** (how hard each is to earn). Earned by training, never sold.

  | Icon | Line | Earned | Look |
  |---|---|---|---|
  | Bruut (main) | "Red on black. The house colours." | Day one | flat `#FF2A14` on black |
  | Blackout | "Grey on black. Says nothing, lifts anyway." | Day one | flat `#4B4B51` on black |
  | Inverse (new) | "Black on red. Same mark, louder." | 10 workouts (**decided**; existing workouts rule) | flat `#070708` on `#FF2E18`→`#F0240F`; dark mode is red on black |
  | Gold | "Gold is for records. You know the rule." | 10 records | polished 24k gold, below |
  | Iron | "Bare metal, nothing polished." | 50 workouts | brushed cast steel, below |
  | Emerald (new) | "Green means done. Twelve weeks of it." | 12 weeks in a row on the weekly target (**decided**; the same run as the "12 weeks" badge, snowflakes count) | glossy green enamel, below |
  | Chalk | "Black on chalk. A hundred sessions of dust." | 100 workouts | flat `#070708` on `#F1EEE8`→`#E2DED5`; dark is chalk on black |
  | Halftone (new) | "Every muscle, one dot at a time." | Every muscle group on the map trained in one week (**decided**): all 18 groups of `Muscle` lit in the map's 7-day window, counted the way the map counts (1 per set for a primary muscle, 0.5 for a secondary) | the mark printed in red dots on an 11° lattice (pitch 25 px of 1024), solid at the top, opening downward, clipped to the mark, over the mark at 18% |
  | Platinum (new) | "The top rung. Not silver. Look again." | The top rung of any lift badge ladder, lift badges only (**decided**) | mirror-polished neutral white silver, below |

- **Materials** (`icons-metal.jpg`). Still a flat 2D mark on a black tile: no perspective, nothing extruded. One light, top-left, for all four. Layers, bottom to top:
  1. **Floor of light:** a soft radial of the material's colour on the tile, an ellipse 880 × 300 centred at (512, 790) plus a fainter one behind the mark, 8% at most.
  2. **Body:** each piece (three plates and the B) gets its own linear ramp along the light, 15° off vertical, spanning the piece, so every piece carries its own specular band and dark horizon.
  3. **Hotspot:** a white radial at each piece's top-left corner (r 150 on the B, 95 on a plate).
  4. **Grain** (metals only): brushed streaks along the 11° lean (fractal noise 0.55 × 0.012, overlay) plus fine noise.
  5. **Gloss** (Emerald only): a hard-edged white sheen over the top 30% of each piece.
  6. **Glint:** one sharp diagonal band across the whole mark (screen blend), from (300, 760) to (720, 260), core at 47–49%.
  7. **Chamfers:** a light edge on the top-left made from the mark minus itself shifted 13.5 px (1.3%), plus a 4.5 px bright line inside it. A dark edge on the bottom-right from a 6.5 px shift (0.6%), kept thin so it never reads as a side face.
- **Strengths.** Each material was drawn at three strengths (sheen, polished, mirror). Chosen: Gold mirror, Platinum mirror, Emerald polished, Iron polished. Emerald's mirror turned to a scratch at 40 px; Iron's mirror reads as chrome. A round without the glint (`icons-noline.jpg`: 1 with glint, 2 without, 3 without the glint or the crisp edge) ended with the owner asking for the glint back. **1 is chosen.**

  | Material | Body ramp (offset: colour) | Light edge / dark edge | Glint · hotspot · grain · floor |
  |---|---|---|---|
  | Gold (mirror) | 0 `#FFF6D2` · .14 `#FFE58A` · .34 `#ECB628` · .49 `#9C6406` · .54 `#7A4E00` · .63 `#C98E14` · .82 `#F7CF58` · 1 `#966204` | `#FFF6D2` / `#5A3800` | 75% · 60% · 6% · `#F6C744` 8% on `#100C06`→`#050403` |
  | Platinum (mirror) | 0 `#FFFFFF` · .28 `#F6F7F9` · .45 `#D2D6DB` · .52 `#59616C` · .56 `#3C434D` · .66 `#AEB4BB` · .86 `#F8F9FB` · 1 `#9EA5AE`. Neutral: no lilac, only a touch of blue in the shadows | `#FFFFFF` / `#262C35` | 80% · 65% · 8% · `#E8ECF2` 7% on `#0D0E11`→`#050506` |
  | Emerald (polished) | 0 `#9CF5C6` · .30 `#45E08C` · .55 `#2FD67B` · .82 `#159A55` · 1 `#0B5A33`; gloss 22% | `#D6FFE9` / `#06402A` | 40% · 35% · none · `#2FD67B` 7% on the app's black |
  | Iron (polished) | 0 `#A7B2BF` · .26 `#73808E` · .52 `#45505D` · .68 `#262E38` · .86 `#56616F` · 1 `#222932` | `#B9C3CF` / `#05080C` | 22% · 22% · 26% (brushed) · `#7C8897` 4% on `#0D0F12`→`#050607` |

- **At 60 px.** Gold reads as yellow gold, not mustard, with the horizon still showing as metal. Platinum is the brightest icon on the page, a neutral mirror white with a cool steel band, and is easy to tell from Iron. Emerald is the done green with a light top. Iron is a cool, mid steel grey with a soft sheen: lighter and bluer than Blackout's flat grey, and darker and duller than Platinum. The fine grain vanishes at 60 px and the glint shrinks to a hint; the banding stays broad, so nothing turns into grey mush.
- **Unlock rules, decided by the owner.** Day one: Bruut, Blackout. Inverse: 10 workouts. Gold: 10 records. Iron: 50 workouts. Emerald: 12 weeks in a row on the weekly target. Chalk: 100 workouts. Halftone: every muscle group trained in one week. Platinum: the top rung of any lift badge (step awards don't count).
  - For Halftone, "every muscle group" means the code's muscle map, 18 groups: chest, front delts, side delts, rear delts, biceps, triceps, forearms, abs, obliques, traps, lats, mid back, lower back, glutes, adductors, quads, hamstrings, calves. The code already credits secondaries: a set counts 1 for its primary muscles and 0.5 for its secondary ones (`MuscleTargets.weight`). So a group counts as trained when it has any credited set in the 7 days, the same test that lights it on the map.
  - Platinum needs the platinum top rung shipping in the badge code (the code still tops ladders with gold).
  - Left out of the set: Lilac (removed from the app by the owner) and Coral (retired).
- **Install** (later, by the app side). Production files are staged outside the repo: nine `.appiconset`s (1024 × 1024 RGB PNGs, no alpha, square: default, `-dark`, `-tinted`, plus `Contents.json`), nine `IconPreview*.imageset`s (120 and 180 px), and the watch `AppIcon`. Copy them into `GymMaxx/Resources/AppIcons.xcassets` (and `BruutWatch/Assets.xcassets`). Add `inverse`, `emerald`, `halftone` and `platinum` to `AppIconChoice` with their icon names, preview names, titles, lines and unlocks. Put all eight alternate names in `ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES` in `project.yml`. Change the main icon's line to "Red on black. The house colours." Update the icon script README (red, 75%, the material construction).

## Onboarding (`onboarding.html`, `onboarding-1.jpg`, `onboarding-2.jpg`, `onboarding-icons.jpg`, `onboarding-icons-options.jpg`; `onboarding-colour.jpg` is the round-2 wash study, now superseded)
- **Owner decisions, round 6.** Confirmed: (1) no tile behind the icons; (2) the ring-and-glow picked state; (4) the first Home keeps its red wash, and the halftone dot pictures stay; (5) the paywall leaves the steps and comes once, right after the payoff. Pending: (3) the goal step's colour, shown in records gold for the owner to confirm. Not decided: whether the two-tone icons go app-wide (see Icons).
- **Seven screens from first open to first Home** (today: a three-page story plus thirteen screens). One decision per screen, the question in Unbounded Bold 30 (tracking -4%, two lines), one line under it (Inter 14, white 70%) that says why it is asked.
- **Colour (no wash, since round 4).** Every onboarding screen is plain black, and the step's colour comes from the icons, the progress bar, the last words of the question, the halftone picture and the picked answer. Step colours: 1 Name red `#FF2A14` · 2 Goal records gold `#FFC94D` (CONFIRMED, see below) · 3 Experience emerald `#2FD67B` · 4 Days water blue `#4AA3FF` · 5 Kit red · 6 Health emerald · 7 payoff the day's colour (red today, violet when the first workout is tomorrow). The question ends in the step colour ("What are you *training for?*"). The halftone pictures stay (the dot body, the plates, the week, the rack or hex dumbbell, sleep and a heartbeat), now in the step colour's dots: lit dots full colour, fill 42%, the rest 20%. **Goal step colour: CONFIRMED gold** (owner: "Goal step in gold"). The flow shows the goal step in the app's records gold `#FFC94D` (`Sprint.gold`; icons `#FFC94D` / `#C98E14`, 12:1 on the row). The clash: everywhere else in Bruut gold means a record only (the gold plate, NEW RECORD, the record count, "Gold is for records"), so a first-day goal in gold says "record" before there is one. `onboarding-icons.jpg` shows the Goal screen in gold, the round-5 light violet `#8C7BFF` (no clash) and an orange `#FF7A1A` (icons `#FF8C33` / `#D0600A`, 7:1) that is clearly not records gold; the orange sits between brand red and Health's amber Hold `#FFB340`, so it must stay this orange if picked. Gold was chosen over both; the violet and orange are not used.
- **Frame.** Header on the back-button line: Back, a 40 pt `#1D1D20` circle at 20, 56; a six-step bar at y 74 (4 tall, 4 apart, done and current in the step colour, white 13% to come); "Skip" / "Not now" in a `#1D1D20` pill at the right (steps 1 and 6). The one primary button is white `#F4F4F5` with `#0A0A0B` text, at y 652, on from the first pick.
- **Answers and the picked state (ring, confirmed).** Each its own row, 16 from the edges, 62–64 tall, 6–8 apart, r22. Not picked: `#151517`, a 1 pt white 6% edge, the two-tone icon in a 44 pt slot (no chip), white name (Inter Semibold 15.5) over a grey line, an empty 26 pt ring. Picked: the row stays dark with a 13% tint of the step colour, a 2 pt ring and a soft 22 pt glow in the step colour; the name goes bold (still white), the line white 74%, the icon keeps its colours, and the check is a step-colour disc with a black tick. Day keys pick the same way (the number in the step colour), and so do the dumbbell and bench pills (2 pt ring, small check). Ring was confirmed over solid fill (the row filled with the step colour, black text): it is calmer and still unmistakable, the only outlined, glowing thing on the screen.
- **Icons (two-tone solid, no tile, confirmed for onboarding).** One family for the onboarding flow (`onboarding-icons.jpg`). **Onboarding only for now:** the owner has not decided whether these go app-wide ("I still don't know about them"); the rest of Bruut keeps its own glyphs until then, so they are not the app-wide family. History: round 2 was a white line over a small fill and read as white; round 3 tried six treatments (`onboarding-icons-options.jpg`) and picked T3, two-tone solid; round 4 put the icons in black on solid colour chips (T6), which the owner found too much. Round 5 is the owner's pick: T3, two-tone solid, with nothing behind it.
  - **Rules.** The 24 pt grid of `GlyphData.swift`, live area 2 to 22, 45° chamfers. Two tones of the step colour: the part you load or hold bright, the structure in the darker tone, details cut out (1 to 1.3 pt gaps). No white, no outline. An icon takes the colour of the step or row it sits in. Controls (back, check, open, play) are plain ink, white or black. Each icon is centred on its measured ink box.
  - **Tones.** Bright / dark: red `#FF5A47` / `#D93B26`, violet `#9B8CFF` / `#7462F7`, emerald `#33D880` / `#1BA85B`, blue `#55A8FF` / `#367BE6`, gold `#FFC94D` / `#C98E14`, orange `#FF8C33` / `#D0600A`. The dark tones were lifted in round 5 so the structure stays visible at 28 pt: each is 4:1 or better on the `#151517` row and on black (round 3's were 3.4 to 3.6:1 for red, violet and blue).
  - **No tile (confirmed).** The icon sits right on the row and takes the room the chip had, at 94% of the slot: 41 in a 44 answer slot, 32 in Health rows, 30 in lift rows, 21 in a pill. The black-tile option (`#0A0A0B` tile, hairline edge) was dropped.
  - **Set.** Barbell with an up arrow (stronger), flexed arm with the bicep lit (muscle), flame (lose fat), calendar with a check (show up), a bar with one, two, three plates (experience), power rack with a loaded bar (gym), house with a bar (home gym), hex dumbbell (dumbbells only, fixed pairs), adjustable dumbbell, rack of five, other, flat / adjustable / no bench, moon, heart with a trace, shoe, scale, rings, barbell and dumbbell lift, Ready, lock.
  - **Elsewhere in Bruut.** Not yet: the round-5 Profile mock-up is withdrawn until the owner decides about app-wide use.
- **Steps.**
  1. **Name.** "What should we call you?" The splash's mark in red at top left over the faint icon field. Field 64 tall r20, red 2 pt ring, the name Unbounded 26, red caret; keyboard up, Continue above it. Under the question, the privacy line, said once in the flow: red two-tone lock + "**No account. No server.** What you tell Bruut stays on this phone." Skip: Home says "Good evening" with no name. Stores `userName`.
  2. **Goal.** "What are you training for?" / "It picks your program. Change it any time." Get stronger · Build muscle · Lose fat, keep muscle · Just show up. Stores `goal` (0–3).
  3. **Experience.** "How long have you been lifting?" / "Beginners get weight added every session." Under a year · 1 to 3 years · 3 years or more. Stores `experience` (0–2).
  4. **Days.** "How many days a week?" / "The days you can really make." Keys 2–6, 70 tall r20, Unbounded 28. The week picture shows the split; under the keys one tile names it ("Upper, Lower, Upper, Lower") with the one-line why from `OnboardingFlow.splits`. Stores `daysPerWeek`.
  5. **Kit.** "Where do you lift?" / "Bruut only plans weights you can load." Gym · Home gym · Dumbbells only · Bands and bodyweight. Home gym: the station grid opens under it. Dumbbells only: the picture becomes the hex dumbbell, the other answers fold to 44, and two rows of pills open, each pill with its icon: YOUR DUMBBELLS (the `DumbbellRack` presets, sideways scroll fading at the edge) and A BENCH? (Flat, Adjustable, None), with "33 of 51 lifts need none". Stores `gymKind`, `homeKit`, the rack (`Loading.dumbbellRackKey`) and the bench.
  6. **Apple Health.** "Readiness from day one" / "Your iPhone and Watch already keep your sleep and heart rate. Bruut turns them into a score that sets today's weights." FROM APPLE HEALTH: Sleep, HRV and resting heart rate, Steps, Weight (READ), Workouts (SAVE, an emerald tag), each with its two-tone emerald icon. White "Connect Apple Health" (red heart), under it "Apple asks next. It's read here and kept here." Not now: the plan runs as written.
  7. **Your first week** (the payoff, the richest screen). Black; a "Fri, Dec 4" pill and a Change pill (opens Programs); YOUR FIRST WEEK · PICKED FOR YOU in the day's colour; the program Unbounded 38 and its one line with the answers in it. The week from today as 36 pt squares: training days filled with the day's colour, the lift initial in black (S B D P; U L on the dumbbell plan), today ringed in white, rest days `#1D1D20`. "**4 days** this week. The first is today." A state chip (`#1D1D20`): the green Ready mark + "Ready 78 · from 14 nights", or a violet moon and "Readiness comes after a few nights". Today's (or TOMORROW's) workout Unbounded 36 with "Day" in the day's colour, the stats row, its first three lifts on a tile, each with its two-tone icon, the rest named. Bottom: grey "Home" pill and white "Start squat day"; when the first workout is tomorrow, grey "Train now" and white "Go to Home".
  - **Dumbbells only payoff** uses the real program: Dumbbell Upper Lower (`dbUL`, 4 days, 55 min), day one "Upper · strength": DB Bench Press 4 × 6–10, Single-Arm DB Row 4 × 6–10, Seated DB Press 3 × 8–12, then DB Pullover, Hammer Curl, DB Skull Crusher (6 lifts, 19 sets).
- **Bruut Pro, once, right after the payoff (confirmed: out of the steps).** Either payoff button plays the splash's "Through the B" zoom into the first Home, and the paywall rises once as a dismissible sheet over it (Home dimmed behind, top 48). Over Home rather than a full screen before it: the plan is made and in sight, so it reads as an offer, not a gate, the payoff stays the last onboarding screen, and one × lands you in the app. Closing it (or buying) leaves you on Home; if you tapped Start on the payoff, it goes on to the logger. It never shows again in the flow; Profile keeps "Bruut Pro, 7 days free". The style is the flow's: black sheet `#0B0B0C`, grabber, grey Restore left and a 36 pt `#1D1D20` × right; caps lead "Sam, your plan is ready"; "Try it free for *7 days*" in Unbounded 30 with "7 days" in brand red; YOUR FREE WEEK · 7 DAYS on a tile with three steps (white disc: Today, "Adapt, every program, full history"; steel discs: Day 5 "We remind you it ends soon", Day 7 "Billed $49.99 unless you cancel"); the plans as answer rows with the confirmed ring in brand red: Yearly (picked, green SAVE 58% tag, "7 days free, $4.17/mo", $49.99/yr) and Monthly ("No trial", $9.99/mo); the white "Start free week"; the small print "Free for 7 days, then $49.99 a year. Renews yearly until you cancel in Settings. Logging stays free."; Terms of Use · Privacy Policy. All words, the offer and the plan logic come from `PaywallView.swift` and `Store.swift` (yearly only has the free week; reminder two days before it ends). The prices are the code's fallbacks and the StoreKit config: the live sheet shows the App Store's local prices. Two changes from the code: the lead drops "bench" ("your bench plan is ready" fits only a bench plan) and the coral action becomes the white primary button.
- **The handoff.** Start opens the logger on the first workout (after the Pro sheet). Home plays the splash's "Through the B" zoom into Home (no clacks: the mark is already loaded). The first Home keeps Home's own day wash (confirmed: the only wash after the black onboarding screens), the current tab is the red pill with black ink, Start is white. On a leg day the dot body shows the whole figure with the legs lit.
- **First workout is today** unless it is after 8 PM, then tomorrow (and the payoff and Home are violet).
- **Cut from today's flow.** The three-page story and the welcome board (the launch screen and step 1 carry the brand); "What can you lift for 5?" (no guessed weights: the first sets find them); bar and plates (defaults, Profile); session length (each program knows its minutes); the recovery chart and the building animation (the payoff's readiness chip says it in one line); the "Bench 230 by March" projection (a promise from a guess); the paywall as a step (now once, right after the payoff; see Bruut Pro); the notifications ask (moved to the first rest timer, in the logger's dock: "Buzz you when rest is over?").
- **Not asked, defaults shown.** Steps 10,000, water 100 oz, lb / in / oz. They appear on the first Home and change in Profile, Goals and Units.
- **Code clashes.** `gymKind` has no dumbbells-only value (0 gym, 1 home, 2 bands); the bench and rack need storing for it. `ProgramPicker.picked` ignores `experience`; it must use it. The paywall is a step (`case paywall`, between `reveal` and `first`); it becomes a one-time sheet over the first Home. Program days are fixed weekdays (`week: "S-B-DP-"`); the payoff starts the week today. Steps are a separate Health request (`Steps.swift`); fold them into the onboarding request so the Home tile works on day one. "Week one finds your weights" needs the logger to ramp to a working set when a lift has no history. There is no returning-user path: no account means nothing to restore; "Erase all data" runs this same flow.


## Widgets (`widgets.html`, `widgets-1.jpg`, `widgets-3.jpg`)
- Sizes at @1x on a 390 pt phone: small 158 × 158, medium 338 × 158, large 338 × 354, corner 22 (the system's). Insets 16; nothing within 12 of a corner; buttons inset 12, fully rounded.
- Surface: near black `#0C0C0D`, 1 pt white 7.5% inner stroke. No wash (see below), no glow.
- Header on every widget, top 15: the red BRUUT wordmark left (condensed black italic, 15.5 pt, `#FF2A14`), a grey caps label right (Inter Bold 10.5, tracking 8%, `#8D8D94`). The label is the widget's subject or its state; a state label takes the state's colour ("TRAINED" green, "RECORD" gold, "WEEK DONE" green). The icon mark never appears on a widget.
- One huge thing per widget in Unbounded Bold (tracking −4.5%): small 32–44 (66 for a two-digit score), medium 42–48, large 44–60. Under it one sentence of maths, Inter Semibold 14, numbers white, words `#B9B9BF`. Stats rows as Home's (numbers Unbounded 15, words Inter 12 grey).
- One accent per widget: green done, gold only for a record, white `#F4F4F5` only for the one button (lilac is gone), water blue only in the bottle. White means "current" (today's square, the set you're on). Records keep their gold count in a stats row; that is the one place two colours meet.
- The one button is white `#F4F4F5` with `#0A0A0B` ink (not red: red stays the wordmark), 36–44 tall, and it is always an App Intent: Start (`StartWorkoutIntent`), Resume (opens the workout), +12 oz / Add 12 oz (`AddGlassIntent`). The water "−" is a grey key (`RemoveGlassIntent`). Small widgets other than Water have no button: the whole widget opens its screen.
- **The red wash, tested in Today medium.** Not used. It looks striking alone, but the red wordmark must turn black on it (breaking the brand rule on the widget that matters most), red reads as an alert among other apps, and tinted and clear modes remove the container background, so the design would lean on something iOS takes away. Black keeps "Push Day" the brightest thing and survives every mode.
- **Red for "current", tested in Week.** Not used. A red ring on today adds a second accent beside green and gold and reads as "missed". Red stays the wordmark.
- The set:
  - **Today** S / M / L (kind `today`; the small is today's `next-up`): the workout name huge ("Push" / "Day" on two lines in the small), "6 lifts · 20 sets · about 48 min", "Bench Press first", white Start. Large adds the six lifts (glyph tile 24, name, scheme, weight Unbounded 14 + LB / EACH, rows 27) and a full-width Start. Under way: "7 of 20 sets · on Incline Press", the set track (green done, white current, white 12% to come; 4–5 pt, 2 pt between sets, 4 between lifts), Resume with the elapsed clock; large rows turn green "Done", white "Set 3", the rest 50%. Trained: "21,340 lb moved" huge, "**1,120 lb** more than last Push Day.", stats. Record day: the gold plate 112 with the set struck in its centre ("140", "LB × 8" in gold), the lift, "**5 lb** over your best, 135 × 8." Rest day: "Rest day", "**2 of 4** this week. Next: Pull Day, Mon.", the week as 26 pt squares.
  - **Week** M (kind `week`): "2 of 4" Unbounded 44 with "this week. **2 to go.**" beside it; Train's seven squares, 36 pt, r12, gap 9: green with a dark tick trained, gold with a dark plate a record day, today a 2 pt white ring, a white dot on a planned day, white 5.5% otherwise. Week done: "4 of 4" green, "**4 workouts,** 2 records." The volume / sets / records line of the coded widget is dropped (one huge thing).
  - **Steps** S / M / L (kind `steps`): number Unbounded 37 small (fits to 126 wide), 44 medium, 60 large; "of 10,000 · 74%" or the maths; Home's 20-segment bar (14–16 tall, r2, gap 2, white on `#2A2A2F`). Medium adds today by hour (24 bars, white from 250 an hour, grey under, the hour now dashed). Large adds the week (green met, grey short, today dashed, goal dashed) and three insights (best hour, days at goal, best day). Goal met: the number and all 20 segments green, "**Goal met** · 2,410 over".
    - Small Steps, round 1 (`steps-widget.html` lower half, `steps-widget-1.jpg`, `steps-widget-2.jpg`): five concepts (Segments, Hour skyline, Track, Halftone field, Stride). The owner kept Track, Hourly and Stride.
    - Small Steps, round 2 (`steps-widget.html`, middle; `steps-round2-1.jpg` Track, `-2.jpg` Hourly and Stride, `-3.jpg` together). **All three ship as styles of one small widget**: an App Intent option *Style* (Track default, Hourly, Stride) plus a *Walker* switch in Edit Widget. Medium Steps = Hourly. In-app Home Steps tile = Track with the live walker; the Water tile takes the same loop in water blue (drop marker at the tip, green at the goal). Water widget and page keep the bottle.
    - **Track**: loop inset 8 (tile 7), corner 14 (tile 19), concentric with the widget, stroke 5 (tile 4.5) on `#2E2E33`, from top centre, clockwise. Before the goal a 2.2 pt grey start line at the top and the white arc. At the goal one unbroken emerald ring, no seam, the walker arms up at the start line, "Goal met." Past 10,500 lap 2 opens in an inner lane (6.5 inside, 3.6 stroke): white while walked, emerald when closed; lap 3 white over it. Centred block: number Unbounded 34 (tile 25), the words ("2,588 to go." / "Goal met." / "1,206 past 10,000." / "2 laps + 1,000"), miles 11 grey. Dropped for lap 2: dark green (reads as a gap) and brand red (reads as an alert).
    - **Walker**: one figure on the 24 pt glyph grid, round caps and joins, 14 pt on the widget, 12.5 on the tile, grid stroke 3.1 at those sizes, black halo, centred on the line, upright and facing the way it walks (turning it with the loop put it sideways or upside down, dropped). Poses: stand, a six-frame walk cycle, arms up. Widget: no continuous animation; each refresh it moves to the new spot (the system's widget transition slides it) and steps through three poses. In-app tile: real animation, walks to today's count, cheers at the goal, walks in place while steps come in, then stands. Fallback: the runner dot.
    - **Hourly**: 5 AM to 11 PM (night folded into the first bar), white for 250+ an hour, grey under, a dot under the hour now, your usual day as ghost bars (`#232327`) behind; goal met turns the bars green from the hour crossed, "Goal met at 7:44 PM". Words carry distance ("2,588 to go · 3.4 mi"). Medium: number 44, words right, 306 wide chart with 6 AM / Noon / 6 PM / 11 PM.
    - **Stride**: "7.4K" Unbounded 54, rounded down (9,960 shows 9.9K); the walker stands on the horizon line, flag redrawn in the glyph style at the goal; past the goal the line rescales, the flag moves left and the walker walks past it. Under: "7,412 · 3.4 mi".
    - Small Steps, round 3, current (`steps-widget.html` top; `steps-round3-1.jpg` before/after at 21,000, `-2.jpg` walker round the loop and number fit, `-3.jpg` step icon and the name, `-4.jpg` the three styles and the switcher). Still **three styles of one widget**, Track the default, chosen in Edit Widget (Style + Walker); the in-app tile follows the chosen style. Supersedes the round-2 walker, header and chip details above.
      - **Walker inside the track** (round 3, replaced by round 4 below): always upright, pushed inward off the line (its half-width on the sides, its full height on the top and bottom, plus 1.3 pt), so it walks just under the line at the top, stands on it at the bottom, and stands beside it facing the centre on the sides. Nothing crosses the ring or the widget edge. 13 pt on the widget, 11 on the tile.
      - **Walker: CONFIRMED A** (owner's pick; `steps-final.jpg`, `steps-round4-1.jpg`, top of `steps-widget.html`). He rides the lane his progress is on and turns with it, head always to the centre, facing the way he walks. Geometry, for SwiftUI:
        - Progress point: on the lane's centreline (widget outer lane: rounded rect inset 8, corner 14, stroke 5; inner lane: inset 14.5, corner 7.5, stroke 3.6; tile: inset 7 / corner 19 / stroke 4.5 and inset 13 / corner 13 / stroke 3.2), measured clockwise from top centre. θ = the path heading there (0 = moving right, y down); n = inward normal = (−sin θ, cos θ).
        - Anchor: the point between his feet sits on the lane's outer stroke edge, i.e. progress point − n × stroke/2. Figure centre = anchor + n × height/2.
        - Rotation: θ + 180° so his up points along n (upside down along the top, on his side on the sides), then mirrored horizontally so he faces the direction of travel. Corners are arcs, so θ changes continuously and he turns smoothly; nothing snaps.
        - Size: 13 pt tall on the widget, 11 pt on the tile; drawn on the 24 pt glyph grid (figure 22 units tall), stroke 3.1 grid units (≈1.8 pt at 13 pt), round caps and joins, head radius 2.55 units; colour white (amber in tinted mode).
        - Keyline: the same figure drawn first underneath in the surface colour (#0C0C0D widget, #151517 tile), stroke +3.4 units, head radius +1.7, so he reads on the white and the green lanes.
        - Clearance: feet never past the lane's outer edge (5.5 pt from the widget edge on the outer lane); his body reaches at most 18.5 pt in on lap 1 and 25.7 pt on lap 2, inside the round-3 safe area (27 pt from the sides, 33 from top and bottom), so he never touches the name row, number or words.
        - Poses: walk (six-frame cycle in the app; three poses stepped per refresh on the widget), arms up at the goal (top centre, upside down), stand when idle. In the app he animates along the path with the progress; on the widget he moves with the system's transition at each refresh.
        - Options B and C (upright) were drawn and not chosen.
        - **Superseded (owner, TestFlight, Dec 2026):** at a low count A hung upside down under the top lane and read as a bar and a mark. He is now upright everywhere, centred on the lane's line over the start tick and the walked lane (keyline as above), facing right along the top and down the right side, left along the bottom and up the left; 14 pt on the widget, 12 on the tile, so his head and feet stay inside the edge. Tile and small widget alike.
        - **Facing (owner, Dec 2026; `mockups/walker-facing`):** still upright, he now faces in toward the number on both sides: right along the top, left down the right side and along the bottom, right up the left side, the same on lap 2's inner lane. Two flips a lap, at the middle of the top-right corner and of the bottom-left (1,349 and 6,349 steps on the tile's lap): a still tile or widget shows a whole mirrored figure; while he walks the lap as the tile appears he narrows to 20% across the corner's middle third and opens the other way (Reduce Motion: the plain mirror). `WalkerFigure.facesRight` / `turnWidth`.
        - **His trail at a low count (Dec 2026):** upright, a short walked lane still read as a white bar behind him at 312 steps. While the walked lane is under 2.5 of his heights, 85% of it fades in from the start tick as a wedge (35% of the lane's width at 12% white, widening to the full lane in white), so only a sliver of solid white reaches his keyline; the fade shrinks smoothly and is gone by 8 of his heights (about 2,000 steps), so a long walk is the solid lane above. Only on the first straight. Tile and small widget alike (`TrackTrail`).
      - **Track layout**: one centred column inside a safe area (inner lane minus the walker's band, plus 3 pt): name row (red BRUUT + white shoe), the count, the words ("2,588 to go." / "Goal met." / "1,206 past goal." / "2 laps + 1,000" / "10 laps"), miles. The count is Unbounded 32 on the widget (24 on the tile), scaled to fit with 12 pt to spare (10 on the tile), 18 pt minimum (15 on the tile): 9,999 sets at 26, 21,000 at 22, 28,888 at 20.5 and 100,000 at 18. Lap 2 and later laps stay in the inner lane: completed laps emerald, the current lap white.
      - **Step icon**: a solid white sneaker on the 24 pt grid with the sole and two laces cut out (picked over an outline and footprints), 17 pt on the widget and 15 on the tile; used wherever Steps shows an icon.
      - **Name and chip: CONFIRMED** (owner's decision; `steps-final.jpg`). Red BRUUT appears on the Home Screen widget only: BRUUT + the white shoe on the top row (centred on Track, left on Hourly and Stride with the shoe right). The in-app Home Steps tile, in all three styles, shows the white shoe + "Steps" (Inter Semibold 13, white) instead of BRUUT. The "↑ 21%" chip is removed entirely: no chip, and nothing after the miles ("3.4 mi" only). Lap 2 in the inner lane and walker A stay as specified.
      - **Hourly and Stride fit**: Hourly count fits 126 (tile 118), min 18 (16), bars scale to the biggest hour, goal met turns the bars green from the hour crossed. Stride rounds down to one decimal below 100K and shows "100K" from 100,000; past the goal the line rescales, the flag moves left, its ticks hide, and the walker goes past it.
    - Data the widgets need: today's walking distance (new) and the usual day by hour, an average of recent weeks (new); hours today, goal and the week are already in `StepsSnapshot`.
  - **Water** S / M (kind `water`): the Water page's bottle (`bottle()` unchanged, 47 wide small, 58 medium) on the widget floor, the number Unbounded 37 / 48, "of 100 oz", "**42 oz** to go.", white +12 oz (small) or − and Add 12 oz (medium). Goal: "Goal reached" green, the bottle brims. Past it (medium): a low flood, 34 pt, so the words stay on black.
    - **Water styles** (`water-widget.html`, `water-styles-1.jpg` the three styles in four states, `water-styles-2.jpg` beside Steps on Home, the switcher, number fit; `water-drink-size.jpg` your drink). **All three APPROVED by the owner.** Like Steps, the small Water widget has an App Intent option *Style* in Edit Widget: **Bottle (default, recommended)**, Loop, Glasses; the in-app Home Water tile follows the chosen style. Supersedes the small-widget details above where they differ; medium Water and the Water page keep the bottle.
      - Shared rules: water blue `#4AA3FF` (lane/empty `#1D2733`) for water; emerald `#2FD67B` only once the goal is met (the number, the ring or glasses, "Goal met."); no lime, no lilac. Red BRUUT + a white drop on the Home Screen widget only; the in-app tile shows a white drop + "Water" (Inter Semibold 13). The number is Unbounded with a half-size unit ("58oz", "1,890ml") and always fits (tested 0 / 24 / 64 / 128 / 256 oz and 0 / 710 / 1,890 / 3,790 / 7,570 ml with goal 3,000 ml). Words: "**42 oz** to go." / "Goal met." / "**56 oz** over." (Loop: "2 laps + 56 oz" from two goals). Quick-add: the widget's white `#F4F4F5` pill and the tile's chip (`#22303F`, ink `#BFE0FF`) both add *your drink* (see Quick-add size), "+12 oz" by default.
      - **Bottle** (default): `bottle()` 43 wide at right 11, bottom 10; the number at 16/41, Unbounded 36, fits 82 wide (18 min); words at 16/84; white "+12 oz" pill 33 tall at left 12, bottom 12, label fits 90 wide. Goal met: the bottle brims; past it, it spills. Tile: drop + "Water" at 16/16, "+12 oz" chip top right (fits 62 wide), number Unbounded 26 fits 84, words, "of 100 oz" quiet, bottle 30 wide at right 14, bottom 11.
      - **Loop** (the pair for Steps Track): Track's exact lanes (`G3`: widget inset 8 / r14 / stroke 5, inner 14.5 / r7.5 / 3.6; tile 7 / r19 / 4.5 and 13 / r13 / 3.2), clockwise from top centre, a 2.2 pt start tick (`#4B6178`), the blue arc; at the goal one unbroken emerald ring; past it the inner lane: blue for the current lap, emerald for completed ones. The traveller is a white drop (round end 9.6 pt across on the widget, 8.6 on the tile) centred on the lane, turned with the path heading so the round end leads and the tail trails (rotation θ − 90° for a tip-up glyph), with a surface-colour keyline (+3.4 pt). Centred column: BRUUT + drop (tile: drop + "Water"), number Unbounded 30 (tile 24), words, then the white "+12 oz" pill 25 tall (tile: "+12 oz" chip 20 tall).
      - **Glasses** (new): **one glass = one of your drinks**, so "+" always fills exactly one glass and the count follows the size (100 oz at 20 oz = 5 glasses; 64 at 8 = 8). When the goal isn't a whole number of drinks the last glass is smaller (height × √(left ÷ drink), at least 55%) and holds only what is left: 100 oz at 12 oz = eight glasses + a 4 oz one, so the goal is met exactly as the last glass fills (replaces "eight glasses of 12.5 oz", which rounded). Up to nine glasses in one row (widget 126 wide × 21 at left 16, bottom 16; tile 118 × 19); ten to sixteen wrap to two rows (rows 15 / 12.5 tall, 4 apart; the number drops to 32 / 23 and moves up); over sixteen drinks each glass holds two. Glasses 3.6 apart, at most 0.78 × their height wide, tapered 14% each side, a heavy base; filled ones blue with a light meniscus, empty outlines `#33414F`. The next glass to fill is drawn white with a "+" and is the quick-add button (`AddGlassIntent`), so the widget has no other button. All emerald at and past the goal. Number Unbounded 36 (tile 26) at the top left.
      - Recommendation: keep **Bottle** as the default (most Water-like, already the Water page's object); offer **Loop** for people who use Steps Track and want a matched pair; **Glasses** as the simple countable option.
      - **Quick-add size ("your drink")** (`water-drink-size.jpg`, bottom of `water-widget.html`). One saved amount used by every one-tap add: the Water page's white button ("Add 20 oz"), the Home tile chip, the pill on Bottle and Loop, the "+" glass on Glasses, the medium widget's Add and "−", the Lock Screen and the Control Centre button. One amount everywhere, which ends the old 8 oz chip vs 12 oz button split.
        - Default **12 oz / 350 ml**: already WaterStore's default (`defaultQuickAdd`) and what the widget and page say; a can or a glass, about eight taps to a 100 oz goal (8 oz would be thirteen).
        - Set on the Water page: Water settings › **Your drink** (row shows "20 oz ›"), or touch and hold the white Add button. Sheet "Your drink": six presets with a picture that grows with the size, 8 Cup · 12 Can · 16 Glass · 20 Bottle · 24 Big bottle · 32 Jug (metric 250 · 350 · 500 · 600 · 750 ml · 1 L); a custom stepper, 1 oz / 10 ml steps, 4–64 oz (100–2,000 ml); white "Use 20 oz". Picked preset: 2 pt white ring + white check.
        - Widgets follow the app. Edit Widget offers Style only. WidgetKit configuration can't open a keyboard and could only offer a fixed list per widget, which would let two widgets add different amounts; so the size is not a widget option. Changing it in the app reloads every Water widget and the control.
        - One saved size, not two: a second ("glass 8 / bottle 20") would need two buttons or a choice on every widget, and the small widget has room for one. Other amounts are one tap away in the app.
        - Once, without changing it: the Water page chips are one-off adds (the three presets nearest your drink, then Other). Other opens "A different amount": − / + stepper (Unbounded 46), quick sizes 8 · 12 · 16 · 24 · 32, white "Add 16 oz" (once) and a text button "Make 16 oz my drink". Every add shows "Added 20 oz · Undo" for 5 s; "−" takes one drink off; any drink can be removed in Today's drinks (a widget mis-tap is undone there, or with the medium widget's "−").
        - Labels: whole oz or ml; from 1,000 ml in litres ("+1 L", "+1.5 L"). All fit at every preset: the pill shrinks to fit (min 10 pt), the tile chip too (min 9.5).
        - Data the app shares with the widget: `WaterSnapshot.glass` (your drink, ml), `ounces`, `goal`, `milliliters`, `day` already exist and are enough for every style, Glasses included (count and last glass come from goal ÷ glass). Needed in code: presets become 8/12/16/20/24/32 oz and 250/350/500/600/750/1000 ml (`WaterUnit.presets` has 8/12/16/24 and 250/350/500/750); a custom value in range is kept as is (`waterQuickAddMl`); after a change the app saves the snapshot and reloads the `water` widget kind and the control; the control's and Lock Screen's label read `glass`.
      - Open for the owner: the default style (Bottle recommended); the default drink (12 oz recommended); one saved drink size vs two (one recommended).
  - **State** S / M (kind `state`), one per day state: Readiness (score Unbounded 64, band word Inter ExtraBold 17 in its colour, "▲ 6", the straight gauge 20 segments × 11 pt with the white needle; never a ring), Newest record (the gold plate 84 with the set, the lift and "Tonight · +5 lb"), Streak ("11" + "weeks" + "on target" green, this week's 4 segments), Trained, Rest day, Deload ("Same lifts, 10% lighter.", three full bars and an outlined fourth), Up next (= Today small).
  - **Next record** S (kind `next-record`): "250 LB", "Next record · **5 lb** to go", 20 segments, white (gold only once it's a record).
  - **Vs last time** M (kind `battle`): "185 × 8" Unbounded 48, "▲ **5 lb** over last time" (the logger's line), last time's set grey right.
  - **Record board** L (kind `records`): "9 records" (9 in gold), "**2** this month. Heaviest first.", rows 40: a gold plate 22 and a gold set only for this month's records, the change since last month green ("Held" grey).
  - **Heatmap** S / M / L (kind `heatmap`): the count huge, the days as rounded squares (green trained, gold record day, white 5.5% rest, today outlined); large is the year in two halves.
  - **Month** S (kind `month`): "7 of 12", "workouts · **5 to go**", a 16 pt square per workout of the goal (green, gold record, the next one outlined).
  - **Workout track** M (kind `session`) and **Plate load** S (kind `session-small`), mid-workout: the lift Unbounded 30, "SET 3 OF 3 · 70 lb × 10 each", "7 / 20 sets", the track with lift codes under it; the logger's bar drawing with plates a side and "185 LB", or the rest countdown Unbounded 52 with a drain line.
  - **New, not in the code yet:** Strength M (est. max Unbounded 52, "▲ 18 lb in 90 days." green, a dot per session, white, gold where it set a best, dashed guides), Next badge S (the spun-coin blank in gunmetal with the white progress arc, "20 LB TO GO", "Four plates · Deadlift 385 × 3 now"), Rest accessory (Lock Screen).
- Data each new one needs (none is in the App Group snapshots today): Strength needs the lift's est. max per session for 90 days; Next badge needs the nearest unearned badge (name, family, metal, number, progress, the gap); Newest record needs the record's date and the set it beat (the snapshot has today's record string and the board's `thisMonth` only); Steps large's "best hour" and "best day" come from `hours` and `week` as they are.
- **Rendering modes.** Accented (tinted) and clear remove the background and paint content in one colour, so every state also has a word or a shape: lit vs dim segments, the bottle level, "Goal met", the band word, a solid square vs a ringed one. The white button becomes a 1.5 pt outline with a 20% fill and the same verb. The bottle and the plate use `.widgetAccentedRenderingMode(.desaturated)` (they go mono; the level and the struck set still read). The gold-vs-green difference between a record day and a trained day is lost in these modes; accepted.

## Lock Screen (`widgets.html`, `widgets-2.jpg`)
- Accessories are vibrant: white and white at 26% only, on the system's `AccessoryWidgetBackground` (circular). No brand on accessories.
- Circular 72: Steps (the 20 segments bent into a ring, 5 pt, 4.5° gaps; "7.4K" Unbounded 16, "74%"; at goal all lit with a tick over "12.4K"), Water (the bottle's silhouette filled to its level, "58 OZ"), Readiness ("78" Unbounded 24 over a 9-segment straight gauge with the needle; never a ring), This week (the target as 4 ring segments, "2 / OF 4"), Streak ("11 / WEEKS"), Month (12 dots, "7 / OF 12"), Record (plate shape + "235"), Rest (new: "1:24" + "REST", the 20 segments draining).
- Rectangular 160 × 72: a caps row (11 pt, white 72%, subject left, detail right), the number Unbounded 22–26, then 20 segments 9 tall or a 13 pt line. Steps and Water (owner, Dec 2026): the caps at the top, the bar at the bottom and the number between with equal space over and under its digits, at whatever height the system gives (about 60 pt on a phone). Today ("Push Day", "6 lifts · about 48 min"), Steps, Water, Readiness ("78 Ready" + a 24-segment gauge with the band lit), This week (seven 18 pt squares, ticks on trained days), Vs last time, Newest record.
- Inline: one glyph and a line ("Push Day · 6 lifts", "7,412 steps", "58 of 100 oz", "Ready · 78", "2 of 4 this week").
- Controls (Control Centre and the Lock Screen's bottom corners): Start workout (dumbbell) and Add a glass (drop), as coded; Remove a glass stays in Control Centre.

## Live Activity and Dynamic Island (`widgets.html`, `widgets-2.jpg`)
- Banner 364 × 160 (128 for the quiet states), black `#0B0B0C`, corner 24. Header at 15: the red wordmark left, "Push Day · 24:18" right (Inter Semibold 12.5 grey; "Saved" when finished).
- **Log set never moves:** the logger dock's white bar, 48 tall, inset 12, fully rounded, "Log set 2 · **70 × 10**" left (Inter Bold 15, the load Unbounded 15), this lift's sets as a ring round a check at the right (dark ink, done segments solid, others 22%). It shows in lifting, last set, resting, next lift, GO and record; Finish takes its place once every set is in.
- States (the 60 pt above the bar):
  - Lifting: glyph tile 36, the lift Unbounded 19, "SET 2 OF 3 · BEST 75 × 8" caps; "6 / 20 SETS" right; the set track 4 pt.
  - Last set: the same with "LAST SET · 3 OF 3"; the header reads "Last set".
  - Resting: the countdown Unbounded 44 white, "REST / OF 2:00" caps, −15 / +15 / Skip as quiet keys (32 tall, white 9%, r10), a 3 pt white drain line.
  - Next lift: the countdown, "UP NEXT · LIFT 3 OF 6" and the lift name in place of the keys; the bar holds the next lift's first set, ring empty.
  - **Rest over, GO:** "**Rest over.** Set 3 of 3 is up." and the white bar grows to 82 pt with "GO" Unbounded 44 in it and "Log set 3 / 70 × 10" right. Inset, never a red slab. The update carries an `AlertConfiguration` so the screen wakes.
  - New record: the gold plate 56, "New record" gold Inter ExtraBold 15, "**140 × 8** · was 135 × 8", rest still counting at the right. The only gold on the Lock Screen.
  - All sets in: "All 20 sets in" Unbounded 24, the full track (green, the record gold), "Finish · saves to Health" with a flag, white.
  - Finished: "Trained" green with the check disc and "· 20 of 20 sets", "21,340 lb moved" Unbounded 40, the stats row (record count gold). No button; it stays 15 minutes.
  - Still training? (45 minutes idle) and No lift yet: Unbounded 22 question or prompt, a grey line, grey keys (Keep going / Finish, Open Bruut). No white bar: neither is the obvious answer.
- Island expanded: 368 wide, corner 46. Leading (left 22, top 14, max 100 so it clears the camera): the lift Inter Semibold 15 over a caps line; trailing: the clock, the countdown Unbounded 30, "New record" gold, or "Saved". Bottom: the track (inset 22) and the same white bar (inset 14); resting adds the drain and the keys; GO grows the bar to 76. Keyline: white for GO, gold for a record, green when finished, none otherwise.
- Compact (the pill around the camera, about 226 wide): lifting, this lift's sets as three 4 × 14 bars (green done, white current) and the load "70×10"; last set, the bars and "Last"; resting, a grey clock and the countdown white; GO, a white "GO" tag (dark text) and "Set 3" white; record, the plate and "140×8" gold; all in, three green bars and "20/20"; finished, the green check disc and "48m"; still, "?" and "45m" grey; empty, the red mark and the elapsed time.
- Minimal (the 37 pt bubble): the set bars, the countdown, a white disc with a dark "GO", the plate, the green check, "?", or the red mark. The red mark appears only where nothing else names the app (still, empty).
- Not changed from the code: the states and their order (`LiveLook.pick`), every intent, `ContentState` (no new field is needed).
