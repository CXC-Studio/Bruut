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

// The outline runs from the top of the neck, round the arm and hand, down
// the torso and leg, round the foot and back up the inner leg to the
// crotch. Hands and feet differ between the views (front: the thumb side
// and the top of the foot; back: the back of the hand and the heel); the
// rest is shared, so both views are the same body.
const upper = [
  [95.2, 51], [94.4, 58.6], // neck: thick, flowing into the traps
  [90, 64.4], [83, 69.8], [73.8, 74.8], [65, 79.6], // trap slope
  [57.6, 83.2], [51.6, 88.8], [48, 97], [47, 107], [47.8, 116.6], [47.2, 123.4], // deltoid: a big round cap
  [42.6, 129.6], [37.6, 137.8], [32.8, 146.4], [29.0, 154], // upper arm, outside
  [26.2, 160.6], // elbow
  [22.8, 167.4], [19.6, 175], [17.2, 182], // forearm, tapering to the wrist
];
// Hands: a relaxed hand hanging in line with the forearm. Front: seen from
// the thumb side, three-quarter, the thumb a separate digit leaving the
// thenar bulge; back: the back of the hand, the little-finger side out.
// Fingers loosely together, tips in a stepped arc (middle longest).
const handFront = [
  [16.7, 186], // wrist, outside
  [13.2, 190], [10, 195.2], [7.4, 200.6], [5.5, 206.3], [4.2, 211.6], [3.4, 215.8], // heel of the hand to the little finger
  [3.8, 217.9], [5.4, 218.8], [6.8, 218], [6.4, 220.5], [7.2, 222.3], [9, 222.8], [10.1, 222.2], [9.7, 224.6], [10.8, 226.3], [12.5, 226.4], [13.6, 225.3], [14.6, 225.5], [16.1, 224.8], // fingertips: little, ring, middle (longest), index
  [17.9, 222.1], [19.9, 217.1], [21.8, 211.8], // index, inside edge
  [22.4, 209.3], // the gap to the thumb
  [24.4, 212.4], [26.7, 215.1], [29.2, 216.1], [30.9, 214.9], [31.4, 212.2], // thumb, a separate digit
  [30.5, 208.4], [29.8, 203.8], [29.4, 198.9], [28.9, 194.2], [28.6, 190.8], // thenar bulge back to the wrist
];
const handBack = [
  [16.5, 186], // wrist, outside
  [13, 189.9], [9.6, 195], [7, 200.4], [5.1, 206.2], [3.8, 211.5], [3.1, 215.9], // little-finger side
  [3.6, 218], [5.1, 218.9], [6.5, 218.2], [6.2, 220.6], [7, 222.4], [8.7, 222.9], [9.8, 222.3], [9.5, 224.7], [10.5, 226.5], [12.2, 226.5], [13.3, 225.4], [14.3, 225.6], [15.9, 224.9], // fingertips: little, ring, middle (longest), index
  [17.9, 222.1], [20.1, 217.2], [22.2, 212], // index, inside edge
  [24, 210.1], [26.5, 208.1], [27.7, 205.2], [28, 201.4], // the thumb, mostly behind the hand
  [28.2, 197.1], [28.3, 193.5], [28.6, 190.8], // back to the wrist
];
const middle = [
  [30.8, 189.6], [36.0, 183.4], [41.2, 175.4], [46.0, 167], // forearm, inside
  [50.4, 158.8], // elbow, inside
  [55.6, 150.4], [59.6, 140.6], [63.0, 131], [64.8, 122.8], // upper arm, inside
  [67, 118.2, 1], // armpit
  [67.4, 124.6], [67.2, 131.6], [68.4, 140.6], [71.4, 150.6], [75.4, 159.6], [79, 167.4], [80.6, 175.4], [80.4, 182], // lats flaring out, then the narrow waist
  [78.4, 189], [74.6, 198.6], [71.4, 208], [70, 218], // hip
  [68.8, 230], [68.2, 244], [68.8, 258], [70.4, 274], [72.8, 290], // thigh
  [75, 300], [75.6, 309], // knee
  [73, 318], [70, 328], [69.4, 338], [70.6, 348], [73.6, 358], [77, 368], [79.4, 380], [81, 390], // calf: the outer bulge, then a bare lower leg
];
// Feet, turned out about 25 degrees. Front: the outer ankle bone lower than
// the inner one, the instep falling to the toes, five toes stepping back
// from the big toe, the arch lifting off the ground. Back: the heel under
// the Achilles, both ankle bones, the outer edge of the foot beyond it.
const footFront = [
  [81.4, 396.6], [81.8, 402.4], [80.8, 407.4], // outer ankle bone
  [77.6, 412.4], [72.8, 417.4], [67.8, 421.8], [63.4, 425.4], // instep, falling outward to the toes
  [60.6, 428.4], [60.2, 431.4], [62.2, 432.8], // little toe
  [64.4, 432.2], [66.8, 434], [69, 433.6], // fourth and third
  [70.8, 433.8], [73.2, 435.2], [75.4, 434.8], // second
  [77.2, 435], [80.2, 436], [83.6, 435.2], // big toe, the largest and furthest forward
  [85.6, 433.8], [88.6, 432.2], [91.2, 432.4], // the arch, off the ground
  [93.8, 434.4], [96.2, 433.6], [97.2, 430], [97.4, 424], [96.8, 417.2], // heel and inner edge
  [97.4, 409.6], [97.8, 404.6], [96.6, 399.8], // inner ankle bone, higher
];
const footBack = [
  [81.4, 396.6], [81.8, 402.6], [80.8, 407.6], // outer ankle bone
  [77.6, 412.2], [73, 416.8], [68, 421], [63.4, 424.8], [60.4, 428], [59.8, 431], [61.6, 432.8], // outer edge of the turned-out foot
  [67, 433.6], [74, 434], [79.6, 433.8], // outer sole
  [81.6, 432.6], // where the heel starts
  [83.6, 434.6], [88.2, 435.6], [93.2, 435.2], [96.2, 433], [97.4, 428.4], [97.4, 421], // the heel, a rounded block
  [96.8, 414.4], [97.6, 408.2], [98, 403.8], [96.8, 399.6], // inner ankle bone, higher
];
const lower = [
  [95.8, 390], [97, 380], [98.8, 368], [100.4, 356], [101.4, 346], [102, 336], [100.6, 326], [97.4, 318], // calf, inside: the medial bulge, lower and fuller
  [98, 308], [99, 298], // knee, inside
  [100.6, 284], [102.6, 268], [104.6, 252], [106.6, 238], [108.4, 229], // thigh, inside
  [110, 225.4, 1], // crotch
];
const outlineFront = [...upper, ...handFront, ...middle, ...footFront, ...lower];
const outlineBack = [...upper, ...handBack, ...middle, ...footBack, ...lower];
const outline = outlineFront;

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
  { id: 'lat', muscle: 'lats', pts: [[68.34,121.19],[73,122.8],[78,127.6],[80,136],[80,146],[79.4,155.12],[77.58,163.01,1],[73.84,154.52],[70.16,144.24],[68.14,131.39]] },
  { id: 'serratus1', muscle: 'obliques', pts: [[80.6, 123], [86, 124], [90.6, 127.6], [89.8, 131.6], [84.4, 131.2], [81, 129]] },
  { id: 'serratus2', muscle: 'obliques', pts: [[81.6, 132.6], [86.2, 133.2], [91.2, 136.6], [91.8, 141.4], [86.6, 141.8], [82.4, 139.4]] },
  { id: 'oblique', muscle: 'obliques', pts: [[83, 142.6], [88, 144], [92, 146.8], [93.4, 156], [94.4, 168], [96, 182], [98.8, 196], [102.4, 208], [105.6, 215, 1], [96.4, 211], [86.4, 204], [79.06, 196.87], [80.43, 186.65], [81.52, 174.78], [81.2, 166], [81.6, 156], [82.4, 148]] },
  { id: 'hipflexor', muscle: null, pts: [[78.4, 201.4], [84.4, 206.4], [91.4, 211.6], [97.4, 215], [101.6, 218.4], [97, 219.4], [92.6, 219.2], [87.6, 217.4], [82.6, 214.4], [77.6, 210.2], [75, 205.6], [76.2, 200.2]] },
  { id: 'abs1', muscle: 'abs', pts: [[110, 120.6, 1], [100, 121.2], [92.4, 123.8], [90.8, 130], [92.8, 136.6], [100, 138.6], [110, 138.8, 1]] },
  { id: 'abs2', muscle: 'abs', pts: [[110, 138.8, 1], [100.4, 138.8], [94.2, 140.6], [93.4, 147.6], [94.8, 154.2], [101, 155.4], [110, 155.6, 1]] },
  { id: 'abs3', muscle: 'abs', pts: [[110, 155.6, 1], [101.4, 155.6], [95.2, 157.4], [94.8, 164.2], [96.2, 170.8], [102, 172], [110, 172.2, 1]] },
  { id: 'abs4', muscle: 'abs', pts: [[110, 172.2, 1], [102.2, 172.2], [96.8, 174.4], [97, 185], [99, 196.4], [102.4, 207.4], [106.2, 215.4], [110, 218.6, 1]] },
  { id: 'triceps-side', muscle: 'triceps', pts: [[50.4, 122.9], [50.2, 128.4], [46, 137], [40.8, 145.6], [36, 152], [31.8, 155.4, 1], [30.6, 152], [34.4, 144.9], [39.2, 136], [44.2, 128.6]] },
  { id: 'biceps', muscle: 'biceps', pts: [[53.8, 126.8], [61.9, 128.9], [60.5, 136], [57.4, 144.6], [52.6, 151.8], [47.2, 155.8, 1], [41, 154.4], [42.6, 147.4], [47.4, 138.4], [51.4, 130.6]] },
  { id: 'brachiorad', muscle: 'forearms', pts: [[29.6, 160.6], [37, 161.2], [38, 165.4], [34.6, 171.6], [29.8, 178.2], [24.6, 183.2], [20.6, 184.8, 1], [18.4, 181.6], [20.4, 175.8], [23.6, 169], [26.4, 164]] },
  { id: 'flexors', muscle: 'forearms', pts: [[41.46,161.92],[47.72,161.85],[44.55,167.64],[40.5,174.94],[35.8,181.4],[30.8,186.2],[27,188.6,1],[24.8,186],[27.8,181],[32.4,174.2],[36.8,168],[39.4,164.4]] },
  { id: 'vlat', muscle: 'quads', pts: [[72.17,211.62],[79.6,216.4],[84.2,228],[86.2,244],[86.6,260],[86.8,276],[87.4,290],[86.8,300.6,1],[80.6,296],[74.6,285],[70.73,269.99],[68.93,251.99],[69.37,230.01]] },
  { id: 'rectus', muscle: 'quads', pts: [[87.8, 219.6], [93.6, 223.6], [96.6, 236], [97.4, 252], [95.8, 264], [92.2, 276.4], [88.8, 289.2, 1], [87.4, 282], [86.8, 268], [86.6, 252], [86.4, 236]] },
  { id: 'vmed', muscle: 'quads', pts: [[96.6, 260], [99.6, 266], [100.4, 276], [99.9, 286], [98.2, 294.6], [95.2, 300.6, 1], [91.4, 298.8], [90.6, 291.4], [92, 281.6], [94.2, 269.6]] },
  { id: 'adductor', muscle: 'adductors', pts: [[97.6, 221.4], [104.19, 226.25], [106.84, 230.44], [104.81, 244.78], [102.6, 256], [101.2, 263.2, 1], [98.2, 251], [97, 236]] },
  { id: 'patella', muscle: null, pts: [[86.6, 303.4], [90.6, 301.8], [94.4, 303.4], [95.4, 308.2], [93.2, 312.4], [88.8, 312.6], [86, 308.6]] },
  { id: 'calf-out', muscle: 'calves', pts: [[75.48,312.79],[79.11,318.17],[80.6,328],[80.6,342],[79.6,354],[77.8,365,1],[74.5,358.96],[71.51,348.97],[70.2,338],[72.46,325.37]] },
  { id: 'shin', muscle: null, pts: [[83, 314.6], [87.6, 315.6], [89, 328], [88.8, 342], [88.4, 358], [87.4, 370], [85.4, 372.4], [83.2, 360], [81.8, 344], [81.4, 328]] },
  { id: 'calf-in', muscle: 'calves', pts: [[94.41,316],[96.76,318.52],[99.41,326.17],[101,336],[100.6,346],[99.2,356],[96.6,365],[94.8,371,1],[92.6,360],[92.2,346],[92.4,332],[93,322]] },
];

// MARK: Back (image-left half)

const back = [
  // Upper back: one trapezius kite from the skull to the shoulder tips and
  // down to a point at mid-spine, divided once (upper = Traps, the lower
  // point = Mid back). Big delt caps as on the front.
  { id: 'traps', muscle: 'traps', pts: [[108.8,60.2,1],[103,59.8],[96.6,60.6],[92,64],[86,68.4],[79.46,72.71],[73.66,76.11],[78.4,82.4],[78.8,88.2],[80.4,93.2],[85.2,97.4],[97.6,99],[108.8,100.6,1]] },
  { id: 'midtrap', muscle: 'upperback', pts: [[108.8, 100.6, 1], [97.6, 99], [85.2, 97.4], [90.4, 106], [95.6, 116], [100.8, 127], [104.8, 136.4], [108.8, 144.6, 1]] },
  // Lats: one broad wing each side, the dominant shape, from the armpit
  // and shoulder blade to the narrow waist, meeting the lower back.
  { id: 'lat', muscle: 'lats', pts: [[68.1, 120.6], [70.6, 110.4], [74.6, 101.4], [79.4, 95.2], [86, 101.6], [90.6, 108.6], [95.4, 117.6], [100.4, 128.4], [103.4, 137], [103.6, 146], [101.8, 156], [99.2, 166], [96.4, 175.6], [93.6, 183.4], [89.6, 189.6], [84, 191], [80.82, 186.07], [81.32, 178], [79.7, 167.84], [76.13, 159.85], [72.08, 150.9], [69.09, 141.33], [68.1, 130.99]] },
  { id: 'sidedelt', muscle: 'sidedelts', pts: [[64.14,81.11],[57.31,84.02],[51.83,89.29],[48.63,96.92],[47.63,106.01],[48.6,115.4],[51.6,122.4],[55,126.4,1],[54.4,117],[54.4,106],[56,95.6],[59.6,87.4]] },
  { id: 'reardelt', muscle: 'reardelts', pts: [[65, 80.4], [72.8, 80.6], [79.6, 83], [77.2, 89.6], [73.4, 98.4], [69.4, 107.8], [64.6, 117.4], [57, 126.6, 1], [56, 118], [56, 107], [57.4, 96.4], [61, 87.2]] },
  // Lower back: one column each side of the spine
  { id: 'erector', muscle: 'lowerback', pts: [[108.8, 144.4, 1], [106.4, 141.8], [104.6, 145.4], [103.8, 152.4], [101.4, 160], [99.4, 168], [97.2, 176], [94.6, 184], [93.4, 192], [94.6, 199.6], [98.4, 206.6], [102.8, 211.6], [108.8, 216.4, 1]] },
  // Glutes: one rounded plate each side, its top following the pelvis
  { id: 'glute', muscle: 'glutes', pts: [[72.57,207.59],[73.79,202.15],[77.17,196.27],[82.4,192.4],[88.4,195.2],[93.2,200.2],[97.4,205.8],[101.6,211.4],[105.6,217.6],[106.83,224.46],[106.44,235.08],[104.63,243.35],[100.66,249.33],[93.2,251.6],[84.4,250.8],[74.6,246.6],[70.06,239.61],[69.95,229.08],[70.61,216.73]] },
  // Arms: the front's segmentation, triceps and forearm extensors
  { id: 'triceps-lat', muscle: 'triceps', pts: [[50.4, 122.9], [50.2, 128.4], [46, 137], [40.8, 145.6], [36, 152], [31.8, 155.4, 1], [30.6, 152], [34.4, 144.9], [39.2, 136], [44.2, 128.6]] },
  { id: 'triceps-long', muscle: 'triceps', pts: [[53.8, 126.8], [61.9, 128.9], [60.5, 136], [57.4, 144.6], [52.6, 151.8], [47.2, 155.8, 1], [41, 154.4], [42.6, 147.4], [47.4, 138.4], [51.4, 130.6]] },
  { id: 'extensor-out', muscle: 'forearms', pts: [[29.6, 160.6], [37, 161.2], [38, 165.4], [34.6, 171.6], [29.8, 178.2], [24.6, 183.2], [20.6, 184.8, 1], [18.4, 181.6], [20.4, 175.8], [23.6, 169], [26.4, 164]] },
  { id: 'extensor-in', muscle: 'forearms', pts: [[41.46,161.92],[47.72,161.85],[44.55,167.64],[40.5,174.94],[35.8,181.4],[30.8,186.2],[27,188.6,1],[24.8,186],[27.8,181],[32.4,174.2],[36.8,168],[39.4,164.4]] },
  // Legs: two hamstring plates, two calf heads; bare knee hollow, Achilles and heel
  { id: 'hamstring-out', muscle: 'hamstrings', pts: [[72.4, 247.4], [79.6, 252.4], [86.6, 257.6], [88.8, 270], [88.8, 284], [88, 294], [86.6, 300.6, 1], [80.6, 296], [75.2, 286], [71.4, 272], [69.6, 258], [70.4, 250.4]] },
  { id: 'hamstring-in', muscle: 'hamstrings', pts: [[90.6,254.6],[97.4,254.4],[102,255.95],[101.85,265.83],[100.63,279.83],[98.14,292.48],[95.2,300.4,1],[91.4,292],[90.2,278],[90.2,265]] },
  { id: 'gastro-out', muscle: 'calves', pts: [[77.09,312.39],[82.4,313.6],[86.8,320],[88,330],[87.6,344],[85,360,1],[78,352],[72.2,342],[71.41,330.1],[73.38,318.3]] },
  { id: 'gastro-in', muscle: 'calves', pts: [[90,312.6],[93.87,312.71],[98.06,321.9],[100.12,332.17],[100.62,345.98],[97.6,361],[92.6,370.8,1],[89.8,354],[89,336],[89.2,318]] },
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
  return { parts, body: { front: d(spline(symmetric(outlineFront))), back: d(spline(symmetric(outlineBack))) }, head: d(spline(symmetric(head))) };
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
    s += `    <path id="${view}-body" class="body" fill="#2c2f37" d="${body[view]}"/>\n`;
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

export { outline, outlineFront, outlineBack, head, front, back, CX };

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const out = process.argv[2] || join(dirname(fileURLToPath(import.meta.url)), 'muscle-map.svg');
  writeFileSync(out, svg());
  console.log('wrote', out);
}
