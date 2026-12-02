# Bruut: project brief for an AI collaborator

State as of 2 December 2026. This brief gives you the context to work on Bruut without the history behind it. Read it fully before proposing changes. Where it says something is unverified, treat it that way.

## 1. What Bruut is

Bruut is a native iPhone gym app. Its job is to make logging a strength workout fast, and to adjust the plan to how recovered the lifter is. It has four tabs (Home, Train, Eat, Health) plus a Profile reached from the avatar.

The owner is a solo founder who is not a Swift developer and works on **Windows with no Mac**. AI agents write the code. The owner reviews through Simulator screenshots and TestFlight builds on an iPhone.

The app was previously called GymMaxx. The Xcode project, targets and source folder still carry that name (`GymMaxx.xcodeproj`, `ios/GymMaxx/`). That is cosmetic; the product name and bundle ID are Bruut.

## 2. What the owner cares about

These are the owner's stated priorities. Weigh every design and engineering choice against them.

1. **Workout logging is the most important part.** It must be fast and easy, with an animation for each exercise.
2. **No dead space at the top of screens.** Use that space.
3. **No glow effects.** Flat surfaces only.
4. **It should look as good as or better than the top gym apps** (Hevy, Strong, Fitbod, MacroFactor, Apple Fitness) and be very easy to use.

## 3. Technology and hard constraints

| Item | Value |
|---|---|
| UI | SwiftUI, iOS 26 (Liquid Glass), dark mode only |
| Language | Swift 6, strict concurrency, main-actor isolation by default |
| Project | XcodeGen (`ios/project.yml` generates the Xcode project) |
| Targets | `GymMaxx` (app), `GymMaxxWidgets` (widgets and rest-timer Live Activity), `BruutWatch` (Watch app, not embedded in the iPhone app), `GymMaxxUITests` |
| Bundle IDs | `com.skyhuddle.bruut`, `com.skyhuddle.bruut.widgets`, `com.skyhuddle.bruut.watchkitapp` |
| App Group | `group.com.skyhuddle.bruut` |
| Capabilities | HealthKit, App Groups, Time Sensitive Notifications, Live Activities, AlarmKit |
| Version | 0.2.0 |
| Size | About 22,000 lines of Swift in `ios/GymMaxx` |
| Networking | None. All data stays on the device. No accounts, no backend. |
| Dependencies | No third-party packages |

**Nothing can be compiled or run locally.** There is no Mac. Every build happens on GitHub Actions Mac runners, and a full round trip takes from 15 minutes to over an hour. This shapes how to work:

- Write simple, conventional SwiftUI. Re-read every edited file for compile errors before pushing.
- When you change a signature, search for every call site.
- Do not propose React Native, Expo or a rewrite. The app relies on native iOS features.
- The iOS Simulator does not exist on Windows. Expo Go cannot open this app.

## 4. Repositories and builds

| Repository | Visibility | Use |
|---|---|---|
| `SkyHuddle/body-intelligence` | Public | Day-to-day work. Mac builds are free here. |
| `CXC-Studio/Bruut` | Private | TestFlight uploads. Holds the App Store Connect secrets. Mac minutes are billed at ten times the normal rate. |

Both hold the same code. `main` has an old web prototype in `src/` (a design reference only) and the TestFlight workflow. The iOS app lives on branches:

- `claude/project-thread-2idays`: the native redesign (draft PR #2 on body-intelligence).
- `claude/inspiring-turing-2uwef9`: the latest work, built on top of the redesign. **This is the branch to continue from.**

Two workflows:

- **`.github/workflows/ios.yml`** runs on every push that touches `ios/`. It builds for the Simulator, runs a UI test that walks the whole app and captures about 120 screenshots, and commits them to `ios/Previews/`. A commit message containing `[skip ci]` skips it. `[speed only]` skips the screenshot walk.
- **`.github/workflows/testflight.yml`** (on `main` of `CXC-Studio/Bruut`) is started by hand. It checks the API key with Apple, revokes development certificates left by earlier runs (only ones named "Created via API"), builds, signs and uploads. A run takes about 12 minutes.

**TestFlight status:** the first upload succeeded on 2 December 2026 (version 0.2.0, build 6, from `claude/inspiring-turing-2uwef9`). The app record, API key, App IDs and App Group are all set up.

## 5. Tour of the app

### Onboarding and paywall

Thirteen screens: a short story, welcome, seven questions (name, goal, experience, days, equipment, lifts, Apple Health), the user's own sleep data, a plan reveal, a soft paywall with a 7-day trial, and a first workout. The paywall can be closed, and Pro locks nothing yet.

![Welcome](01d-ob-welcome.jpg) ![Plan reveal](01n-ob-reveal.jpg) ![Paywall](01o-paywall-yearly.jpg) ![First workout](01r-ob-first-workout.jpg)

*Welcome, plan reveal, paywall, first workout. The reveal and paywall captures are from an earlier build.*

### Home

Today's workout as a hero card with a Start button, a readiness chip, streak, a muscle map, a weekly recap and today's numbers (calories, protein, steps, water). On a low-readiness day the hero changes to a rest-day version.

![Home](26a-home-trained.jpg) ![Rest day](26-home-streak-rest-day.jpg) ![Muscle map](32-muscles-sets.jpg) ![Comeback](28-comeback.jpg)

*Home, rest-day state, muscle map, comeback after time off.*

### Train

The current program day, a program picker (eight programs, including "Training Max Waves"), the exercise library (107 lifts, 78 with line-art animations), and a workout preview. The hero's Start opens the logger in one tap. "Plan" opens the day page.

![Train](03-train.jpg) ![Program picker](03b-program-picker.jpg) ![Program day](03e-program-day.jpg) ![Workout preview](04-preview.jpg)

*Train tab, program picker, program day, workout preview.*

### Logger (the most important screen)

Redesigned on 1 December 2026. Top to bottom: a compact top bar; a strip of lift thumbnails with progress underlines; the lift header with a looping exercise animation; warm-up chips; set rows showing last time, weight, reps and a check; a rest strip; and one large "Log set" button. The number pad appears only when a weight or reps cell is tapped.

Features worth knowing:

- **Match / Beat / Adapt:** three suggested targets for the next set. Adapt adjusts to readiness and the effort rating of the last set.
- **Rest strip:** counts down in place with −15, +15, Skip and Undo, backed by a Live Activity and an optional alarm.
- **Load strips:** a drawn plate loader for barbells, plus dumbbell-pair, cable-pin and kettlebell versions.
- **Supersets, single-arm sets, bodyweight and assisted lifts** are all supported.
- **Record moment:** a full-screen celebration on a personal best.

![Logger](08-logger.jpg) ![Rest running](09-logger-rest.jpg) ![Whole workout](09b-live-workout.jpg) ![Done](22-done.jpg)

*Logger at rest, after logging a record set with the rest timer running, the whole-workout view, the Done screen.*

### Eat

A calorie ring showing what is left, macro bars, and food logging by search, barcode or photo, with a serving sheet.

![Eat](12-eat.jpg) ![Add food](13-add-food-plate.jpg) ![Serving](14-serving.jpg)

*Eat tab, adding food, serving sheet. The last two are from an earlier build.*

### Health

Four panes. **Today** gives a readiness verdict (Ready, Hold or Back off) from HRV, resting heart rate, sleep and breathing rate against the user's own normal, and changes the day's plan to match. **Body** tracks weight trend. **Stack** lists supplements with an evidence grade. **Labs** triages blood results. Steps has its own set of screens.

![Health today](35-health-hold.jpg) ![Readings](15b-health-readings.jpg) ![Stack](17-health-stack.jpg) ![Labs](18-health-labs.jpg)

*Readiness on a Hold day, readings against normal, supplement stack, labs. The last two are from an earlier build.*

### Profile

Identity, estimated maxes, a training calendar, a monthly recap, badges, "Your numbers" calculators (maintenance calories, targets, FFMI, one-rep max, strength score) and Settings.

![Profile](20c-profile-trained.jpg) ![Monthly recap](20a-monthly-recap.jpg) ![Settings](21b-settings.jpg) ![Your numbers](37-your-numbers.jpg)

*Profile, monthly recap, Settings, Your numbers.*

## 6. Design system

Defined in `ios/GymMaxx/DesignSystem/Sprint.swift`.

- **Colours:** black background; surfaces `#141414`, `#1E1E1E`, `#2A2A2A`; coral (roughly `#FF6B4A`) as the single action colour; gold for records; green and amber for health states.
- **Type:** heavy condensed uppercase display type for titles and big numbers, with monospaced digits; system text styles for everything else.
- **Spacing:** 4, 8, 12, 16, 20, 24, 32. **Radii:** 20 (panel), 14 (control), 10 (small).
- **Glass:** only on the navigation layer (tab bar, floating controls), never on content.
- **Motion:** three springs (calm, brisk, celebrate). Reduce Motion is respected throughout.
- **Voice:** plain, honest, kind copy. For example: "One odd night is just a night."

The code often bypasses these tokens with hard-coded values. Consolidating is planned work (section 9).

## 7. What is real and what is sample data

**Real, as of the latest branch:**

- An in-progress workout is saved to disk as you go and restored after the app is killed.
- Finished sets are stored per lift. "Last", suggestions and record thresholds use that history once it exists.
- Records fire once per genuine improvement.
- HealthKit reading and writing, the rest timer, Live Activity and notifications.

**Still sample or mocked:**

- Food barcode lookup knows three barcodes. A meal photo always returns the same chicken, rice and broccoli plate.
- "Train Together" friends are fake.
- The profile calendar, monthly recap, badges ("7 of 12") and several Home numbers (steps, the "84" readiness fallback) are hard-coded.
- "Push Day" appears as the workout name even on other days.
- Program training maxes and the lift sheet's trend figures.
- Subscriptions: the products do not exist in App Store Connect yet, so purchases fail.
- The app icon is a placeholder. The Watch app is not shipped.

Sample data lives in `Mock` (`ios/GymMaxx/Model/SprintData.swift`).

## 8. Recent work (1 to 2 December 2026)

All of this is on `claude/inspiring-turing-2uwef9`. It compiles and is in the TestFlight build, but **none of it has been tested by a person yet, and there are no unit tests.**

- Workout persistence, set history and record logic (`WorkoutSnapshot.swift`, `LiftHistory.swift`, `WorkoutSession.swift`).
- The logger redesign described in section 5.
- Train: Start opens the logger; one collapsible banner above the hero.
- Onboarding: removed a fake "Sign in with Apple" step. Settings: "Erase all data".
- The screenshot test now checks each screen and fails on a miss, where before it silently captured the wrong screen.

## 9. Design audit and plan

Three audits scored the app against the best apps in each category:

| Area | Score out of 10 |
|---|---|
| Health | 7 |
| Train and Logger | 6.5 (before the redesign) |
| Home | 6.5 |
| Onboarding and paywall | 6.5 |
| Eat | 6 |
| Profile | 5 |
| Design system | 5 |

The agreed order of work:

1. **Logger redesign.** Done, awaiting the owner's review on a phone.
2. **Real data everywhere.** One shared source for today's calories, steps and readiness; the tabs currently disagree (838 against 1,320 calories left, for example). Profile and recap should show only real logs or a proper empty state.
3. **System clean-up.** Coral only for the primary action, green for done, a separate colour for warnings; 44pt tap targets; readable grey text (`#7A7A7A` fails contrast); one card style; titles on the back-button row.
4. **Eat made usable.** The serving pad has no 0 or decimal point; logged foods cannot be edited or deleted; the ring pushes logging off the first screen.
5. **Onboarding from 13 screens to about 10**, with one honest progress bar and a plan reveal that matches the chosen goal.
6. **Restructure Health Today, Home and Profile**, and fix the muscle map and steps screens.

**Do not change** (the audits rated these as better than competitors): the rest strip, the load strips, warm-up chips, Match/Beat/Adapt, set-completion feedback, the superset flow, the rest-day hero, the scrubbing trend chart, "Against your normal", labs triage, supplement evidence chips, the copy voice, and the display type.

## 10. Open questions and known problems

- **Glow progress bar:** removed from the logger, still on the Done and Health screens. The owner has not decided whether to remove it everywhere.
- **Screenshot walk:** the last run took over an hour and still failed on some screens. Which screens, and why it is slow, are not yet diagnosed.
- **Workout title tap:** pressing the workout title in the logger has sometimes closed the logger. Cause unknown.
- **Possible double alarm** when a workout is restored mid-rest with the alarm-style timer on.
- **Weights are whole numbers**, so kilograms and micro-plates are not supported. The kg setting is disabled.
- **Visible in the latest screenshots:** the Done screen can show "0 of 7 exercises" next to "1 record"; Home says "Push Day" while Train says "Bench".

## 11. How to work on this project

- Start from `claude/inspiring-turing-2uwef9`.
- Keep the accessibility identifiers the UI test uses (for example `check-0`, `weight-0`, `logSet`, `trainStart`, `previewStart`). If a flow changes, update `ios/GymMaxxUITests/ScreenshotTests.swift` in the same change.
- Under the `-uiTesting` launch argument the app uses demo data and saves nothing. Keep that path working.
- Use the design tokens. No glows, shadows or blur. No new hard-coded colours.
- Do not add networking, analytics or third-party packages without asking the owner.
- Never put the App Store Connect key, Issuer ID or `.p8` contents in code, logs or chat.
- Tell the owner plainly what is verified and what is not. Most changes cannot be confirmed until a build runs.
