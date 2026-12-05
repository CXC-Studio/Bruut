# Bruut AHEAD style: design spec

Open `mockup.html` in a browser to see every screen in a phone frame. This file lists the values to build it in SwiftUI. Points below are for a 340 x 736 pt mockup screen; scale to the device.

## Look
- Background: flat black `#070708`. No glows.
- Training days: red wash from the top, about 580 pt tall, fading smoothly to black (eased gradient, no hard line). Top `#FF2A14`, through `#D61B0C`, `#920D08`, `#400707`, to transparent.
- Rest days: same wash in violet, top `#4A33FF`.
- Cards/tiles: `#151517`, corner radius 26, 1 pt inner stroke white at 6%.
- Primary button (only one per screen): lilac `#ECE6F7`, text `#121014`, height 56, fully rounded.
- Done sets: lime `#D4F542`. Water: blue `#4AA3FF` on `#1D2733`.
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
   - At the goal: "Goal reached" Inter Bold 15 lime above the number. Past it: the bottle brims, runs over the lip and down the outside, and the card floods from the floor up behind the bottle and the words (25% of the card at 150%, 50% at 200%, full from 300%). Flood `#3B8FF0` to `#11387F`, light surface line `#B4DCFF`, tilts with the phone.
2. Quick add, 4 chips in a row (44 tall, `#1D1D20`, 8 pt gap): "+8 oz", "+16 oz", "+24 oz", "Other" (custom amount, either way).
3. Action row (56 tall): "−" circle 56 (takes 12 oz off the newest drinks, never below zero) and the one lilac button "Add 12 oz" (the usual glass, set in Water settings).
4. Undo slot under it: "Added 12 oz · Undo" pill for 5 s after any change; the slot keeps its height.
5. By hour (scrolls up from under the nav): label + "58 oz · 6 drinks". 24 bars `#4AA3FF` on slots blue 9%, the hour now dashed. Drag across: one haptic tick per bar, the bar turns white, the others dim to 30%, a callout above it ("2 PM / 12 oz", white `#F4F3F7`, r12). Under it one sentence of maths: "**An hour** since your last drink."
6. Today's drinks, one row per hour, 52 tall: hour stacked (PM / 5, Unbounded 19), a dot per drink (6–9 pt by size), the hour's oz (Unbounded 16) and drinks or time under it. A single drink has × to remove it; a group has a chevron that opens it into chips, 2 per row, 36 tall ("5:50 · 24 oz ×"). Newest 4 hours, then "Show N earlier hours · M drinks". 100 drinks = about 13 rows.
7. Last 7 days: the goal chart (lime met, blue short, today dashed, goal a dashed line), scrubbed like Steps, then a row a day (date stacked, state word coloured, detail grey). Then Water settings.
8. Bottom nav (Home tab on).

## Steps (top to bottom; `water-steps.html`)
- No wash: flat black. Lilac bars and the lime "done" carry the page; a fourth wash hue would fight lime. No lilac button (nothing to add).
- Header as Water, back button `#1D1D20`.
1. Today's steps, Unbounded Bold 72, white; lime `#D4F542` once the goal is met.
2. The maths, Inter Semibold 18: "**2,588** short of 10,000." / "**Goal met.** **1,206** past 10,000." ("Goal met." in lime).
3. Stats in one row like Home: "3.4 mi   6 floors   ▲ 640 vs usual" (numbers Unbounded 18, words Inter 13 grey; vs usual only with 4 weeks of history; no calories).
4. Chart row: "TODAY BY HOUR" label left, D / W / M / Y switch right (32 tall, current a white pill). While a finger is on the chart the switch steps aside for the callout.
5. Chart, full width minus 22 each side, 112 tall. Day: 24 bars, lilac white `#ECE6F7` from 250 steps an hour, grey `#4A4A52` below, the hour now dashed, a dashed "250 an hour" line. Week: 7 bars 26 wide r8, lime met, lilac white short, today dashed, days to come empty slots, goal a dashed line labelled "10K". Month and Year the same language. Drag: haptic tick per bar (firmer on a goal-met or best bar), callout "4 – 5 PM / 910 steps", other bars 30%.
6. Insights, over a hairline, 3 columns: best hour or day, the goal streak (lime when it includes today), awards (3 newest medals as 26 pt lilac discs; a new one gets a lime ring; tap opens All badges).
7. Last 7 days, a row a day, 52 tall: weekday caps over date (Unbounded 19), the state as a coloured word ("Goal met" lime, "2,588 to go" / "3,790 short" white, "Excused" grey), detail Inter 12 grey ("10,340 · 4.7 mi").
8. Step goal row, then the bottom nav (Home tab on).
- Week (and Month, Year): the chart row adds the period in one number, "THIS WEEK · A DAY / 8,912" (Unbounded 36) and "**2 of 5** days at 10,000 · ▲ 6% on last week". Today's steps stay on the scrolled header.

## Train (top to bottom; `train.html`)
- Training day: the red wash, as on Home. Rest day: violet. Header as Home's line, no back: "Fri, Dec 4 · Train" Inter Medium 14 at 22, 67; avatar right.
1. The week, 7 squares 36 pt, r12, 8 pt gap, Monday first, the letter inside: lime with a dark tick on a day trained, today a 2 pt white ring, a planned day black 30% with a 4 pt white dot, others faint.
2. The maths, Inter Semibold 15: "**2 of 4** this week. 2 to go." (`Voice.week`).
3. Today's workout, Unbounded Bold 48 ("Push Day"), then the stats row like Home: "48 min · 6 lifts · 20 sets".
4. The lifts on one tile, a row each, 40 tall: equipment tile 30 (barbell, dumbbell, cable glyphs), name Inter Semibold 14.5 over its scheme ("4 × 8", 12 grey), the weight Unbounded 16 right with "LB" / "EACH" in 10 pt caps.
5. Grey pills, 34 tall `#1D1D20`: Edit, Empty workout, Details. Under way: Details only.
6. "Start push day", the one lilac button. Under way it reads "Resume" and names the lift and sets.
7. Below, scrolling: Start from (routines and recent), the four quick tiles, your program, other programs, weekly volume.
- Week done (target met): the week becomes the hero. "4 of 4" Unbounded 72 lime; "**Week done.** 4 workouts, 2 records." ("Week done." lime); stats "3h 14m · 82 sets · ▲ 9% volume"; the squares. A rest day has no lilac button: a Today tile ("Rest day" Unbounded 24, "Next: Pull Day · Mon") with grey pills Train anyway and Empty workout. Then the quick tiles 2 × 2, 60 tall: Exercises (212 lifts), History (14 this month), Records (9, gold), Muscles (82 sets · 7 days). Then Your program with its weeks as capsules (lime done, white this one).

## Workout preview (`train.html`)
- Red wash. Header: back, "Fri, Dec 4 · Today"; Edit and Share as 40 pt circles (black 30%) at the right.
1. "Push Day" Unbounded Bold 48, the stats row under it.
2. One tile, a row per lift, 44 tall: tile, name, then "4 × 8 · **185** lb" (weight Unbounded 12.5 white) on one line, so long names never cut. A 28 pt link circle right pairs it into a superset. Tap a row: history, records, how to.
3. A superset is one block on white 3%: "SUPERSET · REST 1:30 AFTER BOTH" caps and Break right, A1/A2 tags and a 2 pt white 28% bracket.
4. "+ Add a lift" ends the tile.
5. One grey line of maths over the button: "About **48 min**. Done by 7:30 PM. Bench Press first."
6. "Start push day", lilac. Then the nav (Train on).

## Logger (`train.html`)
- Flat black, no wash, no nav: numbers read fastest on black. The only colours: lilac (the dock's Log button, or the pad's go key while the pad is up: the one fill), coral (done), gold (records).
- Done sets in the logger: coral `#FF6B4A` (`Sprint.coral`), never lime and never a solid slab: row coral 7%, check tile coral 20% with a coral 28% hairline and a coral tick; drop sets the same at 5%. "Under last time" stays white.
- Header on the back-button line: ⌄ minimise 40 pt `#1D1D20` at 20, 56; "Push Day · 24:18 ›" (taps open the whole workout); Finish, a grey pill, right.
- Lift strip at y 108: a 30 pt tile per lift, 10 apart, a 3 pt line under each filling coral with its sets (a finished lift's glyph coral too); the current lift ringed white; + tile adds a lift. Tap to jump, hold and drag to reorder. Hairline under it.
- The current lift, the hero, at 160:
  - Meta row: the lift drawing on a 44 pt tile (plays its rep; tap for how to), "SET 2 OF 4" Inter Bold 11 caps white (Done coral, Skipped grey), kit and best under it ("Barbell · Best 190 × 6", 12.5 grey), ••• right (Targets, warm-ups, Swap, Skip for today, Move).
  - The name, Unbounded Bold 32, wraps to two lines rather than shrinking (28 for three-word names). Tap for history.
  - Before the first set, one sentence on the target: "**Up 5 lb.** Last time was 180 × 8 on all 4 sets."
- Set table: SET · PREVIOUS · LB · REPS · ✓ caps 10 `#6D6D74` (LB EACH for pairs). Columns 36 / flex / 66 / 52 / 40, 7 apart; rows 48 tall, 52 apart; boxes 40 tall `#1D1D20` r12, numbers Unbounded 17.
  - The set the dock logs: number on a white square, row white 5% with a white 13% ring.
  - The box being typed: 2 pt white ring, lilac caret.
  - Done: row coral 7%, boxes lose their fill, numbers white 62%, check tile coral 20% with a coral tick.
  - Record: row gold 15%, numbers gold, the gold plate on a gold check tile.
  - Previous copies into the set on tap.
  - Footer: "+ Add set" (wide) and "+ Warm-up", white 8% r12, 40 tall. Warm-ups off by default.
- Other lifts fold to one tile, rows 50 tall: tile, name, then "DONE" coral caps over "4 sets · 185 × 8", or "3 × 10" grey. Tap opens it. A superset keeps both lifts open, with an A1 / A2 switch in the meta row.
- Swipe a set left: the row slides 84 pt to show Remove (trash and the word in red on white 8%). A long swipe removes it. Undo toast follows. The last set only gives.
- Drop set: hold a set and drag it onto the set above. The target gets a 2 pt white ring and a callout "Let go: drop set of set 2"; the lifted row is `#2A2A2F`, 3.5% bigger, tilted 1.2°, deep shadow. Let go: an indented "↳ D1" row, 40 tall, "10 lb lighter" where Previous goes. No dialog. Toast "Drop set, just for today · Undo" for 5 s, centred just above the dock.
- Dock: one tile r26 `#151517`, 12 from the edges and the bottom, sections over hairlines:
  1. The line, 38 tall: coral ▲ and "5 lb **over** last time" ("over" coral, "under" white, "Same as last time" grey), detail grey right. Live while typing; after a beat it says "Set 1: 5 lb over last time". A record replaces it with the gold plate, "New record" gold and "140 × 8 · was 135 × 8" (tap: the record sheet).
  2. Rest, idle, 46: timer, "REST 2:00", "Starts when you log a set". Running, 68: "REST" + time Unbounded 26, "next · set 3 · 35 × 12", −15 / +15 / Skip keys (white 8%, r10), a 3 pt drain line.
  3. While the weight is typed: barbells show the plates, 60 tall (one side of the bar drawn, "45 + 25 A SIDE", "Was 45 + 10 + 10 + 2.5", a "Bar 45" tag; tap for the plate loader sheet). Dumbbells open the rack here, 92 tall: the app's dumbbell renders, the size in the middle lifted on a white 7% slot with its number Unbounded 14, the others 70%; flick, a tick per size; ⌄ closes it. Rest keeps running as a slim 42 pt line above the rack.
  4. The action: "Log set 2 · 185 lb × 8", lilac, 56 tall, left aligned, this lift's sets as a ring round a check at the right. Or the pad: 4 × 4 keys 44 tall, 6 apart — digits Unbounded 20 on `#26262A`; −5 / +5 (Lighter / Heavier on dumbbells), Previous, hide, ⌫ on `#1B1B1E`; the go key lilac, "Next", then "Log ✓" on the set's last box.
- Taps to log a set as planned: one, as today.

## Record and Done (`train.html`)
- Record: the page dims to black 90%. The app's gold plate (170 pt) drops from above the screen, lands a third down with one hit, and a gold flash (radial, gold 34% to nothing) blooms behind it: the only glow in the app. In the plate: "140" Unbounded 40 gold, "LB × 8" caps. Under it, on black 90% r20 with a gold 20% stroke: "HEAVIEST YET" gold caps, the lift Unbounded 16, "**5 lb** over your best of 135 × 8." The record set's row stays lit in gold. The dock stays usable (record banner, rest, Log set 2). Gold is the one colour outside the palette, and only for records.
- Done: the red wash again, 520 tall: red opens and closes the workout. Header line "Fri, Dec 4 · Push Day", no back.
  1. State chip (black 32%): lime check disc, "Trained" lime, "· 20 of 20 sets". A short session says "Saved" in grey with no chip colour.
  2. The weight moved, Unbounded 64: "21,340", then "lb moved. **1,120 lb** more than last Push Day."
  3. Stats row: "48 min · 20 sets · 6 lifts · 1 record" (the record count gold).
  4. Record tile: gold plate 56, "NEW RECORD" gold caps, the lift, "**140 × 8** · 5 lb over 135 × 8"; tap opens it.
  5. "EACH LIFT AGAINST LAST TIME": a row per lift, 42 tall, "4 × 8 · 185 lb" grey, and the change as a word right: "▲ +5 lb" lime, "Same" grey, the gold plate and "+5 lb" gold on a record, a "First" tag.
  6. Scrolling: muscles worked, badges, the week, next time's weights, where it saved.
  7. Bottom: Share, a 112 pt grey pill (opens the share card), and Done, the lilac button.

## Health (top to bottom; `health.html`)
- No wash: flat black, on the tab and on every page behind it except Water. Readiness carries the colour (lime Ready, amber Hold or Back off). A wash would either fight that word or repeat it, and it must not echo Water's blue or the red and violet days.
- Header as Train: "Fri, Dec 4 · Health" at 22, 67, avatar right (36 pt, `#1D1D20` on black). No back.
1. Readiness, the hero. The score Unbounded Bold 96 at 17, 98 (tracking -6%). Right of it, from x 172: "READINESS ›" caps 11, the band word Inter ExtraBold 24 in its colour ("Ready" lime `#D4F542`, "Hold" / "Back off" amber `#FFB340`), then "▲ 6 on yesterday" Inter 13 grey. Tap opens Readiness.
2. The gauge at y 212: 32 segments across 296 pt, 5.2 wide, 16 tall, r2.5. The band the score is in is lit in its colour (92%); the other bands are white 13%. A white needle 5 x 30 at the score with a 2.5 pt black ring. Under it the band names, Inter Bold 9.5 caps: BACK OFF at 0, HOLD at 50, READY at 70; the current one coloured. Never a ring: a score is not progress. Same 70 / 50 thresholds as `ReadinessBand`.
3. The sentence, Inter Semibold 18: "**Push Day** runs as written." (Hold: "**Push Day** keeps its weights, one set lighter." Back off: "**Swap to a technique day.**").
4. Stats row like Home: "7:24 sleep · 64 HRV · 58 resting HR".
5. Home's steps and water tiles, identical to Home item 6 (same tile, chip, numbers, 20 segments, `+8 oz`). Tapping opens Steps and Water as designed.
6. One tile, three rows 52 tall (glyph tile 34, name Inter Semibold 15 over a grey line, the number right):
   - Body: "▼ 0.6 lb a week", "184.2 LB", and a 32 pt + circle (white 8%) that opens the log sheet.
   - Supplements: "Caffeine next", "3 of 5" Unbounded 15 over five 7 pt dots (lime taken, grey ring not yet), chevron.
   - Labs: "Nov 18 · 8 markers", "2 high" Inter Bold 13 amber (or "All in range" grey), chevron.
7. Scrolling: sleep (two weeks against the 8 h line), "From Apple Health · stays on this phone". A deload suggestion, when it comes, sits above the hero. No lilac button on the tab.
- No readiness yet: the hero says "No reading yet" in grey with why and "Connect Apple Health" as a grey pill; never a number.

## Readiness (`health.html`)
- Pushed from the hero. Header back `#1D1D20`, "Fri, Dec 4 · Readiness".
1. Score 96 and the band word as on the tab; under the word "▲ 6 on yesterday" and "7-day average 73" (13, grey, numbers white). The same gauge at 212.
2. "**Run Push Day** as written." 18, then the why in grey 13: "Sleep and HRV are inside your normal. Breathing is a touch high, but one reading never changes the plan."
3. LAST NIGHT, "vs your 30-day normal" right. A row each, 50 tall: glyph tile 30, name over "Normal 6:50 – 7:40" (11.5 grey), a 52 pt range bar (track `#26262A`, your normal white 34%, the value a 9 pt dot: white inside, amber outside), the value Unbounded 16 with its unit caps, the change under it: "▲ 9 min" lime when it is the better way, "Above normal" amber when outside. Order: Sleep, HRV, Resting HR, Breathing.
4. THIS WEEK: Train's 36 pt squares with the score inside (Unbounded 13), lime or amber at 14% with the number in the colour, today ringed white, days to come faint.
5. Scrolling: sleep score, "Guidance from your sleep, HRV and resting heart rate. Not a diagnosis."

## Body (`health.html`)
- Header back, "Fri, Dec 4 · Body", a "?" circle right (what trend weight means).
1. Trend weight Unbounded 72 ("184.2", "lb" Inter 20 grey).
2. "**Down 0.6 lb** a week. **6.2 lb** to 178." The rate is lime only when it heads toward the goal; otherwise white. Nothing is ever red.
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
2. "**2 to go:** caffeine before training, magnesium tonight." ("**All taken.**" lime when done.)
3. The week as Train's squares, 26 pt, Monday first: lime with a dark tick when every dose was taken, filled from the floor in lime 32% by the share taken, today ringed white, days to come faint. "22 of 25 / this week" beside it.
4. One tile, TODAY'S STACK: a row each, 50 tall, in the day's order (morning, before training, night, any time): pill tile 30, name over "5 g · Morning", the evidence tag ("Strong", "Some", "Weak"; Bruut's read of the research, never advice; none if unknown), the check tile 36 r11: lime with a dark tick once taken, white 8% with a grey tick before. Tap the check to tick; tap the row to edit (name, dose, when; delete). "+ Add supplement" ends the tile.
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
4. Over a hairline, the state: locked, the maths ("**1 more record** and it's yours." with the count in gold for Gold, white for the workout icons), a 10 segment bar, "9 of 10 records. The newest was tonight: …". Earned and not in use: the one lilac button "Use Blackout". In use: "In use" lime.
5. Footer, 12.5 grey: "Earn new icons by training. They're never for sale."
