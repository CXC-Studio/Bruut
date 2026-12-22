Commit 60b1b50, build 29. Read-only source audit: nothing was compiled, run or tested.

# Data and platform audit, 2026-12-22

**Scope.** Model, Services, Shared, App, widgets, watch and `project.yml`. `Features/` and `DesignSystem/` were audited separately.

**Limits.** This was done by reading source and grepping. Confidence is about the code logic. Where a finding depends on iOS behaviour, it says so. Paths are under `ios/GymMaxx/` unless they start with `ios/`.

**Overall.** The maths and the Finish crash recovery are careful. The main risks are where history is stored, no way out when a stored value is unreadable, and no backup a user can restore. No `fatalError`, `try!`, networking or third-party code was found in this slice.

## Findings, most severe first

### 1. HIGH, data loss. All training history lives in UserDefaults values that grow without limit

- **Where:** `Model/HistoryStore.swift:94-117`, `Model/HistoryCommit.swift:62-66,177`
- **Problem:** every Finish re-encodes the full `liftSets` and `workoutLog` lists into single values. Each also has a full `-backup` copy. No size guard was found.
- **Scale:** a synthetic 6-lift, 24-set workout modelled on the structs encoded to about 15 KB of sets plus 6 KB of receipt. `liftSets` would reach 4 MiB after about 280 workouts, roughly 16 months at 4 a week.
- **Failure:** iOS logs values of 4 MiB or more as invalid. If it also refuses to persist them, the in-process read-back at line 112 could still pass. The draft would then be deleted (`App/WorkoutSession.swift:2590`) and the workout gone at next launch.
- **Fix:** move history to atomic, protected files or SQLite/SwiftData, with a verified one-time migration. Until then, warn or stop at about 3 MB.
- **Confidence:** high on growth, medium on the iOS outcome. Test a 4 MB+ value on a device.

### 2. HIGH, data integrity. One unreadable history value blocks every Finish, permanently

- **Where:** `Model/HistoryCommit.swift:44-54,177`; `App/WorkoutSession.swift:2549-2554,3015-3037`
- **Problem:** `Checked` returns nil when bytes don't decode, so `finish` fails. `load()` keeps a copy but never repairs the live key.
- **Failure:** after a corrupt value or a schema downgrade, every workout ends in "couldn't save". Retry can then set `recoveryConflict`, which also blocks Discard. Setting the draft aside works, but the next workout fails the same way.
- **Tests:** `aCorruptLogIsKeptAndNeverWrittenOver` recovers through the `add` functions, which production saves don't use.
- **Fix:** after a verified `preserve()`, restore from `-backup` or start fresh, and tell the user.
- **Confidence:** high on logic; the trigger is rare.

### 3. MEDIUM, data integrity. The same dead end exists for programs and the saved plan

- **Where:** `Model/ProgramEngine.swift:2305-2314` (`ProgramRun.save`); `App/WorkoutSnapshot.swift:188-196` (`TodayPlan.save`)
- **Failure:** if `programRun` or its shelf doesn't decode, `save` silently returns. Choose, Restart, Edit and Start then do nothing. There is no backup copy.
- **Fix:** preserve the bytes, reset, and return an error the UI can show.
- **Confidence:** high; rare trigger.

### 4. MEDIUM, data loss. There is no restorable backup

- **Where:** export is CSV only; grep found no import path. `Model/ManualEntry.swift:84-89` excludes the Quick log from device backup.
- **Failure:** findings 1 and 2 have no user-level recovery. Quick log is lost on a phone change, and in the `BRUUT_LOG_ONLY` build that is the entire log. The privacy policy discloses the exclusion, and no export for it was found.
- **Fix:** full JSON export and import. Let Quick log back up, or warn in its UI.
- **Confidence:** high.

### 5. MEDIUM, progression. Without the smallest plates, barbell lifts can stop progressing

- **Where:** `Model/ProgramEngine.swift:1677-1682,2084-2088,2181-2198`; `Model/Progression.swift:403-424,432-459`
- **Problem:** the next weight is always +5 lb or +2.5 kg. If the plates can't make it, the app never tries the next weight they can make.
- **Failure:** the smallest plate is 5 lb and the lifter hits every rep at 185. 190 isn't loadable, and 195 is within the 10% cap but never offered. Routines say "This plate list can't make it"; programs just repeat. Program lower-body lifts do try +10 lb, but the cap blocks it under 100 lb.
- **Fix:** define the first step as the next loadable weight, and use it in the cap check.
- **Confidence:** high. The routine message shows the hold is known, but it has no exit.

### 6. MEDIUM, data integrity. Renaming a custom exercise breaks program days that use it

- **Where:** `Model/CustomExercises.swift:219-223`; `Model/ProgramEngine.swift:1089-1092`
- **Problem:** rename updates history, routines and today's plan, but not `ProgramRun.edits` or its memory keys. The slot is looked up by its old name.
- **Failure:** add custom "Landmine Row" to a program day, then rename it. The lift disappears from the day as "Unavailable today", and its program progress sits under the old key. Max estimates also skip older visits (exact name match, line 908).
- **Fix:** look up by `customID` first; migrate slots and memory keys, including the shelf.
- **Confidence:** high.

### 7. MEDIUM, streaks. Changing training days per week rewrites past streaks

- **Where:** `Model/TrainingLog.swift:83,222-259`
- **Problem:** the current target is applied to every past week.
- **Failure:** 20 weeks at 3 of 3, then switch to 5 days: the streak drops to 0. Lowering the target invents one. No test covering a target change was found.
- **Fix:** store the target with an effective date.
- **Confidence:** high.

### 8. MEDIUM, streaks. The step streak is capped at about 10 weeks and misses real days

- **Where:** `Model/Steps.swift:46,449,465-502`
- **Problem:** only 70 days are loaded, and a day with no stored goal gets goal 0, which can't count as a hit.
- **Failure:** 15 good weeks show as about 10. A 15,000-step day when the app never ran counts as missed.
- **Fix:** store completed weeks, and use the last known goal for gaps.
- **Confidence:** high on the cap, medium-high on the gaps.

### 9. MEDIUM, widgets. Opening the app briefly can blank the Steps widgets

- **Where:** `App/GymMaxxApp.swift:277-334`; `App/AppIntentsWidgetSync.swift:317-326`
- **Problem:** foregrounding clears cached readings, then publishing with nothing loaded deletes the shared snapshot.
- **Failure:** open the app and leave before Health answers. The widgets stay empty until a later successful refresh.
- **Fix:** delete the snapshot only when access is off; otherwise keep the last good one.
- **Confidence:** high.

### 10. MEDIUM, widgets. Training widgets reset at midnight until the app is opened

- **Where:** `Shared/WidgetData.swift:39-48`; `Shared/TodaySnapshot.swift:82-103`; `ios/GymMaxxWidgets/TodayWidget.swift:38-49,123`
- **Failure:** each morning Today says "Open Bruut", and streak and week progress are gone, just when the plan is useful.
- **Fix:** keep streak and week separate from the dated plan, and publish tomorrow's plan as a second timeline entry.
- **Confidence:** high. The plan expiry looks deliberate; losing the streak looks like a side effect.

### 11. MEDIUM, lifecycle. A notification tap that launches the app loses its destination

- **Where:** `App/GymMaxxApp.swift:225-230`
- **Problem:** the notification delegate is set in a SwiftUI `.task`. Apple requires it before launch finishes. The router also drops URLs that arrive before it is connected.
- **Failure:** tap the Monday recap with the app closed and it opens Home.
- **Fix:** set the delegate in `didFinishLaunching` and queue one pending URL, as `AppLinks` does.
- **Confidence:** high on code order, medium-high on the result.

### 12. MEDIUM, product. Cable, machine, Smith and assisted lifts have no history until a station is created

- **Where:** `Model/LiftHistory.swift:237-247`; `Model/StationBook.swift:30-36`
- **Failure:** a gym user logs lat pulldown for weeks and sees no last weight, records or progression. Sets logged before the station exists stay excluded afterwards.
- **Fix:** create a default station automatically and offer to adopt earlier sets.
- **Confidence:** high on behaviour. The code comments say it is intentional, so this is an owner decision.

### 13. MEDIUM, performance. Saves get slower as history grows

- **Where:** `App/WorkoutSnapshot.swift:44-54`; `App/WorkoutSession.swift:2950-2970,3071-3085`
- **Problem:** each set tick rewrites the draft on the main actor, including each lift's saved history. Finish re-encodes everything.
- **Fix:** leave history out of the draft, and encode off the main actor.
- **Confidence:** high on the design, medium on visible lag (not measured).

### 14. LOW-MEDIUM. Lock Screen LOG SET can do nothing after iOS ends the app

- **Where:** `Shared/WorkoutActivity.swift:234-262`; `App/WorkoutSession.swift:699`
- **Problem:** the button token and handler exist only in memory. A new process has neither, and the tap returns silently.
- **Fix:** open the app when the token is unknown.
- **Confidence:** medium-high.

### 15. LOW. Water changes ignore save failures

- **Where:** `Model/WaterStore.swift:473-490,945-950`; `App/AppIntentsWidgetSync.swift:434-450`
- **Failure:** a failed write still shows as added, and the widget inbox is cleared, so the drink is gone at relaunch.
- **Fix:** copy the pattern in Body logging, which handles this correctly.
- **Confidence:** high.

### 16. LOW. The widget water inbox is an unlocked read-modify-write across two processes

- **Where:** `Shared/HomeWidgetData.swift:434-456`
- **Failure:** a widget tap while the app drains the inbox can be lost.
- **Fix:** use one key per tap or a file lock.
- **Confidence:** medium.

### 17. LOW. Erase all data can stop halfway

- **Where:** `Services/DataEraser.swift:8-52`
- **Failure:** it can return false after Quick log is already erased. It also ignores `discard()` doing nothing in the `recoveryConflict` state, leaving an active session on screen.
- **Fix:** check everything that can fail before erasing anything, and force the session closed.
- **Confidence:** medium.

### 18. LOW. Notification content

- **Where:** `Services/Notifications.swift:241-279`
- **Failure:** new users can get "0 of N training days", and the daily reminder fires on days already trained.
- **Fix:** skip the recap with no workouts, and skip the reminder on trained days.
- **Confidence:** high.

### 19. LOW. Any web page can open `bruut://start` and start a workout

- **Where:** `App/GymMaxxApp.swift:336-357`
- **Fix:** ask first when the link comes from outside the app.
- **Confidence:** high.

### 20. LOW. Warm-up label is truncated

- **Where:** `Model/SmartSets.swift:121-131`
- **Failure:** a 102.5 lb warm-up reads 102 beside plates for 102.5. This needs 1.25 lb plates, which Settings doesn't offer in lb, so it may be unreachable.
- **Fix:** keep the exact value in the label.
- **Confidence:** medium.

### 21. LOW. Strength levels use placeholder, men-only thresholds

- **Where:** `Model/SmartSets.swift:251-259`, shown at `Features/Progress/LiftPage.swift:406`
- **Fix:** hide them or source thresholds for both sexes.
- **Confidence:** high.

### 22. LOW, unverified. Deleting water may not remove it from Apple Health

- **Where:** `Services/WaterHealthSync.swift:42,72-87`
- **Problem:** delete runs a read query, but read access is never requested. If HealthKit errors, the sample stays.
- **Fix:** `deleteObjects(of:predicate:)` avoids the query.
- **Confidence:** low; test on a device.

### 23. LOW. Dead code

- `BodyMath.ffmiWord` (`Model/BodyNumbers.swift:104`) and `SmartSets.dots` (`Model/SmartSets.swift:280`) have no callers.
- `BodyStore.loggedParts` (`Model/BodyStore.swift:250`) is used only by tests.
- **Confidence:** high, by grep.

### Checked, no problem found

Half-kilo conversions, the 10% cap, week arithmetic across DST, exact-payload crash recovery at Finish, workout edit/delete/undo, HealthKit workout de-duplication, calorie and protein formulas.

## App Store / external TestFlight readiness

**Blockers**

- The privacy policy URL is a literal placeholder. Contact email and mailing address are nil, and the page says "Review draft" (`Features/Profile/PrivacyPolicyView.swift:12-25,54,72`).
- Build 29 is not on TestFlight. `CLAUDE.md` says the signed upload failed at archive on 2026-12-18, and infers a certificate limit.

**Fix before submitting**

- `ITSAppUsesNonExemptEncryption` is not set, so each upload needs the export-compliance answer.
- The Watch app is a stopwatch only, isn't embedded and has no link to the phone. Don't advertise watch logging.
- Paywall code exists with `offersPro = false`, and products are local only. Keep it unreachable or finish it.
- The App ID needs HealthKit Background Delivery enabled (`project.yml` comment). The portal could not be checked.

**Looks fine:** Health, camera, photo and alarm purpose strings match the use found, and no gap was found in the privacy manifests.

## The 5 changes to make first

1. Move history out of UserDefaults, with a verified migration (1).
2. Recover from unreadable history, program and plan values (2, 3).
3. Add full export and import, and decide on Quick log backup (4).
4. Fix the wrong or stuck training results: next loadable weight, custom rename, streak target (5, 6, 7).
5. Fix widget blanking and cold-launch notification taps (9, 10, 11).

The privacy URL, contact details and signing need the owner and can run in parallel. Finding 12 needs an owner decision.

## Not reviewed

- **Not opened, or only grepped:** ProgramCatalog, LiveCoach, CoachFacts, MuscleActivity, Badges, DumbbellRack, ProgramWeekPlan, ProgramMinutes, ProgramChoice, TodayWorkout, StrengthPreview, SprintData, DemoLog, BodyLog, Feel, RestFeel, Perf. Also the drawing code in the widgets, LiveFaces, WidgetFaces and HomeTileKit.
- **Read in part:** WorkoutSession, LiftHistory, Progression (to line 920), LiftSeries, PlanHistory, Plateau, RoutineStall.
- **Needs a device or Mac:** the 4 MB limit, HealthKit denial and delete behaviour, widget refresh timing, cold-launch notifications, Live Activity after termination, Swift 6 warnings, signing.
