#!/usr/bin/env bash
# Type-checks the app and runs its unit tests on Linux against the stand-ins
# in stubs/. See README.md for what this does and doesn't prove.
#
#   run.sh swift              get the Swift 6.2.3 toolchain (about 1 GB)
#   run.sh stubs              build the stand-ins (once, and after editing one)
#   run.sh check              type-check the app (Debug, Release, BRUUT_LOG_ONLY) and widgets
#   run.sh test [Suite ...]   build the unit tests and run them, a process per suite
#
# Everything it makes goes in $BRUUT_TYPECHECK_DIR (default
# ~/.cache/bruut-linux-typecheck). $SWIFT_ROOT names a toolchain you already
# have: the folder that holds usr/bin/swiftc.
set -euo pipefail

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
IOS=$(cd "$HERE/../../ios" && pwd)
WORK=${BRUUT_TYPECHECK_DIR:-$HOME/.cache/bruut-linux-typecheck}
SWIFT_ROOT=${SWIFT_ROOT:-$WORK/swift}
SWIFTC=$SWIFT_ROOT/usr/bin/swiftc
PLUGINS=$SWIFT_ROOT/usr/lib/swift/host
MOD=$WORK/stubs
SRC=$WORK/src
BIN=$WORK/bin
mkdir -p "$WORK"

# What Xcode turns on for SWIFT_APPROACHABLE_CONCURRENCY and is not already
# part of the Swift 6 language mode.
FEATURES=(-enable-upcoming-feature NonisolatedNonsendingByDefault -enable-upcoming-feature InferIsolatedConformances)
MACROS=(-plugin-path "$PLUGINS/plugins" -in-process-plugin-server-path "$PLUGINS/libSwiftInProcPluginServer.so")

need() { [ -e "$1" ] || { echo "$2" >&2; exit 2; }; }

# The toolchain is one layer of the official Docker image, so no Docker is
# needed. download.swift.org has the same release as a tarball.
get_swift() {
  [ -x "$SWIFTC" ] && { "$SWIFTC" --version; return; }
  mkdir -p "$SWIFT_ROOT"
  python3 -I - "$SWIFT_ROOT" library/swift 6.2.3-noble <<'PY'
import json, shutil, subprocess, sys, urllib.request
root, image, tag = sys.argv[1:]
hub = f'https://registry-1.docker.io/v2/{image}'
auth = f'https://auth.docker.io/token?service=registry.docker.io&scope=repository:{image}:pull'
token = json.load(urllib.request.urlopen(auth))['token']
kinds = ('application/vnd.oci.image.index.v1+json, application/vnd.docker.distribution.manifest.list.v2+json, '
         'application/vnd.oci.image.manifest.v1+json, application/vnd.docker.distribution.manifest.v2+json')
def get(path):
    # The token goes to the registry only, not to the host it redirects to.
    r = urllib.request.Request(f'{hub}/{path}', headers={'Accept': kinds})
    r.add_unredirected_header('Authorization', 'Bearer ' + token)
    return urllib.request.urlopen(r)
index = json.load(get(f'manifests/{tag}'))
digest = next(m['digest'] for m in index['manifests'] if m['platform'] == {'architecture': 'amd64', 'os': 'linux'})
layer = max(json.load(get(f'manifests/{digest}'))['layers'], key=lambda l: l['size'])
print('Fetching', layer['digest'], layer['size'] // 2**20, 'MB', flush=True)
tar = subprocess.Popen(['tar', '-xz', '-C', root, 'usr'], stdin=subprocess.PIPE)
with get(f"blobs/{layer['digest']}") as r:
    shutil.copyfileobj(r, tar.stdin, 1 << 20)
tar.stdin.close()
sys.exit(tar.wait())
PY
  "$SWIFTC" --version
}

links() { ls "$MOD"/*.so 2>/dev/null | sed -E 's#.*/lib(.*)\.so#-l\1#'; }

stub() {
  local name=$1; shift
  # shellcheck disable=SC2046
  "$SWIFTC" -emit-module -emit-library -parse-as-library -swift-version 5 -suppress-warnings -module-name "$name" "$@" \
    -I "$MOD" -L "$MOD" $(links) -Xlinker -rpath -Xlinker "$MOD" \
    -emit-module-path "$MOD/$name.swiftmodule" -o "$MOD/lib$name.so"
}

build_stubs() {
  need "$SWIFTC" "No Swift at $SWIFT_ROOT. Run: $0 swift"
  rm -rf "$MOD"; mkdir -p "$MOD"; cd "$HERE/stubs"
  # In the order they import each other.
  for m in CoreGraphics UIKit Combine UniformTypeIdentifiers; do stub "$m" "$m.swift"; done
  stub SwiftUI SwiftUI[1-5].swift
  for m in QuartzCore CoreFoundation Darwin CoreImage Charts HealthKit UserNotifications os WidgetKit ActivityKit AlarmKit \
           StoreKit PhotosUI Photos ImageIO AVFoundation CoreMotion CoreHaptics CoreText Network AppIntents; do
    stub "$m" "$m.swift"
  done
  echo "Built $(ls "$MOD"/*.so | wc -l) stand-ins in $MOD"
}

# A copy of the source with the few things Linux can't compile rewritten.
prepare() {
  need "$MOD/libAppIntents.so" "No stand-ins. Run: $0 stubs"
  rm -rf "$SRC"
  python3 -I "$HERE/prep.py" "$IOS" "$SRC" GymMaxx GymMaxxWidgets GymMaxxTests
  # Read by a test that compares them with the app, never compiled.
  ln -sfn "$IOS/GymMaxxUITests" "$SRC/GymMaxxUITests"
  ln -sfn "$IOS/Scripts" "$SRC/Scripts"
  ln -sfn "$(cd "$IOS/.." && pwd)/.github" "$WORK/.github"
}

typecheck() {
  local label=$1 module=$2 log=$WORK/$3.log; shift 3
  "$SWIFTC" -frontend -typecheck -module-name "$module" -swift-version 6 "${FEATURES[@]}" "${MACROS[@]}" \
    -enable-testing -parse-as-library -I "$MOD" "$@" > "$log" 2>&1 || true
  local errors
  errors=$(grep -E '(\.swift:[0-9]+:[0-9]+|<unknown>:0): error' "$log" | sort -u | sed "s#$SRC/#ios/#" || true)
  if [ -n "$errors" ]; then
    echo "$label: $(wc -l <<< "$errors") errors (full log: $log)"; echo "$errors"; return 1
  fi
  echo "$label: no errors"
}

check() {
  prepare
  local app widgets bad=0
  mapfile -t app < <(find "$SRC/GymMaxx" -name '*.swift' | sort)
  mapfile -t widgets < <(find "$SRC/GymMaxxWidgets" "$SRC/GymMaxx/Shared" -name '*.swift' | sort)
  local ui=(-default-isolation MainActor)
  typecheck 'App, Debug' GymMaxx app-debug "${ui[@]}" -D DEBUG "${app[@]}" || bad=1
  typecheck 'App, Release' GymMaxx app-release "${ui[@]}" "${app[@]}" || bad=1
  typecheck 'App, BRUUT_LOG_ONLY' GymMaxx app-logonly "${ui[@]}" -D DEBUG -D BRUUT_LOG_ONLY "${app[@]}" || bad=1
  typecheck 'Widgets' GymMaxxWidgets widgets -D DEBUG "${widgets[@]}" || bad=1
  typecheck 'Widgets, BRUUT_LOG_ONLY' GymMaxxWidgets widgets-logonly -D DEBUG -D BRUUT_LOG_ONLY "${widgets[@]}" || bad=1
  return $bad
}

run_tests() {
  prepare
  rm -rf "$BIN"; mkdir -p "$BIN" "$WORK/results"
  local app tests jobs; jobs=$(nproc)
  mapfile -t app < <(find "$SRC/GymMaxx" -name '*.swift' | sort)
  mapfile -t tests < <(find "$SRC/GymMaxxTests" -name '*.swift' | sort)
  echo 'Building the app...'
  # shellcheck disable=SC2046
  "$SWIFTC" -emit-module -emit-library -Onone -wmo -module-name GymMaxx -swift-version 6 -D DEBUG -default-isolation MainActor \
    "${FEATURES[@]}" -enable-testing -parse-as-library -suppress-warnings -num-threads "$jobs" -I "$MOD" -L "$MOD" $(links) \
    -Xlinker -rpath -Xlinker "$MOD" "${app[@]}" -emit-module-path "$BIN/GymMaxx.swiftmodule" -o "$BIN/libGymMaxx.so"
  echo 'Building the tests...'
  # shellcheck disable=SC2046
  "$SWIFTC" -emit-executable -Onone -module-name GymMaxxTests -swift-version 5 -D DEBUG -parse-as-library \
    -suppress-warnings -wmo -I "$BIN" -I "$MOD" -L "$BIN" -lGymMaxx -L "$MOD" $(links) \
    -Xlinker -rpath -Xlinker "$MOD" -Xlinker -rpath -Xlinker "$BIN" \
    -plugin-path "$PLUGINS/plugins/testing" -plugin-path "$PLUGINS/plugins" \
    "${tests[@]}" "$HERE"/runner/*.swift -o "$BIN/tests"
  if [ $# -eq 0 ]; then
    mapfile -t suites < <(grep -rhoE '^(final )?(struct|class) \w+Tests\b' "$SRC/GymMaxxTests" | awk '{print $NF}' | sort -u)
    set -- "${suites[@]}"
    rm -f "$WORK"/results/*.txt
  fi
  # A process and a home folder each, so a stand-in that traps costs one suite.
  export TZ=America/New_York LANG=en_US.UTF-8
  local home code
  for suite in "$@"; do
    home=$(mktemp -d -p "$WORK"); code=0
    HOME=$home timeout 120 "$BIN/tests" --filter "GymMaxxTests\.$suite/" > "$WORK/results/$suite.txt" 2>&1 || code=$?
    echo "exit $code" >> "$WORK/results/$suite.txt"; rm -rf "$home"
  done
  python3 -I "$HERE/results.py" "$HERE/known-failures.txt" "$WORK/results" "$@"
}

command=${1:-}; [ $# -gt 0 ] && shift
case $command in
  swift) get_swift ;;
  stubs) build_stubs ;;
  check) check ;;
  test) run_tests "$@" ;;
  *) sed -n '2,14s/^# \{0,1\}//p' "${BASH_SOURCE[0]}"; exit 2 ;;
esac
