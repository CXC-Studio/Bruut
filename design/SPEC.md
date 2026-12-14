# BRUUT design spec (build 18)

The measured values the app follows, distilled from the approved mockup rounds (Home 34, Train 17, Progress 07,
Library 17, History 11, Health 06, Profile 03, Logger 14/16, nav-31). Points on the 402 × 874 phone unless the
small phone (SE, 375 × 667) is named.

## Tokens

| Token | Value |
|---|---|
| Page | #0C0C0D, flat |
| Card | #101012, raised/main #121214, 1 pt edge #2E2E32, radius 22, padding 16 |
| Grey key / input | #1D1D20 (inputs use the card fill and edge) |
| Red | #FF2A14, only where it does a job (Start, the nav's current tab, the B mark). Red key height 52 |
| Green | #2FD67B: done / trained |
| Old gold | #C99A3E: records only. Small gold text Inter/SF 700 12 |
| Greys | white, #B9B9BF (units, sub-lines), #9A9AA1 (eyebrows, card labels, facts) |
| Spacing | 4 / 8 / 12 / 16 / 24 / 32, ink to ink. Label 8 above its object. Gutter 16 |

## Type

- Names and big numbers: Unbounded Bold. Home hero name 64 (58 under 874 tall, 51 on the SE); page titles 34;
  row and tile numbers 22; card numbers 30–34. Tracking −4 to −5 %.
- Text: SF Pro (the mockups draw Inter at the same sizes). 16/600 muscles line · 15/500 greeting and date ·
  15/800 caps +7 % on Start · 14/500 facts · 13/600 small values · 12/600 #B9B9BF units and sub-lines ·
  11/700 caps +9 % eyebrows and card labels. Nothing under 11.

## Glass nav

- 58 tall capsule, centred, 7 inside padding, nav top = screen height − 97 on the phone (601–659 on the SE).
- Current tab: solid red pill 44 tall with a black icon and its name (14/700). Others: icon only, white 90 %, 50 × 44.
- Icons (nav-glass `IC`): house; horizontal barbell (22 × 14: plates 4 × 8, bar 14 × 3); three rising bars
  (18 × 16); heart with the pulse cut out.
- Glass: system Liquid Glass with a dark tint and only a tight contact shadow `0 2 6 black 45 %`. No fade, scrim,
  gradient or panel behind the nav or the workout bar. Coloured content behind it must not glow through (the tint
  is denser than the mockup's 46 % because the system glass blurs less than the mockup's 12).

## Clearance (shared rules §3, §7, §10, and the home-indicator rule of 12 Dec)

- At rest, a line of text is ≥ 4 above the nav's level top edge or wholly below it; ≥ 2 outside the rim or ≥ 2
  behind it. The home indicator counts as an edge (4 above, 2 below).
- The only lever is where the page rests when it appears: ±12 (±24 on the SE), chosen once, from the real line
  boxes (`progressLine()` marks a line; `progressRest` picks the rest). Never stretch gaps or drop content for it.
- Solid pinned edges (rest band, keypad, Start key, pinned header): edges cut boxes, never letters.
- Pinned header on pushed pages: page black down to 115 (73 SE) with a 1 pt hairline at 114 (72).

## Components

- Lift tile: 40 pt, 1 pt #2E2E32 edge, no fill, the lift's own figure (shared set `LiftFigures`, from
  sub-library/fig07.js and icons.js). No two lifts in one list share a figure.
- Lift row: tile, name over a grey detail line on the left, weight on the right centred on the row's centre line,
  level with the chevron. Chevron down opens in place; chevron right goes to another page.
- Title block (pushed pages): back button, 16, eyebrow (11/700 caps), 8, title (Unbounded 34), 8, facts
  (15/500 grey), 16, first card. Gaps above and below stay equal.
- Train hero name: one size per program, the largest of 40 / 34 / 28 at which every day's name fits on one line
  beside the barbell; a name too long at 28 drops the barbell and runs full width at 26 (24 SE).
- Start says only "START". It sits directly under the last lift; too many lifts fold into one
  "N more lifts" row above it.
- Logger pad: 1 2 3 ⌫ / 4 5 6 +5 / 7 8 9 −5 / (. or Previous) 0 (Previous or hide) Next.
  The point shows on a kilogram weight; pounds are stored whole.

## Health (round 06 without readiness, sleep, labs and supplement advice)

Home's header → body-weight trend card (number, weekly change, Add weight, trend chart, first and last
weigh-in) → protein range card (from the protein calculator; nothing to log) → Home's steps and water rows →
MORE card (Calculators, Measurements, Supplements as a plain log). Steps, Water and Body pages: title block,
then one card holding the day's number, sentence and chart.
