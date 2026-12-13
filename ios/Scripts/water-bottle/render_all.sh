#!/bin/sh
# Renders the two shell layers at 2160 px tall and downsamples them to the
# @3x (1080) and @2x (720) PNGs the app ships. Supersampling gives clean
# alpha edges and kills the last of the glass noise.
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=${1:-$HERE/out}
PY=${BPY:-/opt/bpyenv/bin/python}
mkdir -p "$OUT"
for m in back front; do
  "$PY" "$HERE/bottle.py" --mode $m --height 2160 --samples ${SAMPLES:-160} --out "$OUT/raw_$m.png"
done
"$PY" "$HERE/bottle.py" --mode profile --out "$OUT/profile.json"
python3 "$HERE/downsample.py" "$OUT"
