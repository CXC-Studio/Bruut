# Bruut for iPhone

Bruut is a native SwiftUI workout app targeting iOS 26 and watchOS 26. The project and several targets retain their GymMaxx names. Generate the Xcode project from `project.yml` with XcodeGen. The app, widget extension and Watch use Swift 6. The hosted Swift Testing target and XCTest UI bundle use Swift 5 language mode.

## Build 17 candidate

The ordinary app opens local training. First run covers optional name, goal, experience, schedule, equipment and a preview. Quick log remains a separate journal. Existing connected users retain their setting. Optional Coach and Health access is in Settings and on the Health tab. Connecting an individual Health data type is a separate action. The restricted build remains journal only. Preserve both build modes in QA.

The four tabs use native views. See the accompanying Build 17 review for mockup references and visual work still needing iPhone evidence. Keep the privacy URL and contact address on the public-release checklist.

## Open on a Mac

Use Xcode 26 or later with the relevant platform SDKs, XcodeGen and Python 3.9 or later. Work in a clean disposable checkout. From its root, run the following commands.

```bash
cd ios
xcodegen generate
open GymMaxx.xcodeproj
```

`GymMaxx` includes `GymMaxxWidgets` and hosts both test targets through its scheme. `BruutWatch` is a separate scheme. The watch app offers a stopwatch in ordinary use. The sample logger requires a standard Debug build and an explicit sample argument. This project does not embed the Watch product in the phone archive. Review paired delivery separately.

## Check a candidate privately

Start from the clean repository root. Use a fresh disposable iPhone Simulator with an iOS 26 or later runtime and English US settings. Tests write synthetic data and change mode on that simulator. Keep the result directory private. Allow space for several derived data directories, test bundles, logs and unsigned archives.

```bash
xcrun simctl list devices available
BRUUT_SIMULATOR_ID="<actual disposable simulator UUID>" bash ios/Scripts/check-readiness.sh
```

The script copies its inputs, checks hashes before and after, generates a fresh project, checks source membership and build settings, compiles both test targets, enumerates selected tests, executes them and checks the result bundles. It builds Watch for a generic simulator, builds unsigned Debug products for generic devices and makes separate unsigned Release archives for phone plus widget and Watch. Each step runs with and without `BRUUT_LOG_ONLY`. That flag must be consistent across all five targets. A failure stops the script. Preserve the first diagnostic, raw discovery and result files. Inspect unknown Xcode schemas before interpreting a failed evidence check as an app failure.

| Configuration | Selected simulator tests |
| --- | --- |
| Standard Debug | Hosted units, local setup, journal relaunch, Profile, navigation, Stop, Done, machine setup and three calculator checks |
| Log-only Debug | ManualTrainingTests, ReleaseEvidenceTests, AccessPrivacyV8Tests and manual relaunch |
| Both Release variants | Nine source lint checks and manual relaunch using visible controls |

The gate counts each selected method and verifies qualified identifiers, parameter cases and bundle membership. Hosted tests that use `@testable` require Debug. DesignLintTests reads source files directly. The screenshot walk and three speed measurements remain outside this gate. Simulator runs and unsigned builds leave signing, entitlements on hardware, real Health and StoreKit access, background execution, lock screen behavior, physical layout and latency unverified.

## Hosted workflow

`.github/workflows/ios.yml` filters pushes and pull requests and supports manual dispatch where available. An ordinary full run uses the `xcode-27` runner label and chooses Xcode 27. It targets the standard build only, runs hosted Debug tests and the Done UI flow, builds Watch for a simulator and attempts an unsigned phone Release archive. Check individual logs for empty test runs or an unavailable small simulator. A first-line `[speed only]` suffix selects a different measurement job path. No hosted result covers later edits automatically. The separate screenshot workflow can write commits.

## Source map

- `GymMaxx/App` contains mode routing, workout state, alerts and widget synchronization.
- `GymMaxx/Features` contains onboarding, workout previews, logging, Done, Health and Profile. Adult energy and protein calculators live under Profile.
- `GymMaxx/Model` contains history, programming, unit-independent calculations and the independent manual journal.
- `GymMaxx/Shared` compiles into both app and widget. It includes snapshots, activity state, unit conversion and intents.
- `GymMaxxWidgets` draws home and lock screen widgets and Live Activities.
- `BruutWatch` contains the Watch UI.
