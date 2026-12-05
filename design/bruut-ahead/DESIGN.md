# Bruut AHEAD style: design spec

Open `mockup.html` in a browser to see every screen in a phone frame. This file lists the values to build it in SwiftUI. Points below are for a 340 x 736 pt mockup screen; scale to the device.

## Look
- Background: flat black `#070708`. No glows.
- Training days: red wash from the top, about 580 pt tall, fading smoothly to black (eased gradient, no hard line). Top `#FF2A14`, through `#D61B0C`, `#920D08`, `#400707`, to transparent.
- Rest days: same wash in violet, top `#4A33FF`.
- Cards/tiles: `#151517`, corner radius 26, 1 pt inner stroke white at 6%.
- Primary button (only one per screen): lilac `#ECE6F7`, text `#121014`, height 56, fully rounded.
- Done: green `#2FD67B`. No lime anywhere. Water: blue `#4AA3FF` on `#1D2733`.
- Brand red: `#FF2A14` (logo, icon, wordmark off the wash). Replaces coral.
- Grey text: `#B9B9BF` labels, `#8D8D94` captions.

## Type
- Titles and big numbers: Unbounded Bold, tracking about -3.5%.
- Everything else: Inter.
- Wordmark: "BRUUT" in the app's display font (SF Pro condensed, black weight, italic). On Home it is black `#0A0A0B` on the red, 32 pt, top left.

## Push day Home (top to bottom, all left-aligned, 22 pt side inset)
1. BRUUT wordmark top left, avatar "S" 36 pt circle top right.
2. One line: "Fri, Dec 4 · Good evening, Sam", Inter Medium 14, white 86%.
3. "Push Day", Unbounded Bold 54.
4. Stats in one row: "52 min · 6 exercises · 3 muscles". Numbers Unbounded Bold 20, words Inter Medium 13 grey, 22 pt between items.
5. Halftone dot body, upper half only, trained muscles (chest, shoulders, triceps) bright white, the rest dim. Tap opens the full body.
6. Two equal tiles side by side (16 pt from edges, 8 pt gap, 132 tall):
   - Steps: "7,412", "of 10,000 · 74%", "↑ 12%" chip top right, 20 segment bar.
   - Water: "58 oz", "of 100 oz · 58%", "+8 oz" button top right, blue 20 segment bar. Always ounces.
   - Tapping a tile opens its full screen (hourly detail).
7. "Start push day" lilac button, full width minus 16 pt each side.
8. Bottom nav (below).
Nothing scrolls below; the Home fits one screen. No calories or protein anywhere.

## Bottom nav: expanding tab
- Floating frosted pill, centred, 20 pt above the bottom, 58 tall, fully rounded. Fill dark grey at 82% with blur, 1 pt white 9% stroke.
- Tabs: Home, Train, Progress, Health (heart icon). Profile opens from the avatar. No Eat tab.
- The current tab is a white pill (44 tall) with a black icon and its name, Inter Bold 14. The others are grey `#7D7D84` icons only, 50 x 44.
- Same nav on every main screen.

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
3. Action row (56 tall): "−" circle 56 (takes 12 oz off the newest drinks, never below zero) and the one lilac button "Add 12 oz" (the usual glass, set in Water settings).
4. Undo slot under it: "Added 12 oz · Undo" pill for 5 s after any change; the slot keeps its height.
5. By hour (scrolls up from under the nav): label + "58 oz · 6 drinks". 24 bars `#4AA3FF` on slots blue 9%, the hour now dashed. Drag across: one haptic tick per bar, the bar turns white, the others dim to 30%, a callout above it ("2 PM / 12 oz", white `#F4F3F7`, r12). Under it one sentence of maths: "**An hour** since your last drink."
6. Today's drinks, one row per hour, 52 tall: hour stacked (PM / 5, Unbounded 19), a dot per drink (6–9 pt by size), the hour's oz (Unbounded 16) and drinks or time under it. A single drink has × to remove it; a group has a chevron that opens it into chips, 2 per row, 36 tall ("5:50 · 24 oz ×"). Newest 4 hours, then "Show N earlier hours · M drinks". 100 drinks = about 13 rows.
7. Last 7 days: the goal chart (green met, blue short, today dashed, goal a dashed line), scrubbed like Steps, then a row a day (date stacked, state word coloured, detail grey). Then Water settings.
8. Bottom nav (Home tab on).

## Steps (top to bottom; `water-steps.html`)
- No wash: flat black. Lilac bars and the green "done" carry the page; a fourth wash hue would fight the green. No lilac button (nothing to add).
- Header as Water, back button `#1D1D20`.
1. Today's steps, Unbounded Bold 72, white; green `#2FD67B` once the goal is met.
2. The maths, Inter Semibold 18: "**2,588** short of 10,000." / "**Goal met.** **1,206** past 10,000." ("Goal met." in green).
3. Stats in one row like Home: "3.4 mi   6 floors   ▲ 640 vs usual" (numbers Unbounded 18, words Inter 13 grey; vs usual only with 4 weeks of history; no calories).
4. Chart row: "TODAY BY HOUR" label left, D / W / M / Y switch right (32 tall, current a white pill). While a finger is on the chart the switch steps aside for the callout.
5. Chart, full width minus 22 each side, 112 tall. Day: 24 bars, lilac white `#ECE6F7` from 250 steps an hour, grey `#4A4A52` below, the hour now dashed, a dashed "250 an hour" line. Week: 7 bars 26 wide r8, green met, lilac white short, today dashed, days to come empty slots, goal a dashed line labelled "10K". Month and Year the same language. Drag: haptic tick per bar (firmer on a goal-met or best bar), callout "4 – 5 PM / 910 steps", other bars 30%.
6. Insights, over a hairline, 3 columns: best hour or day, the goal streak (green when it includes today), awards (3 newest medals as 26 pt lilac discs; a new one gets a green ring; tap opens All badges).
7. Last 7 days, a row a day, 52 tall: weekday caps over date (Unbounded 19), the state as a coloured word ("Goal met" green, "2,588 to go" / "3,790 short" white, "Excused" grey), detail Inter 12 grey ("10,340 · 4.7 mi").
8. Step goal row, then the bottom nav (Home tab on).
- Week (and Month, Year): the chart row adds the period in one number, "THIS WEEK · A DAY / 8,912" (Unbounded 36) and "**2 of 5** days at 10,000 · ▲ 6% on last week". Today's steps stay on the scrolled header.

## Train (top to bottom; `train.html`)
- Training day: the red wash, as on Home. Rest day: violet. Header as Home's line, no back: "Fri, Dec 4 · Train" Inter Medium 14 at 22, 67; avatar right.
1. The week, 7 squares 36 pt, r12, 8 pt gap, Monday first, the letter inside: green with a dark tick on a day trained, today a 2 pt white ring, a planned day black 30% with a 4 pt white dot, others faint.
2. The maths, Inter Semibold 15: "**2 of 4** this week. 2 to go." (`Voice.week`).
3. Today's workout, Unbounded Bold 48 ("Push Day"), then the stats row like Home: "48 min · 6 lifts · 20 sets".
4. The lifts on one tile, a row each, 40 tall: equipment tile 30 (barbell, dumbbell, cable glyphs), name Inter Semibold 14.5 over its scheme ("4 × 8", 12 grey), the weight Unbounded 16 right with "LB" / "EACH" in 10 pt caps.
5. Grey pills, 34 tall `#1D1D20`: Edit, Empty workout, Details. Under way: Details only.
6. "Start push day", the one lilac button. Under way it reads "Resume" and names the lift and sets.
7. Below, scrolling: Start from (routines and recent), the four quick tiles, your program, other programs, weekly volume.
- Week done (target met): the week becomes the hero. "4 of 4" Unbounded 72 green; "**Week done.** 4 workouts, 2 records." ("Week done." green); stats "3h 14m · 82 sets · ▲ 9% volume"; the squares. A rest day has no lilac button: a Today tile ("Rest day" Unbounded 24, "Next: Pull Day · Mon") with grey pills Train anyway and Empty workout. Then the quick tiles 2 × 2, 60 tall: Exercises (212 lifts), History (14 this month), Records (9, gold), Muscles (82 sets · 7 days). Then Your program with its weeks as capsules (green done, white this one).

## Workout preview (`train.html`)
- Red wash. Header: back, "Fri, Dec 4 · Today"; Edit and Share as 40 pt circles (black 30%) at the right.
1. "Push Day" Unbounded Bold 48, the stats row under it.
2. One tile, a row per lift, 44 tall: tile, name, then "4 × 8 · **185** lb" (weight Unbounded 12.5 white) on one line, so long names never cut. A 28 pt link circle right pairs it into a superset. Tap a row: history, records, how to.
3. A superset is one block on white 3%: "SUPERSET · REST 1:30 AFTER BOTH" caps and Break right, A1/A2 tags and a 2 pt white 28% bracket.
4. "+ Add a lift" ends the tile.
5. One grey line of maths over the button: "About **48 min**. Done by 7:30 PM. Bench Press first."
6. "Start push day", lilac. Then the nav (Train on).

## Logger (`train.html`)
- Flat black, no wash, no nav: numbers read fastest on black. The only colours: lilac (the dock's Log button, or the pad's go key while the pad is up: the one fill), green (done), gold (records). Red only for the trash.
- Done sets in the logger: green `#2FD67B`, never a solid slab: row green 7%, check tile green 18% with a green tick, no hairline; drop sets the same at 5%. "Under last time" stays white. Remove: white word, red trash.
- Header on the back-button line: ⌄ minimise 40 pt `#1D1D20` at 20, 56; "Push Day · 24:18 ›" (taps open the whole workout); Finish, a grey pill, right.
- Lift strip at y 108: a 30 pt tile per lift, 10 apart, a 3 pt line under each filling green with its sets (a finished lift's glyph green too); the current lift ringed white; + tile adds a lift. Tap to jump, hold and drag to reorder. Hairline under it.
- The current lift, the hero, at 160:
  - Meta row: the lift drawing on a 44 pt tile (plays its rep; tap for how to), "SET 2 OF 4" Inter Bold 11 caps white (Done green, Skipped grey), kit and best under it ("Barbell · Best 190 × 6", 12.5 grey), ••• right (Targets, warm-ups, Swap, Skip for today, Move).
  - The name, Unbounded Bold 32, wraps to two lines rather than shrinking (28 for three-word names). Tap for history.
  - Before the first set, one sentence on the target: "**Up 5 lb.** Last time was 180 × 8 on all 4 sets."
- Set table: SET · PREVIOUS · LB · REPS · ✓ caps 10 `#6D6D74` (LB EACH for pairs). Columns 36 / flex / 66 / 52 / 40, 7 apart; rows 48 tall, 52 apart; boxes 40 tall `#1D1D20` r12, numbers Unbounded 17.
  - The set the dock logs: number on a white square, row white 5% with a white 13% ring.
  - The box being typed: 2 pt white ring, lilac caret.
  - Done: row green 7%, boxes lose their fill, numbers white 62%, check tile green 18% with a green tick.
  - Record: row gold 15%, numbers gold, the gold plate on a gold check tile.
  - Previous copies into the set on tap.
  - Footer: "+ Add set" (wide) and "+ Warm-up", white 8% r12, 40 tall. Warm-ups off by default.
- Other lifts fold to one tile, rows 50 tall: tile, name, then "DONE" green caps over "4 sets · 185 × 8", or "3 × 10" grey. Tap opens it. A superset keeps both lifts open, with an A1 / A2 switch in the meta row.
- Swipe a set left: the row slides 84 pt to show Remove (white word, red trash; on white 8%). A long swipe removes it. Undo toast follows. The last set only gives.
- Drop set: hold a set and drag it onto the set above. The target gets a 2 pt white ring and a callout "Let go: drop set of set 2"; the lifted row is `#2A2A2F`, 3.5% bigger, tilted 1.2°, deep shadow. Let go: an indented "↳ D1" row, 40 tall, "10 lb lighter" where Previous goes. No dialog. Toast "Drop set, just for today · Undo" for 5 s, centred just above the dock.
- Dock: one tile r26 `#151517`, 12 from the edges and the bottom, sections over hairlines:
  1. The line, 38 tall: green ▲ and "5 lb **over** last time" ("over" green, "under" white, "Same as last time" grey), detail grey right. Live while typing; after a beat it says "Set 1: 5 lb over last time". A record replaces it with the gold plate, "New record" gold and "140 × 8 · was 135 × 8" (tap: the record sheet).
  2. Rest, idle, 46: timer, "REST 2:00", "Starts when you log a set". Running, 68: "REST" + time Unbounded 26, "next · set 3 · 35 × 12", −15 / +15 / Skip keys (white 8%, r10), a 3 pt drain line.
  3. While the weight is typed: barbells show the plates, 60 tall (one side of the bar drawn, "45 + 25 A SIDE", "Was 45 + 10 + 10 + 2.5", a "Bar 45" tag; tap for the plate loader sheet). Dumbbells open the rack here, 92 tall: the app's dumbbell renders, the size in the middle lifted on a white 7% slot with its number Unbounded 14, the others 70%; flick, a tick per size; ⌄ closes it. Rest keeps running as a slim 42 pt line above the rack.
  4. The action: "Log set 2 · 185 lb × 8", lilac, 56 tall, left aligned, this lift's sets as a ring round a check at the right. Or the pad: 4 × 4 keys 44 tall, 6 apart — digits Unbounded 20 on `#26262A`; −5 / +5 (Lighter / Heavier on dumbbells), Previous, hide, ⌫ on `#1B1B1E`; the go key lilac, "Next", then "Log ✓" on the set's last box.
- Taps to log a set as planned: one, as today.

## Record and Done (`train.html`)
- Record: the page dims to black 90%. The app's gold plate (170 pt) drops from above the screen, lands a third down with one hit, and a gold flash (radial, gold 34% to nothing) blooms behind it: the only glow in the app. In the plate: "140" Unbounded 40 gold, "LB × 8" caps. Under it, on black 90% r20 with a gold 20% stroke: "HEAVIEST YET" gold caps, the lift Unbounded 16, "**5 lb** over your best of 135 × 8." The record set's row stays lit in gold. The dock stays usable (record banner, rest, Log set 2). Gold is the one colour outside the palette, and only for records.
- Done: the red wash again, 520 tall: red opens and closes the workout. Header line "Fri, Dec 4 · Push Day", no back.
  1. State chip (black 32%): green check disc, "Trained" green, "· 20 of 20 sets". A short session says "Saved" in grey with no chip colour.
  2. The weight moved, Unbounded 64: "21,340", then "lb moved. **1,120 lb** more than last Push Day."
  3. Stats row: "48 min · 20 sets · 6 lifts · 1 record" (the record count gold).
  4. Record tile: gold plate 56, "NEW RECORD" gold caps, the lift, "**140 × 8** · 5 lb over 135 × 8"; tap opens it.
  5. "EACH LIFT AGAINST LAST TIME": a row per lift, 42 tall, "4 × 8 · 185 lb" grey, and the change as a word right: "▲ +5 lb" green, "Same" grey, the gold plate and "+5 lb" gold on a record, a "First" tag.
  6. Scrolling: muscles worked, badges, the week, next time's weights, where it saved.
  7. Bottom: Share, a 112 pt grey pill (opens the share card), and Done, the lilac button.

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
7. Scrolling: sleep (two weeks against the 8 h line), "From Apple Health · stays on this phone". A deload suggestion, when it comes, sits above the hero. No lilac button on the tab.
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
4. "Log weight", the one lilac button (scale glyph).
5. TREND · 3 MONTHS with a 1M / 3M / 6M / 1Y / All switch right. Chart 88 tall: each weigh-in a 2 pt grey dot, the trend a lilac `#ECE6F7` line 2.8, today's end a 4 pt lilac dot, the goal a dashed white 42% line labelled "Goal 178" (only when it is near the data), faint 180 / 185 / 190 rules. Drag: one tick per day, a white rule, the day's weigh-in a 5 pt white dot, the other dots 35%, callout "Tue, Nov 10 · trend 185.6 / 186.4 lb". The switch steps aside for the callout.
6. MEASUREMENTS · NOV 29 and "+ Log tape" right. Tiles 2 x 2, 60 tall r20: name, the change right ("▼ 0.5", always white: a bigger arm and a smaller waist are both up to you), the value Unbounded 18 with "in" or "%", a 46 pt sparkline. Pairs read "15.3 · 15.4" (left · right) and drop the sparkline. Tap a tile for its history.
7. Scrolling: the five newest weigh-ins (tap to edit, hold to delete, Show all), Save to Apple Health.

## Log sheet (`health.html`)
- A sheet from y 54, `#111113`, top corners 34, grabber; the page behind at black 62%. Status bar stays white. No nav.
- Top row: "Log" Inter Bold 17, a Weight / Measurements switch, × 36 pt right.
- The number Unbounded 84, left-aligned, "lb" 22 grey, a lilac caret while typing. It opens on the last weight; the first digit replaces it.
- The maths under it, 17: "**0.8 lb** down since yesterday." and grey "Last 184.6 · Thu, 7:38 AM. Type to replace." Out of range: the number and the line turn amber and Save is off.
- Nudges: −1, −0.1, +0.1, +1 as Water's chips (44 tall).
- When row between hairlines: "When · Today, 7:42 AM ›".
- The pad: 3 x 4, keys 48 tall, 6 apart, digits Unbounded 22 on `#26262A`; "." and ⌫ on `#1B1B1E`.
- "Save 183.8 lb", the one lilac button; "Saved to Apple Health too" 11 grey under it.
- Measurements uses the same sheet and pad a field at a time (body fat, neck, shoulders, chest, arms, forearms, waist, hips, thighs, calves; left and right linkable), with the figure showing where to measure. Goal weight and edit use it too.

## Supplements (`health.html`)
- Header back, "Fri, Dec 4 · Supplements", + circle right (add one).
1. "3 of 5" Unbounded 64.
2. "**2 to go:** caffeine before training, magnesium tonight." ("**All taken.**" green when done.)
3. The week as Train's squares, 26 pt, Monday first: green with a dark tick when every dose was taken, filled from the floor in green 32% by the share taken, today ringed white, days to come faint. "22 of 25 / this week" beside it.
4. One tile, TODAY'S STACK: a row each, 50 tall, in the day's order (morning, before training, night, any time): pill tile 30, name over "5 g · Morning", the evidence tag ("Strong", "Some", "Weak"; Bruut's read of the research, never advice; none if unknown), the check tile 36 r11: green with a dark tick once taken, white 8% with a grey tick before. Tap the check to tick; tap the row to edit (name, dose, when; delete). "+ Add supplement" ends the tile.
5. Scrolling: the evidence guide (graded, "I take this" adds one). No lilac button.

## Labs (`health.html`)
- Header back, "Fri, Dec 4 · Labs", + circle right: add a panel from a PDF, a photo of a paper report, or Apple Health. Read on the phone; every value is checked before "Save 8 markers" (that sheet's one lilac button).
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
- No lilac button. Records, badges, the heatmap, maxes and recaps live on Progress, not here.

## App icon (`health.html`)
- Pushed from Profile. Header back, "Fri, Dec 4 · App icon".
1. The carousel: each icon on a drawn phone 250 wide (grey body, black screen with a faint top light, island, 9:41), the icon at its real 60 pt in the middle of a 3 x 3 home grid of faint tiles, "Bruut" under it. The neighbours peek at both edges at 90% and 45%. The phone fades into a hairline at y 398. Swipe: it snaps with a tick.
2. Dots under it, the current one a white 18 pt pill.
3. The name Unbounded 48, its one line Inter 15 grey ("Gold is for records. You know the rule.").
4. Over a hairline, the state: locked, the maths ("**1 more record** and it's yours." with the count in gold for Gold, white for the workout icons), a 10 segment bar, "9 of 10 records. The newest was tonight: …". Earned and not in use: the one lilac button "Use Blackout". In use: "In use" green.
5. Footer, 12.5 grey: "Earn new icons by training. They're never for sale."

## Progress (top to bottom; `progress.html`)
- A main tab, so it wears the day's wash like Home and Train (red on a training day, violet on a rest day). Every page behind it is flat black: gold, green and the dot body carry those pages.
- The pattern on every Progress page: a huge numeral (Unbounded Bold 112, tracking -6%), the noun beside it (Unbounded 24) and its state under the noun as a coloured word (Inter Bold 15). Gap between numeral and noun 12% of the numeral's size, noun top at 29% of it.
- Header as Train: "Fri, Dec 4 · Progress" at 22, 67; avatar right. Scrolled: black behind it, "11 weeks on target" on the right.
1. Hero: the streak, "11" + "weeks" + "on target" (green). Under it the maths, Inter Semibold 18: "**3 of 4** this week. One more by Sunday makes it 12."
2. Twelve weeks, oldest left: a column per week, 18 wide, of 4 bars 7 tall (3 apart, r2.5), one per workout of the target, green when done; this week's still-to-come bars dashed white. "Sep 14" left and "This week" right, 11 pt.
3. Stats row as Home: "44 workouts · 9 records · ▲6% stronger" (records gold), 13 pt gaps.
4. Estimated maxes, one tile, 2 × 2 cells split by hairlines: the four main lifts (Bench Press, Back Squat, Deadlift, Overhead Press). Name 12.5 grey, the max Unbounded 28 + "LB", "▲ 18 lb" green (over 90 days, said in the tile's label), a 50 × 22 lilac-white line of the 90 days ending in a white dot. A cell opens the lift. "All lifts ›" opens the lift list.
5. Scrolling: the doors (below), then the nav (Progress on).
- Doors, in this order, nothing else on the tab:
  - Calendar tile, 164 tall: "19" Unbounded 44, "workouts in 5 weeks", "5 record days" gold; the last 5 weeks as 18 pt squares (r5) on the right with weekday letters.
  - Records, Badges, Muscles: three tiles in a row, 136 tall. Title + chevron, a picture of what is behind (the gold plate 56; the newest gold medal with two earned shapes fanned behind; this week's dot body, chest up), the count (9 plates in gold, 14 of 32, 82 sets).
  - Monthly recap tile: "November" Unbounded 24, "**17 workouts** · ▲ 1 on October", four week bars (the latest white).
  - Year in Iron row, 66 tall: a "2026" tile, "Your year, page by page. Opens Dec 26." It opens the pages when the year is ready.
- Train's quick tiles (History, Records, Muscles) open these same pages.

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
4. The chart, 86 tall: a 10 pt dot per session, lilac white, gold where it set a new best; nothing drawn between them. Dashed guides at two round values, labelled right. Months under it. Drag: one tick per session, the session's dot gets a gold ring if it was a best (else white), a line up to the callout ("Fri, Nov 6 · 185 × 9 / 241 lb"), the other dots dim to 30%. Letting go keeps that session.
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
- The family is the shape: round (records), a plate with a centre hole (barbell weight), hex (dumbbells), shield (body weight), flame (weeks on target), octagon (workouts). The numeral Unbounded inside, caps under it.
- Earned: lilac white, dark numeral. Records: gold. Not yet: `#1D1D20` with a white 16% edge and a grey numeral. This replaces the app's steel, bronze, silver and gold ladder (the spec keeps gold for records); the rung is said in words ("Rung 4 of 4").
- Detail sheet (r34, `#151517`, grabber, ×): the medal 92, "PLATES · RUNG 4 OF 4" caps, the name Unbounded 26, "Not earned yet" or the date. The maths: "**20 lb** to go. Your heaviest is deadlift 385 × 3." A 20-segment lilac bar and "95%". The ladder as four small medals with their dates (the current one on white 7%). What it is, then how it's counted, grey. Share appears only once earned; no lilac button before.

## Muscles (`progress.html`)
- Black. Hero: "82" + "sets" + "this week". "**13 of 15** muscle groups trained."
- Switches in one row: Trained / Recovery, and 7 days / 4 wks.
- The halftone dot body as on Home, front and back side by side, 156 × 240 each, "FRONT" and "BACK" caps under. Dot brightness by sets: none 17%, 1–4 42%, 5–9 70%, 10+ 100% and slightly larger dots. Recovery shows recently worked and recovering muscles instead.
- Tap or drag across the body: the muscle under the finger stays bright, the rest dim to 45%, a callout ("Chest / 16 sets") sits above the figure. The row under the figures says it: "Chest **On target**" (green; "Building", "Low" white or grey, "Very high" white), the lifts that made the sets ("Bench 4 · Incline 3 · Fly 4 + D1 · Dips 4"), the number right. Every muscle follows as a row (the way in without tapping the body); a row opens the muscle's sheet.

## Monthly recap (`progress.html`)
- Black. Header with back: "Fri, Dec 4 · Monthly recap"; Share as a 40 pt circle right, so no lilac on the page.
1. "NOVEMBER 2026" caps, ‹ › 32 pt circles right (the next month greyed until it's over).
2. Hero: "17" + "workouts" + "▲ 1 on October" green. Always against your own month before, never other people. Once the strength score exists it can lead instead.
3. "Every week on target, and **4 records**." (records gold). Stats row: "14h 10m · 331k lb · 356 sets".
4. Volume by week: "▲ 6% on October" green right; a bar a week, 44 wide, r10, lilac white 42%, the latest white, the value over each (Unbounded 12), the week under.
5. Records: a row per record, 46 tall: gold plate 28, the lift over its day, the set gold right.
6. Overview, Body and Strength as tabs further down (Body and Strength as in the app, with their "on the way" notes).

## Exercise library (`library.html`)
- Black, no wash: it sits behind Train, like the pages behind Progress. No lilac: picking a row is the action.
- Browse is a pushed page from Train's Exercises tile, with the nav (Train on). Header: back `#1D1D20`, "Fri, Dec 4 · Exercises".
1. Hero as on Progress, numeral 92: "107" + "lifts" + "each with / a how-to" grey. The count is `ExerciseLibrary.all.count` (107); the dumbbell filter makes it "51 lifts / with dumbbells". The numeral never shrinks (`flex: none`); a long state wraps to two lines instead.
2. Search, 44 tall, `#1D1D20`, fully rounded: "Search 107 lifts or a muscle" (matches names and muscles, as now).
3. Two chip rows, 34 tall, scroll sideways: muscles (All, Chest, Back, Shoulders, Biceps, Triceps, Quads, Hamstrings, Glutes, Core), then kit with glyphs (Barbell, Dumbbells, Kettlebell, Cable, Machine, Bodyweight), a hairline, stations (Squat rack, Flat bench, Incline bench, Smith machine, Leg press). On is white with dark text and a × on a kit chip; never a colour.
4. A tile per muscle in the library's order, "CHEST" caps and the count (Unbounded 12 grey) right. Rows 48 tall: kit tile 30, name Inter Semibold 14.5 over the kit line ("Dumbbells · a pair", 12 grey), and on the right your last top set from this phone ("185 × 8" Unbounded 14 over "Dec 4" 11 grey), else a chevron. A home gym missing a station: the kit line becomes "No incline bench at home" in amber and the row dims to 62% (`HomeKit.missing`); the lift stays listed.
- Searching: the hero collapses; the field gets a 2 pt white ring, a lilac caret and a × circle. One sentence counts: "**17 lifts** have "press" in the name." The muscle chips become the result counts ("All 17", "Chest 7", "Shoulders 7"...). In each name the match stays white and the rest drops to 62%. No match: "No lift by that name yet. Try the muscle instead..." as now.
- Swap (from the logger's •••): a sheet from y 54 (`#111113`, top corners 34, grabber, × 36 right; the logger behind at black 62%). "SWAP OUT" caps, the lift Unbounded 30, then the maths: "**10 dumbbell lifts** for shoulders. Its superset with Tricep Pushdown breaks." Opens on the lift's kit and muscle (both chips on). Every row ends in a 32 pt swap circle (white 9%, ⇄), so a tap reads as "swap", not "add". The lift being swapped and any lift already in the workout dim with an "In this workout" tag. Swaps work until the lift has a set logged (`swapLift`).

## How-to (`library.html`)
- Black, no nav: a reading page pushed from the lift page's art tile. Header: back, "Fri, Dec 4 · How to"; a "History ›" pill (32 tall, `#1D1D20`, dot-chart glyph) at the right opens the lift page, mirroring the art tile there that opens this page.
1. The lift, Unbounded 40. Under it, Inter 14: "**Chest**, with front delts and triceps." (from `LiftGuide.main` / `helpers`).
2. The art slot: a tile 308 x 150 with the halftone dot body, front and back upper halves side by side, no words in it. Main muscles full white, helpers mid (66%), the rest 15%. It stands in for a demonstration until Bruut makes its own (`DemonstrationProvider` is empty): no borrowed drawings, no "coming soon". When a demonstration ships it takes this tile and the figure moves under it.
3. Sections, each a caps label with a grey note right ("Barbell · rack · bench", "4 steps"): Setup, How to do it, Key cues, then Common mistakes, the safety line, Swap for (same movement) and the source line below the fold. Every item is a numbered line: the number Unbounded 12.5, the text Inter 13 / 1.36, white 88%. All text is `LiftHowToData` word for word; a lift without coaching says so, as now.

## Programs (`library.html`)
- Black, pushed from Train's "Your program", nav (Train on). Header "Fri, Dec 4 · Programs". No lilac on the list.
1. Your program as the hero: "YOUR PROGRAM · WAVE 3" caps, the name Unbounded 40 over two lines, the wave as four bars (8 tall, green done, white this week, `#2C2C31` to come, the fourth labelled "LIGHTER"), then the maths, 16: "**Week 3 of 4.** Next is bench day: a top set of **205 × 1+**, then 5 × 10." Only Training Max Waves has this state (`ProgramState` wave, week, day; weights from the training max, here 90% of a 241 estimate = 215). Any other chosen program shows "4 days a week · Ongoing · Intermediate" in place of the bars and the sentence.
2. Grey pills: "Check your maxes" (waves only), "Use my own plan".
3. Days filter chips: All, 3 days, 4 days, 5+ days.
4. "MORE PROGRAMS 7" tile, rows 56: name Inter Semibold 14.5 over `who` (12 grey, one line), days right ("3–4" Unbounded 16 + "DAYS" caps) over minutes. Fitting programs first (`KitFit.ordered`).
- No program chosen: the "Picked for you" program takes the hero's place, with no bars.
- Dumbbells only (`KitFit.dumbbellFirst`): the hero is "My plan" (Unbounded 48) and the sentence is plain: "**No program fits dumbbells only yet.** All 8 are built on the barbell lifts." Grey under it: "So Train builds your days from the lifts you log, on the dumbbells you own." Pills: "51 dumbbell lifts ›" (the library on the dumbbell filter) and "Your dumbbells" (Equipment). Each program row carries "Needs a barbell, rack and bench" in amber, name 75%. No invented dumbbell program.
- A program (detail): header "Fri, Dec 4 · Program". Level and cycle caps, the name Unbounded 40, the blurb 14 white 72%, then "4 days a week · 65 min" and "✓ Fits your kit" in green (or "Needs a barbell, rack and bench" in amber). THE WEEK tile: a row per day, Monday first, 30 tall: weekday caps, the day's letter on a 26 x 24 tile (`TrainingProgram.week`), what the day is and its reps right; rest days grey. How it moves (the three rules, numbered) and the miss line follow below. Over the button, grey 12.5 centred: "Replaces **Training Max Waves** from your next workout. Your log stays as it is." (`Voice.programStart`). "Start program", the one lilac button. On the program you're on there's no button: "You're on this program", Check your maxes, Use my own plan.

## Plan editor (`library.html`)
- Train's Edit opens a sheet from y 54 over Train (the red wash shows dimmed above it). No nav.
1. "Edit today" Inter Bold 17, × 36 right. The name Unbounded 34 with a pencil (tap to rename). Stats: "6 lifts · 20 sets · 48 min".
2. "LIFTS, IN ORDER" caps, "Hold to drag" right. One tile, rows 46: grip (≡) left, name Inter Semibold 14 over "sets of 8 · 185 lb" (12 grey), a sets stepper (− 4 +, 32 tall, white 8%, number Unbounded 15, 1 to 12 sets), and the 28 pt link circle that pairs the lift with the next one. A superset is the preview's block: white 3%, "SUPERSET · REST 1:30 AFTER BOTH" and Break, A1 / A2 tags and the bracket.
3. Drag: the lifted row is `#2A2A2F`, 3.5% bigger, tilted 1.2°, deep shadow, as in the logger. Swipe a row left for Swap and Remove; a workout keeps at least one lift.
4. "+ Add a lift" pill ("from 107" right) opens the library.
5. Grey over the buttons: "Start opens this plan, today and next time." Then "Routine" (a 112 pt grey pill, save as a routine) and "Save 6 lifts", the one lilac button.

## Splash (`splash.html`, `splash-1.jpg`, `splash-2.jpg`)
- Four launch animations. Each takes 1.2 s or less and lands on the push day Home with no cut. The splash is Home with its pieces held back, not a black sheet over it. The splash's BRUUT is drawn in exactly the place and type of Home's wordmark at the end, so the swap at 1.2 s matches pixel for pixel. Same rules as `SplashPlan`: cold launch only, nothing on a warm return, a tap plays out the rest in 0.2 s, and each concept's 0 s frame is also the static launch screen.
- Brand red `#FF2A14` (the wash's top stop) everywhere the splash has colour: the wordmark off the wash, the plates, dots, bloom and icon mark. Red on black has to become Home's black on red without ever being red on red, so the letters flip at a line: above the line they are black on the wash, below it red on black.
- Home comes in from the floor up (nav, button, tiles, body, stats, title, greeting, avatar), 30 ms apart, each rising 14 pt over 0.32 s, so the top lines arrive last, just behind the wordmark.
- **A · Load and slam.** On black, one steel bar (the launch screen). 0–0.26 s: three red plates a side, on the 11° slant, slide on from both ends, biggest first, 50 ms apart, and stop hard against the collars. 0.26–0.36: the bar lifts 18 pt. 0.36–0.46: it drops 46 pt. 0.46, the slam: the screen jolts 5 pt (damped), the bar flexes 7 pt, BRUUT (70 pt) punches in from 150% on the bar, and a thin red floor ring goes out. 0.46–0.90: the day's wash is uncovered by an ellipse 1.6 times wider than tall, growing from the hit, with a bright 6 pt front lit only on its rising side. 0.55–0.72: the bar falls out of the bottom. 0.60–1.02: BRUUT rises to 20, 54 and shrinks to 32 pt; it crosses a fixed line 262 pt down, and the letters flip from red to black as they pass it. 0.68–1.20: Home comes in.
- **B · Dot swarm.** On black, about 600 faint red dots scattered round the edges (launch screen). 0–0.44 s: they fly in, each on its own small curve, and lock into a halftone BRUUT (108 pt, the body's 4.6 pt hex grid). 0.44–0.62: a light passes across the word. 0.58–1.08: the word's top rows fly up and fuse into the 32 pt wordmark (dots turn black, grow until they merge, then the solid word takes over). The rest fall into the exact dots of Home's halftone body, white where the muscles worked and 20% elsewhere. 0.56–1.00: the wash fades down from the top. 0.74–1.20: Home's other pieces come in.
- **C · Racked (recommended).** BRUUT, 86 pt red, held 24 pt high (launch screen). 0–0.24 s: it drops, speeding up. 0.24: it lands: an 8% squash, a 2 pt dip, and one red bloom behind it (an ellipse, 26% at most, gone by 0.62). 0.24–0.52: one small rebound, then still. 0.48–0.94: it rises and shrinks to Home's spot. 0.50–1.06: the wash pours down. This is Home's own wash, uncovered from the top by a mask with a 20 pt soft front. 0.74: the front meets the rising word 167 pt down, where the red is already bright; above the front the letters are black, below it still red. 0.74–1.20: Home comes in.
- **D · Through the B.** The app icon's mark (three plates and the B, traced from `AppIcon.png`), 180 pt wide, plates apart (launch screen). 0–0.34 s: the plates slide right and clack onto the B at 0.12, 0.23 and 0.34; each clack nudges the B 2 pt. 0.34–0.46: a wind-up to 94%. 0.44–1.02: the mark grows 34 times, aimed at the middle bar of the B, as a window: black outside it, Home inside it. Its red fill clears by 0.74 into the wash's red, the same colour. 0.44–1.20: Home settles from 112% to full size behind it.
- Reduce Motion, all four: the concept's still (the loaded bar and BRUUT, the dotted word, the word at rest, or the icon mark) fades in over 0.2 s, holds to 0.6, and cross-fades into Home by 0.85. No movement, jolt, ring, bloom or zoom.
- Recommendation: build C. It is the calmest and the most Bruut, and it uses only the wordmark, a spring, a gradient and two masks. Its BRUUT simply becomes Home's, and the red-to-black flip happens on full red, so the wordmark never sits red on red. Keep A for a big moment (the first launch after onboarding). B is the hardest to make crisp and the costliest to draw. D is the best first launch from the home screen because it starts on the icon.
- Build notes: C needs a text mask (two copies of the wordmark, each clipped at the ink line), `.mask` on the wash with a moving `LinearGradient`, and the spring. A adds a few `Shape`s, an elliptical mask on the wash and a screen offset. B is a `Canvas` in a `TimelineView` with about 1,400 precomputed dots; the word's dots come from rasterising the wordmark once. D masks Home with the icon's polygons, scaled about a point in the B's middle bar. The splash wordmark has to share Home's exact baseline and tracking, or the swap shows.
