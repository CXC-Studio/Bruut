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
- Tabs: Home, Train, Progress, You.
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
