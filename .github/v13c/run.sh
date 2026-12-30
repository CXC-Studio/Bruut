#!/bin/bash
set -euo pipefail
umask 077
[[ "$(uname -s)" = Darwin ]] || exit 2
: "${RUNNER_TEMP:?}" "${GITHUB_WORKSPACE:?}" "${GITHUB_SHA:?}"
kit="$GITHUB_WORKSPACE/.github/v13c"
out="$RUNNER_TEMP/apple-results"
mkdir -p "$out"
exec > >(tee "$out/session.log") 2>&1
test "$(git -C "$GITHUB_WORKSPACE" rev-parse HEAD)" = "$GITHUB_SHA"
test "$(git -C "$GITHUB_WORKSPACE" rev-parse HEAD:ios)" = 16bf527775772596fa4b25b8602e8e4e8ec03ce0
echo "$GITHUB_SHA" > "$out/verification-commit"
python3 "$kit/stage.py" "$GITHUB_WORKSPACE" "$out"
cd "$out/ios"
sw_vers
xcodebuild -version | tee "$out/xcode.txt"
xcrun --sdk iphonesimulator --show-sdk-version > "$out/sdk.txt"
xcrun simctl list runtimes -j > "$out/runtimes.json"
xcrun simctl list devicetypes -j > "$out/types.json"
python3 - "$out" <<'PY'
import json,sys,re,os
from pathlib import Path
d=Path(sys.argv[1])
if int(re.search(r'Xcode (\d+)',(d/'xcode.txt').read_text())[1])<26 or int((d/'sdk.txt').read_text().split('.')[0])<26:sys.exit('Xcode and iOS Simulator SDK 26+ required')
rs=json.loads((d/'runtimes.json').read_text())['runtimes']
phones=json.loads((d/'types.json').read_text())['devicetypes']
for r in sorted(rs,key=lambda r:tuple(map(int,r['version'].split('.'))),reverse=True):
    if not r.get('isAvailable') or '.iOS-' not in r['identifier'] or int(r['version'].split('.')[0])<26:continue
    allowed={x['identifier'] for x in r.get('supportedDeviceTypes',[])}
    choices=[p for p in phones if p['name'].startswith('iPhone ') and (not allowed or p['identifier'] in allowed)]
    if not choices:continue
    p=next((x for x in choices if x['name']=='iPhone 16 Pro'),choices[0])
    if os.environ['SUITE']=='compact-Debug':
        p=next((x for x in choices if x['name']=='iPhone SE (3rd generation)'),None)
        if p is None:continue
    print('Selected',r['identifier'],p['name'])
    (d/'runtime').write_text(r['identifier']);(d/'type').write_text(p['identifier'])
    break
else:sys.exit('Missing available iOS 26+ runtime or iPhone device type')
PY
if ! command -v xcodegen >/dev/null; then brew install xcodegen; fi
xcodegen --version
xcodegen generate
plutil -convert json -o "$out/project.json" GymMaxx.xcodeproj/project.pbxproj
python3 Scripts/verify-build.py sources "$out/project.json"
id=$(xcrun simctl create "BRUUT-17-$GITHUB_RUN_ID" "$(cat "$out/type")" "$(cat "$out/runtime")")
[[ "$id" =~ ^[0-9A-Fa-f-]{36}$ ]] || exit 2
echo "$id" | tee "$out/new-device.txt"
trap 'xcrun simctl shutdown "$id" >/dev/null 2>&1 || true; xcrun simctl delete "$id" >/dev/null 2>&1 || true' EXIT
variant=${SUITE%-*}
config=${SUITE#*-}
flags='SWIFT_ACTIVE_COMPILATION_CONDITIONS=$(inherited)'
if [[ $variant == manual ]]; then flags+=' BRUUT_LOG_ONLY'; fi
if [[ $config == Debug ]]; then flags+=' DEBUG'; fi
echo "Building $SUITE"
prepare_simulator() (
set -e
xcrun simctl boot "$id"
xcrun simctl bootstatus "$id" -b
xcrun simctl spawn "$id" defaults write NSGlobalDomain AppleLanguages -array en-US
xcrun simctl spawn "$id" defaults write NSGlobalDomain AppleLocale -string en_US
xcrun simctl spawn "$id" defaults write NSGlobalDomain AppleMeasurementUnits -string Inches
xcrun simctl spawn "$id" defaults write NSGlobalDomain AppleMetricUnits -bool false
xcrun simctl shutdown "$id"
xcrun simctl boot "$id"
xcrun simctl bootstatus "$id" -b
) >"$out/simulator.log" 2>&1
# The whole-module Release compile needs the runner's memory to itself, so
# the simulator only starts alongside a Debug build.
bootpid=
if [[ $config == Debug ]]; then prepare_simulator & bootpid=$!; fi
args=(-project GymMaxx.xcodeproj -scheme GymMaxx -configuration "$config" -derivedDataPath "$RUNNER_TEMP/derived"
      -destination "platform=iOS Simulator,id=$id" -parallel-testing-enabled NO
      "$flags"
      ONLY_ACTIVE_ARCH=YES COMPILER_INDEX_STORE_ENABLE=NO DEBUG_INFORMATION_FORMAT=dwarf
      CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=)
echo 'Building for the disposable simulator'
if ! xcodebuild build-for-testing "${args[@]}" -resultBundlePath "$out/build.xcresult" > "$out/build.log" 2>&1; then
  grep -E 'error:|fatal error|BUILD FAILED' "$out/build.log" | cut -c1-500 | sort -u | head -90 || true
  tail -20 "$out/build.log" | cut -c1-480
  exit 1
fi
tail -5 "$out/build.log"
sysctl vm.swapusage || true
echo 'build_ok=yes' >> "$GITHUB_OUTPUT"

if [[ -z $bootpid ]]; then prepare_simulator & bootpid=$!; fi
wait "$bootpid" || { tail -30 "$out/simulator.log"; exit 1; }
case "$variant" in
    screens|compact)
        # Build 29: the set table's columns line up on the iPhone SE too.
        # It runs first, so a screenshot stop can't keep it from running.
        rc=0
        if [[ $variant == compact ]]; then
          xcodebuild test-without-building "${args[@]}" -only-testing:GymMaxxUITests/SetTableUITests \
            -resultBundlePath "$out/table.xcresult" > "$out/table.log" 2>&1 || rc=$?
          grep -E 'SETTABLE |error:|Test Case .* (passed|failed)|TEST (FAILED|SUCCEEDED)' "$out/table.log" | cut -c1-300 | tail -80 || true
          # The walk starts from a clean install, as before.
          xcrun simctl uninstall "$id" com.skyhuddle.bruut >/dev/null 2>&1 || true
        fi
        bash "$kit/screens.sh" "$id"
        exit "$rc"
        ;;
    performance)
        rc=0
        xcodebuild test-without-building "${args[@]}" -only-testing:GymMaxxUITests/PerformanceTests -resultBundlePath "$out/perf.xcresult" > "$out/perf.log" 2>&1 || rc=$?
        grep -E 'PERF |error:|Test Case .* (passed|failed)|TEST (FAILED|SUCCEEDED)' "$out/perf.log" | cut -c1-400 | tail -60 || true
        xcrun xcresulttool get test-results summary --path "$out/perf.xcresult" > "$out/metrics.json"
        python3 - "$out/metrics.json" <<'PYFIN'
import sys,json
s=json.load(open(sys.argv[1]))
assert s['passedTests']==3 and s['failedTests']==s['skippedTests']==0
print('Verified three simulator performance checks')
PYFIN
        exit "$rc"
        ;;
esac
        suites=(-only-testing:GymMaxxUITests/TrainingAccessTests)
        if [[ $config == Release ]]; then
            suites+=(-only-testing:GymMaxxTests/DesignLintTests)
        else
            if [[ $variant == manual ]]; then
                suites+=(-only-testing:GymMaxxTests/ManualTrainingTests -only-testing:GymMaxxTests/ReleaseEvidenceTests
                         -only-testing:GymMaxxTests/AccessPrivacyV8Tests)
            else
                suites+=(-only-testing:GymMaxxTests -only-testing:GymMaxxUITests/DoneFlowTests -only-testing:GymMaxxUITests/MachineSetupTests
                         -only-testing:GymMaxxUITests/StopFlowTests -only-testing:GymMaxxUITests/RetainedRoutesV9Tests -only-testing:GymMaxxUITests/NavClearanceTests -only-testing:GymMaxxUITests/HomePagerUITests -only-testing:GymMaxxUITests/HealthB25UITests -only-testing:GymMaxxUITests/LoadDockUITests -only-testing:GymMaxxUITests/SetTableUITests -only-testing:GymMaxxUITests/ProfileB17UITests -only-testing:GymMaxxUITests/LocalSetup17Tests -only-testing:GymMaxxUITests/RefreshUITests -only-testing:GymMaxxUITests/WorkoutEditUITests
                         -only-testing:GymMaxxUITests/ScreenshotTests/testProteinReferenceIsTransient
                         -only-testing:GymMaxxUITests/ScreenshotTests/testProteinPreservesEnteredPrecision
                         -only-testing:GymMaxxUITests/ScreenshotTests/testEnergyExtrapolationIsTransient)
            fi
        fi
xcodebuild test-without-building "${args[@]}" "${suites[@]}" -enumerate-tests -test-enumeration-style flat -test-enumeration-format text -test-enumeration-output-path "$out/discovered.txt"
wc -l "$out/discovered.txt"
rc=0
xcodebuild test-without-building "${args[@]}" "${suites[@]}" -resultBundlePath "$out/test.xcresult" > "$out/test.log" 2>&1 || rc=$?
echo "$rc" > "$out/test.exit"
grep -E 'error:|recorded an issue|failed after|Test run with|TEST (FAILED|SUCCEEDED)|Test Case .* failed' "$out/test.log" | cut -c1-400 | tail -130 || true
for kind in tests summary; do
  xcrun xcresulttool get test-results "$kind" --path "$out/test.xcresult" > "$out/$kind.json"
done
(cd "$out"; shasum -a 256 -c -s inputs.sha256)
python3 "$kit/reconcile.py" "$out" "$variant" "$config"
exit "$rc"
