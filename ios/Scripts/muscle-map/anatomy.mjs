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
export const BOX = { x: 4, y: 3, w: 212, h: 434 };

// MARK: Body (one silhouette for both sides)

const outline = [
  [97.8, 49], [97.4, 57.4], // neck
  [93, 64.4], [84, 70.6], [74, 75.8], [66.2, 80.2], // trap slope
  [58.6, 84.4], [53.8, 90.6], [51, 99], [50.8, 108.6], [52.2, 117.4], // deltoid
  [48.4, 126], [43.4, 135.4], [38.6, 145], [34.8, 153.4], // upper arm, outside
  [32, 160], // elbow
  [28.4, 167], [24.6, 175], [21.4, 182.4], [19.4, 188.4], // forearm
  [19.2, 191.6], // wrist
  [16.1, 193.8], [13, 194.7], [10.8, 196.9], [10.8, 200.2], [12.3, 202.4], [11.1, 206.1], [11.2, 210.3], [12.8, 213.6], [15, 214.9], [18.3, 214.9], [22, 213.1], [25.6, 209.4], [28.8, 204.3], [30.9, 198.6], // mitten hand, thumb out
  [32.4, 195.6], // wrist, inside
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
  [79.2, 410.4], [73.4, 418], [65.4, 424.4], [59.2, 428.2], [58.8, 431.8], [66.4, 433.4], [80, 433.4], [92.2, 432.4], [95.6, 429.4], // wedge foot
  [95.2, 418], [94.8, 406], // ankle, inside
  [96.6, 390], [98.4, 374], [100.4, 358], [101, 344], [99.4, 330], [97, 318], // calf, inside
  [98, 308], [99, 298], // knee, inside
  [100.6, 284], [102.6, 268], [104.6, 252], [106.6, 238], [108.4, 229], // thigh, inside
  [110, 225.4, 1], // crotch
];

const head = [
  [110, 6], [100.2, 8.4], [93.2, 15], [90.4, 24.4], [90.2, 30.6], [88.8, 33], [89.2, 38.4], [91.2, 40.6], [93, 45.6], [96.8, 50.6], [102.6, 54], [110, 55.4],
];

// MARK: Front (image-left half)

const front = [
  { id: 'neck', muscle: null, pts: [[97.6, 50.6], [99.8, 55], [104.2, 66], [107.8, 76.6], [106.6, 80.4], [102.6, 73.4], [98.8, 63.4], [97.2, 56.6]] },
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
  { id: 'traps', muscle: 'traps', pts: [[110, 47.6, 1], [104.4, 49.6], [99.8, 55.4], [97.4, 62.4], [90.6, 68.4], [80.6, 74], [70.6, 78.6], [64.4, 82.2], [72.4, 85], [84.4, 87.2], [96.4, 90.8], [104.4, 94], [110, 96.2, 1]] },
  { id: 'midtrap', muscle: 'upperback', pts: [[110, 96.2, 1], [102.2, 94.8], [91.4, 91.8], [81.6, 89.6], [79.6, 93.6], [84.4, 103], [90.6, 115.6], [97.2, 129.6], [103.4, 143.6], [110, 158, 1]] },
  { id: 'scapula', muscle: 'upperback', pts: [[80.4, 95], [84.4, 103.6], [89.8, 114.6], [93.2, 124.4], [86, 127.4], [77.6, 126.6], [71.8, 122], [70.2, 113.6], [72.6, 104], [76.4, 97.4]] },
  { id: 'sidedelt', muscle: 'sidedelts', pts: [[64.8, 81.6], [58.6, 84.6], [53.8, 90.6], [51.4, 98.6], [51.2, 107.6], [52.6, 116.2], [55.6, 123.2], [58.4, 126.6, 1], [57.6, 118], [57.4, 107], [58.6, 96.6], [61.6, 88]] },
  { id: 'reardelt', muscle: 'reardelts', pts: [[65.6, 81.6], [72.6, 82.4], [79.4, 85.8], [78.2, 91.8], [74, 99.6], [69.6, 108.2], [65.4, 117.4], [60, 126.6, 1], [58.8, 118], [58.8, 107], [60, 96.6], [62.8, 87.8]] },
  { id: 'lat', muscle: 'lats', pts: [[73.8, 118.4], [80, 124.6], [88, 127.6], [95, 128.6], [98.8, 134.2], [102.2, 144], [103.6, 154], [102.4, 164], [98.4, 174], [93, 183], [86.2, 189.6], [80, 190.4], [78.4, 182], [79.4, 170], [78.8, 158], [77.2, 146], [75.4, 134], [74.4, 124]] },
  { id: 'erector', muscle: 'lowerback', pts: [[110, 157.6, 1], [104.8, 158.2], [101.8, 163.4], [100, 172], [99.2, 184], [99.2, 196], [100.2, 206], [103, 213.6], [106.6, 217.6], [110, 218.8, 1]] },
  { id: 'glutemed', muscle: 'glutes', pts: [[78, 190.2], [86.4, 191.8], [94.2, 195], [98.8, 199.8], [98.6, 206], [92.4, 209.4], [84, 212.4], [75.8, 215.4], [71.8, 214], [73.4, 203.4], [75.8, 195.6]] },
  { id: 'glute', muscle: 'glutes', pts: [[71, 217.4], [78.6, 212.2], [88, 209.4], [96.8, 209.6], [103.2, 213.6], [107.6, 220.2], [110, 228, 1], [110, 245, 1], [107.2, 252.4], [100, 257.4], [89.6, 258], [80, 254.6], [73.6, 247.6], [70.6, 238], [70, 227]] },
  { id: 'triceps-lat', muscle: 'triceps', pts: [[55.4, 122.6], [56.4, 128.4], [52.2, 137], [47, 145.6], [42, 152.6], [37.2, 156.8], [35.6, 152.6], [39, 144], [43.8, 135], [49, 127.4]] },
  { id: 'triceps-long', muscle: 'triceps', pts: [[60, 126.8], [68.6, 129], [67.6, 136.4], [64.6, 145], [59.6, 153.2], [54.6, 158.8, 1], [46.4, 156.4], [48.8, 147.4], [53.6, 138.4], [57.6, 130.6]] },
  { id: 'extensor-out', muscle: 'forearms', pts: [[36.6, 157.6], [45.2, 158.4], [46, 163.8], [42, 171.6], [36.6, 180], [30.6, 187.6], [25.4, 191.6], [20.6, 189.6], [22.6, 183.4], [26, 175.6], [29.6, 167.8], [32.8, 161.4]] },
  { id: 'extensor-in', muscle: 'forearms', pts: [[48, 159.4], [55.6, 159.6], [53, 166.6], [47.8, 174.4], [42.4, 182.2], [36.8, 189.4], [32.4, 194.4], [28.6, 193.4], [31.8, 187.4], [37.4, 179], [42.6, 170.8], [45.4, 164]] },
  { id: 'hamstring-out', muscle: 'hamstrings', pts: [[71.2, 246], [79.6, 253.4], [86.8, 257.2], [88.4, 271], [87.6, 285], [85, 298.4, 1], [79.2, 292], [73.8, 280], [70.4, 266], [69.4, 254]] },
  { id: 'hamstring-in', muscle: 'hamstrings', pts: [[90.6, 257.6], [97.8, 256.4], [104.2, 255], [104.8, 265], [103, 279], [100.2, 291], [96.4, 300, 1], [92.6, 290], [90.8, 276], [90.2, 266]] },
  { id: 'gastro-out', muscle: 'calves', pts: [[75.2, 304.4], [83, 306.6], [87.6, 315.6], [88.6, 330], [87.6, 344], [84.6, 357, 1], [78.4, 349], [73.6, 337], [71.6, 324], [72.6, 311]] },
  { id: 'gastro-in', muscle: 'calves', pts: [[90.6, 307.6], [96.8, 307.2], [99.8, 316], [100.8, 330], [99.6, 344], [96.6, 356], [91.6, 362.4, 1], [89.6, 348], [89.4, 332], [89.4, 318]] },
  { id: 'soleus', muscle: 'calves', pts: [[75.8, 353.6], [82.6, 360], [87.4, 370], [88.2, 382], [86.2, 392], [82.6, 390], [78.6, 378], [76.2, 366]] },
  { id: 'soleus-in', muscle: 'calves', pts: [[97.8, 361.4], [99.8, 370], [98.6, 382], [95, 392], [92.4, 392], [92.4, 380], [94.6, 370]] },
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
