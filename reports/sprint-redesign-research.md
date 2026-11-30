# Sprint redesign research

Research behind the round 3 Sprint mockups (Nov 30, 2026): how the top fitness, nutrition and health apps lay out each screen, what Apple's iOS 26 Liquid Glass guidance asks for, and what we took, did better and still lack. It builds on `Gym app logging and design research.md`, which covered the workout logger.

Sources are help centres, official blogs, Apple documentation, app store listings and reviews. App screens were described from those sources, not copied. Some details (exact spacing, current app versions) could not be confirmed and are marked as such.

## 1. Bottom navigation and Liquid Glass

### What Apple asks for
- Liquid Glass is for the navigation layer only: tab bars, toolbars, floating controls and sheets. Content stays opaque. Never stack glass on glass. Use the regular variant by default and tint only the primary action. ([Adopting Liquid Glass](https://developer.apple.com/documentation/technologyoverviews/adopting-liquid-glass), [Materials](https://developer.apple.com/design/human-interface-guidelines/materials), [WWDC25 219](https://developer.apple.com/videos/play/wwdc2025/219/))
- Tab bars hold places, not actions. iOS 26 tab bars float, can shrink to the current tab on scroll (`.tabBarMinimizeBehavior(.onScrollDown)`), and can carry a bottom accessory for an ongoing activity (`.tabViewBottomAccessory`), the way Music shows what's playing. ([Tab bars](https://developer.apple.com/design/human-interface-guidelines/tab-bars), [WWDC25 356](https://developer.apple.com/videos/play/wwdc2025/356/), [Donny Wals](https://www.donnywals.com/exploring-tab-bars-on-ios-26-with-liquid-glass/), [Create with Swift](https://www.createwithswift.com/enhancing-the-tab-bar-with-a-bottom-accessory/))
- There is no API for a floating action button beside the tab bar. The only special slot is the search role. Apps that want a primary action there rebuild the bar by hand. ([Michael Tsai](https://mjtsai.com/blog/2026/01/09/search-vs-primary-action-in-the-ios-26-tab-bar/))
- Third-party apps that adopted the system bar early (Metric, Streak) got the glass, minimize and accessory with little code. ([Metric 6.1](https://metric.coach/updates/version-6-1-ios-26-liquid-glass), [Streak](https://www.ithinkdiff.com/entler-streak-ios-26-update-liquid-glass/), [MacStories iOS 26 review](https://www.macstories.net/stories/ios-and-ipados-26-the-macstories-review/3))

### How others do it
- Hevy: solid bar, three tabs (Home, Workout, Profile). Start lives inside Workout.
- Strong: solid bar, five tabs with Start as the middle tab.
- Apple Music on iOS 26: glass bar that shrinks on scroll, now-playing accessory above it.

### Decision
Option A, the native four-tab glass bar (Home, Train, Eat, Health) with the live workout as a bottom accessory. Profile opens from the avatar. Option B (glass bar plus a separate Start button) and option C (classic bar with a raised centre Start) are on the mockup page for comparison. B needs a hand-built bar with no API behind it; C breaks "tabs are places" and loses the glass.

## 2. Home and Train

- Ladder opens on today's session with one play button, ahead of everything else. ([Garage Gym Reviews](https://www.garagegymreviews.com/ladder-app-review), [App Store](https://apps.apple.com/us/app/ladder-strength-training-plans/id1502936453))
- Hevy: weekly streak that counts rest days since the last workout, workout calendar, live record banner during a workout, auto-made share cards. Its default Home is a social feed. ([Consistency](https://www.hevyapp.com/features/gym-consistency/), [Weekly streak](https://help.hevyapp.com/hc/en-us/articles/34467766576279-How-to-Get-Your-Weekly-Streak-Back-in-the-Hevy-App), [Live PR](https://www.hevyapp.com/features/live-pr/), [Shareable](https://www.hevyapp.com/features/shareable/), [Progress](https://www.hevyapp.com/features/gym-progress/))
- Duolingo: streak freezes protect a streak, milestones come in tiers, the milestone animation is the celebration. ([Streak habit](https://blog.duolingo.com/how-duolingo-streak-builds-habit), [Milestone design](https://blog.duolingo.com/streak-milestone-design-animation), [Badges](https://blog.duolingo.com/achievement-badges))
- Apple Fitness awards: in-progress awards first, then earned. ([9to5Mac](https://9to5mac.com/2023/11/29/iphone-fitness-app-whats-new-ios-17))
- Pitfalls reviewers name: a paywall right after the workout summary, confetti for routine things, settings buried several screens deep. ([Fitbod review](https://www.garagegymreviews.com/fitbod-review), [Hevy reviews](https://justuseapp.com/en/app/1458862350/hevy-gym-trainingstagebuch/reviews))

Applied: today's workout and Start first on Home; weekly strip where planned rest days keep the streak; one readiness number with a sentence; records as plain rows; Done screen leads with named records, then the streak fill; no paywall; gold only for records.

## 3. Logger and lift details

From the earlier report, confirmed again this round:
- Hevy and Strong open lift details from the exercise name, with tabs (Hevy: Summary, History, How to; Strong: About, History, Charts, Records). ([Strong exercise detail](https://help.strongapp.io/article/237-about-exercise-detail), [Strong records](https://help.strongapp.io/article/216-exercise-records-screen), [Hevy exercise performance](https://www.hevyapp.com/features/exercise-performance/))
- Rest starts when you tick a set, with −15, +15 and Skip, and a rest time per lift. ([Hevy rest timer](https://www.hevyapp.com/features/workout-rest-timer/), [Strong rest timer](https://help.strongapp.io/article/231-rest-timer), [Boostcamp](https://www.boostcamp.app/features/rest-timer))
- Tap last time's values to fill today's row. ([Boostcamp](https://red.bismuth.it/r/Boostcamp/comments/1faia4n/new_feature_tap_intensity_column_to_see_previous))
- Lock screen timers: Hevy's Live Activity. ([Hevy Live Activity](https://help.hevyapp.com/hc/en-us/articles/35649846517399-How-to-Use-Hevy-s-Live-Activity-on-iOS-and-Android))

Applied: own number pad, rest in a strip above the pad, details sheet over the logger with the rest chip, Last tap-to-fill, record turns the row gold with "Record" in the Last column. Not yet designed: Live Activity, supersets, warm-ups.

## 4. Eat

- MacroFactor: week strip and one target number on the dashboard; search shows history first with calories on each row; a + on a row adds the usual serving to a "plate" so several foods log at once; a custom serving keypad that remembers the last amount; consumed or remaining toggle. ([Fastest food logger](https://macrofactor.com/fastest-food-logger-2025/), [New food logger](https://macrofactor.com/new-food-logger/), [Timeline logger](https://macrofactor.com/timeline-based-food-logger/), [Dashboard widgets](https://help.macrofactorapp.com/en/articles/225-understanding-the-widgets-at-the-top-of-the-dashboard), [How to log](https://help.macrofactorapp.com/en/articles/215-how-to-log-food-in-macrofactor))
- Carbon shows what you'll have left after the food you're adding. ([Carbon help](https://help.joincarbon.com/en/articles/16242223-see-your-remaining-macros-while-adding-food))
- MyFitnessPal: a bulky card per meal, ads, barcode scan moved behind the paywall; recent updates drew complaints. ([Droid Life](https://www.droid-life.com/2022/08/24/myfitnesspal-puts-barcode-scanner-behind-premium-paywall/), [PiunikaWeb](https://piunikaweb.com/2026/04/24/myfitnesspal-new-update-complaints/), [Serving size](https://www.techjunkie.com/myfitnesspal-change-serving-size))
- Cronometer: a menu before search adds a step; strongest on micronutrients. ([Log food fast](https://cronometer.com/blog/log-food-fast), [Review](https://www.active.com/nutrition/articles/cronometer-review))
- Lose It: reviewers dislike capped nutrient views. ([Trustpilot](https://www.trustpilot.com/review/www.loseit.com))

Applied: week dots, one "left" number with the math under it, Left or Eaten toggle, flat meal lists with + per meal, history-first search with calories, one-tap + into a glass tray, serving pad that starts at last time's amount and shows what's left after (amber when over). Not yet: barcode and photo logging, micronutrients.

## 5. Health

- Whoop: recovery score with colour bands, then vitals checked against your own baseline. ([Recovery 101](https://whoop.com/thelocker/how-does-whoop-recovery-work-101), [Health Monitor](https://whoop.com/thelocker/health-monitor-feature), [Home screen](https://www.whoop.com/us/en/thelocker/the-all-new-whoop-home-screen/), [Advanced Labs](https://www.whoop.com/advanced-labs))
- Oura: a score with a word (Optimal, Good, Pay attention) and its contributors. ([Readiness](https://support.ouraring.com/hc/en-us/articles/360057791533), [New app](https://ouraring.com/blog/new-oura-app-experience/), [Health panels](https://ouraring.com/blog/health-panels/))
- InsideTracker: a zone bar per biomarker, out of range first, in range folded away. ([Bloodwork page](https://blog.insidetracker.com/introducing-insidetrackers-new-bloodwork-page))
- Function: summary counts (in range, out of range) before the list. ([Review](https://healnourishgrow.com/function-health-review/))
- Apple Health Medications: doses by time of day, Taken or Skipped, Log all. ([Apple support](https://support.apple.com/108359), [Cult of Mac](https://www.cultofmac.com/how-to/track-medications-iphone))
- Pitfalls: numbers without guidance, features hidden behind menus, alarming swings from single readings. ([Whoop community](https://www.community.whoop.com/t/why-is-the-whoop-app-so-ugly-please-fix/16558), [Oura feedback analysis](https://kimola.com/reports/unlock-insights-oura-app-feedback-analysis-report-app-store-us-154501))

Applied: Today (score, word, reason, vitals against your normal with a check or !), Body (weight trend line through weigh-ins, measurements with change), Stack (supplements by time with Log all, protocols with week progress), Labs (counts, out of range first with zone bars, tap for the trend across panels). Not yet: lab import, long-term charts per vital.

## 6. Motion, launch and loading

- Launch screen: match the first screen, no logo or text. Branding belongs in onboarding. ([Launching](https://developer.apple.com/design/human-interface-guidelines/launching))
- Motion: purposeful and brief; springs with no bounce by default, a little for quick actions, more only for celebration. ([Motion](https://developer.apple.com/design/human-interface-guidelines/motion))
- Loading: show content's shape (skeletons) rather than a spinner; system pull to refresh. ([Loading](https://developer.apple.com/design/human-interface-guidelines/loading))
- Haptics: start, stop, an impact per set, success on a record. ([Playing haptics](https://developer.apple.com/design/human-interface-guidelines/playing-haptics))

Applied: black launch into Home with a staggered rise (about 0.5 s), first-run wordmark splash only in onboarding, set check pop and draw, record sweep and roll, streak fill and roll, sheet and tab lens springs, skeletons and pull to refresh.

## 7. What's still open

- Glass on the page is simulated in CSS; the real material comes with the native build.
- Live Activity and Dynamic Island rest timer, supersets, barcode and photo food logging, lab import and share cards still need designs.
- Timings and haptics need tuning on a phone.
