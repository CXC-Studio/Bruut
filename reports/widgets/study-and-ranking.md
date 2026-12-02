# Box Box Club widgets: what makes them look so good, and the Bruut version

This is a design exploration only: mockups and notes. No app code was changed.

It's based on the owner's two reference images:
- the grid of F1 widget and Live Activity cards
- the dark dot-matrix, rings and helmet composition

Only the principles are borrowed. None of their logos, artwork, layouts or F1 content appears in the Bruut mockups. All numbers on the sheets are sample numbers.

## Part 1: why they look so good

1. **The same header every time.** The logo sits top left and a short caps tag ("RACE") sits top right, with a thin line under them. You know whose widget it is, and what kind of moment it is, before you read anything else. Because the header never changes, the body below it can change completely without the set looking messy.

2. **One idea per widget.** Green flag. Safety car. Battle for first. Driver of the day. Each card answers one question. None of them tries to be a dashboard.

3. **Colour is the news, not decoration.** The cards are near-black. Colour only appears as a full-width band, and the band *is* the message:
   - green: track clear
   - yellow: safety car
   - red: session stopped
   - purple: fastest lap

   You can read the state from across the room before reading a word. When nothing is happening, the card stays black.

4. **Two type sizes, far apart.** Very heavy, narrow capitals for the one thing that matters ("SAFETY CAR", "+0.785"). Then one small, quiet line under it ("Lap Incident · Lap 1/50"). There's almost no in-between size, and that contrast is most of the polish.

5. **Numbers are the hero.** "+0.785", "58%", "07 16 50", "1266 PTS" are big, tight and slanted. They're only coloured when the colour means something (green = gaining).

6. **One bold pictogram.** A flag, a car, a no-entry sign: a single solid symbol, as heavy as the title, set to one side. It's a second way to read the state, not an illustration.

7. **A strict grid with thin dividers.** In the leaderboard, the columns (position, team mark, 3-letter code, gap, tyre) line up exactly. Hairlines separate things instead of boxes. Short codes like VER and PIA keep it dense without clutter.

8. **A cut-out hero, used sparingly.** "Driver of the day" places a cut-out photo on the dark card, running off the edge. They do it on one card, not on every card.

9. **Dark, smoky depth.** The black isn't flat: a faint warm smoke drifts across it, like light on carbon fibre. That gives depth without glow and without shadows on the content.

10. **Dots for progress.** "58% · 3/24 Grand Prix completed" is drawn as dots. Each dot is one real event, so you can count your progress instead of reading an abstract bar.

## Part 2: how each principle became Bruut

**Header.** Bruut's own **BRUUT** wordmark sits top left. It's drawn from the brand-kit letter shapes and slanted 11°. A caps tag sits top right (PUSH, RECORD, WEEK 49, LAST SET), with a hairline under them.

The wordmark is all white on widgets. On the splash screen the two U's are coral, but on widgets coral stays reserved for buttons.

**Colour.** Bruut's colours already *are* states, so the bands map straight across:
- **Coral**: only when the band itself is the action (START, LOG SET, GO, +12 oz).
- **Gold**: records, nothing else.
- **Green**: done (trained, goal met, streak, workout complete, Ready).
- **Amber**: Hold. Back off is the same amber with diagonal hatching, so it reads as heavier without using red or coral.
- **Steel grey**: resting, rest day, deload.
- **Water blue**: water only.

No band means an ordinary moment.

**Type.** The display face (heavy, condensed, italic: SF Pro Condensed Heavy Italic in the app, Barlow Condensed ExtraBold Italic standing in for it in the mockups) is used for titles and numbers. A plain system face is used for one-line subtitles, and tiny spaced capitals for labels.

**Pictograms.** There are two kinds:
- Bold solid icons drawn for these mockups: check, record plate, moon, readiness gauge, drop, stepped bars.
- Bruut's own exercise drawings (ExerciseArt), set in a small dark tile so the thin lines read as one token.

**Leaderboard → Record board.** Columns are rank, lift tile, 3-letter code (DL, SQT, BEN, ROW, OHP), best set, change vs last month (green ▲), and a gold plate when the record is this month's.

**"Battle for first" → Battle.** Last time on the left, today on the right, the gap in the middle in green.

**Driver of the day → Lift of the week.** Bruut's 3D equipment renders are the cut-out: the hex dumbbell normally, the gold plate when the gain is a record.

**Dot matrix → Month, Week and Sets.** One dot per workout of the month (gold dot on a record day), one segment per workout of the week, one dot per set per muscle.

**Rings + huge number → Week rings.** The week's volume is the hero. A ring closes green when it's done. Records count in gold.

**Smoke.** The cards are #0E0E0E with a faint warm smoke texture and a warm top-left falloff. There's no glow, and no coloured shadow on content. (The owner said they're not a fan of glow.)

**Lock Screen.** iOS draws Lock Screen widgets in a single tint, so colour can't carry state there. State survives as shape instead: filled = done, outlined = next, segments and dots you can count.

## Part 3: what was made

All mockups are 2× PNGs, drawn at real iPhone 17 Pro point sizes. They're built from HTML by `build.cjs` (with `home.cjs`, `lock.cjs`, `live.cjs` and `lib.cjs`), and `all.cjs` makes the overview.

| Sheet | Contents |
|---|---|
| `ideas-home.png` | 01–12: Today (large and medium), Trained, New record, Rest day, Deload, Ready, Hold, Back off, Streak, Water (rising band and goal met) |
| `ideas-home-2.png` | 13–22: Record board, Battle, Week rings, Heatmap (medium and small, redesigned), Lift of the week (dumbbell and gold plate), Sets per muscle, Month dots, Next up |
| `ideas-lock.png` | A Lock Screen composition, plus 6 circular, 6 rectangular and 4 inline widgets |
| `ideas-live-activity.png` | States 1–4: set ready, resting, rest over (GO), new record. Each shows the Lock Screen banner, Island expanded, compact and minimal. |
| `ideas-live-activity-2.png` | States 5–8: last set of the lift, next lift up, still training?, workout complete |
| `ideas-standby.png` | The rest timer full screen in StandBy; Ready + Month widgets at 2× |
| `ideas-all.png` | All six sheets on one overview |

### How the sheets were reviewed

I looked at each sheet against the references and fixed what fell short. There were three rounds.

**Round 1 problems:**
- The card smoke didn't render at all; the cards were flat black. It's now a real texture.
- The exercise drawings were scratchy at 24 pt. They now sit in tiles.
- The readiness icons were too small.
- The week rings collapsed.
- The record board had dead space at the bottom.
- The Next up widget was unlabelled.

**Round 2 problems:**
- The lift name in the expanded Island ran under the camera. It's now shortened and clear of it.
- The New record banner was overcrowded.
- The Lock Screen gallery overflowed.
- The Live Activity sheet was taller than 3× its width, so StandBy moved to its own sheet.

**Round 3 problems:**
- "Back off" was a muddy brown. It's now hatched amber.
- The columns were rebalanced.

Compared with the earlier `widgets.png`, every widget now has:
- the BRUUT header and tag
- one idea
- a hero number or a state band
- strict hairline rows

### Still short of the references

- **Pictograms.** Box Box's team marks are solid, bold logos. Bruut's exercise drawings are thin line art, and even in tiles they're the weakest element. A set of solid, single-weight lift glyphs (at least for the big 6 lifts) would close that gap.
- **Fonts.** The display face here is a stand-in. Check the real SF Pro Condensed Heavy Italic in the Simulator; it's a little wider.

## Part 4: top 8, ranked

Effort: **S** is about a day, **M** a few days, **L** a week or more. "Have it" means Bruut already stores the data.

| # | Idea | Effort | Data it needs | Have it? |
|---|---|---|---|---|
| 1 | **Live Activity state set** (sheets C, states 1–8): steel rest band, coral GO band, gold record band, LAST SET dots, next-lift card, green done card; matching Island compact, minimal and expanded | M | States 1–5 use today's ContentState (GO = stale while resting; last set = set == of; next lift = resting with set == 1) | 1–6: yes. **New fields:** `volume`, `records`, `finishedAt` (done card); `lastLogged` + a shorter stale window + a Finish intent (still training?); optional `nextLiftArt` |
| 2 | **Today** (01 large, 02 medium): plan rows and a coral START band | S–M | The day's lift list (name, sets × reps, top weight, pictogram) | Partly. The snapshot has the workout name and a one-line detail; the lift list must be added |
| 3 | **State band**, one adaptive small/medium widget: shows Trained, New record, Rest day, Deload, Streak or Readiness, whichever is true today (03–10) | M | Today's log, record flag, program week (deload), streak, readiness | Yes. The priority order between states needs one decision |
| 4 | **Record board** (13) | M | Best set per main lift, best a month ago, record-this-month flag, a 3-letter code per lift | Sets yes. The codes are a small new table. Pick one rule for "best": heaviest set or estimated 1-rep max |
| 5 | **Battle** (14): you vs last time on one lift | S | The last two sessions' top sets for the most recent lift | Yes (LiftHistory) |
| 6 | **Lift of the week** (17, 18) with a 3D render cut-out | M | Biggest top-set gain this week; record flag | Yes. The renders (about 0.5 MB) must be added to the widget extension's assets |
| 7 | **Week rings** (15): volume hero, workouts / volume / sets rings, records in gold | S–M | Week volume, sets and workouts, last week's values, durations, records | Yes. Durations only exist for logs that have a start time (newer logs) |
| 8 | **Month dots** (20), with the Lock Screen month ring and week segments (B) | S | Workouts this month, monthly goal, record days | Yes. The goal is derived (weekly target × weeks); say so in the copy |

**Also mocked, below the top 8:**
- Water as a rising band
- The heatmap redesign (16, 22)
- Sets per muscle (19)
- Next up (21)
- The rest of the Lock Screen set
- StandBy (the rest timer full screen is a strong extra once #1 exists)

## Needs data Bruut doesn't have

- **"Next: LEGS · tomorrow", or a countdown like "Lights out in 07 16 50".** Bruut has a weekly target and a session rotation, not a schedule. The mockups say "Next up", never "tomorrow" or a time. A countdown would need planned training days.
- **Per-muscle weekly targets.** Bruut counts sets per muscle but has no target per muscle. Sets per muscle shows counts only, with no %.
- **Live Activity: workout volume, record count and finish time on the done card, the time of the last logged set, and a Finish button.** These need new ContentState fields and one new intent. The session already knows the values when the workout finishes.
- **3-letter lift codes.** These need a small lookup table, or an abbreviation rule.
- **Lift list in the widget snapshot** (for Today) and **per-lift bests** (for the Record board, Battle, Lift of the week). The data exists in the app but isn't written to the widget App Group yet.
