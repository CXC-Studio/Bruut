# Visual design of top strength-training / gym-logging iPhone apps vs GymMaxx (App Store screenshots, viewed 2026-11-30)

Method: I opened each US App Store page with curl on 2026-11-30. I took the iPhone screenshot URLs from the page's own JSON (images taller than about 1.9:1, so iPad and Watch shots are excluded) and downloaded up to the first 10 at 600 px wide. I then put them on per-app contact sheets and looked at the sheets. Shot numbers below ("shot N") follow the listing's order on that date. Ratings come from the `ratingAverage`/`ratingCount` fields in each page's HTML.

Image locations (scratch, not in the repo):
- Per-app contact sheets: `/tmp/claude-0/-home-user-body-intelligence/66d1fb94-14a7-561d-b850-7961caf34e5c/scratchpad/appstore/_lift_sheets/<app>_a.jpg` and `_b.jpg`.
- Comparison sheet of logging screens: `/tmp/claude-0/-home-user-body-intelligence/66d1fb94-14a7-561d-b850-7961caf34e5c/scratchpad/appstore/best-lifting-apps.jpg`. Left to right: Strong shot 1, Hevy shot 2, MacroFactor Workouts shot 3, Fitbod shot 4, Setgraph shot 2, then GymMaxx `02-train.jpg` for reference.

Caveat on all of this: App Store screenshots are marketing images. Most sit inside device frames under large captions; some are tilted (Hevy shot 2, Alpha shot 1), cropped, or overlaid with Watch renders, emoji or "tap" hands. Their content is staged. The images show only static layout, colour and type. They do not show motion, haptics, keyboard behaviour, how fast or how many taps logging takes, or what the app looks like in its other theme. Strong shot 1 and Boostcamp shot 1 are video poster frames. Strong's is an unframed, full-screen capture of the app, so it is the most faithful view of a real UI in the set.

Apps and URLs (all viewed 2026-11-30):
| App | URL | Rating (US) | iPhone shots viewed |
|---|---|---|---|
| Hevy | https://apps.apple.com/us/app/hevy-workout-tracker-gym-log/id1458862350 | 4.9 (106,289) | 10 |
| Strong | https://apps.apple.com/us/app/strong-workout-tracker-gym-log/id464254577 | 4.9 (108,574) | 7 |
| Fitbod | https://apps.apple.com/us/app/fitbod-workout-gym-planner/id1041517543 | 4.8 (291,207) | 10 |
| Ladder | https://apps.apple.com/us/app/ladder-strength-training-plans/id1502936453 | 5.0 shown (228,715) | 10 |
| JEFIT | https://apps.apple.com/us/app/jefit-workout-plan-gym-tracker/id449810000 | 4.8 (47,446) | 9 |
| Alpha Progression | https://apps.apple.com/us/app/alpha-progression-gym-tracker/id1462277793 | 4.9 (2,342) | 8 |
| MacroFactor Workouts | https://apps.apple.com/us/app/macrofactor-workouts-tracker/id6737156524 | 4.8 (5,065) | 10 |
| Motra (formerly Train Fitness) | https://apps.apple.com/us/app/motra-ai-workout-fitness-coach/id1548577496 | 4.7 (3,063) | 5 of 9 |
| Liftin' | https://apps.apple.com/us/app/liftin-gym-workout-tracker/id1445041669 | 4.7 (809) | 10 |
| Gymverse | https://apps.apple.com/us/app/gymverse-gym-workout-planner/id1048454034 | 4.8 (165,738) | 5 of 10 |
| Apple Fitness | https://apps.apple.com/us/app/apple-fitness/id1208224953 | 2.9 (11,743) | 5 |
| Boostcamp (extra) | https://apps.apple.com/us/app/boostcamp-workout-tracker/id1529354455 | 4.9 (11,176) | 5 of 7 |
| Setgraph (extra) | https://apps.apple.com/us/app/setgraph-gym-workout-tracker/id1209781676 | 4.7 (6,270) | 10 |
| GymMaxx (ours) | local: `/home/user/body-intelligence/ios/Previews/01..08*.jpg` | — | 8 |

## Q1. Per app: home/dashboard, top 20% of the screen, colour, cards, type, icons, glow, data viz

### Takeaway
The best-rated lifting apps share three traits. Each uses one accent colour, with green kept for "done". Each starts real content within about the top 12–20% of the screen, either a compact nav bar or media at the top. And each draws flat surfaces: no glows inside the app UI. Glow or neon effects show up only in marketing backgrounds (Gymverse, Liftin'), never on in-app data.

GymMaxx has all three problems: 5–7 accents on one screen, roughly 30% of the home screen used before the first data, and coloured glow shadows on rings, buttons and the avatar.

### Cited Findings

**Hevy** — [App Store](https://apps.apple.com/us/app/hevy-workout-tracker-gym-log/id1458862350)
- Marketing frame: light-grey canvas with a solid royal-blue band behind the bottom of the phone. Captions are very heavy, condensed, all-caps black/blue ("LOG WORKOUTS / GET STRONGER / STAY MOTIVATED", "ANALYZE YOUR WORKOUTS"). Shot 1 carries an "Apps We Love" laurel. — [Hevy](https://apps.apple.com/us/app/hevy-workout-tracker-gym-log/id1458862350)
- App UI defaults to light mode (white). One accent, blue: links, selected tab, "Finish", "Start Routine" and chart lines. Light green is used only for completed set rows. Shot 10 advertises a "SLEEK DARK MODE" in true black. — [Hevy](https://apps.apple.com/us/app/hevy-workout-tracker-gym-log/id1458862350)
- Top of screen: a standard compact, centred nav title ("Workout", "Squat (Barbell)", "Measurements"). Content starts right under it, at about 12–15% of screen height, with no large title. The Home feed (shot 5) has a "Home ⌄" menu button at top left and search and bell icons at top right. — [Hevy](https://apps.apple.com/us/app/hevy-workout-tracker-gym-log/id1458862350)
- Workout tab (shot 4): "Quick Start" heading, a grey "+ Start Empty Workout" row, "Routines" with "New Routine" and "Explore" grey buttons, and routine cards (white, hairline border). Each card has a bold title, two lines of grey exercise list and a full-width solid blue "Start Routine" button. — [Hevy](https://apps.apple.com/us/app/hevy-workout-tracker-gym-log/id1458862350)
- Tab bar has 3 tabs (Home / Workout / Profile) with thin outline glyphs; the selected tab is blue. — [Hevy](https://apps.apple.com/us/app/hevy-workout-tracker-gym-log/id1458862350)
- Type is SF at regular and semibold weights with small sizes. Only the marketing captions are heavy. — [Hevy](https://apps.apple.com/us/app/hevy-workout-tracker-gym-log/id1458862350)
- Data viz is flat: blue line chart with dot markers and light gridlines (shot 3); blue bar chart of "3 hours this week" (shot 8); blue/grey comparison bars with "↑ 16%" deltas (shot 7). No gradients or glow. — [Hevy](https://apps.apple.com/us/app/hevy-workout-tracker-gym-log/id1458862350)

**Strong** — [App Store](https://apps.apple.com/us/app/strong-workout-tracker-gym-log/id464254577)
- Marketing (shots 2–7): flat dark slate-grey background with white sentence-case SF captions ("Join over 3 million Strong users…"). Phones are iPhone X-era notched frames. Shot 7 shows an iOS 14-style home screen with a purple "Workouts Per Week" widget. — [Strong](https://apps.apple.com/us/app/strong-workout-tracker-gym-log/id464254577)
- App UI is light mode. Accents: blue for exercise names, Finish, segmented controls and the rest-timer ring; green for the Finish button in shot 1 and for completed checkmarks; lilac/purple for charts on Profile (shot 6). — [Strong](https://apps.apple.com/us/app/strong-workout-tracker-gym-log/id464254577)
- Profile (shot 6): large title "Profile", avatar with name, goal and "128 workouts completed". White cards with thin borders hold a "Workouts Per Week" lilac bar chart and a "Bench Press Chart" lilac line chart. — [Strong](https://apps.apple.com/us/app/strong-workout-tracker-gym-log/id464254577)

**Fitbod** — [App Store](https://apps.apple.com/us/app/fitbod-workout-gym-planner/id1041517543)
- Marketing: near-black frames over a blurred dark gym photo, with heavy all-caps white captions ("SMART WORKOUTS BUILT FOR YOU"). Shot 1 shows an Apple "Editor's Choice" laurel and "274,000+ Reviews". — [Fitbod](https://apps.apple.com/us/app/fitbod-workout-gym-planner/id1041517543)
- App UI is dark charcoal with one coral/pink-red accent (Switch chip, "FOCUS EXERCISE" eyebrow, "Add Set", "Log Set") and yellow for strength scores. — [Fitbod](https://apps.apple.com/us/app/fitbod-workout-gym-planner/id1041517543)
- Home / plan (shot 1): small "JD My Plan >" row at the top, then a bold italic "Push Day" title with "7 Exercises • 3 Muscles", a red "Switch" pill and pill dropdowns ("45m", "Planet Fitness"). Below is the exercise list: square real-person photo thumbnails, name, and "4 Sets • 7 Reps • 100 lb". — [Fitbod](https://apps.apple.com/us/app/fitbod-workout-gym-planner/id1041517543)
- Body tab (shot 2): two big numerals at the top ("3 DAYS SINCE YOUR LAST WORKOUT", "5 FRESH MUSCLE GROUPS") over a grey body figure with muscles shaded in pink/red. The tab bar is a floating capsule (Workout / Body / Targets / Log). — [Fitbod](https://apps.apple.com/us/app/fitbod-workout-gym-planner/id1041517543)
- Titles use a bold italic display face ("Back Squat", "Dumbbell Incline Bench Press", "Weekly Set Targets"). Hero metrics are huge bold italic numerals ("47.5 lbs in 1 Rep", "68" Overall Strength, "43%"). — [Fitbod](https://apps.apple.com/us/app/fitbod-workout-gym-planner/id1041517543)
- Data viz: a hexagonal progress ring with a yellow-to-green/red gradient stroke (shot 6); yellow slanted-stripe gauge plus per-muscle sparklines (shot 7); a red line chart on a grid (shot 5). — [Fitbod](https://apps.apple.com/us/app/fitbod-workout-gym-planner/id1041517543)

**Ladder** — [App Store](https://apps.apple.com/us/app/ladder-strength-training-plans/id1502936453)
- Marketing: white frames with very heavy extended/wide all-caps black captions. Shot 1 is neon yellow-lime with the "App Store App of the Year 2025 Finalist" laurel; shot 2 has Women's Health and CNET 2026 awards. — [Ladder](https://apps.apple.com/us/app/ladder-strength-training-plans/id1502936453)
- App UI is black with one neon yellow-lime accent. It is heavily photographic: coach photos and videos fill most of each screen. — [Ladder](https://apps.apple.com/us/app/ladder-strength-training-plans/id1502936453)
- Home (shot 3), top to bottom: "LIMITLESS ⌄" team selector with logo at top left; "36⚡" streak and avatar at top right; chip row (Rewards / Profile / Journal / Flex); Mon–Sun strip with lime check circles. Then a large photo hero card ("PEACH PALACE 🔥" in heavy extended caps, "60 min • Lower Body Strength", "35,860 Completions") and a row of circular teammate avatars with rings. Tab bar: Workout / Chat / Teams / Nutrition / "+". — [Ladder](https://apps.apple.com/us/app/ladder-strength-training-plans/id1502936453)
- Data viz (shot 8): "186 lbs Estimated 1RM" and "↑12%" in big bold type, lime-to-yellow gradient bars, four stat tiles, and a history table whose effort percentages are colour-coded (purple/orange/red). — [Ladder](https://apps.apple.com/us/app/ladder-strength-training-plans/id1502936453)

**JEFIT** — [App Store](https://apps.apple.com/us/app/jefit-workout-plan-gym-tracker/id449810000)
- Marketing: pale lavender/ice-blue gradient with large bold dark-grey title-case captions ("Pro-Level Workout Tracker"). The UI is light with a royal-blue accent. — [JEFIT](https://apps.apple.com/us/app/jefit-workout-plan-gym-tracker/id449810000)
- Find tab (shot 4): "Find / Planned / Instant" text tabs at the top; a "Category" grid of blue glyph icons (Muscle Gain, Fat Loss, Push/Pull…); "For You" photo cards with view counts; "Trending". It is busy, with many small grey labels. — [JEFIT](https://apps.apple.com/us/app/jefit-workout-plan-gym-tracker/id449810000)
- Progress (shot 2): "225 lb" with a red down-arrow and "Compare to last week, decrease 56lbs"; 14D/1M/3M/6M/12M/All segmented pills (black selected); smooth blue curve with a green goal line; blue-shade stacked "Muscle Breakdown" bar. BodyMap (shot 3) uses blue anatomical figures. — [JEFIT](https://apps.apple.com/us/app/jefit-workout-plan-gym-tracker/id449810000)

**Alpha Progression** — [App Store](https://apps.apple.com/us/app/alpha-progression-gym-tracker/id1462277793)
- Marketing: sky-blue gradient (shots 1–2), then flat navy slate with heavy rounded bold white captions. Phones have white bezels. Shot 2 claims "4.9 x 39,000" (presumably worldwide); the US page shows 2,342 ratings. — [Alpha Progression](https://apps.apple.com/us/app/alpha-progression-gym-tracker/id1462277793)
- App UI is native-iOS dark grey with the iOS system-blue accent and green check circles. Exercise photo thumbnails are small rounded squares. — [Alpha Progression](https://apps.apple.com/us/app/alpha-progression-gym-tracker/id1462277793)
- Plan screen (shots 1 and 4): blue "Cancel" and "PPL-Upper-Lower 🔧" in the nav row; day pills (Pull / Push / Legs / Upper / Legs); "Push •••", "Day 2", "6 exercises · 19 sets"; front/back body silhouettes with highlighted muscles at the right. Rows have a thumbnail, name, equipment, and "3 sets" / "6 reps" grey pills. A full-width blue "Save" capsule sits at the bottom. — [Alpha Progression](https://apps.apple.com/us/app/alpha-progression-gym-tracker/id1462277793)
- Workout summary (shot 6): gold star badge "71" plus "66th workout", "0:55 hours" and "9w streak". Charts (shot 7) are flat blue bars, a green line and blue lines on dark cards with blue pill labels. — [Alpha Progression](https://apps.apple.com/us/app/alpha-progression-gym-tracker/id1462277793)

**MacroFactor Workouts** — [App Store](https://apps.apple.com/us/app/macrofactor-workouts-tracker/id6737156524)
- Marketing: pure black with very heavy extended all-caps white captions ("TRACK EVERY REP", "GRAPH YOUR GAINS"). Shot 1 is a steel-blue kettlebell photo. Minimal and confident. — [MacroFactor Workouts](https://apps.apple.com/us/app/macrofactor-workouts-tracker/id6737156524)
- App UI is near-black with dark-grey surfaces. Colour is almost entirely functional: blue for muscle maps and active program, and a red→orange→yellow→green→blue dot scale for RIR. Labels are white and grey. — [MacroFactor Workouts](https://apps.apple.com/us/app/macrofactor-workouts-tracker/id6737156524)
- Dashboard (shot 5): small "THURSDAY, JANUARY 1" eyebrow, then "DASHBOARD" in the heavy extended display face as a compact title. "Weekly Workouts" starts at about 20% height with three thin-stroke rings (16 / 37 / 10: Muscles / Sets / Exercises, in blue, orange and teal) and "All Workouts / Active Program" pills. "Insights & Analytics" tiles hold a small orange bar chart and a dotted weight-trend line. — [MacroFactor Workouts](https://apps.apple.com/us/app/macrofactor-workouts-tracker/id6737156524)
- Workout tab (shot 4): calendar icon / "Workout" / "+" nav row; a week strip of outlined day circles (some ringed blue, one red); "Active Program — Novice Hypertrophy" card with a blue square icon; workout rows with muscle chips and square checkboxes. Tab bar: Dashboard / Workout / central "+" circle / Levels / More. — [MacroFactor Workouts](https://apps.apple.com/us/app/macrofactor-workouts-tracker/id6737156524)

**Motra (formerly Train Fitness)** — [App Store](https://apps.apple.com/us/app/motra-ai-workout-fitness-coach/id1548577496)
- The product is Watch-first: automatic rep detection. Marketing uses soft off-white/blush backgrounds, semibold sentence-case SF captions and small purple pill labels ("iPhone Sync", "AI-Generated Templates", "Smart Weights"). — [Motra](https://apps.apple.com/us/app/motra-ai-workout-fitness-coach/id1548577496)
- The iPhone UI is light: white cards, a purple accent for AI actions ("✦ Suggest", "+ 120 → 125 Lbs" chip, "Suggesting exercise…" toast), green dashes for completed sets, and a black circular "+" FAB. — [Motra](https://apps.apple.com/us/app/motra-ai-workout-fitness-coach/id1548577496)

**Liftin'** — [App Store](https://apps.apple.com/us/app/liftin-gym-workout-tracker/id1445041669)
- Marketing: black-to-maroon gradient with bold SF captions. Key words sit on hot-pink slanted highlight blocks ("Automatic Progression", "Log Every Set With One Tap"). Shot 1 carries an "Apple Featured — New Apps We Love" laurel. — [Liftin'](https://apps.apple.com/us/app/liftin-gym-workout-tracker/id1445041669)
- App UI is dark with one magenta/hot-pink accent. Large bold "Workout" / "Progress" titles. Its signature is flat, colourful vector illustrations of people inside pastel circles, used as exercise icons. — [Liftin'](https://apps.apple.com/us/app/liftin-gym-workout-tracker/id1445041669)
- Progress / calendar (shot 6): exercise PR rows ("Weight PR 190 lbs") and a month calendar with workout days filled pink. Charts are a pink line on dark (shot 7). The plate calculator (shot 8) draws a barbell with red/blue/yellow/green plates and pink circular plate chips. — [Liftin'](https://apps.apple.com/us/app/liftin-gym-workout-tracker/id1445041669)

**Gymverse** — [App Store](https://apps.apple.com/us/app/gymverse-gym-workout-planner/id1048454034)
- Marketing: blue-violet radial gradient with heavy italic all-caps white captions. The phone frames carry a violet glow. — [Gymverse](https://apps.apple.com/us/app/gymverse-gym-workout-planner/id1048454034)
- App UI is dark navy with a saturated yellow accent: "START WORKOUT" pill, "Suggested" card, area chart. — [Gymverse](https://apps.apple.com/us/app/gymverse-gym-workout-planner/id1048454034)
- My Plan (shot 2): "My Plan ⌄" with share, calendar and edit icons; "Week 1/6 - Foundations" in blue; "Full Body" bold italic; a "⚡7 Exercises · 57 Min · 252 Cal" meta row; big photo cards per exercise. — [Gymverse](https://apps.apple.com/us/app/gymverse-gym-workout-planner/id1048454034)
- Gamified: "Level: 3" with star badges and "Ranking: 74%" (shot 4). — [Gymverse](https://apps.apple.com/us/app/gymverse-gym-workout-planner/id1048454034)

**Apple Fitness** — [App Store](https://apps.apple.com/us/app/apple-fitness/id1208224953)
- Marketing: plain light-grey canvas, a centred semibold title with a regular subtitle ("Activity Details / Set goals…"), and modern iPhone frames. — [Apple Fitness](https://apps.apple.com/us/app/apple-fitness/id1208224953)
- UI is true black with a volt/lime accent (play buttons, "Let's Go", "Get Started", selected tab). Ring red/green/cyan and purple/cyan metric numbers are the only other colours. Workout-type cards are dark green-tinted. The tab bar is a floating capsule (Summary / Fitness+ / Workout / Sharing) with a highlighted selected item, consistent with the iOS 26 style. — [Apple Fitness](https://apps.apple.com/us/app/apple-fitness/id1208224953)
- Summary (shot 1): a small left-aligned "Summary" title with a "Monday, Sep 9" subtitle and the avatar on the same row. The Activity Rings card starts at about 15% height. Below it is a 2-column grid of compact tiles: Step Count 13,818 (purple), Step Distance 6.58MI (cyan), each with a micro bar chart, plus Sessions and Awards. Dense, with no wasted header space. — [Apple Fitness](https://apps.apple.com/us/app/apple-fitness/id1208224953)
- Fitness+ plans (shot 5) use purple/orange gradient cards. Gradients appear only on editorial content, not on metrics. — [Apple Fitness](https://apps.apple.com/us/app/apple-fitness/id1208224953)

**Boostcamp** — [App Store](https://apps.apple.com/us/app/boostcamp-workout-tracker/id1529354455)
- Marketing: charcoal with white captions mixing bold and light weights. The UI is dark charcoal with a gold/yellow accent: Finish button, exercise names, filled check circles, Calculate button. — [Boostcamp](https://apps.apple.com/us/app/boostcamp-workout-tracker/id1529354455)

**Setgraph** — [App Store](https://apps.apple.com/us/app/setgraph-gym-workout-tracker/id1209781676)
- Marketing: black with huge bold SF captions, the key word in bright green ("Log sets with ease.", "Hit your next PR."). The UI is true black with a green accent, orange for weights and purple for 1RM. — [Setgraph](https://apps.apple.com/us/app/setgraph-gym-workout-tracker/id1209781676)
- Data viz: "COMPARED TO PREVIOUS" block with coloured vertical bars next to each stat ("2 Sets ▼1 (33.3%)", "1280 Volume ▲280 (28%)"); orange step chart of PRs (shot 5); green/red recovery body map (shot 3); a green calendar heatmap of training days (shot 9). — [Setgraph](https://apps.apple.com/us/app/setgraph-gym-workout-tracker/id1209781676)

**GymMaxx (ours)** — local previews `/home/user/body-intelligence/ios/Previews/`
- 01-home-top: status bar, then an otherwise empty band holding only two glass circle buttons (bell, avatar "S") at the right. Below that, a small tracked-caps date "MONDAY, NOVEMBER 30" and a two-line large bold "Good evening, Skyler". The first data (the score card) starts at about 30% of screen height. — local file `01-home-top.jpg`
- Home score card: a segmented ring in five colours (green, cyan, amber, violet, blue) with a coloured glow, "84 DAILY SCORE", a green "+6 vs avg" pill, five sub-scores each with its own colour underline (Training / Nutrition / Hydration / Supplements / Sleep), and a ✦ AI insight row. — local file `01-home-top.jpg`
- The glows are real code, not a rendering artefact. There are coloured `.shadow` glows in `Components/ScoreRing.swift:48` (radius 10, 0.55 opacity per arc), `Features/Train/TrainView.swift:94`, `Features/Home/HomeView.swift:210`, `Features/Eat/EatView.swift:101`, `Features/Profile/ProfileView.swift:108`, and `Features/Health/HealthView.swift:120,253,282`. — repo source (`/home/user/body-intelligence/ios/GymMaxx/`)
- Bottom chrome: a floating "Push Day · 6 lifts · 58 min ▶" mini-player bar sits above a floating glass tab bar (5 tabs). Together they cover roughly the bottom 13–15% and partly hide the streak tiles on first view. When scrolled (06–08), the tab bar collapses to a home button plus the mini-player, which is good. — local files `01`, `06`–`08`
- Scrolled states (06–08): content scrolls under the status bar and the floating bell/avatar buttons with no visible scroll-edge fade or blur. In 07 the "Today's Workout" heading reads "Tod 9:41 Workout" through the status bar. In 06 the AI insight text runs under the bell/avatar glass circles. — local files `06`, `07`, `08`
- Colour: cyan is the primary (buttons, chips, suggestions). Also used: mint/green, amber/orange, violet, coral/red-orange (calorie ring), blue and yellow (+ buttons on Eat). That is 5–7 distinct accents on Home and Eat. Background is a dark animated gradient (purple/teal, with an orange haze at the top of Eat). — local files `01`–`08`
- Type: SF large bold titles, tracked small-caps eyebrows ("PUSH · WEEK 4", "CALORIES LEFT"), and large light/regular numerals in tiles. — local files
- `04-health.jpg` shows the Nutrition screen while the Health tab is selected. This is the capture error the owner already noted; Health has no valid preview. — local file `04-health.jpg`

### Inferences
- Top-of-screen use, ranked from tightest to loosest. Hevy and Strong (compact nav, content at about 12%) and Apple Fitness (small title on the avatar row, rings card at about 15%) are tightest. Next come MacroFactor Workouts (compact display title, content at about 20%) and Fitbod/JEFIT, whose logging screens fill the top with exercise media. GymMaxx uses about 30% before any data on Home and about 22% on Train. Its large title also sits on its own row below a separate row of toolbar buttons, so two rows are spent where Apple Fitness uses one.
- Accent count: almost every top app uses one brand accent, plus green for "done" and sometimes yellow/amber for PRs. Apple Fitness adds ring colours only because the rings are its brand. GymMaxx's multi-colour palette is the biggest visual difference from the category.
- No leading lifting app shows in-app glow. Glow appears only in Gymverse's marketing phone frame and the Liftin' marketing gradient. GymMaxx's glows (ring, Resume button, avatar, Eat ring) are therefore off-category, and they match the owner's stated dislike.

### Gaps
- MacroFactor (the nutrition app, id1553503471) screenshots were downloaded but not reviewed; it is out of lifting scope.
- Gymverse shots 6–10, Motra shots 6–9 and Boostcamp shots 6–7 were not viewed.
- Light versus dark default is inferred from the screenshots. Several apps support both themes, and screenshots show only the theme the marketer chose.
- Exact type sizes and weights cannot be measured from marketing images that are scaled and sometimes tilted. Size relationships are approximate.

## Q2. The active workout / set-logging screen in detail

### Takeaway
Two layouts dominate. The first is a table logger: Strong, Hevy, MacroFactor Workouts, Boostcamp and Alpha. Its columns are SET | PREVIOUS | WEIGHT | REPS | ✓, previous values are shown as grey ghost text, completed rows are tinted, and a big checkmark sits at the right edge. The second is a focus-on-one-set logger: Fitbod, JEFIT, Setgraph and Ladder. It puts exercise media or large inputs at the top, then the set rows, then a big "Log Set" button.

The best ones pair the table with a custom numeric keypad (MacroFactor Workouts, Boostcamp's RPE pad, Setgraph's plate pad) and a visible rest timer. GymMaxx's logger is a set of inline steppers inside expandable cards: no Previous column, no keypad, no visible timer, no exercise media.

### Cited Findings
- **Strong** (shot 1, unframed full-screen capture). The workout is a sheet with a grabber. Top row: a timer icon button (left) and a solid green "Finish" (right). Then a large bold "Afternoon Workout ⋯", elapsed time "12:15" and a "Notes" placeholder. Exercise name "Deadlift" is blue with link and ⋯ buttons; a yellow note bar reads "Watch back rounding" with a pin icon. The table header is Set / Previous / kg / Reps / ✓. Previous values ("100 kg × 3") sit in grey pills. Weight and rep fields are light-grey boxes holding ghost placeholder values. A small orange "W" marker sits next to some previous values. The completed row is tinted light green with a filled green checkbox. Below the sets: full-width grey "+ Add Set", a blue-tinted "Add Exercises" and a red-tinted "Cancel Workout". — [Strong](https://apps.apple.com/us/app/strong-workout-tracker-gym-log/id464254577)
- **Strong** shots 3–5: exercise detail has a segmented control (About / History / Charts / Records) and two-frame line illustrations of the lift with working muscles in red. The warm-up calculator is a card overlay (Set / Formula / Warm-up with orange "W" badges). The rest timer is a modal with a large blue circular progress ring, "0:45" over "0:30", and "-30s / +30s / Skip" buttons. — [Strong](https://apps.apple.com/us/app/strong-workout-tracker-gym-log/id464254577)
- **Hevy** (shot 2, tilted). The header is "⌄ Log Workout" with a clock icon and a blue "Finish" button, then a stat strip: Time "1h 15min" (blue), Volume "6 800 kg", Sets "18". Each exercise has a small circular line-art thumbnail, a blue name ("Bench Press (Barbell)") and a ⋯ button, followed by a free-text note and a blue "⏱ Rest Timer: 1min 30s" link. Columns are SET / PREVIOUS / KG / REPS / ✓. Completed rows are filled light green with a green check, and previous values ("40kg × 7") are grey. A full-width grey "+ Add Set" ends each exercise. — [Hevy](https://apps.apple.com/us/app/hevy-workout-tracker-gym-log/id1458862350)
- **Hevy** exercise demo (shot 3): tabs Summary / History / How to / Leaderboard. A 3D-rendered anatomical man performs the squat on white, with the target muscles in red. "Primary: Quadriceps" sits above a blue progress chart with metric chips (Heaviest Weight / One Rep Max / Best…). The library (shot 9) uses the same small figure thumbnails in each row. Shot 9's caption advertises "LIBRARY WITH HQ VIDEOS". — [Hevy](https://apps.apple.com/us/app/hevy-workout-tracker-gym-log/id1458862350)
- **MacroFactor Workouts** (shot 3), the densest and most purpose-built logger seen. Top bar: ☰, elapsed "0:02:13", and a rest timer "⏱ 0:00" with a thin progress bar. Below it, a horizontal strip of square exercise thumbnails (illustrations on light backgrounds, current one underlined), then "Conventional Deadlift / Set 1 of 4". A chip row offers ✱ / Info / Warm Up / Swap / Note. Columns are Set / Previous ⇄ / Lb / Reps / ☐. Set numbers are in circles; Previous shows "175 lbs x 5" with "1 RIR" beneath. Values sit in grey rounded cells. The active cell has a white outline and a small red RIR badge, and checkboxes are square. Under the table is a row of coloured RIR dots (0, 1, 2, 3, 4, 5, 6+, ?). Below that, a custom dark numeric keypad: 1–9, 0 and ⌫, with side keys for keyboard, "RIR", "F", "P" and a white ✓ confirm key. — [MacroFactor Workouts](https://apps.apple.com/us/app/macrofactor-workouts-tracker/id6737156524)
- **MacroFactor Workouts** shot 7 (Workout Complete): front/back blue muscle maps, PR cards ("Volume Record", "1-RM Record"), "Workout Details" and a white "Done" button. — [MacroFactor Workouts](https://apps.apple.com/us/app/macrofactor-workouts-tracker/id6737156524)
- **Fitbod** (shot 4). The top 30% is a video/photo of the movement (woman squatting) with a circular ✕. The bold italic name "Back Squat" sits over the media with a "▶ How-To" pill. A chip row offers "⏱ 1:30 rest" / "History" / "Replace". Set rows have a status column (green check circle for done, numbered hexagon badges for pending) and two boxes per row, Reps and Weight (lb). The active row is outlined with floating labels and a "Bar + Plates" hint; future rows are dimmed. Then a red "+ Add Set", a grey "Log All Sets" pill and a red "Log Set" button. — [Fitbod](https://apps.apple.com/us/app/fitbod-workout-gym-planner/id1041517543)
- **Fitbod** exercise demo (shot 8): a full-width real-person video with alternate-angle thumbnails and a "1.0x" speed chip, then tabs Instructions / Target / Equipment. — [Fitbod](https://apps.apple.com/us/app/fitbod-workout-gym-planner/id1041517543)
- **JEFIT** (shot 1). The top quarter is an exercise video/photo with back, chart, swap and ⋯ icons and segmented progress dashes. Then the name and "1RM: 62.1" in blue, and columns Set / Lbs / Reps. The active row shows large blue underlined "50" / "12" with "Per Arm" and "Target 10-12" captions; other rows are grey with faint checks. A full-width blue "LOG SET" button sits at the bottom. Shot 5 is a full-screen video follow-along with a huge thin "00:60" timer. Shot 7's edit view uses W / 1 / 2 / F set-type badges (orange W, red F) with kgs / reps / rest columns. — [JEFIT](https://apps.apple.com/us/app/jefit-workout-plan-gym-tracker/id449810000)
- **Alpha Progression** (shot 3). A top strip of the workout's exercise photo thumbnails ends in a blue "+". Then "Squats •••" in blue, "Barbell ⇄ 8 reps ✎" and a "3 warm-up sets" pill. Columns are # / LB / REPS / 10RM, with edit glyphs. Row 1 shows grey pill cells (215 / 8 / 204.3) and a filled green check. The next set is highlighted as a blue band with a target icon (220 / 8 / 209). A "Yesterday · Legs" mini-table of the previous session sits beneath, with a timer button at the bottom centre. — [Alpha Progression](https://apps.apple.com/us/app/alpha-progression-gym-tracker/id1462277793)
- **Alpha Progression** exercise demo (shot 5): Info / Instructions / History tabs over a real-person video with a play button, then "Setup" and "Execution" bullet text. — [Alpha Progression](https://apps.apple.com/us/app/alpha-progression-gym-tracker/id1462277793)
- **Boostcamp** (shots 3 and 5). Toolbar: "Rest" (timer icon) and "Calc", a "⏸ 12:06" pill and a yellow "Finish". The numbered exercise title "2 Bench Press (Barbell) >" is in yellow, with program notes below. Columns are Set / Previous / Target / Lbs / Reps / ✓, where Target shows "10 lb x 5 +5 lb", "5-7 RPE" or "66% of 1RM". There are set-type badges (W yellow, D, F red), small RPE badges on rep cells, and yellow filled check circles. An input pad toggles Reps / RPE and shows RPE buttons labelled 6 Moderate … 10 Max Effort, plus Clear. — [Boostcamp](https://apps.apple.com/us/app/boostcamp-workout-tracker/id1529354455)
- **Setgraph** (shot 2). The nav row is "< Exercises / Bicep Curls / filter / ⋯", then segmented pills Sets / Analyze / 1RM and a "COMPARED TO PREVIOUS" stats block. Entry happens in a bottom sheet: "8 rep − +" and a large "145 lb" field; chips Label / Home / LB / Now / Prop; "Add note"; a wide green ✓ capsule. Last comes a plate pad of weight keys (2.5 / 5 / 10 / 25 / 45 / 100) with count badges. Shot 7 shows a lock-screen Live Activity rest timer ("4:13", "Next Set 0:23") with stop, pause and skip controls. — [Setgraph](https://apps.apple.com/us/app/setgraph-gym-workout-tracker/id1209781676)
- **Liftin'** (shot 4). Header: back button, a history / edit / ⋯ capsule, and a circular colourful illustration with "Bench Press / Chest - Barbell". Set rows read "SET 1  5 × 300 lbs  127.5 lbs / side", with a pink rep-count circle on the left and a mini coloured-plate barbell icon on the right. A large pink tap ring is shown, and a dark capsule rest timer at the bottom reads "0:30 / 1:30 ✕" in big pink digits. — [Liftin'](https://apps.apple.com/us/app/liftin-gym-workout-tracker/id1445041669)
- **Ladder** (shot 7) is a follow-along, not a table. A full-bleed coach video fills the screen, with an overlay of "42:30 • 76% • ❤ 94" and segment progress at the top. At the bottom, a semi-circular lime/yellow tick gauge counts down "0:28", flanked by "10 reps" and "25 lbs". A bottom card shows "Goblet Squat — 2 of 3" with a check circle. — [Ladder](https://apps.apple.com/us/app/ladder-strength-training-plans/id1502936453)
- **Gymverse** (shot 5). Header: "Exercise 1/7" pill and ✕, then a photo thumbnail, name and "CHEST" tag, and a mini "Max Weight Lifted" yellow area chart. A bright yellow "Suggested" card shows "70 lb (Last 65)" and "10 reps (Last 10)" with a "Did It" column and "🏆 Hit 70 lb for a new PR!". A prompt asks "How many more reps could you do?" with 0 / 1 / 2 / 3+ buttons. Later sets are listed as "Suggested 70 lb (65) 8-10 reps (10) ▶". — [Gymverse](https://apps.apple.com/us/app/gymverse-gym-workout-planner/id1048454034)
- **Motra** (shots 2 and 5). The header is "⌄ 00:45:12 ⋯". Exercises are white cards with a thumbnail and a green dash per completed set. The expanded card shows Set / Rest ⌄ / Reps / Lbs with a green left bar on completed rows, "+ Add Set" and a chart button. An AI weight bump appears as a purple floating chip ("+ 120 → 125 Lbs"). — [Motra](https://apps.apple.com/us/app/motra-ai-workout-fitness-coach/id1548577496)
- **GymMaxx** (02-train plus source). The Train screen has a hero "Push Day" card with a "2 of 20" ring and a large cyan glowing "Resume Workout" button. Below it, "Lifts" cards show a completion ring (2/4), name, "4 × 6 · Last 225 lb · ✦ 230 lb" and a chevron. Expanding a card (`TrainView.swift` `ExerciseCard`/`SetRow`) shows Set / Reps / Weight rows. Each value uses a −/+ `ValueStepper` with 28×36 pt buttons and a 9 pt "prev N" hint, and each row ends in a 40×40 check (trophy when it is a PR). There are no exercise thumbnails or demos, no Previous column, no numeric keypad, and no rest timer or elapsed time in the previews. — local `02-train.jpg`; `/home/user/body-intelligence/ios/GymMaxx/Features/Train/TrainView.swift` lines 143–316

### Inferences
- Common anatomy of the best loggers: a top band holding elapsed time, rest timer and Finish (Strong, Hevy, MacroFactor Workouts, Boostcamp); a Previous column in grey; values pre-filled as ghost text so a set takes one tap on ✓; completed rows tinted green; and "+ Add Set" as a full-width low-emphasis bar. GymMaxx has the ✓ and the row tint, and nothing else from that list.
- Exercise demos fall into three styles. Clean illustrations on light backgrounds (Hevy 3D figure, Strong line art, MacroFactor Workouts thumbnails) look the most premium and consistent. Real-person video/photos (Fitbod, JEFIT, Alpha, Gymverse) are richer but visually heavier. Playful vector art (Liftin') is distinctive but less "serious". GymMaxx has none, so its Lifts list reads as text-only next to every competitor.
- GymMaxx's −/+ steppers are smaller than Apple's 44 pt minimum hit target, which matters for sweaty thumbs mid-set. The 9 pt hints are below comfortable reading size at arm's length. Competitors use tall cells or a large keypad.

### Gaps
- None of the screenshots show the system keyboard versus custom keypad behaviour, haptics, or how the rest timer starts. Only MacroFactor Workouts, Boostcamp and Setgraph show their entry pads.
- No GymMaxx screenshot exists of an expanded exercise or an in-progress workout. My description comes from source code, not a rendered image.

## Q3. Which apps look most premium, which look dated, and why

### Takeaway
MacroFactor Workouts, Apple Fitness, Fitbod and Ladder look the most premium. Each is disciplined: one accent, strong display type, black surfaces, and imagery or data as the hero. Hevy and Strong look clean but plain and utilitarian. Strong's marketing and JEFIT look the most dated or busy, and Gymverse and Liftin' read as gamified or loud.

### Cited Findings
- MacroFactor Workouts pairs pure black screenshots and app UI with a single heavy extended display face and functional-only colour (RIR dots, blue muscle map). Its logging screen is information-dense but ordered. — [MacroFactor Workouts](https://apps.apple.com/us/app/macrofactor-workouts-tracker/id6737156524)
- Apple Fitness uses true black, one volt accent, a floating capsule tab bar, and a compact header so cards start high on the screen. — [Apple Fitness](https://apps.apple.com/us/app/apple-fitness/id1208224953)
- Fitbod uses near-black surfaces, one coral accent, bold italic display type, real exercise video in the logger, and an Editor's Choice badge. — [Fitbod](https://apps.apple.com/us/app/fitbod-workout-gym-planner/id1041517543)
- Ladder uses high-production coach photography, one neon accent, heavy extended caps, and App of the Year 2025 Finalist plus press awards. — [Ladder](https://apps.apple.com/us/app/ladder-strength-training-plans/id1502936453)
- Strong's marketing uses iPhone X notched frames and an iOS 14-era home-screen wallpaper (shot 7), and its in-app look is a basic light table. — [Strong](https://apps.apple.com/us/app/strong-workout-tracker-gym-log/id464254577)
- JEFIT's light UI packs many small grey labels, category icon grids and mixed photo cards. — [JEFIT](https://apps.apple.com/us/app/jefit-workout-plan-gym-tracker/id449810000)
- Gymverse has violet glow frames, a saturated yellow "Suggested" card, and star levels and rankings. — [Gymverse](https://apps.apple.com/us/app/gymverse-gym-workout-planner/id1048454034)
- Liftin' has hot-pink slanted caption blocks and cartoon illustrations. — [Liftin'](https://apps.apple.com/us/app/liftin-gym-workout-tracker/id1445041669)

### Inferences
- "Premium" in this category comes from restraint (one accent, black or white surfaces, no glow) plus one strong signature: Fitbod's italic display face, MacroFactor's extended caps, Ladder's photography, Apple's rings. GymMaxx's frosted cards and Liquid Glass chrome already fit the iOS 26 aesthetic that Apple Fitness shows. What undercuts it is the many-colour palette, the glows and the animated gradient, not the glass.
- Strong's and Hevy's continued 4.9 ratings with plain visuals suggest that logging speed and clarity matter more to lifters than decoration. That is an inference from ratings, not a measured finding.
- Apple Fitness's 2.9 rating on the App Store probably reflects things other than its visual design, such as Fitness+ subscription complaints. I did not verify this.

### Gaps
- Screenshots are curated. Real-world polish (animation, consistency across all screens) cannot be judged here.

## Q4. Patterns the best share that GymMaxx lacks, and what GymMaxx already does as well or better

### Takeaway
GymMaxx lacks the category's core logging conventions: a dedicated full-screen workout session with a timer band, a Previous column, keypad entry, a rest timer, and exercise imagery. It also lacks visual restraint. It already matches or beats the field on Liquid Glass chrome, the persistent "current workout" mini-player, AI suggestion surfacing and cross-domain (nutrition and health) integration.

### Cited Findings
Patterns the best apps share that GymMaxx lacks:
- A dedicated workout screen or sheet with a top band of elapsed time, rest timer and Finish: Strong shot 1; Hevy shot 2; MacroFactor Workouts shot 3; Boostcamp shot 3. — [Strong](https://apps.apple.com/us/app/strong-workout-tracker-gym-log/id464254577); [Hevy](https://apps.apple.com/us/app/hevy-workout-tracker-gym-log/id1458862350); [MacroFactor Workouts](https://apps.apple.com/us/app/macrofactor-workouts-tracker/id6737156524); [Boostcamp](https://apps.apple.com/us/app/boostcamp-workout-tracker/id1529354455)
- A Previous column with grey ghost values: Strong, Hevy, MacroFactor Workouts and Boostcamp; Alpha shows a "Yesterday" mini-table instead. — same sources as above, plus [Alpha Progression](https://apps.apple.com/us/app/alpha-progression-gym-tracker/id1462277793)
- Exercise thumbnails in every list row and in the logger: Hevy, Fitbod, Alpha, MacroFactor Workouts, Motra, Gymverse, Liftin'. — see the Q2 sources
- A custom entry pad (numeric, RPE or plates): MacroFactor Workouts, Boostcamp, Setgraph. — see the Q2 sources
- A visible rest timer, sometimes as a Live Activity: Strong modal ring; Liftin' bottom capsule; Setgraph lock-screen Live Activity. — [Strong](https://apps.apple.com/us/app/strong-workout-tracker-gym-log/id464254577); [Liftin'](https://apps.apple.com/us/app/liftin-gym-workout-tracker/id1445041669); [Setgraph](https://apps.apple.com/us/app/setgraph-gym-workout-tracker/id1209781676)
- A single accent colour, with green for done — every top app (see Q1).
- Muscle maps (front/back body) for targets and recovery: Fitbod, MacroFactor Workouts, JEFIT, Setgraph, Alpha. — see the Q1 sources
- Set-type badges (W, D, F): Strong, JEFIT, Boostcamp. — see the Q2 sources

What GymMaxx already does as well or better:
- iOS 26 Liquid Glass floating tab bar, plus a tab bar that collapses on scroll into a compact home button and a "Push Day ▶" accessory. Only Apple Fitness's screenshots show comparably current tab-bar chrome; Hevy, Strong and JEFIT use classic flat tab bars. — local `06`–`08`; [Apple Fitness](https://apps.apple.com/us/app/apple-fitness/id1208224953)
- A persistent current-workout mini-player on every tab. No competitor screenshot shows this. — local `01`–`05`
- Inline AI suggestion per lift ("Last 225 lb · ✦ 230 lb"). Comparable to Motra's purple "120 → 125 Lbs" chip and Gymverse's Suggested card, and subtler than both. — local `02-train.jpg`; [Motra](https://apps.apple.com/us/app/motra-ai-workout-fitness-coach/id1548577496); [Gymverse](https://apps.apple.com/us/app/gymverse-gym-workout-planner/id1048454034)
- Per-exercise completion rings in the Lifts list (2/4, 0/3) give at-a-glance progress. Motra's green dashes and Fitbod's hex badges are similar. — local `02-train.jpg`
- PR chips and a trophy check for PR sets, comparable to Strong's records and Gymverse's PR banner. — local `02-train.jpg`; `TrainView.swift`
- Cross-domain dashboard (training, nutrition, hydration, supplements, sleep). Among the lifting apps only Ladder (Nutrition tab) comes close. — local `01-home-top.jpg`; [Ladder](https://apps.apple.com/us/app/ladder-strength-training-plans/id1502936453)

### Inferences
- GymMaxx's frosted-glass cards on a dark background are no worse than Fitbod's or Alpha's dark cards. Restraint is the gap, not the material.
- The most important functional gap is the workout session itself. Users judge Strong and Hevy by it, and GymMaxx currently relies on small inline steppers inside a dashboard-style list.

### Gaps
- No competitor screenshot shows a home dashboard that combines a composite "daily score" with lifting. There is no direct reference for how a premium lifting app would style one. Apple Fitness's rings card is the closest analogue.

## Q5. Prioritised visual and layout changes for GymMaxx

### Takeaway
In priority order: (1) build a proper full-screen workout logger modelled on Strong, Hevy and MacroFactor Workouts; (2) reclaim the top of every screen; (3) remove all coloured glows; (4) cut down to one accent plus semantic colours; (5) add exercise thumbnails; (6) fix scroll-edge legibility, type minimums and density.

### Cited Findings (the evidence each change rests on)
1. **Dedicated logging screen** (highest impact). Use a full-screen cover or sheet, as Strong does with its grabber sheet and Hevy with "⌄ Log Workout". Build it from the following:
   - A top band: elapsed timer, rest-timer chip with a thin progress bar, and a solid "Finish" button, as in MacroFactor Workouts and Boostcamp.
   - Optionally, a horizontal strip of exercise thumbnails for jumping between exercises (MacroFactor Workouts, Alpha).
   - Exercise name, ⋯ menu, and a chip row of Info / Warm-up / Swap / Note / Rest.
   - A table with SET | PREVIOUS | LB | REPS | ✓ columns. Rows should be at least 44 pt tall. Previous values appear in grey; weight and reps are pre-filled as ghost values (with the AI suggestion shown as the ghost weight) so one tap on ✓ logs the set. A completed row turns a soft green with a filled green check.
   - A full-width low-emphasis "+ Add Set".
   - Tapping a cell opens a custom keypad: 0–9, ⌫, ±2.5 / ±5 steps, an RPE/RIR row, and a confirm key, as in MacroFactor Workouts, Setgraph and Boostcamp.
   - Ticking a set auto-starts the rest timer, shown in-app and as a Live Activity (Setgraph shot 7, Strong shot 5).
   - Keep the existing completion ring and PR trophy.
   — [Strong](https://apps.apple.com/us/app/strong-workout-tracker-gym-log/id464254577); [Hevy](https://apps.apple.com/us/app/hevy-workout-tracker-gym-log/id1458862350); [MacroFactor Workouts](https://apps.apple.com/us/app/macrofactor-workouts-tracker/id6737156524); [Boostcamp](https://apps.apple.com/us/app/boostcamp-workout-tracker/id1529354455); [Setgraph](https://apps.apple.com/us/app/setgraph-gym-workout-tracker/id1209781676)
2. **Reclaim the top 20%.**
   - On Home, put the avatar and bell on the same row as a compact title, as Apple Fitness does with "Summary / Monday, Sep 9" and the avatar on one line. Shrink "Good evening, Skyler" to one line or move it into a subtitle, so the score card starts at about 15% height instead of about 30%.
   - On Train, Eat and Profile, put the "+", scan and gear buttons in the large-title row (the standard toolbar placement) instead of a separate row above it. That saves roughly one row (about 50–60 pt) per screen.
   - Alternatively, start Train with the session card directly under a compact title, as Hevy does with "Workout" → Quick Start.
   — [Apple Fitness](https://apps.apple.com/us/app/apple-fitness/id1208224953); [Hevy](https://apps.apple.com/us/app/hevy-workout-tracker-gym-log/id1458862350); local `01`, `02`, `03`, `05`
3. **Remove the glows.**
   - Delete the coloured `.shadow` calls in `ScoreRing.swift:48`, `TrainView.swift:94`, `HomeView.swift:210`, `EatView.swift:101`, `ProfileView.swift:108` and `HealthView.swift:120,253,282`.
   - Render rings as flat strokes on a faint track, as Apple's Activity Rings card and MacroFactor's thin-stroke rings do.
   - Make "Resume/Start Workout" a solid flat fill with no shadow (Hevy's blue "Start Routine", Boostcamp's yellow "Finish", Apple's lime "Let's Go").
   - Calm the animated background gradient, or replace it with near-black or system grouped background. No top app shows a moving or coloured background behind data.
   — [Apple Fitness](https://apps.apple.com/us/app/apple-fitness/id1208224953); [MacroFactor Workouts](https://apps.apple.com/us/app/macrofactor-workouts-tracker/id6737156524); [Hevy](https://apps.apple.com/us/app/hevy-workout-tracker-gym-log/id1458862350)
4. **Colour restraint.**
   - Choose one brand accent (cyan already serves as primary). Use green only for done/positive, amber only for PR, and red only for destructive or over-budget states.
   - Render the five sub-score underlines, the stat tiles (Steps, Water, Weight, Active) and the macro bars in neutral white/grey, or in tints of the one accent. Avoid five different hues.
   - Consider a single-hue score ring, or keep segments but at lower saturation without glow.
   - Apple Fitness is the one precedent for multi-colour rings, and it limits them to that one hero element.
   — Q1 accent findings; [Apple Fitness](https://apps.apple.com/us/app/apple-fitness/id1208224953)
5. **Exercise imagery.**
   - Add a small square thumbnail to every lift row and to the logger header, using one consistent illustration style. Hevy's anatomical figures and MacroFactor's light-background illustrations look most premium; real-person photos (Fitbod, Alpha) look heavier.
   - Add an exercise detail sheet with demo media plus About / History / Charts / Records tabs (Strong, Hevy).
   — [Hevy](https://apps.apple.com/us/app/hevy-workout-tracker-gym-log/id1458862350); [Strong](https://apps.apple.com/us/app/strong-workout-tracker-gym-log/id464254577); [MacroFactor Workouts](https://apps.apple.com/us/app/macrofactor-workouts-tracker/id6737156524)
6. **Scroll-edge, type and density fixes.**
   - Content must not show legibly through the status bar or under the floating bell/avatar ("Tod 9:41 Workout" in `07`). Use real navigation toolbars so the system scroll-edge effect applies, or add a top scroll-edge fade.
   - Raise the 9 pt stepper hints and unit labels to at least 11–12 pt.
   - Make stepper and keypad targets at least 44 pt.
   - Tighten card padding so the Train list shows 5–6 lifts per screen instead of 3. Strong and Hevy show five sets plus controls per screen.
   - Make the bottom mini-player and tab bar not cover the first fold's content (`01` streak tiles), or make the mini-player appear only during an active session.
   - Fix `04-health.jpg` to capture the real Health screen.
   — local `01`, `02`, `04`, `07`; `TrainView.swift` `ValueStepper`; [Strong](https://apps.apple.com/us/app/strong-workout-tracker-gym-log/id464254577)
7. **Typography signature** (lower priority).
   - Use one confident display treatment for hero numbers and titles: Fitbod's bold italic, MacroFactor's heavy extended caps, or SF Pro Expanded/Black for numerals.
   - Keep the tracked caps eyebrows (MacroFactor uses the same pattern).
   - Use monospaced bold digits in the logger table.
   — [Fitbod](https://apps.apple.com/us/app/fitbod-workout-gym-planner/id1041517543); [MacroFactor Workouts](https://apps.apple.com/us/app/macrofactor-workouts-tracker/id6737156524)
8. **App Store screenshots** (when GymMaxx ships its own).
   - The category standard is a short heavy caption (2–4 words) above a framed phone, a single brand accent, and the logging screen in the first one or two slots: Hevy, Strong, Setgraph, MacroFactor Workouts.
   - Laurels and award badges are common in shot 1.
   — Q1 sources

### Inferences
- If only two things change, they should be the logger (item 1) and the glow and colour clean-up (items 3–4). Those address the owner's priority (logging) and both dislikes (glow; with item 2, dead top space).
- The Liquid Glass chrome and mini-player should be kept. They are GymMaxx's clearest visual advantage over Hevy, Strong and JEFIT.

### Gaps
- The impact of these changes on usability has not been tested with users.
- The 44 pt and 11 pt minimums are Apple Human Interface Guidelines conventions I am recalling, not something I fetched in this session.
