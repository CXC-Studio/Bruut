#!/bin/bash
# Renders the main screens on a booted Simulator for design review, with no
# UI-test taps: each launch passes -screen to open one screen (RootView's
# stageForScreens), waits, and saves a screenshot.
# Usage: Scripts/screens.sh <simulator udid> <path to the built .app> <out dir>
set -u
UDID="$1"; APP="$2"; OUT="$3"
BUNDLE=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$APP/Info.plist")
EXE=$(/usr/libexec/PlistBuddy -c "Print :CFBundleExecutable" "$APP/Info.plist")
mkdir -p "$OUT"
xcrun simctl bootstatus "$UDID" -b
xcrun simctl status_bar "$UDID" override --time 9:41 --dataNetwork wifi --wifiBars 3 --cellularBars 4 --batteryState charged --batteryLevel 100 || true
# The keyboard's first-run tip ("Speed up your typing by sliding your
# finger…") covers the keyboard on a fresh Simulator: mark it as seen, so
# the name step's keyboard stop shows the keyboard.
xcrun simctl spawn "$UDID" defaults write com.apple.Preferences DidShowContinuousPathIntroduction -bool true || true
xcrun simctl spawn "$UDID" defaults write com.apple.Preferences KeyboardContinuousPathEnabled -bool false || true
xcrun simctl spawn "$UDID" defaults write com.apple.keyboard.ContinuousPath DidShowContinuousPathIntroduction -bool true || true
xcrun simctl install "$UDID" "$APP"

TRAINED="-uiTesting -onboarded YES -firstWorkoutDone YES -healthOff NO -waterOz 58"
NEW="-uiTesting -onboarded YES -firstWorkoutDone NO -waterOz 58"
PPL="-program 6-Day_Push_Pull_Legs"
# Progress reads the trained account on Training Max Waves, whose week
# (Mon, Wed, Fri, Sat) is the demo log's, so planned days show their dot.
WAVES="-program Training_Max_Waves"
# Home as the owner's phone showed it: a day not yet trained (whatever
# hour the walk runs at), 312 steps, no water, and no sleep in Health, so
# no readiness. -programDone picks the program's day: 1 is PPL's
# "Pull · deadlift", 0 its "Push · bench".
OWNERX="-uiTesting -onboarded YES -firstWorkoutDone YES -healthOff YES -waterOz 0 -untrainedToday -userName Sam"
OWNER="$OWNERX -stepsToday 312"
# Home's workout card (home.html, CE2) reads the week and the hour, so the
# walk fixes them (HomeDemo, UI tests only): -homeNow is the moment Home
# reads, -homeWeek the week Monday first (x trained, p planned, - neither).
# AM is home-1.png: Sunday 7:42 AM, Mon, Wed and Fri trained, Sunday the
# 4th of 4. PM is home-2.png: the same Sunday at 6:24 PM, trained.
AM="-homeNow 2026-12-06T07:42 -homeWeek x-x-x-p"
PM="-homeNow 2026-12-06T18:24 -homeWeek x-x-x-x"

# The app's notes on a staged stop (ScreenStage, -uiTesting only): it
# writes "ready <piece>" to its Caches once the logger, the pad, Done, the
# editor or the workout bar is on screen. The container stays put across
# launches.
DATA=$(xcrun simctl get_app_container "$UDID" "$BUNDLE" data 2>/dev/null || true)
NOTE="${DATA:+$DATA/Library/Caches/screen-stage.txt}"

shot() {
  local name="$1"; shift
  # Word-split the arguments, then put the program name's spaces back.
  local args=()
  for a in $*; do args+=("${a//_/ }"); done
  # STAGED=1: wait (up to 40 s more) for the app's "ready" note, then let
  # the frame settle. The note's lines go in the log either way.
  # Any other -screen stop (not the widget gallery, which draws no tabs)
  # waits (up to 40 s more) for "root", the tabs' first appearance: on a
  # freshly booted small iPhone the first launch was still on the launch
  # screen after the wait.
  local want=""
  if [ -n "$NOTE" ]; then
    if [ -n "${STAGED:-}" ]; then want="^ready"; else case " $* " in *" -screen widgets"*) ;; *" -screen "*) want="^root";; esac; fi
  fi
  local notes="" attempt waited
  for attempt in 1 2; do
    xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
    [ -n "$NOTE" ] && rm -f "$NOTE"
    xcrun simctl launch "$UDID" "$BUNDLE" "${args[@]}" >/dev/null
    # Stops staged after launch (a cover, a set logged) get longer: on a
    # busy runner the first frame alone can take several seconds.
    sleep "${WAIT:-7}"
    [ -n "$want" ] || break
    waited=0
    while ! grep -q "$want" "$NOTE" 2>/dev/null && [ "$waited" -lt 40 ]; do sleep 2; waited=$((waited + 2)); done
    [ "$waited" -gt 0 ] && sleep 3
    if [ -n "${STAGED:-}" ] || [ "$waited" -gt 0 ]; then
      notes="$notes [try $attempt: $(tr '\n' ';' < "$NOTE" 2>/dev/null)waited ${waited}s]"
    fi
    grep -q "$want" "$NOTE" 2>/dev/null && break
    # Still not there after the wait (a launch stuck on its launch screen,
    # or a stop whose later steps never ran): put the app's main thread in
    # the log, then launch it once more.
    local pid
    pid=$(pgrep -n -x "$EXE" 2>/dev/null || true)
    if [ -n "$pid" ]; then
      echo "stuck $name (try $attempt): the main thread of $EXE ($pid)"
      stack_of "$pid" "$name-try$attempt"
    fi
  done
  # Drawn, but the app's main thread stopped answering (MainWatch, the
  # workout stops) and hadn't answered again: its stack goes in the log too.
  if [ -n "$NOTE" ] && grep -q "main blocked" "$NOTE" 2>/dev/null && ! grep -q "main answered" "$NOTE" 2>/dev/null; then
    local busy
    busy=$(pgrep -n -x "$EXE" 2>/dev/null || true)
    if [ -n "$busy" ]; then
      echo "blocked $name: the main thread of $EXE ($busy)"
      stack_of "$busy" "$name-blocked"
    fi
  fi
  xcrun simctl io "$UDID" screenshot --type=png "$OUT/$name.png" >/dev/null 2>&1 && echo "saved $name$notes"
}

# The app's main thread, sampled: the whole report in the run's artifact
# under stacks/, the app's own frames and the innermost ones in the log.
# sample writes its report to the file it's given (on its own it puts it in
# /tmp and prints only where); without the debug entitlement it needs root,
# so it's tried with sudo next. The main thread is the report's first
# thread (it runs from dyld's start into UIApplicationMain); it's labelled
# with whatever queue it's on, which isn't always com.apple.main-thread.
stack_of() {
  local pid="$1" tag="$2" report
  mkdir -p "$OUT/stacks"
  report="$OUT/stacks/$tag.txt"
  sample "$pid" 2 -file "$report" >"$report.log" 2>&1 \
    || sudo -n sample "$pid" 2 -file "$report" >>"$report.log" 2>&1 || true
  if [ -s "$report" ]; then
    awk '/^    [0-9]+ Thread_/{t++} t==1' "$report" > "$report.main"
    head -n 1 "$report.main" | sed 's/^/  /'
    grep "GymMaxx.debug.dylib" "$report.main" | sed -E 's/^[ +!:|]*/  app: /' | head -n 20
    tail -n 8 "$report.main" | sed -E 's/^[ +!:|]*/  top: /'
  else
    echo "  sample wrote no report:"; sed 's/^/  /' "$report.log" | head -n 8
  fi
  tr '\n' ';' < "$NOTE" 2>/dev/null | sed 's/^/  notes: /'; echo
}

# Train (AD1, design/bruut-ahead/train-tab.html): the owner's Sunday as
# Home draws it, the demo log pinned to that moment (-demoAtHomeNow: Mon,
# Wed and Fri trained), on the program the mockups draw (PPL's Pull day,
# its Mon, Wed, Fri and Sun as -homeWeek plans them). -trainCard picks the
# card in view (a day from Monday): Friday trained, next Monday to come.
TRAIN_AM="$OWNER $PPL -programDone 1 $AM -demoAtHomeNow"
TRAIN_PM="$TRAINED $PPL -programDone 2 -userName Sam -homeNow 2026-12-06T19:40 -homeWeek x-x-x-x -demoAtHomeNow"
TRAIN_REST="$OWNERX -stepsToday 150 $WAVES -homeNow 2026-12-05T09:10 -homeWeek x-x-x-p -demoAtHomeNow -restDay YES"
# The pages: the preview and the editor on your own plan (its superset
# and link circles), the logger on the demo's Push Day (last time from the
# demo lifter), the pad, two sets in with rest running, a record, Done.
TRAIN_PLAN="$OWNER $AM -demoAtHomeNow"
LOGGER="$TRAINED -userName Sam $AM -demoAtHomeNow"
train_shots() {
  local T="$1"
  shot "${T}train"                 $TRAIN_AM -screen train
  shot "${T}train-past"            $TRAIN_AM -trainCard 4 -screen train
  shot "${T}train-next"            $TRAIN_AM -trainCard 7 -screen train
  shot "${T}train-trained"         $TRAIN_PM -screen train
  shot "${T}train-rest"            $TRAIN_REST -screen train
  shot "${T}preview"               $TRAIN_PLAN -screen preview
  WAIT=12 STAGED=1 shot "${T}logger"        $LOGGER -screen logger
  WAIT=12 STAGED=1 shot "${T}logger-pad"    $LOGGER -screen loggerPad
  WAIT=12 STAGED=1 shot "${T}logger-rest"   $LOGGER -screen loggerMid
  WAIT=12 STAGED=1 shot "${T}done"          $LOGGER -screen done
}

# Kilograms, notes and your own lifts (9 Dec 2026). -weightUnit kg puts
# the app on kilograms for one launch (the launch arguments' domain): the
# logger with the kilogram keys (the point where Previous is) and plates,
# Done, the pages that show weights, Settings › Units and the kilogram kit.
# Then the notes (a set's and the workout's, the note sheet, Done) and the
# sheet to make a lift of your own and a search that finds one ("Yours").
KG="-weightUnit kg"
new_ui_se_shots() {
  local T="$1"
  WAIT=12 STAGED=1 shot "s190-$T-kg-logger"       $LOGGER $KG -screen logger
  WAIT=12 STAGED=1 shot "s191-$T-kg-logger-pad"   $LOGGER $KG -screen loggerPad
  WAIT=12 STAGED=1 shot "s192-$T-kg-done"         $LOGGER $KG -screen done
  WAIT=14 shot "s193-$T-kg-settings"              $HDATA $KG -screen settings
  WAIT=14 shot "s194-$T-kg-equipment"             $HDATA $KG -screen equipment
  WAIT=14 shot "s195-$T-kg-lift"                  $PROG $KG -screen lift
  WAIT=12 STAGED=1 shot "s196-$T-notes-logger"    $LOGGER -screen loggerNotes
  WAIT=12 STAGED=1 shot "s197-$T-notes-sheet"     $LOGGER -screen loggerNoteSheet
  WAIT=12 STAGED=1 shot "s198-$T-notes-done"      $LOGGER -screen doneNotes
  WAIT=12 shot "s199-$T-custom-exercise"          $LOGGER -screen customExercise
}
new_ui_shots() {
  WAIT=12 STAGED=1 shot s190-kg-logger        $LOGGER $KG -screen logger
  WAIT=12 STAGED=1 shot s191-kg-logger-pad    $LOGGER $KG -screen loggerPad
  WAIT=12 STAGED=1 shot s192-kg-logger-rest   $LOGGER $KG -screen loggerMid
  WAIT=12 STAGED=1 shot s193-kg-done          $LOGGER $KG -screen done
  WAIT=14 shot s194-kg-settings               $HDATA $KG -screen settings
  WAIT=14 shot s195-kg-equipment              $HDATA $KG -screen equipment
  shot s196-kg-train                          $TRAIN_AM $KG -screen train
  shot s197-kg-preview                        $TRAIN_PLAN $KG -screen preview
  shot s198-kg-program-waves                  $TRAINED $WAVES -userName Sam $AM -homeWeek x-x-x-p -demoAtHomeNow $KG -screen programWaves
  WAIT=12 shot s200-kg-progress               $PROG $KG -screen progress
  WAIT=14 shot s201-kg-lift                   $PROG $KG -screen lift
  WAIT=14 shot s202-kg-calendar               $PROG $KG -screen calendar
  WAIT=14 shot s203-kg-records                $PROG $KG -screen records
  WAIT=14 shot s204-kg-badges                 $PROG $KG -screen badges
  WAIT=14 shot s205-kg-recap                  $PROG $KG -screen recap
  WAIT=16 shot s206-kg-year-pounds            $PROG $KG -yearPage 2 -screen yearInIron
  WAIT=12 shot s207-kg-profile                $HDATA $KG -screen profile
  WAIT=12 shot s208-kg-body                   $HDATA $KG -screen body
  shot s209-kg-live-banner                    -uiTesting -onboarded YES $KG -screen widgets8
  WAIT=12 STAGED=1 shot s210-notes-logger     $LOGGER -screen loggerNotes
  WAIT=12 STAGED=1 shot s211-notes-sheet      $LOGGER -screen loggerNoteSheet
  WAIT=12 STAGED=1 shot s212-notes-done       $LOGGER -screen doneNotes
  WAIT=12 shot s213-custom-exercise           $LOGGER -screen customExercise
  WAIT=12 shot s214-library-yours             $LOGGER -customDemo YES -screen libraryCustom
}

# Progress (the Bento tab, design/bruut-ahead/progress-tab.html ?shot=C) and
# its pages, at the mockups' moment: Sunday 7:42 AM, Mon, Wed and Fri
# trained, Pull to do (the demo pinned to it, as Train's walk). The young
# logs: day one (nothing logged: no records, no badges) and the first week
# (-firstWeek: three workouts, no records yet).
PROG="$OWNER $PPL -programDone 1 $AM -demoAtHomeNow"
progress_se_shots() {
  local T="$1"
  WAIT=12 shot "s114-$T-progress"   $PROG -screen progress
  WAIT=14 shot "s115-$T-lift"       $PROG -screen lift
  WAIT=14 shot "s116-$T-calendar"   $PROG -screen calendar
  WAIT=16 shot "s117-$T-year"       $PROG -yearPage 7 -screen yearInIron
}
progress_shots() {
  WAIT=12 shot s07-progress           $PROG -screen progress
  WAIT=14 shot s19-progress-doors     $PROG -screen progressDoors
  WAIT=12 shot s112-progress-day-one  $NEW -stepsToday 0 -userName Sam $AM -screen progress
  WAIT=12 shot s113-progress-first-week $PROG -firstWeek -screen progress
  WAIT=14 shot s20-calendar           $PROG -screen calendar
  WAIT=14 shot s119-calendar-scrolled $PROG -screen calendarScrolled
  WAIT=14 shot s21-lift               $PROG -screen lift
  WAIT=14 shot s118-all-lifts         $PROG -screen allLifts
  WAIT=14 shot s22-records            $PROG -screen records
  WAIT=14 shot s23-badges             $PROG -screen badges
  WAIT=16 shot s24-badge-detail       $PROG -badgeDetail YES -screen badgeDetail
  WAIT=14 shot s25-muscles            $PROG -screen muscles
  WAIT=14 shot s26-recap              $PROG -screen recap
  WAIT=14 shot s27-muscle-callout     $PROG -screen muscleCallout
  WAIT=16 shot s28-year-in-iron       $PROG -screen yearInIron
  for n in 2 3 4 5 6 7; do
    WAIT=16 shot "s12$n-year-$n"      $PROG -yearPage $n -screen yearInIron
  done
  WAIT=16 shot s128-year-share        $PROG -yearShareCard -screen yearInIron
}

# Health (A, the Verdict tab, design/bruut-ahead/health-tab.html) and its
# pages (health-pages.html), at the mockups' moment: Sunday 4:12 PM, Pull to
# do on PPL (the demo log pinned to it), 7,412 steps and 58 oz. HDATA has
# the demo readiness and nights; HNONE is the owner's phone: no readiness
# or sleep in Apple Health and Bruut not yet asked (-healthAsk), so every
# page shows its no-data state.
HMOMENT="$PPL -programDone 1 -homeNow 2026-12-06T16:12 -homeWeek x-x-x-p -demoAtHomeNow -untrainedToday"
HDATA="-uiTesting -onboarded YES -firstWorkoutDone YES -healthOff NO -waterOz 58 -userName Sam $HMOMENT"
HNONE="-uiTesting -onboarded YES -firstWorkoutDone YES -healthOff YES -healthAsk YES -waterOz 58 -userName Sam $HMOMENT"
HTRAINED="-uiTesting -onboarded YES -firstWorkoutDone YES -healthOff NO -waterOz 58 -userName Sam $PPL -programDone 2 -homeNow 2026-12-06T19:40 -homeWeek x-x-x-x -demoAtHomeNow"
health_se_shots() {
  local T="$1"
  WAIT=10 shot "s140-$T-health"        $HDATA -screen health
  WAIT=10 shot "s141-$T-health-no-data" $HNONE -screen health
  WAIT=12 shot "s142-$T-water"         $HDATA -screen water
  WAIT=12 shot "s143-$T-body"          $HDATA -screen body
  WAIT=14 shot "s144-$T-log-sheet"     $HDATA -screen logSheet
  WAIT=12 shot "s145-$T-profile"       $HDATA -screen profile
  WAIT=14 shot "s148-$T-settings"      $HDATA -screen settings
  WAIT=14 shot "s149-$T-equipment"     $HDATA -screen equipment
}
health_shots() {
  WAIT=10 shot s08-health              $HDATA -screen health
  WAIT=10 shot s130-health-no-data     $HNONE -screen health
  WAIT=10 shot s131-health-hold        $HDATA -verdict hold -screen health
  WAIT=10 shot s132-health-back-off    $HDATA -verdict back-off -screen health
  WAIT=10 shot s133-health-rest        $HDATA -restDay YES -screen health
  WAIT=10 shot s134-health-trained     $HTRAINED -screen health
  WAIT=12 shot s29-readiness           $HDATA -screen readiness
  WAIT=12 shot s135-readiness-no-data  $HNONE -screen readiness
  WAIT=12 shot s136-sleep              $HDATA -screen sleep
  WAIT=12 shot s137-sleep-no-data      $HNONE -screen sleep
  WAIT=12 shot s36-steps               $HDATA -screen steps
  WAIT=12 shot s138-steps-no-data      $HDATA -stepsNone -healthAsk YES -screen steps
  WAIT=12 shot s34-water               $HDATA -screen water
  WAIT=14 shot s35-drink               $HDATA -screen drink
  WAIT=12 shot s30-body                $HDATA -screen body
  WAIT=12 shot s139-body-no-data       $HDATA -bodyNone -screen body
  WAIT=14 shot s31-log-sheet           $HDATA -screen logSheet
  WAIT=12 shot s32-supplements         $HDATA -screen supplements
  WAIT=12 shot s147-supplements-none   $HDATA -supplementsNone -screen supplements
  WAIT=12 shot s33-labs                $HDATA -screen labs
  WAIT=12 shot s146-labs-no-data       $HDATA -labsNone -screen labs
  WAIT=12 shot s09-profile             $HDATA -screen profile
  WAIT=14 shot s37-icon-picker         $HDATA -screen iconPicker
  WAIT=14 shot s148-settings           $HDATA -screen settings
  WAIT=14 shot s149-equipment          $HDATA -screen equipment
}

# Pull to refresh (W1 · Walker, DESIGN.md "Pull to refresh") staged at
# exact frames, no finger (-refreshStage, RefreshWalk.staged, UI tests
# only): resting, pulling 50 pt (and 58, the mockup strip's frame), 60 ms
# past the threshold, loading at two stride phases (0.7 and 1.06 s after
# letting go), done (0.33 s in) and closing (0.9 s), on Home's red wash and
# Health's black. Home's Start fades with the gap (RefreshWalk.slotOpacity).
refresh_shots() {
  local P="$1"
  local HOMEP="$OWNER $PPL -programDone 1 $AM -screen home"
  local HEALTHP="$HDATA -screen health"
  local where args
  for where in home health; do
    if [ "$where" = "home" ]; then args="$HOMEP"; else args="$HEALTHP"; fi
    WAIT=9 shot "${P}ptr-$where-1-rest"      $args -refreshStage rest
    # Start's slot half faded 12 pt into the pull, gone from 24 pt.
    WAIT=9 shot "${P}ptr-$where-2a-pull12"   $args -refreshStage pull -refreshPull 12
    WAIT=9 shot "${P}ptr-$where-2-pull50"    $args -refreshStage pull -refreshPull 50
    WAIT=9 shot "${P}ptr-$where-3-pull58"    $args -refreshStage pull -refreshPull 58
    WAIT=9 shot "${P}ptr-$where-4-threshold" $args -refreshStage threshold
    WAIT=9 shot "${P}ptr-$where-5-loading-a" $args -refreshStage loading -refreshAge 0.7
    WAIT=9 shot "${P}ptr-$where-6-loading-b" $args -refreshStage loading -refreshAge 1.06
    WAIT=9 shot "${P}ptr-$where-7-done"      $args -refreshStage done -refreshAge 0.33
    # The gap closing (0.6 s after done, 22 pt left): Start's slot still
    # out; then settled (0.9 s): the content back up and Start back.
    WAIT=9 shot "${P}ptr-$where-8-closing"   $args -refreshStage done -refreshAge 0.6
    WAIT=9 shot "${P}ptr-$where-9-settled"   $args -refreshStage done -refreshAge 0.9
  done
}

# The splash (S-AE · Split, DESIGN.md "Splash") held at exact moments
# (-splashAt, UI tests only) over Home in each week state, each with the
# plain Home it must end on: 3 of 4 on Sunday (home-1.png), 0 of 4 on a
# Monday, 1 of 4 on a Wednesday, the week done, a rest day readiness asked
# for (violet), and a new user with no program, who gets the fallback
# (S-A2 · Stamp). Then the Reduce Motion cross-fade, halfway.
S34="$OWNER $PPL -programDone 1 $AM"
S04="$OWNER $WAVES -homeNow 2026-11-30T07:42 -homeWeek p-p-pp-"
S14="$OWNER $WAVES -homeNow 2026-12-02T07:40 -homeWeek x-p-pp-"
S44="$TRAINED $PPL -programDone 1 -trainedToday -userName Sam $PM"
SREST="$OWNERX -stepsToday 410 $WAVES -homeNow 2026-12-05T09:10 -homeWeek x-x-x-p -restDay YES"
SNEW="$NEW -stepsToday 0 -userName Sam $AM"
splash_shots() {
  local at
  for at in 000 015 030 048 065 085 105; do
    shot "s150-splash-3of4-$at" $S34 -splashAt "${at:0:1}.${at:1:2}"
  done
  shot s150-splash-3of4-home $S34 -screen home
  shot s151-splash-0of4-048 $S04 -splashAt 0.48
  shot s151-splash-0of4-105 $S04 -splashAt 1.05
  shot s151-splash-0of4-home $S04 -screen home
  shot s152-splash-1of4-048 $S14 -splashAt 0.48
  shot s152-splash-1of4-105 $S14 -splashAt 1.05
  shot s152-splash-1of4-home $S14 -screen home
  shot s153-splash-4of4-048 $S44 -splashAt 0.48
  shot s153-splash-4of4-105 $S44 -splashAt 1.05
  shot s153-splash-4of4-home $S44 -screen home
  shot s154-splash-rest-048 $SREST -splashAt 0.48
  shot s154-splash-rest-105 $SREST -splashAt 1.05
  shot s154-splash-rest-home $SREST -screen home
  for at in 016 042 048 060 082 105; do
    shot "s155-splash-new-$at" $SNEW -splashAt "${at:0:1}.${at:1:2}"
  done
  shot s155-splash-new-home $SNEW -screen home
  shot s156-splash-3of4-reduce-motion-040 $S34 -splashAt 0.40 -reduceMotion YES
}

# Onboarding (R1, "The question leads"; DESIGN.md "Onboarding"): each step
# opened with -obStep and its answer picked (launch arguments, -uiTesting
# only), at the mockups' moment (Monday Dec 7, 7:41 AM, -homeNow): the name
# with its keyboard up (-obKeyboard), Goal before a pick (Continue grey and
# inert, -obUnanswered), each Kit answer (gym, home gym's stations,
# dumbbells' range and bench, bands), the payoff for a gym user and a
# dumbbells-only one and the "tomorrow" payoff after 8 PM, then the
# hand-off: the splash after the payoff held as Home arrives round the card
# (-splashHandoff), and the first Home it lands on. Bruut Pro over the first
# Home is s66.
OB="-uiTesting -onboarded NO -waterOz 58 -homeNow 2026-12-07T07:41"
OBA="$OB -userName Sam -goal 0 -experience 1 -daysPerWeek 4"
# After 8 PM: the first workout is tomorrow.
OBPM="-uiTesting -onboarded NO -waterOz 58 -homeNow 2026-12-07T21:10"
OBGYM="-kitPlace 0 -gymKind 0"
OBDB="-kitPlace 2 -gymKind 1 -homeKit bench -obRack dial-52"
OBHOME="-kitPlace 1 -gymKind 1 -homeKit rack,bench,incline,belt"
OBBANDS="-kitPlace 3 -gymKind 2"
# The waves at a new lifter's first day (wave 1, week 1, squat), as the
# payoff plans it, not the walk's usual wave 3 bench day.
HANDOFF="$NEW -userName Sam -daysPerWeek 4 -program Training_Max_Waves -waveDay 0 -waveWeek 0 -waveNumber 1 -stepsToday 312 -homeNow 2026-12-07T07:44"
onboarding_se_shots() {
  local T="$1"
  shot "s170-$T-ob-name"            $OB -obStep 1 -userName Sam
  WAIT=11 shot "s171-$T-ob-name-keyboard" $OB -obStep 1 -userName Sam -obKeyboard YES
  shot "s172-$T-ob-goal"            $OBA -obStep 2
  shot "s173-$T-ob-experience"      $OBA -obStep 3
  shot "s174-$T-ob-days"            $OBA -obStep 4
  shot "s175-$T-ob-kit"             $OBA $OBGYM -obStep 5
  shot "s176-$T-ob-kit-home-gym"    $OBA $OBHOME -obStep 5
  shot "s177-$T-ob-kit-dumbbells"   $OBA $OBDB -obStep 5
  shot "s178-$T-ob-kit-bands"       $OBA $OBBANDS -obStep 5
  shot "s179-$T-ob-health"          $OBA $OBGYM -obStep 6
  shot "s180-$T-ob-payoff"          $OBA $OBGYM -obStep 7 -obTomorrow NO
  shot "s181-$T-ob-payoff-dumbbells" $OBA $OBDB -obStep 7 -obTomorrow NO
}
onboarding_shots() {
  shot s57-ob-name                  $OB -obStep 1 -userName Sam
  # The keyboard's first-run tip still came up once with the defaults
  # above: it shows the first time a keyboard opens on a Simulator, so the
  # keyboard opens once before the stop, and the stop's shot replaces it.
  WAIT=11 shot s57b-ob-name-keyboard $OB -obStep 1 -userName Sam -obKeyboard YES
  WAIT=11 shot s57b-ob-name-keyboard $OB -obStep 1 -userName Sam -obKeyboard YES
  shot s58-ob-goal                  $OBA -obStep 2
  shot s58b-ob-goal-unanswered      $OBA -obStep 2 -obUnanswered YES
  shot s59-ob-experience            $OBA -obStep 3
  shot s60-ob-days                  $OBA -obStep 4
  shot s61-ob-kit                   $OBA $OBGYM -obStep 5
  shot s72-ob-kit-home-gym          $OBA $OBHOME -obStep 5
  shot s62-ob-kit-dumbbells         $OBA $OBDB -obStep 5
  shot s67-ob-kit-bands             $OBA $OBBANDS -obStep 5
  shot s63-ob-health                $OBA $OBGYM -obStep 6
  shot s64-ob-payoff                $OBA $OBGYM -obStep 7 -obTomorrow NO
  shot s65-ob-payoff-dumbbells      $OBA $OBDB -obStep 7 -obTomorrow NO
  shot s68-ob-payoff-tomorrow       $OBPM -userName Sam -goal 0 -experience 1 -daysPerWeek 4 $OBGYM -obStep 7 -obTomorrow YES
  shot s69-ob-handoff               $HANDOFF -splashHandoff YES -splashAt 0.83
  shot s69b-ob-handoff-home         $HANDOFF -screen home
}

# Home (nav-30, mockups/nav-iter/nav-30-spec.md) in its states, with
# the mockup's numbers: 2,310 steps and 58 oz, Sunday 7:42 AM on PPL's
# Push day, Mon, Wed and Fri trained (the last one this week). Then done
# with a record, the rest day after a full week, day one, under way, a long
# name, and the glance under the first screen (-homeScrolled).
HOME_A="-uiTesting -onboarded YES -firstWorkoutDone YES -healthOff YES -waterOz 58 -stepsToday 2310 -untrainedToday -userName Sam $PPL -programDone 0 $AM -demoAtHomeNow"
HOME_C="-uiTesting -onboarded YES -firstWorkoutDone YES -healthOff YES -waterOz 58 -stepsToday 2310 -userName Sam $PPL -programDone 0 -trainedToday -trainedRecord $PM -demoAtHomeNow"
HOME_D="-uiTesting -onboarded YES -firstWorkoutDone YES -healthOff YES -waterOz 58 -stepsToday 2310 -untrainedToday -userName Sam $WAVES -homeNow 2026-12-06T10:05 -homeWeek x-x-xx- -demoAtHomeNow"
HOME_E="-uiTesting -onboarded YES -firstWorkoutDone NO -healthOff YES -waterOz 0 -stepsToday 0 -userName Sam $PPL -programDone 0 -homeNow 2026-12-06T07:42"
HOME_F="-uiTesting -onboarded YES -firstWorkoutDone YES -healthOff YES -waterOz 58 -stepsToday 2310 -untrainedToday -userName Sam -program Tiered_LP -programDone 1 $AM -demoAtHomeNow"
home_shots() {
  local p="$1"
  WAIT=10 shot "${p}a-push-day"        $HOME_A -screen home
  shot "${p}a-glance"                  $HOME_A -homeScrolled -screen home
  shot "${p}c-done-record"             $HOME_C -screen home
  shot "${p}d-rest"                    $HOME_D -screen home
  shot "${p}e-day-one"                 $HOME_E -screen home
  shot "${p}f-long-name"               $HOME_F -screen home
  WAIT=12 STAGED=1 shot "${p}b-under-way" $TRAINED $PPL -userName Sam -screen homeActive
}

# Warm up once: the first launch after install is slow.
xcrun simctl launch "$UDID" "$BUNDLE" $TRAINED >/dev/null; sleep 15
# A small iPhone the walk has just created and booted is busy for a while
# after: give it longer before the first stop.
[ "${SET:-all}" = "small" ] && sleep 45

# The smallest iPhone (screens.yml boots one and passes SET=small and the
# device as TAG): Home's first screen in each state, to show it fits above
# the nav there too. Then stop.
if [ "${SET:-all}" = "small" ]; then
  T="${TAG:-small}"
  if [ "${ONLY:-all}" = "motion" ]; then
    refresh_shots "s160-$T-"
    xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
    exit 0
  fi
  if [ "${ONLY:-all}" = "onboarding" ]; then
    onboarding_se_shots "$T"
    xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
    exit 0
  fi
  if [ "${ONLY:-all}" = "progress" ]; then
    progress_se_shots "$T"
    xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
    exit 0
  fi
  if [ "${ONLY:-all}" = "health" ]; then
    health_se_shots "$T"
    xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
    exit 0
  fi
  if [ "${ONLY:-all}" = "home" ]; then
    home_shots "s200-$T-home-"
    xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
    exit 0
  fi
  train_shots "s110-$T-"
  new_ui_se_shots "$T"
  # The program page's week card (s111 on the big phone) at SE width.
  shot "s110-$T-program"            $TRAINED $WAVES -userName Sam $AM -homeWeek x-x-x-p -demoAtHomeNow -screen programWaves
  if [ "${ONLY:-all}" = "train" ]; then
    xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
    exit 0
  fi
  shot "s80-$T-home-pull-deadlift"  $OWNER $PPL -programDone 1 $AM -screen home
  shot "s81-$T-home-push-upper"     $OWNER $PPL -programDone 0 $AM -screen home
  shot "s82-$T-home-trained"        $TRAINED $PPL -programDone 1 -trainedToday -userName Sam $PM -screen home
  shot "s96-$T-home-trained-record" $TRAINED $PPL -programDone 1 -trainedToday -trainedRecord -userName Sam $PM -screen home
  shot "s83-$T-home-day-one"        $NEW -stepsToday 0 -screen home
  shot "s84-$T-home-rest"           $TRAINED -restDay YES -screen home
  shot "s98-$T-home-rest-planned"   $OWNERX -stepsToday 150 $WAVES -homeNow 2026-12-01T09:10 -homeWeek x-p-pp- -screen home
  shot "s85-$T-home-long-lift"      $OWNER -program Dumbbell_Full_Body -programDone 1 $AM -screen home
  shot "s97-$T-home-long-title"     $OWNERX -stepsToday 1000 -program Tiered_LP -programDone 1 $AM -screen home
  progress_se_shots "$T"
  health_se_shots "$T"
  onboarding_se_shots "$T"
  refresh_shots "s160-$T-"
  # Done with its share sheet up: last, as it finishes a workout.
  WAIT=18 STAGED=1 shot "s157-$T-share" $LOGGER -screen share
  xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
  exit 0
fi

# ONLY=home: Home in its states (nav-30), then stop.
if [ "${ONLY:-all}" = "home" ]; then
  home_shots "s200-home-"
  xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
  exit 0
fi

# ONLY=onboarding: the onboarding steps, the hand-off and the Pro sheet.
if [ "${ONLY:-all}" = "onboarding" ]; then
  onboarding_shots
  WAIT=10 shot s66-pro-sheet $NEW -userName Sam -proSheet YES -screen home
  xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
  exit 0
fi

# ONLY=motion: pull to refresh's and the splash's frames, then stop.
if [ "${ONLY:-all}" = "motion" ]; then
  splash_shots
  refresh_shots "s160-"
  xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
  exit 0
fi

# ONLY=health: Health, its pages and Profile, then stop.
if [ "${ONLY:-all}" = "health" ]; then
  health_shots
  xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
  exit 0
fi

# ONLY=progress: Progress and its pages, then stop.
if [ "${ONLY:-all}" = "progress" ]; then
  progress_shots
  xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
  exit 0
fi

# Train and the pages under it first (ONLY=train stops after them).
train_shots "s04-"
WAIT=10 shot s99-train-waves      $OWNER $WAVES $AM -homeWeek x-x-x-p -demoAtHomeNow -screen train
shot s100-train-no-program        $OWNER $AM -demoAtHomeNow -screen train
WAIT=12 STAGED=1 shot s101-train-under-way $TRAINED $PPL -userName Sam -screen trainActive
shot s102-plans                   $TRAINED $PPL -userName Sam $AM -demoAtHomeNow -screen plans
shot s103-preview-program-day     $TRAIN_AM -screen preview
WAIT=12 STAGED=1 shot s104-editor          $TRAIN_PLAN -screen editor
WAIT=12 STAGED=1 shot s105-record          $LOGGER -screen record
WAIT=12 STAGED=1 shot s106-logger-empty    $LOGGER -screen loggerEmpty
shot s107-library                 $LOGGER -screen library
shot s108-howto                   $LOGGER -screen howtoDeadlift
shot s109-programs                $TRAINED $WAVES -userName Sam $AM -homeWeek x-x-x-p -demoAtHomeNow -screen programs
shot s111-program                 $TRAINED $WAVES -userName Sam $AM -homeWeek x-x-x-p -demoAtHomeNow -screen programWaves
new_ui_shots
if [ "${ONLY:-all}" = "train" ]; then
  xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
  exit 0
fi

# The four tabs (Home, Train, Progress, Health), Profile from the avatar,
# and a few states worth seeing.
shot s01-home         $TRAINED -screen home
shot s02-home-day-one $NEW -stepsToday 0 -screen home
shot s03-home-rest    $TRAINED -restDay YES -screen home
# The workout itself and what follows it, then the plan, the library and
# a how-to.
# Progress and the pages behind it. Pushed pages open after launch, so
# they get a longer wait.
progress_shots
# The muscle map with the chest picked (its callout), and Year in Iron.
# Health and the pages behind it, each with and without data, and
# Profile with its app icon picker.
health_shots
# Home's Steps and Water tiles in every style (Track and Bottle are s01):
# mid-day at 7,412 steps and 58 oz, then each style past its goal (2.7x the
# steps, two laps; 156 oz). The styles are launch arguments; demo only.
PAST="-uiTesting -onboarded YES -firstWorkoutDone YES -healthOff NO -waterOz 156 -stepsBest YES"
shot s38-home-hourly-loop     $TRAINED -stepsTileStyle hourly -waterTileStyle loop -screen home
shot s39-home-stride-glasses  $TRAINED -stepsTileStyle stride -waterTileStyle glasses -screen home
shot s40-home-track-loop-past $PAST -stepsTileStyle track -waterTileStyle loop -screen home
shot s41-home-hourly-glasses-past $PAST -stepsTileStyle hourly -waterTileStyle glasses -screen home
shot s42-home-stride-bottle-past  $PAST -stepsTileStyle stride -waterTileStyle bottle -screen home
# Home's workout card (CE2) in the owner's state (OWNER): home-1.png's
# morning (Pull, the whole figure on a leg day), the upper body on a day
# without legs, long first lifts, then the same day trained: no button,
# and the record strip when there's a record (home-2.png).
WAIT=10 shot s73-home-pull-deadlift $OWNER $PPL -programDone 1 $AM -screen home
shot s74-home-push-upper         $OWNER $PPL -programDone 0 $AM -screen home
shot s75-home-full-body-long-lift $OWNER -program Dumbbell_Full_Body -programDone 1 $AM -screen home
shot s76-home-pull-volume-long-lift $OWNER -program Dumbbell_Push_Pull_Legs -programDone 4 $AM -screen home
shot s77-home-trained-pull       $TRAINED $PPL -programDone 1 -trainedToday -userName Sam $PM -screen home
shot s86-home-trained-record     $TRAINED $PPL -programDone 1 -trainedToday -trainedRecord -userName Sam $PM -screen home
# The card's other states: a workout under way (the bar over the nav), a
# rest day the program planned (Tuesday on Training Max Waves, 1 of 4 and
# on track), the week already done before a rest day (Sunday, 4 of 4), an
# early week with nothing trained (Monday, 0 of 4), a 5th workout past the
# target, no program picked (no planned days), the comeback, and a long
# day name on two lines. The low step counts are for the walker's trail.
WAIT=12 STAGED=1 shot s87-home-under-way  $TRAINED $PPL -userName Sam -screen homeActive
shot s88-home-rest-planned       $OWNERX -stepsToday 150 $WAVES -homeNow 2026-12-01T09:10 -homeWeek x-p-pp- -screen home
shot s89-home-week-done-rest     $OWNERX -stepsToday 0 $WAVES -homeNow 2026-12-06T10:05 -homeWeek x-x-xx- -screen home
shot s90-home-early-week         $OWNER $WAVES -homeNow 2026-11-30T07:42 -homeWeek p-p-pp- -screen home
shot s91-home-extra-session      $OWNER $PPL -programDone 1 -homeNow 2026-12-05T07:42 -homeWeek xx-xxp- -screen home
shot s92-home-no-program         $OWNER $AM -screen home
shot s93-home-comeback           $TRAINED -lapsed -userName Sam -screen home
shot s94-home-long-title         $OWNERX -stepsToday 1000 -program Tiered_LP -programDone 1 $AM -screen home
# The widgets (phase 6): a Home Screen widget can't be opened by a launch
# argument, so the app's gallery (WidgetGalleryView, -uiTesting only) draws
# the extension's own faces at the widgets' sizes with the mockups' demo
# numbers. A picture of the faces, not the system's widgets.
GALLERY="-uiTesting -onboarded YES"
shot s43-widgets-steps-track      $GALLERY -screen widgets1
shot s44-widgets-steps-hourly-stride $GALLERY -screen widgets2
shot s45-widgets-steps-medium-large $GALLERY -screen widgets3
shot s46-widgets-water-bottle-loop $GALLERY -screen widgets4
shot s47-widgets-water-loop-glasses $GALLERY -screen widgets5
shot s48-widgets-water-medium     $GALLERY -screen widgets6
shot s49-widgets-lock-screen      $GALLERY -screen widgets7
shot s50-live-banner-1            $GALLERY -screen widgets8
shot s51-live-banner-2            $GALLERY -screen widgets9
shot s52-live-banner-island       $GALLERY -screen widgets10
shot s53-island-expanded          $GALLERY -screen widgets11
shot s54-island-expanded-compact  $GALLERY -screen widgets12
shot s55-island-compact           $GALLERY -screen widgets13
shot s56-island-minimal           $GALLERY -screen widgets14
# The rectangular Lock Screen Steps face before and after its even
# spacing, and the small Track widget's walker from 0 steps round the lane.
shot s78-widgets-lock-steps-spacing $GALLERY -screen widgets15
shot s79-widgets-steps-walker     $GALLERY -screen widgets16
# Onboarding (R1, "The question leads"; DESIGN.md "Onboarding"):
# onboarding_shots, defined above; then the Pro sheet over the first Home.
onboarding_shots
WAIT=10 shot s66-pro-sheet $NEW -userName Sam -proSheet YES -screen home
splash_shots
refresh_shots "s160-"
# Done with its share sheet up and the cards drawn (StoryRender).
WAIT=18 STAGED=1 shot s157-share $LOGGER -screen share
# Last: finishing a workout moves the program on a day for later launches.
xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
