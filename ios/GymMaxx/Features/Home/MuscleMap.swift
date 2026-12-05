import SwiftUI

// The muscle map (brief section 5). A stylised figure in flat plates from
// MuscleArt (drawn in ios/Scripts/muscle-map): a slate body, each muscle
// group as one or a few plates filled by its state, and gaps in the body's
// colour between plates. A 2 pt white outline marks the muscle you picked.
// No shading, blur, glow or looping animation; the little motion there is
// (see MuscleTiming) ends on its own and stops the Canvas redrawing.
//
// Two views that are never the same measurement:
// - Trained: weighted hard sets per muscle from your logged sets, on one
//   white ramp. Over 20 a week keeps the target colour and gets one small
//   light marker dot and a plain note, never a brighter fill.
// - Recovery: an estimate from your sets and the time since, on the
//   neutral and amber status scale, labelled as an estimate.

// MARK: - Art

/// One plate of a muscle, or a plate that is never coloured when `muscle`
/// is nil, in a box one unit tall and `MuscleArt.aspect` wide.
nonisolated struct MuscleArtPart: Sendable {
    let id: String
    let muscle: Muscle?
    /// 0 move x y, 1 line x y, 2 curve c1x c1y c2x c2y x y, 3 close.
    let path: [Double]
}

nonisolated enum MuscleSide: Hashable, Sendable {
    case front, back
}

/// A plate ready to draw.
nonisolated struct MuscleShape {
    let muscle: Muscle?
    let path: Path
}

/// A muscle's box on one side, for VoiceOver and near-miss taps.
struct MuscleBox: Identifiable {
    let muscle: Muscle
    let rect: CGRect
    var id: Muscle { muscle }
}

/// MuscleArt decoded once into paths.
enum MuscleShapes {
    static let front: [MuscleShape] = MuscleArt.front.map { make($0) }
    static let back: [MuscleShape] = MuscleArt.back.map { make($0) }
    static let frontBody: [Path] = MuscleArt.frontBody.map { path($0) }
    static let backBody: [Path] = MuscleArt.backBody.map { path($0) }
    static let frontBoxes: [MuscleBox] = unionBoxes(front)
    static let backBoxes: [MuscleBox] = unionBoxes(back)
    static let frontOrder: [Muscle] = headToToe(frontBoxes)
    static let backOrder: [Muscle] = headToToe(backBoxes)

    static func shapes(_ side: MuscleSide) -> [MuscleShape] { side == .front ? front : back }
    /// The silhouette first, then the head.
    static func body(_ side: MuscleSide) -> [Path] { side == .front ? frontBody : backBody }
    static func boxes(_ side: MuscleSide) -> [MuscleBox] { side == .front ? frontBoxes : backBoxes }
    /// The muscles on a side from the top down: the order they fill in.
    static func order(_ side: MuscleSide) -> [Muscle] { side == .front ? frontOrder : backOrder }

    private static func headToToe(_ boxes: [MuscleBox]) -> [Muscle] {
        boxes.sorted { a, b in
            a.rect.minY == b.rect.minY ? a.rect.midX < b.rect.midX : a.rect.minY < b.rect.minY
        }.map { $0.muscle }
    }

    /// Decodes a number path (see MuscleArtPart.path).
    static func path(_ d: [Double]) -> Path {
        var p = Path()
        var i = 0
        while i < d.count {
            let op = Int(d[i])
            if (op == 0), (i + 2 < d.count) {
                p.move(to: CGPoint(x: d[i + 1], y: d[i + 2]))
                i += 3
            } else if (op == 1), (i + 2 < d.count) {
                p.addLine(to: CGPoint(x: d[i + 1], y: d[i + 2]))
                i += 3
            } else if (op == 2), (i + 6 < d.count) {
                p.addCurve(to: CGPoint(x: d[i + 5], y: d[i + 6]),
                           control1: CGPoint(x: d[i + 1], y: d[i + 2]),
                           control2: CGPoint(x: d[i + 3], y: d[i + 4]))
                i += 7
            } else {
                p.closeSubpath()
                i += 1
            }
        }
        return p
    }

    private static func make(_ a: MuscleArtPart) -> MuscleShape {
        MuscleShape(muscle: a.muscle, path: path(a.path))
    }

    private static func unionBoxes(_ shapes: [MuscleShape]) -> [MuscleBox] {
        var rects: [Muscle: CGRect] = [:]
        for s in shapes {
            guard let m = s.muscle else { continue }
            let r = s.path.boundingRect
            rects[m] = rects[m].map { $0.union(r) } ?? r
        }
        return Muscle.allCases.compactMap { m in rects[m].map { MuscleBox(muscle: m, rect: $0) } }
    }
}

/// Where the unit box lands in a view of a given size: scaled to fit and
/// centred.
nonisolated struct MuscleFit: Sendable {
    let scale: CGFloat
    let dx: CGFloat
    let dy: CGFloat

    init(_ size: CGSize) {
        let aspect = CGFloat(MuscleArt.aspect)
        scale = max(1, min(size.height, size.width / aspect))
        dx = (size.width - aspect * scale) / 2
        dy = (size.height - scale) / 2
    }

    func unit(_ p: CGPoint) -> CGPoint { CGPoint(x: (p.x - dx) / scale, y: (p.y - dy) / scale) }

    func rect(_ r: CGRect) -> CGRect {
        CGRect(x: dx + r.minX * scale, y: dy + r.minY * scale, width: r.width * scale, height: r.height * scale)
    }
}

// MARK: - Colour

/// A muscle's paint: one of the trained steps, or a recovery state.
enum MuscleTone: Hashable {
    case untrained, light, moderate, high, recovering, recent
}

/// What the figure paints for each muscle. Equal fills draw the same, so
/// it doubles as the key the cross-fade runs on.
struct MuscleFills: Hashable {
    var tones: [Muscle: MuscleTone] = [:]
    /// Over 20 sets a week: the target colour with a small marker dot.
    var overTarget: Set<Muscle> = []

    func tone(_ m: Muscle) -> MuscleTone { tones[m] ?? .untrained }
}

enum MuscleShade {
    /// The figure, and the gaps between plates: slate #32353E. Clearly
    /// visible on black and on the #141414 card.
    static let body = Color(red: 0.196, green: 0.208, blue: 0.243)
    /// A plate with nothing on it: slate #525662, a step lighter.
    static let neutral = Color(red: 0.322, green: 0.337, blue: 0.384)

    // The trained ramp is brightness, as on the halftone body: grey for a
    // little, light grey while building, white at the target. No colour:
    // red is the brand and green is done.
    /// Under 5 sets: #6B6B70 (white 42%).
    static let light = Color(red: 0.420, green: 0.420, blue: 0.439)
    /// 5 to 9: #B3B3B8 (white 70%).
    static let moderate = Color(red: 0.702, green: 0.702, blue: 0.722)
    /// 10 or more: white #F4F4F5, the target.
    static let high = Color(red: 0.957, green: 0.957, blue: 0.961)
    /// The marker dot on a white plate over 20 sets: ink #0A0A0B.
    static let marker = Color(red: 0.039, green: 0.039, blue: 0.043)

    // Recovery: the status scale (neutral, pale amber, amber), never
    // red, and no olive or brown step. Fresh is the neutral plate.
    /// Recovering: #E3CFA5.
    static let recovering = Color(red: 0.890, green: 0.812, blue: 0.647)
    /// Recently worked: amber #FFB340.
    static let recent = Color(red: 1.0, green: 0.70, blue: 0.25)

    /// Sets a week past which the map marks a muscle and says so.
    static let highVolume: Double = 20

    static func color(_ t: MuscleTone) -> Color {
        switch t {
        case .untrained: neutral
        case .light: light
        case .moderate: moderate
        case .high: high
        case .recovering: recovering
        case .recent: recent
        }
    }

    static func tone(sets s: Double) -> MuscleTone {
        switch s {
        case ..<0.25: .untrained
        case ..<5: .light
        case ..<10: .moderate
        default: .high
        }
    }

    static func tone(_ r: RecoveryState) -> MuscleTone {
        switch r {
        case .fresh: .untrained
        case .recovering: .recovering
        case .recent: .recent
        }
    }

    static func setsText(_ s: Double) -> String {
        let r = (s * 2).rounded() / 2
        return r.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(r))" : String(format: "%.1f", r)
    }

    static func setsLine(_ s: Double) -> String {
        if s > highVolume { return "Very high: over 20 sets. More isn't always better." }
        if s >= 10 { return "On target: 10 to 20 sets." }
        if s >= 5 { return "Building: 5 to 9 sets." }
        if s >= 0.25 { return "Low: under 5 sets." }
        return "Not trained."
    }
}

// MARK: - Motion

/// The map's quiet motion (ideas L6), all of it short and none of it
/// looping: fills ease in muscle by muscle, front then back, head to toe;
/// muscles trained today breathe their fill twice, very slowly, then stop;
/// a tapped muscle sinks a little and comes back. Off under Reduce Motion
/// and in UI tests, where the map is simply shown filled.
nonisolated enum MuscleTiming {
    /// Between one muscle starting to fill and the next.
    static let step: Double = 0.055
    /// One muscle's fill, from its old colour to its new one.
    static let fade: Double = 0.42
    /// The pause after the last fill before breathing starts.
    static let rest: Double = 0.2
    /// One slow breath, and how many: about 6 s in all.
    static let period: Double = 3.0
    static let breaths: Double = 2
    /// How far a breath dims the fill: to 82%, toward the bare plate.
    static let depth: Double = 0.18
    /// A press: down in 0.09 s, back by 0.34 s, to 95% at the bottom.
    static let pressDown: Double = 0.09
    static let press: Double = 0.34
    static let pressDepth: Double = 0.05

    /// How far a plate has filled at `t` seconds into the ease-in: 0 to 1.
    /// Nil time, or no delay (a plate that doesn't change), is filled.
    static func fill(_ t: Double?, delay: Double) -> Double {
        guard let t, (delay >= 0) else { return 1 }
        let x = min(1, max(0, (t - delay) / fade))
        return x * x * (3 - 2 * x)
    }

    /// A breathing plate's fill opacity at `t`: 1, dipping twice and back.
    static func breath(_ t: Double?, from start: Double) -> Double {
        guard let t else { return 1 }
        let u = t - start
        guard (u > 0), (u < period * breaths) else { return 1 }
        return 1 - depth * (1 - cos(2 * Double.pi * u / period)) / 2
    }

    /// A pressed plate's scale `t` seconds after the tap.
    static func pressScale(_ t: Double?) -> CGFloat {
        guard let t, (t >= 0), (t < press) else { return 1 }
        if t < pressDown {
            let x = t / pressDown
            return CGFloat(1 - pressDepth * x * (2 - x))
        }
        let x = (t - pressDown) / (press - pressDown)
        return CGFloat(1 - pressDepth * (1 - x * x * (3 - 2 * x)))
    }
}

/// When each muscle on each side starts to fill, for one change of fills.
struct MusclePlan {
    var delays: [MuscleSide: [Muscle: Double]] = [:]
    /// Muscles trained today that breathe once the fills land.
    var breathing: Set<Muscle> = []
    /// Seconds after the start that breathing begins.
    var breathStart: Double = 0
    /// Seconds until everything has settled.
    var length: Double = 0

    /// Front then back, head to toe, only the muscles whose colour
    /// changes, so a single new set eases in one muscle without a wait.
    init(sides: [MuscleSide], from old: MuscleFills, to new: MuscleFills, fresh: Set<Muscle>) {
        var n = 0
        for side in sides {
            var d: [Muscle: Double] = [:]
            for m in MuscleShapes.order(side) where (old.tone(m) != new.tone(m)) || (old.overTarget.contains(m) != new.overTarget.contains(m)) {
                d[m] = Double(n) * MuscleTiming.step
                n += 1
            }
            delays[side] = d
        }
        let filled = n == 0 ? 0 : Double(n - 1) * MuscleTiming.step + MuscleTiming.fade
        breathing = fresh.filter { new.tone($0) != .untrained }
        breathStart = filled + (n == 0 ? 0 : MuscleTiming.rest)
        length = breathing.isEmpty ? filled : breathStart + MuscleTiming.period * MuscleTiming.breaths
    }
}

/// What one side's figure needs to move: plain values from the map.
struct MuscleFigureMotion {
    var moving = false
    var start = Date.distantPast
    var from = MuscleFills()
    var delays: [Muscle: Double] = [:]
    var breathing: Set<Muscle> = []
    var breathStart: Double = 0
    var pressed: Muscle?
    var pressAt = Date.distantPast

    static let still = MuscleFigureMotion()
}

extension MuscleSummary {
    /// Muscles whose newest set was logged today.
    var trainedToday: Set<Muscle> {
        Set(lastTrained.filter { MuscleActivity.daysSince($0.value, now: now) == 0 }.keys)
    }
}

// MARK: - Data the map reads

/// Hard sets a week and recovery per muscle: what one map paints.
struct MuscleWeek: Equatable {
    var sets: [Muscle: Double]
    var recovery: [Muscle: RecoveryState] = [:]

    func setsOf(_ m: Muscle) -> Double { sets[m] ?? 0 }
    func recoveryOf(_ m: Muscle) -> RecoveryState { recovery[m] ?? .fresh }

    func fills(_ mode: MuscleMode) -> MuscleFills {
        var f = MuscleFills()
        for m in Muscle.allCases {
            if mode == .sets {
                let s = setsOf(m)
                f.tones[m] = MuscleShade.tone(sets: s)
                if s > MuscleShade.highVolume { f.overTarget.insert(m) }
            } else {
                f.tones[m] = MuscleShade.tone(recoveryOf(m))
            }
        }
        return f
    }

    static let empty = MuscleWeek(sets: [:])
}

enum MuscleMode: String, CaseIterable, Identifiable {
    case sets = "Trained", recovery = "Recovery"
    var id: String { rawValue }
}

extension Muscle {
    /// Muscles named in a lift's plain-words line, like "front delts and
    /// triceps" or "Upper chest". Broad words cover their group.
    static func named(in text: String) -> [Muscle] {
        let t = text.lowercased()
        let words: [(String, [Muscle])] = [
            ("front delt", [.frontdelts]), ("side delt", [.sidedelts]), ("rear delt", [.reardelts]),
            ("shoulder", [.frontdelts, .sidedelts]), ("vertical push", [.frontdelts, .sidedelts, .triceps]),
            ("horizontal push", [.chest, .frontdelts, .triceps]), ("chest", [.chest]),
            ("bicep", [.biceps]), ("tricep", [.triceps]), ("forearm", [.forearms]), ("grip", [.forearms]),
            ("abs", [.abs]), ("core", [.abs, .obliques]), ("oblique", [.obliques]), ("trap", [.traps]),
            ("lat", [.lats]), ("vertical pull", [.lats, .biceps]), ("horizontal pull", [.upperback, .lats, .reardelts]),
            ("upper back", [.upperback]), ("mid back", [.upperback]), ("lower back", [.lowerback]), ("back", [.lats, .upperback]),
            ("glute", [.glutes]), ("hinge", [.hamstrings, .glutes, .lowerback]), ("abductor", [.glutes]),
            ("adductor", [.adductors]), ("quad", [.quads]), ("squat", [.quads, .glutes]), ("lunge", [.quads, .glutes]),
            ("hamstring", [.hamstrings]), ("calves", [.calves]), ("calf", [.calves]), ("legs", [.quads, .hamstrings]),
            ("full body", [.quads, .glutes, .hamstrings, .upperback, .traps]), ("power", [.quads, .glutes, .traps]),
            ("carry", [.forearms, .traps, .abs]),
        ]
        var out: [Muscle] = []
        var rest = t
        for (w, ms) in words where rest.contains(w) {
            rest = rest.replacingOccurrences(of: w, with: " ")
            for m in ms where !out.contains(m) { out.append(m) }
        }
        return out
    }

    /// A map that shows what one lift works: its main muscles on target,
    /// its helpers building. Not anyone's log; the lift sheet's diagram.
    static func works(primary: String, secondary: String) -> MuscleWeek {
        var sets: [Muscle: Double] = [:]
        for m in named(in: secondary) { sets[m] = 7 }
        for m in named(in: primary) { sets[m] = 16 }
        return MuscleWeek(sets: sets)
    }
}

// MARK: - Map

/// The figure: one side, or front and back side by side for small spots.
/// Tap a muscle to pick it: it gets a white outline on every side it shows
/// on.
struct MuscleMapView: View {
    var mode: MuscleMode
    var week: MuscleWeek = .empty
    @Binding var selected: Muscle?
    var interactive = true
    var sides: [MuscleSide] = [.front, .back]
    /// True when `week` holds weekly averages over 4 weeks.
    var averaged = false
    /// Called after a tap picks a muscle, to open its detail.
    var onPick: ((Muscle) -> Void)? = nil
    /// Muscles trained today: they breathe briefly when the map first shows.
    var fresh: Set<Muscle> = []
    /// "muscleMap" on the Muscles screen; Home's card names its own, so a
    /// UI test waiting for the screen never finds Home's figure instead.
    var identifier: String = "muscleMap"

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The fills the current ease-in starts from: none (bare plates) when
    /// the map first shows, the old fills when the data or mode changes.
    @State private var from = MuscleFills()
    @State private var start = Date.now
    @State private var breathe = true
    @State private var shown = false
    @State private var pressed: Muscle?
    @State private var pressAt = Date.distantPast
    /// The Canvas redraws every frame until then, and not after. Far off
    /// at first, so the very first frame already draws bare plates.
    @State private var until = Date.distantFuture

    var body: some View {
        let fills = week.fills(mode)
        let moving = canMove && (until > .distantPast)
        let plan = MusclePlan(sides: sides, from: from, to: fills, fresh: breathe ? fresh : [])
        HStack(spacing: sides.count > 1 ? Space.g4 : 0) {
            ForEach(sides, id: \.self) { side in
                ZStack {
                    BodyFigure(side: side, fills: fills, selected: selected, interactive: interactive,
                               motion: moving ? motion(plan, side) : .still, spoken: spoken, onTap: tap)
                        .id(canMove ? MuscleFills() : fills)
                        .transition(.opacity)
                }
                .transition(.opacity)
                .animation(fade, value: fills)
            }
        }
        .allowsHitTesting(interactive)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(summary)
        .accessibilityHidden(!interactive)
        .accessibilityIdentifier(identifier)
        .onAppear {
            guard !shown else { return }
            shown = true
            begin(from: MuscleFills(), to: fills, breathe: true)
        }
        .onChange(of: fills) { old, new in
            begin(from: old, to: new, breathe: false)
        }
        .task(id: until) {
            // Back to a still Canvas once everything has landed.
            let wait = until.timeIntervalSinceNow
            guard (wait < 3600) else { return }
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            guard !Task.isCancelled else { return }
            until = .distantPast
        }
    }

    private var canMove: Bool { !reduceMotion && !Motion.uiTesting }

    /// With motion on, the fills ease in on the Canvas instead. Otherwise
    /// they cross-fade briefly when the data or the mode changes; UI tests
    /// get no animation and Reduce Motion a short plain fade, as Rise does.
    private var fade: Animation? {
        if Motion.uiTesting || canMove { return nil }
        return Motion.fade
    }

    private func motion(_ plan: MusclePlan, _ side: MuscleSide) -> MuscleFigureMotion {
        MuscleFigureMotion(moving: true, start: start, from: from, delays: plan.delays[side] ?? [:],
                           breathing: plan.breathing, breathStart: plan.breathStart,
                           pressed: pressed, pressAt: pressAt)
    }

    /// Starts an ease-in from `old` to `new`; breathing only on first show.
    private func begin(from old: MuscleFills, to new: MuscleFills, breathe b: Bool) {
        guard canMove else {
            until = .distantPast
            return
        }
        let plan = MusclePlan(sides: sides, from: old, to: new, fresh: b ? fresh : [])
        let now = Date.now
        from = old
        start = now
        breathe = b
        until = max(now.addingTimeInterval(plan.length), pressAt.addingTimeInterval(MuscleTiming.press))
    }

    /// What VoiceOver says for the figure as a whole.
    private var summary: String {
        if mode == .sets {
            let top = Muscle.allCases.filter { week.setsOf($0) >= 0.25 }
                .sorted { week.setsOf($0) > week.setsOf($1) }.prefix(3)
            if top.isEmpty { return "Muscle map. No sets logged in this window." }
            let list = top.map { "\($0.name) \(MuscleShade.setsText(week.setsOf($0)))" }.joined(separator: ", ")
            return "Muscle map, hard sets\(averaged ? " a week" : ""). Most trained: \(list)."
        }
        let recent = Muscle.allCases.filter { week.recoveryOf($0) == .recent }.map(\.name)
        let recovering = Muscle.allCases.filter { week.recoveryOf($0) == .recovering }.map(\.name)
        if recent.isEmpty && recovering.isEmpty { return "Muscle map, recovery estimate. Everything is fresh." }
        var parts: [String] = []
        if !recent.isEmpty { parts.append("Recently worked: \(recent.joined(separator: ", "))") }
        if !recovering.isEmpty { parts.append("Recovering: \(recovering.joined(separator: ", "))") }
        return "Muscle map, recovery estimate. " + parts.joined(separator: ". ") + "."
    }

    private func spoken(_ m: Muscle) -> String {
        if mode == .recovery { return "\(week.recoveryOf(m).title), estimate" }
        let s = week.setsOf(m)
        let n = MuscleShade.setsText(s)
        let base = averaged ? "\(n) hard sets a week" : "\(n) hard sets"
        return s > MuscleShade.highVolume ? base + ", very high" : base
    }

    /// A soft press on the muscle's plates and a tick, then the pick.
    private func tap(_ m: Muscle) {
        Feel.selection()
        if canMove {
            let now = Date.now
            pressed = m
            pressAt = now
            until = max(until, now.addingTimeInterval(MuscleTiming.press))
        }
        selected = m
        onPick?(m)
    }
}

/// Everything one side's Canvas needs, as plain values, so the drawing
/// reads nothing from outside the closure.
nonisolated struct MusclePaint {
    let body: [Path]
    let shapes: [MuscleShape]
    /// Fill per plate, in `shapes` order.
    let fills: [Color]
    /// Over 20 sets: one marker per muscle and side, at its largest plate,
    /// in unit-box coordinates.
    let markers: [CGPoint]
    /// Outline per plate, in `shapes` order: true for the picked muscle.
    let picked: [Bool]
    let bodyColour: Color
    let markerColour: Color

    // Motion, all of it ignored when `draw` gets no time.
    /// Fill each plate eases from, in `shapes` order.
    var from: [Color] = []
    /// Seconds after `start` each plate starts to fill; -1 when it doesn't
    /// change. Per marker, the same for `markerDelays`.
    var delays: [Double] = []
    var markerDelays: [Double] = []
    /// Plates of muscles trained today, which breathe after the fill-in.
    var breathes: [Bool] = []
    /// Plates of the muscle just tapped, which sink and come back.
    var pressed: [Bool] = []
    var start = Date.distantPast
    var breathStart: Double = 0
    var pressAt = Date.distantPast
    /// The bare plate under a breathing fill.
    var bareColour = Color.clear

    /// Draws the figure at `now`, or settled when `now` is nil.
    func draw(_ ctx: inout GraphicsContext, size: CGSize, now: Date? = nil) {
        let fit = MuscleFit(size)
        let s = fit.scale
        ctx.translateBy(x: fit.dx, y: fit.dy)
        ctx.scaleBy(x: s, y: s)
        for b in body {
            ctx.fill(b, with: .color(bodyColour))
        }
        let t: Double? = now.map { $0.timeIntervalSince(start) }
        let k = MuscleTiming.pressScale(now.map { $0.timeIntervalSince(pressAt) })
        let n = shapes.count
        let squeeze = (k < 1) && (pressed.count == n)
        let easing = (t != nil) && (delays.count == n) && (from.count == n) && (breathes.count == n)
        // The gap between plates: 0.51% of the figure's height (1.7 pt at
        // 330 pt), never under 0.6 pt.
        let gapWidth = max(0.0051, 0.6 / s)
        let gap = StrokeStyle(lineWidth: gapWidth, lineJoin: .round)
        let silhouette = body.first ?? Path()
        let plates = shapes
        let colours = fills
        let bodyFill = bodyColour
        let olds = from
        let starts = delays
        let breathing = breathes
        let sinking = pressed
        let bare = bareColour
        let breathFrom = breathStart
        ctx.drawLayer { layer in
            layer.clip(to: silhouette)
            for i in plates.indices {
                let p = (squeeze && sinking[i]) ? Self.squeezed(plates[i].path, k) : plates[i].path
                let a = easing ? MuscleTiming.fill(t, delay: starts[i]) : 1
                let b = (easing && breathing[i]) ? MuscleTiming.breath(t, from: breathFrom) : 1
                if (a >= 1), (b >= 1) {
                    layer.fill(p, with: .color(colours[i]))
                } else {
                    // The old fill, or the bare plate while breathing,
                    // under the new one at part strength.
                    layer.fill(p, with: .color(a < 1 ? olds[i] : bare))
                    layer.fill(p, with: .color(colours[i].opacity(a * b)))
                }
                // Drawn with each plate, so a later plate that overlaps an
                // earlier one hides its edge.
                layer.stroke(p, with: .color(bodyFill), style: gap)
            }
        }
        // Over 20: a small light dot with a rim in the body colour, 3.2 pt
        // across at 330 pt and never smaller. It lands with its muscle.
        let radius = max(0.0072, 1.6 / s)
        let rim = StrokeStyle(lineWidth: max(0.0028, 0.8 / s))
        for j in markers.indices {
            let c = markers[j]
            let a = (easing && (j < markerDelays.count)) ? MuscleTiming.fill(t, delay: markerDelays[j]) : 1
            guard (a > 0) else { continue }
            let dot = Path(ellipseIn: CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2))
            ctx.fill(dot, with: .color(markerColour.opacity(a)))
            ctx.stroke(dot, with: .color(bodyColour.opacity(a)), style: rim)
        }
        let edge = StrokeStyle(lineWidth: 2 / s, lineJoin: .round)
        for i in shapes.indices where picked[i] {
            let p = (squeeze && pressed[i]) ? Self.squeezed(shapes[i].path, k) : shapes[i].path
            ctx.stroke(p, with: .color(.white), style: edge)
        }
    }

    /// A plate scaled about its own centre, for the press.
    static func squeezed(_ p: Path, _ k: CGFloat) -> Path {
        let r = p.boundingRect
        let m = CGAffineTransform(translationX: r.midX, y: r.midY)
            .scaledBy(x: k, y: k)
            .translatedBy(x: -r.midX, y: -r.midY)
        return p.applying(m)
    }
}

/// One side of the body in a Canvas, with taps hit-tested against the
/// plates and one VoiceOver element per muscle.
private struct BodyFigure: View {
    let side: MuscleSide
    let fills: MuscleFills
    let selected: Muscle?
    let interactive: Bool
    let motion: MuscleFigureMotion
    let spoken: (Muscle) -> String
    let onTap: (Muscle) -> Void

    var body: some View {
        let paint = makePaint()
        let moving = motion.moving
        GeometryReader { geo in
            let fit = MuscleFit(geo.size)
            // Per-frame redraws only while something moves; paused, the
            // Canvas draws once, settled.
            TimelineView(.animation(minimumInterval: nil, paused: !moving)) { timeline in
                let now: Date? = moving ? timeline.date : nil
                Canvas { ctx, size in
                    paint.draw(&ctx, size: size, now: now)
                }
            }
            .contentShape(.rect)
            .onTapGesture(coordinateSpace: .local) { loc in
                guard interactive, let m = MuscleHit.pick(loc, side: side, fit: fit, height: geo.size.height) else { return }
                onTap(m)
            }
            .accessibilityLabel(side == .front ? "Front of the body" : "Back of the body")
            .accessibilityChildren {
                ZStack(alignment: .topLeading) {
                    ForEach(MuscleShapes.boxes(side)) { box in
                        let r = fit.rect(box.rect)
                        Rectangle()
                            .fill(Color.clear)
                            .frame(width: max(1, r.width), height: max(1, r.height))
                            .offset(x: r.minX, y: r.minY)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(box.muscle.name)
                            .accessibilityValue(spoken(box.muscle))
                            .accessibilityAddTraits(selected == box.muscle ? AccessibilityTraits([.isButton, .isSelected]) : AccessibilityTraits.isButton)
                            .accessibilityAction { onTap(box.muscle) }
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            }
        }
        .aspectRatio(CGFloat(MuscleArt.aspect), contentMode: .fit)
    }

    private func makePaint() -> MusclePaint {
        let shapes = MuscleShapes.shapes(side)
        var colours: [Color] = []
        var picked: [Bool] = []
        // The largest plate of each over-target muscle, per side of the body.
        var largest: [String: (rect: CGRect, muscle: Muscle)] = [:]
        let middle = CGFloat(MuscleArt.aspect) / 2
        for p in shapes {
            if let m = p.muscle {
                colours.append(MuscleShade.color(fills.tone(m)))
                picked.append(m == selected)
                if fills.overTarget.contains(m) {
                    let r = p.path.boundingRect
                    let key = m.rawValue + (r.midX < middle ? "-l" : "-r")
                    let bigger = largest[key].map { (r.width * r.height) > ($0.rect.width * $0.rect.height) } ?? true
                    if bigger { largest[key] = (rect: r, muscle: m) }
                }
            } else {
                colours.append(MuscleShade.neutral)
                picked.append(false)
            }
        }
        let spots = Array(largest.values)
        let markers = spots.map { CGPoint(x: $0.rect.midX, y: $0.rect.minY + $0.rect.height * 0.3) }
        var paint = MusclePaint(body: MuscleShapes.body(side), shapes: shapes, fills: colours, markers: markers,
                                picked: picked, bodyColour: MuscleShade.body, markerColour: MuscleShade.marker)
        guard motion.moving else { return paint }
        // Moving: per plate, the colour it eases from, when, and whether
        // it breathes or sinks.
        paint.from = shapes.map { p in p.muscle.map { MuscleShade.color(motion.from.tone($0)) } ?? MuscleShade.neutral }
        paint.delays = shapes.map { p in p.muscle.flatMap { motion.delays[$0] } ?? -1 }
        paint.breathes = shapes.map { p in p.muscle.map { motion.breathing.contains($0) } ?? false }
        paint.pressed = shapes.map { p in (p.muscle != nil) && (p.muscle == motion.pressed) }
        paint.markerDelays = spots.map { motion.delays[$0.muscle] ?? -1 }
        paint.start = motion.start
        paint.breathStart = motion.breathStart
        paint.pressAt = motion.pressAt
        paint.bareColour = MuscleShade.neutral
        return paint
    }

}

/// Which muscle a tap means. A plate under the finger wins (the topmost,
/// as drawn). Otherwise the nearest muscle's box within a tolerance that
/// grows as the figure shrinks, so forearms, calves and side delts on
/// Home's small figure still take a thumb. Inside two boxes at once (the
/// gap between plates), the smaller muscle wins, so a big box's corner
/// never swallows a small muscle beside it.
enum MuscleHit {
    /// Points of slack round each muscle: 12 on the big figure, 16 at Home's
    /// 176 pt, never over 20.
    static func tolerance(height: CGFloat) -> CGFloat {
        guard (height > 0) else { return 12 }
        return max(12, min(20, 16 * 176 / height))
    }

    /// The muscle at `loc` (view points) on one side drawn at `fit`.
    static func pick(_ loc: CGPoint, side: MuscleSide, fit: MuscleFit, height: CGFloat) -> Muscle? {
        let u = fit.unit(loc)
        if let m = MuscleShapes.shapes(side).last(where: { ($0.muscle != nil) && $0.path.contains(u) })?.muscle {
            return m
        }
        let boxes = MuscleShapes.boxes(side).map { (muscle: $0.muscle, rect: fit.rect($0.rect)) }
        return nearest(to: loc, boxes: boxes, within: tolerance(height: height))
    }

    /// The closest box within `tolerance` of `p`, all in one space. Ties
    /// (within half a point) go to the smaller box.
    static func nearest(to p: CGPoint, boxes: [(muscle: Muscle, rect: CGRect)], within tolerance: CGFloat) -> Muscle? {
        var best: Muscle?
        var bestDistance = CGFloat.infinity
        var bestArea = CGFloat.infinity
        for box in boxes {
            let r = box.rect
            let dx = max(r.minX - p.x, 0, p.x - r.maxX)
            let dy = max(r.minY - p.y, 0, p.y - r.maxY)
            let d = (dx * dx + dy * dy).squareRoot()
            guard (d <= tolerance) else { continue }
            let area = r.width * r.height
            let closer = d < bestDistance - 0.5
            let tie = (abs(d - bestDistance) <= 0.5) && (area < bestArea)
            if closer || tie {
                best = box.muscle
                bestDistance = d
                bestArea = area
            }
        }
        return best
    }
}

extension MuscleShapes {
    /// The sides a muscle has plates on: biceps front only, traps both.
    static func sides(of m: Muscle) -> [MuscleSide] {
        [MuscleSide.front, .back].filter { s in boxes(s).contains { $0.muscle == m } }
    }

    /// The side to show a muscle picked from a list: the one showing if the
    /// muscle is on it, else the other.
    static func side(showing m: Muscle, current: MuscleSide) -> MuscleSide {
        let on = sides(of: m)
        if on.contains(current) || on.isEmpty { return current }
        return on[0]
    }
}

/// The key under the map, in the order of the scale.
struct MuscleLegend: View {
    let mode: MuscleMode

    var body: some View {
        HStack(spacing: Space.g3) {
            if mode == .sets {
                item(MuscleShade.light, "Low")
                item(MuscleShade.moderate, "Building")
                item(MuscleShade.high, "Target")
                HStack(spacing: 4) {
                    OverTargetSwatch().frame(width: 12, height: 12)
                    Text("High 20+")
                }
            } else {
                item(MuscleShade.neutral, "Fresh")
                item(MuscleShade.recovering, "Recovering")
                item(MuscleShade.recent, "Recently worked")
            }
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(Sprint.muted)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("muscleLegend")
    }

    private func item(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 3).fill(c)
                .frame(width: 12, height: 12)
            Text(t)
        }
    }
}

/// The over-20 swatch: the target colour with the marker dot, as on
/// the map.
struct OverTargetSwatch: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 3)
            .fill(MuscleShade.high)
            .overlay {
                Circle()
                    .fill(MuscleShade.marker)
                    .frame(width: 4, height: 4)
            }
            .accessibilityHidden(true)
    }
}

// MARK: - Screen

/// Muscles: two headline numbers, one big figure you can turn around, the
/// key, and every muscle in a list (the way in without tapping the
/// figure). A tap on either opens the muscle's detail.
struct MusclesView: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var mode: MuscleMode = ProcessInfo.processInfo.arguments.contains("-muscleRecovery") ? .recovery : .sets
    @State private var window: MuscleWindow = .week
    @State private var side: MuscleSide = .front
    @State private var selected: Muscle?
    @State private var detail: Muscle?
    /// The flip: degrees about the upright axis, and whether the figure is
    /// drawn mirrored for the second half of the turn.
    @State private var turn: Double = 0
    @State private var mirrored = false
    @State private var turning = false
    /// The coach hint over the figure shows until the first muscle is
    /// picked, once per phone. The screenshot walk always shows it.
    @AppStorage("muscleMapHintSeen") private var hintSeen = false

    var body: some View {
        let logged = MuscleActivity.loggedSets(session: session)
        let summary = MuscleActivity.summary(of: logged, window: window)
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g4) {
                header
                controls

                headline(summary)

                figure(summary)

                MuscleLegend(mode: mode).frame(maxWidth: .infinity)

                if mode == .recovery {
                    Label("Estimated from your logged sets and time since. Not a measurement.", systemImage: "info.circle")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Sprint.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("recoveryNote")
                }

                if summary.hasHistory {
                    Text(line(summary)).tSub()
                        .fixedSize(horizontal: false, vertical: true)
                    list(summary)
                } else {
                    EmptyState(systemImage: "figure.strengthtraining.traditional", title: "No sets logged yet",
                               message: "Finish a workout and the muscles it worked fill in here.")
                }

                Text(mode == .sets
                     ? "A set counts once for the muscle it mainly works and half for each one that helps. Most lifters grow on 10 to 20 a week; past 20 gets a small marker, as more isn't always better."
                     : "A muscle reads as recently worked for the first half of its recovery time and recovering for the rest: about 24 hours after under 3 hard sets, 48 after 3 to 5, 72 after 6 or more. Apple Health doesn't measure muscle recovery.")
                    .tCap()
                    .fixedSize(horizontal: false, vertical: true)
            }
            .sprintScreen()
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .background(Sprint.bg)
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $detail) { m in
            MuscleDetailSheet(muscle: m, summary: summary,
                              lines: MuscleActivity.lifts(for: m, in: logged, now: summary.now, days: window.days))
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Space.g1) {
            HStack(spacing: Space.g2) {
                Text(mode == .sets ? "Last \(window.title) · hard sets" : "Right now · recovery").tCap()
                if mode == .recovery { StateTag(text: "Estimate") }
            }
            Text("Muscles").font(.display(40, .black)).textCase(.uppercase)
                .accessibilityAddTraits(.isHeader)
        }
    }

    /// Every control in sight: what the colours mean (Trained or Recovery)
    /// as the kit's segmented track, and, for Trained, the window as two
    /// chips, never a hidden menu. Each segment is `pane-Trained` /
    /// `pane-Recovery`, the names the screenshot walk taps.
    private var controls: some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            SegmentedTrack(options: MuscleMode.allCases, selected: mode,
                           title: { $0.rawValue }, identifier: { "pane-\($0.rawValue)" },
                           label: "View") { m in
                mode = m
            }
            .accessibilityIdentifier("muscleMode")

            if mode == .sets {
                HStack(spacing: Space.g2) {
                    Caps(text: "Window")
                    ForEach(MuscleWindow.allCases) { w in
                        windowChip(w)
                    }
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("muscleWindow")
            }
        }
    }

    /// Two big numbers over the figure, from the log.
    private func headline(_ s: MuscleSummary) -> some View {
        let stats: [(String, String)]
        if mode == .sets {
            let trained = Muscle.allCases.filter { s.sets($0) >= 0.25 }.count
            let span = window == .week ? "this week" : "in 4 weeks"
            stats = [("\(trained)", "Muscle groups\ntrained \(span)"), ("\(s.hardSets)", "Hard sets\n\(span)")]
        } else {
            let fresh = Muscle.allCases.filter { s.state($0) == .fresh }.count
            let days = s.lastWorkout.map { "\(MuscleActivity.daysSince($0, now: s.now))" } ?? "–"
            stats = [("\(fresh)", "Fresh muscle\ngroups"), (days, "Days since your\nlast workout")]
        }
        return HStack(alignment: .top, spacing: Space.g4) {
            ForEach(stats.indices, id: \.self) { i in
                VStack(spacing: 2) {
                    Text(stats[i].0)
                        .bigNumber(44, .black)
                        .foregroundStyle(.white)
                    Text(stats[i].1)
                        .font(.caption.weight(.bold))
                        .textCase(.uppercase)
                        .tracking(0.6)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(Sprint.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
            }
        }
        // The numbers roll when the view or the window changes.
        .animation(still ? nil : Motion.settle, value: mode)
        .animation(still ? nil : Motion.settle, value: window)
        .accessibilityIdentifier("muscleHeadline")
    }

    private var still: Bool { reduceMotion || Motion.uiTesting }

    /// A window chip: the kit's chip, grey at rest, white when picked (a
    /// state, not an action, so never the primary). 44 pt to tap.
    private func windowChip(_ w: MuscleWindow) -> some View {
        Chip(title: w.title, selected: window == w, small: true) {
            guard window != w else { return }
            Feel.selection()
            Motion.perform(Motion.settle, reduceMotion: reduceMotion) { window = w }
        }
        .accessibilityIdentifier("muscleWindow-\(w.days)")
    }

    private var showsHint: Bool { Motion.uiTesting || !hintSeen }

    /// The figure, as big as fits (about 60% of the screen's height), with
    /// every way to use it in sight: "Tap any muscle" until you have, which
    /// side this is, a labelled flip button, and the other side as a small
    /// figure in the corner that flips to it. A horizontal swipe flips too.
    private func figure(_ s: MuscleSummary) -> some View {
        let other: MuscleSide = side == .front ? .back : .front
        return ZStack {
            MuscleMapView(mode: mode, week: s.week, selected: $selected, sides: [side],
                          averaged: window == .month, onPick: { m in open(m) }, fresh: s.trainedToday)
                .scaleEffect(x: mirrored ? -1 : 1, y: 1)
                .rotation3DEffect(.degrees(turn), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
                .frame(maxWidth: .infinity)
                .padding(.vertical, Space.g6)
                .simultaneousGesture(
                    DragGesture(minimumDistance: 30)
                        .onEnded { v in
                            let w = v.translation.width
                            if (abs(w) > 60), (abs(w) > abs(v.translation.height) * 1.5) { flip(w > 0 ? 1 : -1) }
                        }
                )

            VStack {
                HStack(alignment: .top) {
                    if showsHint {
                        Label("Tap any muscle", systemImage: "hand.tap.fill")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(Color.black)
                            .padding(.horizontal, Space.g3)
                            .frame(minHeight: 32)
                            .background(Color.white, in: .capsule)
                            .allowsHitTesting(false)
                            .transition(.opacity)
                            .accessibilityIdentifier("muscleHint")
                    }
                    Spacer(minLength: Space.g2)
                    Caps(text: side == .front ? "Front" : "Back")
                        .padding(.top, Space.g2)
                        .accessibilityHidden(true)
                }
                Spacer(minLength: 0)
                HStack(alignment: .bottom) {
                    Button { flip(1) } label: {
                        Label(other == .back ? "Show back" : "Show front", systemImage: "arrow.triangle.2.circlepath")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, Space.g4)
                            .frame(minHeight: 44)
                            .background(Sprint.s2, in: .capsule)
                            .contentShape(.capsule)
                    }
                    .pressFeel()
                    .accessibilityLabel(side == .front ? "Show the back" : "Show the front")
                    .accessibilityIdentifier("muscleFlip")
                    Spacer(minLength: Space.g2)
                    // The other side, small: a second way to flip, and a
                    // reminder that there is one.
                    Button { flip(1) } label: {
                        VStack(spacing: 2) {
                            MuscleMapView(mode: mode, week: s.week, selected: .constant(selected), interactive: false,
                                          sides: [other], averaged: window == .month, identifier: "muscleThumb")
                                .frame(width: 40, height: 76)
                            Caps(text: other == .front ? "Front" : "Back")
                        }
                        .padding(6)
                        .background(Sprint.s1, in: .rect(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Sprint.stroke, lineWidth: 1))
                        .contentShape(.rect)
                    }
                    .pressFeel()
                    .accessibilityHidden(true)
                }
            }
        }
        .containerRelativeFrame(.vertical) { length, _ in min(600, max(420, length * 0.62)) }
    }

    /// Turns the figure around: a half turn about its upright axis, toward
    /// `direction` (1 rightward, -1 leftward). The side changes edge-on, at
    /// 90 degrees, and the second half is drawn mirrored so it reads the
    /// right way round at 180. Reduce Motion gets a short plain fade.
    private func flip(_ direction: Double) {
        guard !turning else { return }
        Feel.selection()
        let next: MuscleSide = side == .front ? .back : .front
        if Motion.uiTesting {
            side = next
            return
        }
        if reduceMotion {
            withAnimation(Motion.fade) { side = next }
            return
        }
        turning = true
        // The two-part flip keeps its own eases: in to edge-on, out to the
        // far side. A spring would overshoot past 90 and show the wrong side.
        withAnimation(.easeIn(duration: 0.15), completionCriteria: .logicallyComplete) {
            turn = 90 * direction
        } completion: {
            var jump = Transaction()
            jump.disablesAnimations = true
            withTransaction(jump) {
                side = next
                mirrored = true
            }
            withAnimation(.easeOut(duration: 0.2), completionCriteria: .logicallyComplete) {
                turn = 180 * direction
            } completion: {
                var reset = Transaction()
                reset.disablesAnimations = true
                withTransaction(reset) {
                    turn = 0
                    mirrored = false
                }
                turning = false
            }
        }
    }

    /// Opens a muscle's detail just after the press on its plates lands.
    private func open(_ m: Muscle) {
        if !hintSeen, !Motion.uiTesting {
            Motion.perform(Motion.fade, reduceMotion: reduceMotion) { hintSeen = true }
        }
        if still {
            detail = m
            return
        }
        Task {
            try? await Task.sleep(for: .milliseconds(120))
            detail = m
        }
    }

    /// The plain line under the map: the top three, or what's still
    /// recovering.
    private func line(_ s: MuscleSummary) -> String {
        if mode == .sets {
            let top = Muscle.allCases.filter { s.sets($0) >= 0.25 }.sorted { s.sets($0) > s.sets($1) }.prefix(3)
            guard !top.isEmpty else { return "No sets in the last \(window.title)." }
            let list = top.map { "\($0.name) \(MuscleShade.setsText(s.sets($0)))" }.joined(separator: " · ")
            return (window == .month ? "Most a week: " : "Most: ") + list
        }
        let busy = Muscle.allCases.filter { s.state($0) != .fresh }
        guard !busy.isEmpty else { return "Everything is fresh." }
        let recent = busy.filter { s.state($0) == .recent }.map(\.name)
        let rec = busy.filter { s.state($0) == .recovering }.map(\.name)
        var parts: [String] = []
        if !recent.isEmpty { parts.append("Recently worked: " + recent.joined(separator: ", ")) }
        if !rec.isEmpty { parts.append("Recovering: " + rec.joined(separator: ", ")) }
        return parts.joined(separator: ". ") + "."
    }

    private func sorted(_ s: MuscleSummary) -> [Muscle] {
        let order = Muscle.allCases
        if mode == .sets {
            return order.sorted { a, b in
                s.sets(a) == s.sets(b) ? order.firstIndex(of: a)! < order.firstIndex(of: b)! : s.sets(a) > s.sets(b)
            }
        }
        return order.sorted { a, b in
            if s.state(a) != s.state(b) { return s.state(a) > s.state(b) }
            let da = s.lastTrained[a] ?? .distantPast, db = s.lastTrained[b] ?? .distantPast
            return da == db ? order.firstIndex(of: a)! < order.firstIndex(of: b)! : da > db
        }
    }

    private func list(_ s: MuscleSummary) -> some View {
        let muscles = sorted(s)
        return VStack(spacing: 0) {
            ForEach(Array(muscles.enumerated()), id: \.element.id) { i, m in
                Button {
                    selected = m
                    // The figure turns to the muscle's side, so closing the
                    // sheet shows it outlined.
                    let target = MuscleShapes.side(showing: m, current: side)
                    if target != side {
                        var jump = Transaction()
                        jump.disablesAnimations = true
                        withTransaction(jump) { side = target }
                    }
                    detail = m
                } label: {
                    Row(divider: i < muscles.count - 1) {
                        HStack(spacing: Space.g3) {
                            swatch(m, s)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(m.name).tTitle()
                                Text(sub(m, s)).tSub().lineLimit(1)
                            }
                        }
                    } trailing: {
                        HStack(spacing: Space.g2) {
                            Text(value(m, s))
                                .font(mode == .sets ? Font.numeralStat : Font.footnote.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(.white)
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(Sprint.faint)
                        }
                    }
                }
                .pressFeel()
                .accessibilityLabel(m.name)
                .accessibilityValue(spokenValue(m, s))
                .accessibilityHint("Shows its sets and exercises")
                .accessibilityIdentifier("muscleRow-\(m.rawValue)")
            }
        }
    }

    private func swatch(_ m: Muscle, _ s: MuscleSummary) -> some View {
        let tone = mode == .sets ? MuscleShade.tone(sets: s.sets(m)) : MuscleShade.tone(s.state(m))
        let over = mode == .sets && s.sets(m) > MuscleShade.highVolume
        return ZStack {
            if over {
                OverTargetSwatch()
            } else {
                RoundedRectangle(cornerRadius: 3).fill(MuscleShade.color(tone))
            }
        }
        .frame(width: 12, height: 12)
        .accessibilityHidden(true)
    }

    private func value(_ m: Muscle, _ s: MuscleSummary) -> String {
        mode == .sets ? MuscleShade.setsText(s.sets(m)) : s.state(m).title
    }

    private func sub(_ m: Muscle, _ s: MuscleSummary) -> String {
        if mode == .sets {
            let v = s.sets(m)
            return v > MuscleShade.highVolume ? "Very high volume" : (window == .month ? "sets a week, on average" : MuscleShade.setsLine(v))
        }
        guard let last = s.lastTrained[m] else { return "Not trained yet" }
        return "Last trained " + MuscleDates.ago(last, now: s.now)
    }

    private func spokenValue(_ m: Muscle, _ s: MuscleSummary) -> String {
        if mode == .sets {
            let n = MuscleShade.setsText(s.sets(m))
            return (window == .month ? "\(n) hard sets a week. " : "\(n) hard sets. ") + MuscleShade.setsLine(s.sets(m))
        }
        return "\(s.state(m).title), estimate. \(sub(m, s))."
    }
}

/// "today", "yesterday", "3 days ago", or a date.
enum MuscleDates {
    static func ago(_ d: Date, now: Date) -> String {
        let days = MuscleActivity.daysSince(d, now: now)
        if days <= 0 { return "today" }
        if days == 1 { return "yesterday" }
        if days < 14 { return "\(days) days ago" }
        return d.formatted(.dateTime.month(.abbreviated).day())
    }
}

// MARK: - Detail

/// A muscle's sheet, an object sheet (design-system.md §3): the muscle in a
/// 56 tile, its name in the display face, the window as a tag and the ×;
/// then the sets and last-trained stats, the recovery estimate, and every
/// lift that worked it with its sets, on boards.
struct MuscleDetailSheet: View {
    let muscle: Muscle
    let summary: MuscleSummary
    let lines: [MuscleActivity.LiftLine]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g4) {
                header
                stats
                VStack(alignment: .leading, spacing: Space.g1) {
                    Text(MuscleShade.setsLine(summary.sets(muscle))).tTitle()
                    Label(recoveryLine, systemImage: summary.state(muscle) == .fresh ? "checkmark.circle" : "clock")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Sprint.muted)
                }
                if lines.isEmpty {
                    Text("No sets worked \(muscle.name.lowercased()) in the last \(summary.window.title).").tSub()
                } else {
                    exercises
                }
            }
            .padding(.horizontal, Space.gutter)
            .padding(.top, Space.g4)
            .padding(.bottom, Space.g6)
        }
        .scrollIndicators(.hidden)
        .bruutSheet([.medium, .large])
        .accessibilityIdentifier("muscleDetail")
    }

    /// The object header: the muscle outlined on its side of the figure in
    /// a 56 tile, the name, the window tag, and the ×.
    private var header: some View {
        HStack(alignment: .top, spacing: Space.g3) {
            tile
            VStack(alignment: .leading, spacing: 6) {
                Text(muscle.name)
                    .font(.displayScreen)
                    .textCase(.uppercase)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                StateTag(text: "Last \(summary.window.title)")
            }
            Spacer(minLength: Space.g2)
            CloseButton { dismiss() }
        }
    }

    private var tile: some View {
        let side = MuscleShapes.side(showing: muscle, current: .front)
        let height: CGFloat = 48
        return ZStack {
            RoundedRectangle(cornerRadius: 56 * 0.28, style: .continuous).fill(Sprint.s2)
            MuscleMapView(mode: .sets, week: summary.week, selected: .constant(Optional(muscle)), interactive: false,
                          sides: [side], averaged: summary.window == .month, identifier: "muscleDetailFigure")
                .frame(width: (height * CGFloat(MuscleArt.aspect)).rounded(.up), height: height)
        }
        .frame(width: 56, height: 56)
        .accessibilityHidden(true)
    }

    /// The two numbers, a centred stat grid on one board.
    private var stats: some View {
        HStack(spacing: 0) {
            StatCell(label: summary.window == .month ? "Sets a week" : "Hard sets",
                     value: MuscleShade.setsText(summary.sets(muscle)), valueSize: 30)
                .accessibilityElement(children: .combine)
            Rectangle().fill(BoardPalette.rule).frame(width: 0.5)
                .accessibilityHidden(true)
            StatCell(label: "Last trained", value: lastTrained, valueSize: 30)
                .accessibilityElement(children: .combine)
        }
        .fixedSize(horizontal: false, vertical: true)
        .boardCard()
    }

    /// Every lift that worked the muscle, one row each.
    private var exercises: some View {
        Board("Exercises") {
            Text("\(lines.count)").boardTag(14).foregroundStyle(Sprint.muted)
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(lines) { line in
                    liftRow(line, last: line.id == lines.last?.id)
                }
            }
        }
    }

    private var lastTrained: String {
        guard let d = summary.lastTrained[muscle] else { return "Never" }
        let s = MuscleDates.ago(d, now: summary.now)
        return s.prefix(1).uppercased() + s.dropFirst()
    }

    private var recoveryLine: String {
        let state = summary.state(muscle)
        guard (state != .fresh), let fresh = summary.freshAt[muscle] else {
            return "Fresh (estimate, not a measurement)."
        }
        let hours = max(1, Int((fresh.timeIntervalSince(summary.now) / 3600).rounded()))
        return "\(state.title): fresh in about \(hours) h (estimate, not a measurement)."
    }

    private func liftRow(_ line: MuscleActivity.LiftLine, last: Bool) -> some View {
        let lift = LiftKit.lift(named: line.lift)
        return VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text(line.lift).tTitle()
                Spacer(minLength: Space.g2)
                Text("\(line.sets.count) \(line.sets.count == 1 ? "set" : "sets")")
                    .font(.subheadline.weight(.semibold)).monospacedDigit()
            }
            Text(line.primary ? "Main muscle · each set counts 1" : "Helps · each set counts half").tCap()
            Text(LiftKit.recent(line.sets, lift: lift)).tSub()
                .fixedSize(horizontal: false, vertical: true)
            if let v = LiftKit.volume(line.sets, lift: lift) {
                Text(v).tSub()
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, Space.g3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) {
            if !last { BoardRule().padding(.leading, 14) }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Sets and volume written the way the logger writes them, using the
/// library lift's kit (per-hand weights for a dumbbell pair).
enum LiftKit {
    static func lift(named name: String) -> Lift? {
        var key = name
        if key.hasSuffix(", volume") { key = String(key.dropLast(", volume".count)) }
        return ExerciseLibrary.named(key).map { Lift.fresh($0) }
    }

    /// The newest workout's sets: "Mon, Nov 30: 80 lb each × 10, 10, 8".
    static func recent(_ sets: [LoggedSet], lift: Lift?) -> String {
        guard let newest = sets.map(\.date).max() else { return "" }
        let session = sets.filter { $0.date == newest }.sorted { $0.position < $1.position }
        let day = Day.header(newest)
        let reps = session.map { s in s.repsRight.map { "\(s.reps)/\($0)" } ?? "\(s.reps)" }
        let weights = Set(session.map(\.weight))
        if let lift, (weights.count == 1), let w = weights.first {
            return "\(day): \(lift.weightText(w)) × \(reps.joined(separator: ", "))"
        }
        let unit = lift.map { $0.weightHeader.lowercased() } ?? "lb"
        let list = zip(session, reps).map { "\($0.0.weight)×\($0.1)" }.joined(separator: ", ")
        return "\(day): \(list)\(unit.isEmpty ? "" : " " + unit)"
    }

    /// Weight moved in the window, when it means something: loaded lifts
    /// only, counting both hands of a dumbbell pair.
    static func volume(_ sets: [LoggedSet], lift: Lift?) -> String? {
        guard let lift, ![Equipment.bodyweight, .weighted, .assisted].contains(lift.equipment) else { return nil }
        var total = 0
        for s in sets {
            var e = SetEntry(weight: s.weight, reps: s.reps, prevWeight: 0, prevReps: 0)
            e.repsRight = s.repsRight
            total += lift.volume(of: e)
        }
        guard total > 0 else { return nil }
        return "\(total.grouped) lb moved" + (lift.isPair ? ", both hands counted" : "")
    }
}

// MARK: - Home card

/// Home's muscle card, in the board language: "Muscles this week" over the
/// front and the back side by side, coloured by this week's hard sets from
/// your log and big enough to read. Tap a muscle right on the card and it
/// is outlined, with its sets beside the figure; tap it again, or Details,
/// for its sheet. The header ("Open map") opens the Muscles screen, which
/// zooms out of the card. With no sets logged the plates are bare and the
/// panel says what fills them.
struct MusclesTile: View {
    var open: () -> Void
    @Environment(WorkoutSession.self) private var session
    @Environment(\.zoomNamespace) private var zoom
    @State private var selected: Muscle?
    /// The muscle the last tap picked, so a second tap on it opens its sheet.
    @State private var previous: Muscle?
    @State private var detail: Muscle?

    /// Each figure's height on the card: 176 pt, so the small muscles take
    /// a thumb (with MuscleHit's slack) and the colours read at a glance.
    static let figureHeight: CGFloat = 176

    var body: some View {
        let logged = MuscleActivity.loggedSets(session: session)
        let summary = MuscleActivity.summary(of: logged)
        let figureWidth: CGFloat = (Self.figureHeight * CGFloat(MuscleArt.aspect)).rounded(.up)
        VStack(spacing: 0) {
            Button(action: open) {
                BoardHeader {
                    Text("Muscles this week").boardTag()
                } trailing: {
                    HStack(spacing: 4) {
                        Text("Open map")
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold))
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.white)
                }
                .contentShape(.rect)
            }
            .pressFeel()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken(summary))
            .accessibilityHint("Opens the muscle map")
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("musclesCard")

            HStack(alignment: .top, spacing: Space.g3) {
                MuscleMapView(mode: .sets, week: summary.week, selected: $selected, interactive: true,
                              onPick: { m in pick(m) }, fresh: summary.trainedToday, identifier: "homeMuscleMap")
                    .frame(width: figureWidth * 2 + Space.g4, height: Self.figureHeight)
                panel(summary)
                    .frame(maxWidth: .infinity, minHeight: Self.figureHeight, alignment: .topLeading)
            }
            .padding(.horizontal, 14)
            .padding(.top, Space.g3)

            MuscleLegend(mode: .sets)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.top, Space.g3)
                .padding(.bottom, 14)
        }
        .boardCard()
        .zoomSource(ZoomID.muscles, in: zoom, cornerRadius: Radius.card)
        .accessibilityElement(children: .contain)
        .sheet(item: $detail) { m in
            MuscleDetailSheet(muscle: m, summary: summary,
                              lines: MuscleActivity.lifts(for: m, in: logged, now: summary.now, days: summary.window.days))
        }
    }

    /// A tap on the figure picks the muscle; the same muscle twice opens it.
    private func pick(_ m: Muscle) {
        if previous == m { detail = m }
        previous = m
    }

    /// Beside the figure: the picked muscle's week, or what the figure says
    /// at a glance and how to use it.
    @ViewBuilder
    private func panel(_ s: MuscleSummary) -> some View {
        if let m = selected {
            let sets: Double = s.sets(m)
            VStack(alignment: .leading, spacing: 3) {
                Text(m.name).boardTag(18)
                    .minimumScaleFactor(0.7)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(MuscleShade.setsText(sets))
                        .font(.numeral(44, .black))
                        .foregroundStyle(Color.white)
                        .contentTransition(.numericText())
                    Caps(text: "Hard sets")
                }
                Text(Self.verdict(sets))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.white.opacity(0.88))
                    .fixedSize(horizontal: false, vertical: true)
                Text(s.lastTrained[m].map { "Last trained " + MuscleDates.ago($0, now: s.now) } ?? "Not trained yet")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Sprint.muted)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: Space.g2)
                Button { detail = m } label: {
                    HStack(spacing: 4) {
                        Text("Details")
                        Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold))
                    }
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, Space.g3)
                    .frame(minHeight: 34)
                    .background(Sprint.s2, in: .capsule)
                    .hitArea44()
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(m.name) details")
                .accessibilityHint("Shows its sets and exercises")
                .accessibilityIdentifier("homeMuscleDetail")
            }
            .accessibilityElement(children: .contain)
        } else if s.hasHistory {
            let top = Muscle.allCases.filter { s.sets($0) >= 0.25 }.sorted { s.sets($0) > s.sets($1) }.prefix(2)
            let behind = Self.behind(s)
            VStack(alignment: .leading, spacing: 6) {
                tapHint
                    .padding(.bottom, 4)
                if !top.isEmpty {
                    Caps(text: "Most")
                    ForEach(Array(top)) { m in line(m.name, MuscleShade.setsText(s.sets(m)), of: nil) }
                }
                if !behind.isEmpty {
                    Caps(text: "Furthest behind").padding(.top, 4)
                    ForEach(behind) { m in line(m.name, MuscleShade.setsText(s.sets(m)), of: "/10") }
                }
            }
            .accessibilityElement(children: .combine)
        } else {
            VStack(alignment: .leading, spacing: Space.g2) {
                Text("Log a workout and the muscles it works fill in here.")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.white.opacity(0.88))
                    .fixedSize(horizontal: false, vertical: true)
                tapHint
            }
            .accessibilityElement(children: .combine)
        }
    }

    /// The card's affordance: says out loud that the figure is touchable.
    private var tapHint: some View {
        HStack(spacing: 6) {
            Image(systemName: "hand.tap.fill").font(.system(size: 12, weight: .bold))
            Text("Tap a muscle")
        }
        .font(.footnote.weight(.bold))
        .foregroundStyle(Color.white)
        .accessibilityHidden(true)
    }

    private func line(_ name: String, _ value: String, of: String?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(name).font(.caption.weight(.semibold)).foregroundStyle(Color.white)
                .lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 2)
            Text(value).font(.numeral(18))
            if let of { Text(of).font(.caption2.weight(.semibold)).foregroundStyle(Sprint.muted) }
        }
    }

    /// The short verdict beside the number, from the same scale as the map.
    static func verdict(_ sets: Double) -> String {
        if sets > MuscleShade.highVolume { return "Very high, over 20" }
        if sets >= 10 { return "On target, 10 to 20" }
        if sets >= 5 { return "Building, 5 to 9" }
        if sets >= 0.25 { return "Low, under 5" }
        return "Not trained this week"
    }

    /// The two big groups with the fewest sets, if any is under 10.
    static func behind(_ s: MuscleSummary) -> [Muscle] {
        let order = Muscle.major
        let short = order.filter { s.sets($0) < 10 }
        return Array(short.sorted { a, b in
            s.sets(a) == s.sets(b) ? order.firstIndex(of: a)! < order.firstIndex(of: b)! : s.sets(a) < s.sets(b)
        }.prefix(2))
    }

    private func spoken(_ s: MuscleSummary) -> String {
        guard s.hasHistory else { return "Muscles this week. Nothing logged yet. Open map." }
        let top = Muscle.allCases.filter { s.sets($0) >= 0.25 }.sorted { s.sets($0) > s.sets($1) }.prefix(2)
        var parts = ["Muscles this week"]
        if !top.isEmpty {
            parts.append("Most trained: " + top.map { "\($0.name) \(MuscleShade.setsText(s.sets($0)))" }.joined(separator: ", "))
        }
        let behind = Self.behind(s)
        if !behind.isEmpty {
            parts.append("Furthest behind: " + behind.map { "\($0.name), \(MuscleShade.setsText(s.sets($0))) of 10 sets" }.joined(separator: "; "))
        }
        return parts.joined(separator: ". ") + ". Open map."
    }
}
