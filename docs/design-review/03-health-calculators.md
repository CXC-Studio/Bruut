# Design review 03: Health tab and calculators

**Method.** I looked at every screenshot in the slice at both sizes (402 pt phone, 375 pt SE) and checked each finding against the code at `0df31e7`. The app was not run, so animation findings come from code only and nothing here has been tested. Findings already in `docs/audits/2026-12-22-ui-design-system.md` are left out.

Paths are under `/home/user/Bruut/ios/GymMaxx/`. `H/` = `Features/Health/`, `C/` = `Features/Calculators/`, `W/` = `Features/Water/`, `P/` = `Features/Progress/`, `DS/` = `DesignSystem/`. "SE" = the compact screenshot. Effort: S under an hour, M half a day, L more.

**Overall.** The look is strong and mostly consistent. The weak spots are the Steps page chart, two numbers that disagree between a tile and its page, calculator results that jump instead of rolling, and the Log weight sheet, which still uses the older style.

## Ratings

| Screen | Rating | Why |
|---|---|---|
| health, health-mid, health-scroll | B | Clear order and a good hero; the bottle sits differently on each phone |
| health-empty | B | Works, but the "No weigh-ins yet" line is off its chip's centre |
| health-large | C | The step count is cut to "7,4…" on the SE |
| water | B | Glasses are clear and useful; keys give no press feedback |
| steps | C+ | Two axis labels show "…", and the period arrows move |
| supplements | B+ | Clean list; its tick is plainer than the one on Health |
| supp-* (Health card states) | B | Good fold and tick; tall when each time of day has one item |
| body | B+ | Best chart in the slice; the trend line lags the dots |
| body-pad | B− | Number and caret shown twice, hole in the pad, empty middle |
| bodyPart | B+ | Clear; the last dot touches the axis label |
| weighIns | C+ | The hero is a count; rows hide the change |
| measureLog, measureFilled, measure-kg | B− | Old values look like entered ones |
| measurePad, measure-large | B | Good pad; no sign of the last value in its field |
| measurements, measurements-empty | A− | The figure is distinctive and useful |
| measurements-large | B+ | Holds up; the plus glyph does not grow |
| calculators | B+ | Good hub; first row uneven, one caption squeezed |
| calculators-large | B | Readable but long |
| calcMaintenance, calc-kg | B+ | Clear result, then inputs |
| calcProtein, protein-* | C+ | The headline equals the top of its range, unexplained |
| calcMacros | B+ | Good split bar; its goal words differ from Protein's |
| calcBmi | C | Unnamed scale and a cryptic caption |
| calcBodyFat | B | Good, but disagrees with its hub tile |
| calcFfmi | C+ | A bare number with no context |
| calcMax | B− | Same number twice |
| calcPad | A− | Result stays in view while you type |
| calcScore | B | Clear; the total lacks a thousands separator |

## A. Defects, ranked

**1. Steps count is cut to "7,4…" at large text.** `compact/health-large.png`. `H/HealthTab.swift:107-133`.
- Change: at accessibility sizes put the caption ("588 to go") under the meter instead of beside it. Add `.minimumScaleFactor(0.6)` to the number and `.layoutPriority(1)` to its column.
- Benefit: the card's one number is readable. Effort S. Risk low.

**2. The hour chart's first and last labels show "…".** `steps.png`, both sizes. `H/StepChart.swift:406-416, 452-463`. "12 AM" is squeezed into a single hour's slot at each end.
- Change: use "12a", "6a", "12p", "6p" with `.fixedSize()`, and drop the label on hour 23.
- Benefit: the axis reads. Effort S. Risk low; keep the localised hour if the app is ever translated.

**3. The period arrows move as you tap them.** `steps.png`. `H/StepChart.swift:139-166, 241`. The arrows follow the title with no spacer, so "Today by hour" changing to "Yesterday by hour" shifts them under the finger. They also look small at 24 pt.
- Change: title, `Spacer(minLength: 8)`, then the arrows right-aligned at 32 pt. Keep the 44 pt target.
- Benefit: repeat taps land. Effort S. Risk low.

**4. Body fat tile and page disagree.** `calculators.png` says 17.8% "Last logged"; `calcBodyFat.png` opens on 14.6%. `C/CalcHub.swift:62-66`, `C/CalcPages.swift:300-302`.
- Change: page caption "US Navy tape method · last logged 17.8%" when a logged value exists.
- Benefit: both numbers are explained. Effort S. Risk none.

**5. Protein and Macros use different goals.** `calcProtein.png`, `calcMacros.png`. `C/CalcPages.swift:54-63, 79, 142, 163`, `C/CalcHub.swift:40, 47`. Protein offers Lean bulk / Maintain / Cut and opens on Lean bulk (175 g). Macros offers Lose / Maintain / Gain and opens on Maintain (160 g protein).
- Change: one saved goal for both pages and both tiles, shown as "Cut / Maintain / Lean bulk", opening on Maintain.
- Benefit: one protein answer across the app. Effort M. Risk medium: goal raw values feed UI test identifiers (`macroGoal-…`), so change the labels, not the raw values.

**6. Calculator results jump.** Code only. `C/CalcKit.swift:121-126, 296-301`, `C/CalcPages.swift:247-263`. The number has `.contentTransition(.numericText())`, but nothing animates the change. The BMI dot and macro bar jump too.
- Change: add `.animation(BruutSpring.pick(BruutSpring.roll, reduceMotion: reduceMotion), value: value)` to `CalcResult`, and the same to `CalcSplit`, `CalcScale` and `CalcShareBar`, each keyed to its own value.
- Benefit: the biggest motion gain here for the least work; you see what each tap did. Effort S. Risk low; use `BruutSpring.rollFast` while a step key is held if it feels behind.

**7. Water keys and glasses give no press feedback.** Code only. `W/WaterTrackerView.swift:217, 269-279`. Both are plain tap gestures.
- Change: make them `Button`s with a style that scales to 0.97 on `BruutSpring.press`. Keep the 0.45 s hold as a simultaneous gesture.
- Benefit: the page's main action feels like the other keys. Effort S/M. Risk medium: check on a device that a hold does not also add water.

**8. Log weight sheet needs a clean-up.** `body-pad.png`, both sizes. `H/BodyEntrySheet.swift`.
- The number and a caret appear twice, in the hero and in the pad. Remove the hero's caret (166-171).
- "Type to replace it." stays after you have typed (218). Show it only while `draft.fresh`.
- The pad has an empty cell beside Save. When `hideID` is nil, make Save two cells wide (`Components/SetPad.swift:157-164`). This is the only pad that passes nil.
- "Apple Health sync requested" (272) becomes "Also saves to Apple Health".
- Any earlier weigh-in today reads "under this morning" (203), even one from the evening. Use "earlier today".
- About 190 pt is empty between the text and the pad. Offer a sheet height that fits the content on the larger phone.
- Benefit: one clear number and no dead space. Effort M. Risk low.

**9. Measure: old values look like entered ones.** `measureLog.png`, `measurePad.png`. `H/MsrLogPage.swift:369, 379-387, 440-445`. Both are 17 semibold and differ only by grey. The pad then shows "–" for the same row.
- Change: untyped rows read "Last 33.5 in" in 13 medium `grey2`; typed rows stay 17 semibold `text`. In the pad, show the last value in `grey2` instead of "–", and add the unit to the second field's label.
- Benefit: you can see what will be saved. Effort S/M. Risk low; the spoken text already says "Empty, last …".

**10. The bottle sits differently on each phone.** `health.png`: its base is about 3 pt from the card's edge on the phone and about 46 pt above it on the SE. `H/HealthTab.swift:218-226`.
- Change: anchor with `.background(alignment: .bottomTrailing)`, `.padding(.bottom, 16)`, and remove the 4 pt top padding.
- Benefit: the base lines up with the chips on both. Effort S. Risk low; the bottle's box is nearly as tall as the card on the phone, so check that the pour is not cut at the top.

**11. The Health water bar under-reports.** `health.png` lights 4 of 8 segments at 58%; the Water page shows a part-filled fifth glass. `H/HealthTab.swift:181, 207`, `DS/BruutKit.swift:694-710`.
- Change: let `BruutSegments` take a `Double` and part-fill the current segment.
- Benefit: both screens agree, and every drink moves the bar. Effort S. Risk low.

**12. Undo toast pops in on Health.** Code only. `H/HealthTab.swift:258-260` sets `toast` without an animation; the Water page fades it (`W/WaterTrackerView.swift:481-484`).
- Change: `withAnimation(Motion.uiTesting ? nil : .easeOut(duration: 0.2)) { toast = … }`, the curve this file already uses to hide it (line 69).
- Benefit: same action, same motion. Effort S. Risk none.

**13. Chips do not grow with text.** `health-large.png`, `measure-large.png`. `DS/BruutButtons.swift:204-206`. About 28 pt of words sit in a 32 pt capsule.
- Change: add `.padding(.vertical, type.isAccessibilitySize ? 8 : 0)` before the frame. Scale the 13 pt plus beside "Measure" (`H/MsrPages.swift:92`) as well.
- Benefit: chips look right at large text. Effort S. Risk low; affects chips app-wide.

**14. Two looks for the same switch.** `steps.png` and `body.png` against `measurements` part pages and the calculators. `DS/ProgressKit.swift:234-274`, `P/PrgKit.swift:456-504`. `MiniTrack` has a white picked capsule that jumps, and its track is drawn 44 pt tall although its comment says 30. `PrgSegment` slides nicely, but its picked state is #303033 on #1B1B1D, which is weak.
- Change: use `PrgSegment` everywhere. Make its picked segment `BruutColor.text` with `BruutColor.ink` words, per SPEC's chip rule, and full width.
- Benefit: one control, clear selection, sliding pick. Effort M. Risk medium: Progress and Profile use it too. The white fill is partly **taste**.

**15. BMI is hard to interpret.** `calcBmi.png`. `C/CalcPages.swift:219-226, 237-279`. The card label repeats the page title, "Reads high on muscle" is cryptic, and the scale has no names.
- Change: label "Your BMI"; caption "Usual range 18.5–25. Muscle reads high."; fill the 18.5–25 stretch with `BruutColor.key`.
- Benefit: the number means something. Effort S. Risk low.

**16. Protein's headline is unexplained.** `calcProtein.png`: 175 g over "Range 125–175 g". `C/CalcPages.swift:68-70`.
- Change: on Lean bulk, caption "Top of your 125–175 g range"; on the others, "Middle of your … range".
- Benefit: no doubt about which number to use. Effort S. Risk none.

**17. The hub's first row is uneven and one caption is squeezed.** `calculators.png`: the Maintenance tile is about 2 pt shorter than Protein. On the SE its caption is cut to "Rough · age 30 · moder…". `C/CalcHub.swift:29-36`, `C/CalcKit.swift:615-621`.
- Change: caption "A day · moderate", which matches Protein's, and `maxHeight: .infinity` on the tile.
- Benefit: tidy grid. Effort S. Risk low.

**18. The supplement tick differs between screens.** `supplements.png` against `health.png`. `H/Supplements.swift:385-396`, `H/HltSupplementCard.swift:342-366`. The page has a smaller check, no press scale and no stroke-in animation.
- Change: use `SuppTick` and `SuppPressStyle` on the page (the style is `private` today, line 328).
- Benefit: the nicer tick in both places. Effort S. Risk low.

**19. Waist chart: last dot touches its label.** `bodyPart.png`. `H/BodyMeasurementsView.swift:101-119`.
- Change: add `.chartXScale(range: .plotDimension(padding: 8))`. Match Body weight's solid grid lines and plain month labels ("Oct", not "Oct 1").
- Benefit: clean end point, sibling charts match. Effort S. Risk low.

**20. Small alignment and format slips.** All S, low risk.
- "Total 1097 lb" needs a separator: use `Units.total(total)` plus the unit. `calcScore.png`, `C/CalcStrength.swift:281`.
- "No weigh-ins yet" sits about 5 pt below its chip's centre: `.padding(.top, 3)`. `health-empty.png`, `H/HealthTab.swift:294-297`.
- 36 pt keys in 44 pt frames sit 4 pt inside the right edge: `.padding(.trailing, -4)` on calculator steppers and supplement ticks. `C/CalcKit.swift:296`, `H/HltSupplementCard.swift:359-363`.
- Filled measurement tiles work out at about 130 pt and empty ones at 121, so a mixed row would be uneven. This is arithmetic, not seen in a screenshot. Give both the same minimum height. `H/MsrPages.swift:175`.

**21. Sibling pages have different headers.** `water.png`, `steps.png`, `body.png` against `supplements.png`, `measurements.png`. `P/PrgKit.swift:733-735, 889-903`. The label is under the title on some and above it on others, and the back key's inset differs by a few points.
- Change: move Water, Steps and Body to `PrgPage` with `PrgTitleBlock`, and tie the header's padding to `m.gutter`.
- Benefit: nothing shifts between Health's pages. Effort M. Risk medium: those three pages keep their own scroll views.

## B. Upgrades, ranked

**22. Weigh-ins page: show the change.** `weighIns.png`. `H/HltBodyPages.swift:38-48`, `H/BodyPage.swift:309-332`. The hero is "77 weigh-ins", and each row's change is worked out but only spoken.
- Change: put "−0.4" in 13 medium `grey2` left of each weight, and the month's average (for example "Average 184.9 lb") in each month's header. Drop the scale icon on rows you logged. Move the count into the title's label.
- Benefit: a list you can read a trend from. Effort S/M. Risk low.

**23. Keep the result in view while scrolling.** `calcMaintenance.png`, SE. `P/PrgKit.swift:717-724`, `C/CalcKit.swift:63`. On the SE the result is off screen when you choose sex or training days.
- Change: once the title collapses, show "Maintenance · 2,880 kcal" in the bar.
- Benefit: every choice shows its effect. Effort S/M. Risk low.

**24. Say the goal once on Water and Steps.** `water.png`, `steps.png`. `W/WaterTrackerView.swift:137-147`, `H/StepsView.swift:315, 326, 338`. Water shows the goal twice plus "to go" and "4+ of 8 glasses". Steps shows "/ 8k", "588 to go" and "8,000".
- Change: keep "of 100 oz" beside the number and "42 oz to go" on the right, and remove the line under the glasses. On Steps, use "/ 8,000" and remove the axis goal, keeping "usual by now".
- Benefit: calmer heroes. Effort S. Risk low.

**25. Bigger quick adds on Health.** `health.png`. `H/HealthTab.swift:213, 240-268`. The tab's most frequent action is two 32 pt chips.
- Change: 44 pt tall with 15 bold words, and raise the 50 pt spacer to match.
- Benefit: an easier one-tap log, using the empty area under the bar. Effort S. Risk low. Partly **taste**.

**26. Honest sparklines.** `measurements.png`. `P/PrgKit.swift:575-597`. Each line is stretched to fill its height, so a 0.1 in change looks as steep as 1 in.
- Change: add a `minSpan` parameter; for measurements use 2% of the latest value, centred.
- Benefit: flat looks flat. Effort S. Risk low; other uses keep today's behaviour by default.

**27. Trend weight that keeps up. Owner's call.** `body.png`: the line sits above nearly all the recent dots. `Model/BodyLog.swift`, `BodyTrend.alpha` = 0.1. In a steady change that smoothing runs about 9 days behind, or about 0.8 lb at 0.6 lb a week.
- Change: add a lag correction (double smoothing) to the shown trend; the weekly rate stays about the same.
- Benefit: "Trend 184.2" is closer to today. Effort M. Risk medium: past numbers change, and several `BodyTrendTests` fix today's formula.

**28. Shorter supplements card.** `health.png`, `supp-eight.png`. `H/HltSupplementCard.swift:186-224`. A time of day with one item takes a full header row saying "0 of 1".
- Change: for a single item, drop the header and put the time under the name ("200 mg · Before training"). For two or more still to take, make the count a "Take all" chip.
- Benefit: less scrolling to Body weight, and one tap for a morning stack. Effort M. Risk medium: fold logic and its tests.

**29. Remember calculator details automatically. Owner's call.** `C/CalcKit.swift:391-400`. Age, height, sex and training days typed in one calculator are not in the next unless you tap "Remember my details" at the foot of the page.
- Change: save on the first result, with a "Forget my details" key in its place.
- Benefit: type once. Effort S/M. Risk: it reverses a deliberate choice about saving personal details.

**30. Give One-rep max and FFMI context.** `calcMax.png`, `calcFfmi.png`. `C/CalcStrength.swift:28-39`. "270" appears in the hero and again as Epley; "Your best set" is followed by "Your set".
- Change: caption "From 225 × 6 · Brzycki says 261", remove the split, and rename the chooser "Lift". On FFMI, add a scale like BMI's with a typical range by sex (**owner's call** on the ranges shown).
- Benefit: fewer repeats, and FFMI's 21.1 means something. Effort S for max, M for FFMI. Risk low.

**For the owner.** A comment in `C/CalcHub.swift:30-31` records your rule that calories, protein and macros are "rough ranges, never a target to hit". The hub follows it, but the result pages lead with one number. Items 5 and 16 keep the single number and explain it. If the rule applies to the pages too, they should lead with the range.

**Keep as is.** The measurement figures, the calculator pad that scrolls the result into view, Health's supplement tick and fold, and the Body weight chart.

## The 8 changes I would make first

1. Fix the cut-off step count at large text, and let chips grow (items 1, 13).
2. Repair the Steps chart: axis labels, fixed arrows (2, 3).
3. Explain or align the numbers that disagree: body fat, the shared goal, Protein's caption (4, 5, 16).
4. Animate every calculator result (6).
5. Water polish: press feedback, bottle position, part-filled bar, toast fade (7, 10, 11, 12).
6. Clean up the Log weight sheet (8).
7. Separate old values from entered ones on Measure (9).
8. Show the change on each weigh-in, and use Health's tick on the Supplements page (18, 22).

Items 14 (one switch) and 21 (one header) are the next step. They reach other tabs, so do them as their own change.
