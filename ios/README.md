# BRUUT for iPhone

A lifting log in SwiftUI for iOS 26, with a widget extension and a Watch app (watchOS 26). The project, the scheme and
several folders keep the old name GymMaxx. `CLAUDE.md` at the root of the repository covers names, branches, CI, the pins
and TestFlight; `design/SPEC.md` says what each screen looks like. Any change under `ios/`, this file included, needs the
pins regenerated (`CLAUDE.md`, "Pins").

## Open on a Mac

Needs Xcode 26 or later, XcodeGen and Python 3.9 or later.

```bash
cd ios
xcodegen generate
open GymMaxx.xcodeproj
```

`project.yml` is the project. `GymMaxx.xcodeproj` and `Support/` are generated from it and git-ignored, so change
`project.yml`, never them.

- The `GymMaxx` scheme builds the app with its widgets and runs both test targets.
- `BruutWatch` is a separate scheme. The Watch app is not embedded in the phone archive. In ordinary use it is a
  stopwatch; its sample logger needs a standard Debug build started with `-sampleWatch`.
- The app, the widgets and the Watch app are in Swift 6 mode. The two test targets are in Swift 5 mode.
- Adding `BRUUT_LOG_ONLY` to the compile conditions makes the journal-only version of the app. It has to compile and
  pass its tests too.

## Without a Mac

`tools/linux-typecheck/` compiles the app against hand-written stand-ins for Apple's frameworks and runs most of the unit
tests. It finds mistakes between the app's own files. It does not prove that Xcode will accept the code, and it shows
nothing on a screen. Its README says what it can and cannot tell you.

## Check everything on one simulator

`Scripts/check-readiness.sh` needs a Mac and a simulator that can be thrown away: iPhone, iOS 26 or later, English (US).
The tests write sample data to it.

```bash
xcrun simctl list devices available
BRUUT_SIMULATOR_ID="<that simulator's UUID>" bash ios/Scripts/check-readiness.sh
```

It works on a private copy of the source, stops at the first failure and prints where the results are. For the standard
and the journal-only version, in Debug and in Release, it builds the app, lists the tests, runs them and checks with
`Scripts/verify-results.py` that each expected test ran once and passed. It also builds the Watch app and makes unsigned
archives.

| Version | Tests |
|---|---|
| Standard, Debug | All unit tests and the UI tests, except the screenshot walk and the speed measurements |
| Journal-only, Debug | `ManualTrainingTests`, `ReleaseEvidenceTests`, `AccessPrivacyV8Tests`, and the UI tests in `TrainingAccessTests` |
| Both, Release | `DesignLintTests` and `TrainingAccessTests` |

UI test classes are listed by name in the script, so a new class has to be added to it and to `.github/v13c/run.sh`.

It does not cover signing, real Apple Health data, purchases, background work, the Lock Screen or how fast the app feels on
a phone.

## CI

`.github/workflows/v13c-apple.yml` runs the same four suites on a simulator. `.github/workflows/v17-device.yml` takes the
screenshots, runs the speed tests and makes an unsigned device archive. Both start on a push to the `review/bruut-N`
branch they name, and refuse a source tree that does not match the pins.

## Source map

| Folder | What is in it |
|---|---|
| `GymMaxx/App` | The app's start and tabs, the workout under way (`WorkoutSession.swift`), rest alerts, App Intents, writing the widgets' data |
| `GymMaxx/DesignSystem` | Colours, type, motion, buttons, the navigation bar and the drawn art |
| `GymMaxx/Components` | Pieces shared by several screens, such as the number pad |
| `GymMaxx/Features` | The screens: Onboarding, Home, Train, Progress, Health, Water, Calculators, Profile. `WidgetGallery` only serves the screenshots |
| `GymMaxx/Model` | History, programs, progression, body and water data, and the journal (`ManualEntry.swift`) |
| `GymMaxx/Services` | Apple Health, purchases, haptics and other system services |
| `GymMaxx/Shared` | Compiled into the app and the widgets: snapshots, units, faces, intents |
| `GymMaxxWidgets` | Home Screen and Lock Screen widgets, controls, the Live Activity |
| `BruutWatch` | The Watch app |
| `GymMaxxTests`, `GymMaxxUITests` | Unit tests (Swift Testing) and UI tests (XCTest) |
| `Scripts` | Checks, and the generators for the drawn art |

Two of the generators would destroy art the app ships. Read the warning at the top of `Scripts/app-icon/README.md` and
`Scripts/equipment/README.md` before running anything in those folders.
