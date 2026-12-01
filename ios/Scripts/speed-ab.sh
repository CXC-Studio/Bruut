#!/bin/bash
# Speed before and after on one Simulator, interleaved: before, after,
# before, after. Both sides build in Release from their own commit and run
# the same PerformanceTests file (this checkout's), so the only difference
# is the app code. Runs from ios/.
#
#   Scripts/speed-ab.sh <simulator udid> <before sha> <after sha> [rounds]
set -u
UDID=$1
BEFORE=$2
AFTER=$3
ROUNDS=${4:-2}
ROOT=$(git rev-parse --show-toplevel)
HERE=$(pwd)
OUT=$HERE/build/ab
mkdir -p "$OUT"

prepare() { # side sha
  local dir="$ROOT/../ab-$1"
  rm -rf "$dir"
  git -C "$ROOT" fetch --no-tags --depth 1 origin "$2" >/dev/null 2>&1
  git -C "$ROOT" worktree add --detach "$dir" "$2" >/dev/null 2>&1 || git -C "$ROOT" worktree add --detach "$dir" FETCH_HEAD
  cp "$HERE/GymMaxxUITests/PerformanceTests.swift" "$dir/ios/GymMaxxUITests/PerformanceTests.swift"
  (cd "$dir/ios" && xcodegen generate >/dev/null)
  echo "Building $1 ($2)"
  xcodebuild build-for-testing \
    -project "$dir/ios/GymMaxx.xcodeproj" -scheme GymMaxx -configuration Release \
    -destination "id=$UDID" -derivedDataPath "$OUT/dd-$1" \
    CODE_SIGNING_ALLOWED=NO > "$OUT/build-$1.log" 2>&1 || { grep -E "error:" "$OUT/build-$1.log" | head -20; return 1; }
}

prepare before "$BEFORE" || exit 1
prepare after "$AFTER" || exit 1

for round in $(seq 1 "$ROUNDS"); do
  for side in before after; do
    echo "Round $round: $side"
    xcrun simctl terminate "$UDID" com.skyhuddle.bruut >/dev/null 2>&1 || true
    xcrun simctl uninstall "$UDID" com.skyhuddle.bruut >/dev/null 2>&1 || true
    run=$(ls "$OUT/dd-$side"/Build/Products/*.xctestrun | head -1)
    xcodebuild test-without-building -xctestrun "$run" -destination "id=$UDID" \
      -only-testing:GymMaxxUITests/PerformanceTests > "$OUT/perf-$side-$round.log" 2>&1 || true
    grep -E "PERF |measured \[" "$OUT/perf-$side-$round.log" | sed -E "s/.*(PERF |measured )/\1/" | sort -u | sed "s/^/$side $round: /"
  done
done

python3 -I "$HERE/Scripts/speed-ab-summary.py" "$OUT" "$ROUNDS" | tee "$HERE/build/perf-summary.txt"
