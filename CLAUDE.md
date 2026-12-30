# BRUUT

BRUUT is a lifting log for iPhone (iOS 26, SwiftUI, Swift 6) with a widget extension and a Watch app (watchOS 26).
This file was checked against commit 60b1b50 (build 29), and what it says of build 30 against db67b6b. If it disagrees
with the code, the code is right; fix this file.

## Names and layout

The product is BRUUT; the Xcode project, scheme and folders kept the old name GymMaxx.

| Target | Bundle id |
|---|---|
| `GymMaxx` (app) | `com.skyhuddle.bruut` |
| `GymMaxxWidgets` | `com.skyhuddle.bruut.widgets` |
| `BruutWatch` | `com.skyhuddle.bruut.watchkitapp` |
| `GymMaxxTests` (Swift Testing, Swift 5 mode) | `com.skyhuddle.bruut.tests` |
| `GymMaxxUITests` (XCTest, Swift 5 mode) | `com.skyhuddle.bruut.uitests` |

- `ios/project.yml` is the project. XcodeGen generates `GymMaxx.xcodeproj` and `Support/` (plists, entitlements) from
  it; both are git-ignored, so edits to them are lost.
- `ios/GymMaxx/Shared` compiles into the app and the widget.
- The Watch app has its own scheme and is not embedded in the phone archive.
- `BRUUT_LOG_ONLY` is a compile flag for a second, journal-only version of the app. CI builds and tests it ("manual"
  suites), so changes have to compile both ways.
- Many Swift comments cite `DESIGN.md`, `mockups/`, `design/bruut-ahead` or research notes. Those files are not on
  the review branches. An old `DESIGN.md` on `inprogress` conflicts with the current tokens.

## Branches

- `main`: the web project (Vite, Wrangler). It has no `ios/`.
- `review/bruut-N`: the source of app build N. The newest N is the current app.
- `review/bruut-testflight-N`: the final `review/bruut-N` commit plus a pin commit that adds the upload and status
  workflows.
- `inprogress`: older work with unrelated history (no merge base).

## Design

- `ios/GymMaxx/DesignSystem/BruutTokens.swift` (colour, type, sizes), `Motion.swift` (the one set of animation tokens; `BruutSpring` and `EquipmentMotion` forward to it), `BruutKit.swift` (surfaces, labels) and
  `BruutButtons.swift` (buttons, chips) are the source of truth for new work. `Sprint`, `HomeOpen` and `LiftTile`
  are older kits still in use on some screens.
- `design/SPEC.md` describes the app in words and names the file behind each section.
- `DesignLintTests` enforces part of this by reading the source: no `Sprint.red` in screens outside a short allow-list,
  haptics through `Feel` rather than `.sensoryFeedback`, no system segmented pickers, no solid state-colour
  backgrounds, no old card styles, and a count of literal type sizes in `Features` that may only go down.

## Build and test

- On a Mac with Xcode 26 or later: `cd ios && xcodegen generate`, then the `GymMaxx` or `BruutWatch` scheme.
- Linux cannot build this app. CI is the only compile check, so say that a change is uncompiled until a run has passed.
- `tools/linux-typecheck/run.sh` checks the app and widgets on Linux with Swift 6.2.3 and hand-written stand-ins for
  Apple's frameworks (`check`), and runs about 1,500 of the unit tests (`test`). It finds mistakes between the app's own
  files. It cannot vouch for Apple's API, layout or drawing, so a pass there is not a compile. See its README.
- Unit tests need a Debug build (`@testable`). `DesignLintTests` also runs in Release.
- `ios/Scripts/verify-results.py` works out the expected tests by parsing the test sources and fails on a missing,
  skipped or duplicate one. It accepts only the `@Test` forms it knows; a parameterised test has to be added to its
  `TABLES`.
- UI test classes are listed by hand in `.github/v13c/run.sh` and `ios/Scripts/check-readiness.sh`. A new class goes in
  both. On 2026-12-22 `check-readiness.sh` gained the 17 UI tests it had been missing; its selection now matches
  `verify-results.py` for standard Debug (checked by comparing the files, not by running it).

## Build number

`CURRENT_PROJECT_VERSION` in `ios/project.yml` stays at 17. `.github/v13c/archive.sh` and `product.py` check for 17 on
review branches, and changing `project.yml` changes the pinned tree. The number Apple sees is `BUILD_NUMBER` in
`testflight-internal.yml` on the testflight branch, which overrides it at archive time.

## CI

Both workflows run on push to `review/bruut-33` only, and only while the repository is public. Pushing a `claude/*`
branch runs nothing. The branch, run and artifact names are edited for each build.

- `v13c-apple.yml`: simulator tests in four suites (standard and manual, Debug and Release). It has a path filter:
  `ios/**` and, in `.github/v13c/`, `reconcile.py`, `stage.py` and `candidate.sha256`.
- `v17-device.yml`: every push. Screenshot walks on a regular iPhone and an iPhone SE, a performance suite, and an
  unsigned Release device archive. Screenshots are artifacts named `bruut-33-…`, kept 7 days.

### Pins

CI refuses a source tree that does not match its pins, so any change under `ios/`, including a README, needs them
regenerated. From the repository root, after committing the source:

1. `git ls-files ios | LC_ALL=C sort | while IFS= read -r f; do sha256sum "$f"; done > .github/v13c/candidate.sha256`
2. Put `sha256sum .github/v13c/candidate.sha256` in the digest assert in `.github/v13c/stage.py`. If files were added
   or removed, also update the file count there (`git ls-files ios | wc -l`: 719 at build 29, 744 at build 30, 753 at build 31, 754 at build 32's
   second push, 756 with Home's rows, 757 with the Health fix, 760 with Train's sections on Home,
   758 with the Train tab gone, 759 with the day swipe,
   764 with the audit fixes, 765 with the reworked Home's card, 770 with its pager and the Progress and Health fixes; 772 at build 33 with the grey on every page and the pager's one card at rest).
3. Put `git rev-parse HEAD:ios` in `.github/v13c/ios-tree` and in the tree test near the top of `.github/v13c/run.sh`.
4. Commit those four files.

`CLAUDE.md`, `design/`, `docs/` and `tools/` are outside the pinned tree.

### TestFlight

`testflight-internal.yml` is started by hand on `review/bruut-testflight-N` and uploads to internal testers. It repeats
the pins (`SOURCE_SHA`, `IOS_TREE`, `CANDIDATE_SHA256`, `BUILD_NUMBER`, the file count), and `product.py` on that branch
checks for N instead of 17. The confirmation text is `upload build N from <full SHA of the testflight branch commit>`.
A run cannot be re-run, only started again, and it stops if Apple already has build N or a higher one.
`testflight-status.yml` only reads state from App Store Connect.

## Two documented procedures that destroy current art

- `ios/Scripts/app-icon/owner/refine.py` draws the retired coral icon with a wider mark, in five of the app's nine
  styles. Its README used to say to copy the result into the app with `cp -R`. That replaces shipped red icons which no
  script here can draw again. `build.py --retired-b-ring` in the same folder writes an even older icon straight into the
  app.
- `ios/Scripts/equipment/render_all.sh`: its `export.py` deletes all of `Equipment.xcassets` first. Fourteen image sets in
  use have no generator in the repository and would be lost: `RefreshLatBar`, `RefreshCable` and `RefreshPulley00` to
  `RefreshPulley11`. `export_bars.py` alone does not clear the catalogue.

The READMEs in both folders start with this warning.

## Status on 2026-12-22

This goes out of date quickly. Check `git branch -r`, the pin commits and the Actions runs before relying on it.

- 2026-12-29: build 31 (`review/bruut-31`, 92f3d39, pushed by the owner) left both workflows on `review/bruut-30`,
  so neither ran for it. Build 32 starts from that commit on `review/bruut-32` for the One screen change (Train merged
  into Home, three tabs). Its first push changes only the CI targets, so that run is the first check of build 31's
  source. Since then Home's card has become a row a lift against last time (`HomeLiftRows.swift`; the lineup of icons
  is gone). That change has passed only the Linux check and unit tests until a run
  finishes. Next, Train's sections moved into views of their own (`TrainSections.swift`) that Home draws under its
  card (`HomeSections.swift` has the order and the rules). This too has passed only the Linux check and unit
  tests.
- 2026-12-29, the Train tab is removed: three tabs (Home, Progress, Health), a bar 234 wide, and Home is the one screen
  for today. What selected Train selects Home, and `bruut://plan` opens the workout's page there. Home's header line opens
  the program. The sections' controls have Train's identifiers back (`quickLog`, `routine-0`, `exerciseLibrary`), and the
  program's name in the header is `changeProgram`. `TrainTab.swift` and `TrnTab.swift` are gone; the week strip is in
  `TrnDayStrip.swift`, the week a program's page reads in `TrainBoardState.swift`, and the feature folder keeps its name.
  A `-screen` name the app doesn't stage now stops the walk (and a Debug build), and `Build32ThreeTabsTests` compares the
  walks' names with the app's. The walk is 139 screens (141 before). This has passed only the Linux check and unit tests
  until a run finishes; the UI tests were edited by reading.
- 2026-12-30, five fixes from a design audit (after End workout Home keeps Start; Undo after a delete shows in Profile and
  on Done; the training widgets carry a week of days past midnight; the record's line is back under its row in the
  logger; Year in Iron's bars and wordmark read on black). These have passed only the Linux check and unit tests until a
  run finishes; the UI tests were edited by reading.
- 2026-12-30, the reworked Home's card, part 1 (Home alone is grey, with its own tokens and `ShellGround` for the foot of
  the screen; the title is red only over the Start or Resume that opens it; every row says last time's best set, with
  "+5" or "+1 rep"; the coach's line gives the reason and an engine caution wins; a rest day of the week shows what is
  next). The swipe is unchanged: the cards that follow the finger are part 2. This has passed only the Linux check and
  unit tests until a run finishes.
- 2026-12-30, the reworked Home's card, part 2: the week's seven cards side by side in a pager that follows the finger
  (`HomePager.swift`; `NavFold.places` blends the page under it), and the last design changes ("same" for a lift that
  held, the first workout's words, a missed day's white dashes, no coach's line under a long name). `HomePagerUITests` is
  new and in both lists. This has passed only the Linux check and unit tests until a run finishes. How it moves can't be
  judged without a simulator and a phone.
- 2026-12-30, fixes from the audit of Progress and Health (one weekly goal and one estimated max across Home, Progress and a
  lift's page; first weeks counted from the first workout; bands by level; Undo after deleting a supplement, a weigh-in or
  a measurement; a water goal met on the numbers shown; step averages without today; no layout redrawn). These have passed
  only the Linux check and unit tests until a run finishes; no UI test needed a change, by reading.
- 2026-12-29, the first run on `review/bruut-32` (bc4cfa7, build 31's source unchanged): compact Debug, the iPhone 16
  Pro screenshot walk, performance and manual Release passed. Standard Debug built and passed 1,675 of 1,678 tests.
  Two of the three failures are build 31's own: `WorkoutEditUITests.testEditASetThenDeleteAndUndo` (the edit page's
  number is centred now, so a tap on the box's middle put the caret before it; the test taps past its end) and
  `NavClearanceTests.testNothingIsCutByTheNavAtRest` (Health's shorter cards left Measurements' first line cut by the
  nav; Health's last three parts now rest by `NavFoldStack`, `HealthFold` in HealthTab.swift). The third,
  `DoneFlowTests.testFinishingAWorkoutShowsDone`, timed out taking a screenshot and has not been explained. Archive,
  manual Debug and standard Release were cancelled for lack of a runner, so build 31's source has no result for them.
- Build 30 is in progress on `claude/nice-allen-m6ecnh` and `review/bruut-30`. Its third push (bf93b59, run of
  2026-12-23) compiled in Xcode and passed standard Debug, manual Release and the iPhone 16 Pro screenshot walk; the
  second push (486e9f0) passed all four simulator suites, the Release archive and the iPhone SE walk. Jobs are often
  cancelled for lack of runners and need `rerun-failed-jobs`. The fixes from the 16 Pro walk's review (tree of db67b6b,
  744 files, which the pins in `.github/` match) have passed only the Linux check until their run finishes.
- Latest uploaded to TestFlight: 0.2.0 (28), from 97f9c6e, on 2026-12-18. Apple had processed it (`VALID`,
  `READY_FOR_BETA_TESTING`), but at the 12:06 UTC check that day (run 50291755425) it was not in the internal tester
  group, and at 16:20 it was still not `IN_BETA_TESTING`. The upload does not add a build to the group; that appears to
  be done by hand in App Store Connect.
- Build 29 (60b1b50) passed both review workflows; its simulator run was on 4d1e9c8, which has the same `ios/` tree.
  The signed upload from 809ee5d (run 50336085715) failed at the archive step on 2026-12-18, so 29 is not on TestFlight.
- Likely cause of that failure: the account is at Apple's limit for Development certificates. Each signed run uses
  automatic signing on a fresh runner and creates a new one. The workflow up to build 16 (still on `main`) revoked the
  previous run's certificate first, and its logs show one to revoke each time; that step was dropped at build 17. Ten
  signed archives have succeeded since the last revocation. The failure's log scan matched "maximum number", "revoke"
  and "No profiles". This is unconfirmed until someone looks at the certificate list.
- Remedy until build 32: the owner revokes the Development certificates named "Created via API" in Apple Developer,
  then starts the upload again. Builds already on TestFlight are not affected.
- 2026-12-30, build 32: `review/bruut-32` ends at aeb70f9, which passed all eight jobs of both workflows (1,875 of
  1,875 tests). `review/bruut-testflight-32` is that commit plus the pin commit (f294c09) and a second commit (5dffc9d)
  that puts the old revoke step back, unchanged from `main`, before the signed archive: it revokes only DEVELOPMENT and
  IOS_DEVELOPMENT certificates named "Created via API". Copy the upload and status workflows from that branch for the
  next build, so the step stays.
- The first signed run for 32 (52806648699, from f294c09) failed at the archive step with the same three log matches
  as build 29. The owner then revoked the "Created via API" certificates by hand, and the next signed run
  (52817297108, from 5dffc9d) archived, signed and uploaded 0.2.0 (32) at 19:06 UTC. That supports the certificate
  limit as the cause. Four other dispatches that day were dropped by GitHub with no runner before any step ran.
- At 19:20 UTC that day the status workflow still listed no build 32 at Apple (28 was `VALID`,
  `READY_FOR_BETA_TESTING`). Nobody had seen build 32 on a device.
- Later that day the owner said build 32 was installed and running on his phone, the first time a build of this line
  was seen on a device. Build 33 answers what he saw there.
- Build 33 starts from aeb70f9 on `review/bruut-33`. It makes Home's two greys the page and the container on every
  page of the iPhone app (the tokens `page` and `surface` in `BruutTokens.swift`; shared pictures, widgets and the
  Watch keep their near-black), and Home's pager shows one day's card at rest with nothing of its neighbours, each card
  at its own height through a swipe (`HomePager.swift`). Both were written without a device or simulator at hand.
- The audit reports of 2026-12-22 are in `docs/audits/`.
