# Bruut: next features research

Research behind the "Next up" section of the Sprint mockups: supersets, barcode scan, photo food logging, lab import and a share card. For each feature: how the best apps do it, what we applied in the mockups, and what's still open.

Sources are help centres, official blogs, Apple developer docs, store and press pages. Layout descriptions are simplified from those pages, not copied from screenshots. Where a source is the app maker's own comparison with a rival, that's noted.

---

## 1. Supersets

### How others do it

- **Hevy.** You add a lift to a superset from its three-dot menu, then pick the partner. Each superset is shown in its own colour. A setting called Smart Superset Scrolling moves you to the next lift in the group when you tick a set, and back to the first after the last. With a rest time set per lift, it shows the timer and tells you when the next lift's set is due. Remove from Superset undoes it. ([Hevy help: What are Supersets?](https://help.hevyapp.com/hc/en-us/articles/35650286563095))
- **MacroFactor Workouts.** Pair a lift with the previous or next one, before or during a workout (reorder first if they aren't next to each other). Their help says the rest period "starts after completing both sets", so rest follows the pair, not each lift. "Detach from superset" undoes it. ([MacroFactor help: Supersetting exercises](https://help.macrofactorapp.com/en/articles/321-supersetting-exercises))
- **Fitbod.** Build superset/circuit from the workout menu, or have them created automatically. The group sits under a heading whose menu has Log All Exercises, Normalize Weights, Reorder and Unbundle. You can drag a lift in or out of the group. ([Fitbod help](https://help.fitbod.me/hc/en-us/articles/360006427813))
- **Pattern roundup.** A UX teardown of superset grouping across apps (Strong, Hevy, Boostcamp, Alpha Progression, MacroFactor, Caliber and others) notes that "a colored bracket alone cannot communicate" the rules, and that rest needs a clear boundary: between lifts or after the full round. ([ScreensDesign: workout superset grouping](https://screensdesign.com/articles/workout-superset-exercise-grouping-ux/))
- **StrengthLog** adds supersets through a "Special set" button during a workout. ([StrengthLog](https://www.strengthlog.com/track-supersets-and-circuits-in-the-strengthlog-workout-app/))

### What we applied

- The logger keeps its exact layout (set table, number pad, rest strip). A superset adds A1 and A2 tabs above the table.
- Tick A1 and it jumps to A2, like Hevy's smart scrolling. The rest strip says "A2 now, no rest" for a moment so it's clear the timer didn't break.
- Rest starts only after A2 is logged, like MacroFactor. When it ends, the strip says "Go: A1, round 3".
- Make a superset from the workout list with a link button on each lift. The sheet defaults to the next lift, and sets one rest for the pair. The group shows its rule in words ("Rest 1:30 after both") next to a coral bar, and Break undoes it in one tap.

### Still open

- Circuits of three or more lifts.
- Drag to reorder or to move a lift into a group.
- Hevy allows rest per lift inside a group. We have one rest per pair.
- Strong's own help pages weren't reachable, so Strong isn't in the comparison.

---

## 2. Barcode scan

### How others do it

- **MacroFactor.** One scan page reached from food logging, with Barcode and Label tabs. If a barcode isn't found, it switches to the label scanner automatically. The label scanner works best on US and Canadian labels, and is hurt by poor light, glare, round containers and tiny labels. Scanned foods can be submitted to Open Food Facts. ([MacroFactor help: Label scanner](https://help.macrofactorapp.com/en/articles/213-label-scanner))
- **Cronometer.** Free for all users. Scans automatically, with Type Barcode as a fallback. When found, you set a serving and add it. When not found, tap Create New, photograph the nutrition label and the front of the pack, and it fills in the numbers. You can submit it for review into the shared database. ([Cronometer blog: How to use the barcode scanner](https://cronometer.com/blog/how-to-use-the-barcode-scanner/))
- **MyFitnessPal.** Barcode Scan moved to Premium on October 1, 2022 (for members who joined before September 1, 2022; new members needed Premium from then). ([MyFitnessPal blog](https://blog.myfitnesspal.com/barcode-scan-moving-to-myfitnesspal-premium/)) Their help describes lining the code up with the scanner square, then tapping the check to add it; it doesn't describe the not-found case. ([MyFitnessPal help](https://support.myfitnesspal.com/hc/en-us/articles/360032624771-How-do-I-use-the-barcode-scanner-to-log-foods))
- **Apple's data scanner (VisionKit).** Gives live video, guidance like "Slow Down", highlighting of the recognised code, tap to pick, and works on A12 chips and later. Needs a camera usage reason. ([Apple: Scanning data with the camera](https://developer.apple.com/documentation/visionkit/scanning-data-with-the-camera))

### What we applied

- A camera screen with Barcode, Label and Photo modes in a glass pill at the bottom (MacroFactor's tabs, extended to photo logging). No shutter in Barcode mode, it scans on its own. "Type the number" as a fallback (Cronometer).
- The match opens on the same serving pad as search, starting at one bottle, with what's left after it and the protein still to go. It says where the numbers came from ("Barcode match, label checked by us").
- Not found is not a dead end: Scan the label reads it, you check the numbers, and the barcode is saved with the food so it scans next time (MacroFactor, Cronometer). Search and Type it in are the other ways out.
- Free, unlike MyFitnessPal.

### Still open

- We don't have a food database or barcode coverage yet. This is the real work: licensed data, Open Food Facts, or our own.
- Label reading is mocked. Accuracy depends on label format, light and glare.
- Whether to let users submit foods to a shared database, and how to review them.

---

## 3. Photo food logging

### How others do it

- **MacroFactor AI logging.** Photo, Photo and Text (a note to improve the result) or Upload. Results land on an editable Plate. A dish can appear as one recipe that you Expand or Explode into ingredients. Branded items can match the database. The help shows the AI underestimating rice and the user correcting it, says restaurant meals use typical ingredients, and recommends top-down shots, good light and a reference object. No confidence indicator is described. ([MacroFactor help: AI food logging](https://help.macrofactorapp.com/en/articles/258-ai-food-logging))
- **Cal AI.** According to MacroFactor's own comparison (biased, by their own admission), Cal AI estimates from the image rather than a database, usually shows one result for the meal, lets you edit only after the estimate, and sometimes hid low-confidence components. ([MacroFactor vs Cal AI](https://macrofactor.com/macrofactor-vs-cal-ai/))
- **MyFitnessPal Meal Scan.** Premium. Capture the plate, it matches foods to the database, you select matches, search for anything missing without leaving the scan, adjust serving sizes and log the meal at once. ([MyFitnessPal blog: Meal Scan](https://blog.myfitnesspal.com/meal-scan/))
- **Lose It Snap It.** Shows a few best guesses, you confirm the food and an approximate serving. Launched in beta, with accuracy claims based on a 101-category research dataset. ([TechCrunch](https://techcrunch.com/2016/09/29/lose-it-launches-snap-it-to-let-users-count-calories-in-food-photos/))
- **Accuracy evidence.** A controlled feeding study presented at NUTRITION 2026 (NIH researchers; preliminary, not yet peer reviewed) photographed 102 meals and ran them through Appediet, Cal AI, Lose It and MyFitnessPal. Energy was underestimated by about 33% (mean 252 to 345 kcal per meal), and all four underestimated fat by about 30 g. The researchers advise not relying on photos alone. ([Healio](https://www.healio.com/news/primary-care/20260804/ai-photobased-calorietracking-tools-underestimate-them-by-33), [HealthDay](https://www.healthday.com/health-news/nutrition/how-accurate-are-photo-based-calorie-apps-4-are-put-to-the-test))

### What we applied

- Same camera as barcode, Photo mode, with a hint for a top-down shot and Add a note (MacroFactor's Photo and Text). After the shot, the found foods are labelled on the photo.
- The review is a list of foods, each with an estimated portion ("about 6 oz"), calories, and how sure we are as three dots and a word: Sure, Check. Never one opaque total.
- Because the study's biggest miss was fat, cooking oil gets its own row: "A photo can't show cooking fat. What did you use?" with None, 1 tsp, 1 tbsp. Log stays grey until that's answered.
- Tap a food to fix it: quick sizes with a hand rule, the model's other guesses if the food is wrong (Lose It), Remove. Fixed rows say Checked.
- A plain note under the list says photo estimates run low, mostly on fat, and that the check fixes most of it.

### Still open

- The model. We'd license one, and should measure it on our own test meals before shipping.
- No ingredient breakdown for mixed dishes yet (MacroFactor's Explode).
- The confidence levels need a real source from the model, not a guess.

---

## 4. Lab results import

### How others do it

- **InsideTracker.** Upload past results (PDF, PNG or JPEG, test date visible) from the web dashboard. It scans the report, the member reviews the extracted values for accuracy before submitting, then analysis is instant. If scanning has problems: enter results manually or request a data-team review (3 to 5 business days). ([InsideTracker support](https://support.insidetracker.com/en-US/how-do-i-upload-past-lab-results-to-insidetracker-288819))
- **Whoop.** Free upload of a PDF or screenshot from any lab, now for all members. It maps 65+ biomarkers next to sleep, recovery and strain, and the AI coach relates them. ([Wareable](https://www.wareable.com/health-and-wellbeing/whoop-advanced-labs-blood-test-uploads-global-rollout-official)) A member reports that many markers weren't recognised after upload, for example HOMA-IR printed under another name, and Apolipoprotein B. ([Whoop community](https://www.community.whoop.com/t/advanced-labs-challenges-to-recognise-my-data-missing-data/12715))
- **Oura Health Panels.** Order a 50-marker Quest panel in the app ($99) or upload an existing PDF. Each marker is labelled In Range, Above Range, Below Range or Critical; critical results get a clinician call. ([Oura blog: Health Panels](https://ouraring.com/blog/health-panels/))
- **Apple Health records.** Apps can read lab results (FHIR Observation records, as `labResultRecord`) from health systems the user has connected. Clinical types are read only, get their own permission sheet, need a usage string and a privacy policy, and App Review may reject inappropriate use. ([Apple: Accessing Health Records](https://developer.apple.com/documentation/healthkit/accessing-health-records))
- **Function Health** offers a connector for viewing lab results in AI assistants; I couldn't find a first-party page describing an upload flow for outside results. ([Function connector listing](https://claude.com/connectors/function))

### What we applied

- Add labs leads with Apple Health records, because they arrive structured with units and ranges and need no reading. Then Upload a PDF, Photo of a paper report, or Type them in.
- Reading a file shows progress, then "Found 7 markers. 6 matched with their ranges. 1 name needs a look."
- A review step before anything saves (InsideTracker). Each value shows the range it was judged against and where that came from ("Report range 264 to 916", or "No range on report, using under 5.7"), with In range, Above or Below as words (Oura).
- Names we can't match are asked about, not dropped (the Whoop complaint): "Free T (calc)" with chips for Free testosterone or Skip it.
- Tap any value to fix it on the same number pad, with a unit switch that converts.
- Back on Labs, the new panel leads with what changed since the last one, then the usual list.
- Read only: the copy says we never change medical records.

### Still open

- Which clinics and labs actually connect to Apple Health records for our users.
- Name matching and unit conversion for every lab. Ours covers the mock panel.
- No clinician review, unlike Oura's and Whoop's ordered panels. We should be careful with wording around anything critical.
- How results are stored and protected needs its own spec.

---

## 5. Workout share card

### How others do it

- **Hevy Shareables.** Images made when you finish a workout: records, volume, duration, sets, streak, a muscle chart, fun comparisons. Each has a light, dark or transparent background, and can be resized and tilted as an overlay. Share straight to Instagram Stories, save the image, or More. ([Hevy: Shareables](https://www.hevyapp.com/features/shareable/)) Meta reports Hevy's Stories sharing raised social shares 42% in eight weeks. ([Meta for Developers](https://developers.facebook.com/success-stories/hevy/))
- **Strava.** Transparent stickers of stats or the map. You pick the background photo in Instagram, not in Strava. Stats hidden on the activity don't appear on the sticker. ([Strava support](https://support.strava.com/en-us/articles/17718841-how-do-i-share-my-strava-activity-to-instagram-stories-as-a-transparent-sticker), [BikeRadar on Sticker Stats](https://www.bikeradar.com/news/strava-sticker-stats-spring-2025-updates))
- **Tonal.** Shares workout summaries, strength score, achievements and total volume as posts and stories, plus Messages and others through More. ([Tonal knowledge base](https://knowledge.tonal.com/s/article/Share-Workout-Stats-from-the-Tonal-Mobile-App))
- **Ladder and Apple Fitness.** I couldn't find first-party pages describing their share cards, so they aren't compared.

### What we applied

- One card, three formats: Story (9:16), Square (feed post) and Sticker (transparent, for your own gym photo, like Strava and Hevy).
- On the card: the Bruut wordmark, Push Day, date, 13,900 lb, 56:08, 6 lifts, 20 sets, records in gold (Incline DB Press 85 × 9, Bench estimated max 272), and the 24-day streak with the week.
- Chips choose what's on it: Records, Streak, Lifts. Lifts (with weights) are off by default, like Strava keeping hidden stats hidden.
- Share opens a sheet with Stories, Messages, Save, More and Copy image, and says whether weights are showing.

### Still open

- No in-app background photo picker. Strava leaves that to Instagram too.
- Instagram's Stories sharing needs Meta's sharing setup and an app ID when built.
- A monthly or year-in-review card (Hevy's best-performing share moment) isn't designed.

---

## Not confirmed

- Strong's superset flow (help pages not found).
- Function Health's outside-lab upload flow.
- Ladder's and Apple Fitness's share cards.
- Lose It's barcode scanner (not researched).
- Cal AI details come only from MacroFactor's own comparison.
- The photo-app accuracy study is a conference abstract, preliminary until peer reviewed.
