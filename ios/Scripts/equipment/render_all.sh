#!/bin/sh
# Renders every equipment layer, then crops, downsamples and catalogues them.
#
#   sh render_all.sh [raw dir]            final quality (about 20-40 min on 4 CPU cores)
#   DRAFT=1 sh render_all.sh /tmp/eq      quick look: 40% size, 16 samples
#
# Raw renders are 2x the @3x size (supersampled), denoised, then
# downsampled by export.py. Output goes straight into the app:
#   GymMaxx/Resources/Equipment.xcassets
#   GymMaxx/DesignSystem/EquipmentGeometry.swift
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
IOS=$(cd "$HERE/../.." && pwd)
OUT=${1:-$HERE/out}
PY=${BPY:-/opt/bpyenv/bin/python}
S=${SAMPLES:-64}
F=1
if [ -n "$DRAFT" ]; then F=0.4; S=${SAMPLES:-16}; fi
w() { python3 -c "print(max(64, int(round($1 * $F))))"; }
mkdir -p "$OUT"
for c in light medium heavy; do
  "$PY" "$HERE/equipment.py" dumbbell --cls $c --view hero --width $(w 1320) --samples $S --out "$OUT/db_${c}_hero.png"
  "$PY" "$HERE/equipment.py" dumbbell --cls $c --view pair --width $(w 1320) --samples $S --out "$OUT/db_${c}_pair.png"
  "$PY" "$HERE/equipment.py" dumbbell --cls $c --view rack --width $(w 576) --samples $S --out "$OUT/db_${c}_rack.png"
done
for l in bar collar p45 p35 p25 p10 p5 p2_5; do
  "$PY" "$HERE/equipment.py" bar --layer $l --width $(w 1920) --samples $S --out "$OUT/bar_$l.png"
done
"$PY" "$HERE/equipment.py" gold --size large --width $(w 1560) --samples $S --out "$OUT/gold_large.png"
"$PY" "$HERE/equipment.py" gold --size small --width $(w 336) --samples $S --out "$OUT/gold_small.png"
python3 "$HERE/export.py" "$OUT" "$IOS/GymMaxx/Resources/Equipment.xcassets" \
  "$IOS/GymMaxx/DesignSystem/EquipmentGeometry.swift" "$OUT/geometry.json"
# The other bars and the kilogram plates, on the same canvas (build 26).
for l in short ez trap k25 k20 k15 k10 k5 k2_5 k1_25; do
  "$PY" "$HERE/equipment.py" bar --layer $l --width $(w 1920) --samples $S --out "$OUT/bar_$l.png"
done
python3 "$HERE/export_bars.py" "$OUT" "$IOS/GymMaxx/Resources/Equipment.xcassets" \
  "$IOS/GymMaxx/DesignSystem/EquipmentBars.swift"
