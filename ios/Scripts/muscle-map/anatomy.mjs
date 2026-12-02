// Bruut muscle map: anatomy source.
//
// A stylised, heroic figure in flat plates: a slate body, and each muscle
// group as one or a few bold plates. The app strokes every plate's edge in
// the body colour, so the gaps between plates do the drawing; plates are
// written to touch or overlap slightly, never with gaps of their own.
//
// Every shape is a closed list of on-curve points, drawn as a smooth
// Catmull-Rom spline (converted to cubic Beziers). A point written as
// [x, y, 1] is a corner. Only the image-left half is written; the right half
// is its mirror about x = 110. Units: a 220 x 440 design box, cropped to
// BOX on output. Front and back share one silhouette.
//
//   node anatomy.mjs      -> muscle-map.svg (the source the app uses)
//   node svg2swift.mjs    -> ../../GymMaxx/DesignSystem/MuscleArt.swift
//
// Later parts are drawn over earlier ones.

import { writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const CX = 110;
export const BOX = { x: -4, y: -1, w: 228, h: 438 };

// MARK: Body (one silhouette for both sides)

const outline = [
  [96.4, 50], [95.6, 58.4], // neck
  [91.4, 64.6], [84, 70.4], [74, 75.4], [65, 79.6], // trap slope
  [57.6, 83.2], [51.6, 88.8], [48, 97], [47, 107], [47.8, 116.6], [47.2, 123.4], // deltoid: a big round cap
  [42.6, 129.6], [37.6, 137.8], [32.8, 146.4], [29.0, 154], // upper arm, outside
  [26.2, 160.6], // elbow
  [22.6, 167.4], [18.8, 175], [15.6, 182.4], // forearm
  [15.4, 189.5], // wrist
  [12.5, 191.6], [10.4, 190.7], [8.2, 188.4], [5.5, 187.3], [3.2, 188.6], [2.7, 191.8], [4.5, 195.4], // thumb, out and up
  [4.8, 198.2], [2.4, 202.2], [0.4, 207.5], [0.2, 212.6], [1.8, 216.7], [5.3, 219], [9.9, 219], [15.2, 216.5], [20.1, 211.7], [24.5, 205.5], [26.7, 201.4], // palm and curled fingers
  [27.5, 199], // wrist, inside
  [30.8, 190.6], [36.0, 183.4], [41.2, 175.4], [46.0, 167], // forearm, inside
  [50.4, 158.8], // elbow, inside
  [55.6, 150.4], [59.6, 140.6], [63.0, 131], [64.8, 122.8], // upper arm, inside
  [67, 118.2, 1], // armpit
  [67.4, 124.6], [67.2, 131.6], [68.4, 140.6], [71.4, 150.6], [75.4, 159.6], [79, 167.4], [80.6, 175.4], [80.4, 182], // lats flaring out, then the narrow waist
  [78.4, 189], [74.6, 198.6], [71.4, 208], [70, 218], // hip
  [68.8, 230], [68.2, 244], [68.8, 258], [70.4, 274], [72.8, 290], // thigh
  [75, 300], [75.6, 309], // knee
  [73.4, 318], [71.2, 330], [71.4, 342], [73.8, 354], [77, 366], [79.4, 378], [80.8, 390], // calf, then a bare lower shin
  [81.2, 399], // ankle
  [80.8, 405], [77.6, 411], [72.6, 416.4], [66.6, 421.2], [61.6, 425], [59, 428.6], // foot, turned out
  [60.4, 431.8], [67, 433.2], [77, 433.8], [87, 433.6], [93.6, 432.2], // sole
  [96.2, 428.6], [96.2, 421], [95.4, 412], [94.8, 404], // heel and ankle, inside
  [95.2, 390], [96, 378], [97.6, 366], [99.6, 354], [100.6, 342], [99.6, 330], [97, 318], // calf, inside
  [98, 308], [99, 298], // knee, inside
  [100.6, 284], [102.6, 268], [104.6, 252], [106.6, 238], [108.4, 229], // thigh, inside
  [110, 225.4, 1], // crotch
];

const head = [
  [110, 0.6], [99.6, 2.4], [92.2, 8.2], [88.4, 16.6], [87.4, 25.4], [87.8, 32.2], // skull
  [86.6, 34.6], [86.8, 41.2], [89, 44], // ear
  [90.8, 48.6], [94, 53.2], [99, 56.8], [104.6, 58.4], [110, 58.8], // jaw and chin
];

// MARK: Front (image-left half)

const front = [
  { id: 'neck', muscle: null, pts: [[97.6, 59.4], [100.4, 62.6], [104.4, 70], [107.6, 77.4], [106.6, 80.6], [102.8, 74.6], [99, 66.6], [97.4, 62]] },
  { id: 'traps', muscle: 'traps', pts: [[97, 59.4], [94, 65.4], [85.6, 71], [75.6, 76.4], [68, 80.6], [76.6, 81.6], [87, 79], [94, 75.2], [97.6, 68.6]] },
  { id: 'sidedelt', muscle: 'sidedelts', pts: [[64, 80.8], [57, 83.6], [51.4, 89], [48.2, 96.8], [47.4, 106], [48.6, 115.4], [51.6, 122.4], [55, 126.4, 1], [54.4, 117], [54.4, 106], [56, 95.6], [59.6, 87.4]] },
  { id: 'frontdelt', muscle: 'frontdelts', pts: [[65, 80.4], [72.8, 80.6], [79.6, 83], [77.2, 89.6], [73.4, 98.4], [69.4, 107.8], [64.6, 117.4], [57, 126.6, 1], [56, 118], [56, 107], [57.4, 96.4], [61, 87.2]] },
  { id: 'chest', muscle: 'chest', pts: [[110, 83.8, 1], [99, 82.6], [87.6, 83.4], [79.8, 85.8], [75.6, 92.4], [72.6, 100.4], [70.8, 108], [71.4, 114.2], [75.8, 118.6], [84.4, 121.4], [94.6, 122.2], [103, 121.2], [110, 119, 1]] },
  { id: 'lat', muscle: 'lats', pts: [[68, 121.2], [72.6, 123.2], [76.6, 128.6], [78, 137], [77.6, 146], [75.8, 154], [73.4, 159.6, 1], [70.6, 151.6], [68.4, 142], [67.6, 131.4]] },
  { id: 'serratus1', muscle: 'obliques', pts: [[78.6, 122.6], [85, 123.6], [90.2, 127.4], [89.4, 131.4], [83.4, 131], [79, 128.6]] },
  { id: 'serratus2', muscle: 'obliques', pts: [[79.4, 132.4], [85, 133], [90.8, 136.4], [91.4, 141.4], [85.6, 141.8], [80.4, 139.2]] },
  { id: 'oblique', muscle: 'obliques', pts: [[78.4, 141.6], [86, 143.4], [92, 146.8], [93.4, 156], [94.4, 168], [96, 182], [98.8, 196], [102.4, 208], [105.6, 215, 1], [96.4, 211], [86.4, 204], [78.4, 196.6], [78.4, 186], [79.4, 175], [79.4, 163], [78.6, 151]] },
  { id: 'abs1', muscle: 'abs', pts: [[110, 120.6, 1], [100, 121.2], [92.4, 123.8], [90.8, 130], [92.8, 136.6], [100, 138.6], [110, 138.8, 1]] },
  { id: 'abs2', muscle: 'abs', pts: [[110, 138.8, 1], [100.4, 138.8], [94.2, 140.6], [93.4, 147.6], [94.8, 154.2], [101, 155.4], [110, 155.6, 1]] },
  { id: 'abs3', muscle: 'abs', pts: [[110, 155.6, 1], [101.4, 155.6], [95.2, 157.4], [94.8, 164.2], [96.2, 170.8], [102, 172], [110, 172.2, 1]] },
  { id: 'abs4', muscle: 'abs', pts: [[110, 172.2, 1], [102.2, 172.2], [96.8, 174.4], [97, 185], [99, 196.4], [102.4, 207.4], [106.2, 215.4], [110, 218.6, 1]] },
  { id: 'triceps-side', muscle: 'triceps', pts: [[49.2, 122.6], [50.2, 128.4], [46.0, 137], [40.8, 145.6], [35.8, 152.6], [31.0, 156.8], [29.4, 152.6], [32.8, 144], [37.6, 135], [42.8, 127.4]] },
  { id: 'biceps', muscle: 'biceps', pts: [[53.8, 126.8], [62.4, 129], [61.4, 136.4], [58.4, 145], [53.4, 153.2], [48.4, 158.8, 1], [40.2, 156.4], [42.6, 147.4], [47.4, 138.4], [51.4, 130.6]] },
  { id: 'brachiorad', muscle: 'forearms', pts: [[30.8, 157.6], [39.4, 158.4], [40.2, 163.8], [36.2, 171.6], [30.8, 180], [24.8, 187.6], [19.6, 191.6], [14.8, 189.6], [16.8, 183.4], [20.2, 175.6], [23.8, 167.8], [27.0, 161.4]] },
  { id: 'flexors', muscle: 'forearms', pts: [[42.2, 159.4], [49.8, 159.6], [47.2, 166.6], [42.0, 174.4], [36.6, 182.2], [31.0, 189.4], [26.6, 194.4], [22.8, 193.4], [26.0, 187.4], [31.6, 179], [36.8, 170.8], [39.6, 164]] },
  { id: 'vlat', muscle: 'quads', pts: [[72, 211.6], [79.6, 216.4], [84.2, 228], [86.2, 244], [86.6, 260], [86.8, 276], [87.4, 290], [86.8, 300.6, 1], [80.6, 296], [74.6, 285], [70.6, 270], [68.8, 252], [69.2, 230]] },
  { id: 'rectus', muscle: 'quads', pts: [[87.8, 219.6], [93.6, 223.6], [96.6, 236], [97.4, 252], [96.6, 268], [94.6, 282], [91.6, 293.6, 1], [88.6, 284], [87, 268], [86.6, 252], [86.4, 236]] },
  { id: 'vmed', muscle: 'quads', pts: [[99.6, 258], [103.2, 267], [103.4, 280], [101.4, 292.4], [97.2, 300.6], [92.6, 298.6], [94.2, 287], [96.6, 274]] },
  { id: 'adductor', muscle: 'adductors', pts: [[97.6, 221.4], [104.6, 226.4], [108.4, 230.8], [106.4, 245], [103, 256.4], [99, 264.6, 1], [97.4, 250], [97, 236]] },
  { id: 'calf-out', muscle: 'calves', pts: [[74.6, 311], [78.6, 317], [80.8, 328], [81, 342], [80.6, 356], [79.4, 368, 1], [76.2, 362], [72.8, 350], [71.8, 338], [72.4, 324]] },
  { id: 'shin', muscle: null, pts: [[84.6, 310], [89.6, 311.6], [91, 326], [91.2, 342], [91.2, 358], [90.6, 372], [88.4, 374], [86.2, 360], [84, 344], [83.2, 326]] },
  { id: 'calf-in', muscle: 'calves', pts: [[96.6, 314], [99.4, 324], [100.2, 336], [99.2, 348], [97.2, 358], [95.2, 364, 1], [93.8, 354], [93.8, 340], [94.4, 328], [95.2, 320]] },
];

// MARK: Back (image-left half)

const back = [
  // Upper back: one trapezius kite from the skull to the shoulder tips and
  // down to a point at mid-spine, divided once (upper = Traps, the lower
  // point = Mid back). Big delt caps as on the front.
  { id: 'traps', muscle: 'traps', pts: [[108.8, 57, 1], [103.6, 58], [98.6, 61], [95.2, 66], [89.6, 69.8], [81, 74.2], [71.6, 78.4], [64.2, 81.6], [72, 86.6], [80.4, 93], [87.4, 100.4], [98.4, 103], [108.8, 105, 1]] },
  { id: 'midtrap', muscle: 'upperback', pts: [[108.8, 105, 1], [98.4, 103], [87.4, 100.4], [91.6, 108], [96.4, 117.4], [101.4, 128], [105.6, 137.6], [108.8, 145, 1]] },
  // Lats: one broad wing each side, the dominant shape, from the armpit
  // and shoulder blade to the narrow waist, meeting the lower back.
  { id: 'lat', muscle: 'lats', pts: [[67.8, 120.6], [70.6, 110.4], [74.6, 101.4], [79.4, 95.2], [86, 101.6], [90.6, 108.6], [95.4, 117.6], [100.4, 128.4], [103.2, 137], [102.6, 148], [101.4, 160], [100.4, 171], [97.4, 180], [91.6, 186.6], [84.4, 190.4], [80.6, 187.6], [80.8, 178], [79.2, 168], [75.8, 160], [71.8, 151], [68.8, 141.4], [67.8, 131]] },
  { id: 'sidedelt', muscle: 'sidedelts', pts: [[64, 80.8], [57, 83.6], [51.4, 89], [48.2, 96.8], [47.4, 106], [48.6, 115.4], [51.6, 122.4], [55, 126.4, 1], [54.4, 117], [54.4, 106], [56, 95.6], [59.6, 87.4]] },
  { id: 'reardelt', muscle: 'reardelts', pts: [[65, 80.4], [72.8, 80.6], [79.6, 83], [77.2, 89.6], [73.4, 98.4], [69.4, 107.8], [64.6, 117.4], [57, 126.6, 1], [56, 118], [56, 107], [57.4, 96.4], [61, 87.2]] },
  // Lower back: one column each side of the spine
  { id: 'erector', muscle: 'lowerback', pts: [[108.8, 145.6, 1], [106.4, 145.4], [104, 150.6], [102.8, 160], [102.4, 172], [102.4, 186], [103, 198], [104.8, 207], [107, 213.6], [108.8, 215.6, 1]] },
  // Glutes: one rounded plate each side, its top following the pelvis
  { id: 'glute', muscle: 'glutes', pts: [[74.2, 206], [78.6, 197.6], [85.4, 193], [93, 194.4], [99, 199], [103.4, 206], [106.6, 215], [108.6, 226], [108.8, 239.6], [106.6, 247.2], [99.6, 251.6], [90, 252.2], [80.6, 249.4], [74.4, 243], [71.2, 233], [70.8, 220], [72, 212]] },
  // Arms: the front's segmentation, triceps and forearm extensors
  { id: 'triceps-lat', muscle: 'triceps', pts: [[49.2, 122.6], [50.2, 128.4], [46.0, 137], [40.8, 145.6], [35.8, 152.6], [31.0, 156.8], [29.4, 152.6], [32.8, 144], [37.6, 135], [42.8, 127.4]] },
  { id: 'triceps-long', muscle: 'triceps', pts: [[53.8, 126.8], [62.4, 129], [61.4, 136.4], [58.4, 145], [53.4, 153.2], [48.4, 158.8, 1], [40.2, 156.4], [42.6, 147.4], [47.4, 138.4], [51.4, 130.6]] },
  { id: 'extensor-out', muscle: 'forearms', pts: [[30.8, 157.6], [39.4, 158.4], [40.2, 163.8], [36.2, 171.6], [30.8, 180], [24.8, 187.6], [19.6, 191.6], [14.8, 189.6], [16.8, 183.4], [20.2, 175.6], [23.8, 167.8], [27.0, 161.4]] },
  { id: 'extensor-in', muscle: 'forearms', pts: [[42.2, 159.4], [49.8, 159.6], [47.2, 166.6], [42.0, 174.4], [36.6, 182.2], [31.0, 189.4], [26.6, 194.4], [22.8, 193.4], [26.0, 187.4], [31.6, 179], [36.8, 170.8], [39.6, 164]] },
  // Legs: two hamstring plates, two calf heads; bare knee hollow, Achilles and heel
  { id: 'hamstring-out', muscle: 'hamstrings', pts: [[72.4, 247.4], [79.6, 252.4], [86.6, 257.6], [88.8, 270], [88.8, 284], [88, 294], [86.6, 300.6, 1], [80.6, 296], [75.2, 286], [71.4, 272], [69.6, 258], [70.4, 250.4]] },
  { id: 'hamstring-in', muscle: 'hamstrings', pts: [[90.8, 255.6], [97, 256], [101.6, 262], [103.4, 274], [102.4, 287], [98.6, 297], [95.2, 300.4, 1], [91.4, 292], [90.4, 278], [90.4, 265]] },
  { id: 'gastro-out', muscle: 'calves', pts: [[75, 309.4], [81.6, 311.2], [86.4, 318], [87.8, 330], [87.4, 344], [84.6, 358, 1], [78.6, 350], [74.2, 338], [72.2, 324], [72.8, 314]] },
  { id: 'gastro-in', muscle: 'calves', pts: [[90, 311.4], [96.6, 311.6], [99.8, 320], [100.6, 332], [99.6, 345], [96.2, 356], [91.6, 362, 1], [89.6, 348], [89, 332], [89.2, 318]] },
];


// MARK: Spline maths

function isCorner(p) { return p.length > 2 && p[2] === 1; }

/** Closed Catmull-Rom through pts, as cubic segments [p0, c1, c2, p1]. */
export function spline(pts, tension = 1) {
  const n = pts.length;
  const segs = [];
  for (let i = 0; i < n; i++) {
    const p0 = pts[(i - 1 + n) % n], p1 = pts[i], p2 = pts[(i + 1) % n], p3 = pts[(i + 2) % n];
    let c1 = [p1[0] + (p2[0] - p0[0]) / 6 * tension, p1[1] + (p2[1] - p0[1]) / 6 * tension];
    let c2 = [p2[0] - (p3[0] - p1[0]) / 6 * tension, p2[1] - (p3[1] - p1[1]) / 6 * tension];
    if (isCorner(p1)) c1 = [p1[0] + (p2[0] - p1[0]) / 3, p1[1] + (p2[1] - p1[1]) / 3];
    if (isCorner(p2)) c2 = [p2[0] + (p1[0] - p2[0]) / 3, p2[1] + (p1[1] - p2[1]) / 3];
    segs.push([p1, c1, c2, p2]);
  }
  return segs;
}

const mirrorPt = (p) => (p.length > 2 ? [2 * CX - p[0], p[1], p[2]] : [2 * CX - p[0], p[1]]);

/** The left half and its mirror as one closed outline. The half runs from
 *  the top centre-left down to a point on the axis; the mirror comes back
 *  up the other side. */
function symmetric(half) {
  const right = half.slice(0, -1).map(mirrorPt).reverse();
  return [...half, ...right];
}

const f = (v) => (Math.round(v * 100) / 100).toString();

function d(segs) {
  let s = `M${f(segs[0][0][0])} ${f(segs[0][0][1])}`;
  for (const [, c1, c2, p] of segs) s += `C${f(c1[0])} ${f(c1[1])} ${f(c2[0])} ${f(c2[1])} ${f(p[0])} ${f(p[1])}`;
  return s + 'Z';
}

export function build() {
  const parts = { front: [], back: [] };
  for (const [view, list] of [['front', front], ['back', back]]) {
    for (const p of list) {
      for (const side of ['l', 'r']) {
        const pts = side === 'l' ? p.pts : p.pts.map(mirrorPt).reverse();
        parts[view].push({ id: `${view}-${p.id}-${side}`, muscle: p.muscle, d: d(spline(pts)) });
      }
    }
  }
  return { parts, body: d(spline(symmetric(outline))), head: d(spline(symmetric(head))) };
}

export function svg() {
  const { parts, body, head: headD } = build();
  let s = `<?xml version="1.0" encoding="UTF-8"?>\n`;
  s += `<!-- Bruut muscle map. Generated by anatomy.mjs; svg2swift.mjs turns it into MuscleArt.swift.\n`;
  s += `     Two figures in one ${BOX.w} x ${BOX.h} box each (the back one is translated right).\n`;
  s += `     class="body": the slate figure. data-muscle: the Muscle case a plate belongs to\n`;
  s += `     (none for a plate that is never coloured). -->\n`;
  s += `<svg xmlns="http://www.w3.org/2000/svg" viewBox="${BOX.x} ${BOX.y} ${BOX.w * 2 + 20} ${BOX.h}" data-figure-width="${BOX.w}" width="${(BOX.w * 2 + 20) * 2}" height="${BOX.h * 2}" style="background:#000">\n`;
  for (const view of ['front', 'back']) {
    const tx = view === 'back' ? ` transform="translate(${BOX.w + 20} 0)"` : '';
    s += `  <g id="${view}"${tx}>\n`;
    s += `    <path id="${view}-body" class="body" fill="#2c2f37" d="${body}"/>\n`;
    s += `    <path id="${view}-head" class="body" fill="#2c2f37" d="${headD}"/>\n`;
    for (const p of parts[view]) {
      const m = p.muscle ? ` data-muscle="${p.muscle}"` : '';
      s += `    <path id="${p.id}"${m} fill="#474b56" stroke="#2c2f37" stroke-width="2.2" d="${p.d}"/>\n`;
    }
    s += `  </g>\n`;
  }
  s += `</svg>\n`;
  return s;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const out = process.argv[2] || join(dirname(fileURLToPath(import.meta.url)), 'muscle-map.svg');
  writeFileSync(out, svg());
  console.log('wrote', out);
}
