Audit of commit 60b1b50 (build 29), 2026-12-22. Read-only: nothing was compiled, run or triggered.

# Tests, local tooling and release pipeline

Two security findings (15, 16) are omitted from this public copy; the owner has the full report.

"TF" means `.github/workflows/testflight-internal.yml` on `review/bruut-testflight-29`. Run numbers are GitHub Actions
run ids. Times are UTC.

Four details were corrected when this file was written, after re-checking: the waits in finding 7, how `restoreSaved` is
reached in finding 2, the number of fixed sleeps in finding 20, and the number of conditional skips under "Suite quality".

## Two things to know first

### Why build 29 failed (about 95% confident)

The account is at Apple's limit for Development certificates, because the step that cleaned them up was deliberately
dropped at build 17. This is unconfirmed until someone looks at the certificate list.

- The workflow up to build 16 had a step, "Revoke development certificates left by earlier CI runs". It is still on
  `main`, `.github/workflows/testflight-internal.yml:291-328` (added in 6aa627b). TF:6 now says "No revocation".
- Runs on 12-06, 12-09 and 12-13 (47598730380, 48228011234, 49164843775) each found exactly one "Created via API"
  certificate and revoked it. So each run creates one.
- Since that last cleanup, 10 signed archives have succeeded with no revocation: builds 16, 17 (twice), 18 and 23 to 28.
  The next one, build 29 (run 50336085715), failed after 14 seconds. Build 28's archive (run 50287311308) took 12 minutes.
- The log scan matched "maximum number", "revoke" and "No profiles". It did not match "already has" or "private key",
  the wording of the different certificate error in run 46774332035 on 12-01.

### Build 28 is uploaded, but testers did not have it at the last check

- Run 50291755425 (12-18, 12:06) shows `VALID`, `READY_FOR_BETA_TESTING` and "Internal group 1 has build 28: false".
- Run 50336659312 (16:20) still shows `READY_FOR_BETA_TESTING`. A build testers have shows `IN_BETA_TESTING`.
- Builds 24, 26 and 27 looked the same after upload. 26 and 27 were in the group by the next check. 24 was still not in
  it when last checked.
- Someone probably has to add each build to the internal group in App Store Connect. This may have changed since 12-18.
- The 11:55 status failure (run 50290076702) only meant Apple did not list the build yet, one minute after the upload.

## Findings, most severe first

### 1. High, release: every signed run creates a Development certificate

TF:276-294.

- Now: in Apple Developer > Certificates, revoke only the Development certificates named "Created via API", then start
  the upload again. Builds on TestFlight are not affected. The list there also confirms the cause.
- Smallest lasting fix: store one Development `.p12` as an environment secret and import it into a temporary keychain
  before archiving. Automatic signing should then reuse it.
- Strongest fix: a stored Distribution certificate, App Store profiles for both bundle ids, manual signing and no
  `-allowProvisioningUpdates`. It needs yearly renewal and per-target profile settings.
- Fallback: restore the old revoke step.
- Exporting from an unsigned archive with only the API key is not a safe swap without a trial. An unsigned archive has no
  signed entitlements, so the HealthKit and app-group entitlements could be lost.

### 2. High, test gap: recovering a workout after the app is killed

- Untested: the body of `WorkoutSession.restoreSaved` (`WorkoutSession.swift:3138`), `saveNow` and `pinSnapshot` (2962,
  3039), and `SavedWorkout.save`, `load` and `keepAside` (`WorkoutSnapshot.swift:502-548`).
- Unit suites that build a session set `WorkoutSession.persists = false`, so nothing is written. `restoreSaved` does run
  in every session's `init`, but no test puts a draft there for it to restore. UI tests run with `-uiTesting`, which skips
  this code. Only the snapshot's JSON round trip is tested.
- Scenario: a change breaks restore, all 1,475 tests pass, and a lifter loses the workout in progress.
- Fix: make the draft URL injectable. Test save, new session, restore; a corrupt file; a newer version; a conflicting
  writer; an interrupted Finish. High confidence.

### 3. High, test gap: no UI test writes real workout history

- `HistoryCommit.swift:178` and `LiftHistory.swift:490,514` return early under `-uiTesting`. DoneFlow, StopFlow and
  WorkoutEdit therefore prove the interface against in-memory demo data.
- The store has good unit tests (FinishPersistence, HistorySafety, HistoryStorage).
- Fix: one UI test on a scratch store: log, finish, terminate, relaunch, check history. High confidence.

### 4. High, pipeline: the upload does not check that CI passed

- TF:12-19 only says so in a comment. For build 29 the simulator suite never ran on the pinned commit 60b1b50. It ran on
  4d1e9c8 (run 50311038714), which has the same `ios/` tree, but a person had to know that.
- Scenario: an unverified SHA with matching pins ships.
- Fix: give the job `actions: read` and require successful runs for that `ios` tree. High confidence.

### 5. High, pipeline: tests run on a different toolchain from the one that ships

- Simulator suites use Xcode 26.6 and iOS 26.5 (run 50311038714). The signed upload uses Xcode 27.3 and its SDK
  (run 50287311308).
- Scenario: a SwiftUI change tied to the newer SDK first appears on testers' phones.
- Fix: run at least standard-Debug on `xcode-27` with an iOS 27 simulator, and keep iOS 26. High confidence.

### 6. Medium, diagnostics: the real signing error is thrown away

- `archive.log` is reduced to a word list (TF:351-363) and then deleted (TF:372). The older workflow printed error lines
  through `.github/testflight/redact.pl`.
- Fix: bring back `redact.pl` and, before cleanup, print
  `grep -hE "error:|ITMS-" build/*.log | sort -u | head -60 | perl redact.pl`. Also print the Development certificate
  count before signing. High confidence.

### 7. Medium, CI: each push starts 8 macOS jobs and runners are often not available

- 64 jobs across 27 runs ended with "The job was not acquired by Runner of type hosted". 53 of them ended after 15 to 30
  minutes, the rest after 34 to 71. This includes 4d1e9c8, attempt 1 (run 50311038714).
- That pattern fits a macOS concurrency limit. The account's plan was not visible.
- Seven jobs each do a full simulator build (14 minutes in standard-Debug), so one type error fails them all separately.
- Fix: one compile job first, then fan out from its build products.

### 8. Medium, cost: about 8,600 macOS minutes in six days (12-13 to 12-18)

- They are free only while the repository is public. The claim in `CLAUDE.md` is right for the two review workflows: both
  test `private == false`.
- If the repository goes private those jobs are skipped, but the TestFlight workflow has no such guard, so unverified
  uploads would stay possible (finding 4).

### 9. Medium, triggers: the path filters are wrong in both directions

- `v17-device.yml` has no filter, so a docs-only push to the review branch starts four macOS jobs.
- `v13c-apple.yml` ignores `run.sh`, `ios-tree` and itself, so changing which tests run does not run them.

### 10. Medium, pipeline: the binary that ships is never inspected

- `verify_signed.py` has a `distribution` mode, but the workflow only calls `archive`. Export then re-signs and uploads in
  one step.
- Fix: export to disk, verify it as `distribution`, then upload that file. High confidence.

### 11. Medium, test gap: the logger in kilograms

- `WeightUnitTests` is strong: every half kilo from 0 to 500 round-trips. It passes units explicitly and never changes the
  app setting.
- Session code that reads `Units.current` (`WorkoutSession.swift:3720-3731, 3776, 4224-4283`) runs in kilograms only in UI
  layout checks. `Units.set` and `settleUnit` have no test.
- Fix: an injectable unit, and one typed-kilogram session test through to saved history.

### 12. Medium, test gap: rest alerts

- `RestAlerts.swift`, the `RestAlarm` class and the notification queue have no tests, and `RestAlerts` returns early under
  `-uiTesting`.
- Scenario: background arming breaks and the "rest over" alert never fires.
- Also untested: Health body-fat conversion (`toHealth` and `fromHealth` in `BodyHealthSync.swift`) and purchasing
  (`Store.swift`).

### 13. Medium, tooling: `check-readiness.sh` omits 17 of 38 UI tests

- SetTableUITests 7, NavClearanceTests 6, RefreshUITests 3, WorkoutEditUITests 1. CI's `run.sh` omits none.
- It would stop at the discovery check (lines 85-87) after the first build.
- Fix: add the four classes on line 61. This was done in the working tree on 2026-12-22, after the audit.
- Better: have `verify-results.py` print the arguments from `selected()` and use that in both scripts.

### 14. Medium, tests: the Watch app is never compiled in CI

`run.sh` and `archive.sh` build only the `GymMaxx` scheme. Fix: one `BruutWatch` simulator build.

### 17. Low to medium, tests: PerformanceTests cannot fail on a slowdown

It costs about 24 minutes a push and applies no timing threshold (`PerformanceTests.swift:8`). Fix: run it weekly or before
a release, or add generous ceilings.

### 18. Low to medium, tests: the screenshot walks catch failed launches, not bad layouts

They check a stage note and a non-empty PNG. The `plain` onboarding shots (`.github/v13c/screens.sh:131-140`) use a fixed
7-second wait and no readiness check, so a blank screen passes.

### 19. Low, tests: the deletion guard is stale

`verify-results.py` requires at least 1,153 standard Debug tests and there are 1,475, so 322 could vanish unnoticed. It
also hard-codes many method names, so a rename breaks CI. Fix: raise the floor each build and drop most of the names.

### 20. Low, flakiness: fixed sleeps and the real clock

15 `Thread.sleep` calls in UI tests outside ScreenshotTests, a few of them inside polling loops.
`CoachFactsV10Tests.swift:47` and `CompletionReceiptV7Tests.swift:15` use "now minus 10 minutes", which changes calendar
day if CI runs just after midnight. Fix: inject a fixed clock.

### 21. Low, tooling: `speed-ab.sh` fails on its second run

It deletes the worktree folder without unregistering it, and git then refuses to recreate it (the git behaviour was
reproduced in a scratch repository). Fix: `git worktree remove --force`, then `git worktree prune`.

### 22. Low, status workflow: no message when a build is not listed

`testflight-status.yml:58-60` exits 1 in silence. Fix: print "not on App Store Connect yet", and offer to add the build to
the internal group.

### 23. Low, leftovers

`selectors.csv` is unused, `stage.py` still prints "Build 17", and `ios/README.md` describes a removed workflow.

## What is already good

- Security: actions pinned to commit SHAs, `contents: read` only, no pull-request triggers, the typed confirmation passed
  through `env` and only compared, the key file removed with `always()`, and tokens masked.
- Suite quality: no test with nothing to assert was found, and no disabled tests. Two conditional skips do not apply on the
  simulators CI uses. History storage, progression maths and unit conversion are well protected. The holes are recovery,
  end-to-end saving, kilograms in the live session, and alerts.

## A simpler release scheme with the same guarantee

A git commit SHA already fixes every byte under `ios/`. The tree pin (kept in three places), `candidate.sha256`, its digest
(kept in two) and the count of 719 therefore add no protection on a clean checkout.

1. Trigger the review workflows on `review/bruut-*`, excluding `review/bruut-testflight-*`. Take run and artifact names
   from `github.ref_name`, so there are no edits per build.
2. Replace the manifest checks with `HEAD == GITHUB_SHA`, plus `git diff --exit-code HEAD -- ios` after the build.
3. Keep one release workflow on `main` with inputs `source_sha` and `build_number`. It checks that both review workflows
   passed for that `ios` tree. It replaces the outdated build 16 copy there.
4. Pass the expected build number to `product.py` and `verify_signed.py` through the environment. `project.yml` can then
   stay at a placeholder.
5. Drop the `review/bruut-testflight-N` branches.

## The five changes to make first

1. Clear the stale certificates, add a stored signing certificate and restore redacted error output (1, 6).
2. Add build 28 to the internal group if it is still missing, and have the workflow do or report this.
3. Add draft-recovery tests and one real-storage UI test (2, 3).
4. Make the upload require passing CI, and test on Xcode 27 (4, 5).
5. Compile once then fan out, with the simplified pins (7, 9).

## Not reviewed

- The full build 29 archive log no longer exists.
- There was no access to App Store Connect.
- All 115 unit test files were scanned for patterns, but only a sample was read closely. `ScreenshotTests.swift` was not
  read in full, and the two known art-script problems were not re-checked.
