#!/bin/bash
# Disposable simulator, no accounts or imported data. Only synthetic demo frames leave the runner.
set -euo pipefail
id=$1
dir="$RUNNER_TEMP/screens"
bundle=com.skyhuddle.bruut
mkdir "$dir"
xcrun simctl install "$id" "$RUNNER_TEMP/derived/Build/Products/Debug-iphonesimulator/GymMaxx.app"
xcrun simctl status_bar "$id" override --time 9:41 --dataNetwork wifi --wifiBars 3 --cellularBars 4 --batteryState charged --batteryLevel 100 || true
note="$(xcrun simctl get_app_container "$id" "$bundle" data)/Library/Caches/screen-stage.txt"
# The page has appeared; its first frame may not have: on a busy runner a slow page was still behind the launch
# screen when its picture was taken. "drawn" is written once the app's main thread is free again. Never fatal:
# the picture is taken anyway, and the log says it can't be trusted.
drawn() {
  local i
  for i in {1..8}; do
    if grep -q "^drawn" "$note" 2>/dev/null; then return 0; fi
    sleep 1
  done
  echo "NOT DRAWN $1: its first frame was not confirmed, so check the picture"
  sed 's/^/STAGE /' "$note" 2>/dev/null | tail -20 || true
}
# Every main screen and each rebuilt page: Home and what it opens, the logger, Progress, Health with its
# calculators and measurements (build 25), and the profile's pages. The app stages each by its name and
# stops on a name it doesn't know, so a stale one is no picture of Home.
for screen in setup home library plans programs preview logger loggerPad loggerMid loggerPlates loggerPlatesOdd loggerEZ loggerDumbbells loggerGreen done doneNormal doneShort share progress calendar lift records health steps body water profile settings \
  program programWaves editor howto customExercise loggerEmpty record progressDoors allLifts muscles volume supplements weighIns \
  calculators calcMaintenance calcPad calcProtein calcMacros calcBmi calcBodyFat calcFfmi calcMax calcScore \
  measurements measureLog measurePad measureFilled bodyPart \
  equipment iconPicker prfBody prfHealth prfNotifications prfFeel prfPrivacy prfTerms prfEdit prfData prfExport prfErase prfVoice prfLessons \
  workoutEdit; do
  # The body-weight and drink samples are relative to the simulator clock.
  # Match those headers to that clock, not to Sunday's training fixture.
  stamp=2026-12-06T07:42
  case "$screen" in health|body|water|weighIns|supplements|calc*|measure*|bodyPart) stamp=$(date '+%Y-%m-%dT%H:%M');; esac
  args=(-uiTesting -onboarded YES -firstWorkoutDone YES -waterOz 58 -userName Sam -untrainedToday -stepsToday 7412 -homeNow "$stamp" -homeWeek xoxox-p -demoAtHomeNow -screen "$screen")
  case "$screen" in
    setup) args=(-uiTesting -testAccess -chooseMode -onboarded NO -firstWorkoutDone NO -healthOff YES);;
    home|plans|preview|library|health|editor|howto|customExercise) args+=(-program "6-Day Push Pull Legs" -programDone 1);;
  esac
  xcrun simctl terminate "$id" "$bundle" >/dev/null 2>&1 || true
  if [[ -f "$note" ]]; then : > "$note"; fi
  xcrun simctl launch "$id" "$bundle" "${args[@]}"
  sleep 4
  if [[ "$screen" != setup ]]; then
    want="^root $screen"
    case "$screen" in logger*|done*|record|share) want="^ready";; esac
    for i in {1..20}; do
      if grep -q "$want" "$note" 2>/dev/null; then break; fi
      sleep 1
    done
    grep -q "$want" "$note" || { echo "No stage confirmation for $screen"; sed 's/^/STAGE /' "$note" 2>/dev/null | tail -20; exit 1; }
    drawn "$screen"
  fi
  sleep 2
  xcrun simctl io "$id" screenshot "$dir/$screen.png" 2>/dev/null
  test -s "$dir/$screen.png"
  echo "Captured $screen"
done
# Home's other states, for the side-by-side with the prototype: done with a
# record, a rest day, a workout under way, first use, no program, kilograms
# and the tiles below the card. Same demo lifter and fixed moment.
shoot() {
  local name=$1 want=$2
  shift 2
  xcrun simctl terminate "$id" "$bundle" >/dev/null 2>&1 || true
  if [[ -f "$note" ]]; then : > "$note"; fi
  xcrun simctl launch "$id" "$bundle" "$@"
  sleep 4
  for i in {1..20}; do
    if grep -q "$want" "$note" 2>/dev/null; then break; fi
    sleep 1
  done
  grep -q "$want" "$note" || { echo "No stage confirmation for $name"; sed 's/^/STAGE /' "$note" 2>/dev/null | tail -20; exit 1; }
  drawn "$name"
  sleep 2
  xcrun simctl io "$id" screenshot "$dir/$name.png" 2>/dev/null
  test -s "$dir/$name.png"
  echo "Captured $name"
}
lifter=(-uiTesting -onboarded YES -waterOz 58 -userName Sam -stepsToday 7412 -homeNow 2026-12-06T07:42 -homeWeek xoxox-p -demoAtHomeNow)
ppl=(-program "6-Day Push Pull Legs" -programDone 1)
shoot home-done "^root home" "${lifter[@]}" "${ppl[@]}" -firstWorkoutDone YES -trainedToday -trainedRecord -screen home
shoot home-rest "^root home" "${lifter[@]}" "${ppl[@]}" -firstWorkoutDone YES -untrainedToday -restDay YES -screen home
shoot home-live "^ready" "${lifter[@]}" "${ppl[@]}" -firstWorkoutDone YES -untrainedToday -seedProgramRun -screen homeActive
shoot home-first "^root home" "${lifter[@]}" "${ppl[@]}" -firstWorkoutDone NO -untrainedToday -screen home
shoot home-free "^root home" "${lifter[@]}" -firstWorkoutDone YES -untrainedToday -screen home
shoot home-kg "^root home" "${lifter[@]}" "${ppl[@]}" -firstWorkoutDone YES -untrainedToday -weightUnit kg -screen home
shoot home-scroll "^root home" "${lifter[@]}" "${ppl[@]}" -firstWorkoutDone YES -untrainedToday -homeScrolled -screen home
# Between Home's card and its foot: Coming up, This week and Your routines.
shoot home-middle "^root home" "${lifter[@]}" "${ppl[@]}" -firstWorkoutDone YES -untrainedToday -homeMiddle -screen home
# Another day on Home's card: Friday, trained, with See workout.
shoot home-past-day "^root home" "${lifter[@]}" "${ppl[@]}" -firstWorkoutDone YES -untrainedToday -homeDay 4 -screen home
# Health at its foot: the last line clears the nav (Progress's is
# progressDoors, above).
shoot health-scroll "^root health" "${lifter[@]}" "${ppl[@]}" -firstWorkoutDone YES -untrainedToday -homeScrolled -screen health
# Build 25's cards between Health's ends, with nothing logged yet, in
# kilograms, and at a large text size.
now="$(date '+%Y-%m-%dT%H:%M')"
fresh=(-uiTesting -onboarded YES -firstWorkoutDone YES -waterOz 58 -userName Sam -untrainedToday -stepsToday 7412 -homeNow "$now" -demoAtHomeNow)
large=(-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityL)
shoot health-mid "^root health" "${fresh[@]}" -homeMiddle -screen health
shoot health-empty "^root health" "${fresh[@]}" -bodyNone -supplementsNone -homeScrolled -screen health
shoot measurements-empty "^root measurements" "${fresh[@]}" -bodyNone -screen measurements
shoot measure-kg "^root measureLog" "${fresh[@]}" -weightUnit kg -screen measureLog
shoot calc-kg "^root calcMaintenance" "${fresh[@]}" -weightUnit kg -screen calcMaintenance
shoot health-large "^root health" "${fresh[@]}" "${large[@]}" -homeMiddle -screen health
shoot calculators-large "^root calculators" "${fresh[@]}" "${large[@]}" -screen calculators
shoot measurements-large "^root measurements" "${fresh[@]}" "${large[@]}" -screen measurements
shoot measure-large "^root measureLog" "${fresh[@]}" "${large[@]}" -screen measureLog
shoot profile-large "^root profile" "${fresh[@]}" "${large[@]}" -screen profile
# Home's foot with a workout under way: the Library without an empty
# workout and Quick log, clear of the rest pill too.
shoot home-live-scroll "^ready" "${lifter[@]}" "${ppl[@]}" -firstWorkoutDone YES -untrainedToday -seedProgramRun -homeScrolled -screen homeActive
# Build 26: the plate panel in kilograms, and at a large text size.
shoot plates-kg "^ready" "${fresh[@]}" -weightUnit kg -screen loggerPlates
shoot ez-kg "^ready" "${fresh[@]}" -weightUnit kg -screen loggerEZ
shoot dumbbells-kg "^ready" "${fresh[@]}" -weightUnit kg -screen loggerDumbbells
shoot plates-large "^ready" "${fresh[@]}" "${large[@]}" -screen loggerPlates
# Build 28: the logger's header and the edit page at a large text size.
shoot logger-large "^ready" "${fresh[@]}" "${large[@]}" -screen logger
shoot workout-edit-large "^root workoutEdit" "${fresh[@]}" "${large[@]}" -screen workoutEdit
# Build 27: Home's card on dumbbells; Health's Supplements card by time of day in each state (empty,
# part way, all taken, eight, a full morning, long names and doses), the
# protein calculator on lean bulk and on cut, and pull to refresh at ready
# (staged, -refreshStage), with Reduce Motion too.
shoot supp-empty "^root health" "${fresh[@]}" -supplementsNone -screen health
shoot supp-partway "^root health" "${fresh[@]}" -supplementsDemo partway -screen health
shoot supp-all "^root health" "${fresh[@]}" -supplementsDemo all -screen health
shoot supp-eight "^root health" "${fresh[@]}" -supplementsDemo eight -screen health
shoot supp-morning "^root health" "${fresh[@]}" -supplementsDemo eightMorning -screen health
shoot supp-long "^root health" "${fresh[@]}" -supplementsDemo long -screen health
shoot protein-bulk "^root calcProtein" "${fresh[@]}" -proteinGoal bulk -screen calcProtein
shoot protein-cut "^root calcProtein" "${fresh[@]}" -proteinGoal cut -screen calcProtein
shoot home-dumbbells "^root home" "${lifter[@]}" -program "Dumbbell Push Pull Legs" -programDone 1 -firstWorkoutDone YES -untrainedToday -screen home
shoot refresh-ready "^root home" "${lifter[@]}" "${ppl[@]}" -firstWorkoutDone YES -untrainedToday -refreshStage threshold -screen home
shoot refresh-loading "^root home" "${lifter[@]}" "${ppl[@]}" -firstWorkoutDone YES -untrainedToday -refreshStage loading -refreshAge 0.8 -screen home
shoot refresh-done "^root home" "${lifter[@]}" "${ppl[@]}" -firstWorkoutDone YES -untrainedToday -refreshStage done -screen home
shoot refresh-ready-rm "^root home" "${lifter[@]}" "${ppl[@]}" -firstWorkoutDone YES -untrainedToday -reduceMotion YES -refreshStage threshold -screen home
# Build 29: the finish receipt's first-ever state (a fresh log: Workout 1,
# today's plan: a program day needs a program run to open),
# and the receipt and Share at a large text size.
shoot done-first "^ready" -uiTesting -onboarded YES -firstWorkoutDone NO -waterOz 58 -userName Sam -stepsToday 7412 \
  -homeNow 2026-12-07T07:42 -homeWeek ------- -demoAtHomeNow -screen doneFirst
shoot done-large "^ready" "${lifter[@]}" -firstWorkoutDone YES -untrainedToday "${large[@]}" -screen done
shoot share-large "^ready" "${lifter[@]}" -firstWorkoutDone YES -untrainedToday "${large[@]}" -screen share
# Build 29: onboarding, step by step (it has no stage note: a fixed wait),
# unanswered, with the keyboard, the home gym's stations, and the Units page.
# The days answer is a plist integer: a bare 6 arrives as a string, which the
# plan and the week's target read as no answer (4 days).
plain() {
  local name=$1
  shift
  xcrun simctl terminate "$id" "$bundle" >/dev/null 2>&1 || true
  xcrun simctl launch "$id" "$bundle" "$@"
  sleep 7
  xcrun simctl io "$id" screenshot "$dir/$name.png" 2>/dev/null
  test -s "$dir/$name.png"
  echo "Captured $name"
}
ob=(-uiTesting -onboarded NO -firstWorkoutDone NO -userName Sam -goal 1 -experience 1 -daysPerWeek '<integer>6</integer>' -kitPlace 0 -gymKind 0 -homeNow 2026-12-07T07:42 -demoAtHomeNow)
for n in 1 2 3 4 5 6 7; do
  plain "ob-$n" "${ob[@]}" -obStep "$n"
done
plain ob-2-unanswered "${ob[@]}" -obStep 2 -obUnanswered YES
plain ob-1-keyboard "${ob[@]}" -obStep 1 -obKeyboard YES
plain ob-5-home "${ob[@]}" -obStep 5 -kitPlace 1 -gymKind 1
plain ob-7-large "${ob[@]}" "${large[@]}" -obStep 7
shoot units "^root prfUnits" "${fresh[@]}" -screen prfUnits
shoot units-large "^root prfUnits" "${fresh[@]}" "${large[@]}" -screen prfUnits
# Build 29, part 2: the set pad on weight (loggerPad, above) and reps, in
# kilograms and at a large text size; rest running under the pad, rest over
# (Go) in the dock and on the pill beside the nav; a superset; a bodyweight
# lift; the body-weight pad; and the set table in each kit.
shoot pad-reps "^ready" "${lifter[@]}" -firstWorkoutDone YES -untrainedToday -screen loggerPadReps
shoot pad-kg "^ready" "${fresh[@]}" -weightUnit kg -screen loggerKgPad
shoot pad-large "^ready" "${fresh[@]}" "${large[@]}" -screen loggerPad
shoot pad-rest "^ready" "${lifter[@]}" -firstWorkoutDone YES -untrainedToday -screen loggerRestPad
shoot rest-go "^ready" "${lifter[@]}" -firstWorkoutDone YES -untrainedToday -screen loggerGo
shoot home-go "^ready" "${lifter[@]}" "${ppl[@]}" -firstWorkoutDone YES -untrainedToday -seedProgramRun -screen homeGo
shoot table-superset "^ready" "${lifter[@]}" -firstWorkoutDone YES -untrainedToday -screen loggerSuperset
shoot table-bodyweight "^ready" "${lifter[@]}" -firstWorkoutDone YES -untrainedToday -screen loggerBodyweight
shoot table-kg "^ready" "${fresh[@]}" -weightUnit kg -screen logger
shoot body-pad "^root logSheet" "${fresh[@]}" -screen logSheet
# New in build 30 and not yet proven in this walk: taken last and never fatal,
# so a stage that fails to confirm costs only its own picture.
( shoot prfWater "^root prfWater" "${fresh[@]}" -screen prfWater ) || echo "Skipped prfWater"
( shoot loggerSwap "^ready" "${fresh[@]}" -screen loggerSwap ) || echo "Skipped loggerSwap"
# Small, inspectable previews of the same demo screens for reviewers without artifact access.
for shot in "$dir"/*.png; do
  sips -Z 680 -s format jpeg -s formatOptions 78 "$shot" --out "$RUNNER_TEMP/thumb.jpg" >/dev/null
  base64 -i "$RUNNER_TEMP/thumb.jpg" -b 3072 | sed "s/^/PREVIEW $(basename "$shot" .png) /"
  echo
done
