# Workout Logging / Set-Tracking UX in Top iPhone Strength Apps (late 2026)

Research date: 2026-11-30. Method note: WebFetch could not reach most vendor sites from this session (hevyapp.com, macrofactor.com, help.macrofactorapp.com, setgraph.app, corahealth.app, gymnoteplus.com and gadgethacks.com all failed DNS, so those hosts would have to be allowed in the session's network settings). Primary evidence therefore comes from (a) US App Store listings, release-note histories and visible reviews, pulled directly with curl from apps.apple.com on 2026-11-30, and (b) web-search result summaries of vendor help pages and comparison blogs. App Store descriptions are **vendor marketing**. Most "Hevy vs Strong" articles are written by **competing app makers** (Setgraph, GainFrame, Cora, PonteFuerte and others) and are labelled as such below. Real Reddit threads did not show up in search. Only blog summaries of Reddit came back, so Reddit sentiment here is second-hand.

---

## 1. Active-workout screen, taps per set, previous values, set completion (per app)

### Takeaway
The dominant pattern, shared by Hevy, Strong, JEFIT and Liftin', is one long scrolling list of exercise cards. Each card is a table of set rows (Set # | PREVIOUS | weight | reps | [RPE] | ✓). Tapping the checkmark marks the set done and auto-starts that exercise's rest timer. Last session's numbers sit in a "PREVIOUS" column, and tapping it copies them into the row. In the best case that makes logging a set about 2 taps (Hevy's own figure). Planner apps (Alpha Progression, MacroFactor Workouts, Fitbod) replace "previous" with a prescribed target per set.

### Cited Findings
**Hevy** (4.9★, ~106K US ratings; 15M+ users claimed)
- Listing claims: "Log weights, reps, duration, and RPE in seconds without breaking the flow of your sets"; "See last session's weights and reps for every exercise, right where you need them. No guessing, no scrolling back through history." (vendor) — [Hevy App Store](https://apps.apple.com/us/app/id1458862350)
- A PREVIOUS column sits on the left of the set table during a live workout. Tapping a previous value fills it into the current set so load and reps don't have to be retyped. The column is blank the first time an exercise is logged. — [Hevy: track exercises](https://www.hevyapp.com/features/track-exercises/) (via search summary)
- Flow: enter reps, tap the check to mark the set done, which starts the rest timer. Rest timer is per exercise with a default in settings and can be turned off per exercise. — [Hevy: workout rest timer](https://www.hevyapp.com/features/workout-rest-timer/); [Hevy: track workouts](https://www.hevyapp.com/features/track-workouts/) (via search summary)
- Hevy's own comparison estimates about 2 taps per set for Hevy and 2–3 for Strong, and calls them "roughly tied" (vendor's self-assessment) — [Hevy vs Strong (hevyapp.com)](https://www.hevyapp.com/compare/strong/) (via search summary)
- v3.1.11 (Aug 2026): "Redesigned the Set Row UI — clearer active/checked states, an RPE color scale". v3.2.7 (Nov 2026): "Hevy now warns you right away when you complete a set with 0 reps, time or distance." v3.1.6 (Jul 2026): adopted Liquid Glass components for navigation. — [Hevy App Store version history](https://apps.apple.com/us/app/id1458862350)

**Strong** (4.9★, ~109K US ratings)
- Positions itself on minimalism: "The simplest interface of any fitness app"; "record your workouts as effortlessly and as quickly as possible… doesn't bog you down with distractions." (vendor) — [Strong App Store](https://apps.apple.com/us/app/id464254577)
- Strong shows previous set values per row. This is confirmed indirectly by the v6.6.0 fix "Previous set values from other Templates may appear when editing Templates". — [Strong version history](https://apps.apple.com/us/app/id464254577)
- RPE uses a dedicated picker or keyboard. Release fixes mention "RPE picker staying open after moving to another set", "RPE keyboard not appearing on iOS 27" and "RPE value not saved when pressing 'Next' on keyboard". This also shows Strong uses a custom keyboard with a Next key that moves between fields. — [Strong version history](https://apps.apple.com/us/app/id464254577)
- Exercise reordering is drag-and-drop with collapsed set rows (fixes: "Moved exercise may snap back…", "Set rows may collapse into thin lines during exercise reorder"). — [Strong version history](https://apps.apple.com/us/app/id464254577)
- Blogs relaying Reddit opinion widely describe Strong as the faster logger ("Strong's UI is just faster for actual gym sets"; the default recommendation in r/weightroom and r/powerlifting). These come from competitor-written blog summaries. — [Setgraph Reddit roundup](https://setgraph.app/ai-blog/best-workout-tracker-app-reddit); [RepReturn](https://repreturn.com/strong-app-vs-hevy/)

**Alpha Progression** (4.9★, 2.3K US ratings; "40,000+ lifters" claimed globally)
- "Before each set, the app shows the weight and reps to go for, based on your previous workouts and what you have already done today. Recommendations shift from set to set because fatigue is real." (vendor) — [Alpha Progression App Store](https://apps.apple.com/us/app/id1462277793)
- "Weight, reps and RIR in two taps, with your notes and your last sets in view." (vendor claim of 2 taps) — same source

**MacroFactor Workouts** (Stronger By Science; launched Jan 2026; 4.8★, 5.1K ratings; no free tier, $71.99/yr)
- Logs weight, reps and RIR. Tracks supersets, partial reps and myoreps. Has rest timers, a plate calculator and smart warm-up planning. Swap suggestions and gym profiles. (vendor) — [MacroFactor Workouts App Store](https://apps.apple.com/us/app/id6737156524)
- 1.1.4 (Mar 2026): "New setting that let's you choose reps-first instead of weight-first for set-to-set adjustments". 1.2.0 (May 2026): "Added live activity" and "view and edit workout changes at end of workout". 1.1.7: "option to hide/show completed warmups". 1.1.1: "Smart Progression Fixes system to offer fixes for all applicable sets at once". — [MFW version history](https://apps.apple.com/us/app/id6737156524)
- Myo sets: "let you log multiple brief rest-pause efforts at the same weight. Each entry represents another continuation, and all entries are grouped together." After the last set the user goes to a summary screen. — [MacroFactor help: set types](https://help.macrofactorapp.com/en/articles/317-logging-different-types-of-sets) (via search summary)
- A Google Play reviewer called it "Clunky", and another found the equipment list "really overwhelming". — [Google Play listing](https://play.google.com/store/apps/details?id=com.sbs.train) (via search summary)

**JEFIT** (4.8★, 47K ratings)
- Tags sets as warm-up, working, drop or failure. Supersets. A per-exercise custom rest timer, stopwatch or countdown. Set count and rest timer on the Lock Screen. Watch live-sync. (vendor) — [JEFIT App Store](https://apps.apple.com/us/app/id449810000)
- 17.2.8 (Oct 2026) "Autoplay… now captures weight and reps for every set and wraps up through the full Workout Complete flow, so your logs are all editable before you save"; "load progression now respects your warm-up sets". 17.3.4: "When you add a set mid-workout, rest and interval times now carry over automatically, even on Apple Watch." — [JEFIT version history](https://apps.apple.com/us/app/id449810000)
- A long-time user complained that each update "seems to lose something or make something less intuitive. More and more pop up prompts are added each time." — [JEFIT App Store review](https://apps.apple.com/us/app/id449810000)

**Liftin'** (indie, 4.7★, 809 ratings)
- "Log a set with one tap… A clean workout screen that puts your next set front and center. Log it, let the rest timer run, move on." It has per-exercise progression rules (linear, 5/3/1, double progression, deloads), Live Activity and widgets with the current set and rest timer, and Watch Double Tap gesture support. (vendor) — [Liftin' App Store](https://apps.apple.com/us/app/id1445041669); Double Tap mention via [search result listing](https://apps.apple.com/app/id1445041669)

**Gymverse** (4.8★, 166K ratings): plan-driven, with "Easy weight logging", "PR celebrations", shareable workout summaries and Apple Watch hands-free training (vendor). A reviewer says you can't start a workout on the Watch if it was started on iPhone. — [Gymverse App Store](https://apps.apple.com/us/app/id1048454034) (review via search summary)

**Ladder** (5.0★, 229K ratings; Apple 2025 App of the Year finalist): coach-led class format with in-ear coaching, video demos, a built-in timer and a "Ladder Journal" for rep and weight progress. It is not a free-form logger. Nov 2026 added "expanded edit workout… create your own block and save it". — [Ladder App Store](https://apps.apple.com/us/app/id1502936453)

**Fitbod** (4.8★, 291K ratings): AI-generated sessions where the app pre-fills sets, reps and weight. Apple Editors' Notes: "makes logging your exercises as simple as lifting the actual dumbbell". — [Fitbod App Store](https://apps.apple.com/us/app/id1041517543). Users report watch-sync data loss ("sets and reps logged earlier were gone after syncing") and mid-workout crashes. — [AppsHunter reviews](https://appshunter.io/ios/app/1041517543/reviews/11); [JustUseApp](https://justuseapp.com/en/app/1041517543/fitbod-gym-fitness-planner/reviews) (via search summary). A reviewer asked for "workout info and rest periods when the phone is locked." — [Fitbod App Store (KW)](https://apps.apple.com/kw/app/id1041517543) (via search summary)

### Inferences
- The industry-standard "row" is: set number or type badge | ghost or previous value | weight field | reps field | optional RPE/RIR | checkmark. GymMaxx should match that mental model, since users switching from Hevy or Strong expect it, and then cut taps from it.
- Fastest-path math for a list logger: if the target is pre-filled (from previous or a recommendation) and correct, logging is **1 tap** (the checkmark). Hevy's "2 taps" assumes one tap on PREVIOUS plus one on the check. Liftin' already markets "one tap", and Alpha claims "two taps" including RIR. So pre-filling the row with the target and making ✓ the only required action is the bar to beat.
- "Previous" and "target" are two different values. Planner apps (Alpha, MacroFactor, Fitbod, Hevy Trainer) show what to do now, while loggers show what you did last time. The best design shows both: target pre-filled in the field, previous as small secondary text.

### Gaps
- I could not open any vendor page to confirm exact pixel layouts or tap counts. Tap counts come from vendor claims and Hevy's own comparison.
- I couldn't verify whether Strong's previous values are tap-to-fill or auto-filled (likely tap-to-fill, from background knowledge, unverified).
- Train/Motra and Alpha screen layouts (single exercise per page vs list) are unconfirmed.

---

## 2. Number entry: keypads, steppers, increments, plate calculators, RPE/RIR, set types, supersets

### Takeaway
Every serious logger supports set-type tagging (warm-up, drop, failure; MacroFactor adds myo and partial). All of them support supersets, a plate calculator and a warm-up calculator, and most add optional RPE or RIR. These are table stakes. The leading apps differentiate with smart defaults: auto-generated warm-ups, per-gym plate inventories, and choosing which field changes set to set.

### Cited Findings
- Strong: "Tag sets as Warm Up, Failure or Drop Sets", "Supersets/Grouped Exercises", "Warm Up Calculator tells you which weights to warm up with", "Plate Calculator", mixed lbs/kg support, "Assisted Bodyweight and Duration Exercises". — [Strong App Store](https://apps.apple.com/us/app/id464254577)
- Hevy: "Log supersets, drop sets, warm-ups, and failure sets alongside your regular sets", RPE logging, and an RPE colour scale on set rows (v3.1.11). — [Hevy App Store](https://apps.apple.com/us/app/id1458862350)
- Alpha Progression: "Warm-up calculator: warm-up sets are added automatically, scaled to the exercise, your first working set and the weights you have. Plate calculator: exactly which plates to load, or the closest weight below if your plates don't add up. Multiple gyms, each with its own equipment and weights; switch with one tap and your recommendations adjust." Plate and warm-up calculators are Pro-only. — [Alpha Progression App Store](https://apps.apple.com/us/app/id1462277793)
- MacroFactor Workouts: a reps-first vs weight-first setting for set-to-set adjustment, warm-ups from a custom scheme, an option to hide completed warm-ups, and the Smith machine using the barbell plate calculator. — [MFW version history](https://apps.apple.com/us/app/id6737156524)
- Motra/Train Fitness 6.4.0: "You can now specify custom weight increments for each exercise". — [Motra App Store](https://apps.apple.com/us/app/id1548577496)
- JEFIT 17.4.0: "Load Discovery re-runs when you update available weights mid-workout". — [JEFIT App Store](https://apps.apple.com/us/app/id449810000)
- Intensity (powerlifting log) offers an option to "prompt for RPE/RIR on set completion". — [Intensity App Store](https://apps.apple.com/us/app/intensity-powerlifting-log/id1047407323) (via search summary)
- An optional RPE that is easy to skip gets praised ("Tracks RPE if you want but can easily omit if not") — Strong App Store review via [search summary](https://apps.apple.com/app/id464254577)

### Inferences
- A custom in-app numeric pad (not the system keyboard) with **±increment buttons** set to the exercise's real increment (2.5 kg barbell, 2 kg dumbbell, the machine's stack step), a **Next** key that moves weight to reps to the next set, and a one-tap "same as last" option beats free typing. Strong's repeated RPE-keyboard bugs suggest custom keyboards are fragile. Build and test them carefully, especially focus handling across iOS updates.
- RPE/RIR should be optional and offered after the ✓ (an inline chip strip of 6–10, or RIR 0–4), not a required field.
- Per-gym equipment profiles (Alpha, MacroFactor, Motra) let the app round suggestions to loads the user can actually build.

### Gaps
- I found no source on whether any app uses steppers versus wheel pickers versus a keypad on iPhone. Strong's "Next" key implies a keyboard approach. Hevy's keypad style is unconfirmed.

---

## 3. Rest timers, Live Activities, Dynamic Island, notifications

### Takeaway
The rest timer auto-starts when a set is checked, uses a per-exercise default, and now always runs as a Live Activity with Dynamic Island and Lock Screen presence. Strong only added this in Oct 2026, and MacroFactor in May 2026. Hevy's Live Activity goes furthest: it shows previous and prescribed values and lets you mark sets complete from the Lock Screen.

### Cited Findings
- Hevy Live Activity: after a set is marked complete, the rest timer appears in the widget. It shows workout duration, the current exercise and set, previous-workout performance for that set, the next activity, sets done and prescribed weight and reps. **Sets can be marked complete from the Live Activity while the phone is locked or another app is open.** It is free. — [Hevy help: Live Activity](https://help.hevyapp.com/hc/en-us/articles/35649846517399-How-to-Use-Hevy-s-Live-Activity-on-iOS-and-Android); [Hevy Live Activity feature page](https://www.hevyapp.com/features/live-activity/) (via search summary)
- Strong 6.5.1 (Oct 2026): "New: Live Activity and Dynamic Island support for rest timers". 6.6.0 fix: "Rare instances of Live Activity not ending on workout completion". — [Strong version history](https://apps.apple.com/us/app/id464254577)
- Alpha Progression: "Rest timer as a Live Activity, so the countdown and your next set sit on the lock screen and in the Dynamic Island." — [Alpha App Store](https://apps.apple.com/us/app/id1462277793)
- MacroFactor Workouts added Live Activity in May 2026 ("track your lifts, time your rest… from your lock screen") and a "Media volume based rest timer" (Feb 2026). — [MFW version history](https://apps.apple.com/us/app/id6737156524); [MacroFactor May 2026 newsletter](https://macrofactor.com/mm-may-2026/) (via search summary)
- JEFIT 17.3.5 (Nov 2026): "Supersets now skip the rest timer between paired exercises". 17.3.0: "Music also bounces back to full volume after rest-timer beeps and voice cues". — [JEFIT version history](https://apps.apple.com/us/app/id449810000)
- Apple's iOS 26 Fitness app starts a Live Activity whenever a workout begins on iPhone or Watch. — [9to5Mac](https://9to5mac.com/2025/12/04/ios-26-made-live-activities-even-better-on-iphone-heres-whats-new/) (via search summary)
- Liftin': "Live Activity and widgets keep the current set and the rest timer on your Lock Screen… a rest timer that follows you to the watch." — [Liftin' App Store](https://apps.apple.com/us/app/id1445041669)

### Inferences
- Minimum bar for GymMaxx: a Live Activity with a rest countdown, the next set's target, and an interactive **"Log set" button** (App Intents in the Live Activity, as Hevy does), plus ±15s and skip. The interactive buttons are the feature that sets the best apps apart.
- Details users notice: skip rest between superset partners (JEFIT), duck music for beeps instead of pausing it (JEFIT, MacroFactor), and end the Live Activity reliably on finish (a Strong bug).
- From background knowledge (unverified in this session): ActivityKit Live Activities support interactive Button/Toggle via App Intents since iOS 17, and in iOS 26 they also appear on a paired Apple Watch Smart Stack and on CarPlay/Mac.

### Gaps
- Per-app haptics and notification sounds at timer end weren't documented in the sources I could reach.

---

## 4. Apple Watch companions and automatic rep detection

### Takeaway
Watch apps are a common source of sync bugs and data loss (Strong, Fitbod), and fixing them is a big part of 2026 release notes. Automatic rep and exercise detection exists in Motra (formerly Train Fitness), but users report detection and connectivity problems. Apple's own Workout app still does not log sets, reps or weight for strength.

### Cited Findings
- Hevy Watch: log sets, start rest timers and finish the workout without touching the phone. Heart rate. Complications. Workouts save when the watch reconnects. Apple Watch Ultra Action Button opens Hevy (v3.2.6). — [Hevy App Store](https://apps.apple.com/us/app/id1458862350)
- Strong: "Fully-featured Apple Watch app to log workouts with or without your iPhone". In 2026 it shipped "Improved Live Sync – Faster, more reliable syncing", a "Button Repeat toggle", and fixes for "Timers may stop randomly during a Live Sync workout" and "Finished Live Sync workouts may not appear on phone". A reviewer: "Live sync between the watch and phone is useless" (sets disappearing). — [Strong App Store](https://apps.apple.com/us/app/id464254577); review via [search summary](https://apps.apple.com/app/id464254577)
- Comparison blogs disagree on which watch app is better. One says Strong's is more polished, another that Strong's is inconsistent and Hevy's reliable (competitor-written blogs). — [Setgraph](https://setgraph.app/ai-blog/hevy-vs-strong-app-comparison-2026); [Hevy compare page](https://www.hevyapp.com/compare/strong/) (via search summaries)
- Motra (formerly Train Fitness): automatic exercise and rep tracking from Apple Watch motion, which it calls "patented Neural Kinetic Profiling". It claims 470+ exercise types (other listings say 130 or 82), needs Watch Series 4+, and has 4.7★ with 3.1K ratings. Release notes repeatedly fix auto-detection and "watch connectivity". It now also supports phone-only workouts. — [Motra App Store](https://apps.apple.com/us/app/id1548577496)
- Motra user reviews: praise ("After experiencing the auto exercise/rep recognition feature, I was really hooked… you can leave your phone at home!") versus complaints ("Your Apple Watch has disconnected" multiple times per set, sync issues, a promised voice-counting feature that never shipped). — [Motra App Store](https://apps.apple.com/us/app/id1548577496) (positive review read directly; complaints via search summary)
- No evidence that Motra uses AirPods. AirPods Pro head-motion rep tracking is claimed by a different app, Sonar Fit (vendor). — [Sonar Fit on AppAdvice](https://appadvice.com/game/app/sonar-fit/6740939129) (via search summary)
- Liftin': whole workout from the watch alone, or mirror the iPhone workout live, plus Double Tap gesture. — [Liftin' App Store](https://apps.apple.com/us/app/id1445041669)
- Apple iOS 26 and watchOS 26: Workout Buddy (an Apple Intelligence voice coach) supports Traditional Strength Training, is enabled per workout type and is off by default. Reported requirements conflict (iPhone 15 Pro+ per Tom's Guide vs iPhone 11+ per AppleInsider). One TechRadar reviewer couldn't get it to work with strength training. — [Tom's Guide](https://www.tomsguide.com/wellness/fitness-trackers/apple-watch-just-got-an-ai-fitness-coach-how-to-enable-workout-buddy-in-watchos-26); [TechRadar](https://www.techradar.com/health-fitness/i-tried-watchos-26s-workout-buddy-but-had-to-turn-it-off-heres-why) (via search summary)
- iOS 26 Fitness app: custom workouts are built on iPhone and sync to the Watch. iOS 26.1 adds manual workout logging (duration, effort, calories) that counts toward rings, even without a Watch. The built-in strength workout records only calories, HR and duration, not exercises, sets or reps. — [9to5Mac (26.1 manual logging)](https://9to5mac.com/2025/11/07/ios-26-1-lets-you-close-activity-rings-even-if-you-forget-to-start-a-workout/); [Cult of Mac](https://www.cultofmac.com/news/strength-training-app-reps-and-sets-new-features); [TechRadar custom workouts](https://www.techradar.com/health-fitness/smartwatches/love-custom-watchos-workouts-apple-has-brought-a-small-change-to-your-apple-watch-that-could-make-a-big-difference) (via search summaries)

### Inferences
- Apple leaves set/rep/weight logging to third parties, so that's GymMaxx's lane. Write an HKWorkout with the strength activity type (and HR from the Watch) so rings close. This is what Hevy, Strong, Liftin' and JEFIT all advertise.
- Watch sync is where the top apps lose user trust. A design where the watch and phone share one source of truth with conflict-free merge (plus a "saved when reconnected" guarantee, as Hevy promises) matters more than watch feature breadth.
- Auto rep detection is an attractive feature but unreliable today (Motra reviews and repeated detection fixes). If used at all, it should propose a rep count the user confirms, not log silently.

### Gaps
- No primary Apple developer documentation was reachable (developer.apple.com was not tried because of DNS limits on other hosts). ActivityKit and HKWorkoutSession specifics for iOS 26 rest on background knowledge.

---

## 5. Progression, PRs, celebration and end-of-workout summary

### Takeaway
The market has moved from logging what you did to prescribing what to do next. Alpha Progression, MacroFactor (Smart Progression), JEFIT (Adaptive Plan), Hevy (Trainer, Pro), Liftin' (per-exercise rules), Fitbod and Gymverse all auto-progress. PR detection is universal. In late 2026 summaries show every record beaten, and "share card" and send-to-AI exports are trending.

### Cited Findings
- Alpha: recommendations per set that adjust within the session for fatigue. "After every workout you see every record you beat: weight, reps, volume, estimated 1RM and 10RM, best per muscle group." Periodization and deloads (Pro). — [Alpha App Store](https://apps.apple.com/us/app/id1462277793). A 20-year lifter says the periodization "is designed to have you hitting mini PRs throughout your mesocycle." — [Alpha App Store review](https://apps.apple.com/us/app/id1462277793)
- Hevy 3.3.0 (late Nov 2026): "Yearly PRs: earn a PR badge when you beat your best of the year". "Trainer: replace an exercise right from the plateau tip". Progressive overload now supports reps-only exercises (3.1.11). Workouts can be sent to ChatGPT and Claude from the finish screen (3.2.0). Snapchat sharing (3.2.3). Notes pinned to an exercise or routine (3.2.3). — [Hevy version history](https://apps.apple.com/us/app/id1458862350)
- Strong: PR, 1RM and volume statistics. A fix for "History Workouts may show 0 PRs after finishing workouts with PRs". Finishing a watch workout now shows the summary on the phone. — [Strong App Store](https://apps.apple.com/us/app/id464254577)
- MacroFactor Workouts: Smart Progression with "fixes for all applicable sets at once", widening rep ranges, Static/Linear/Reverse Linear/Undulating rep schemes (Oct 2026), and an end-of-workout review where you "view and edit workout changes". — [MFW version history](https://apps.apple.com/us/app/id6737156524)
- JEFIT: post-workout feedback opens automatically after saving. Share cards and a routine-as-image with QR code. A monthly recap animation with "haptics timed to each card". — [JEFIT version history](https://apps.apple.com/us/app/id449810000)
- Liftin': per-exercise rules such as linear, 5/3/1 TM cycles, double progression and deloads, plus built-in programs (5x5, 5/3/1, nSuns, GZCLP and others). — [Liftin' App Store](https://apps.apple.com/us/app/id1445041669)
- Gymverse: "Achievements, badges and PR celebrations"; "Motivating workout summaries to share". — [Gymverse App Store](https://apps.apple.com/us/app/id1048454034)
- Several apps now ship MCP or LLM connectors (Hevy, JEFIT, Liftin', Motra). — App Store version histories above.

### Inferences
- Show a PR in the moment, on the set row when it's checked (badge plus haptic), not only on the summary. Then recap all records at the end. Alpha's "every record you beat" list is the richest summary pattern found.
- Progression suggestions should explain themselves briefly (Hevy's "plateau tip" and MacroFactor's "fixes") and be accept-all-able in one tap.

### Gaps
- I found no source describing the exact PR animation or haptic in Hevy or Strong.

---

## 6. In-workout navigation: list vs paged, reorder, swap, notes, minimised bar

### Takeaway
The leaders use one scrolling list with drag-to-reorder, swap and replace, and notes per exercise. Planner and coach apps (Ladder, Liftin's "next set front and center") focus on the current set instead. A minimised "workout in progress" bar while browsing elsewhere is standard in Hevy and Strong (background knowledge, see Gaps).

### Cited Findings
- Strong: drag reorder (bug fixes around snapping back and collapsing rows during reorder). Formatted notes (bold, italic, links) on workout, template and exercise (6.6.0). — [Strong version history](https://apps.apple.com/us/app/id464254577)
- Hevy: notes rebuilt with three scopes, pinned to an exercise (shown every time), pinned to a routine, or one-off for today (3.2.3). Reviewer praise: "workouts that are easy to replace and add when you're in the gym and you need to use another piece of equipment." — [Hevy App Store](https://apps.apple.com/us/app/id1458862350)
- MacroFactor: "Swap exercises with suggestions". Motra: "Smart Swap" with AI recommendations when swapping. — [MFW App Store](https://apps.apple.com/us/app/id6737156524); [Motra App Store](https://apps.apple.com/us/app/id1548577496)
- Liftin': "A clean workout screen that puts your next set front and center." — [Liftin' App Store](https://apps.apple.com/us/app/id1445041669)
- Motra 6.2.0: groups of more than 2 exercises are labelled "Circuit". Workouts save in completion order rather than template order. — [Motra App Store](https://apps.apple.com/us/app/id1548577496)

### Inferences
- A hybrid works best: a list for overview and editing, with a focused "current set" hero (auto-scroll to and highlight the next unchecked set, with a big ✓) so a lifter between sets doesn't have to hunt. Save the actual order performed (Motra).
- Notes with scope (exercise-pinned vs session-only) are worth copying. Seat position and grip cues belong to the exercise, not the session.

### Gaps
- I couldn't confirm Hevy's or Strong's minimised-workout bar behaviour from a reachable source. From background knowledge (unverified here), both keep a collapsed bar above the tab bar showing the elapsed timer while you browse.

---

## 7. What users complain about and what they love

### Takeaway
They love speed, minimalism, last-time values in view, a generous free tier (Hevy) and reliable rest timers. They complain about watch-sync data loss, crashes mid-workout, paywalled basics, creeping pop-ups and bloat after updates, and UIs that feel "clunky" or "dated".

### Cited Findings
- Love: Strong reviewers say "Simple. Intuitive. Functional.", "bare bones and serious". — [Strong App Store](https://apps.apple.com/us/app/id464254577). Hevy reviewers say "super easy to use", easy to replace exercises, the workout timer and the community. — [Hevy App Store](https://apps.apple.com/us/app/id1458862350)
- Speed vs UI: one aggregator claims "people who cared about UI switched from Strong to Hevy; people who cared about speed switched back to Strong" (competitor blog citing "200+ threads", unverified). Another says many find Strong's logging "dated". — [Cora Health blog](https://www.corahealth.app/blog/best-workout-tracker-reddit); [Setgraph](https://setgraph.app/ai-blog/hevy-vs-strong) (via search summaries)
- Watch sync / data loss: Strong ("Live sync… useless"), Fitbod ("sets and reps logged earlier were gone after syncing"), Motra (disconnects mid-set). — sources in section 4
- Crashes: Fitbod ("crashing often, including mid-workout"). Hevy has user-reported crash and connection clusters in early 2026 (aggregator data, weak). — [JustUseApp Fitbod](https://justuseapp.com/en/app/1041517543/fitbod-gym-fitness-planner/reviews); [JustUseApp Hevy problems](https://justuseapp.com/en/app/1458862350/hevy-workout-tracker-gym-log/problems)
- Paywall: a Hevy reviewer objects to the Pro price. Strong free is limited to 3 custom routines. Liftin' free is limited to 5 workouts a month. Alpha puts the plate and warm-up calculators behind Pro. MacroFactor has no free tier. — [JustUseApp Hevy reviews](https://justuseapp.com/en/app/1458862350/hevy-gym-trainingstagebuch/reviews); App Store listings above
- Update churn and pop-ups: JEFIT reviewer ("More and more pop up prompts are added each time"). — [JEFIT App Store](https://apps.apple.com/us/app/id449810000)
- Lock-screen info was a feature request (Fitbod reviewer wanted rest periods on the locked phone). — [Fitbod App Store (KW)](https://apps.apple.com/kw/app/id1041517543) (via search summary)

### Inferences
- The biggest trust-killer is losing a logged set. Persist every keystroke locally and immediately, offline-first. Hevy and Alpha both advertise offline logging.
- Keep the logging screen free of social, upsell and rating prompts. JEFIT's in-workout prompts are a cautionary tale.

### Gaps
- Direct Reddit threads (r/weightroom, r/fitness, r/Hevy, r/strongapp) were not returned by search, so sentiment comes from blogs, several written by competitors.

---

## 8. Best-practice recommendations: the ideal logging flow for GymMaxx

### Takeaway
Pre-fill every set with a smart target, make ✓ the only required tap, put edit, RPE and set-type behind optional lightweight gestures, auto-start the rest timer into an interactive Live Activity, and celebrate PRs on the row. That gets 1 tap per set in the common case, against Hevy's about 2 and Strong's 2–3.

### Cited Findings
- 1-tap logging is already claimed by Liftin' ("Log a set with one tap") — [Liftin'](https://apps.apple.com/us/app/id1445041669). Alpha claims "Weight, reps and RIR in two taps" — [Alpha](https://apps.apple.com/us/app/id1462277793). Hevy's estimate is about 2 taps — [Hevy compare](https://www.hevyapp.com/compare/strong/) (via search summary).
- Marking sets done from the locked Lock Screen exists in Hevy — [Hevy help](https://help.hevyapp.com/hc/en-us/articles/35649846517399-How-to-Use-Hevy-s-Live-Activity-on-iOS-and-Android).
- Within-session, fatigue-aware set targets (Alpha), reps-first vs weight-first adjustment (MacroFactor), auto warm-ups scaled to available plates (Alpha), superset rest skipping (JEFIT), and a zero-rep completion warning (Hevy) are all shipping. — sources above

### Inferences (concrete proposals, synthesised)
1. **Row model:** `[type badge] [weight] × [reps] [RIR chip] [✓]`, with "last: 80×8" and a PR target as small secondary text under the fields. Fields come **pre-filled** with today's target (progression rule, falling back to the previous session). Tapping ✓ logs and auto-starts rest. Tapping a number opens a custom keypad with ±increment buttons matched to the equipment and a Next key.
2. **Gestures:** swipe a row right to complete it, swipe left for delete or duplicate. Long-press the badge to cycle warm-up, working, drop, failure. An "↺ same as last set" action. Undo toast after every ✓ (a forgiving 1-tap flow).
3. **Focus:** auto-scroll to and highlight the next unchecked set, and collapse completed exercises to one summary line. Optional "focus mode" with a single big current-set card, swipe for next (the Liftin' and Ladder style), toggleable.
4. **After ✓:** a small inline RIR/RPE chip strip appears for about 3 seconds (optional, skippable). A PR on that set triggers a badge plus `.sensoryFeedback(.success)` haptic on the row.
5. **Rest:** a per-exercise default with smart defaults (compounds longer). A Live Activity / Dynamic Island showing the countdown, next set target, and interactive **Log next set**, **+15s** and **Skip** buttons via App Intents. Skip rest inside supersets. Duck audio rather than stop it. A Watch haptic at 0. End the activity reliably on finish.
6. **Minimised bar:** a persistent glass "workout in progress" accessory (iOS 26 `tabViewBottomAccessory`) showing the exercise, the set and the rest countdown. Tapping it returns to the logger.
7. **Watch:** the same data model and actions (✓, ±, rest), Double Tap or Action Button to log the set, offline-safe merge. Never lose a set.
8. **Progression transparency:** show "why" (for example "hit 3×8 last time → +2.5 kg") with accept-all and per-set override. Track yearly and all-time PRs, e1RM and rep PRs.
9. **Finish:** a summary listing every record beaten, volume vs last time, and a list of changes to the next session's targets for review (MacroFactor). A shareable card. Write to HealthKit (strength workout plus HR) so rings close.
10. **Robustness:** local-first persistence on every edit, warn on 0-rep completion (Hevy), and no prompts or upsells mid-workout.

### Gaps
- No usability-test data (time per set, error rates) was found for any app. Tap counts are vendor claims, and recommendations 1–10 are synthesis, not tested results.
- Proposed iOS 26 APIs (`tabViewBottomAccessory`, interactive Live Activity intents) come from background knowledge, not verified against Apple docs in this session.
