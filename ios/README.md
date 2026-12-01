# Bruut for iPhone (SwiftUI, Sprint design, Liquid Glass)

Native app (Bruut, formerly GymMaxx) in the Sprint design. Xcode targets and bundle IDs still use the old GymMaxx names from the round 3 mockups. Requires iOS 26 and Xcode 26.

## Build on a Mac
```bash
brew install xcodegen
cd ios && xcodegen generate && open GymMaxx.xcodeproj
```

## CI
`.github/workflows/ios.yml` builds on a GitHub-hosted macOS 26 runner, runs
`GymMaxxUITests/ScreenshotTests` (which walks every screen with `-uiTesting`,
so animations and live clocks are still), and uploads the Simulator
screenshots. On a push it also commits them to `ios/Previews`.

## Layout
- `DesignSystem/Sprint.swift` colours, spacing, radii, springs, type, panel, rows, buttons, bars, header
- `Components/Shared.swift` week strip, number pad, water row, tags, test-safe clocks
- `Model/SprintData.swift` demo data
- `App/` app entry with the four-tab glass bar and workout accessory, the workout session, rest alerts
- `Features/` Home, Train (preview, lift details, logger, done), Eat (add food, serving), Health (today, body, stack, labs), Profile, Onboarding
- `Shared/RestActivityAttributes.swift` compiled into both the app and the widget extension
- `../GymMaxxWidgets/` the Live Activity: rest countdown on the lock screen and in the Dynamic Island

## Rest alerts
- App open: a short beep (playback audio mixed with other audio, so it sounds on silent and ducks music) and a haptic.
- App in the background or phone locked: an AlarmKit alarm, which sounds through silent mode and Focus. If alarms aren't allowed, a time-sensitive notification.
- Lock screen and Dynamic Island: the Live Activity counts down rest and shows the next set; between sets it shows workout time.

Glass rules: Liquid Glass only on the navigation layer (tab bar, workout
accessory, food tray, sheets). Content sits on solid black.
