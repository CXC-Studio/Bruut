import SwiftUI

// The muscle map (brief section 5). The figure is vector anatomy from
// MuscleArt (drawn in ios/Scripts/muscle-map), painted in one Canvas per
// side: a quiet body, each muscle filled by its state, two flat overlays
// for shading, thin gaps between groups, and a 2 pt white outline for the
// muscle you picked. No blur, glow or looping animation.
//
// Two views that are never the same measurement:
// - Trained: weighted hard sets per muscle from your logged sets, on one
//   coral ramp. Over 20 a week is hatched and named, never brighter.
// - Recovery: an estimate from your sets and the time since, on the
//   neutral and amber status scale, labelled as an estimate.

// MARK: - Art

/// One drawn piece of a muscle, or of the body when `muscle` is nil, in a
/// box one unit tall and `MuscleArt.aspect` wide.
nonisolated struct MuscleArtPart: Sendable {
    let id: String
    let muscle: Muscle?
    /// Shading offsets in box units. The shadow is the part minus itself
    /// moved back along `shadow`: a band on the side the vector points to.
    /// The light works the same way.
    let shadow: [Double]
    let light: [Double]
    /// 0 move x y, 1 line x y, 2 curve c1x c1y c2x c2y x y, 3 close.
    let path: [Double]
}

enum MuscleSide: Hashable {
    case front, back
}

/// A part ready to draw: its path and its two shading overlays.
struct MuscleShape {
    let muscle: Muscle?
    let path: Path
    let shadow: Path
    let light: Path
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
    static func body(_ side: MuscleSide) -> [Path] { side == .front ? frontBody : backBody }
    static func boxes(_ side: MuscleSide) -> [MuscleBox] { side == .front ? frontBoxes : backBoxes }

    /// 45 degree stripes across the whole box, for over-volume hatching.
    static let hatch: Path = {
        var p = Path()
        let step = 0.0095
        var x = -1.0
        while x < MuscleArt.aspect + 1 {
            p.move(to: CGPoint(x: x, y: 1.0))
            p.addLine(to: CGPoint(x: x + 1.0, y: 0.0))
            x += step
        }
        return p
    }()

    /// Decodes a number path (see MuscleArtPart.path).
    static func path(_ d: [Double]) -> Path {
        var p = Path()
        var i = 0
        while i < d.count {
            let op = Int(d[i])
            if op == 0, i + 2 < d.count {
                p.move(to: CGPoint(x: d[i + 1], y: d[i + 2]))
                i += 3
            } else if op == 1, i + 2 < d.count {
                p.addLine(to: CGPoint(x: d[i + 1], y: d[i + 2]))
                i += 3
            } else if op == 2, i + 6 < d.count {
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
        let p = path(a.path)
        let sx = a.shadow.count == 2 ? a.shadow[0] : 0, sy = a.shadow.count == 2 ? a.shadow[1] : 0
        let lx = a.light.count == 2 ? a.light[0] : 0, ly = a.light.count == 2 ? a.light[1] : 0
        return MuscleShape(muscle: a.muscle, path: p,
                           shadow: p.subtracting(p.offsetBy(dx: -sx, dy: -sy)),
                           light: p.subtracting(p.offsetBy(dx: -lx, dy: -ly)))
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
struct MuscleFit {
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

/// A muscle's paint: one of the four trained steps, or a recovery state.
enum MuscleTone: Hashable {
    case untrained, light, moderate, high, recovering, recent
}

/// What the figure paints for each muscle. Equal fills draw the same, so
/// it doubles as the key the cross-fade runs on.
struct MuscleFills: Hashable {
    var tones: [Muscle: MuscleTone] = [:]
    var hatched: Set<Muscle> = []

    func tone(_ m: Muscle) -> MuscleTone { tones[m] ?? .untrained }
}

enum MuscleShade {
    /// The figure and the gaps between muscles: #161616.
    static let body = Color(red: 0.086, green: 0.086, blue: 0.086)
    /// Hands, feet, knees and other parts that are never coloured: #222222.
    static let detail = Color(red: 0.133, green: 0.133, blue: 0.133)

    // The trained ramp: one coral hue from the neutral muscle to coral, each
    // step about 1.7:1 brighter than the last (luminance contrast), so
    // neighbours read apart on the dark body.
    /// No sets: #2C2C2C.
    static let neutral = Color(red: 0.173, green: 0.173, blue: 0.173)
    /// Under 5 sets: #744136.
    static let light = Color(red: 0.455, green: 0.255, blue: 0.212)
    /// 5 to 9: #B65540.
    static let moderate = Color(red: 0.714, green: 0.333, blue: 0.251)
    /// 10 or more: coral, the progress highlight. Over 20 stays this colour
    /// and is hatched.
    static var high: Color { Sprint.coral }

    // Recovery: the status scale (neutral, muted amber, amber), never
    // coral or red. Fresh is the neutral muscle.
    /// Recovering: #8C6935, 2.8:1 over neutral and 2.8:1 under amber.
    static let recovering = Color(red: 0.549, green: 0.412, blue: 0.208)
    static var recent: Color { Sprint.amber }

    /// Sets a week past which the map hatches a muscle and says so.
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
        if s >= 10 { return "In range: 10 to 20 sets." }
        if s >= 5 { return "Building: 5 to 9 sets." }
        if s >= 0.25 { return "Light: under 5 sets." }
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
                if s > MuscleShade.highVolume { f.hatched.insert(m) }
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

    /// A map that shows what one lift works: its main muscles well trained,
    /// its helpers moderate. Not anyone's log; the lift sheet's diagram.
    static func works(primary: String, secondary: String) -> MuscleWeek {
        var sets: [Muscle: Double] = [:]
        for m in named(in: secondary) { sets[m] = 7 }
        for m in named(in: primary) { sets[m] = 16 }
        return MuscleWeek(sets: sets)
    }
}

// MARK: - Map

/// Front and back side by side (or one side, for small spots). Tap a muscle
/// to pick it: it gets a white outline on every side it shows on.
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
        HStack(spacing: sides.count > 1 ? Space.g5 : 0) {
            ForEach(sides, id: \.self) { side in
                ZStack {
                    BodyFigure(side: side, fills: fills, selected: selected, interactive: interactive,
                               spoken: spoken, onTap: tap)
                        .id(fills)
                        .transition(.opacity)
                }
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

/// One side of the body in a Canvas, with taps hit-tested against the
/// muscle paths and one VoiceOver element per muscle.
private struct BodyFigure: View {
    let side: MuscleSide
    let fills: MuscleFills
    let selected: Muscle?
    let interactive: Bool
    let spoken: (Muscle) -> String
    let onTap: (Muscle) -> Void

    var body: some View {
        GeometryReader { geo in
            let fit = MuscleFit(geo.size)
            Canvas { ctx, size in
                draw(&ctx, fit: MuscleFit(size))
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

    private func draw(_ ctx: inout GraphicsContext, fit: MuscleFit) {
        let s = fit.scale
        ctx.translateBy(x: fit.dx, y: fit.dy)
        ctx.scaleBy(x: s, y: s)
        for b in MuscleShapes.body(side) {
            ctx.fill(b, with: .color(MuscleShade.body))
        }
        let shapes = MuscleShapes.shapes(side)
        let shadow = Color.black.opacity(0.3)
        let light = Color.white.opacity(0.07)
        let stripe = Color.black.opacity(0.42)
        // Thin gaps in the body's colour around every part, drawn with the
        // part so a later part that overlaps an earlier one hides its edge.
        let gap = StrokeStyle(lineWidth: 1 / s, lineJoin: .round)
        for p in shapes {
            let colour = p.muscle.map { MuscleShade.color(fills.tone($0)) } ?? MuscleShade.detail
            ctx.fill(p.path, with: .color(colour))
            ctx.fill(p.shadow, with: .color(shadow))
            ctx.fill(p.light, with: .color(light))
            if let m = p.muscle, fills.hatched.contains(m) {
                ctx.drawLayer { layer in
                    layer.clip(to: p.path)
                    layer.stroke(MuscleShapes.hatch, with: .color(stripe), lineWidth: 1.6 / s)
                }
            }
            ctx.stroke(p.path, with: .color(MuscleShade.body), style: gap)
        }
        if let selected {
            let edge = StrokeStyle(lineWidth: 2 / s, lineJoin: .round)
            for p in shapes where p.muscle == selected {
                ctx.stroke(p.path, with: .color(.white), style: edge)
            }
        }
    }

    /// The muscle under the finger, or the nearest within a few points: the
    /// small ones are easy to miss.
    private func hit(_ loc: CGPoint, fit: MuscleFit) -> Muscle? {
        let u = fit.unit(loc)
        if let m = MuscleShapes.shapes(side).last(where: { $0.muscle != nil && $0.path.contains(u) })?.muscle {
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
                item(MuscleShade.neutral, "0")
                item(MuscleShade.light, "1–4")
                item(MuscleShade.moderate, "5–9")
                item(MuscleShade.high, "10–20")
                HStack(spacing: 4) {
                    HatchSwatch().frame(width: 10, height: 10)
                    Text("20+")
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
    }

    private func item(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 2).fill(c)
                .overlay(RoundedRectangle(cornerRadius: 2).stroke(Color.white.opacity(0.12), lineWidth: 0.5))
                .frame(width: 10, height: 10)
            Text(t)
        }
    }
}

/// The over-20 swatch: the top step with dark stripes, as on the map.
struct HatchSwatch: View {
    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(MuscleShade.high))
            var p = Path()
            var x: CGFloat = -size.height
            while x < size.width {
                p.move(to: CGPoint(x: x, y: size.height))
                p.addLine(to: CGPoint(x: x + size.height, y: 0))
                x += 3
            }
            ctx.stroke(p, with: .color(Color.black.opacity(0.42)), lineWidth: 1.2)
        }
        .clipShape(.rect(cornerRadius: 2))
        .accessibilityHidden(true)
    }
}

// MARK: - Screen

/// Muscles: the map at full size, the key and a plain line under it, and
/// every muscle in a list (the way in without tapping the figure). A tap
/// on either opens the muscle's detail.
struct MusclesView: View {
    @Environment(WorkoutSession.self) private var session
    @State private var mode: MuscleMode = ProcessInfo.processInfo.arguments.contains("-muscleRecovery") ? .recovery : .sets
    @State private var window: MuscleWindow = .week
    @State private var selected: Muscle?
    @State private var detail: Muscle?

    var body: some View {
        let logged = MuscleActivity.loggedSets(session: session)
        let summary = MuscleActivity.summary(of: logged, window: window)
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g5) {
                header
                Picker("View", selection: $mode) {
                    ForEach(MuscleMode.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("muscleMode")

                VStack(spacing: Space.g3) {
                    MuscleMapView(mode: mode, week: summary.week, selected: $selected,
                                  averaged: window == .month) { m in detail = m }
                        .frame(maxWidth: .infinity)
                        .frame(height: 330)
                    MuscleLegend(mode: mode).frame(maxWidth: .infinity)
                }

                if mode == .recovery {
                    Label("Estimated from your logged sets and time since. Not a measurement.", systemImage: "info.circle")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Sprint.muted)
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
                     ? "A set counts once for the muscle it mainly works and half for each one that helps. Most lifters grow on 10 to 20 a week; past 20 is hatched, as more isn't always better."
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
        let hatched = mode == .sets && s.sets(m) > MuscleShade.highVolume
        return ZStack {
            if hatched {
                HatchSwatch()
            } else {
                RoundedRectangle(cornerRadius: 3).fill(MuscleShade.color(tone))
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color.white.opacity(0.12), lineWidth: 0.5))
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
        let cal = Calendar.current
        if cal.isDate(d, inSameDayAs: now) { return "today" }
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: d), to: cal.startOfDay(for: now)).day ?? 0
        if days == 1 { return "yesterday" }
        if days > 1 && days < 14 { return "\(days) days ago" }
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
        guard state != .fresh, let fresh = summary.freshAt[muscle] else {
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
        return ExerciseLibrary.named(key).map(Lift.fresh)
    }

    /// The newest workout's sets: "Mon, Nov 30: 80 lb each × 10, 10, 8".
    static func recent(_ sets: [LoggedSet], lift: Lift?) -> String {
        guard let newest = sets.map(\.date).max() else { return "" }
        let session = sets.filter { $0.date == newest }.sorted { $0.position < $1.position }
        let day = Day.header(newest)
        let reps = session.map { s in s.repsRight.map { "\(s.reps)/\($0)" } ?? "\(s.reps)" }
        let weights = Set(session.map(\.weight))
        if let lift, weights.count == 1, let w = weights.first {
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

/// Home's half tile: one figure from your log at a size that reads, and the
/// two big muscles furthest behind as bars. With no history, a hint.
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
                HStack(alignment: .center, spacing: Space.g3) {
                    MuscleMapView(mode: .sets, week: summary.week, selected: .constant(nil), interactive: false,
                                  sides: [Self.side(summary)])
                        .frame(width: 36, height: 96)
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
            ProgressBar(value: sets / 10, tint: MuscleShade.color(MuscleShade.tone(sets: sets)), height: 5)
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
