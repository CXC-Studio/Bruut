import SwiftUI

// The muscle map (brief section 5). A stylised figure in flat plates from
// MuscleArt (drawn in ios/Scripts/muscle-map): a slate body, each muscle
// group as one or a few plates filled by its state, and gaps in the body's
// colour between plates. A 2 pt white outline marks the muscle you picked.
// No shading, blur, glow or looping animation.
//
// Two views that are never the same measurement:
// - Trained: weighted hard sets per muscle from your logged sets, on one
//   coral ramp. Over 20 a week keeps the target colour and gets one small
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

    static func shapes(_ side: MuscleSide) -> [MuscleShape] { side == .front ? front : back }
    /// The silhouette first, then the head.
    static func body(_ side: MuscleSide) -> [Path] { side == .front ? frontBody : backBody }
    static func boxes(_ side: MuscleSide) -> [MuscleBox] { side == .front ? frontBoxes : backBoxes }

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

    // The trained ramp, designed in OKLCH so each step is clearly apart
    // (OKLab distance 0.12 to 0.22) and none turns brown: muted rose for a
    // little, pink while building, coral at the target.
    /// Under 5 sets: #B36F84.
    static let light = Color(red: 0.702, green: 0.435, blue: 0.518)
    /// 5 to 9: #F39C9E.
    static let moderate = Color(red: 0.953, green: 0.612, blue: 0.620)
    /// 10 or more: coral, the target.
    static let high = Color(red: 1.0, green: 0.42, blue: 0.29)
    /// The marker dot on a muscle over 20 sets: #FFF4EF.
    static let marker = Color(red: 1.0, green: 0.957, blue: 0.937)

    // Recovery: the status scale (neutral, pale amber, amber), never coral
    // or red, and no olive or brown step. Fresh is the neutral plate.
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

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let fills = week.fills(mode)
        HStack(spacing: sides.count > 1 ? Space.g4 : 0) {
            ForEach(sides, id: \.self) { side in
                ZStack {
                    BodyFigure(side: side, fills: fills, selected: selected, interactive: interactive,
                               spoken: spoken, onTap: tap)
                        .id(fills)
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
        .accessibilityIdentifier("muscleMap")
    }

    /// Fills cross-fade briefly when the data or the mode changes. UI tests
    /// get no animation; Reduce Motion keeps a shorter plain fade, as Rise
    /// does.
    private var fade: Animation? {
        if Motion.uiTesting { return nil }
        return .easeInOut(duration: reduceMotion ? 0.2 : 0.3)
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

    private func tap(_ m: Muscle) {
        Feel.selection()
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

    func draw(_ ctx: inout GraphicsContext, size: CGSize) {
        let fit = MuscleFit(size)
        let s = fit.scale
        ctx.translateBy(x: fit.dx, y: fit.dy)
        ctx.scaleBy(x: s, y: s)
        for b in body {
            ctx.fill(b, with: .color(bodyColour))
        }
        // The gap between plates: 0.51% of the figure's height (1.7 pt at
        // 330 pt), never under 0.6 pt.
        let gapWidth = max(0.0051, 0.6 / s)
        let gap = StrokeStyle(lineWidth: gapWidth, lineJoin: .round)
        let silhouette = body.first ?? Path()
        let plates = shapes
        let colours = fills
        let bodyFill = bodyColour
        ctx.drawLayer { layer in
            layer.clip(to: silhouette)
            for i in plates.indices {
                let p = plates[i].path
                layer.fill(p, with: .color(colours[i]))
                // Drawn with each plate, so a later plate that overlaps an
                // earlier one hides its edge.
                layer.stroke(p, with: .color(bodyFill), style: gap)
            }
        }
        // Over 20: a small light dot with a rim in the body colour, 3.2 pt
        // across at 330 pt and never smaller.
        let radius = max(0.0072, 1.6 / s)
        let rim = StrokeStyle(lineWidth: max(0.0028, 0.8 / s))
        for c in markers {
            let dot = Path(ellipseIn: CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2))
            ctx.fill(dot, with: .color(markerColour))
            ctx.stroke(dot, with: .color(bodyColour), style: rim)
        }
        let edge = StrokeStyle(lineWidth: 2 / s, lineJoin: .round)
        for i in shapes.indices where picked[i] {
            ctx.stroke(shapes[i].path, with: .color(.white), style: edge)
        }
    }
}

/// One side of the body in a Canvas, with taps hit-tested against the
/// plates and one VoiceOver element per muscle.
private struct BodyFigure: View {
    let side: MuscleSide
    let fills: MuscleFills
    let selected: Muscle?
    let interactive: Bool
    let spoken: (Muscle) -> String
    let onTap: (Muscle) -> Void

    var body: some View {
        let paint = makePaint()
        GeometryReader { geo in
            let fit = MuscleFit(geo.size)
            Canvas { ctx, size in
                paint.draw(&ctx, size: size)
            }
            .contentShape(.rect)
            .onTapGesture(coordinateSpace: .local) { loc in
                guard interactive, let m = hit(loc, fit: fit) else { return }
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
        var largest: [String: CGRect] = [:]
        let middle = CGFloat(MuscleArt.aspect) / 2
        for p in shapes {
            if let m = p.muscle {
                colours.append(MuscleShade.color(fills.tone(m)))
                picked.append(m == selected)
                if fills.overTarget.contains(m) {
                    let r = p.path.boundingRect
                    let key = m.rawValue + (r.midX < middle ? "-l" : "-r")
                    let bigger = largest[key].map { (r.width * r.height) > ($0.width * $0.height) } ?? true
                    if bigger { largest[key] = r }
                }
            } else {
                colours.append(MuscleShade.neutral)
                picked.append(false)
            }
        }
        let markers = largest.values.map { CGPoint(x: $0.midX, y: $0.minY + $0.height * 0.3) }
        return MusclePaint(body: MuscleShapes.body(side), shapes: shapes, fills: colours, markers: markers,
                           picked: picked, bodyColour: MuscleShade.body, markerColour: MuscleShade.marker)
    }

    /// The muscle under the finger, or the nearest within a few points: the
    /// small ones are easy to miss.
    private func hit(_ loc: CGPoint, fit: MuscleFit) -> Muscle? {
        let u = fit.unit(loc)
        if let m = MuscleShapes.shapes(side).last(where: { ($0.muscle != nil) && $0.path.contains(u) })?.muscle {
            return m
        }
        var best: Muscle?
        var bestDistance: CGFloat = 12
        for box in MuscleShapes.boxes(side) {
            let r = fit.rect(box.rect)
            let dx = max(r.minX - loc.x, 0, loc.x - r.maxX)
            let dy = max(r.minY - loc.y, 0, loc.y - r.maxY)
            let d = (dx * dx + dy * dy).squareRoot()
            if d < bestDistance {
                bestDistance = d
                best = box.muscle
            }
        }
        return best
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

    var body: some View {
        let logged = MuscleActivity.loggedSets(session: session)
        let summary = MuscleActivity.summary(of: logged, window: window)
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g4) {
                header
                Picker("View", selection: $mode) {
                    ForEach(MuscleMode.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("muscleMode")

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
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: Space.g1) {
                HStack(spacing: Space.g2) {
                    Text(mode == .sets ? "Last \(window.title) · hard sets" : "Right now · recovery").tCap()
                    if mode == .recovery { Tag(text: "Estimate", tint: Sprint.amber) }
                }
                Text("Muscles").font(.display(40, .black)).textCase(.uppercase)
            }
            Spacer(minLength: Space.g2)
            if mode == .sets {
                Menu {
                    Picker("Window", selection: $window) {
                        ForEach(MuscleWindow.allCases) { Text($0.title).tag($0) }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(window.title)
                        Image(systemName: "chevron.down").font(.caption2.weight(.bold))
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, Space.g3)
                    .frame(minHeight: 32)
                    .background(Sprint.s2, in: .capsule)
                    .hitArea44()
                }
                .accessibilityLabel("Window, \(window.title)")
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
                        .font(.display(44, .black)).monospacedDigit()
                        .foregroundStyle(.white)
                        .contentTransition(.numericText())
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
        .accessibilityIdentifier("muscleHeadline")
    }

    /// The figure, as big as fits (about 60% of the screen's height), with
    /// the flip control. A horizontal swipe on it flips too.
    private func figure(_ s: MuscleSummary) -> some View {
        ZStack(alignment: .bottomLeading) {
            MuscleMapView(mode: mode, week: s.week, selected: $selected, sides: [side],
                          averaged: window == .month) { m in detail = m }
                .frame(maxWidth: .infinity)
                .simultaneousGesture(
                    DragGesture(minimumDistance: 30)
                        .onEnded { v in
                            let w = v.translation.width
                            if (abs(w) > 60), (abs(w) > abs(v.translation.height) * 1.5) { flip() }
                        }
                )
            Button(action: flip) {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .background(Sprint.s2, in: .circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(side == .front ? "Show the back" : "Show the front")
            .accessibilityIdentifier("muscleFlip")
            Caps(text: side == .front ? "Front" : "Back")
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.bottom, Space.g2)
                .accessibilityHidden(true)
        }
        .containerRelativeFrame(.vertical) { length, _ in min(560, max(380, length * 0.6)) }
    }

    private func flip() {
        Feel.selection()
        let next: MuscleSide = side == .front ? .back : .front
        if Motion.uiTesting {
            side = next
        } else {
            withAnimation(.easeInOut(duration: reduceMotion ? 0.2 : 0.3)) { side = next }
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
                                .font(mode == .sets ? Font.display(20, .heavy) : Font.footnote.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(.white)
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(Sprint.faint)
                        }
                    }
                }
                .buttonStyle(.plain)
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

/// A muscle's sheet: sets in the window, when it was last trained, the
/// recovery estimate, and every lift that worked it with its sets.
struct MuscleDetailSheet: View {
    let muscle: Muscle
    let summary: MuscleSummary
    let lines: [MuscleActivity.LiftLine]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g4) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Last \(summary.window.title)").tCap()
                        Text(muscle.name).tL()
                    }
                    Spacer()
                    CloseButton { dismiss() }
                }
                HeroStatTray(stats: [
                    (MuscleShade.setsText(summary.sets(muscle)), summary.window == .month ? "Sets a week" : "Hard sets"),
                    (lastTrained, "Last trained"),
                ])
                VStack(alignment: .leading, spacing: Space.g1) {
                    Text(MuscleShade.setsLine(summary.sets(muscle))).tTitle()
                    Label(recoveryLine, systemImage: summary.state(muscle) == .fresh ? "checkmark.circle" : "clock")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Sprint.muted)
                }
                if lines.isEmpty {
                    Text("No sets worked \(muscle.name.lowercased()) in the last \(summary.window.title).").tSub()
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        Caps(text: "Exercises")
                            .padding(.bottom, Space.g1)
                        ForEach(lines) { line in
                            liftRow(line, last: line.id == lines.last?.id)
                        }
                    }
                }
            }
            .padding(Space.g4)
        }
        .scrollIndicators(.hidden)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .accessibilityIdentifier("muscleDetail")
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
        .padding(.vertical, Space.g3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) {
            if !last { Rectangle().fill(Sprint.line).frame(height: 1) }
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

// MARK: - Home tile

/// Home's half tile: one figure from your log, the same drawing as the
/// Muscles screen, and the two big muscles furthest behind as bars. With
/// no history, a hint.
struct MusclesTile: View {
    var open: () -> Void
    @Environment(WorkoutSession.self) private var session

    var body: some View {
        let summary = MuscleActivity.summary(of: MuscleActivity.loggedSets(session: session))
        let behind = Self.behind(summary)
        Button(action: open) {
            HalfTile(ghost: .symbol("figure.strengthtraining.traditional")) {
                HStack(spacing: 6) {
                    Image(systemName: "figure.strengthtraining.traditional")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Sprint.coral)
                        .frame(width: 14, height: 14)
                    Caps(text: "Muscles · 7 days")
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(Sprint.faint)
                }
                HStack(alignment: .center, spacing: Space.g2) {
                    MuscleMapView(mode: .sets, week: summary.week, selected: .constant(nil), interactive: false,
                                  sides: [Self.side(summary)])
                        .frame(width: 54, height: 100)
                    VStack(alignment: .leading, spacing: Space.g2) {
                        if !summary.hasHistory {
                            Text("Log a workout to see what it worked.")
                                .font(.caption.weight(.medium)).foregroundStyle(Sprint.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        } else if behind.isEmpty {
                            Text("Every big muscle at 10 sets or more.")
                                .font(.caption.weight(.medium)).foregroundStyle(Sprint.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        } else {
                            Caps(text: "Furthest behind")
                            ForEach(behind) { m in bar(m, summary.sets(m)) }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.top, 2)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(summary, behind))
        .accessibilityHint("Opens the muscle map")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("musclesCard")
    }

    private func bar(_ m: Muscle, _ sets: Double) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: Space.g1) {
                Text(m.name).font(.caption.weight(.semibold)).foregroundStyle(.white)
                    .lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                Text(MuscleShade.setsText(sets)).font(.display(17, .heavy)).monospacedDigit()
                Text("/10").font(.caption2.weight(.semibold)).foregroundStyle(Sprint.muted)
            }
            ProgressBar(value: sets / 10, tint: sets < 0.25 ? MuscleShade.neutral : MuscleShade.color(MuscleShade.tone(sets: sets)), height: 5)
        }
    }

    /// The two big groups with the fewest sets, if any is under 10.
    static func behind(_ s: MuscleSummary) -> [Muscle] {
        let order = Muscle.major
        let short = order.filter { s.sets($0) < 10 }
        return Array(short.sorted { a, b in
            s.sets(a) == s.sets(b) ? order.firstIndex(of: a)! < order.firstIndex(of: b)! : s.sets(a) < s.sets(b)
        }.prefix(2))
    }

    /// The side with more of the week on it.
    static func side(_ s: MuscleSummary) -> MuscleSide {
        let backOnly: [Muscle] = [.lats, .upperback, .lowerback, .glutes, .hamstrings, .triceps, .reardelts]
        let frontOnly: [Muscle] = [.chest, .frontdelts, .biceps, .abs, .quads, .adductors]
        let back = backOnly.reduce(0.0) { $0 + s.sets($1) }
        let front = frontOnly.reduce(0.0) { $0 + s.sets($1) }
        return back > front ? .back : .front
    }

    private func spoken(_ s: MuscleSummary, _ behind: [Muscle]) -> String {
        guard s.hasHistory else { return "Muscles. Log a workout to see what it worked." }
        guard !behind.isEmpty else { return "Muscles this week. Every big muscle at 10 sets or more." }
        let list = behind.map { "\($0.name), \(MuscleShade.setsText(s.sets($0))) of 10 sets" }.joined(separator: "; ")
        return "Muscles this week. Furthest behind: \(list)."
    }
}
