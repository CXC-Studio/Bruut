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
  [16.6, 184.8], // wrist, outside
  [12.7, 185.8], [7.8, 187.4], [3.1, 189.4], [0.3, 191.4], [0.4, 194.1], [2.8, 195.5], // thumb: a thick lobe, splayed out and down
  [5, 196.3], // the notch between thumb and fingers
  [2.2, 198.5], [-0.2, 201.7], [-1.3, 206.3], [-0.8, 210.9], [1.3, 215], [4.5, 217.4], [8.5, 218.2], // the finger mass, long and rounded
  [13.2, 216.6], [17.9, 212.2], [22.3, 205.6], // fingers curling in
  [25.6, 199.3], [27.3, 195], [28, 192.5], // wrist, inside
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
  [80.6, 404], [78.4, 410.4], [74, 415.6], [68, 420], [60.6, 424.6], [55.8, 427.8], // instep, turned out
  [53.8, 430.8], [55.6, 433.2], // toes
  [64, 433.8], [76, 434.4], [88, 434.2], [94.4, 433], // flat sole
  [96.8, 430], [97, 423.6], [96, 415], [95.2, 405], // heel and ankle, inside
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
  { id: 'sidedelt', muscle: 'sidedelts', pts: [[64.14,81.11],[57.31,84.02],[51.83,89.29],[48.63,96.92],[47.63,106.01],[48.6,115.4],[51.6,122.4],[55,126.4,1],[54.4,117],[54.4,106],[56,95.6],[59.6,87.4]] },
  { id: 'frontdelt', muscle: 'frontdelts', pts: [[65, 80.4], [72.8, 80.6], [79.6, 83], [77.2, 89.6], [73.4, 98.4], [69.4, 107.8], [64.6, 117.4], [57, 126.6, 1], [56, 118], [56, 107], [57.4, 96.4], [61, 87.2]] },
  { id: 'chest', muscle: 'chest', pts: [[110, 83.8, 1], [99, 82.6], [87.6, 83.4], [79.8, 85.8], [75.6, 92.4], [72.4, 100.2], [69.8, 107.6], [68.6, 113.8, 1], [73, 117.6], [80.4, 120.6], [89.6, 122], [98.6, 121.8], [104.6, 120.8], [110, 119, 1]] },
  { id: 'lat', muscle: 'lats', pts: [[68.38,121.17],[72.6,123.2],[76.6,128.6],[78,137],[77.6,146],[76.83,153.53],[75.46,158.64,1],[72.45,150.9],[69.62,141.7],[68,131.38]] },
  { id: 'serratus1', muscle: 'obliques', pts: [[78.6, 122.6], [85, 123.6], [90.2, 127.4], [89.4, 131.4], [83.4, 131], [79, 128.6]] },
  { id: 'serratus2', muscle: 'obliques', pts: [[79.4, 132.4], [85, 133], [90.8, 136.4], [91.4, 141.4], [85.6, 141.8], [80.4, 139.2]] },
  { id: 'oblique', muscle: 'obliques', pts: [[78.4,141.6],[86,143.4],[92,146.8],[93.4,156],[94.4,168],[96,182],[98.8,196],[102.4,208],[105.6,215,1],[96.4,211],[86.4,204],[79.06,196.87],[80.43,186.65],[81.52,174.78],[80.12,162.65],[78.6,151]] },
  { id: 'abs1', muscle: 'abs', pts: [[110, 120.6, 1], [100, 121.2], [92.4, 123.8], [90.8, 130], [92.8, 136.6], [100, 138.6], [110, 138.8, 1]] },
  { id: 'abs2', muscle: 'abs', pts: [[110, 138.8, 1], [100.4, 138.8], [94.2, 140.6], [93.4, 147.6], [94.8, 154.2], [101, 155.4], [110, 155.6, 1]] },
  { id: 'abs3', muscle: 'abs', pts: [[110, 155.6, 1], [101.4, 155.6], [95.2, 157.4], [94.8, 164.2], [96.2, 170.8], [102, 172], [110, 172.2, 1]] },
  { id: 'abs4', muscle: 'abs', pts: [[110, 172.2, 1], [102.2, 172.2], [96.8, 174.4], [97, 185], [99, 196.4], [102.4, 207.4], [106.2, 215.4], [110, 218.6, 1]] },
  { id: 'triceps-side', muscle: 'triceps', pts: [[50.38,122.86],[50.2,128.4],[46,137],[40.8,145.6],[35.8,152.6],[31.32,156.93],[30.68,153.21],[34.43,144.89],[39.21,135.95],[44.23,128.57]] },
  { id: 'biceps', muscle: 'biceps', pts: [[53.8,126.8],[61.88,128.88],[60.46,136.06],[57.46,144.64],[53.01,152.95],[48.4,158.8,1],[40.2,156.4],[42.6,147.4],[47.4,138.4],[51.4,130.6]] },
  { id: 'brachiorad', muscle: 'forearms', pts: [[30.8, 157.6], [38, 158.2], [38.2, 163.4], [34.6, 170.4], [29.8, 177.6], [24.8, 183], [21.2, 185.4, 1], [17.4, 182], [19.6, 176.4], [23, 169], [26.6, 161.6]] },
  { id: 'flexors', muscle: 'forearms', pts: [[42.06,159.33],[48.87,159.09],[45.67,166.09],[40.93,173.92],[36.2,181.6],[31.2,186.8],[27.2,189.4,1],[24.6,186.8],[27.6,181.2],[32.4,174.2],[37,167.2],[39.6,162.4]] },
  { id: 'vlat', muscle: 'quads', pts: [[72.17,211.62],[79.6,216.4],[84.2,228],[86.2,244],[86.6,260],[86.8,276],[87.4,290],[86.8,300.6,1],[80.6,296],[74.6,285],[70.73,269.99],[68.93,251.99],[69.37,230.01]] },
  { id: 'rectus', muscle: 'quads', pts: [[87.8, 219.6], [93.6, 223.6], [96.6, 236], [97.4, 252], [95.8, 264], [92.2, 276.4], [88.8, 289.2, 1], [87.4, 282], [86.8, 268], [86.6, 252], [86.4, 236]] },
  { id: 'vmed', muscle: 'quads', pts: [[96.6, 260], [99.6, 266], [100.4, 276], [99.9, 286], [98.2, 294.6], [95.2, 300.6, 1], [91.4, 298.8], [90.6, 291.4], [92, 281.6], [94.2, 269.6]] },
  { id: 'adductor', muscle: 'adductors', pts: [[97.6, 221.4], [104.19, 226.25], [106.84, 230.44], [104.81, 244.78], [102.6, 256], [101.2, 263.2, 1], [98.2, 251], [97, 236]] },
  { id: 'calf-out', muscle: 'calves', pts: [[75.86,311.26],[78.34,316.76],[79.2,328],[79.4,342],[78.8,356],[78.09,365.84,1],[75.84,359.76],[73.45,349.81],[72.15,337.98],[73.6,324.23]] },
  { id: 'shin', muscle: null, pts: [[82.4, 310], [87.4, 311.4], [88.8, 326], [88.6, 342], [88.4, 358], [87.6, 370], [85.6, 372.4], [83.4, 360], [81.6, 344], [80.8, 326]] },
  { id: 'calf-in', muscle: 'calves', pts: [[94.77,313.77],[95.59,315.74],[97.23,322.34],[98.62,332.11],[99.4,342],[98.6,354],[96.8,363.6],[95.2,370,1],[93.2,360],[92.6,346],[92.8,332],[93,322],[93.6,317.2]] },
];

// MARK: Back (image-left half)

const back = [
  // Upper back: one trapezius kite from the skull to the shoulder tips and
  // down to a point at mid-spine, divided once (upper = Traps, the lower
  // point = Mid back). Big delt caps as on the front.
  { id: 'traps', muscle: 'traps', pts: [[108.8, 60.2, 1], [103.8, 60.4], [99, 62.6], [95.2, 66.8], [89.6, 70.2], [81, 74.4], [74.4, 77.4], [78.4, 82.4], [78.8, 88.2], [80.4, 93.2], [85.2, 97.4], [97.6, 99], [108.8, 100.6, 1]] },
  { id: 'midtrap', muscle: 'upperback', pts: [[108.8, 100.6, 1], [97.6, 99], [85.2, 97.4], [90.4, 106], [95.6, 116], [100.8, 127], [105, 137.6], [108.8, 147.6, 1]] },
  // Lats: one broad wing each side, the dominant shape, from the armpit
  // and shoulder blade to the narrow waist, meeting the lower back.
  { id: 'lat', muscle: 'lats', pts: [[68.1, 120.58], [70.6, 110.4], [74.6, 101.4], [79.4, 95.2], [86, 101.6], [90.6, 108.6], [95.4, 117.6], [100.4, 128.4], [103.2, 137], [102.6, 148], [101.4, 160], [100.4, 171], [99.4, 182], [96.6, 188.4], [90.4, 191.4], [83, 190.4], [80.82, 186.07], [81.32, 178], [79.7, 167.84], [76.13, 159.85], [72.08, 150.9], [69.09, 141.33], [68.1, 130.99]] },
  { id: 'sidedelt', muscle: 'sidedelts', pts: [[64.14,81.11],[57.31,84.02],[51.83,89.29],[48.63,96.92],[47.63,106.01],[48.6,115.4],[51.6,122.4],[55,126.4,1],[54.4,117],[54.4,106],[56,95.6],[59.6,87.4]] },
  { id: 'reardelt', muscle: 'reardelts', pts: [[65, 80.4], [72.8, 80.6], [79.6, 83], [77.2, 89.6], [73.4, 98.4], [69.4, 107.8], [64.6, 117.4], [57, 126.6, 1], [56, 118], [56, 107], [57.4, 96.4], [61, 87.2]] },
  // Lower back: one column each side of the spine
  { id: 'erector', muscle: 'lowerback', pts: [[108.8, 147.8, 1], [106.4, 147.6], [104, 152], [102.8, 160], [102.2, 170], [101.4, 180], [100.8, 190], [101.6, 200], [103.6, 208], [106.4, 214], [108.8, 216, 1]] },
  // Glutes: one rounded plate each side, its top following the pelvis
  { id: 'glute', muscle: 'glutes', pts: [[73,204.41],[76.73,196.06],[82.29,191.51],[90,191.4],[97.4,193.2],[100.4,197.6],[104.4,206.6],[107.2,217],[106.38,225.96],[105.87,239.14],[103.69,246.8],[98.71,251.48],[90,252.2],[80.4,249.6],[72.4,245.6],[69.93,236.05],[69.97,224.14],[71.36,211.21]] },
  // Arms: the front's segmentation, triceps and forearm extensors
  { id: 'triceps-lat', muscle: 'triceps', pts: [[50.38,122.86],[50.2,128.4],[46,137],[40.8,145.6],[35.8,152.6],[31.32,156.93],[30.68,153.21],[34.43,144.89],[39.21,135.95],[44.23,128.57]] },
  { id: 'triceps-long', muscle: 'triceps', pts: [[53.8,126.8],[61.88,128.88],[60.46,136.06],[57.46,144.64],[53.01,152.95],[48.4,158.8,1],[40.2,156.4],[42.6,147.4],[47.4,138.4],[51.4,130.6]] },
  { id: 'extensor-out', muscle: 'forearms', pts: [[30.8, 157.6], [38, 158.2], [38.2, 163.4], [34.6, 170.4], [29.8, 177.6], [24.8, 183], [21.2, 185.4, 1], [17.4, 182], [19.6, 176.4], [23, 169], [26.6, 161.6]] },
  { id: 'extensor-in', muscle: 'forearms', pts: [[42.06,159.33],[48.87,159.09],[45.67,166.09],[40.93,173.92],[36.2,181.6],[31.2,186.8],[27.2,189.4,1],[24.6,186.8],[27.6,181.2],[32.4,174.2],[37,167.2],[39.6,162.4]] },
  // Legs: two hamstring plates, two calf heads; bare knee hollow, Achilles and heel
  { id: 'hamstring-out', muscle: 'hamstrings', pts: [[72.4, 247.4], [79.6, 252.4], [86.6, 257.6], [88.8, 270], [88.8, 284], [88, 294], [86.6, 300.6, 1], [80.6, 296], [75.2, 286], [71.4, 272], [69.6, 258], [70.4, 250.4]] },
  { id: 'hamstring-in', muscle: 'hamstrings', pts: [[90.6,254.6],[97.4,254.4],[102,255.95],[101.85,265.83],[100.63,279.83],[98.14,292.48],[95.2,300.4,1],[91.4,292],[90.2,278],[90.2,265]] },
  { id: 'gastro-out', muscle: 'calves', pts: [[77.4, 311], [82.2, 312.4], [86.4, 318.8], [87.8, 330], [87.4, 344], [85, 362, 1], [78.6, 352], [74.2, 340], [73.8, 326.27], [74.96, 315.6]] },
  { id: 'gastro-in', muscle: 'calves', pts: [[90,311.4],[94.02,311.18],[96.92,320.56],[98.28,333.27],[99.08,346.95],[96.6,360],[92,369.6,1],[89.8,354],[89,336],[89.2,318]] },
  { id: 'heel', muscle: null, pts: [[86.6, 416], [92.4, 415.4], [96, 420.4], [96, 428], [92.6, 432.2], [87, 432.2], [84.2, 428], [84.4, 421]] },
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

export { outline, head, front, back, CX };

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const out = process.argv[2] || join(dirname(fileURLToPath(import.meta.url)), 'muscle-map.svg');
  writeFileSync(out, svg());
  console.log('wrote', out);
}
