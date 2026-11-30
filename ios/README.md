# GymMaxx for iPhone (SwiftUI + Liquid Glass)

Native rebuild of the web prototype in `src/`. Requires iOS 26 / Xcode 26.

## Build on a Mac
```bash
brew install xcodegen
cd ios && xcodegen generate && open GymMaxx.xcodeproj
```

## CI
`.github/workflows/ios.yml` builds on a GitHub-hosted macOS 26 runner, runs
`GymMaxxUITests/ScreenshotTests`, and uploads the Simulator screenshots as the
`screenshots` artifact.

## Layout
- `DesignSystem/` palette, type, motion, ambient background, content surfaces
- `Components/` score ring, sparkline
- `Features/` screens (Home is rebuilt; others are placeholders)
- `Model/MockData.swift` demo data ported from `src/lib/mock.ts`

Glass rules: Liquid Glass only on the navigation layer (tab bar, toolbar,
floating controls, primary buttons). Cards use the frosted `surface()`.
