#!/usr/bin/env bash
# Local Mac only. Supply ONE disposable iPhone Simulator ID per run.
# No automatic signing updates, uploads, credential commands, or device installs.
set -euo pipefail
umask 077
cd "$(dirname "$0")/.."
[[ "$(uname -s)" == Darwin ]] || { echo 'Requires macOS and Xcode 26+.' >&2; exit 2; }
: "${BRUUT_SIMULATOR_ID:?Specify one disposable iOS 26+ iPhone Simulator UUID}"
[[ "$BRUUT_SIMULATOR_ID" =~ ^[0-9a-fA-F-]{36}$ ]] || { echo 'Invalid simulator UUID.' >&2; exit 2; }
for tool in xcodegen xcodebuild xcrun swiftc python3 plutil; do command -v "$tool" >/dev/null; done
results=$(mktemp -d "${TMPDIR:-/tmp}/bruut-check.XXXXXX")
echo "Private results in $results"
trap 'echo "Stopped before completion. Preserve the failing evidence privately." >&2' ERR
xcrun simctl list devices available --json | python3 -c '
import json,os,sys,re
hits=[d for runtime,devices in json.load(sys.stdin)["devices"].items()
      if (m:=re.search(r"\.iOS-(\d+)",runtime)) and int(m[1]) >= 26
      for d in devices if d["udid"].lower()==os.environ["BRUUT_SIMULATOR_ID"].lower()
      and "iPhone" in d.get("deviceTypeIdentifier","")]
if len(hits)!=1:sys.exit("Expected one available disposable iPhone Simulator on iOS 26+.")
'
# Generate only in a private temporary copy. Never overwrite an existing project or Support folder.
python3 Scripts/verify-build.py manifest > "$results/source.sha256"
mkdir "$results/ios"
cp -R GymMaxx GymMaxxWidgets BruutWatch GymMaxxTests GymMaxxUITests Scripts StoreKit project.yml "$results/ios/"
source_dir=$PWD
cd "$results/ios"
check_inputs() {
    python3 Scripts/verify-build.py manifest > "$results/copy.sha256"
    cmp "$results/source.sha256" "$results/copy.sha256"
}
check_inputs
xcodebuild -version | tee "$results/xcode.txt"
xcodebuild -showsdks > "$results/sdks.txt"
swiftc --version | tee "$results/swift.txt"
xcodegen --version | tee "$results/xcodegen.txt"
xcodegen generate
plutil -convert json -o "$results/project.json" GymMaxx.xcodeproj/project.pbxproj
python3 Scripts/verify-build.py sources "$results/project.json" | tee "$results/membership.log"
swiftc -swift-version 6 GymMaxx/Model/TDEE.swift GymMaxx/Model/ManualEntry.swift Scripts/CheckEstimates.swift -o "$results/check"
"$results/check" | tee "$results/estimates.log"
base=(-project GymMaxx.xcodeproj -scheme GymMaxx)
sim=(-destination "platform=iOS Simulator,id=$BRUUT_SIMULATOR_ID" -parallel-testing-enabled NO)
for variant in standard manual; do
    flags=''
    if [[ $variant == manual ]]; then flags=' BRUUT_LOG_ONLY'; fi
    release="SWIFT_ACTIVE_COMPILATION_CONDITIONS=\$(inherited)$flags"
    for config in Debug Release; do
        prefix="$results/$variant-$config"
        conditions="$release"
        suites=(-only-testing:GymMaxxUITests/TrainingAccessTests)
        if [[ $config == Release ]]; then
            suites+=(-only-testing:GymMaxxTests/DesignLintTests)
        else
            conditions+=' DEBUG'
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
        xcodebuild -project GymMaxx.xcodeproj -alltargets -configuration "$config" -showBuildSettings -json \
            "$conditions" > "$prefix-settings.json"
        python3 Scripts/verify-build.py settings "$prefix-settings.json" "$variant" "$config"
        common=("${base[@]}" "${sim[@]}" -configuration "$config" -derivedDataPath "$prefix-sim" "$conditions")
        xcodebuild build-for-testing "${common[@]}" 2>&1 | tee "$prefix-build.log"
        xcodebuild test-without-building "${common[@]}" "${suites[@]}" -enumerate-tests \
            -test-enumeration-format json -test-enumeration-output-path "$prefix-discovery.json" \
            2>&1 | tee "$prefix-discovery.log"
        python3 - "$prefix-discovery.json" "$variant" "$config" <<'PYDISC'
import json, re, runpy, sys
from pathlib import Path
raw = Path(sys.argv[1]).read_text()
data = json.loads(raw)
if not data or (isinstance(data, dict) and data.get('errors')) or not all(
        re.search(r'\b' + bundle + r'\b', raw) for bundle in ('GymMaxxTests', 'GymMaxxUITests')):
    sys.exit('STOP: review test enumeration and missing bundles.')
identifiers = set(re.findall(r'[A-Za-z_]\w*', raw))
expected = runpy.run_path('Scripts/verify-results.py')['selected'](*sys.argv[2:])
missing = sorted({key[2] for key in expected} - identifiers)
if missing:
    sys.exit('STOP: review missing enumerated methods or unsupported schema ' + ', '.join(missing[:10]))
print(len(expected), 'selected method names found in enumeration. Verifying identities after execution.')
PYDISC
        xcodebuild test-without-building "${common[@]}" "${suites[@]}" -resultBundlePath "$prefix.xcresult" \
            2>&1 | tee "$prefix-tests.log"
        for output in summary tests; do
            xcrun xcresulttool get test-results "$output" --path "$prefix.xcresult" > "$prefix-$output.json"
        done
        python3 Scripts/verify-results.py "$variant" "$prefix-summary.json" "$prefix-tests.json" "$config"
        xcodebuild build -project GymMaxx.xcodeproj -scheme BruutWatch -configuration "$config" \
            -derivedDataPath "$prefix-watch-sim" -destination 'generic/platform=watchOS Simulator' \
            CODE_SIGNING_ALLOWED=NO "$conditions" 2>&1 | tee "$prefix-watch-sim.log"
    done
    for scheme in GymMaxx BruutWatch; do
        platform=iOS
        if [[ $scheme == BruutWatch ]]; then platform=watchOS; fi
        dest="$results/$variant-$scheme"
        xcodebuild build -project GymMaxx.xcodeproj -scheme "$scheme" -configuration Debug \
            -destination "generic/platform=$platform" -derivedDataPath "$dest-device-debug" \
            CODE_SIGNING_ALLOWED=NO "$release DEBUG" 2>&1 | tee "$dest-device-debug.log"
        xcodebuild archive -project GymMaxx.xcodeproj -scheme "$scheme" -configuration Release \
            -destination "generic/platform=$platform" -derivedDataPath "$dest-archive" -archivePath "$dest.xcarchive" \
            CODE_SIGNING_ALLOWED=NO "$release" 2>&1 | tee "$dest-archive.log"
    done
    python3 Scripts/verify-build.py archives "$results/$variant-GymMaxx.xcarchive" "$results/$variant-BruutWatch.xcarchive"
done
check_inputs
cd "$source_dir"
check_inputs
echo 'Selected simulator tests and unsigned builds complete. Signed-device and runtime checks remain.'
