# Design review 5: motion, haptics, transitions

Read-only, against HEAD 0df31e7. **Nothing was run: every finding is from code, and feel must be confirmed on a phone.** Paths are under `/home/user/Bruut/ios/GymMaxx/`.
"Certain" means the code settles it. "Device" means the code points that way but a phone has to confirm it. Effort is S/M/L.

**Overall.** The pieces are good: the water bottle, the pull-to-refresh pulley, the rest haptics, the logger's zoom from Home's card, and no decorative loops. Three things hold it back:
1. Some designed animations never run (progress bars growing, toasts, the nav stepping aside, the splash).
2. The most repeated moments (tab switch, ticking a set, rest) have animations working against each other.
3. There are three token sets plus about 45 hand-written curves, so similar controls move differently.

---

## A. Defects, ranked

**A1. Switching tabs cross-fades two pages while the new one is still scrolling.**
- Where: `DesignSystem/Shell.swift:225-230`, `App/GymMaxxApp.swift:452, 484-488`, `Shell.swift:148-152`.
- Now: the selection changes inside a bouncy 0.25 s spring, so both full pages are part-transparent. The incoming page also scrolls to its top on a 0.32 s spring, and its stack is reset to root.
- Change: only the red pill animates. Pages swap at once, already at the top.
```swift
// GymMaxxApp, on each page
.opacity(tab == t ? 1 : 0)
.animation(nil, value: tab)
// switched:
var t = Transaction(); t.disablesAnimations = true
withTransaction(t) { setPath(next, NavigationPath()); tops.animated = false; showTop(next) }
// TabTopScroll: scroll with no animation unless tops.animated (set true by reselect)
```
- `TabTops` gains one `animated` flag.
- Why: a tab switch is the app's most common move and should feel instant. Effort S. Risk low. Certain. Device: whether a pushed page is seen sliding away on return, and the first open of each tab (`opened.insert`, line 509).

**A2. Ticking a set: the numbers go dark before the green arrives.**
- Where: `Features/Train/LoggerView.swift:2079-2084` (band), `:2525` (ink), `:1928` (row), `LgrKit.swift:68` (tick).
- Now: four curves on one row. The band grows and fades in on a 0.40 s spring; the ink turns black on a 0.2 s ease. At 0.15 s the ink is about 93% black while the band is about 68% wide at 68% strength. For roughly 60 to 100 ms the reps are near-black on near-black.
- Change: the band is solid from the first frame and sweeps faster; the ink follows it.
```swift
// LoggedBand
.scaleEffect(x: done || still ? 1 : 0, anchor: .leading)
.opacity(still ? (done ? 1 : 0) : 1)          // no fade on top of the sweep
.animation(BruutSpring.pick(.spring(response: 0.26, dampingFraction: 1), reduceMotion: reduceMotion), value: done)
// cell ink
.animation(reduceMotion ? BruutSpring.fade : .easeOut(duration: 0.12).delay(set.done ? 0.07 : 0), value: set.done)
```
- Also change `:1928-1930` from `Motion.settle` (bounce 0.15) to the no-bounce 0.30 s spring.
- Why: the core action reads as one stroke. Effort S. Risk low. Overlap certain by calculation; look needs a device.

**A3. The rest countdown can be up to a second out of step with its own haptics.**
- Where: `Features/Train/LgrRest.swift:61, 204, 401`; `Components/Shared.swift:94`.
- Now: the clocks tick from whenever the view was drawn (`from: .now`). The 3-2-1 haptics fire at exactly end−3, −2, −1. `LgrRestLine` and `RestPill` also nest one 1 s clock in another, restarting the inner one each second.
- Change: anchor every clock to the end of the rest, and pass the shared date down instead of nesting `Countdown`.
```swift
TimelineView(.periodic(from: end.addingTimeInterval(-7200), by: 1)) { c in
    let left = max(0, Int((end.timeIntervalSince(c.date) - 0.05).rounded(.up)))
```
- Why: "3" on screen lands with the "3" tap. Effort S. Risk low. Certain.

**A4. The rest line moves for a quarter of each second, then stops. The pill's ring only jumps.**
- Where: `LgrRest.swift:188` (0.25 s linear step), `:404-407` (no animation).
- Change: on each tick, aim at where the line will be a second later and take one second to get there. Do the same for the ring.
```swift
let f = RestFaces.left(end: end, total: total, now: c.date.addingTimeInterval(reduceMotion ? 0 : 1))
RestLine(fraction: f)   // .animation(reduceMotion ? nil : .linear(duration: 1), value: fraction)
```
- Why: a steady drain reads as time and matches the Live Activity. Effort S. Risk low; check ±15, which would also take 1 s, and use the 0.30 s spring there. Certain.

**A5. The logger scrolls itself back when nobody touched it.**
- Where: `LoggerView.swift:289, 631-643, 646-667`.
- Now: any change in panel height or viewport calls `settleList`, with no check on whether the user has scrolled. A record banner leaving after 5 s, "Up on last time" after 3 s, or the rest bar leaving can pull the list back while someone reads another lift. After a tick, each extra change restarts a 100 ms wait before a 0.45 s glide.
- Change: note user scrolls and ignore passive triggers until the next tick or focus change. Shorten the wait to 60 ms and the scroll to a 0.35 s no-bounce spring.
```swift
.onScrollPhaseChange { _, p in if p == .interacting { userScrolled = true } }
// passive triggers (panelHeight, viewport): guard !userScrolled else { return }
// Spot, focusTarget, setsDone, dropsDone: userScrolled = false; settleSequence += 1
```
- Effort M. Risk medium: the pad must still scroll its row clear. Logic certain; confirm on device.

**A6. Progress bars are written to grow but never do.**
- Where: `Features/Progress/PrgKit.swift:520-571`, used at `ProgressTab.swift:116, 153` and `PrgVolumePage.swift:58`.
- Now: `scale` is a plain number captured by a `Canvas` closure. SwiftUI can't interpolate that, so bars jump from nothing to full height.
- Change: move the drawing into a view that conforms to `Animatable`.
```swift
private struct PrgBarsArt: View, Animatable {
    var scale: Double                      // plus the existing values
    var animatableData: Double { get { scale } set { scale = newValue } }
    var body: some View { Canvas { … } }
}
```
- Why: gives Progress its only entrance, already designed. Effort S. Risk low. Certain. Same rule: `matchedGeometry`, trim and frame animate; numbers inside a `Canvas` don't.

**A7. The lift chart tears when you change range or metric.**
- Where: `Features/Progress/LiftPage.swift:519-524`, `PrgLiftChart.swift:24-52`.
- Now: the line is a `Canvas` and swaps instantly. The gold medals are real views and slide for 0.2 s, off the line.
- Change: cross-fade the whole chart with `.id("\(metric)-\(span)").transition(.opacity)`. Keep `held` outside the id. Effort S. Risk low. Certain.

**A8. Things that pop because their change isn't animated.**

| What | Where | Change |
|---|---|---|
| Nav and rest pill vanish for keyboard or pad | `GymMaxxApp.swift:460, 507-508` | `.transition(.opacity)` (add `.move(edge: .bottom)` without Reduce Motion) and `.animation(travel, value: navAside)` |
| "Workout deleted" toast | `GymMaxxApp.swift:466`; set at `WorkoutSession.swift:2689, 2708, 2716` | Animate those three sets; the transition already exists |
| Health water toast pops in, fades out | `HealthTab.swift:259` | Wrap `toast = …` in the fade |
| "3 of 6 done" on Home | `HomeQuietLine.swift:219` | `.animation(roll, value: done)` |
| Home water and supplement segments | `HomeQuietLine.swift:94, 106` | `.animation(fill, value: r.waterFilled / r.taken)` |
| Pad ± steps | `SetPad.swift:113` | Wrap only the ± key's change in `rollFast`; typed digits stay instant |
| Undo notice in the logger | `LoggerView.swift:1253-1265` | Same transition as the toast above it |
| Calendar month after a swipe | `CalendarPage.swift:121-127` | Direction-aware push, 0.35 s; fade under Reduce Motion |
| "All 12 sessions" | `LiftPage.swift:384` | Animate `showAll.toggle()` on 0.30 s |
| Body weight range | `BodyPage.swift:449-454` | Fade the chart as in A7 |

- Effort S each. Risk low; the nav one changes the safe area, so check pages that scroll under it. Certain.

**A9. The calculators' number pad leaves and comes back on every Next.**
- Where: `Features/Calculators/CalcKit.swift:75-78, 575`.
- Now: the pad carries `.id(field)` with a bottom-edge move transition, and `editing` changes inside a spring. Each Next slides the old pad down as a new one slides up. The logger and measurements pads stay put.
- Change: drop `.id(field)` and reset the draft in `.onChange(of: field)`. Keep the transition for opening and closing only; use opacity under Reduce Motion (also `MsrLogPage.swift:215`).
- Effort S. Risk low: check that the draft reloads for each field. Certain.

**A10. Two haptics for one action.**

| Moment | Cause | Fix |
|---|---|---|
| Body weight range | `MiniTrack` plays selection, then `BodyPage.swift:453` plays it again | Delete line 453. Certain |
| Finishing a lift in the logger | Set haptic, plus Home underneath playing success at `HomeCardViews.swift:121` (`tabShown` stays true under the cover) | `guard !session.showsLogger`. Logic certain; device |
| Finish with a record, Reduce Motion | `lgrDone` and `lgrMedalCatch` at the same instant, `DoneView.swift:584, 594` | Play the medal only |
| First workout | Success at 0 s and again about 1.2 s later, `DoneView.swift:584, 595, 623` | Keep the one when the discs finish |
| "Previous" cell, water presets and ± | `PressFeel` ticks on press, the action plays on release: `LoggerView.swift:2380`, `WaterDrink.swift:89-130, 282` | `PressFeel(ticks: false)` where the action has its own haptic |

- `Feel` says one haptic per action. Effort S. Risk low.

**A11. Un-ticking a set is silent.**
- Where: `App/WorkoutSession.swift:4376-4403`.
- Change: `Feel.skip()` on the undone branch, as `undoLast` already does. It is the one state change a sweaty thumb most needs to feel. Effort S. Risk none. Certain.

**A12. Reduce Motion is missed.** `Motion.animation` and `BruutSpring.pick` handle it well, but these bypass both:
- Movement (fix first): rest pill `GymMaxxApp.swift:482, 490`; record banner, "Up on last time" and undo from the model, `WorkoutSession.swift:1735, 4486, 4717, 4722, 4734, 4746, 4767, 4791`; warm-up removal `LoggerView.swift:2614`; workout editor `WorkoutEditPage.swift:231, 296, 327, 332`; onboarding strip `HomeCardStrip.swift:54`; pad slides `CalcKit.swift:78`, `MsrLogPage.swift:215`; workout progress `LiveWorkoutView.swift:178`; pull-to-refresh hold `PullRefresh.swift:364, 380`.
- Rolling numbers: `HealthTab.swift:115, 125, 194, 210`; `HomeQuietLine.swift:74, 87, 206`; `HltSupplementCard.swift:131`; `LgrRest.swift:540`. They check only for UI tests.
- Small ticks and fades (lowest priority): `OnboardKit.swift:214, 274, 302, 331`; `HealthStepsAsk.swift:47`; `DoneView.swift:715`.
- Change: one helper that also works from the model, reading `UIAccessibility.isReduceMotionEnabled`.
- Effort M. Risk low. Certain.

**A13. Rest finishing: two bars slide through each other.**
- Where: `LoggerView.swift:1038-1039`; `LgrRestBar` and `LgrGoBar`, both 71 pt tall.
- Now: when rest ends both values change, and the first modifier wins. The fade meant for "Go" never applies, so both bars slide.
- Change: hold the dock in `ZStack(alignment: .bottom)`. Slide only when the dock appears or leaves. Between rest and Go, cross-fade in place over 0.2 s with the white pill scaling 0.96 to 1.
- Why: the pill should arrive under the rest-over haptic, not travel. Effort S. Risk low. Certain that the slide wins; look needs a device.

**A14. The receipt shows a heading over blank rows for 0.9 s.**
- Where: `Features/Train/DoneView.swift:613-625`, `:356-363`.
- Now: with no record, "Up on last time" is visible at once and its rows wait 900 ms.
- Change: wait 300 ms, and roll the totals over 0.6 s rather than 0.9 s. Keep the record timing. Effort S. Risk low. Certain.

**A15. The record haptic lands before the medal does.**
- Where: `Services/Feel.swift:531-533`; `DesignSystem/BruutKit.swift:478-485`.
- Now: the medal pattern plays on touch; the medal lands 230 ms later.
- Change: the normal Set tap at 0 ms, with the medal's beats offset by 230 ms in the same pattern. Under Reduce Motion, no offset. Effort S. Risk low. Timing certain; feel needs a device.

**A16. The most-pressed controls don't respond to the finger.**
- Where: the tick (`LoggerView.swift:2480`), weight and reps boxes (`:2530`), pad fields (`SetPad.swift:135`), Health cards (`HealthTab.swift:142, 232`), Progress cards (`ProgressTab.swift:126, 163`).
- Now: `.plain`. 216 buttons use `.plain` (not all matter), while 37 calls use `PressFeel` and 19 use `LgrPress`.
- Change: `LgrPress()` on the tick and boxes; a silent card press (scale 0.985, 0.20 s) on the cards. Also animate the press opacity in `BruutChipFace` and `BruutTertiaryFace` (`BruutButtons.swift:128, 175`).
- Effort M. Risk low. Certain.

**A17. Numbers wobble as they roll.**
- Where: `HealthTab.swift:110, 189`; `HomeQuietLine.swift:69, 201`; `HltSupplementCard.swift:126`.
- Now: Unbounded's default digits have different widths ("1" is 520 units, "0" is 925), and these texts lack `.monospacedDigit()`. The font does have fixed-width digits.
- Change: put `.monospacedDigit()` inside `BruutFont.wide`. Effort S. Risk low: check tight layouts on the SE. Certain from the font file.

**A18. Changing day on Home fades the whole card, so it dims mid-way.**
- Where: `Features/Home/HomeView.swift:256-260`. Train does it better at `TrainTab.swift:199-211`: the card stays and its contents fade.
- Change: move `.id(shownDay).transition(.opacity)` inside the card. Use one curve for both tabs (Home uses `page`, Train `settle`). Effort M. Risk low; keep the zoom source on the card. Certain.

**A19. The splash designed for the app never plays.**
- Where: `Features/Home/HomeView.swift:605` holds the only `noteWordmark` call, in the unused `HomeTopRow`. `Components/Splash.swift:192` then always picks the plain fade.
- Change: either delete the Split and Stamp code, or see B2. `run()` (`:419-423`) also polls every 16 ms; a single sleep would do. Effort S to delete. Certain.

**A20. Touching the lift chart may block scrolling.**
- Where: `Features/Progress/PrgLiftChart.swift:58-62`.
- Now: a zero-distance drag inside a scrolling page. It ticks on touch and can hold the vertical scroll. Other charts use the system's `chartXSelection`.
- Change: require 8 pt of mostly horizontal movement before scrubbing, plus a tap to select. Effort S. Risk low. Device.

**A21. Full swipe to remove may flash.**
- Where: `Features/Train/SetSwipe.swift:113-125`. After 160 ms the row is removed and `drag` reset with no animation.
- Change: remove first inside the 0.30 s spring; let the row's removal discard the offset. Effort S. Risk low. Device.

---

## B. Upgrades

**B1. One motion set.** Replace the three token sets and the literals with the table below. Effort M. Risk low if old names stay as aliases for a release. Add a `DesignLintTests` rule: no `.spring(`, `.easeOut(duration:` or `.snappy` in `Features/` outside an allow-list.

**B2. Land the splash on Home's logo.** Point the wordmark flight at `BruutLogoMark` in `HomeHeader`. The best first second available, mostly built. Total 1.0 s; a tap already skips. Effort M. Risk medium: it runs at launch. Device.

**B3. Let the rest pill grow out of the nav.** They are two glass shapes side by side (`GymMaxxApp.swift:471-489`). Wrap them in `GlassEffectContainer(spacing: 10)` and give each a `glassEffectID`, so the pill separates like a droplet instead of scaling from 0.6. Effort S. Risk medium: compare the tint. Device.

**B4. Slide the pad's white outline between Weight and Reps.** `SetPad.swift:127-131`: `matchedGeometryEffect(id: "ring", in: ns)` on the 0.20 s spring. It shows where Next went. Effort S. Risk low. Device.

**B5. One segmented control.** `MiniTrack` (Steps, Body) snaps with a white pill; `PrgSegment`, `PrfSegmented` and `TrnSegmented` slide a grey one. Replace `MiniTrack` with `PrgSegment`. Effort S. Risk low; test identifiers must carry over. Certain.

**B6. Match the water number to the pour.** The number rolls in 0.32 s; the pour takes 0.35 to 0.9 s and the level about 1 s. Roll over 0.6 s and fill segments one at a time, 40 ms apart. `HealthTab.swift:194, 210`. Effort S. Risk low. Device.

**B7. Drop haptics nobody asked for.** `Feel.play(.raise)` plays when Home's coach line writes itself (`HomeCardViews.swift:319`) and when the first weight rolls up (`LoggerView.swift:2440`). Keep the second, since a workout was just started; remove the first. Effort S. This changes the written motion spec (S9), so it is the owner's call.

**B8. One name for one tap.** `Feel.selection()` (106 calls) and `Feel.play(.tick)` (97) are the same system tap. Keep `selection()`. Effort S. Risk none.

**B9. Fewer scroll-edge styles.** Header fades use 0.18 s (`PrgKit.swift:704, 740`, `HealthLook.swift:219`) and 0.2 s elsewhere. Use `fade`. Effort S.

**Leave alone.** No `scrollTransition`, no bouncing symbols, no extra zooms on text rows. Zoom already covers the logger, steps, water, muscles and lift detail. `.sensoryFeedback` is banned by the project's lint.

---

## Key moments

| Moment | Today | Verdict |
|---|---|---|
| Tab switch | Cross-fade plus scroll | A1 |
| Push, sheets | System; zoom from cards; shared `bruutSheet` | Good |
| Start a workout | Zoom from Home's card; swipe-to-close deliberately off | Good |
| Tick a set | Four curves, no press response, silent undo | A2, A11, A16 |
| Rest | Excellent haptics, digits out of phase, stepped line | A3, A4, A13 |
| Number pad | 0.35 s with bounce 0.15 (`LoggerView.swift:98`), which can lift the panel off the bottom edge | Use no bounce; A8, B4 |
| Finish | Record sequence strong; plain one waits | A14, A10 |
| Record | Medal falls and swings; page in sync | A15 |
| Add water | Bottle excellent; toast pops, number runs ahead | A8, B6 |
| Pull to refresh | Follows the finger, waits for release, closes in 0.38 s | Good, apart from Reduce Motion (A12) |
| Charts | Bars never grow; lift chart tears; scrubbing ticks once per point | A6, A7, A20 |
| Onboarding | Directional slide with fade, fade under Reduce Motion; 0.45 s | Good; use 0.35 s |
| Supplements | Tick, "Done" at 0.3 s, fold at 0.7 s | Good |
| Launch | 0.55 s fade | A19, B2 |
| Live Activity, widgets | System timers for text and drain, `numericText` on numbers | Good. No change |

---

## Motion tokens

### In use now
Text matches, including some unused views, so treat them as a guide. About 162 `withAnimation`, 107 `.animation(` and 40 helper calls.

| Set | Tokens and uses |
|---|---|
| `Motion` | settle 37 (+ brisk 3), glide 37 (+ calm 6), fade 22, snap 16, reveal 4, stagger 4, bounce 2, drop 1, press 1, pulse 0, celebrate 0 |
| `BruutSpring` | settle 32, roll 17, fade 14, press 6, confirm 6, page 4, fill 3, seat 3, rollFast 2, sheet 1, swing 1, thrown 0, stagger 0 |
| `EquipmentMotion` | select 5, fade 3, plateSlide 1, award 0 |
| Literals | About 45 lines. easeOut 0.12, 0.14, 0.18, 0.2, 0.21, 0.24, 0.3, 0.4, 0.8, 0.9; easeIn 0.1, 0.12, 0.21, 0.23, 0.32; easeInOut 0.2, 0.34, 0.35; linear 0.04, 0.05, 0.14, 0.25; four `.snappy` at default plus 0.16, 0.2, 0.22, 0.28; seven springs; four `timingCurve`s |

### Proposed: one `Motion` enum
| Token | Value | For | Replaces |
|---|---|---|---|
| `press` | spring 0.20, bounce 0 | Finger down and up | `Motion.press`, `BruutSpring.press`, 0.18 s literal |
| `change` | spring 0.30, bounce 0 | Row state, chips, toggles, segments | snap, settle, brisk, confirm, `select`, `.snappy` |
| `travel` | spring 0.35, bounce 0 | Tab pill, pad, rest bar, scroll-to, steps | glide, calm, page, sheet, 0.34 s fold |
| `roll` | spring 0.32, bounce 0 | Rolling numbers | roll |
| `rollFast` | spring 0.14, bounce 0 | Last 3 seconds, pad ± | rollFast, 0.16 s literal |
| `sweep` | spring 0.26, bounce 0 | Logged set's green band | `fill` in `LoggedBand` |
| `fill` | spring 0.40, bounce 0 | Meters, bars, segments | fill |
| `land` | spring 0.30, bounce 0.25 | Plates, medals arriving | drop, seat, plateSlide, award |
| `celebrate` | spring 0.60, bounce 0.30 | Records and goals only | bounce |
| `swing` | response 0.62, damping 0.30 | The hanging medal only | swing |
| `draw` | easeOut 0.60 | One-time chart and receipt draws | reveal 0.9, 0.8 literal |
| `fade` | easeOut 0.20 | Small in and out; Reduce Motion stand-in | both fades, 0.18 to 0.24 literals |
| `drain` | linear 1.0 | Rest line and ring | 0.25 s linear |
| `stagger` | 0.04 s | Items arriving together | 0.055 and 0.024 |

Named sequences keep private timings: the record moment, the medal fall, the pulley, the bottle and the exercise demo.

```swift
/// Works in views and in the model.
@MainActor static func run<R>(_ a: Animation, _ body: () throws -> R) rethrows -> R {
    let calm = UIAccessibility.isReduceMotionEnabled
    return try withAnimation(uiTesting ? nil : (calm ? fade : a), body)
}
```
Update the Motion section of `/home/user/Bruut/design/SPEC.md` (lines 92-109) with it.

### Dead code to remove with this
`LetterReveal`, `TrendChart` (its `GoalBars` helpers are used), `WaterCard` (its `WaterMoments` is used), `RestBand`, `PlateRackBoard`, `HomeTopRow`, `DrawIn`, `CountUp`, `PrgStepper`, `BodyEntrySheet`, `BruutSpring.thrown`, `EquipmentMotion.award`, `Motion.pulse`. Found by text search; confirm with a build.

---

## The 8 changes I would make first
1. **A1** Instant tab pages; only the pill moves.
2. **A2, A11, and A16 for the tick and boxes** The set tick: green first, ink after, press response, a tap on undo.
3. **A3, A4** Rest clock in step with its haptics, and a steady drain.
4. **A5** Stop the logger moving on its own.
5. **A6, A7** Progress bars that grow, lift charts that don't tear.
6. **A8, A9** Nav, toasts and calculator pad: finish the transitions already written.
7. **A10, A15** One haptic per action, on the beat.
8. **A12, B1** One token set and one Reduce Motion helper.

Items 1, 3, 5 and 6 are mostly small edits. Item 4 needs the most care on a phone.

**Check on a phone:** tab switch from a pushed page; a set tick in slow motion; the last 3 s of rest after +15; scrolling away while a record banner leaves; Reduce Motion through a whole workout; finishing a lift's last set (one haptic, not two).
