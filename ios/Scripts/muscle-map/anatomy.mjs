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
export const BOX = { x: 4, y: -1, w: 212, h: 438 };

// MARK: Body (one silhouette for both sides)

const outline = [
  [96.4, 50], [95.6, 58.4], // neck
  [91.4, 64.6], [84, 70.4], [74, 75.8], [66.2, 80.2], // trap slope
  [58.6, 84.4], [53.8, 90.6], [51, 99], [50.8, 108.6], [52.2, 117.4], // deltoid
  [48.4, 126], [43.4, 135.4], [38.6, 145], [34.8, 153.4], // upper arm, outside
  [32, 160], // elbow
  [28.4, 167], [24.6, 175], [21.4, 182.4], [19.4, 188.4], // forearm
  [21.6, 192.9], // wrist
  [19.2, 194.9], [16.8, 196], [12.4, 197.5], [9, 200], [8.6, 202.5], [11, 203.5], // thumb, pointing out
  [12.5, 205.7], [10.8, 209], [9.3, 213.5], [8.7, 217.7], [9.2, 221.4], [11.2, 224], [14.4, 224.4], [18.2, 222.7], [22, 219.1], [25.4, 214.1], [27.9, 208.7], [29.9, 202.9], // fingers
  [31.3, 198], // wrist, inside
  [36.6, 190.6], [41.8, 183.4], [47, 175.4], [51.8, 167], // forearm, inside
  [56.4, 158.4], // elbow, inside
  [62.2, 150], [66.6, 140], [70.2, 130], [72.2, 121.6], // upper arm, inside
  [73.4, 116.6, 1], // armpit
  [74.2, 124], [75.4, 134], [77.2, 146], [78.8, 158], [79.6, 169], [79.4, 178], // lats to waist
  [77.4, 188], [74, 198], [71.2, 208], [70, 218], // hip
  [68.8, 230], [68.2, 244], [68.8, 258], [70.4, 274], [72.8, 290], // thigh
  [75, 300], [75.6, 309], // knee
  [73.4, 318], [71.4, 330], [71.2, 344], [73.2, 360], [76.6, 376], [79, 390], // calf
  [80.6, 402], // ankle
  [79.8, 408.6], [78, 415.4], [75.4, 422.6], [73.2, 428.6], [73.6, 432.6], // foot, outside edge
  [78.6, 434.4], [85.6, 435], [92, 434.4], [96.4, 432.4], // toes, a little splayed
  [97.2, 428], [96.2, 422.6], [96.8, 416.8], // arch
  [95.6, 410.4], [95, 404], // ankle, inside
  [96.6, 390], [98.4, 374], [100.4, 358], [101, 344], [99.4, 330], [97, 318], // calf, inside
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
  { id: 'sidedelt', muscle: 'sidedelts', pts: [[64.8, 81.6], [58.6, 84.6], [53.8, 90.6], [51.4, 98.6], [51.2, 107.6], [52.6, 116.2], [55.6, 123.2], [58.4, 126.6, 1], [57.6, 118], [57.4, 107], [58.6, 96.6], [61.6, 88]] },
  { id: 'frontdelt', muscle: 'frontdelts', pts: [[65.6, 81.2], [72.8, 81], [79.6, 83], [77.4, 89.6], [73.6, 98.2], [69.6, 107.6], [65.6, 117.4], [60, 126.6, 1], [58.8, 118], [58.8, 107], [60, 96.6], [62.8, 87.8]] },
  { id: 'chest', muscle: 'chest', pts: [[110, 83.8, 1], [99, 82.6], [87.6, 83.4], [79.8, 85.8], [75.6, 92.4], [72.6, 100.4], [70.8, 108], [71.4, 114.2], [75.8, 118.6], [84.4, 121.4], [94.6, 122.2], [103, 121.2], [110, 119, 1]] },
  { id: 'serratus1', muscle: 'obliques', pts: [[76, 121.6], [84.4, 123.2], [90.2, 127.4], [89.4, 131.4], [83, 131], [77.2, 128.4]] },
  { id: 'serratus2', muscle: 'obliques', pts: [[77.2, 131.6], [84, 132.4], [90.8, 136.4], [91.4, 141.4], [85.6, 141.8], [78.6, 139]] },
  { id: 'oblique', muscle: 'obliques', pts: [[78.4, 141.6], [86, 143.4], [92, 146.8], [93.4, 156], [94.4, 168], [96, 182], [98.8, 196], [102.4, 208], [105.6, 215, 1], [96.4, 211], [86.4, 204], [78.4, 196.6], [78.4, 186], [79.4, 175], [79.4, 163], [78.6, 151]] },
  { id: 'abs1', muscle: 'abs', pts: [[110, 120.6, 1], [100, 121.2], [92.4, 123.8], [90.8, 130], [92.8, 136.6], [100, 138.6], [110, 138.8, 1]] },
  { id: 'abs2', muscle: 'abs', pts: [[110, 138.8, 1], [100.4, 138.8], [94.2, 140.6], [93.4, 147.6], [94.8, 154.2], [101, 155.4], [110, 155.6, 1]] },
  { id: 'abs3', muscle: 'abs', pts: [[110, 155.6, 1], [101.4, 155.6], [95.2, 157.4], [94.8, 164.2], [96.2, 170.8], [102, 172], [110, 172.2, 1]] },
  { id: 'abs4', muscle: 'abs', pts: [[110, 172.2, 1], [102.2, 172.2], [96.8, 174.4], [97, 185], [99, 196.4], [102.4, 207.4], [106.2, 215.4], [110, 218.6, 1]] },
  { id: 'triceps-side', muscle: 'triceps', pts: [[55.4, 122.6], [56.4, 128.4], [52.2, 137], [47, 145.6], [42, 152.6], [37.2, 156.8], [35.6, 152.6], [39, 144], [43.8, 135], [49, 127.4]] },
  { id: 'biceps', muscle: 'biceps', pts: [[60, 126.8], [68.6, 129], [67.6, 136.4], [64.6, 145], [59.6, 153.2], [54.6, 158.8, 1], [46.4, 156.4], [48.8, 147.4], [53.6, 138.4], [57.6, 130.6]] },
  { id: 'brachiorad', muscle: 'forearms', pts: [[36.6, 157.6], [45.2, 158.4], [46, 163.8], [42, 171.6], [36.6, 180], [30.6, 187.6], [25.4, 191.6], [20.6, 189.6], [22.6, 183.4], [26, 175.6], [29.6, 167.8], [32.8, 161.4]] },
  { id: 'flexors', muscle: 'forearms', pts: [[48, 159.4], [55.6, 159.6], [53, 166.6], [47.8, 174.4], [42.4, 182.2], [36.8, 189.4], [32.4, 194.4], [28.6, 193.4], [31.8, 187.4], [37.4, 179], [42.6, 170.8], [45.4, 164]] },
  { id: 'vlat', muscle: 'quads', pts: [[72, 211.6], [79.6, 216.4], [84.2, 228], [86.2, 244], [86.6, 260], [86.8, 276], [87.4, 290], [86.8, 300.6, 1], [80.6, 296], [74.6, 285], [70.6, 270], [68.8, 252], [69.2, 230]] },
  { id: 'rectus', muscle: 'quads', pts: [[87.8, 219.6], [93.6, 223.6], [96.6, 236], [97.4, 252], [96.6, 268], [94.6, 282], [91.6, 293.6, 1], [88.6, 284], [87, 268], [86.6, 252], [86.4, 236]] },
  { id: 'vmed', muscle: 'quads', pts: [[99.6, 258], [103.2, 267], [103.4, 280], [101.4, 292.4], [97.2, 300.6], [92.6, 298.6], [94.2, 287], [96.6, 274]] },
  { id: 'adductor', muscle: 'adductors', pts: [[97.6, 221.4], [104.6, 226.4], [108.4, 230.8], [106.4, 245], [103, 256.4], [99, 264.6, 1], [97.4, 250], [97, 236]] },
  { id: 'calf-out', muscle: 'calves', pts: [[75, 310], [79.4, 316], [81.6, 330], [81.8, 346], [82.6, 362], [83.8, 378], [81.6, 390], [76.4, 376], [72.6, 360], [71.4, 344], [71.8, 328]] },
  { id: 'shin', muscle: null, pts: [[84.6, 309], [89.6, 310.6], [91.2, 326], [91.4, 344], [92, 362], [92.8, 380], [92.8, 396], [89.8, 398], [86.4, 380], [84, 360], [83.2, 340], [83.2, 322]] },
  { id: 'calf-in', muscle: 'calves', pts: [[96.6, 314], [99.8, 325], [101, 340], [100, 356], [97.8, 370], [95.4, 384], [93.6, 372], [93.8, 356], [94.6, 340], [95.2, 326]] },
];

// MARK: Back (image-left half)

const back = [
  // Upper back, in the front's rhythm: trap wedges each side of the neck,
  // a central diamond (mid and lower traps), a shoulder blade each side.
  { id: 'traps', muscle: 'traps', pts: [[108.8, 57.4, 1], [103.6, 58], [98.6, 60.8], [95, 66], [89.6, 69.8], [81, 74.4], [71.6, 78.8], [65.2, 82.4], [72.8, 85.2], [83.6, 86.6], [93.4, 87.2], [101, 85], [106.4, 79.6], [108.8, 70, 1]] },
  { id: 'midtrap', muscle: 'upperback', pts: [[108.8, 85.6, 1], [103.8, 91], [98.4, 98], [95.6, 105.6], [98.2, 115], [103.2, 127.6], [108.8, 140.6, 1]] },
  { id: 'scapula', muscle: 'upperback', pts: [[79.6, 90.8], [87.8, 90.6], [93, 95.6], [91.4, 104.6], [91.2, 114.6], [88.6, 121.8], [82.6, 124.2], [76.6, 121.8], [73.2, 114.6], [73.6, 104.6], [76, 96.4]] },
  { id: 'sidedelt', muscle: 'sidedelts', pts: [[64.8, 81.6], [58.6, 84.6], [53.8, 90.6], [51.4, 98.6], [51.2, 107.6], [52.6, 116.2], [55.6, 123.2], [58.4, 126.6, 1], [57.6, 118], [57.4, 107], [58.6, 96.6], [61.6, 88]] },
  { id: 'reardelt', muscle: 'reardelts', pts: [[65.6, 81.2], [72.8, 81], [79.6, 83], [77.4, 89.6], [73.6, 98.2], [69.6, 107.6], [65.6, 117.4], [60, 126.6, 1], [58.8, 118], [58.8, 107], [60, 96.6], [62.8, 87.8]] },
  // Lats: a tapered wing each side, split once like the pec over the serratus
  { id: 'lat-upper', muscle: 'lats', pts: [[74, 118.8], [78.8, 124.6], [85.6, 127.6], [92.4, 127.4], [97.4, 125.4], [100.6, 132], [101.6, 142], [101.2, 152.4], [95.6, 151], [88.6, 146.4], [82, 141.4], [77.4, 137.4], [75.2, 128.4]] },
  { id: 'lat-lower', muscle: 'lats', pts: [[77.8, 139.8], [83.6, 144], [90, 148.8], [96.6, 153.4], [101, 155.4], [101, 163], [99.4, 170], [95.4, 178], [89.4, 184.6], [82.6, 188.4], [79.2, 185.2], [79.4, 174], [79.4, 163.6], [78.2, 151]] },
  // Lower back: two erector columns of three blocks, like the ab stack
  { id: 'erector1', muscle: 'lowerback', pts: [[108.8, 144.2, 1], [104.8, 145.4], [102.8, 151.2], [102.4, 160], [102.8, 167.6], [108.8, 168, 1]] },
  { id: 'erector2', muscle: 'lowerback', pts: [[108.8, 168, 1], [102.8, 168], [101.8, 175], [101.8, 184], [102.6, 191.6], [108.8, 192, 1]] },
  { id: 'erector3', muscle: 'lowerback', pts: [[108.8, 192, 1], [102.6, 192], [102, 199], [102.8, 207], [105.4, 213.4], [108.8, 216.4, 1]] },
  // Hips: a small glute medius above a round glute
  { id: 'glutemed', muscle: 'glutes', pts: [[79.4, 191.2], [86.4, 192.8], [93.2, 196], [98.2, 200.6], [97.4, 206], [90, 207.8], [82, 209.4], [75.8, 210.4], [74, 203], [76.4, 195.4]] },
  { id: 'glute', muscle: 'glutes', pts: [[72.6, 214.6], [79.6, 210.2], [88.4, 208.8], [96.6, 210], [102.6, 214], [106.6, 220.6], [108.6, 228.4], [108.8, 239.6], [106.6, 247.2], [99.6, 251.6], [90, 252.2], [80.6, 249.4], [74.4, 243], [71.2, 233], [71, 222.4]] },
  // Arms: the front's segmentation, triceps and forearm extensors
  { id: 'triceps-lat', muscle: 'triceps', pts: [[55.4, 122.6], [56.4, 128.4], [52.2, 137], [47, 145.6], [42, 152.6], [37.2, 156.8], [35.6, 152.6], [39, 144], [43.8, 135], [49, 127.4]] },
  { id: 'triceps-long', muscle: 'triceps', pts: [[60, 126.8], [68.6, 129], [67.6, 136.4], [64.6, 145], [59.6, 153.2], [54.6, 158.8, 1], [46.4, 156.4], [48.8, 147.4], [53.6, 138.4], [57.6, 130.6]] },
  { id: 'extensor-out', muscle: 'forearms', pts: [[36.6, 157.6], [45.2, 158.4], [46, 163.8], [42, 171.6], [36.6, 180], [30.6, 187.6], [25.4, 191.6], [20.6, 189.6], [22.6, 183.4], [26, 175.6], [29.6, 167.8], [32.8, 161.4]] },
  { id: 'extensor-in', muscle: 'forearms', pts: [[48, 159.4], [55.6, 159.6], [53, 166.6], [47.8, 174.4], [42.4, 182.2], [36.8, 189.4], [32.4, 194.4], [28.6, 193.4], [31.8, 187.4], [37.4, 179], [42.6, 170.8], [45.4, 164]] },
  // Legs: three hamstring teardrops and the adductor strip, as the quads
  { id: 'adductor', muscle: 'adductors', pts: [[100.6, 252.8], [105.6, 251.2], [108, 248], [106.6, 258.6], [103.6, 266.6], [100.2, 270.4, 1], [98.8, 262]] },
  { id: 'hamstring-out', muscle: 'hamstrings', pts: [[72.4, 247.4], [79, 252.2], [84.6, 258], [86.4, 270], [86.8, 284], [87.4, 293], [86.8, 300.6, 1], [81, 296], [75.4, 286], [71.4, 272], [69.6, 258], [70.4, 250.4]] },
  { id: 'hamstring-mid', muscle: 'hamstrings', pts: [[88.8, 255.6], [93.8, 256.4], [96.4, 265], [97.2, 278], [96.4, 288], [93.8, 295.6], [91.6, 298.4, 1], [88.6, 289], [87.6, 276], [87.6, 264]] },
  { id: 'hamstring-in', muscle: 'hamstrings', pts: [[99.6, 268.4], [102.6, 274.6], [103.4, 284], [101.4, 294], [97.4, 300.6], [94.4, 298.6], [96.6, 288.4], [98, 278]] },
  // Lower legs: two gastrocnemius heads over the soleus, ending where the front's do
  { id: 'gastro-out', muscle: 'calves', pts: [[75, 309.4], [81.6, 311.2], [86.4, 318.4], [88, 332], [87.4, 346], [84.6, 358, 1], [78.6, 350], [74, 338], [72, 324], [72.6, 314]] },
  { id: 'gastro-in', muscle: 'calves', pts: [[90.2, 311.4], [96.8, 311.6], [100.2, 320], [101, 334], [99.6, 348], [96, 358], [91.6, 362.4, 1], [89.6, 348], [89, 332], [89, 318]] },
  { id: 'soleus', muscle: 'calves', pts: [[74.8, 360.4], [81.4, 364], [86.4, 372], [87.4, 384], [84.2, 392.6], [80.6, 390.4], [77.2, 378]] },
  { id: 'soleus-in', muscle: 'calves', pts: [[97.8, 364.4], [99.6, 372], [97.6, 384], [93.8, 394], [91, 392.6], [91.6, 380], [94, 370]] },
  { id: 'heel', muscle: null, pts: [[84, 413.2], [88.6, 412.6], [92.8, 414.4], [94.2, 421], [93, 428], [88.8, 431.6], [84.4, 430.2], [82.2, 424], [82.4, 417.4]] },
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
