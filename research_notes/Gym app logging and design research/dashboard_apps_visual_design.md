# Visual and interaction design of top health/fitness dashboard and nutrition iPhone apps, with lessons for GymMaxx's Home, Eat, Health and Profile screens

Method: on 2026-11-30, US App Store product pages were fetched with `curl` from apps.apple.com. The iPhone screenshot list was read from each page's embedded `serialized-server-data` JSON (the iPhone 6.5"/6.9" media shelf). Up to 10 screenshots per app were downloaded from is1-ssl.mzstatic.com at 460x996, plus 1290x2796 for key home screens. They were tiled into contact sheets with PIL and viewed. Release notes were read from the same JSON's version-history entries. All images are in `/tmp/claude-0/-home-user-body-intelligence/66d1fb94-14a7-561d-b850-7961caf34e5c/scratchpad/appstore/<app>/` (not in the repo).

**Comparison sheet** (Oura Today, WHOOP Home, Bevel Home, Apple Health Summary, cropped from their App Store screenshots): `/tmp/claude-0/-home-user-body-intelligence/66d1fb94-14a7-561d-b850-7961caf34e5c/scratchpad/appstore/best-dashboard-apps.jpg`. Further sheets are in `.../appstore/_sheets/`:
- `homes2.jpg`: Gentler Streak Health tab, Cal AI home, MyFitnessPal Today, MacroFactor food logger.
- `detail.jpg`: Athlytic Recovery, Bevel Recovery, Apple Health Sleep Score, Apple Fitness Summary.

App Store pages viewed (all 2026-11-30, US storefront):
- WHOOP: https://apps.apple.com/us/app/whoop/id933944389 (v5.81.0)
- Bevel: https://apps.apple.com/us/app/bevel-ai-health-coach/id6456176249 (v3.3.2)
- Oura: https://apps.apple.com/us/app/oura/id1043837948 (v7.33.0)
- Athlytic: https://apps.apple.com/us/app/athlytic-fitness-recovery/id1543571755 (v27.1)
- Gentler Streak: https://apps.apple.com/us/app/gentler-streak-workout-tracker/id1576857102 (v6.0.2)
- Apple Fitness: https://apps.apple.com/us/app/apple-fitness/id1208224953
- Apple Health: https://apps.apple.com/us/app/apple-health/id1242545199
- MacroFactor: https://apps.apple.com/us/app/macrofactor-macro-tracker/id1553503471 (v5.8.13)
- Cronometer: https://apps.apple.com/us/app/cronometer-calorie-counter/id1145935738 (v4.60.7)
- MyFitnessPal: https://apps.apple.com/us/app/myfitnesspal-calorie-counter/id341232718 (v26.46.0)
- Cal AI: https://apps.apple.com/us/app/cal-ai-calorie-tracker/id6480417616 (v26.46.1)
- Strava: https://apps.apple.com/us/app/strava-run-bike-walk/id426826309 (v491.0.0)

Every page and image download worked. The apps.apple.com search page is rendered client-side, so it returned no IDs; IDs came from known values and web search. Pages that could not be reached: docs.bevel.health and www.apple.com newsroom (blocked by the network allowlist), and Apple's "Adopting Liquid Glass" developer documentation (the fetch returned only the page title).

GymMaxx's own screens: `/home/user/body-intelligence/ios/Previews/01-home-top.jpg`, `03-eat.jpg`, `05-profile.jpg`, `06/07/08-home-scroll-*.jpg`, and `02-train.jpg` for reference. `04-health.jpg` actually shows the Eat screen, so the Health tab could not be assessed.

---

## Q1. Per-app anatomy: top 20% of the home screen, hero score, colour, glow, theme, cards, type and density

### Takeaway
The best dashboards put **data** in the top 20% of the screen, not a greeting:
- Oura and WHOOP show a row of 3–4 score circles directly under a slim header.
- Cal AI and MyFitnessPal show a week/date strip, then the calorie hero.
- Bevel and Apple Health spend only one or two compact lines on date/greeting/title before content starts.

They use 1–3 meaningful accent colours, flat (non-glowing) progress rings or gauges, and one big number paired with a word or sentence. Oura's photo/landscape hero and Apple Health's soft gradient header are the only "atmospheric" effects, and neither glows.

### Cited Findings

**Oura (Today, "Home view – Morning" screenshot)** — [App Store](https://apps.apple.com/us/app/oura/id1043837948)
- **Top 20%:** a slim header with a hamburger icon (left), a centred ŌURA wordmark, and a capsule holding share and target icons (right). Directly beneath is a horizontally scrolling row of circular score chips: 88 Readiness, 84 Sleep, 91 Activity, 6 Cycle day, and a cut-off "He…" that signals more. There is no greeting.
- **Hero:** a thin white arc gauge with a 0–100 scale and tick marks, over a full-bleed mountain photograph. Under it sit a large "88", the small caps label "READINESS", a large **serif** headline "Go get 'em!", a two-line body sentence ("A great night's sleep can boost your readiness. If there are any challenging tasks on your to-do list, today could be the day to tackle them!") and a "Learn more" capsule button. A "Sleep" card peeks at the bottom as a scroll cue.
- **Colour:** almost monochrome. The UI is white on photo or dark grey, with a small gold crown icon for "optimal" chips. On Vitals, status words are coloured ("Optimal", "Good"). On My Health, small caps labels use "NEEDS CARE" in orange and "THRIVING" in blue.
- **Type:** a serif display face for verdict headlines ("Go get 'em!", "Almost there", "Rising heart health, with a dip in stress management") with sans-serif for everything else. Numbers are light-weight.
- **Glow:** none. The background is a photo (Today) or near-black with a subtle hue tint (Vitals, Sleep, Daytime Stress).
- **Cards:** dark grey rounded tiles in a 2-column grid (Readiness Score 88 / Symptom Radar "No signs"; Sleep Score 84 / Body Clock "Aligned"). Each tile has a title, a status word in accent colour, and the value bottom-left.
- **Density:** low on Today, medium on Vitals.

**WHOOP (Home, inside screenshot 1 "Better health starts with WHOOP")** — [App Store](https://apps.apple.com/us/app/whoop/id933944389)
- **Top 20%:** a row with the avatar, a flame count "355", a "‹ TODAY ›" date pager in a dark capsule, and the strap battery "65%". Below it is the WHOOP wordmark and **three equal rings**: 80% SLEEP (slate blue), 85% RECOVERY (bright green), 14.2 STRAIN (blue). Each ring has a "›" chevron under its label, signalling a drill-down.
- Then comes an "Optimal Health" text card ("Take advantage of your green Recovery by meeting your Strain target of 15.5…") with a checkmark/"2" badge, two tiles (HEALTH MONITOR "WITHIN RANGE 5/5 Metrics"; STRESS MONITOR "1.5 MEDIUM"), and "My Day" with "+" and "Daily Outlook".
- **Detail pages** (Sleep/Recovery/Strain) share one template:
  - a "TODAY" header with back and info buttons;
  - one large ring with "WHOOP 85% RECOVERY";
  - a table of 4 contributor rows (icon, small caps label, value, up/down arrow), with "Today vs. prior 30 days" as the legend;
  - an outlined text card with a plain-language sentence and a link ("BREAK DOWN MY RECOVERY →").
- **Colour:** dark slate-gradient background; each pillar has one hue (sleep slate blue, recovery green, strain blue). Recovery green is a traffic-light state colour (green/yellow/red is WHOOP's well-known scheme; only green is visible here).
- **Glow:** the Healthspan screen's particle sphere is the one decorative effect. The rings are flat.
- **Type:** small caps, letter-spaced labels everywhere (SLEEP PERFORMANCE, HEART RATE VARIABILITY), large bold numerals with a smaller "%".

**Bevel (Home, screenshot 1; Recovery, screenshot 6)** — [App Store](https://apps.apple.com/us/app/bevel-ai-health-coach/id6456176249)
- **Top 20%:** a small grey date "Thursday / Sep 10 ▾" (a date picker), then "Good afternoon, John!" in semibold title size (one line), then a grey line "New York, NY · ☀ 72°F". Round buttons sit top right. Three rings follow immediately: Strain 65% (orange, partly hatched), Recovery 60% (yellow-green), Sleep 75% (lavender-blue).
- **Below:** a white coaching card "Make room for rest 🌿" (3–4 lines, timestamp "12:20 PM", circular → button), then "Stress & Energy" with a "Today's stress" card ("50 Highest · 24 Lowest…"). A floating bottom bar includes an "Ask Bevel anything" field.
- **Recovery detail:**
  - a watercolour-landscape illustration header with a large white ring "41% Recovered" (yellow-green arc);
  - two white tiles, "Resting HRV 31.3 ms ▼" and "Resting HR 59.2 bpm ▲", with orange triangle arrows;
  - a card "Time to take it easy" ("Your recovery is looking low today… Today might be a good day to scale back and prioritize rest.");
  - a "✦ View insights →" row, then "Recovery Timeline".
- **Theme:** light (white cards on a pale sky gradient). Sleep is dark navy.
- **Release notes 3.3.0–3.3.2 (Nov 23–26, 2026):** "Refreshed the Home dashboard with a new design, including dynamic backgrounds that reflect the current weather" and "Improved Bevel Intelligence messages to be more insightful and actionable, with clearer next steps for your day." — [App Store version history](https://apps.apple.com/us/app/bevel-ai-health-coach/id6456176249)

**Athlytic (Today, screenshot 1 is a tilted render; Recovery, screenshot 3)** — [App Store](https://apps.apple.com/us/app/athlytic-fitness-recovery/id1543571755)
- **Today:** a small green caps kicker "GREEN LIGHT, LET'S GO!" and a bold headline "Ready to push.", then a paragraph ("Good Morning! Perfect! Your Recovery is high, you slept 8 hours 27 minutes…"). Below is a 2x2 tile grid: RECOVERY 100% "Ready to Train", SLEEP 92% 8h 27m, EXERTION 0.5/10, ENERGY BURNED 770. Each tile has its value in its own hue (green, blue-violet, green, orange) and a thin bar.
- **Recovery detail:**
  - The whole screen background is tinted dark green (state colour).
  - A "Ready to Train" title, a huge green "100%", and a full-width green bar.
  - "WHAT'S DRIVING IT" over two tiles: HRV 44 ms "↑69% vs avg · avg 26 ms · sleep"; RHR 56 bpm "↓14% vs avg".
  - A sentence: "Both markers are favorable versus your 60-day baseline, so your body has absorbed recent training well."
  - Then "Recovery Calculated at: 9:54 AM", "Journal Insights" chips ("Magnesium", "Late Night Snack"), and "Recovery Trend" with a 7/30/60-day segmented control.
- **Exertion screen:** a "Go for it 0.5/10" target bar ("6.6–10.0 target") and a "RECOMMENDED FOR YOU" workout card with "Add to today"/"Customize" buttons.
- **Theme:** dark, dense, saturated green/blue/orange. It reads more "data-nerd" than premium.

**Gentler Streak (Health tab, screenshot 3; ADA 2024 Social Impact winner)** — [App Store](https://apps.apple.com/us/app/gentler-streak-workout-tracker/id1576857102)
- **Top 20%:** large title "Health" with a grey date "Today, 1 November". A glass capsule holds two icon buttons (calendar, filter), next to the avatar.
- **Hero:** the Yorhart mascot's giant smiling face on a soft sky-blue gradient. Below it: a bold headline "Today Feels Great", a body paragraph, a small "RESTED" tag, and an "✎ EDIT" chip. Then "Vitals — Measured during your sleep ›" with "51 bpm ✓ Normal" and a sparkline.
- **Steps screen:** one warm orange radial blob behind "15,423" in orange. It is a single-hue, soft glow, used once per screen.
- **Today screen (screenshot 1):** "Hi Katarina, / Great Effort Today" plus a paragraph, and a green "Activity Path" area chart.
- **Theme:** light, with orange brand accent and green for "in range".

**Apple Health (iOS 26 screenshots)** — [App Store](https://apps.apple.com/us/app/apple-health/id1242545199)
- **Top 20%:** the avatar alone at top right, then the large title "Summary" on a soft coral-to-lavender gradient that fades to white behind the first cards. "Pinned" and "Edit" come straight after. There is no empty band.
- **Cards:** white rounded cards. Each has a coloured category label with an SF Symbol (orange Activity, orange Steps, purple Sleep Score, red Heart Rate), a grey timestamp plus chevron at top right, the value bottom-left in large bold type with a small unit ("1,367 steps", "63 BPM"), and a tiny chart bottom-right.
- **Sleep Score detail:**
  - "High" as a big bold word with "94 points" under it, next to a 3-segment donut (blue/teal/coral).
  - Contributors listed as "Duration: 44/50 · Bedtime: 30/30 · Interruptions: 20/20" with matching dots.
  - A sentence: "Once you were asleep, you stayed asleep and that helped you score a 94."
  - Highlights in plain sentences: "Last night, you went to bed 31 minutes earlier than your average bedtime."

**Apple Fitness (Summary)** — [App Store](https://apps.apple.com/us/app/apple-fitness/id1208224953)
- Pure black background. Large title "Summary" with "Monday, Sep 9" under it and the avatar at right; content starts immediately.
- An "Activity Rings" card has rings in red/green/cyan, with each value printed in its ring's colour ("665/750 CAL", "72/30 MIN", "4/12 HRS"). Then 2-column tiles: Step Count "13,818" (purple), Step Distance "6.58MI" (cyan), Sessions "6.21MI" (lime), and Awards.
- Colour is strictly semantic: each metric owns one hue, and the hue is applied only to its numbers and glyphs, never to backgrounds. The single accent for selection and CTAs is lime.

**MacroFactor, Cal AI, MyFitnessPal, Cronometer:** see Q3.

**Strava** — [App Store](https://apps.apple.com/us/app/strava-run-bike-walk/id426826309)
- Dark UI with one brand accent (orange) for routes, charts, selected tab and "Save" CTAs.
- The Home is a social feed (header "Home" with search, chat and bell icons; post cards with photos and stats "Distance 6.75 mi · Time 57m 56s · Elevation 124 ft").
- The Progress screen has an orange area chart vs a blue prior period, and "Your progress at a glance: You've logged 12% more distance than in the previous time period."
- The screenshots show a full-width, edge-to-edge, non-floating tab bar (Home/Maps/Record/Groups/You).

### Inferences
- Pattern for the top of screen: **the top 20% is a summary strip, not a greeting.** Oura (4 score chips) and WHOOP (3 rings) put every pillar's score above the fold. Bevel and Apple Health keep the greeting/title to one line plus one meta line. A greeting that spends two lines of 34pt type, as GymMaxx's does, is the outlier.
- Hero pattern: **number + word/sentence**, never number alone. Oura pairs 88 with "Go get 'em!", Apple pairs 94 with "High", Athlytic pairs 100% with "Ready to Train", Gentler uses "Today Feels Great", and Bevel uses "Make room for rest".
- Rings in these apps are **single-hue and flat**. A ring encodes one quantity. When there are several pillars, the apps show several small rings or chips (Oura, WHOOP, Bevel, Cal AI), not one ring split into coloured segments. Apple's Sleep Score donut is the exception: it splits one score into its weighted parts, and it is small, flat and labelled with points.
- The only "glow-like" effects are single-hue and atmospheric (Gentler's orange blob, Oura's photo, Bevel's weather illustration). None uses neon outer glow on strokes.

### Gaps
- Exact pt sizes and weights cannot be measured from compressed marketing renders; they are relative judgements only.
- WHOOP's home is shown only as a small phone inside a composite marketing image, so details such as tab labels are low resolution. The current WHOOP app may differ.
- Bevel's new weather-background Home (v3.3.x, Nov 2026) is not shown in its screenshots, which date from Sep 2025 judging by the dates on screen. Its release notes on docs.bevel.health could not be fetched.

---

## Q2. Turning a score into a plain-language verdict and enabling drill-down

### Takeaway
Every leading app uses a three-tier structure:
1. **Score + one-word state** (High / Optimal / Ready to Train / Go get 'em!).
2. **"What's driving it"**: 2–4 contributor rows or tiles, each with a value, a delta against the personal baseline, and an arrow or status word.
3. **One or two sentences** that explain and recommend, ending in a link or CTA ("Break down my recovery →", "View insights", "Add to today").

Drill-down is tap-the-ring or tap-the-chip into a detail page that reuses this exact template.

### Cited Findings
- **WHOOP:** each pillar detail has the ring, then 4 contributor rows with "Today vs. prior 30 days" arrows, then a sentence card ("Your HRV is elevated while your RHR, Respiratory Rate, and Sleep Performance are all typical, resulting in a higher Recovery today.") ending "BREAK DOWN MY RECOVERY →". The home rings carry "›" chevrons. — [WHOOP App Store](https://apps.apple.com/us/app/whoop/id933944389)
- **Athlytic:** "Ready to Train 100%", "WHAT'S DRIVING IT", HRV/RHR tiles with "↑69% vs avg". Sentence: "Both markers are favorable versus your 60-day baseline, so your body has absorbed recent training well." The Exertion screen adds a recommendation card with "Add to today" and "Customize" actions. — [Athlytic App Store](https://apps.apple.com/us/app/athlytic-fitness-recovery/id1543571755)
- **Apple Health Sleep Score:** "High / 94 points", contributors as points out of max ("Duration: 44/50, Bedtime: 30/30, Interruptions: 20/20"), and the sentence "Once you were asleep, you stayed asleep and that helped you score a 94." — [Apple Health App Store](https://apps.apple.com/us/app/apple-health/id1242545199)
- **Oura:** the serif verdict "Go get 'em!" plus a sentence plus "Learn more" on Today. Vitals tiles pair the score with a coloured status word ("Readiness Score · Optimal · 88"). The Advisor chat answers "My readiness score over the last 7 days" with a 7-bar mini chart ("88 · Trending up"). — [Oura App Store](https://apps.apple.com/us/app/oura/id1043837948)
- **Bevel:** the Recovery detail headline is "Time to take it easy" with a baseline comparison ("Your resting HRV is 31.3 ms, which is way below your usual 56.8 ms."), then "View insights". — [Bevel App Store](https://apps.apple.com/us/app/bevel-ai-health-coach/id6456176249)
- **Gentler Streak:** "Today Feels Great" with an EDIT affordance. Version 6.0 (Nov 2026) adds "How I Feel" so that "Whenever your data doesn't reflect how you feel… rate your day from Off to Great… and if/when needed, your daily guidance will adapt." — [Gentler Streak App Store version history](https://apps.apple.com/us/app/gentler-streak-workout-tracker/id1576857102)
- **Gentler Streak's design philosophy:** "Statistics are just numbers. Without knowing how to interpret them, they are meaningless. We wanted to change that and focus on the humanity." It "presents it in simple, easy-to-understand charts." — [Apple Developer, Behind the Design: Gentler Streak](https://developer.apple.com/news/?id=3m0ht22s)
- **WHOOP's Journal Insights:** a ranked "Recovery Impact Analysis" list (HYDRATION +24%, 81%+ SLEEP PERFORMANCE +21%… CAT IN BEDROOM −1%), with green "helps" and orange "hurts" bars. **Athlytic** shows journal chips. Both link behaviours to the score. — [WHOOP](https://apps.apple.com/us/app/whoop/id933944389), [Athlytic](https://apps.apple.com/us/app/athlytic-fitness-recovery/id1543571755)

### Inferences
- GymMaxx's composite Daily Score (training, nutrition, hydration, supplements, sleep) maps directly onto the Apple Sleep Score template: "Good · 84" + "Training 92 · Nutrition 78 · Hydration 60 · Supplements 88 · Sleep 90" + one sentence naming the **weakest** contributor and the fix ("Hydration is lagging — 38 oz to go").
- The current GymMaxx insight ("320 cal under goal…") comments on nutrition while hydration is the lowest sub-score (60). The verdict sentence should be driven by the weakest pillar, or by the biggest win.
- Baseline deltas ("+6 vs avg") are already present. WHOOP and Athlytic place deltas on each contributor, not only on the total.

### Gaps
- No access to the apps' real interaction (tap targets, transitions). Drill-down behaviour is inferred from chevrons, back buttons and detail-screen templates in the screenshots.

---

## Q3. Food logging: showing calories/macros remaining and making adding food fast

### Takeaway
The best nutrition apps lead with **"X left"** (MyFitnessPal "1,098 left") or **"eaten / goal"** (Cal AI "1250/2500"), shown as a linear bar or a single flat ring, with three macros as small labelled bars or rings below.

Adding food is one tap from anywhere:
- a persistent "+" button beside the tab bar (Cal AI, MyFitnessPal, MacroFactor);
- a logger sheet that opens on **favourites, time-of-day picks and recents**, with **Barcode / AI photo / Describe (text or voice) / Quick Add** as big tiles;
- the search field at the **bottom** of the sheet (MacroFactor).

### Cited Findings
- **MyFitnessPal:**
  - "Today ▾" title with a streak "3 ⚡", then a week strip (S–S) with filled check circles for logged days.
  - Calories card: "976 cal / 2,074 … 1,098 left" with one blue linear bar.
  - Macros: "Carbs 125 g / 260 · Fat 32 g / 70 · Protein 47 g / 104" with teal, purple and orange bars.
  - Diary rows with blue "Log" pills; a floating tab bar (Today/Plan/Progress/Coach) plus a separate blue circular "+".
  - Other screenshots show Meal Scan (photo → itemised list "Avocado 240 cal, 1 avocado ✓" → "Log breakfast"), Barcode scan, and Voice logging ("Go for it! Talk when you're ready to log your meal."). — [MyFitnessPal App Store](https://apps.apple.com/us/app/myfitnesspal-calorie-counter/id341232718)
- **Cal AI:**
  - Logo plus a flame streak pill "15" at top; a week strip Sun–Sat with each day's circle ringed in a status colour.
  - Hero card: "1250/2500 Calories eaten" with a single black progress ring around a flame icon.
  - Three macro mini-cards ("75/150g Protein eaten", "138/275g Carbs eaten", "35/70g Fat eaten"), each with its own small ring in red, orange or blue. Page dots suggest more cards.
  - "Recently uploaded" photo rows ("Grilled Salmon · 550 Calories · 35g 40g 28g · 12:37pm").
  - A floating tab bar (Home/Progress/Groups/Profile) plus a black circular "+".
  - Camera modes: Scan Food / Barcode / Food Label. The result sheet shows "Calories 330", a P/C/F row, ingredients, and "Fix Results"/"Done".
  - Look: black on white, one neutral ring, colour only on macro icons. — [Cal AI App Store](https://apps.apple.com/us/app/cal-ai-calorie-tracker/id6480417616)
- **MacroFactor logger:**
  - Header chips: "× | 10 AM | 0 / 2014 | 🍴 | ↓". The meal time and running calorie count sit in the header.
  - Mode tabs: Scan / Search / AI / Quick Add / Library.
  - A "Favorites" row of food icons, each with "+" (Burger, Spaghetti, Sushi…), and "10 AM Picks" (time-of-day suggestions).
  - Four large pastel tiles: Barcode, AI, Describe, Quick Add.
  - A "Latest" list with compact macro notation "432 cal 44P 27F 0C · 215 g".
  - The **search field sits at the bottom**, with a black "Log Foods" button.
  - The food detail shows "Impact on Targets" as four small rings (31% Calories, 23% Protein, 36% Fat, 33% Carbs).
  - Program screens use stacked P/F/C daily bars (salmon/yellow/green). Its tab bar is Dashboard/Food Log/(+)/Strategy/More, with a centre black "+". — [MacroFactor App Store](https://apps.apple.com/us/app/macrofactor-macro-tracker/id1553503471)
- **Cronometer:**
  - "‹ Today ›" pager, then a "CONSUMED" block of four horizontal bars with percentages (Energy orange 88%, Protein green 102%, Net Carbs blue 69%, Fat purple 94%).
  - A diary grouped by meal (Breakfast, Lunch…) with timestamps.
  - Daily Report with "Highlighted Targets" micronutrient bars.
  - Release notes: 4.60.2/4.60.4 (Nov 2026) "Redesigned, customizable plus menu"; "Improved Photo Logging, including photo previews in the diary"; 4.60.7 (Nov 30, 2026) "Cronometer now respects your device's Reduce Transparency accessibility setting." — [Cronometer App Store](https://apps.apple.com/us/app/cronometer-calorie-counter/id1145935738)
- **Bevel nutrition:**
  - A "— g left" macro header.
  - "Nutritional Details" as three dot-matrix blocks (26% Fat, 42% Carbs, 32% Protein in blue, orange and pink).
  - "-257 kcal Net energy" on a gradient scale from -500 to 500.
  - "Quality Contributors" (Vegetables +7, Whole grains +5). — [Bevel App Store](https://apps.apple.com/us/app/bevel-ai-health-coach/id6456176249)

### Inferences
- The fastest-logging pattern combines four things: a persistent "+" next to the tab bar; a logger sheet whose first screen already holds 5–10 one-tap items (favourites, time-of-day picks, recents); input-mode tiles; and bottom search.
- GymMaxx's Eat screen has a search bar at the top and a scan icon, but no visible recents/favourites, barcode, photo or quick-add tiles above the fold. Its "Suggested for you" cards are half hidden by the mini-player.
- **"Left" framing:** MyFitnessPal shows "1,098 left" in grey beside the eaten/goal number. GymMaxx's "1,250 KCAL LEFT" is good. Its Budget/Food/Burned legend uses three warm dots (orange, yellow, green) that don't map to anything else, which is noise.
- The macro colours across GymMaxx (protein cyan, carbs orange, fat purple) collide with the Daily Score colours (Training cyan, Nutrition orange, Supplements purple). In the top apps a hue means one thing per screen.

### Gaps
- Actual tap counts to log a food could not be measured from static screenshots.
- No screenshots show these nutrition apps' native search results pages.

---

## Q4. iOS 26 Liquid Glass adoption

### Takeaway
Liquid Glass shows up mainly as the **floating capsule tab bar with a selected-tab pill**, often paired with a **separate circular action button** (+ / AI / brand), and as **glass capsules grouping toolbar buttons** at top right. Content cards in these apps are opaque or solid-tinted, not glass.

Adoption that the screenshots support:
- Oura, Apple Health, Apple Fitness, Gentler Streak and Athlytic clearly use it.
- Cal AI, MyFitnessPal, MacroFactor and Bevel show the floating-bar-plus-separate-button layout, but whether it is real glass cannot be confirmed.
- Strava's screenshots still show a classic full-width bar.

### Cited Findings
- **Oura:**
  - A floating translucent capsule tab bar (Today / Vitals / My Health) with the selected tab in a lighter pill, plus a separate translucent circular "+✦" button to its right.
  - A translucent capsule grouping share and settings icons at top right.
  - The landscape photo shows through these bars. — [Oura App Store](https://apps.apple.com/us/app/oura/id1043837948)
- **Apple Health:** a floating capsule tab bar (Summary / Sharing / Browse) with a selected-pill highlight over scrolling content. Apple Fitness has the same with four tabs and a lime selection tint. — [Apple Health](https://apps.apple.com/us/app/apple-health/id1242545199), [Apple Fitness](https://apps.apple.com/us/app/apple-fitness/id1208224953)
- **Gentler Streak:**
  - A floating capsule tab bar (Today / Health / Workouts / Insights) with an orange selected-pill highlight.
  - A translucent capsule grouping the calendar and filter buttons beside the avatar.
  - Release notes 5.13–5.13.3 (Sep–Oct 2026): "Refreshed Icons & Liquid Glass — New season comes with new trends." — [Gentler Streak App Store version history](https://apps.apple.com/us/app/gentler-streak-workout-tracker/id1576857102)
- **Athlytic:** a floating capsule tab bar (Today/Trends/Workouts/Journal/More) with the selected tab in a lighter pill over the green-tinted Recovery screen. — [Athlytic App Store](https://apps.apple.com/us/app/athlytic-fitness-recovery/id1543571755)
- **Cal AI and MyFitnessPal:** a floating rounded tab bar plus a separate circular "+" (black for Cal AI, blue for MyFitnessPal). In the screenshots the Cal AI bar looks near-opaque white. — [Cal AI](https://apps.apple.com/us/app/cal-ai-calorie-tracker/id6480417616), [MyFitnessPal](https://apps.apple.com/us/app/myfitnesspal-calorie-counter/id341232718)
- **WHOOP:** the small home render shows a dark floating bar (Community, More) with a separate circular "W" button at the right. — [WHOOP App Store](https://apps.apple.com/us/app/whoop/id933944389)
- **Bevel:** a US App Store review on its page complains that Bevel "took out the Liquid Glass look and made the UI for the chats boring and flat". This is a user's opinion, not a release note. — [Bevel App Store reviews](https://apps.apple.com/us/app/bevel-ai-health-coach/id6456176249)
- **Cronometer:** 4.60.7 (Nov 30, 2026) "respects your device's Reduce Transparency accessibility setting". — [Cronometer App Store](https://apps.apple.com/us/app/cronometer-calorie-counter/id1145935738)
- **Strava:** the screenshots show the older full-width tab bar. Recent release notes (477–491) mention a refreshed Progress tab and lock-screen widgets, not Liquid Glass. — [Strava App Store](https://apps.apple.com/us/app/strava-run-bike-walk/id426826309)
- **Release-note context:** Gentler Streak's notes refer to "the ones coming with iOS 27", so by Nov 2026 iOS 27 is shipping. Liquid Glass remains the system style the apps are tuning, not a new launch. — [Gentler Streak](https://apps.apple.com/us/app/gentler-streak-workout-tracker/id1576857102)

### Inferences
- **Converged iOS 26 layout:** floating glass tab bar (3–5 tabs) + separate circular primary-action button + glass capsules for top-right toolbar buttons + **opaque or solid content cards**. GymMaxx instead stacks a glass mini-player accessory **above** the tab bar and makes every content card frosted. That doubles the bottom chrome (about 150pt) and blurs the line between navigation and content.
- Apple's own Health and Fitness apps keep content cards solid (white or #1C1C1E-style) under a glass tab bar. That is the clearest signal for "glass for navigation, solid for content". Apple's written guidance could not be fetched here (see Gaps).

### Gaps
- Apple's "Adopting Liquid Glass" documentation and the June 2025 newsroom article could not be read: the developer docs fetch returned only the title, and www.apple.com is blocked by the network allowlist. Exact HIG wording on glass for navigation vs content, scroll-edge effects and tinting is therefore not quoted here.
- Static screenshots cannot show the glass dynamics (lensing, shrink-on-scroll), and marketing renders may be retouched. Whether Cal AI, MyFitnessPal, MacroFactor or WHOOP use the system glass material or a custom blur cannot be confirmed.

---

## Q5. Which apps look most premium, and why (with marketing caveats)

### Takeaway
The most premium-looking, in order: **Oura**, **Apple Health/Fitness**, **Bevel** and **WHOOP**. They share four traits:
1. One hero number + a word/sentence.
2. Very few accent colours, each meaning one thing.
3. Flat strokes with no glow, and generous but purposeful spacing.
4. One atmospheric element at most (Oura photo, Bevel weather illustration, Apple Health's soft header gradient).

Athlytic and Cronometer are information-rich but busier. Cal AI and MacroFactor look premium through extreme monochrome restraint.

### Cited Findings
- **Oura:** serif verdict headline, near-monochrome UI, photographic hero, glass navigation, a 2-column tile grid with status words. — [Oura App Store](https://apps.apple.com/us/app/oura/id1043837948)
- **Apple Health:** white cards, coloured category labels with SF Symbols, large bold values with small units, timestamps, a soft gradient title area, glass tab bar. — [Apple Health App Store](https://apps.apple.com/us/app/apple-health/id1242545199)
- **WHOOP:** dark slate background, three single-hue rings, small caps spaced labels, outlined text cards, a consistent detail template. — [WHOOP App Store](https://apps.apple.com/us/app/whoop/id933944389)
- **Bevel:** light, airy, three rings, a conversational coaching card, illustration headers. Marketing claims "Editor's Choice" (screenshot 2). — [Bevel App Store](https://apps.apple.com/us/app/bevel-ai-health-coach/id6456176249)
- **Awards:** Gentler Streak won the 2024 Apple Design Award for Social Impact and was Apple Watch App of the Year 2022 ([Apple Developer: ADA 2024](https://developer.apple.com/design/awards/2024); [Behind the Design](https://developer.apple.com/news/?id=3m0ht22s)). Strava's screenshot 1 claims "Apple Watch App of the Year Winner" ([Strava App Store](https://apps.apple.com/us/app/strava-run-bike-walk/id426826309)). No health or fitness app was among the 2026 ADA winners in search results (winners included Tide Guide, Moonlitt, grug, NBA) — [9to5Mac 2026 ADA](https://9to5mac.com/2026/06/02/apple-reveals-apple-design-awards-app-and-game-winners-for-2026/). In 2025, Train Fitness was an Inclusivity finalist — [Apple Developer: ADA 2025](https://developer.apple.com/design/awards/2025/).

### Inferences
- **Caveats on the screenshots as evidence:**
  - App Store screenshots are curated marketing composites. Data is idealised (Readiness 88, Recovery 100%), and the states shown are the best-looking ones.
  - Some are tilted renders or phones held over photos (WHOOP, Athlytic 1, Bevel 1), and several lag the shipping app (Bevel's Sep 2025 screens vs its Nov 2026 Home redesign).
  - Conclusions about real density, scroll behaviour, empty states and dark/light parity are therefore limited.
- Premium appears to come from **restraint and hierarchy**, not effects. None of the top apps uses neon glow on rings. The atmospheric layer is a photo or illustration that carries meaning (time of day, weather, recovery state), not a decorative animated gradient.

### Gaps
- Train Fitness (ADA 2025 finalist) was not downloaded, to save budget; it is mainly a workout tracker.
- No 2026 ADA health/fitness finalist was identified, because the full 2026 finalist list was not retrievable (apple.com blocked).

---

## Q6. Frank critique of GymMaxx's non-workout screens and prioritised fixes

### Takeaway
GymMaxx already has the right building blocks: a composite score, sub-scores, a coaching sentence, "+6 vs avg", and a liquid-glass tab bar. It is let down by six problems:
1. A wasted top band (status bar → 2-line greeting takes about 27% of the screen before the score).
2. A glowing five-segment ring whose colours don't match its legend (two pillars share cyan).
3. Six-plus accent hues reused with different meanings across screens.
4. Every card frosted.
5. Doubled bottom chrome (mini-player + tab bar) that hides content.
6. Truncation bugs.

Fixing hierarchy and colour will matter more than adding effects.

### Cited Findings (observations of GymMaxx's own screenshots)
- **Home top** (`/home/user/body-intelligence/ios/Previews/01-home-top.jpg`):
  - The first screen-height has the status bar, then a row with only a bell and avatar, then "MONDAY, NOVEMBER 30" in small caps, then "Good evening, / Skyler" in about 34pt bold over two lines. The score card starts about 27% down the screen.
  - The ring is 5 thick, rounded, **glowing** arcs with dim track gaps: green, cyan (long), orange, cyan, lavender. The legend under it uses Training = cyan, Nutrition = orange, Hydration = cyan, Supplements = lavender, Sleep = green. Training and Hydration share the same cyan, and the order of arcs around the ring does not obviously follow the legend's left-to-right order.
  - "84 / DAILY SCORE" has no state word. There is a green "+6 vs avg" chip.
  - The insight "320 cal under goal. A 6 oz chicken bowl closes the gap." is nutrition-focused, while Hydration (60) is the lowest pillar.
  - The streak strip below reads "23d TRAINING · 11d NUTRITIO[N]": the label is truncated or wrapped.
  - A "Push Day · 6 lifts · 58 min ▶" glass mini-player sits above the glass tab bar and covers that strip.
- **Home scrolled** (`06/07/08-home-scroll-*.jpg`):
  - Content scrolls under the floating bell and avatar with no scroll-edge treatment. In 06 the "320 cal under goal…" card is cut through by the bell; in 08 a ghost cyan "Start Workout" button shows under the bell and avatar.
  - The "Today's Workout" card has a big saturated cyan "Start Workout" button that duplicates the mini-player's ▶.
  - The "Today" 2x2 tiles (Steps green bar, Water cyan, Weight lavender icon, Active orange) reuse the score's pillar hues for different metrics: green means Sleep in the ring but Steps here.
  - The Trends cards (weight lavender line, volume cyan line) are reasonable.
- **Eat** (`03-eat.jpg`):
  - About 110pt of empty space above the large title "Nutrition", with only a scan icon at top right. The tab is labelled "Eat" but the title says "Nutrition".
  - Search field at top. A "1,250 KCAL LEFT" ring with an orange→coral gradient stroke and glow, plus a Budget 3,162 / Food 1,912 / Burned −482 legend with orange, yellow and green dots.
  - Macro bars: Protein cyan, Carbs orange, Fat lavender.
  - The **same** insight sentence as Home is repeated.
  - "Suggested for you" cards (Grilled Chicken, Whey Protein Shake, with yellow "+") are partly covered by the mini-player.
  - No meal diary, recents, barcode, photo or quick-add entry points are visible above the fold.
- **Health:** `04-health.jpg` shows the Eat screen (the same Nutrition layout with the Health tab highlighted), so the Health tab design could not be assessed, or the tab is mis-routed in the preview build.
- **Profile** (`05-profile.jpg`):
  - About 110pt of empty space above the large title "Profile", with a gear at top right.
  - Identity card: gradient "S" avatar, "Skyler Maxwell", "Recomp · Lean Bulk", "Pro" and "23d streak" chips, and stats 184.2 lb / 142 sessions / 12 PRs this month.
  - Three streak tiles repeat the Home streak strip (Training orange flame, Nutrition green leaf, Supps lavender).
  - Badges are a horizontal chip row. The Goals and Calendar list rows are partly covered by the mini-player.
- **Global:**
  - A dark animated teal/purple/amber gradient background with all cards frosted.
  - Accent hues used: cyan, green, orange, lavender, yellow, coral/red, which is six or more.
  - Two layers of bottom chrome (mini-player about 60pt + tab bar about 80pt).

### Prioritised changes (most impact first)

**P1. Reclaim the top of every screen** (Home, Eat, Health, Profile)
- Home: replace the 2-line greeting with one compact header row: date "Mon 30 Nov" (subheadline, secondary) on the left, glass capsule (bell + avatar) on the right. If a greeting is kept, make it a single title3 line or drop it. This follows Bevel's one line and Oura/WHOOP's no greeting.
- Put the score hero, or a **5-chip pillar strip** (Oura-style: Training 92 · Nutrition 78 · Hydration 60 · Supplements 88 · Sleep 90), inside the top 20%.
- Add a **week strip** (M–S with a small per-day score ring or check, like Cal AI/MyFitnessPal) under the header on Home and Eat. It fills the band with useful navigation (past days) instead of empty space.
- Eat/Health/Profile: use the iOS inline or compact large title so content starts directly below. Put the scan/settings buttons in a glass toolbar capsule on the same row as the title, as Gentler does. Rename the Eat screen title to "Eat" (or the tab to "Nutrition") so they match.

**P2. Redesign the Daily Score without glow**
- Remove the outer glow and shadow on all ring strokes, keeping only flat strokes on a low-contrast track.
- Option A, Apple Sleep Score style:
  - a big "84" plus a state word ("Good" / "Strong" / "Needs attention") in title weight;
  - a **single-hue** ring, neutral white or brand accent, with the colour driven by the state;
  - a contributor list "Training 92 · Nutrition 78 · Hydration 60 · Supplements 88 · Sleep 90" as small horizontal bars, grey with the weakest highlighted.
- Option B, Oura/WHOOP style: 5 small flat rings or chips in a row, each tappable for drill-down, with the composite 84 as text above them.
- Avoid one ring split into 5 coloured arcs: it is hard to read and was the source of the colour/legend mismatch.
- Make the verdict sentence follow the **weakest pillar** or the single best next action ("Hydration is lowest — 38 oz to go. Drink 500 ml before your 6 pm Push Day."). End it with a link ("See breakdown ›") to a detail page that uses the WHOOP/Athlytic template: score + state, then "What's driving it" with each sub-score, its baseline delta and arrow, then 1–2 sentences and a trend with a 7/30/90-day segmented control.

**P3. Colour system: one meaning per hue, three or four hues total**
- Keep one brand accent (the current cyan) for **interactive** elements only: primary button, selected tab, links.
- Use a 3-state semantic scale (good / OK / low, e.g. green, amber, coral) for statuses and the score state, applied to text, glyphs and thin bars, not to large fills.
- If pillars need identity, use SF Symbol glyphs (dumbbell, fork, drop, pill, moon) in neutral colours rather than five hues. If hues are kept, give each pillar a unique one and reuse it **identically** on every screen (Apple Fitness's rule: each metric owns one hue, used only for its numbers and glyphs).
- Macros: pick three hues that don't collide with pillar or brand hues, or use neutral bars with labels. Drop the Budget/Food/Burned coloured dots.
- Remove gradient strokes (the orange→coral ring on Eat) and use flat strokes.

**P4. Glass for navigation, solid for content**
- Make content cards opaque dark surfaces (e.g. #16181D-ish with a 1px hairline at about 6–8% white), not frosted. Keep Liquid Glass for the tab bar, the toolbar capsules, the floating "+" and sheets. This matches Apple Health/Fitness, Oura and Gentler, where cards are solid under a glass tab bar.
- Calm or freeze the animated gradient background. Either use near-black (Apple Fitness/WHOOP), or a subtle **state-driven** tint at the top only: Athlytic tints green for "ready", Bevel's background reflects the weather, Oura changes its photo by time of day. A static or slowly shifting tint tied to today's score state is meaningful; a constantly animated multi-colour blob is not.
- Add a scroll-edge treatment (a top blur or fade under the floating header buttons) so content does not visibly collide with the bell and avatar as in 06/08.

**P5. Bottom chrome and the workout entry point**
- Remove the persistent "Push Day" mini-player from non-workout tabs, or show it only while a workout is **active** (like a Now Playing accessory). Today it duplicates the Home "Start Workout" card and hides content on Home, Eat and Profile.
- Use the iOS 26 pattern instead: floating glass tab bar plus **one separate circular action button** (Oura "+", Cal AI/MyFitnessPal "+", WHOOP "W"). Context-aware, it would log food, water or a supplement, or start a workout.
- Ensure every scroll view has bottom content insets at least as tall as the chrome, so the last cards ("Suggested for you", "Calendar") are never covered.

**P6. Eat screen: make logging the first thing**
- Order: week strip → compact calories card ("1,250 left" big; "1,912 eaten · 3,162 budget · 482 burned" as one secondary line; one flat bar or ring) → 3 macro bars → **quick-log row** (Barcode · Photo/AI · Describe/Voice · Quick Add tiles, as in MacroFactor/MyFitnessPal) → **Recents/Favourites** with one-tap "+" → meal diary (Breakfast/Lunch/Dinner/Snacks with "Log" pills).
- Move search into the logger sheet and put it at the bottom of that sheet (MacroFactor's thumb-reach search with "Log Foods").
- Don't repeat the Home insight verbatim. Make the Eat insight meal-specific ("Dinner: aim for ~45 g protein").
- Show macros in compact notation in lists ("432 cal · 44P 27F 0C"), as MacroFactor does.

**P7. Health screen:** fix the preview or routing bug first (04-health shows Eat). Then model it on Apple Health Summary or Oura Vitals:
- a "Pinned" list of solid cards, each with a coloured category glyph and label, timestamp + chevron, big value + small unit, and a tiny sparkline;
- a 2-column tile grid with status words ("Sleep 7h 27m · Good", "HRV 44 ms · ↑ vs avg", "Weight 184.2 lb · −1.9 lb/30d", "Resting HR");
- plain-sentence "Highlights" ("You slept 31 min longer than your average").
- Use status words, not just numbers.

**P8. Profile**
- Remove the dead top band (compact title and a gear in a glass capsule on the same row).
- Don't repeat the Home streak tiles. Fold streaks into the identity card as one line ("23-day training streak · 11-day nutrition").
- Use plain grouped iOS list sections for Goals/Calendar/Settings, and make badges a horizontal scroll of small medal glyphs.

**P9. Typography and density**
- **Hierarchy:** one large rounded or monospaced-digit numeral per card (SF Pro Rounded or `.monospacedDigit()`), units at about 50% size in secondary colour, small caps tracked labels at caption size (WHOOP/Oura style). Reserve bold title sizes for verdict words.
- **Verdict headline:** consider a serif or distinct display face for the score verdict only, as Oura does ("Go get 'em!"). Used once per screen it reads as premium.
- **Truncation:** fix "NUTRITIO N". Use shorter labels ("Food") or allow scaling via `minimumScaleFactor`/`ViewThatFits`.
- **Density:** aim for 4–6 information units above the fold on Home: header, week strip, score + verdict, pillar chips, one action card. Today it is 3: greeting, score card, half a streak strip.

### Inferences
- The owner's two dislikes (dead space at the top, heavy glow) are exactly where GymMaxx departs most from Oura, WHOOP, Bevel and Apple Health. P1 and P2 together address both and lift perceived quality the most.
- GymMaxx's distinctive five-pillar composite score is a real differentiator; WHOOP, Oura and Bevel each split into 3–4 separate scores. Presenting it as "one number + one word + five labelled contributors + one actionable sentence" keeps the differentiator while matching the premium apps' legibility.

### Gaps
- The Health tab could not be assessed (wrong preview image).
- Static previews do not show GymMaxx's animation, real scroll-edge behaviour or Dynamic Type handling.
- The colour-blind legibility of the current palette was not tested.
