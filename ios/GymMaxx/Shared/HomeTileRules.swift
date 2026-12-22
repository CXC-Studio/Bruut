import Foundation
import SwiftUI

// The Steps and Water tile styles (design/bruut-ahead/DESIGN.md, "Widgets":
// Small Steps round 3 and 4, Water styles), as pure rules: the style names,
// the track's lanes and the point on them, walker A's figure, the words,
// the hour bars, the horizon and the glasses. The in-app Home tile draws
// them now; the small widgets (phase 6) offer the same styles in Edit
// Widget, so the names and rules live here, compiled into the app and the
// widget extension. Every isolation is written out.

// MARK: - Styles

/// The Steps tile's style: Track (the default), Hourly or Stride. The same
/// names as the small Steps widget's Style option.
nonisolated enum StepsTileStyle: String, CaseIterable, Codable, Sendable, Identifiable {
    case track, hourly, stride

    static let standard: StepsTileStyle = .track
    var id: String { rawValue }

    var title: String {
        switch self {
        case .track: "Track"
        case .hourly: "Hourly"
        case .stride: "Stride"
        }
    }
}

/// The Water tile's style: Bottle (the default), Loop or Glasses. The same
/// names as the small Water widget's Style option.
nonisolated enum WaterTileStyle: String, CaseIterable, Codable, Sendable, Identifiable {
    case bottle, loop, glasses

    static let standard: WaterTileStyle = .bottle
    var id: String { rawValue }

    var title: String {
        switch self {
        case .bottle: "Bottle"
        case .loop: "Loop"
        case .glasses: "Glasses"
        }
    }
}

/// Where the chosen styles are kept: the App Group, so the widgets can
/// start from the same choice.
nonisolated enum TileStyleKeys {
    static let steps = "stepsTileStyle"
    static let water = "waterTileStyle"
    /// The walker on Track and Stride; off shows the runner dot.
    static let walker = "stepsTileWalker"
}

// MARK: - The track

/// A rounded-rect lane round a tile, concentric with its corners, measured
/// clockwise from top centre (steps-widget.html, `loop`). `point(at:)` gives
/// the place and heading at a share of the lap; `path(to:)` the lane walked.
nonisolated struct TrackLoop: Sendable {
    private nonisolated enum Segment: Sendable {
        case line(CGPoint, CGPoint)
        /// A quarter turn round `center`, starting at `start` radians
        /// (y down: 0 is right, pi/2 is down), clockwise on screen.
        case arc(center: CGPoint, start: CGFloat)
    }

    let radius: CGFloat
    let length: CGFloat
    private let segments: [Segment]

    /// The lane's centreline: `inset` in from each side of `size`, corner `radius`.
    init(size: CGSize, inset: CGFloat, radius: CGFloat) {
        let x = inset, y = inset
        let w = max(0, size.width - 2 * inset), h = max(0, size.height - 2 * inset)
        let r = min(max(0, radius), w / 2, h / 2)
        let cx = x + w / 2
        self.radius = r
        segments = [
            .line(CGPoint(x: cx, y: y), CGPoint(x: x + w - r, y: y)),
            .arc(center: CGPoint(x: x + w - r, y: y + r), start: -.pi / 2),
            .line(CGPoint(x: x + w, y: y + r), CGPoint(x: x + w, y: y + h - r)),
            .arc(center: CGPoint(x: x + w - r, y: y + h - r), start: 0),
            .line(CGPoint(x: x + w - r, y: y + h), CGPoint(x: x + r, y: y + h)),
            .arc(center: CGPoint(x: x + r, y: y + h - r), start: .pi / 2),
            .line(CGPoint(x: x, y: y + h - r), CGPoint(x: x, y: y + r)),
            .arc(center: CGPoint(x: x + r, y: y + r), start: .pi),
            .line(CGPoint(x: x + r, y: y), CGPoint(x: cx, y: y)),
        ]
        length = segments.reduce(0) { $0 + Self.length(of: $1, radius: r) }
    }

    /// The lane's centreline with the system's continuous ("squircle")
    /// corners: `inset` in from each side of `size`, the corner `radius`
    /// (the container's corner less the inset, so it runs concentric with
    /// the widget's own shape: W2, steps-widget.html `cont`). The corners
    /// are UIBezierPath's continuous-corner curves, walked as short chords,
    /// so `point(at:)` and `path(to:)` work as on the round-cornered lane.
    init(size: CGSize, inset: CGFloat, continuousRadius radius: CGFloat) {
        let x = inset, y = inset
        let w = max(0, size.width - 2 * inset), h = max(0, size.height - 2 * inset)
        // A continuous corner reaches 1.53 r along each edge.
        let r = min(max(0, radius), w / 2 / Self.reach, h / 2 / Self.reach)
        self.radius = r
        let right = x + w, bottom = y + h
        // Each corner as (corner point, the way in, the way out).
        let corners: [(CGPoint, CGPoint, CGPoint)] = [
            (CGPoint(x: right, y: y), CGPoint(x: 1, y: 0), CGPoint(x: 0, y: 1)),
            (CGPoint(x: right, y: bottom), CGPoint(x: 0, y: 1), CGPoint(x: -1, y: 0)),
            (CGPoint(x: x, y: bottom), CGPoint(x: -1, y: 0), CGPoint(x: 0, y: -1)),
            (CGPoint(x: x, y: y), CGPoint(x: 0, y: -1), CGPoint(x: 1, y: 0)),
        ]
        var points = [CGPoint(x: x + w / 2, y: y)]
        for (c, din, dout) in corners {
            // (p, q): p back along the way in, q on along the way out, in r.
            func at(_ p: CGFloat, _ q: CGFloat) -> CGPoint {
                CGPoint(x: c.x - p * r * din.x + q * r * dout.x, y: c.y - p * r * din.y + q * r * dout.y)
            }
            var from = at(Self.reach, 0)
            points.append(from)
            for curve in Self.cornerCurves {
                let c1 = at(curve[0].x, curve[0].y), c2 = at(curve[1].x, curve[1].y), to = at(curve[2].x, curve[2].y)
                for i in 1...Self.chords {
                    let t = CGFloat(i) / CGFloat(Self.chords), u = 1 - t
                    let a = u * u * u, b = 3 * u * u * t, cc = 3 * u * t * t, d = t * t * t
                    points.append(CGPoint(x: a * from.x + b * c1.x + cc * c2.x + d * to.x,
                                          y: a * from.y + b * c1.y + cc * c2.y + d * to.y))
                }
                from = to
            }
        }
        points.append(CGPoint(x: x + w / 2, y: y))
        var segs: [Segment] = []
        for i in 1..<points.count where points[i] != points[i - 1] {
            segs.append(.line(points[i - 1], points[i]))
        }
        segments = segs
        length = segs.reduce(0) { $0 + Self.length(of: $1, radius: r) }
    }

    /// How far a continuous corner reaches along each edge, in radii.
    private static let reach: CGFloat = 1.52866483
    /// One continuous corner's three cubics (UIBezierPath's constants), as
    /// (control 1, control 2, end) in (back along the way in, on along the
    /// way out) radii, from (reach, 0).
    private static let cornerCurves: [[CGPoint]] = [
        [CGPoint(x: 1.08849323, y: 0), CGPoint(x: 0.86840689, y: 0), CGPoint(x: 0.63149399, y: 0.07491100)],
        [CGPoint(x: 0.37282392, y: 0.16905380), CGPoint(x: 0.16905380, y: 0.37282392), CGPoint(x: 0.07491100, y: 0.63149399)],
        [CGPoint(x: 0, y: 0.86840689), CGPoint(x: 0, y: 1.08849323), CGPoint(x: 0, y: Self.reach)],
    ]
    /// Chords per cubic: under 0.01 pt off the curve at a widget's corner.
    private static let chords = 10

    /// The straight from the start (top centre) to the first corner.
    var lead: CGFloat {
        guard case let .line(a, b) = segments[0] else { return 0 }
        return hypot(b.x - a.x, b.y - a.y)
    }

    private static func length(of s: Segment, radius r: CGFloat) -> CGFloat {
        switch s {
        case let .line(a, b): hypot(b.x - a.x, b.y - a.y)
        case .arc: .pi * r / 2
        }
    }

    /// The point at `share` of the lap (0 and 1 are top centre) and the
    /// heading there: 0 moving right, y down.
    func point(at share: Double) -> (point: CGPoint, angle: CGFloat) {
        var left = CGFloat(min(1, max(0, share.isFinite ? share : 0))) * length
        for s in segments {
            let len = Self.length(of: s, radius: radius)
            if left <= len + 0.000_1 {
                let f = len > 0 ? left / len : 0
                switch s {
                case let .line(a, b):
                    return (CGPoint(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f), atan2(b.y - a.y, b.x - a.x))
                case let .arc(center, start):
                    let a = start + f * .pi / 2
                    return (CGPoint(x: center.x + radius * cos(a), y: center.y + radius * sin(a)), a + .pi / 2)
                }
            }
            left -= len
        }
        if case let .line(a, _) = segments[0] { return (a, 0) }
        return (.zero, 0)
    }

    /// The lane from top centre to `share` of the lap; the whole lap, closed, at 1.
    func path(to share: Double = 1) -> Path {
        var p = Path()
        let end = CGFloat(min(1, max(0, share.isFinite ? share : 0))) * length
        guard end > 0, case let .line(first, _) = segments[0] else { return p }
        p.move(to: first)
        var walked: CGFloat = 0
        for s in segments {
            let len = Self.length(of: s, radius: radius)
            guard len > 0 else { continue }
            let take = min(len, end - walked)
            guard take > 0 else { break }
            let f = len > 0 ? take / len : 0
            switch s {
            case let .line(a, b):
                p.addLine(to: CGPoint(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f))
            case let .arc(center, start):
                if radius > 0 {
                    p.addRelativeArc(center: center, radius: radius, startAngle: .radians(Double(start)),
                                     delta: .radians(Double(f * .pi / 2)))
                }
            }
            walked += len
        }
        if share >= 1 { p.closeSubpath() }
        return p
    }
}

/// Track's lanes and sizes on the widget (158 x 158 in the gallery) and the
/// in-app tile (150 x 132), in points at that size: the outer lane's
/// centreline (`inset`), lap 2's inner lane (`lane` further in), the
/// walker's height and the type.
///
/// The widget's lanes (W2 "Even inset", owner's pick, 8 Dec 2026,
/// mockups/steps-widget) follow the widget's own corner: one 4.5 pt gap
/// used twice, rim to lane (7 - 5 / 2) and lane to lap 2 (15.8 - 3.6 / 2
/// - 9.5), round the bend too, since every lane is the container's shape
/// inset (`corners: .container`). The tile keeps its round, concentric
/// corners at `radius`.
nonisolated struct TrackMetrics: Sendable {
    nonisolated enum Corners: Sendable {
        /// TrackLoop's round corners at `radius` (the in-app tile).
        case circular
        /// The container's own corner, inset (the widget, W2).
        case container
    }

    let inset: CGFloat
    let radius: CGFloat
    let stroke: CGFloat
    let lane: CGFloat
    let laneStroke: CGFloat
    /// The band inside the lanes the words keep clear of (`safeInsets`).
    let walker: CGFloat
    /// Walker A's height as drawn: upright on the lane's line, so half of
    /// him fits in the `inset` between the lane and the edge.
    let figure: CGFloat
    let number: CGFloat
    let numberMin: CGFloat
    let sentence: CGFloat
    let miles: CGFloat
    /// The Loop's drop, round end across.
    let drop: CGFloat
    var corners: Corners = .circular
    /// How far inside the lane's centreline the walker rides: on the
    /// widget's outer lane, 7 pt in, his head would touch the edge, so he
    /// walks 0.75 pt in, still on the 5 pt lane.
    var rider: CGFloat = 0
    /// Where the words' box is measured from, when the lanes moved and the
    /// words didn't: the widget's words keep the place they had (the inner
    /// lane's inside edge before W2, 16.3).
    var wordsEdge: CGFloat? = nil

    static let widget = TrackMetrics(inset: 7, radius: 14, stroke: 5, lane: 8.8, laneStroke: 3.6, walker: 13, figure: 14,
                                     number: 32, numberMin: 18, sentence: 12, miles: 11, drop: 9.6,
                                     corners: .container, rider: 0.75, wordsEdge: 16.3)
    static let tile = TrackMetrics(inset: 7, radius: 19, stroke: 4.5, lane: 6, laneStroke: 3.2, walker: 11, figure: 12,
                                   number: 24, numberMin: 15, sentence: 11, miles: 10, drop: 8.6)

    /// Every length times `k`, for a tile drawn bigger than the mockup's.
    func scaled(_ k: CGFloat) -> TrackMetrics {
        TrackMetrics(inset: inset * k, radius: radius * k, stroke: stroke * k, lane: lane * k,
                     laneStroke: laneStroke * k, walker: walker * k, figure: figure * k, number: number * k,
                     numberMin: numberMin * k, sentence: sentence * k, miles: miles * k, drop: drop * k,
                     corners: corners, rider: rider * k, wordsEdge: wordsEdge.map { $0 * k })
    }

    /// The inner lane's inside edge, as the words are laid out from it.
    var innerEdge: CGFloat { wordsEdge ?? (inset + lane + laneStroke / 2) }

    /// The box the words sit in: inside the inner lane, clear of the
    /// walker's band, plus 3 pt (`safe3`).
    func safeInsets(scale k: CGFloat = 1) -> (x: CGFloat, y: CGFloat) {
        let inner = innerEdge
        return (inner + 1.3 * k + walker * 0.5 + 3 * k, inner + 1.3 * k + walker + 2.5 * k)
    }

    /// The widget's corner when nothing says what it is: the system's small
    /// widget corner is about 0.139 of its side (22 on the gallery's 158, 24
    /// on a 170 pt widget). Only the walker and the walked lane's mask use
    /// it; the lanes themselves are drawn in the container's own shape.
    static func containerRadius(for size: CGSize) -> CGFloat {
        min(size.width, size.height) * 0.139
    }

    /// A lap's centreline at `size`: lap 1 (the outer lane) or lap 2 (the
    /// inner). On the widget, concentric with a container of corner
    /// `container` (the estimate above when nil).
    func loop(size: CGSize, inner: Bool = false, container: CGFloat? = nil) -> TrackLoop {
        let i = inner ? inset + lane : inset
        switch corners {
        case .circular:
            return TrackLoop(size: size, inset: i, radius: inner ? radius - lane : radius)
        case .container:
            let r = (container ?? Self.containerRadius(for: size)) - i
            return TrackLoop(size: size, inset: i, continuousRadius: r)
        }
    }

    /// Where the walker stands for a point on a lane: `rider` in from it,
    /// toward the middle (the lane runs clockwise, so in is to its right).
    func riding(_ point: CGPoint, heading angle: CGFloat) -> CGPoint {
        CGPoint(x: point.x - sin(angle) * rider, y: point.y + cos(angle) * rider)
    }
}

/// Which lane today's progress is on and where: lap 1 on the outer lane,
/// the goal as one closed emerald ring, then laps 2 and on in the inner lane
/// (completed laps emerald, the current one white).
nonisolated struct TrackProgress: Equatable, Sendable {
    nonisolated enum Lane: Equatable, Sendable { case outer, inner }

    /// Share of the goal, uncapped.
    let value: Double
    /// Inside the first 5% past the goal: "Goal met.", the walker cheers at the top.
    let atGoal: Bool
    let lane: Lane
    /// Where the tip is on its lane, 0 to 1.
    let tip: Double
    /// The inner lane is a finished lap underneath the current one.
    let innerDone: Bool

    /// - Parameter slack: the share past the goal that still reads "Goal
    ///   met." (500 of 10,000 steps; Water's 5%).
    init(value raw: Double, slack: Double = 0.05) {
        let v = raw.isFinite ? max(0, raw) : 0
        value = v
        if v < 1 {
            atGoal = false; lane = .outer; tip = v; innerDone = false
        } else if v < 1 + slack {
            atGoal = true; lane = .outer; tip = 0; innerDone = false
        } else {
            let past = v - 1
            atGoal = false; lane = .inner; tip = past - past.rounded(.down); innerDone = past >= 1
        }
    }
}

/// The walked lane at a low count, drawn as walker A's trail: while it's
/// only a few walkers long, most of it fades in from the start tick, a
/// sliver widening to the lane's width, so the white that reaches him is
/// short and he reads as a walker at the start of a lane, not a figure
/// pushing a bar. The fade shrinks as he walks on and is gone by eight of
/// his heights, so a long walk is the solid lane the mockups draw. Only on
/// the first straight, where the fade can be drawn as one wedge.
nonisolated enum TrackTrail {
    /// Where the fade starts to give way, and where it's gone, in walker heights.
    static let near: CGFloat = 2.5
    static let far: CGFloat = 8
    /// Of a short trail, the share that fades.
    static let share: CGFloat = 0.85
    /// The wedge's start: this share of the lane's width, at this opacity.
    static let startWidth: CGFloat = 0.35
    static let startOpacity: Double = 0.12

    /// The wedge's end, where it meets him or the solid lane: while the
    /// solid end is hidden in his keyline (none of it longer than his
    /// height) the wedge stays a slim 60% of the lane at 75% white, so it
    /// reads as a trail, not a beam into him; it widens to the lane as the
    /// solid end comes out from behind him.
    static func end(solid: CGFloat, figure: CGFloat) -> (width: CGFloat, opacity: Double) {
        let s = figure > 0 ? min(1, max(0, solid / figure)) : 1
        return (0.6 + 0.4 * s, 0.75 + 0.25 * Double(s))
    }

    /// How much of `walked` (points from the start) fades in, for a walker
    /// `figure` tall, on a lane whose first straight is `lead` long.
    static func fade(walked: CGFloat, figure: CGFloat, lead: CGFloat) -> CGFloat {
        guard walked > 0, figure > 0, lead > 0 else { return 0 }
        let a = near * figure, b = far * figure
        let t = min(1, max(0, (walked - a) / (b - a)))
        let keep = 1 - t * t * (3 - 2 * t)
        return min(lead, walked * share * keep)
    }
}

// MARK: - The walker

/// One figure on the 24 pt glyph grid (steps-widget.html, `walkerPts`):
/// a hip, a shoulder, a head and two legs and arms of two bones each,
/// drawn with round caps and joins. Stand, a walk cycle by phase, or arms
/// up for the goal.
nonisolated enum WalkerPose: Sendable { case walk, stand, cheer }

nonisolated enum WalkerFigure {
    /// Grid units: the head's radius, and the bones' stroke under 14 pt tall.
    static let headRadius: CGFloat = 2.55
    static let smallStroke: CGFloat = 3.1
    static let bigStroke: CGFloat = 2.6
    /// The keyline in the surface colour, drawn first: stroke and head this much bigger.
    static let haloStroke: CGFloat = 3.4
    static let haloHead: CGFloat = 1.7
    /// The figure is 22 grid units tall.
    static let height: CGFloat = 22

    /// The limbs as polylines (leg, arm, spine, leg, arm) and the head's centre.
    static func points(phase ph: Double, pose: WalkerPose) -> (limbs: [[CGPoint]], head: CGPoint) {
        let d = Double.pi / 180
        func p(_ o: CGPoint, _ len: Double, _ a: Double) -> CGPoint {
            CGPoint(x: o.x + CGFloat(len * sin(a)), y: o.y + CGFloat(len * cos(a)))
        }
        var lift = 0.0
        if pose == .walk { lift = 0.5 - 0.5 * abs(cos(ph)) }
        if pose == .cheer { lift = 1.2 }
        let up = CGFloat(lift)
        let cheer = pose == .cheer
        let hip = CGPoint(x: 11.8, y: 13.4 - up)
        let shoulder = cheer ? CGPoint(x: 12.2, y: 8.1 - up) : CGPoint(x: 12.8, y: 7.7 - up)
        let head = cheer ? CGPoint(x: 12.2, y: 3.4 - up) : CGPoint(x: 13.4, y: 3.5 - up)
        var legs: [[CGPoint]] = []
        var arms: [[CGPoint]] = []
        for back in [true, false] {
            let q = ph + (back ? Double.pi : 0)
            let th: Double, fl: Double, ua: Double, fa: Double
            switch pose {
            case .walk:
                th = 27 * sin(q) * d
                fl = (5 + 48 * max(0, cos(q))) * d
                ua = -26 * sin(q) * d
                fa = ua + (24 + 14 * max(0, -sin(q))) * d
            case .stand:
                th = (back ? -3 : 4) * d
                fl = 0
                ua = (back ? -6 : 7) * d
                fa = ua + 10 * d
            case .cheer:
                th = (back ? -8 : 10) * d
                fl = 4 * d
                ua = (back ? -128 : 128) * d
                fa = ua + (back ? -14 : 14) * d
            }
            let knee = p(hip, 4.9, th)
            legs.append([hip, knee, p(knee, 4.9, th - fl)])
            let elbow = p(shoulder, 3.7, ua)
            arms.append([shoulder, elbow, p(elbow, 3.4, fa)])
        }
        return ([legs[0], arms[0], [hip, shoulder], legs[1], arms[1]], head)
    }

    /// The bones as one path in grid units.
    static func limbs(phase: Double, pose: WalkerPose) -> (path: Path, head: CGPoint) {
        let pts = points(phase: phase, pose: pose)
        var path = Path()
        for line in pts.limbs {
            guard let first = line.first else { continue }
            path.move(to: first)
            for pt in line.dropFirst() { path.addLine(to: pt) }
        }
        return (path, pts.head)
    }

    /// The figure's middle on the grid: halfway from the top of his head
    /// to his feet, and from his back to his front.
    static let centre = CGPoint(x: 12.2, y: 12.4)

    /// Walker A on a lane: upright wherever he is on it, centred on the
    /// lane's line (his keyline cuts the lane round him), facing in toward
    /// the number on both sides (`facesRight`). Turned with the lane he hung
    /// upside down along the top, where a low count puts him, and read as a
    /// bar and a mark. `turning`, while he walks the lap as the tile
    /// appears, narrows him through the corner's middle third instead of
    /// snapping (`turnWidth`); a still tile only ever shows him whole. The
    /// transform from grid units to the tile.
    static func onTrack(point: CGPoint, angle: CGFloat, height ht: CGFloat, turning: Bool = false) -> CGAffineTransform {
        let s = ht / height
        let flip: CGFloat = turning ? turnWidth(heading: angle) : (facesRight(heading: angle) ? 1 : -1)
        return CGAffineTransform(translationX: point.x, y: point.y)
            .scaledBy(x: flip * s, y: s)
            .translatedBy(x: -centre.x, y: -centre.y)
    }

    /// Right along the top, left down the right side and along the bottom,
    /// right up the left side: on both sides he faces in. The heading is
    /// clockwise in screen points (0 right, pi/2 down), so he turns at the
    /// middle of the top-right corner (pi/4) and of the bottom-left (5pi/4).
    static func facesRight(heading angle: CGFloat) -> Bool {
        cos(angle + .pi / 4) > 0
    }

    /// His width while he turns: 1 (or -1 mirrored) on a straight and the
    /// corners' outer thirds; across a corner's middle third he narrows to
    /// 20% at its middle and opens the other way. Never zero.
    static func turnWidth(heading angle: CGFloat) -> CGFloat {
        let u = cos(angle + .pi / 4)
        let w = min(1, abs(u) / sin(CGFloat.pi / 12))
        return (u > 0 ? 1 : -1) * (0.2 + 0.8 * w)
    }

    /// Upright, facing right, centred on `center` (Stride's horizon).
    static func upright(center: CGPoint, height ht: CGFloat) -> CGAffineTransform {
        let s = ht / height
        return CGAffineTransform(translationX: center.x, y: center.y)
            .scaledBy(x: s, y: s)
            .translatedBy(x: -12, y: -12.2)
    }
}

/// The in-app walker's animation (steps-widget.html, `animTile3`): he walks
/// to today's count, cheers at the goal, walks on round lap 2, walks in
/// place a moment, then stands. A pure function of the time since it began.
nonisolated enum WalkerAnimation {
    nonisolated struct Frame: Equatable, Sendable {
        /// Share of the goal shown, uncapped.
        let value: Double
        let phase: Double
        let pose: WalkerPose
        let finished: Bool
    }

    static func frame(target: Double, elapsed t: Double) -> Frame {
        let goal = max(0, target.isFinite ? target : 0)
        func ease(_ x: Double) -> Double { x < 0.5 ? 2 * x * x : 1 - pow(-2 * x + 2, 2) / 2 }
        let first = min(1, goal) * 2.6
        let cheer = goal >= 1 ? 1.1 : 0
        let second = goal > 1 ? (goal - 1) * 2.2 + 0.4 : 0
        let inPlace = 2.2
        let walkRate = 9.5
        if t < first {
            return Frame(value: ease(t / max(first, 0.001)) * min(1, goal), phase: t * walkRate, pose: .walk, finished: false)
        }
        if t < first + cheer {
            return Frame(value: min(1, goal), phase: first * walkRate, pose: .cheer, finished: false)
        }
        if t < first + cheer + second {
            let u = (t - first - cheer) / max(second, 0.001)
            return Frame(value: 1 + ease(u) * (goal - 1), phase: (t - cheer) * walkRate, pose: .walk, finished: false)
        }
        if t < first + cheer + second + inPlace {
            return Frame(value: goal, phase: (first + second) * walkRate + (t - first - cheer - second) * 7, pose: .walk, finished: false)
        }
        return Frame(value: goal, phase: 0, pose: .stand, finished: true)
    }

    /// How long the whole thing runs for `target`.
    static func duration(target: Double) -> Double {
        let goal = max(0, target.isFinite ? target : 0)
        return min(1, goal) * 2.6 + (goal >= 1 ? 1.1 : 0) + (goal > 1 ? (goal - 1) * 2.2 + 0.4 : 0) + 2.2
    }
}

// MARK: - Words

/// One line of tile words: plain runs and bold ones, a bold one in emerald
/// when it says the goal is met.
nonisolated struct TileWords: Equatable, Sendable {
    nonisolated enum Weight: Equatable, Sendable { case plain, bold, met }
    nonisolated struct Run: Equatable, Sendable {
        let text: String
        let weight: Weight

        static func plain(_ t: String) -> Run { Run(text: t, weight: .plain) }
        static func bold(_ t: String) -> Run { Run(text: t, weight: .bold) }
        static func met(_ t: String) -> Run { Run(text: t, weight: .met) }
    }

    let runs: [Run]

    init(_ runs: [Run]) { self.runs = runs }

    /// The words without their weights, for VoiceOver and tests.
    var string: String { runs.map(\.text).joined() }
}

/// Steps' tile words in each style (steps-widget.html, `tSent3`,
/// `skySent3`, `strSent`, `short3`).
nonisolated enum StepsTileWords {
    private static func n(_ v: Int) -> String { v.formatted() }

    /// Track: "2,588 to go." / "Goal met." / "1,206 past goal." / "2 laps + 1,000".
    static func track(steps: Int, goal: Int) -> TileWords {
        guard goal > 0 else { return TileWords([.plain("Goal paused.")]) }
        if steps < goal { return TileWords([.bold(n(goal - steps)), .plain(" to go.")]) }
        if steps < goal + goal / 20 { return TileWords([.met("Goal met.")]) }
        let laps = steps / goal
        let rest = steps - laps * goal
        if laps < 2 { return TileWords([.bold(n(steps - goal)), .plain(" past goal.")]) }
        var runs: [TileWords.Run] = [.met("\(laps) laps")]
        if rest > 0 { runs.append(.plain(" + \(n(rest))")) }
        return TileWords(runs)
    }

    /// Hourly: "2,588 to go · 3.4 mi" / "Goal met at 7:44 PM · 5.1 mi".
    static func hourly(steps: Int, goal: Int, miles: String, metAt: String?) -> TileWords {
        guard goal > 0 else { return TileWords([.plain("Goal paused · \(miles)")]) }
        if steps >= goal {
            let at = metAt.map { " at \($0)" } ?? ""
            return TileWords([.met("Goal met"), .plain("\(at) · \(miles)")])
        }
        return TileWords([.bold(n(goal - steps)), .plain(" to go · \(miles)")])
    }

    /// Stride: "7,412 · 3.4 mi", the count emerald from the goal.
    static func stride(steps: Int, goal: Int, miles: String) -> TileWords {
        let met = goal > 0 && steps >= goal
        return TileWords([met ? .met(n(steps)) : .bold(n(steps)), .plain(" · \(miles)")])
    }

    /// Stride's big number: whole under 1,000, rounded down to a tenth of a
    /// thousand ("7.4K"; 9,960 is "9.9K", never "10.0K" short of the goal),
    /// whole thousands from 100,000 ("100K").
    static func short(_ steps: Int) -> (number: String, suffix: String) {
        let s = max(0, steps)
        if s < 1_000 { return (n(s), "") }
        if s >= 100_000 { return (String(s / 1_000), "K") }
        let tenths = s / 100
        return ("\(tenths / 10).\(tenths % 10)", "K")
    }

    /// "3.4 mi", or "5.5 km" beside kilograms.
    static func miles(_ miles: Double?, _ unit: WeightUnit = Units.current) -> String {
        guard let m = miles, m.isFinite, m >= 0 else { return "– " + DistanceWords.symbol(unit) }
        return DistanceWords.text(m, unit)
    }
}

/// Water's tile words (water-widget.html, `wSent`): "42 oz to go." /
/// "Goal met." (within 5% past it) / "56 oz over.", and on Loop from two
/// goals "2 laps + 56 oz". Amounts in the display unit, already rounded.
nonisolated enum WaterTileWords {
    private static func n(_ v: Int) -> String { v.formatted() }

    static func sentence(amount v: Int, goal g: Int, unit: String, laps: Bool = false) -> TileWords {
        guard g > 0 else { return TileWords([.plain("No goal set.")]) }
        if v < g { return TileWords([.bold("\(n(g - v)) \(unit)"), .plain(" to go.")]) }
        if Double(v) < Double(g) * 1.05 { return TileWords([.met("Goal met.")]) }
        if laps, v >= 2 * g {
            let l = v / g
            let r = v - l * g
            var runs: [TileWords.Run] = [.met("\(l) laps")]
            if r > 0 { runs.append(.plain(" + \(n(r)) \(unit)")) }
            return TileWords(runs)
        }
        return TileWords([.bold("\(n(v - g)) \(unit)"), .plain(" over.")])
    }
}

// MARK: - Hourly

/// Hourly's bars (steps-widget.html, `sky2`): 5 AM to 11 PM, the night
/// folded into the first bar; today's bars white from 250 an hour, grey
/// under, emerald from the hour the goal was crossed; your usual day as
/// ghost bars behind; a dot under the hour now while the goal is open.
nonisolated struct HourlyBars: Equatable, Sendable {
    static let firstHour = 5
    static let busyHour = 250

    /// Today's steps per bar, 19 bars.
    let values: [Int]
    /// Your usual day per bar, or nil without history.
    let usual: [Int]?
    /// The bar the hour now is in.
    let now: Int
    /// The first bar at or past the goal, or nil.
    let hit: Int?
    /// The height every bar is measured against.
    let scale: Int

    init(hours: [Int], usual: [Int]?, hourNow: Int, goal: Int) {
        let from = Self.firstHour
        let day = (0..<24).map { $0 < hours.count ? max(0, hours[$0]) : 0 }
        var vals = Array(day[from...])
        vals[0] += day[..<from].reduce(0, +)
        values = vals
        if let usual, usual.count == 24 {
            var u = Array(usual[from...])
            u[0] += usual[..<from].reduce(0, +)
            self.usual = u
        } else {
            self.usual = nil
        }
        now = max(0, min(vals.count - 1, hourNow - from))
        var cum = 0
        var crossed: Int?
        if goal > 0 {
            for (i, v) in vals.enumerated() {
                cum += v
                if cum >= goal { crossed = i; break }
            }
        }
        hit = crossed
        scale = max(1_650, vals.max() ?? 0)
    }

    /// When the goal was met, worked out inside the hour it was crossed:
    /// "7:44 PM". Nil while it's open.
    static func metAt(hours: [Int], goal: Int, calendar: Calendar, day: Date) -> Date? {
        guard goal > 0 else { return nil }
        var cum = 0
        for h in 0..<min(24, hours.count) {
            let v = max(0, hours[h])
            if cum + v >= goal, v > 0 {
                let minute = Int((Double(goal - cum) / Double(v) * 60).rounded(.down))
                let start = calendar.startOfDay(for: day)
                return calendar.date(bySettingHour: h, minute: min(59, max(0, minute)), second: 0, of: start)
            }
            cum += v
        }
        return nil
    }
}

// MARK: - Stride

/// Stride's horizon (steps-widget.html, `horizon2`): the line to the flag
/// at the goal; past it the line rescales so the flag moves left, its
/// ticks hide and the walker goes on past it.
nonisolated struct StrideHorizon: Equatable, Sendable {
    let value: Double
    let met: Bool
    /// The flag's x, and how far the line is walked, in points of `width`.
    let flagX: CGFloat
    let walkedX: CGFloat
    /// At the goal (under 5% past it) he stands behind the flag and cheers.
    let cheers: Bool

    init(value raw: Double, width w: CGFloat) {
        let v = raw.isFinite ? max(0, raw) : 0
        value = v
        met = v >= 1
        let scale = met ? max(1.35, v) : 1
        flagX = w / CGFloat(scale)
        let x = met ? max(CGFloat(v / scale) * w, flagX + 17) : CGFloat(v / scale) * w
        walkedX = max(5, min(w - 4, x))
        cheers = met && v < 1.05
    }
}

// MARK: - Glasses

/// Glasses (water-widget.html, `glassPlan`): one glass is one of your
/// drinks, so the count follows the size; when the goal isn't a whole
/// number of drinks the last glass is smaller and holds what's left. Over
/// sixteen drinks each glass holds two (or more). Ten to sixteen wrap to
/// two rows.
nonisolated struct GlassPlan: Equatable, Sendable {
    /// Glasses, and what each holds (the last holds `last`).
    let count: Int
    let each: Double
    let last: Double
    let rows: Int
    let columns: Int

    init(goal rawGoal: Double, drink rawDrink: Double) {
        let goal = rawGoal.isFinite ? max(1, rawGoal) : 1
        let drink = rawDrink.isFinite ? max(1, rawDrink) : 1
        var k = 1.0
        var n = Int((goal / drink - 1e-9).rounded(.up))
        while n > 16 {
            k += 1
            n = Int((goal / (drink * k) - 1e-9).rounded(.up))
        }
        n = max(1, n)
        each = drink * k
        last = goal - Double(n - 1) * each
        count = n
        rows = n > 9 ? 2 : 1
        columns = Int((Double(n) / Double(rows)).rounded(.up))
    }

    /// What glass `i` holds.
    func capacity(_ i: Int) -> Double { i == count - 1 ? last : each }

    /// How full glass `i` is at `amount`, 0 to 1.
    func fill(_ i: Int, amount: Double) -> Double {
        let cap = capacity(i)
        guard cap > 0 else { return 1 }
        return min(1, max(0, (amount - Double(i) * each) / cap))
    }

    /// The glass the next drink fills: the first not full, nil at the goal.
    func next(amount: Double, goal: Double) -> Int? {
        guard amount < goal else { return nil }
        return (0..<count).first { fill($0, amount: amount) < 1 - 1e-9 }
    }

    /// The last glass's height against the others: the square root of its
    /// share, at least 55%.
    var lastScale: Double { max(0.55, (last / each).squareRoot()) }
}

// MARK: - Glyphs

/// The tile glyphs on the 24 pt grid: the step icon (a solid sneaker with
/// the sole and two laces cut out), the drop with its highlight, and the
/// flag (on Stride's 20 unit box).
nonisolated enum TileGlyph {
    /// The sneaker's outline.
    static var shoe: Path {
        var p = Path()
        p.move(to: CGPoint(x: 3, y: 18.6))
        p.addLine(to: CGPoint(x: 3, y: 7.3))
        p.addLine(to: CGPoint(x: 4.3, y: 6))
        p.addLine(to: CGPoint(x: 8.2, y: 6))
        p.addLine(to: CGPoint(x: 11, y: 11.3))
        p.addLine(to: CGPoint(x: 17.3, y: 12.9))
        p.addCurve(to: CGPoint(x: 21, y: 17.3), control1: CGPoint(x: 19.6, y: 13.5), control2: CGPoint(x: 21, y: 15.1))
        p.addLine(to: CGPoint(x: 21, y: 18.6))
        p.closeSubpath()
        return p
    }

    /// The sole line and the two laces, cut out in the surface colour.
    static var shoeSole: Path {
        var p = Path()
        p.move(to: CGPoint(x: 2.4, y: 15.3))
        p.addLine(to: CGPoint(x: 21.6, y: 15.3))
        return p
    }

    static var shoeLaces: Path {
        var p = Path()
        p.move(to: CGPoint(x: 9.3, y: 8.8))
        p.addLine(to: CGPoint(x: 6.9, y: 10.2))
        p.move(to: CGPoint(x: 11.2, y: 11.9))
        p.addLine(to: CGPoint(x: 8.9, y: 13.4))
        return p
    }

    /// The drop: a point at the top, a round end of radius 6.6 at (12, 14.7).
    static var drop: Path {
        var p = Path()
        p.move(to: CGPoint(x: 12, y: 2.4))
        p.addCurve(to: CGPoint(x: 5.4, y: 14.7), control1: CGPoint(x: 8.9, y: 7), control2: CGPoint(x: 5.4, y: 10.5))
        p.addRelativeArc(center: CGPoint(x: 12, y: 14.7), radius: 6.6, startAngle: .degrees(180), delta: .degrees(-180))
        p.addCurve(to: CGPoint(x: 12, y: 2.4), control1: CGPoint(x: 18.6, y: 10.5), control2: CGPoint(x: 15.1, y: 7))
        p.closeSubpath()
        return p
    }

    /// The drop's highlight, cut out of its lower left.
    static var dropShine: Path {
        var p = Path()
        p.move(to: CGPoint(x: 8.9, y: 15.1))
        p.addQuadCurve(to: CGPoint(x: 11.7, y: 18.1), control: CGPoint(x: 9.2, y: 17.8))
        return p
    }

    /// The flag's pole and its cloth, on a 20 unit box, the pole's foot at (1.6, 18.4).
    static var flagPole: Path {
        var p = Path()
        p.move(to: CGPoint(x: 1.6, y: 18.4))
        p.addLine(to: CGPoint(x: 1.6, y: 1.4))
        return p
    }

    static var flagCloth: Path {
        var p = Path()
        p.move(to: CGPoint(x: 2.4, y: 1.6))
        p.addLine(to: CGPoint(x: 11.8, y: 1.6))
        p.addLine(to: CGPoint(x: 9.6, y: 5.2))
        p.addLine(to: CGPoint(x: 11.8, y: 8.8))
        p.addLine(to: CGPoint(x: 2.4, y: 8.8))
        p.closeSubpath()
        return p
    }
}
