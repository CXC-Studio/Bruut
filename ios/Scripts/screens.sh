#!/bin/bash
# Renders the main screens on a booted Simulator for design review, with no
# UI-test taps: each launch passes -screen to open one screen (RootView's
# stageForScreens), waits, and saves a screenshot.
# Usage: Scripts/screens.sh <simulator udid> <path to the built .app> <out dir>
set -u
UDID="$1"; APP="$2"; OUT="$3"
BUNDLE=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$APP/Info.plist")
mkdir -p "$OUT"
xcrun simctl bootstatus "$UDID" -b
xcrun simctl status_bar "$UDID" override --time 9:41 --dataNetwork wifi --wifiBars 3 --cellularBars 4 --batteryState charged --batteryLevel 100 || true
xcrun simctl install "$UDID" "$APP"

TRAINED="-uiTesting -onboarded YES -firstWorkoutDone YES -healthOff NO -waterOz 58"
NEW="-uiTesting -onboarded YES -firstWorkoutDone NO -waterOz 58"
PPL="-program 6-Day_Push_Pull_Legs"

# Where the app's main thread is, in the job log: for a screen that
# doesn't come up as it should.
probe() {
  local exe; exe=$(/usr/libexec/PlistBuddy -c "Print :CFBundleExecutable" "$APP/Info.plist")
  local pid; pid=$(pgrep -f "$exe.app/$exe" | head -n 1)
  [ -n "$pid" ] && sample "$pid" 2 2>/dev/null | sed -n '/Call graph/,/Total number/p' | head -n 80
}

shot() {
  local name="$1"; shift
  # Word-split the arguments, then put the program name's spaces back.
  local args=()
  for a in $*; do args+=("${a//_/ }"); done
  xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
  xcrun simctl launch "$UDID" "$BUNDLE" "${args[@]}" >/dev/null
  sleep 7
  xcrun simctl io "$UDID" screenshot --type=png "$OUT/$name.png" >/dev/null 2>&1 && echo "saved $name"
}

# Warm up once: the first launch after install is slow.
xcrun simctl launch "$UDID" "$BUNDLE" $TRAINED >/dev/null; sleep 15

# The four tabs (Home, Train, Progress, Health), Profile from the avatar,
# and a few states worth seeing.
shot s01-home         $TRAINED -screen home
shot s02-home-day-one $NEW -screen home
echo "probe s02"; probe || true
shot s03-home-rest    $TRAINED -restDay YES -screen home
shot s04-train        $NEW $PPL -screen train
shot s05-preview      $NEW $PPL -screen preview
shot s06-logger       $NEW $PPL -screen logger
shot s07-progress     $TRAINED -screen progress
shot s08-health       $TRAINED -screen health
shot s09-profile      $TRAINED -screen profile
echo "probe s09"; probe || true
shot s10-programs     $NEW $PPL -screen programs
# The workout itself and what follows it, then the plan, the library and
# a how-to.
shot s11-logger-pad   $NEW $PPL -screen loggerPad
shot s12-logger-mid   $NEW $PPL -screen loggerMid
shot s13-record       $NEW $PPL -screen record
shot s14-done         $NEW $PPL -screen done
shot s15-editor       $NEW $PPL -screen editor
shot s16-library      $NEW $PPL -screen library
shot s17-howto        $NEW $PPL -screen howto
shot s18-program      $NEW $PPL -screen program
xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
