// Bruut muscle map: anatomy source.
//
// Every shape is a closed list of on-curve points, drawn as a smooth
// Catmull-Rom spline (converted to cubic Beziers). A point written as
// [x, y, 1] is a corner. Only the image-left half is written; the right half
// is its mirror about x = 110. Units: a 220 x 440 design box, cropped to
// BOX on output.
//
//   node anatomy.mjs            -> muscle-map.svg (the source the app uses)
//
// Then `node svg2swift.mjs` turns muscle-map.svg into MuscleArt.swift.

import { writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const CX = 110;
export const BOX = { x: 32, y: 4, w: 156, h: 436 };

// MARK: Body (neutral, never coloured)

const outline = [
  [98.5, 57], [98, 69],
  [92, 76.5], [82, 81.5], [70, 86], // trap slope
  [62.5, 89.5], [57.5, 95], [55.2, 104], [55, 116], [56, 127], // deltoid
  [54, 141], [51.5, 157], [49.2, 171], [47.6, 180], // upper arm, elbow
  [45.2, 190], [43, 202], [41.6, 213], [41, 221], // forearm to wrist
  [39.3, 230], [38.4, 241], [39.4, 252], [41.6, 261], [45, 266.5], [48.6, 263], // hand
  [50.6, 252], [51.6, 240], [51.4, 229], [51.2, 222], // inside of hand, wrist
  [53.2, 210], [57, 198], [60.6, 188.5], [62, 179], // forearm inner, elbow
  [64.6, 165], [68, 151], [70.4, 138], [72, 125, 1], // upper arm inner, armpit
  [72.6, 137], [73.8, 151], [77, 165], [79, 176], [79, 188], [76.8, 200], [74.3, 212], [72.6, 224], // torso
  [71.2, 240], [71, 258], [72.8, 280], [76.2, 300], [79.8, 316], // thigh
  [81.2, 328], [80.6, 340], // knee
  [79.6, 352], [80.4, 366], [82.8, 382], [85.8, 398], [87.8, 410], // calf
  [87.4, 418], [84.8, 428], [85.6, 434.5], [91.5, 437.2], [99.5, 436.8], [103.4, 433], [102.6, 424], [101.6, 414], // foot
  [103, 400], [105.4, 382], [106.4, 364], [105.6, 348], [103.6, 336], [103.2, 326], // inner calf, knee
  [104, 312], [105, 296], [106, 276], [107.4, 252], [108.8, 233], [110, 227, 1], // inner thigh, crotch
];

const head = [
  [110, 8.5], [100.8, 10.2], [94.4, 16.2], [92, 25.5], [91.4, 30.5], [90.2, 33], [90.4, 39.5], [92.2, 43], [94, 48.4], [97.4, 55], [102.8, 60.8], [110, 63.2],
];

// MARK: Muscles, front view (image-left half)

const front = [
  // Neck and collar: body detail, never coloured
  { id: 'traps', muscle: 'traps', pts: [[97.6, 66], [97.6, 72.5], [92.5, 77.6], [84, 81.6], [73.5, 85.6], [78, 86], [88, 84], [96, 80.5], [99.2, 77.6]] },
  { id: 'frontdelt', muscle: 'frontdelts', pts: [[79.6, 87.8], [71, 87.8], [65.5, 91], [62.6, 98], [61.6, 108], [62.2, 118], [63.6, 125, 1], [67.4, 118], [71.4, 107], [74.6, 98]] },
  { id: 'sidedelt', muscle: 'sidedelts', pts: [[69.6, 86.4], [63, 89], [58.6, 94.5], [56.4, 103], [56.2, 114], [57.4, 124], [60.4, 130, 1], [61.2, 121], [60.4, 110], [61.4, 99], [64.6, 92]] },
  { id: 'chest', muscle: 'chest', pts: [[108.6, 88.6, 1], [97, 87.4], [86.4, 88.2], [79.8, 90.8], [76.2, 96.4], [74, 104.6], [72.8, 112.6], [72.8, 119.6, 1], [77.4, 125.4], [85, 131], [95, 134.4], [103.4, 133.6], [108.6, 130.8, 1]] },
  { id: 'lat', muscle: 'lats', pts: [[73.2, 127.4], [75.8, 131.6], [78, 140], [79, 150], [78.4, 159.4], [76.4, 162.4], [74.4, 151], [73.2, 139]] },
  { id: 'serratus1', muscle: 'obliques', pts: [[79.6, 134], [84.2, 135.8], [85, 139], [80.4, 140.8]] },
  { id: 'serratus2', muscle: 'obliques', pts: [[80.4, 143.4], [85.6, 142.4], [86.8, 146], [81.2, 149.6]] },
  { id: 'serratus3', muscle: 'obliques', pts: [[81.2, 152.6], [87.2, 149.6], [88.6, 153.4], [82, 158.4]] },
  { id: 'oblique', muscle: 'obliques', pts: [[90.2, 140.5], [94.8, 145], [95.6, 158], [95.6, 172], [96.2, 186], [98.2, 200], [101.4, 212], [104, 219, 1], [96, 214], [87, 207], [79.6, 199], [78.4, 190], [79.8, 178], [80.6, 166], [84.6, 160], [89.6, 156.6], [89.2, 148]] },
  { id: 'abs1', muscle: 'abs', pts: [[108.8, 135.6, 1], [101.5, 136], [97.6, 139], [97.2, 146], [98, 151.2], [108.8, 151.6, 1]] },
  { id: 'abs2', muscle: 'abs', pts: [[108.8, 154, 1], [98.2, 153.8], [97.4, 160], [97.6, 167.8], [108.8, 168.4, 1]] },
  { id: 'abs3', muscle: 'abs', pts: [[108.8, 171, 1], [97.8, 170.6], [98, 177], [98.6, 185], [108.8, 185.6, 1]] },
  { id: 'abs4', muscle: 'abs', pts: [[108.8, 188.2, 1], [98.9, 188], [99.6, 198], [101.6, 207.5], [105, 215], [108.8, 219, 1]] },
  // Arm
  { id: 'biceps', muscle: 'biceps', pts: [[65.6, 127.4], [68.8, 134], [68.4, 146], [65.6, 158], [62.4, 168.5], [59.8, 174.5, 1], [56.8, 167], [56.4, 155], [57.8, 142], [61, 131.5]] },
  { id: 'brachialis', muscle: null, pts: [[57.2, 133], [55.6, 146], [53.4, 159], [51.8, 169], [54.4, 171.5], [55.2, 159], [55.6, 146]] },
  { id: 'brachiorad', muscle: 'forearms', pts: [[50.8, 168.5], [54.8, 172], [57, 180], [55.4, 192], [51.6, 204], [46.8, 216], [44.2, 214], [44.4, 203], [45.8, 190], [48, 179]] },
  { id: 'flexors', muscle: 'forearms', pts: [[59.8, 180.5], [61.2, 186], [59.4, 194], [55.6, 204], [51.6, 214], [49.6, 219.5], [48.6, 214], [52.4, 205], [56.4, 193], [57.6, 185]] },
  { id: 'hand', muscle: null, pts: [[41.8, 224], [40, 233], [39.4, 243], [40.4, 253], [42.6, 260.5], [45.4, 263.5], [47.8, 259], [49.6, 250], [50.6, 240], [50.4, 230], [49.8, 224]] },
  // Leg
  { id: 'hipflexor', muscle: null, pts: [[78.6, 204], [86, 211], [92, 219], [88.6, 223], [80.6, 222], [76, 216]] },
  { id: 'vlat', muscle: 'quads', pts: [[75.6, 222], [79.4, 228], [81.6, 240], [81, 258], [81.4, 276], [83.4, 294], [86.6, 308], [86.4, 318, 1], [81.6, 313], [77.4, 300], [74, 283], [72.4, 262], [72.6, 242]] },
  { id: 'rectus', muscle: 'quads', pts: [[90.4, 225.5], [94.4, 231], [96.8, 244], [97.6, 262], [97, 280], [95.4, 296], [92.6, 309.5, 1], [88.6, 300], [85.4, 284], [83.8, 264], [84.2, 245], [86.4, 232]] },
  { id: 'vmed', muscle: 'quads', pts: [[99.6, 276], [102.8, 286], [104, 298], [103.4, 310], [100.6, 318.5], [95.6, 319.5], [94.4, 312], [96.8, 300], [98.4, 288]] },
  { id: 'adductor', muscle: 'adductors', pts: [[96.8, 226], [103.2, 228.6], [107.8, 233], [107.2, 248], [105.4, 262], [102.4, 274, 1], [100, 260], [99, 244]] },
  { id: 'patella', muscle: null, pts: [[89.4, 321.5], [93.6, 319.4], [98, 321.4], [99, 328], [96.4, 333.6], [91.6, 333.4], [88.8, 327.6]] },
  { id: 'calf-out', muscle: 'calves', pts: [[82.4, 334], [85, 342], [86.4, 356], [86.2, 370], [86.6, 384], [84.8, 386], [82, 374], [80.4, 360], [80.6, 346]] },
  { id: 'calf-in', muscle: 'calves', pts: [[101.6, 338], [104.6, 346], [105.8, 358], [105, 372], [102.6, 384], [100.4, 378], [99.4, 364], [99.6, 350]] },
  { id: 'tibialis', muscle: null, pts: [[88.4, 337], [92, 338.5], [94, 350], [95.6, 368], [97.6, 388], [98.6, 404], [96.2, 405], [92.6, 392], [89.4, 372], [87.6, 352]] },
  { id: 'foot', muscle: null, pts: [[89.4, 418], [87.2, 427], [88, 433.4], [93.4, 435.4], [99.4, 434.8], [101.2, 431], [100.4, 422], [99.6, 415]] },
];

// MARK: Muscles, back view (image-left half)

const back = [
  // Shoulders and upper back: traps, rear delt caps, shoulder blades
  { id: 'traps', muscle: 'traps', pts: [[108.8, 59.6, 1], [103.4, 61.4], [99.4, 66], [97.8, 72], [91.6, 77.2], [82, 82.2], [71.2, 86.6], [66.4, 89.2], [71, 92.8], [80.2, 96.2], [91, 99], [101, 102.4], [108.8, 104.6, 1]] },
  { id: 'midtrap', muscle: 'upperback', pts: [[108.8, 107.2, 1], [100.4, 105], [90.6, 101.8], [82.6, 100.2], [82.6, 104.2], [87.8, 110.8], [93.2, 122], [98.4, 136], [103.6, 151], [108.8, 166, 1]] },
  { id: 'scapula', muscle: 'upperback', pts: [[81.4, 106.2], [86.2, 112.4], [90.6, 122.4], [92.4, 130.2], [85.6, 132.2], [78.2, 131.8], [71.4, 131.6], [67.8, 127.4], [68.8, 120], [72.4, 112.4], [76.8, 107.6]] },
  { id: 'reardelt', muscle: 'reardelts', pts: [[67.6, 91.2], [73.6, 92.8], [78.2, 95.6], [79.6, 99.4], [77.4, 104.8], [73.6, 111.6], [69.8, 119], [66.2, 126.6], [63.4, 130.8, 1], [61.8, 121], [61.6, 110], [62.2, 100.6], [64.2, 94.4]] },
  { id: 'sidedelt', muscle: 'sidedelts', pts: [[64.6, 90.6], [60.4, 93.6], [57.4, 99.6], [56, 108], [56.2, 117], [57.8, 125], [60.4, 130.4, 1], [60.2, 121], [60, 111], [60.8, 101], [62.6, 95]] },
  // Lats: wide from the armpit, sweeping to the waist
  { id: 'lat', muscle: 'lats', pts: [[73.4, 130.4], [79.4, 133.6], [87, 134.6], [94.2, 135.2], [98.2, 139], [101.4, 149], [101.6, 160], [99.4, 170], [95.4, 179.6], [90, 187.6], [84.4, 190.6], [80.8, 187.2], [79.2, 177.6], [77.2, 166.4], [74.4, 153.6], [73.2, 141.6]] },
  // Lower back: two erector columns beside the spine
  { id: 'erector', muscle: 'lowerback', pts: [[108.6, 167.8, 1], [101.8, 167.6], [99.4, 171], [98.6, 179], [98.4, 191], [98.6, 204], [99.6, 215], [102.4, 223.4], [105.6, 228], [108.6, 229.4, 1]] },
  // Hips: glute medius under the iliac crest, then glute max
  { id: 'glutemed', muscle: 'glutes', pts: [[78.8, 194.4], [85.6, 193.6], [92.6, 195.2], [98.2, 198.8], [98.8, 206.4], [95, 212.4], [87, 216.6], [79.6, 219.6], [75, 221], [74.2, 211.4], [76.4, 201]] },
  { id: 'glute', muscle: 'glutes', pts: [[74.8, 226.6], [81.2, 220.6], [89.6, 217.8], [97.6, 219.2], [103, 223.8], [106.8, 231.6], [108.8, 241, 1], [108.8, 256, 1], [106, 263.6], [99, 267.8], [89, 268], [80.6, 264], [75, 255.6], [72.8, 244], [73, 234]] },
  // Arm
  { id: 'triceps-lat', muscle: 'triceps', pts: [[58.2, 131.4], [61.4, 137], [62.2, 148], [60.6, 160], [57, 169.6], [52.6, 172.4], [50.2, 166], [51.4, 155], [53.8, 143], [55.8, 134.4]] },
  { id: 'triceps-long', muscle: 'triceps', pts: [[64.4, 130.4], [69.4, 133.6], [69.4, 143.6], [67.4, 155.4], [64, 165.6], [60.6, 172.2], [59.6, 166], [62.6, 156], [63.8, 144], [63, 135.6]] },
  { id: 'triceps-tendon', muscle: null, pts: [[52.6, 174.2], [57.6, 174], [61, 176], [61.4, 179.6], [55.6, 180.8], [50, 179.4], [50, 176.4]] },
  { id: 'extensor-out', muscle: 'forearms', pts: [[48.4, 182.4], [52.4, 183.6], [52.6, 192.4], [50.2, 203], [46.4, 213.6], [42.6, 217.6], [42.2, 211.6], [43.6, 201], [45.6, 190.6]] },
  { id: 'extensor-in', muscle: 'forearms', pts: [[55.2, 182.6], [60.4, 183.8], [59.6, 190.4], [56.2, 199.4], [52.4, 209.2], [49.4, 217.6], [47.6, 214.6], [50.2, 204.6], [53, 195], [54.4, 187.6]] },
  { id: 'hand', muscle: null, pts: [[41.8, 224], [40, 233], [39.4, 243], [40.4, 253], [42.6, 260.5], [45.4, 263.5], [47.8, 259], [49.6, 250], [50.6, 240], [50.4, 230], [49.8, 224]] },
  // Leg
  { id: 'itband', muscle: null, pts: [[72.2, 258], [74.4, 263], [76.2, 282], [79.4, 302], [81.6, 316.6], [79.8, 316.4], [75.8, 300.6], [72.8, 281], [71.6, 266]] },
  { id: 'hamstring-out', muscle: 'hamstrings', pts: [[77.2, 270], [84.6, 272], [89.6, 276.6], [91, 292], [89.8, 308], [87.2, 322, 1], [82.8, 313.6], [79, 299], [76.6, 284]] },
  { id: 'hamstring-in', muscle: 'hamstrings', pts: [[92.8, 272.4], [99.8, 271.4], [103.6, 277], [103.6, 294], [102.2, 310], [99.8, 324, 1], [95.6, 316.4], [92.8, 302], [92.2, 287]] },
  { id: 'adductor', muscle: 'adductors', pts: [[105, 268.2], [107.4, 263.6], [106.8, 278], [105.6, 291], [104.8, 281]] },
  { id: 'popliteal', muscle: null, pts: [[87.6, 326], [92.4, 324.4], [97.4, 327], [97.6, 331.4], [92.6, 333.4], [87.8, 331.6]] },
  { id: 'gastro-out', muscle: 'calves', pts: [[83.2, 334], [88.8, 335.4], [91.6, 344.4], [91.8, 360], [89.8, 374], [85.8, 380.4, 1], [81.8, 370], [80.4, 357], [81.2, 344]] },
  { id: 'gastro-in', muscle: 'calves', pts: [[94, 334.4], [100.8, 335.8], [104.6, 344.4], [105.8, 358], [104.6, 372], [100.8, 382], [95.6, 385, 1], [93.6, 372], [93, 356], [93, 343]] },
  { id: 'soleus', muscle: 'calves', pts: [[83.8, 383.4], [89.4, 380.6], [92.8, 388.4], [93.8, 400], [92, 408], [88.4, 404], [85.6, 394]] },
  { id: 'soleus-in', muscle: 'calves', pts: [[102.6, 386.2], [104.2, 392.4], [102.2, 402], [99, 407], [97.4, 398], [99.2, 390]] },
  { id: 'heel', muscle: null, pts: [[89.8, 417], [88, 426], [88.6, 432.6], [93.6, 435.4], [99, 434.6], [100.6, 429], [100.2, 420], [99.4, 414]] },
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

/** The left half and its mirror as one closed outline, for the body. */
function symmetric(half) {
  const right = half.slice(0, -1).map(mirrorPt).reverse();
  // half runs from the top centre-left down to the crotch (on the axis);
  // the mirror comes back up the other side.
  return [...half, ...right];
}

const f = (v) => (Math.round(v * 100) / 100).toString();

function d(segs) {
  let s = `M${f(segs[0][0][0])} ${f(segs[0][0][1])}`;
  for (const [, c1, c2, p] of segs) s += `C${f(c1[0])} ${f(c1[1])} ${f(c2[0])} ${f(c2[1])} ${f(p[0])} ${f(p[1])}`;
  return s + 'Z';
}

function bbox(pts) {
  const xs = pts.map((p) => p[0]), ys = pts.map((p) => p[1]);
  return { x0: Math.min(...xs), x1: Math.max(...xs), y0: Math.min(...ys), y1: Math.max(...ys) };
}

/**
 * The two flat overlays that shade a muscle: the shadow is the part minus
 * itself shifted by -shadow (a band on the side the vector points to), the
 * light the same with the light vector. Shadow falls down and away from the
 * body's midline; light catches the top edge toward it.
 */
function shading(pts, view, id) {
  const b = bbox(pts);
  const w = b.x1 - b.x0, h = b.y1 - b.y0;
  const cx = (b.x0 + b.x1) / 2;
  const out = Math.sign(cx - CX) || 1; // +1 right of the axis
  const t = Math.max(1.6, Math.min(7.5, 0.3 * Math.min(w, h) + 0.06 * Math.max(w, h)));
  // Limbs are long and thin: shade across them. Torso parts: shade below.
  const limb = h > 2.2 * w;
  const sx = limb ? 0.95 * out : 0.3 * out; // outward, away from the midline
  const sy = limb ? 0.35 : 1;
  const len = Math.hypot(sx, sy);
  const shadow = [(sx / len) * t, (sy / len) * t];
  const light = [0, -Math.max(1.0, 0.12 * h)];
  return { shadow, light };
}

export function build() {
  const parts = { front: [], back: [] };
  for (const [view, list] of [['front', front], ['back', back]]) {
    for (const p of list) {
      for (const side of ['l', 'r']) {
        const pts = side === 'l' ? p.pts : p.pts.map(mirrorPt).reverse();
        const { shadow, light } = shading(pts, view, p.id);
        parts[view].push({ id: `${view}-${p.id}-${side}`, muscle: p.muscle, d: d(spline(pts)), shadow, light });
      }
    }
  }
  const body = d(spline(symmetric(outline)));
  const headD = d(spline(symmetric(head)));
  return { parts, body, head: headD };
}

export function svg() {
  const { parts, body, head: headD } = build();
  const r = (v) => f(v);
  let s = `<?xml version="1.0" encoding="UTF-8"?>\n`;
  s += `<!-- Bruut muscle map. Generated by anatomy.mjs; svg2swift.mjs turns it into MuscleArt.swift.\n`;
  s += `     Two figures in one ${BOX.w} x ${BOX.h} box each (the back one is translated right).\n`;
  s += `     class="body": the neutral figure. data-muscle: the Muscle case a part belongs to\n`;
  s += `     (none for body detail). data-shadow / data-light: the shading offsets, in box units. -->\n`;
  s += `<svg xmlns="http://www.w3.org/2000/svg" viewBox="${BOX.x} ${BOX.y} ${BOX.w * 2 + 20} ${BOX.h}" data-figure-width="${BOX.w}" width="${(BOX.w * 2 + 20) * 2}" height="${BOX.h * 2}" style="background:#000">\n`;
  for (const view of ['front', 'back']) {
    const tx = view === 'back' ? ` transform="translate(${BOX.w + 20} 0)"` : '';
    s += `  <g id="${view}"${tx}>\n`;
    s += `    <path id="${view}-body" class="body" fill="#1b1b1b" d="${body}"/>\n`;
    s += `    <path id="${view}-head" class="body" fill="#1b1b1b" d="${headD}"/>\n`;
    for (const p of parts[view]) {
      const m = p.muscle ? ` data-muscle="${p.muscle}"` : '';
      const fill = p.muscle ? '#2f2f2f' : '#242424';
      s += `    <path id="${p.id}"${m} data-shadow="${r(p.shadow[0])} ${r(p.shadow[1])}" data-light="${r(p.light[0])} ${r(p.light[1])}" fill="${fill}" stroke="#1b1b1b" stroke-width="1.1" d="${p.d}"/>\n`;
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
