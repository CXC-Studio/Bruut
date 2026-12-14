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
for screen in setup home train library plans programs preview logger loggerPad loggerMid done progress calendar lift records health steps body water profile settings; do
  # The body-weight and drink samples are relative to the simulator clock.
  # Match those headers to that clock, not to Sunday's training fixture.
  stamp=2026-12-06T07:42
  case "$screen" in health|body|water) stamp=$(date '+%Y-%m-%dT%H:%M');; esac
  args=(-uiTesting -onboarded YES -firstWorkoutDone YES -waterOz 58 -userName Sam -untrainedToday -stepsToday 7412 -homeNow "$stamp" -homeWeek x-x-x-p -demoAtHomeNow -screen "$screen")
  case "$screen" in
    setup) args=(-uiTesting -testAccess -chooseMode -onboarded NO -firstWorkoutDone NO -healthOff YES);;
    home|train|plans|preview|library|health) args+=(-program "6-Day Push Pull Legs" -programDone 1);;
  esac
  xcrun simctl terminate "$id" "$bundle" >/dev/null 2>&1 || true
  if [[ -f "$note" ]]; then : > "$note"; fi
  xcrun simctl launch "$id" "$bundle" "${args[@]}"
  sleep 4
  if [[ "$screen" != setup ]]; then
    want="^root $screen"
    case "$screen" in logger*|done) want="^ready";; esac
    for i in {1..20}; do
      if grep -q "$want" "$note" 2>/dev/null; then break; fi
      sleep 1
    done
    grep -q "$want" "$note" || { echo "No stage confirmation for $screen"; exit 1; }
  fi
  sleep 2
  xcrun simctl io "$id" screenshot "$dir/$screen.png" 2>/dev/null
  test -s "$dir/$screen.png"
  echo "Captured $screen"
done
# Small, inspectable previews of the same demo screens for reviewers without artifact access.
for shot in "$dir"/*.png; do
  sips -Z 680 -s format jpeg -s formatOptions 78 "$shot" --out "$RUNNER_TEMP/thumb.jpg" >/dev/null
  base64 -i "$RUNNER_TEMP/thumb.jpg" -b 3072 | sed "s/^/PREVIEW $(basename "$shot" .png) /"
  echo
done
