# Design review 1: Home, onboarding, app shell, design system

Read-only, against HEAD 0df31e7. Screenshots are build 29. Code paths are under `/home/user/Bruut/ios/GymMaxx/`. Shots are under `/tmp/claude-0/s/346013115643/scratchpad/shots/`: `screens/` is the standard iPhone, `compact/` is the SE.
"Both" means both sizes. Effort is S/M/L. Animation points are from code only; nothing was run.

**Overall.** The identity is strong: black page, one hero, Unbounded numbers, a figure for each lift. Home on a training day is near best in class. Onboarding, the rest day and day one fall short: they show clipped text, blank slots and weak actions. Most fixes are small.

## Ratings

| Screen | Grade | Why |
|---|---|---|
| home | A- | Clear order: day, workout, first lift, Start. "a side" wraps alone |
| home-kg | A- | Same, and the plate line fits |
| home-dumbbells | A- | Clean, but bare "5 5 5" means little to a newcomer |
| home-live | B+ | Good progress picture; timer, Resume, date and nav are all red |
| home-go | B | The white Go pill and red Resume compete for one action |
| home-done | B+ | Lovely gold moment, but the ring cuts across today's medal |
| home-rest | C+ | Laid out as a training day; tomorrow's 285 is the loudest thing on it |
| home-first | C+ | Good advice line; the row under the glyphs is blank except "BW" |
| home-free | B- | START doesn't say it opens an empty workout |
| home-scroll | B+ | Big gap between "This week" and its number |
| Home on SE (all) | B- | "suppleme…" cut off; half-hidden text shows around the nav |
| ob-1, ob-1-keyboard, setup | C | Continue nearly invisible, three exits, field label in the wrong place |
| ob-2 | B | Clear tiles; two goal lines say nothing |
| ob-2-unanswered | C+ | Disabled button is about 1.6:1 against its fill |
| ob-3 | B+ | Simple and fast |
| ob-4 | B+ | Best question screen: large number keys and one honest sentence |
| ob-5 | D | Preview text runs off the screen |
| ob-5-home | D | Same, plus a switch cut square and touching the chips |
| ob-6 | D | Same clipping; empty circles look like checkboxes but do nothing |
| ob-7 | A- | Real first workout, one red Start |
| ob-7-large | B- | Words grow but the heading doesn't; Start and "Go to Home" are cramped |
| refresh-* | C | Pulley art is an A; Start disappears and leaves a hole in the hero |
| rest-go | B+ | Unmistakable |
| Tab bar | B+ | Handsome; the tap targets move with every selection |

**Screenshot staging, not app bugs. Please don't "fix" these in the app.**
- ob-4 to ob-6 show 5 lit days and "0 of 4" after "6 days". `.github/v13c/screens.sh` passes `-daysPerWeek 6` as a launch argument, which arrives as a string. `as? Int` then fails and falls back to 4 (`Model/TrainingLog.swift:83`, `Model/ProgramChoice.swift:77`). Real taps store an Int. Make the staging write an Int, or these shots will keep misleading reviewers.
- home-first shows "0 lb lifted · 3 of 6 done" because it reuses a demo week.
- home-live shows a pull workout titled "Push Day".

---

## A. Defects, ranked

**A1. The onboarding preview runs off the screen.**
- Shots: ob-5, ob-5-home, ob-6 (both).
- Code: `Features/Home/HomeCardStrip.swift:40-43, 102-107, 132`. `ViewThatFits` falls back to its last option even when that doesn't fit, and `.fixedSize()` stops it truncating.
- Change: when the title is known, show minutes and lifts only ("29 min · 6 lifts") and drop the lift name. Remove the 45/55 column widths: title with `layoutPriority(1)`, then `Spacer(minLength: 8)`, then facts. Replace `.fixedSize()` with `.lineLimit(1)`, and add `.clipShape(shape)`.
- Benefit: removes the most visible bug in the first two minutes. Effort S. Risk low.

**A2. Start vanishes during pull to refresh.**
- Shots: refresh-ready, -ready-rm, -loading, -done (both). About 75 pt of empty hero.
- Code: `Features/Home/HomeCardViews.swift:435, 486`; `DesignSystem/PullRefresh.swift:53-62`. The stated reason ("pushed down beside the nav it would show as white bars") is out of date: Start is now red and inside the card.
- Change: delete both `.refreshSlot()` calls, then the unused modifier, `RefreshSlot` and `RefreshWalk.slotOpacity`.
- Benefit: the main action never disappears. Effort S. Risk low; remove `GymMaxxTests/RefreshWalkTests.swift:352-360` with it.

**A3. Half-hidden text shows around the nav on the SE.**
- Shots: all compact/home*, both sizes of refresh-*. "This w… …ress" and the top of "55.0k" sit around the pill.
- Code: `DesignSystem/Shell.swift:71-73`. The fade reaches only 72% beside the pill.
- Change: stops 0 → 0, 0.22 → 0.80, 0.40 → 0.97, 1 → 1.0. On compact, also cut `Features/Home/HomeView.swift:281` from 28 to 20.
- Benefit: the nav looks deliberate on every tab. Effort S. Risk: affects all tabs, so check Train and Progress at mid-scroll.

**A4. "3 of 5 suppleme…" is cut off on the SE and shrunk on the standard phone.**
- Shots: all compact/home*, all home* (its words are visibly smaller than "steps").
- Code: `Features/Home/HomeQuietLine.swift:17, 80, 102-104`.
- Change: `word: "of 5 taken"` ("supplements" stays in VoiceOver), and `"none added"` when empty. Remove `minimumScaleFactor(0.75)`. Widths [98, 72, 124] → [104, 84, 104].
- Benefit: one type size, nothing cut. Effort S. Risk: "taken" relies on the green bar for context. If the owner wants the noun, use "of 5 supps".

**A5. The pull-up bar switch touches the chips and is cut square on the right.**
- Shots: ob-5-home (standard).
- Code: `Features/Onboarding/OnboardingFlow.swift:589-594`.
- Change: make it one more `ObWashChip(title: "Pull-up bar", on: pullUpBar)` inside the `ObFlow` above, keeping `homePullUpBar` and the hint. Keep the rack-and-bench condition, or always show it. Count it in "3 of 9".
- Benefit: one control type per question. Effort S. Risk: check UI tests that look for a switch.

**A6. The onboarding step count changes under you.**
- Code only: `Features/Onboarding/OnboardingFlow.swift:36-42, 241, 298-303`; `Features/Onboarding/OnboardingPayoff.swift:47`.
  - Without the Health step, questions show 5 bars and the payoff shows 6.
  - Once Health is connected, `asksHealth` turns false, so 6 bars become 5 during the Health step itself.
- Change: work out `total` once when the flow opens (`@State`) and pass it to both. Better, hide the bars on the payoff, since setup is finished.
- Benefit: honest progress. Effort S. Risk low.

**A7. The Health ticks are never seen.**
- Code: `Features/Onboarding/HealthStepsAsk.swift:90-98`; caller `OnboardingFlow.swift:299-302`. Three ticks land 55 ms apart, and the page slides away 55 ms after the last, before a 350 ms spring can finish.
- Change: space ticks 120 ms apart, then hold 600 ms before returning. Skip the hold under Reduce Motion.
- Benefit: the one success moment in setup is visible. Effort S. Risk low.

**A8. Disabled Continue is almost invisible.**
- Shots: ob-2-unanswered (both), setup. Measured words #37373A on fill #0E0E0F.
- Code: `DesignSystem/OnboardKit.swift:361-369`. It sets grey3 on 4% white, then `.plain` plus `.disabled` dims it again.
- Change: fill `BruutColor.chip` (8%), words `grey2`, and a style that doesn't dim (`BruutSecondaryStyle(height: 56, strong: true)` with an `isEnabled` branch).
- Benefit: people can see there is a next step. Effort S. Risk low.

**A9. The selection ring is drawn across today's record medal.**
- Shots: home-done (both).
- Code: `Features/Train/TrnTab.swift:399-409`. The ring overlays a tile that already carries its medal (`DesignSystem/BruutKit.swift:656`).
- Change: draw the ring behind the medal. Pass `record: false` to the tile and apply `.bruutMedalPin(size: 13, ring: behind, dx: 3, dy: -3)` after the ring overlay when `d.record`.
- Benefit: the trophy sits on top. Effort S. Risk low.

**A10. Train's medals have a grey smudge around them.**
- Shots: train against home, Friday's tile, at 4x.
- Code: `Features/Train/TrainTab.swift:71` leaves `behind` at its default `surface` (#121213), but build 29 moved the strip onto the page (#09090A).
- Change: pass `behind: BruutColor.homePage` there. Line 195 needs the same only if that strip also sits on the page.
- Benefit: clean cut-out, identical to Home. Effort S. Risk none.

**A11. The week strip jumps 4 pt between Home and Train.**
- Shots: home and train.
- Code: `Features/Home/HomeView.swift:253, 285` (10 + 4) against `Features/Train/TrainTab.swift:73` (6).
- Change: one token, `BruutMetrics.stripTop = 10`, and the same scroll top padding on both.
- Benefit: the strip stays still when you switch tabs. Effort S. Risk low.

**A12. "a side" wraps onto its own line, and the card grows with it.**
- Shots: home, home-rest, refresh-* (both). home-kg fits, so its Start sits higher.
- Code: `Features/Home/HomeLineup.swift:95-97, 156-160, 494-501`.
- Change: `name` "Deadlift · 1 × 5"; `detail` is plates only, written compactly: "2×45 + 25 + 5 a side", with non-breaking spaces in "a side".
- Benefit: stable card height and Start position across most days. Effort S. Risk: update the lineup word tests; long names may take two lines.

**A13. Day one's lineup has blank slots and a lone "BW".**
- Shots: home-first (both).
- Code: `Features/Home/HomeDays.swift:336` blanks every value except "BW".
- Change: on day one, show each lift's reps ("5", "8", "12") under a small "reps" note. Simpler: hide the value row when no lift has a weight, and drop `BW` too.
- Benefit: a new user's first Home looks finished. Effort S. Risk low.

**A14. The avatar and chevrons miss the right margin.**
- Shots: every tab header. The avatar ends 4 pt inside the card edge, the quiet line's chevron 4 pt, the "Progress" chevron 2 pt.
- Code: `DesignSystem/Controls.swift:226`; `Features/Home/HomeQuietLine.swift:48, 63`.
- Change: `.frame(minWidth: 44, minHeight: 44, alignment: .trailing)` on the avatar. Remove the 2 pt side padding, and right-align the chevron in its frame.
- Benefit: one clean right edge. Effort S. Risk: check any `ProfileButton` used away from a trailing edge.

**A15. START is drawn three ways.**
- Shots: ob-7 against home and train. Home uses a sharp triangle with a 12 pt gap; the payoff uses the rounded SF Symbol with about 8 pt; Train's gap differs again.
- Code: `Features/Home/HomeCardViews.swift:424-427, 439-441, 476-479`; `Features/Onboarding/OnboardingPayoff.swift:81`.
- Change: one `BruutPlayLabel("Start")`: `BruutGlyphView(.play, size: 15)`, spacing 12, glyph capped at 20 pt for large text. Use it for every Start and Resume.
- Benefit: the most important button is always the same. Effort S. Risk none.

**A16. The payoff card is 4 pt wider per side than the Home card it turns into.**
- Shots: ob-7 against home-first.
- Code: `OnboardingPayoff.swift:94` and `OnboardingFlow.swift:227` use `Space.gutter` (16); Home uses `m.gutter` (20 / 16). The UI audit notes the gutter; the new point is the visible mismatch.
- Change: use `m.gutter` in both. Also raise the payoff foot's `VStack(spacing: 2)` (line 79) to 8.
- Benefit: setup hands over to Home without a shift. Effort S. Risk: recheck kit chips wrapping on the standard phone.

---

## B. Upgrades, ranked

**B1. A rest day that feels like rest.**
- Shots: home-rest (both). Code: `HomeDays.swift:621-628`; focus line in `HomeCardViews.swift`.
- Change: remove the 44 pt weight and focus line on rest days (`m.focus = nil`). Keep "Rest". Under it, one 15 medium grey1 sentence from the existing `coachLead`, for example "3 of 6 done. Pull tomorrow, 29 min." Then tomorrow's glyphs at 24 pt grey2 without weights, then "Train anyway" at 48 tall.
- Benefit: the screen answers "do I train today?" at a glance. Effort M. Risk: loses tomorrow's top weight; tapping tomorrow in the strip still shows it.

**B2. Fix onboarding's first screen.**
- Shots: ob-1, ob-1-keyboard, setup. Code: `OnboardingFlow.swift:243-253, 286-296, 332-359`; `App/TrainingAccessView.swift:56`.
- Change:
  - Put "First name" inside the field as its prompt (`Text("First name").foregroundStyle(grey3)`) and remove the label pinned to the right (348-351).
  - Remove the Skip chip. Keep Continue enabled: "Continue without a name" when empty, "Continue" once typed.
  - Rename "Quick log" to "Log a workout now".
  - Add one line under the question, 15 medium grey1: "Four questions, then your first workout."
- Benefit: one way forward and a reason to go on. Effort S. Risk: the `obSkip` tests and the release-evidence quick-log check need updating.

**B3. Make Continue look like the main action. TASTE: owner decides.**
- Shots: ob-1 to ob-6. Code: `OnboardKit.swift:339-370`.
- Change: enabled Continue is `text` (#F2F2F3) with `ink` words, 17 bold. Red stays for Start on the payoff.
- Rationale: at 14% grey the enabled button still looks disabled. The app already uses white for "forward": the pad's Next, the Go pill, picked answers.
- Against: the code says "Never white, never red". If the owner keeps grey, A8 is the minimum. Effort S. Risk: ob-4's picked number key is also white, so check them together.

**B4. Make the preview strip look like a preview, not an answer.**
- Shots: ob-2 to ob-6. Code: `HomeCardStrip.swift:53`; `OnboardKit.swift:103-118`.
- Change: no fill, a 1 pt `hair` border, radius 20. Gap from bars to strip 16 (11 now; 12 on the SE, 6 now). Gap from Back to bars 10 (6 now). Pad the empty state to the same line height so the week row doesn't move about 4 pt after the first answer (ob-2-unanswered to ob-2).
- Benefit: only tappable things look tappable. Effort S. Risk: about 9 pt less room on the SE; check ob-5.

**B5. Replace the fake checkboxes on the Health step.**
- Shots: ob-6 (both). Code: `HealthStepsAsk.swift:43-47`.
- Change: remove "Read" and the empty rings. Show the tick only once access is given (`if i < ticked`).
- Benefit: nothing looks broken when tapped, and the ticks (A7) become a reveal. Effort S. Risk none.

**B6. Don't rearrange the kit question when someone answers it.**
- Shots: ob-5 to ob-5-home (both). Code: `OnboardingFlow.swift:468-497`.
- Change: keep the question and tile sizes fixed. Reveal the kit group below with `BruutSpring.settle` (fade plus 12 pt rise) and scroll it into view. If the SE is too tight, fold the other three tiles into one "Change" row.
- Benefit: the tile you tapped stays under your finger. Effort M. Risk: more scrolling on the SE.

**B7. Hold the tab bar still.**
- Shots: home, train, progress, health. The pill is 254 to 290 pt wide, and every icon moves with each selection. Code: `Shell.swift:209-257`.
- Change: selected cell fixed at 112 pt, others 52, so the pill never changes width. Slide with `BruutSpring.seat`. Add a pressed state (0.92 scale, `BruutSpring.press`), `.accessibilityShowsLargeContentViewer` with the title, and `relativeTo:` scaling on the label.
- Benefit: stable shell and better muscle memory. Icons still shift by one label width. Showing no labels, or all four, would stop that entirely, but it changes the look (TASTE). Effort S. Risk: "Progress" at 14 bold must fit 112; the logger's rest pill row needs checking on the SE.

**B8. Name the tabs. TASTE.**
- Shots: progress, health, home. All three are titled with the date. Code: `Features/Progress/ProgressTab.swift:30`; `Features/Health/HealthTab.swift:33`.
- Change: titles "Progress" and "Health", with the date as the second line. Home keeps the date.
- Benefit: you know where you are, VoiceOver included. Effort S. Risk: tests that look for the date.

**B9. Move days sideways.**
- Code only: `HomeView.swift:256-260, 360-365`. The card cross-fades whichever way you tap, while the ring slides.
- Change: a directional transition: in from ±24 pt with a fade, out ∓24 pt with a fade, on `BruutSpring.page`. Reduce Motion keeps the fade. Add a horizontal swipe on the card to change day later.
- Benefit: the ring and card move as one. Effort S. Risk: check it against the lineup's own sideways scroll at 7+ lifts.

**B10. Tighten "This week" and use one section header.**
- Shots: home-scroll, train, progress. Home's header is 20 pt with a 15 pt grey1 link; Train, Progress and Profile use 17 with 13 grey2. Code: `HomeQuietLine.swift:159-172`; `TrnSection` (`Features/Train/TrnKit.swift:290`), `PrgSection` (`Features/Progress/PrgKit.swift:209`), `PrfSection` (`Features/Profile/PrfKit.swift:219`).
- Change: one `BruutSectionHeader`: title 17 semibold, link 13 medium grey2, chevron 9 grey2, 44 pt hit area that doesn't add height. Home spacing 10 → 4. Show "55k", not "55.0k" (`HomeOpenRules.swift:358`).
- Benefit: tabs read as one app, and more fits on the SE. Effort M. Risk: layout shifts on three tabs.

**B11. Say what Start does on a free day.**
- Shots: home-free (both). Code: `HomeCardViews.swift:473-487`.
- Change: label "Start empty", and "No program" becomes "Pick a program or start empty".
- Benefit: no surprise blank workout. Effort S. Risk none.

**B12. Copy and press feedback.**
- Goals (`OnboardingFlow.swift:364-365`): "Train for muscle growth" → "More sets, 8 to 12 reps"; "Keep strength training in your week" → "Hold your strength while you diet". Check both against the programs picked before shipping.
- Tappable things with `.plain` give no pressed state: Home's lineup (`HomeLineup.swift:342`), day tiles (`TrnTab.swift:420`), onboarding tiles and day keys (`OnboardKit.swift:278, 305`), payoff rows (`OnboardingPayoff.swift:161`). Add one `BruutPressStyle`: scale 0.97, `BruutSpring.press`; opacity only under Reduce Motion.
- Benefit: the app feels alive under the finger. Effort S. Risk none.

---

## Design-system health

**Merge**
- **Two motion vocabularies.** `Motion` (116 uses) and `BruutSpring` (89) both define `settle`, `press`, `fade` and `stagger`; all but `fade` have different values. Keep `BruutSpring`. Map snap → press or settle, settle → settle, glide → page, bounce → seat. Leave the refresh and equipment timings alone.
- **Reduce Motion.** `OnboardKit.swift:214, 274, 302, 331` use raw `.animation(Motion.snap)`, so ticks still scale. Route them through `BruutSpring.pick`.
- **Chips.** `BruutChipStyle` (32, 14 pt), `LgrChip` (30, 13 pt) and `ObWashChip` (34 / 30) become one: 32 tall, 14 semibold, 44 hit area.
- **Buttons.** `ObGo` duplicates `BruutSecondaryStyle(strong:)`. `ObBack` (38, no rim) should be `PrgBackKey` (40, `rim2`).
- **Headers.** `HomeHeader`, `TrnTabHeader` and `PrgTabHeader` are one layout written three times. Make one `BruutTabHeader`; an older view already has that name in `Shell.swift`.
- **`ObType`.** Keep the few entries in use, on Dynamic Type; delete the rest (`answer`, `tag`, `saveTag` and `readTag` have no callers).

**What SPEC.md should say**
1. White means "go forward or picked": pad Next, Go, a picked chip, and Continue if B3 is accepted. The header of `BruutButtons.swift:13` ("no white buttons") contradicts the shipped app.
2. Resume has no countdown; the rest pill keeps the time. SPEC line 169 says otherwise. The countdown branch at `HomeCardViews.swift:442-452` can never run (`HomeDays.swift:482` always passes nil), so delete it.
3. One section header, one Start label, one tab header, one press style, with sizes.
4. Gutter 20 / 16 on every screen, onboarding included.
5. A medal's halo takes the colour behind it, and medals draw above selection rings.
6. No text may shrink next to unshrunk text of the same role. Shorten the words instead.

**For the owner to decide:** B3 (white Continue), B8 (tab names), and whether the nav pill stays red. On Home, the logo, live clock, date, Start and nav pill are all red. A white nav pill would leave Start as the only red capsule, but red is part of the brand look; I'd test it before changing it.

---

## The 8 changes I would make first

1. **A1** Stop the preview text running off screen in setup.
2. **A2** Keep Start visible during pull to refresh.
3. **B2 + A8** Rebuild setup's first screen: label in the field, one Continue you can see, no Skip chip.
4. **A5 + B5** Pull-up bar as a chip; no fake checkboxes on the Health step.
5. **A3 + A4** SE Home: stronger nav fade and "3 of 5 taken".
6. **A12 + A13** Lineup words: no wrapped "a side", no blank day-one row.
7. **B1** A calm rest-day card.
8. **A9, A10, A11, A14, A15** One polish pass on shared parts: medals, strip position, right edge, one Start label.

Then B7, B9 and B12 for motion and touch, and the motion merge as its own change.
