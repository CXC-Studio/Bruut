#!/bin/bash
set -euo pipefail
umask 077
check="$GITHUB_WORKSPACE/.github/v13c"
test "$(git rev-parse HEAD)" = "$GITHUB_SHA"
test "$(git rev-parse HEAD:ios)" = "$(cat "$check/ios-tree")"
out="$RUNNER_TEMP/device"
mkdir "$out"
python3 "$check/stage.py" "$GITHUB_WORKSPACE" "$out"
cd "$out"
XCODE=$(ls -d /Applications/Xcode_27*.app | grep -vi beta | sort -V | tail -n 1)
export DEVELOPER_DIR="$XCODE/Contents/Developer"
xcodebuild -version
xcrun --sdk iphoneos --show-sdk-version
if ! command -v xcodegen >/dev/null; then brew install xcodegen; fi
xcodegen --version
cd ios
xcodegen generate
plutil -convert json -o "$RUNNER_TEMP/project.json" GymMaxx.xcodeproj/project.pbxproj
python3 Scripts/verify-build.py sources "$RUNNER_TEMP/project.json"
opts=(-project GymMaxx.xcodeproj -configuration Release CURRENT_PROJECT_VERSION=17 MARKETING_VERSION=0.2.0 CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO COMPILER_INDEX_STORE_ENABLE=NO)
xcodebuild "${opts[@]}" -alltargets -showBuildSettings -json > "$RUNNER_TEMP/settings.json"
python3 "$check/product.py" settings "$RUNNER_TEMP/settings.json"
archive="$RUNNER_TEMP/Bruut.xcarchive"
log="$RUNNER_TEMP/build.log"
if ! xcodebuild archive "${opts[@]}" -scheme GymMaxx -destination 'generic/platform=iOS' -archivePath "$archive" -derivedDataPath "$RUNNER_TEMP/build" > "$log" 2>&1; then
  grep -E 'error:|fatal error:|ARCHIVE FAILED' "$log" | cut -c1-300 | sort -u | head -50 || true
  tail -8 "$log" | cut -c1-230
  exit 1
fi
tail -3 "$log"
echo 'Archive warnings by category'
grep 'warning:' "$log" | sed -E 's/^.*warning: //' | cut -c1-150 | sort | uniq -c | sort -rn | head -25 || true
python3 "$check/product.py" archive "$archive"
cd ..
shasum -a 256 --check --status inputs.sha256
echo 'Unsigned iPhone Release verification complete'
