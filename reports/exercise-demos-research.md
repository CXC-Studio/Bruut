# Exercise demos and body map: options and costs

Researched Dec 1, 2026. Prices come from vendor pages read on that day. Hours and totals are estimates and are marked as estimates.

## Recommendation

**Make our own in Blender.** Hire a 3D freelancer once to build the look, then produce lifts with phone motion capture.

1. **Look-dev (one-off):** a freelancer builds the matte figure from a MakeHuman/MPFB base, splits the muscles so the working ones can turn coral per lift, models the props (barbell, dumbbells, cable stack, bench) and writes a Blender batch-render script. Estimate: $800 to $2,000.
2. **Motion:** film each lift on a phone and convert it with Move One (Standard plan, about $50 a month, commercial use allowed). Clean each take up: lock the feet, snap the hands to the bar, make the loop seamless. Estimate: 1 to 3 hours per lift.
3. **Ship:** short HEVC video loops on a baked black background, an estimated 0.3 to 1 MB each, bundled on device. Lifts without a demo yet show the cue text and the body map.
4. **100 lifts:** roughly $1,500 to $6,000 in total (estimate).

**Later:** move the big lifts to interactive USDZ in RealityKit, so you can rotate the figure and tap a muscle. Extending to 300+ lifts is an estimated $10,000 to $25,000.

## Options compared

| Option | Look | Cost | Fit for Bruut |
|---|---|---|---|
| Our own in Blender, phone mocap | Custom matte figure, coral muscles | ~$1.5k to $6k for 100 (estimate) | Best: on brand, owned outright |
| Freelancer does everything | Custom | $25 to $60/hr, ~2 to 4 h per lift, ~$5k to $20k for 100 (estimate) | Good, costs more |
| ExerciseDB | Generic 3D GIFs, 1,500+ | One-time, from $300; tier prices not listed | Poor: fixed light look, can't recolor |
| WorkoutLabs | Illustrations, 679 | From $1,200/yr, or $3,500+ perpetual | Medium |
| MuscleWiki API | Filmed video, 1,900+ | $10 to $200/mo | Poor: videos can't be stored on device, and their branding must show |
| Hyperhuman | Filmed, streamed | $239 or $479/mo | Poor |
| AI video generators | Not consistent | n/a | Skip for now: nothing found that makes correct, loopable demos at library scale |

## Building it in Blender

- **Base model:** MakeHuman/MPFB assets are CC0, so they need no credit. Rigify ships with Blender. Mixamo is free and royalty-free, but has few gym lifts.
  - Character Creator and Daz need extra licenses to ship 3D inside an app; rendered video is fine on their standard licenses.
- **Motion:** phone mocap (Move One, Rokoko Vision) is faster than keyframing, but every take needs cleanup. Hand animation takes roughly 1.5 to 2x as long (estimate).
- **Muscle highlight:** give each muscle group its own vertex group and material slot. The render script sets the working muscles to coral for each lift: bright for primary, darker for secondary.
- **Body map:** render it from the same model, front and back, or start from MuscleMap, an open-source (MIT) front and back SVG.
  - Z-Anatomy is CC BY-SA, so use it for reference only.
- **Formats on iOS:**
  - Prerendered HEVC loops are the simplest and smallest.
  - USDZ in RealityKit is interactive but heavier and needs more engineering.
  - Lottie is vector only, so it doesn't suit a 3D look.

## What the owner would set up

- A Move One account (Standard plan).
- An Upwork contract as work-for-hire, assigning all rights and the source .blend files.
- Blender (free).
- Someone with good form to film.

## Prototype

A rough test render made in Blender on Dec 1: a 2-second bench press loop and a front and back body map. It's on the Sprint mockups page, under Demos.

The figure is built from simple shapes to show the look: a matte figure on black, with coral on the working muscles. A real human model would replace it.

## Sources

- https://exercisedb.gumroad.com/l/exercisedb
- https://api.musclewiki.com/pricing.md
- https://api.musclewiki.com/api-terms
- https://hyperhuman.cc/exercise-video-api
- https://workoutlabs.com/exercise-illustrations-licensing/
- https://www.upwork.com/hire/3d-animators/cost/
- https://helpx.adobe.com/en/creative-cloud/faq/mixamo-faq.html
- https://static.makehumancommunity.org/about/license.html
- https://www.reallusion.com/license/content.html
- https://www.daz3d.com/interactive-license-info
- https://docs.move.ai/knowledge/move-ai-pricing-plans-credits
- https://rokoko.com/pricing/
- https://github.com/Jsplice/MuscleMap
- https://github.com/Z-Anatomy/The-blend
- https://help.hevyapp.com/hc/en-us/articles/35688251991575-Hevy-Exercise-Library-400-Exercises-and-Custom-Exercises
- https://fitbod.me/about-fitbod-exercises

Not verified:
- ExerciseDB tier prices
- Gymvisual pricing (quote only)
- Rokoko Vision's commercial terms
- What Strong, Future and Ladder use for demos
