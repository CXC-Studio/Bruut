Commit 60b1b50 / build 29. This was a read-only source audit: nothing was compiled, run or tested.

# Read-only audit: DesignSystem, Components, Features/{Home, Health, Progress, Water, Calculators, Onboarding, Profile, WidgetGallery}

I changed nothing in the repo and used nothing from memory. Everything comes from reading source on Linux: nothing was compiled, run or rendered. "Not rendered" marks layout claims worked out by arithmetic. Paths are relative to `/home/user/Bruut/ios/GymMaxx/`.

I found no critical defects (data loss at rest, crashes, wrong stored values).

## High

**1. Defect (release blocker): the live privacy policy is a draft.**
- Where: `Features/Profile/PrivacyPolicyView.swift:54, 72-76, 12`; opened from `Features/Profile/PrfPages.swift:144-149`.
- Scenario: Profile > Privacy > "Read the full policy" shows "Review draft · December 2026" and "Contact details are added before public launch."
- Fix: the owner supplies the URL, contact email and address. Then drop the "Review draft" line, and add a test that fails while they are unset.
- Confidence: high.

**2. Defect: a new user's first Home shows missed workouts.**
- Where: `Features/Home/HomeDays.swift:221-224` (row) and `:260-266` (card); plan from `Model/ProgramEngine.swift:2367`.
- Any planned weekday before today with no log is drawn as `.missed`. The program's start date is never compared.
- Scenario: someone finishes onboarding on a Thursday. Monday to Wednesday training days show the dashed missed tile, and tapping one says "Not logged. No workout saved this day." Switching program mid-week does the same.
- Fix: pass `ProgramProgress.started` (`ProgramEngine.swift:411`) into `HomeContext`, and use `.none` / "Before you started" for earlier days.
- Confidence: high.

**3. Defect: unsaved edits are lost on Back or swipe-back.**
- Where: `Features/Progress/PrgKit.swift:722, 740` (plain `dismiss()` plus `.keepsSwipeBack()`). `TrnPage` has no guard either.
- Scenario: `MsrLogPage` loses up to 16 typed measurements and a photo. `WorkoutEditPage` loses every correction. `PrfEditProfilePage` (`PrfPages.swift:187+`) loses the name and photo.
- Fix: add an `isDirty` hook to the page kits. When dirty, turn off the swipe and confirm "Discard changes?".
- Confidence: high.

**4. Accessibility: VoiceOver speaks the wrong weekly volume in kg.**
- Where: `Features/Home/HomeQuietLine.swift:186`.
- `volume` is already in display units (`HomeView.swift:137, 272`), and `Units.total` converts it again.
- Scenario: a 25,000 kg week is read as about 11,340 kilograms. The visible text is right.
- Fix: use `volume.formatted()`.
- Confidence: high.

**5. Defect: the calculator's "Make X my goal" does nothing visible.**
- Where: `Features/Calculators/CalcStrength.swift:42-45`.
- It writes `BodyKeys.maxGoal`, whose only drawn consumers are dead views, and does so for whichever lift is picked. The goal the app shows is `LiftGoal` (`Features/Progress/LiftGoal.swift`, read by `LiftPage.swift:88`).
- Scenario: the button says "Goal set", and no goal appears anywhere.
- Fix: save a `LiftGoal` for the chosen lift, with the same "replaces your … goal" warning, or remove the button.
- Confidence: high.

## Medium

**6. Defect: a superset can crush Home's focus line.**
- Where: `Features/Home/HomeLineup.swift:506-523`.
- `big` can be "185 + 135" at Unbounded 44/38. `.fixedSize()` stops `minimumScaleFactor` from working.
- With the real font, "185 + 135" is 226 pt wide at 44 and "102.5 + 60" is 259 pt, inside a 322 pt card. The lift name is left about 50 pt, or 15 pt.
- Fix: remove `fixedSize` and use a smaller or stacked pair.
- Confidence: high on the arithmetic, not rendered.

**7. Defect: workout edit silently drops invalid numbers.**
- Where: `Features/Progress/WorkoutEditPage.swift:352` (`_ = take(now)`).
- Scenario: clear the reps field or type an out-of-range weight, then Save. The old value is kept while the field showed something else.
- The fields are also 36 pt tall (`:348`) and the move keys 36 pt wide (`:188`).
- Fix: mark the field invalid and disable Save.
- Confidence: high.

**8. Defect: the weigh-in sheet hides which day it is for.**
- Where: `Features/Health/BodyEntrySheet.swift:120-121`.
- The only visible date control reads "TIME 7:42 AM", even when editing last week's entry or after picking another day. The row that showed the date (`whenRow`, `:241`) is unused.
- Fix: label it "WHEN" and show the day when it isn't today.
- Confidence: high.

**9. Defect: a supplement can't be corrected once ticked.**
- Where: `Features/Health/Supplements.swift:79-83, 504-521`.
- Name and dose look editable, but Save fails with "Entry not changed. Check that this entry still exists…". The only way to fix a typo is to delete the history or add a duplicate.
- Fix: allow the edit, or disable the fields and say why.
- Confidence: high.

**10. Defect: Height is a dead end.**
- Where: `Features/Profile/PrfPages.swift:82-84`.
- "Height · Not set" can't be tapped. It can only be set through a calculator or Apple Health.
- Fix: make it an editor row.
- Confidence: high.

**11. Defect: settings for a tile that no longer exists.**
- Where: `Features/Health/StepsView.swift:605, 618-642` (Home tile style, Walker) and `Features/Water/WaterSettings.swift:138-147` ("How Water looks on Home").
- `HomeTileStyles` is consumed only by dead views. I checked that the widgets don't read these keys.
- Fix: remove both rows.
- Confidence: high.

**12. Defect: distance is always in miles.**
- Where: `Features/Health/StepsView.swift:353, 370` and the distance text in `Features/Health/StepAwards.swift`. Outside my slice, `Shared/HomeTileRules.swift:621-625` does it for the widgets.
- Scenario: a kg/cm user reads "3.4 mi" and hears "miles".
- Fix: add one distance formatter keyed on `Units.current`.
- Confidence: high.

**13. Defect: All lifts shows ambiguous dates.**
- Where: `Features/Progress/AllLiftsPage.swift:69-73`.
- `dayWord` returns weekday and day number with no month, on a list covering the whole log. A lift last done on March 30 reads "Mon 30".
- Fix: add the month after 7 days and the year when it differs.
- Confidence: high.

**14. Defect: water sheets clip on a small phone.**
- Where: `Features/Water/WaterDrink.swift` (`OtherAmountSheet`, `YourDrinkSheet`) and `Features/Water/WaterEntrySheet.swift` (edit).
- They have fixed detents and no `ScrollView`. I estimate 350-378 pt of content against about 333 pt for `.medium` on an iPhone SE, before larger text.
- Fix: add a `ScrollView` and allow `.large`.
- Confidence: medium, not rendered.

**15. Accessibility: grey3 used for text.**
- `Features/Health/MsrLogPage.swift:369, 386` (last value and unit): **3.14:1** on the page.
- `Supplements.swift:441`: **2.95:1** on surface.
- Placeholders at `Features/Profile/EquipmentSettings.swift:83` and `PrfPages.swift:278`.
- AA needs 4.5:1, and SPEC.md says grey3 isn't for text.
- Fix: use grey2 (6.27 on page, 5.90 on surface).
- Confidence: high.

**16. Accessibility: onboarding ignores Dynamic Type and has small targets.**
- Where: `DesignSystem/OnboardKit.swift:12-82` (`ObType` is all fixed sizes) and `:314-336` (wash chips 30/34 pt, no `hitSlop`). Folded tiles are 40 pt on an SE (`Features/Onboarding/OnboardingFlow.swift:476`).
- Fix: route `ObType` through `BruutFont.text`, and add `.hitArea44()`.
- Confidence: high.

**17. Performance: ten years of step awards computed and never used.**
- Where: `StepsView.swift:95` passes `StepAwards.all(…)` to `StepChartCard`, which never reads `awards` (`Features/Health/StepChart.swift:103`). Its badge sheet state `open` (`:117`) is never set either.
- The walk runs every time the Steps body is evaluated.
- Fix: delete the parameter, the sheet and the call.
- Confidence: high that it is waste, cost not measured.

**18. Performance: Home recomputes numbers nobody shows, including while logging.**
- Where: `Features/Home/HomeView.swift:119-177, 222`.
- `glance()` builds streak, strip, bars, month and records on every body, but only `volume.last` is used.
- Similar work in `body`: `Features/Progress/ProgressTab.swift:27, 95, 332-335, 353`, `CalendarPage.swift:20` (a full `Dashboard` per day tap), and `LiftPage.swift:348-356`.
- Fix: compute only the volume, and cache the rest by `historyRevision`.
- Confidence: high on the pattern, cost not measured.

**19. Defect: the Platinum icon asks for something users can't see.**
- Where: `Model/AppIconStore.swift:85, 271` ("Top rung of a badge").
- Badges have no entry point in the live app. `Route.badges` is only pushed by the UI-test screen switch (`App/GymMaxxApp.swift:641-643`).
- Fix: link Badges from Progress, or change the unlock rule and its words.
- Confidence: high.

**20. Defect: "Your weight" silently ignores out-of-range numbers.**
- Where: `EquipmentSettings.swift:61-69`.
- Outside 80-400 lb nothing is saved, but the field keeps showing what was typed.
- Fix: show the range note the dumbbell field already has.
- Confidence: high.

## Low

**21. Defect: the lift chart goes blank after an edit.** `LiftPage.swift:50` `reread()` calls `plot` without a weight. For "Reps at", `LiftSeries.swift:295` then returns nil for every session.
- Scenario: with "Reps at" selected, open a session, edit it and go back. The chart is empty until you change the range.
- Fix: pass the key weight as `reload()` does (`:502`).
- Confidence: high.

**22. Defect: some deletes have no confirm or undo.** These are the supplement context menu (`Supplements.swift:403`, erases all tick history), weigh-ins (`HltBodyPages.swift:57-68`) and measurements (`MsrPages.swift:325, 374`). The matching supplement and weigh-in editors do confirm.
- Fix: reuse those dialogs or `UndoToast`.
- Confidence: high.

**23. Defect: the weight chart repeats axis labels.** `Features/Health/BodyPage.swift:575-583` rounds to whole numbers, giving "83, 83, 84" on a stable weight.
- Fix: one decimal or a minimum span.
- Confidence: high.

**24. Defect: Undo vanishes early on Health.** `HealthTab.swift:69` uses the message as the task id, so a second "Added 12 oz" doesn't restart the 5 seconds.
- Fix: copy `toastToken` from `WaterTrackerView.swift:85-90`.
- Confidence: high.

**25. Defect: stale or misleading status rows.**
- `SettingsView.swift:155-159`: "Off in iOS Settings" isn't re-checked when you return.
- `ProfileView.swift:147`: shows "4 on" even when notifications are denied.
- `PrfPages.swift:19, 39`: Apple Health says "On" once access was ever asked.
- Fix: re-check on `scenePhase == .active`.
- Confidence: high.

**26. Defect: onboarding forgets.** `Features/Onboarding/OnboardingFlow.swift:125-136` keeps `step` in `@State` only, so killing the app restarts it. Going Back and forward again resets a program chosen through Change. The progress count also jumps between 6 and 5 (`OnboardingPayoff.swift:47`).
- Fix: persist the draft, and keep a manual pick.
- Confidence: high.

**27. Accessibility: small targets and text.**
- The "+N more" row is 32 pt (`HomeCardViews.swift:527`).
- "save"/"off" is 10 pt and can shrink to about 7 pt (`HltStepCards.swift:291`).
- `ProgressLook.footCaps` is a fixed 10 pt, used in Year in Iron.
- Confidence: high.

**28. Consistency: old kits on live screens.** Affected: `SupplementEditor`, `WeightEntrySheet`, `MeasurementEditSheet`, the Water sheets (`WaterSettingsRows` sits inside the new-kit Health settings page), `RecapView`, the app icon picker's button and grid, Year in Iron, and Machines (plain system `List`).
- Confidence: high.

## Dead code (item 29)

A name-based script over my slice found about 7,300 unreferenced lines plus about 850 used only by tests. It covers top-level types only.
- **Largest (some lines test-only):** HomeOpenKit 907, HomeStatTiles 417, TrendChart 404, Bands 345, TrainLook 345, WorkoutHeatmapCard 324, Ahead 301, WaterCard 286, PlateWall 258, HomeCard 250, ProfileSections 242, CalendarBoards 238, EditProfileSheet 235, MuscleMap 222, HomeOpenRules 219, ProgressKit 203, HomeLook 199, HomeTiles 193, MarkAndDots 182, WaterDayList 182.
- **Not in those totals, unreachable in Release:**
  - `MonthlyRecapView` (674 lines, UI-test route only). It still has "is on the way" copy on two tabs, so don't expose it as is.
  - `BadgesView` (165) and `PaywallView` (339, `offersPro = false`).
  - The badge moment in `BadgeInbox.swift`. `BadgeInbox.sync` is still called from `DoneView.swift:73`, so keep that part.
- **Members with no caller:** `StepAwardsSection` (`StepAwards.swift:474-529`), `AllWeighInsSheet` (`BodyEntrySheet.swift:337-425`), `LiftPage.maths` (`:525-546`), and `WaterEntrySheet`'s add/remove modes. `LiftDots` is live (Year in Iron).
- **Caution:** `ProfileGoalsPage` is never opened, but `HltStepCards.swift:99` uses its `stepsText`. Tests, including `MonthRecapTests` and `DesignLintTests`, may need updating.

## Polish (item 30, not defects)
- "Your glass" (`WaterTrackerView.swift:415`) and "Your drink" (`WaterSettings.swift:120`) name the same thing.
- "BRUUT" and "Bruut" are mixed in sentences: `WaterTrackerView.swift:403`, `StepsView.swift:140`, `BodyPage.swift:129, 136, 231`.
- British and US spelling are mixed: "Favourite day" (`YearInIron.swift:29`), "centimetres" (`PrfUnitsPage.swift:22`), "licence" and "Control Centre", beside "milliliters".

## SPEC.md vs code
I found no outright contradiction. Two departures: grey3 is used for text (item 15), and onboarding uses a 16 pt gutter on every phone where SPEC has 20/16.

## The five I'd do first
1. Finish the privacy policy (1). It blocks release and needs the owner's details.
2. Stop showing missed days before the start date (2). It is every mid-week sign-up's first screen.
3. Guard unsaved edits in the page kits (3). A small shared change covers three pages.
4. Fix the one-line and wrong-value bugs together: 4, 12, 13, 21, 23, 24.
5. Remove the controls that do nothing and fix the forms that swallow input: 5, 7, 9, 10, 11, 20.

## Checked and correct
Formulas and unit conversions for body fat, BMI, FFMI, 1RM, DOTS, Wilks, GL, TDEE and macros. Water animation and tilt sensor pause off screen and respect Reduce Motion. The widget gallery only opens under UI testing. "Hide strength level" can be undone in Appearance. CSV quoting and erase-all confirmation are fine.

## Not reviewed
- **Not read:** `Voice.swift`, most of `HomeToday.swift` and `MuscleMap.swift`, `YearInIronModel.swift`, `WorkoutDaySummary`, `StepBuckets`, `WaterDaySummary`, `Components/Splash.swift`, `RefreshWalk`, `Medals`, `Controls`, `RollNumber`, the equipment, muscle and exercise art files, and most of `WidgetGallery`.
- **Can't be judged here:** real layout on an SE, VoiceOver order, performance cost, and anything that needs HealthKit or notification permission.
