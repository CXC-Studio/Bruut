# Exercise Animations and Muscle Maps for GymMaxx (iOS 26 SwiftUI), as of 30 Nov 2026

Research caveat: in this session WebFetch could reach only GitHub. Every vendor site (gymvisual.com, workoutlabs.com, exercisedb.io, movekit.com, api.musclewiki.com, barpathapp.com) failed DNS under the network allowlist. Vendor facts below therefore come from search-engine summaries of those pages, not from full page reads. Many 2026 "comparison" articles are written by competing vendors (MoveKit, RepDB, aifitnessapi, ExerciseGIF, ymove), so read them as marketing. Confirm every price and licence clause on the vendor's own page before buying.

## 1. How top apps present exercise demos

### Takeaway
Market leaders split into two groups. Hevy and its many imitators use short looping animations; Fitbod and JEFIT use recorded video of real people. All of them hide the demo behind a tap from the logging row (an info or "How to" tab), and muscle and recovery heat maps sit on a separate "Body" screen rather than inside the set logger. Strong has essentially no demos.

### Cited Findings
- Hevy: tapping an exercise's "How to" tab shows "a demonstrational animation and step-by-step instructions". Hevy's own site says *most* movements have a demo animation, so not all do. — [Hevy tutorial](https://www.hevyapp.com/hevy-tutorial/); [Hevy exercise library](https://www.hevyapp.com/features/exercise-library/)
- A third-party comparison describes Hevy's demos as animations rather than real-video-first guidance. — [sensai.fit](https://www.sensai.fit/blog/hevy-vs-strong-vs-fitbod-vs-jefit)
- Fitbod's FAQ says every exercise has "a professionally recorded video demo" plus step-by-step written coaching cues. Its own FAQ gives 1,000+ exercises, while a comparison site says 1,600+ with HD video, so the two disagree. — [Fitbod FAQ](https://fitbod.me/faqs/); [sensai.fit](https://www.sensai.fit/blog/hevy-vs-strong-vs-fitbod)
- Strong: a third-party comparison says "No exercise demos". This is secondary only. — [sensai.fit](https://www.sensai.fit/blog/hevy-vs-strong-vs-fitbod-vs-jefit)
- JEFIT is praised for its free exercise library with form videos, and it shows a Muscle Recovery chart and sets per muscle group on every account. — [GarageGymReviews / JEFIT blog via search](https://www.garagegymreviews.com/best-weightlifting-app); [JEFIT blog](https://www.jefit.com/blog/best-workout-apps-for-strength-training-in-2026-top-12-apps-for-muscle-growth)
- Fitbod's recovery map gives each muscle group a recovery score from 0 to 100%, shown as a heat map on the Body tab. Fitbod estimates up to about 7 days for full recovery, depending on recent load. Users can override it, and on iOS it can adjust using Apple Health, Strava or Fitbit activity. — [Fitbod blog: muscle recovery](https://fitbod.me/blog/muscle-recovery/); [Fitbod help](https://help.fitbod.me/hc/en-us/sections/360001078993-Understanding-Fitbod-How-It-Works)
- Alpha Progression Pro charts sets per muscle. Caliber and Ladder are coach-led programmes, and Ladder is listed as an Apple Watch app. — [gymnoteplus](https://www.gymnoteplus.com/blog/alpha-progression-alternatives)
- The ExerciseDB-style 3D-rendered GIF look (a grey or skin-toned figure with the target muscle highlighted in red, on a white background) is what many indie trackers ship. One open GitHub dataset behind the "LogPress" app redistributes 1,324 such GIFs at 180×180 and says they are Gym Visual's property. — [hasaneyldrm/exercises-dataset](https://github.com/hasaneyldrm/exercises-dataset); [NOTICE.md](https://raw.githubusercontent.com/hasaneyldrm/exercises-dataset/main/NOTICE.md)

### Inferences
- The common UX pattern: a small static thumbnail (the first frame or a poster image) in the exercise picker or row, then tap to open an exercise detail sheet that has a looping demo at the top, followed by instructions, target muscles on a body diagram, and history. Muscle recovery lives on its own dashboard. GymMaxx can copy this pattern; nothing requires playing video inside the set-logging rows.
- For a logging-first app (Hevy/Strong style), animations are "nice to have". Hevy grew large with incomplete animation coverage.

### Gaps
- I could not verify first-hand how Ladder, Caliber, Muscle Booster, Gymverse, Liftin' or Apple Fitness+ present per-exercise demos. Searches returned no reliable detail. From general knowledge, Fitness+ uses trainer-led full-length videos rather than per-exercise loops, and Muscle Booster markets 3D-style animated demos, but neither was verified this session.
- Whether Hevy's animations are licensed or made in-house is not stated publicly.

## 2. Licensable exercise media libraries

### Takeaway
The cleanest commercial options for an indie are one-time "buy the files" packs with explicit commercial licences: ExerciseDB.io at $199 or $599, Exercise Animatic at about $249 to $299 on sale, MoveKit at about $209 to $299, and Gym Visual per item. The well-known AscendAPI ExerciseDB (RapidAPI) has unclear commercial and redistribution terms, and MuscleWiki forbids caching video, so neither suits bundling. free-exercise-db (Unlicense) is the safe free fallback but contains only two static JPGs per exercise.

### Cited Findings

**ExerciseDB: there are now two different products with the same name**
- AscendAPI ("Previously ExerciseDB", exercisedb.dev, RapidAPI). The repo `exercisedb/exercisedb-api` is **AGPL-3.0**. Its README claims "11,000+ structured exercises", 15,000+ videos (MP4), 20,000+ images (PNG) and 5,000+ GIFs. It does not state the media licence or commercial terms, and it says the playground endpoints are "for exploration only and not recommended for production integration". — [GitHub exercisedb-api](https://github.com/exercisedb/exercisedb-api)
- V1: keyless and free, about 1,500 exercises with 180p GIFs. Higher resolutions are on paid RapidAPI tiers. V2 free tier: 2,000 requests a month, 200 exercises, and the free media is reportedly watermarked. Several comparison sites say the commercial-use terms are "not stated" and that AscendAPI's terms page could not be read. The rename date is unpublished; it was first noticed in October 2026. — [aifitnessapi pricing](https://aifitnessapi.com/pricing/exercise-database-api-pricing); [aifitnessapi changes tracker](https://aifitnessapi.com/changes); [RepDB: ExerciseDB in 2026](https://repdb.co/blog/exercisedb-alternatives-2026/); [RapidAPI listing](https://rapidapi.com/justin-WFnsXH_t6/api/exercisedb)
- exercisedb.io (a separate vendor) sells **one-time packages**: **Starter $199** (core data, two GIF sizes, reportedly 180 and 360 px) and **Pro $599** (the full dataset, all GIF sizes including 720 and 1080 px, taxonomy and relationships). Both come with a "perpetual license… future updates are not included" and a commercial licence for fitness products. A comparison notes "no raw-file redistribution", which concerns reselling the files and is not obviously about shipping them inside your app. Confirm that in-app bundling is allowed. An older Kaggle listing claims MIT, which conflicts with this; trust the official page. — [exercisedb.io pricing](https://exercisedb.io/pricing); [Kaggle listing](https://www.kaggle.com/datasets/exercisedb/fitness-exercises-dataset)

**Gym Visual (gymvisual.com)**
- This is the original source of the classic 3D "red-muscle" GIF style. Licence: a "Non-Exclusive Commercial Royalty-Free License (N-CRFL)", "granted in perpetuity", "worldwide valid", and granted "ONLY for the non-watermarked Media you buy". It restricts using the media "as a basis for creating and generating content using Artificial Intelligence (AI) tools" and assigning rights to third parties. A third-party summary of an archived copy says it covers Android and iOS apps, with no resale or redistribution. — [Gym Visual licence](https://gymvisual.com/content/9-license); [price rules](https://gymvisual.com/content/6-price-rules)
- Price: the price-rules page lists per-GIF prices of **$3.60 each for 1 to 9, falling to $0.90 each from 10**. A MoveKit comparison quotes US$10 per video, or US$6 each from 5. The sources conflict, and the figures may refer to different media types. — [price rules](https://gymvisual.com/content/6-price-rules); [MoveKit blog](https://movekit.com/blog/best-exercise-animation-libraries-2026)
- Warning: free GitHub datasets that redistribute Gym Visual GIFs, such as hasaneyldrm/exercises-dataset with 1,324 GIFs, say reuse "is governed by Gym visual's Terms & Conditions; obtain your own license there". Another project has an open issue about requesting written permission from Gym Visual. **Do not ship scraped Gym Visual or ExerciseDB GIFs from GitHub or Kaggle.** — [NOTICE.md](https://raw.githubusercontent.com/hasaneyldrm/exercises-dataset/main/NOTICE.md); [GymX issue #3](https://github.com/abdullahalhaddadalsayed-arch/GymX/issues/3)

**Exercise Animatic (exerciseanimatic.com)**
- "4K+HD Gym & Home Workout Yoga Animation Fitness Ultimate Bundle", about 2,000 exercise videos, regular price **$599**, sale price **$249**. MoveKit cites $299, so the two disagree. Licence: "Lifetime Non-Exclusive B2B License", reportedly excluding resale, sublicensing, stock sites, competing libraries and AI training. Single clips are reportedly about $1. — [Exercise Animatic bundle](https://www.exerciseanimatic.com/product-page/complete-2000-exercise-videos-lifetime-unlimited-license-workout-yoga-animation-exercise-fitness-gym); [MoveKit comparison (vendor-written)](https://movekit.com/blog/best-exercise-animation-libraries-2026)

**MoveKit (movekit.com)**
- 588 looping 3D exercise animations, delivered as MP4 with poster images plus JSON and CSV metadata. Single clips from $4.99. The Complete Pack was $209 (a Black Friday price, down from $299) or $299 on the packs page. "Commercial license included — ship in paid apps royalty-free". Its API is waitlist only. There is a free sample. — [MoveKit](https://movekit.com/); [packs](https://movekit.com/packs); [free sample](https://movekit.com/free-sample); [AlternativeTo](https://alternativeto.net/software/movekit/about/)

**WorkoutLabs (2D vector illustrations, 679 exercises)**
- Per-illustration licences from **$15 a year or $25 perpetual**, with volume discounts from 15 images. A full-library licence starts at **$1,200 a year or $3,500+ perpetual**. The API is listed as $195 setup plus $50 a month in development; another page says $200 a month after launch and $75 a month in development, so the figures conflict. — [WorkoutLabs licensing](https://workoutlabs.com/exercise-illustrations-licensing/); [WorkoutLabs integration](https://workoutlabs.com/train/integration/)

**MuscleWiki API**
- Free playground with 500 calls a month. Paid plans run **$10 to $199.99 a month** for 1,000 to 300,000 calls, and only paid plans get a direct API key. It has real-person video demos. Per a secondary source, paid plans allow commercial use but **not redistribution, building your own API, or caching video**. That rules out bundling and offline use. — [MuscleWiki API pricing](https://api.musclewiki.com/pricing); [FAQ](https://api.musclewiki.com/faq); [dev.to comparison](https://dev.to/tosh_koevoets_c167a1efc0b/8-exercise-apis-compared-exercisedb-musclewiki-workoutx-wger-and-more-i-run-one-of-them-2e7m)

**ExerciseGIF**
- Single plan at **$29 a month**, with commercial use included only while subscribed. — [dev.to (ExerciseGIF's own post)](https://dev.to/exercisegif/5-exercise-gif-apis-for-your-workout-app-compared-2026-a4f)

**free-exercise-db (yuhonas)**
- **Unlicense**, an "Open Public Domain Exercise Dataset" with 800+ exercises in JSON. Images are JPGs, usually 2 per exercise (start and end positions, e.g. `0.jpg` and `1.jpg`). It is derived from `wrkout/exercises.json`. The README does not separately state image provenance or licence. There is no API. — [GitHub free-exercise-db](https://github.com/yuhonas/free-exercise-db)

**wger**
- The code is AGPL-3.0-or-later. "Exercise/Ingredient Data: Creative Commons (see individual entries)", mostly CC-BY-SA 4.0 (older docs say 3.0), with attribution to "wger.de contributors". Some images come from Wikipedia and are listed in SOURCES files. CC-BY-SA means attribution per exercise plus share-alike on adapted media. — [wger README](https://raw.githubusercontent.com/wger-project/wger/master/README.md); [wger 2.0 docs](https://wger.readthedocs.io/en/2.0/); [Apify wger scraper](https://apify.com/parseforge/wger-exercise-database-scraper.md)

**Lyfta**
- Lyfta's API is a personal workout-data API (`/api/v1/exercises`) with a per-user key. It is not a licensable media library, and I found no public pricing. — [Lyfta API access](https://my.lyfta.app/community/api)

**Lottie packs**
- LottieFiles Marketplace has exercise packs (e.g. Vector Stall, about 50 animations each, Lottie JSON). Price and licence were not visible in search, and these are icon-like rather than biomechanically accurate. LottieFiles' free "exercise demo" animations download as dotLottie, JSON, MP4 or GIF. — [LottieFiles workouts pack](https://lottiefiles.com/marketplace/workouts-animation-pack_282499); [free exercise demos](https://lottiefiles.com/free-animations/exercise-demo)
- "Vector Fitness Exercises" claims 1,600+ Lottie exercise animations. Its licence and price were not retrievable. — [vectorfitexercises.com](https://vectorfitexercises.com/)

**3D rigged packs (Unity, Fab, Superhive, CGTrader)**
- Gym-workout mocap packs sell for about $10 to $20 (e.g. Unity "Gym Workout Animation Pack", "Power Gym Training Animations Motion Cast #20 Vol.2"). They are game-engine EULAs, so you get animation data and render your own clips. — [Unity Asset Store](https://assetstore.unity.com/packages/3d/animations/gym-workout-animation-pack-303410); [Superhive](https://superhivemarket.com/products/power-gym-training-animations---motion-cast20-vol)

### Inferences
- Bundling: one-time packs (exercisedb.io, Exercise Animatic, MoveKit, Gym Visual) suit an offline-first SwiftUI app, because you host or bundle the files yourself. API-only products (MuscleWiki, AscendAPI) tie you to a monthly fee and their CDN, and may forbid caching.
- Coverage: GymMaxx needs perhaps 300 to 500 exercises. MoveKit's 588 likely covers the main gym lifts. Check its catalogue for barbell and cable variants first, since 3D libraries often skew toward bodyweight and home workouts.
- Style consistency: a single vendor matters more than resolution. Mixing Gym Visual GIFs with MoveKit 3D clips will look inconsistent.

### Gaps
- Male and female model availability per vendor was not confirmed for any library.
- Exact resolution and file size per MoveKit and Exercise Animatic clip are unverified.
- Gym Visual's live licence text was not fetchable. Wording comes from search snippets of the licence page and an archived summary.
- I did not find Everkinetic or "Fitness Programer" licensing in this session. From memory, Everkinetic's illustrations were CC-BY-SA, but that is unverified.

## 3. Muscle map and body diagram sources

### Takeaway
For a SwiftUI body heat map, port the SVG paths from **react-native-body-highlighter (MIT)**, which has male and female, front and back, and about 20 muscle regions, into SwiftUI `Shape`s. Its MIT licence allows commercial reuse with the copyright notice kept. wger's muscle SVGs are probably CC-BY-SA, which needs attribution and share-alike, and that licence was not confirmed.

### Cited Findings
- react-native-body-highlighter: **MIT licence**. Regions include chest, biceps, abs, obliques, quadriceps, tibialis and knees (front only); upper back, lower back, hamstrings, glutes and abductors (back only); trapezius, triceps, forearms, adductors, calves, deltoids, neck, hands and feet (both sides). It has `side: front|back`, `gender: male|female`, and the repo is active (155 commits). It does not say where the paths originally came from. — [GitHub react-native-body-highlighter](https://github.com/HichamELBSI/react-native-body-highlighter)
- wger muscle and exercise data is Creative Commons per entry. I found no source confirming the licence of the muscle SVGs specifically. — [wger README](https://raw.githubusercontent.com/wger-project/wger/master/README.md)
- Fitbod's pattern: a 0 to 100% recovery value per muscle, colour-coded as a heat map on the Body tab. JEFIT has a Muscle Recovery chart. — [Fitbod blog](https://fitbod.me/blog/muscle-recovery/); [JEFIT blog](https://www.jefit.com/blog/best-progressive-overload-apps-for-beginners-in-2026-top-5-reviewed-and-compared)

### Inferences
- Implementation: convert each SVG `path d` string to a SwiftUI `Path` once, using a small parser or a build-time script. Draw each muscle as `.fill(color(for: recovery))` with a neutral body silhouette in a secondary colour. This is resolution-independent, works in dark mode with semantic colours, is tiny, and can animate. It also reuses the same muscle IDs as your exercise taxonomy. Keep the MIT copyright notice on an Acknowledgements screen.
- A body diagram with the target muscles highlighted next to each animation can partly stand in for "muscle-highlighted" 3D GIFs.

### Gaps
- I did not identify any paid premium anatomical SVG set, and I did not check whether the body-highlighter SVG paths themselves came from a third party.

## 4. Technical: rendering looping clips in SwiftUI

### Takeaway
Use short H.264 or HEVC MP4s, about 3 to 6 s long. Play them with `AVQueuePlayer` + `AVPlayerLooper` inside a `UIViewRepresentable` that wraps an `AVPlayerLayer`, muted, with only one player active at a time. Show static poster images in lists. Use HEVC-with-alpha only if you produce your own clips and need transparency on a dark UI. Download clips on demand into a cache, with a small bundled core set.

### Cited Findings
- Apple: HEVC video with alpha plays on iOS 13+ on all supported devices. In `AVPlayerLayer` it "will be displayed with a transparent background and composed with the rest of the layers and views". `AVPlayerItemVideoOutput` gives decoded frames. — [WWDC19 session 506](https://developer.apple.com/videos/play/wwdc2019/506/); [Using HEVC video with alpha](https://developer.apple.com/tutorials/data/documentation/avfoundation/using-hevc-video-with-alpha.md)
- Encoding spec: Apple's interoperability profile, which sets alpha_transparent_value = 0 and alpha_opaque_value = 255. — [HEVC Video with Alpha Interoperability Profile](https://developer.apple.com/av-foundation/HEVC-Video-with-Alpha-Interoperability-Profile.pdf)
- Pitfall: developers report a black background when HEVC-alpha is shown through SwiftUI's `VideoPlayer` or wrapper views. Use a raw `AVPlayerLayer` and clear background colours. — [Apple forums 709700](https://developer.apple.com/forums/thread/709700); [Apple forums 711131](https://developer.apple.com/forums/thread/711131)
- An open-source helper for HEVC-alpha player views exists. — [DeNA/HEVCPlayerView](https://github.com/DeNA/HEVCPlayerView)
- Vendor formats: MoveKit ships MP4 plus poster images, ExerciseDB/AscendAPI ships GIF, MP4 and PNG, and LottieFiles offers Lottie JSON or dotLottie. — sources in section 2

### Inferences
These come from general iOS knowledge and were not verified this session beyond the Apple pages above.
- `AVPlayerLooper(player: AVQueuePlayer, templateItem:)` gives a gapless loop. SwiftUI's built-in `VideoPlayer` shows transport controls and is a poor fit for silent demo loops, so wrap `AVPlayerLayer` yourself and set `videoGravity = .resizeAspect`, `isMuted = true` and `preventsDisplaySleepDuringVideoPlayback = false`. Set the audio session to `.ambient` so the clip never interrupts the user's music. This matters a lot in a gym app.
- Animated GIFs in SwiftUI need UIKit (`UIImage.animatedImage`) or a library, and they use far more memory and bytes than an MP4 of the same clip. Convert vendor GIFs to MP4 or HEVC at build time with ffmpeg; this format conversion is normally allowed but check the licence.
- Lottie (`lottie-ios`, SwiftUI `LottieView`) and Rive (`RiveViewModel.view()`) are tiny, vector and tintable for dark mode, but no gym-accurate Lottie or Rive library of 300+ lifts was confirmed.
- Size: a 4 s 720×720 H.264 loop at about 1 Mbps is roughly 0.3 to 0.6 MB, so 500 clips is about 150 to 300 MB. That is too large to bundle comfortably. Bundle the top ~50 lifts and fetch the rest on demand (your own CDN, Apple-hosted Background Assets, or On-Demand Resources), with caching in `Caches/`.
- Dark mode: most licensed 3D or GIF libraries render on white. Options are (a) present them in a rounded white or light card, as many apps do, (b) buy a library with dark or transparent variants, or (c) generate HEVC-alpha yourself if you render your own clips.

### Gaps
- No measured per-clip file sizes from vendors.
- Background Assets and On-Demand Resources specifics for iOS 26 were not researched this session.

## 5. AI-generated or custom 3D animation

### Takeaway
Custom 3D is feasible and legally clean if you use licensed mocap (Mixamo or a purchased gym mocap pack) on a neutral avatar and render the clips yourself. It is labour-intensive, though, and Mixamo has few exact gym lifts. Pure generative-AI video is legally and qualitatively risky. Several vendor licences (Gym Visual, Exercise Animatic) explicitly ban feeding their media to AI tools.

### Cited Findings
- Mixamo: royalty-free for personal, commercial and non-profit projects, free with an Adobe ID, with no credit required according to Adobe staff answers. It is **not** allowed to re-sell Mixamo assets standalone or to bulk download "for machine learning applications". These sources are secondary and forum-based because Adobe's live FAQ errored. — [Rendered Influence](https://renderedinfluence.com/notes/adobe-mixamo-and-substance-3d-character-tooling-documentation/); [Adobe community](https://community.adobe.com/questions-696/license-usage-for-mixamo-animations-589468)
- Gym-specific mocap packs cost about $10 to $20 on Unity, Fab and Superhive. — [Unity Asset Store](https://assetstore.unity.com/packages/3d/animations/gym-animation-369552); [CGTrader](https://www.cgtrader.com/3d-models/character/other/power-gym-training-animations-motion-cast20-vol2)
- Freelancers on Upwork sell "100 workout and exercise animation library" and "custom 3D workout animations with anatomy highlights" services. Prices were not captured. — [Upwork 3D anatomy service](https://www.upwork.com/services/product/video-audio-premium-3d-workout-and-exercise-animations-with-anatomy-highlights-2011080495145043325)
- Gym Visual's licence prohibits using its media "as a basis for creating and generating content using Artificial Intelligence (AI) tools". Exercise Animatic's licence reportedly excludes AI training. — [Gym Visual licence](https://gymvisual.com/content/9-license); [MoveKit blog](https://movekit.com/blog/best-exercise-animation-libraries-2026)

### Inferences
- Realistic custom pipeline: a mocap pack or Mixamo, plus a Blender stylised avatar, rendered to HEVC-alpha 720p loops. This gives one consistent dark-mode style but takes days to weeks for 100+ lifts, and Mixamo's gym coverage is thin. It is better as a top-up for gaps than as the main source.
- Generative video still struggles with correct biomechanics (bar path, joint angles). Any AI output needs careful form review because bad form demos carry injury and reputation risk. Do not use licensed vendor clips as AI inputs.

### Gaps
- No reliable sources on the quality or cost of generative-video exercise demos as of late 2026.

## 6. Recommendation

### Takeaway
- **Best polished look at low cost:** MoveKit Complete Pack (about $209 to $299 one-time, 588 looping 3D MP4s with posters, commercial royalty-free). Alternatively, exercisedb.io Starter or Pro ($199 or $599 one-time, perpetual, GIFs up to 1080 px on Pro). Convert to MP4 or HEVC, show in a light card or white-to-black matted container, and pair with a MIT-based SwiftUI muscle map.
- **Premium:** Exercise Animatic's 2,000-video 4K/HD bundle ($249 to $299 sale, $599 regular, lifetime B2B licence) for breadth. Alternatively, per-item Gym Visual purchases for the classic muscle-highlight style. Custom-rendered HEVC-alpha 3D is the route for a fully on-brand dark-mode look.
- **Free fallback:** free-exercise-db (Unlicense, 800+ exercises, 2 JPGs each), shown as a start/end crossfade loop, plus the react-native-body-highlighter SVGs (MIT) for muscles. wger is CC-BY-SA, which is usable only with per-exercise attribution and share-alike.

### Cited Findings
- Prices and licences are as cited in section 2: [MoveKit](https://movekit.com/packs), [exercisedb.io pricing](https://exercisedb.io/pricing), [Exercise Animatic](https://www.exerciseanimatic.com/product-page/complete-2000-exercise-videos-lifetime-unlimited-license-workout-yoga-animation-exercise-fitness-gym), [Gym Visual licence](https://gymvisual.com/content/9-license), [free-exercise-db](https://github.com/yuhonas/free-exercise-db), [body-highlighter](https://github.com/HichamELBSI/react-native-body-highlighter).

### Inferences
- **Avoid:** AscendAPI/RapidAPI ExerciseDB (unclear commercial terms, AGPL repo, watermarked free tier), MuscleWiki (no caching or redistribution, monthly fees), and any GitHub or Kaggle mirror of ExerciseDB or Gym Visual GIFs (no right to redistribute).
- Before buying: get written confirmation from the vendor that (1) bundling or caching the media in a paid iOS app is allowed, (2) format conversion and recolouring are allowed, and (3) the licence survives if the vendor shuts down. Download the free samples first to check style and dark-mode fit.

### Gaps
- All vendor prices are November 2026 search-snippet figures, and several conflict (Exercise Animatic $249 vs $299; MoveKit $209 vs $299; Gym Visual per-item prices). Verify them live.
