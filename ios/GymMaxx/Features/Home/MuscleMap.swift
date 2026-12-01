import SwiftUI

// Muscle map A, Plates (section 26): flat chamfered plates cut like the B,
// front and back, 19 regions. Sets view uses one coral ramp; Recovery uses
// brightness, so the two never read as the same thing.

nonisolated enum Muscle: String, CaseIterable, Identifiable, Sendable {
    case chest, frontdelts, sidedelts, reardelts, biceps, triceps, forearms
    case abs, obliques, traps, lats, upperback, lowerback, glutes
    case abductors, adductors, quads, hamstrings, calves

    var id: String { rawValue }

    var name: String {
        switch self {
        case .chest: "Chest"
        case .frontdelts: "Front delts"
        case .sidedelts: "Side delts"
        case .reardelts: "Rear delts"
        case .biceps: "Biceps"
        case .triceps: "Triceps"
        case .forearms: "Forearms"
        case .abs: "Abs"
        case .obliques: "Obliques"
        case .traps: "Traps"
        case .lats: "Lats"
        case .upperback: "Upper back"
        case .lowerback: "Lower back"
        case .glutes: "Glutes"
        case .abductors: "Abductors"
        case .adductors: "Adductors"
        case .quads: "Quads"
        case .hamstrings: "Hamstrings"
        case .calves: "Calves"
        }
    }
}

nonisolated struct MuscleRegion: Sendable {
    let muscle: Muscle?
    let points: [CGPoint]

    static let grid = CGSize(width: 72, height: 192)
    static let front: [MuscleRegion] = MuscleMapData.front.map(make)
    static let back: [MuscleRegion] = MuscleMapData.back.map(make)

    private static func make(_ item: (String, [Double])) -> MuscleRegion {
        var pts: [CGPoint] = []
        var i = 0
        while i + 1 < item.1.count {
            pts.append(CGPoint(x: item.1[i], y: item.1[i + 1]))
            i += 2
        }
        return MuscleRegion(muscle: Muscle(rawValue: item.0), points: pts)
    }

    func path(scale s: CGFloat, dx: CGFloat) -> Path {
        var p = Path()
        p.addLines(points.map { CGPoint(x: dx + $0.x * s, y: $0.y * s) })
        p.closeSubpath()
        return p
    }
}

/// One week of hard sets per muscle and where each one is on recovery.
/// A set counts 1 for the muscle it trains directly and 0.5 for one that
/// helps (Pelland et al. 2024).
nonisolated struct MuscleWeek: Sendable {
    var sets: [Muscle: Double]
    /// 0 to 1. Recovers over 48 to 72 hours, 100% after a week off.
    var recovery: [Muscle: Double]

    func setsOf(_ m: Muscle) -> Double { sets[m] ?? 0 }
    func recoveryOf(_ m: Muscle) -> Double { recovery[m] ?? 1 }

    /// Demo week until sets are counted from the log: an upper/lower split
    /// with a heavy leg day on Monday.
    static let demo = MuscleWeek(
        sets: [.chest: 13, .frontdelts: 8.5, .sidedelts: 10, .reardelts: 6, .biceps: 9, .triceps: 11.5,
               .forearms: 3, .abs: 4, .obliques: 2, .traps: 6.5, .lats: 14, .upperback: 12, .lowerback: 4.5,
               .glutes: 9, .abductors: 0, .adductors: 2.5, .quads: 22, .hamstrings: 4, .calves: 6],
        recovery: [.chest: 0.78, .frontdelts: 0.86, .sidedelts: 0.92, .reardelts: 0.95, .biceps: 0.94, .triceps: 0.82,
                   .forearms: 0.97, .abs: 0.9, .obliques: 0.96, .traps: 0.91, .lats: 0.93, .upperback: 0.92, .lowerback: 0.58,
                   .glutes: 0.52, .abductors: 1, .adductors: 0.7, .quads: 0.38, .hamstrings: 0.66, .calves: 0.84])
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
            ("upper back", [.upperback]), ("lower back", [.lowerback]), ("back", [.lats, .upperback]),
            ("glute", [.glutes]), ("hinge", [.hamstrings, .glutes, .lowerback]), ("abductor", [.abductors]),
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

    /// A map week that lights a lift's main muscles bright and its helpers dim.
    static func works(primary: String, secondary: String) -> MuscleWeek {
        var sets: [Muscle: Double] = [:]
        for m in named(in: secondary) { sets[m] = 7 }
        for m in named(in: primary) { sets[m] = 16 }
        return MuscleWeek(sets: sets, recovery: [:])
    }
}

enum MuscleMode: String, CaseIterable, Identifiable {
    case sets = "Sets", recovery = "Recovery"
    var id: String { rawValue }
}

nonisolated enum MuscleShade {
    static func color(sets: Double) -> Color {
        switch sets {
        case ..<0.25: Color(red: 0.149, green: 0.149, blue: 0.149)   // #262626
        case ..<5: Color(red: 0.353, green: 0.165, blue: 0.122)      // #5A2A1F
        case ..<10: Color(red: 0.659, green: 0.278, blue: 0.184)     // #A8472F
        default: Color(red: 1.0, green: 0.42, blue: 0.29)            // coral
        }
    }

    static func color(recovery r: Double) -> Color {
        if r >= 0.9 { return Color(white: 0.902) }   // #E6E6E6 ready
        if r >= 0.5 { return Color(white: 0.478) }   // #7A7A7A recovering
        return Color(white: 0.173)                   // #2C2C2C fatigued
    }

    static let body = Color(white: 0.11)            // #1C1C1C head, hands, feet
    static let hatch = Color(red: 1.0, green: 0.76, blue: 0.706) // #FFC2B4

    static func setsLine(_ s: Double) -> String {
        switch s {
        case 20.25...: "High volume, over 20 sets."
        case 10...: "In range, 10 to 20 sets."
        case 5...: "Building, 5 to 9 sets."
        case 0.25...: "Light, under 5 sets."
        default: "Not trained this week."
        }
    }

    static func recoveryLine(_ r: Double) -> String {
        if r >= 0.9 { return "Ready. Fine to train hard." }
        if r >= 0.5 { return "Recovering. Light work is fine." }
        return "Fatigued. Give it another day."
    }

    static func setsText(_ s: Double) -> String {
        s.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(s))" : String(format: "%.1f", s)
    }
}

/// Front and back side by side. Tap a muscle to pick it; the pick shows
/// on both sides with a white edge.
struct MuscleMapView: View {
    var mode: MuscleMode
    var week: MuscleWeek = .demo
    @Binding var selected: Muscle?
    var interactive = true

    var body: some View {
        HStack(spacing: 0) {
            BodyFigure(regions: MuscleRegion.front, mode: mode, week: week, selected: selected, onTap: tap)
            BodyFigure(regions: MuscleRegion.back, mode: mode, week: week, selected: selected, onTap: tap)
        }
        .allowsHitTesting(interactive)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(mode == .sets ? "Muscle map, hard sets in the last 7 days" : "Muscle map, recovery")
        .accessibilityValue(selected.map(spoken) ?? "")
        .accessibilityAdjustableAction { dir in
            guard interactive else { return }
            let all = Muscle.allCases
            let i = selected.flatMap { all.firstIndex(of: $0) } ?? -1
            let next = dir == .increment ? min(all.count - 1, i + 1) : max(0, i - 1)
            selected = all[next]
        }
        .accessibilityIdentifier("muscleMap")
    }

    private func spoken(_ m: Muscle) -> String {
        mode == .sets ? "\(m.name), \(MuscleShade.setsText(week.setsOf(m))) sets"
            : "\(m.name), \(Int((week.recoveryOf(m) * 100).rounded())) percent recovered"
    }

    private func tap(_ m: Muscle) {
        Feel.selection()
        withAnimation(Motion.brisk) { selected = selected == m ? nil : m }
    }
}

private struct BodyFigure: View {
    let regions: [MuscleRegion]
    let mode: MuscleMode
    let week: MuscleWeek
    let selected: Muscle?
    let onTap: (Muscle) -> Void

    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width / MuscleRegion.grid.width, geo.size.height / MuscleRegion.grid.height)
            let dx = (geo.size.width - MuscleRegion.grid.width * s) / 2
            Canvas { ctx, _ in
                for r in regions {
                    let path = r.path(scale: s, dx: dx)
                    ctx.fill(path, with: .color(fill(r)))
                    if mode == .sets, let m = r.muscle, week.setsOf(m) > 20 {
                        ctx.drawLayer { layer in
                            layer.clip(to: path)
                            layer.stroke(stripes(in: path.boundingRect, scale: s), with: .color(MuscleShade.hatch), lineWidth: 0.9 * s)
                        }
                    }
                    ctx.stroke(path, with: .color(.black), style: StrokeStyle(lineWidth: 0.7 * s, lineJoin: .round))
                }
                if let selected {
                    for r in regions where r.muscle == selected {
                        ctx.stroke(r.path(scale: s, dx: dx), with: .color(.white), style: StrokeStyle(lineWidth: 1.3 * s, lineJoin: .round))
                    }
                }
            }
            .contentShape(.rect)
            .onTapGesture(coordinateSpace: .local) { loc in
                // Plates are small, so a near miss counts: the closest plate
                // within a few points wins.
                if let hit = regions.first(where: { $0.muscle != nil && $0.path(scale: s, dx: dx).contains(loc) })?.muscle {
                    onTap(hit)
                } else if let near = nearest(loc, scale: s, dx: dx) {
                    onTap(near)
                }
            }
        }
        .aspectRatio(MuscleRegion.grid.width / MuscleRegion.grid.height, contentMode: .fit)
    }

    private func fill(_ r: MuscleRegion) -> Color {
        guard let m = r.muscle else { return MuscleShade.body }
        return mode == .sets ? MuscleShade.color(sets: week.setsOf(m)) : MuscleShade.color(recovery: week.recoveryOf(m))
    }

    /// The hatch: 45 degree stripes every 2.4 points.
    private func stripes(in rect: CGRect, scale s: CGFloat) -> Path {
        var p = Path()
        let step = 2.4 * s
        var x = rect.minX - rect.height
        while x < rect.maxX {
            p.move(to: CGPoint(x: x, y: rect.maxY))
            p.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
            x += step
        }
        return p
    }

    private func nearest(_ loc: CGPoint, scale s: CGFloat, dx: CGFloat) -> Muscle? {
        var best: (Muscle, CGFloat)?
        for r in regions {
            guard let m = r.muscle else { continue }
            let c = r.path(scale: s, dx: dx).boundingRect
            let d = hypot(c.midX - loc.x, c.midY - loc.y)
            if d < 22, d < (best?.1 ?? .infinity) { best = (m, d) }
        }
        return best?.0
    }
}

/// The key under the map, in the order of the ramp.
struct MuscleLegend: View {
    let mode: MuscleMode

    var body: some View {
        HStack(spacing: Space.g3) {
            if mode == .sets {
                item(MuscleShade.color(sets: 0), "0")
                item(MuscleShade.color(sets: 1), "1 to 4")
                item(MuscleShade.color(sets: 5), "5 to 9")
                item(MuscleShade.color(sets: 10), "10 to 20")
                HStack(spacing: 4) {
                    HatchSwatch().frame(width: 10, height: 10)
                    Text("20+")
                }
            } else {
                item(MuscleShade.color(recovery: 1), "Ready")
                item(MuscleShade.color(recovery: 0.6), "Recovering")
                item(MuscleShade.color(recovery: 0.2), "Fatigued")
            }
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(Sprint.muted)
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

private struct HatchSwatch: View {
    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Sprint.coral))
            var p = Path()
            var x: CGFloat = -size.height
            while x < size.width {
                p.move(to: CGPoint(x: x, y: size.height))
                p.addLine(to: CGPoint(x: x + size.height, y: 0))
                x += 3.5
            }
            ctx.stroke(p, with: .color(MuscleShade.hatch), lineWidth: 1.2)
        }
        .clipShape(.rect(cornerRadius: 2))
    }
}

// MARK: - Screen

/// Muscles: the map at full size, a card for the picked muscle, and every
/// muscle in a list under it.
struct MusclesView: View {
    @State private var mode: MuscleMode = ProcessInfo.processInfo.arguments.contains("-muscleRecovery") ? .recovery : .sets
    @State private var selected: Muscle? = .quads
    private let week = MuscleWeek.demo

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g5) {
                VStack(alignment: .leading, spacing: Space.g1) {
                    Text(mode == .sets ? "Last 7 days · hard sets" : "Right now · recovery").tCap()
                    Text("Muscles").font(.display(40, .black)).textCase(.uppercase)
                }
                Picker("View", selection: $mode.animation(Motion.calm)) {
                    ForEach(MuscleMode.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("muscleMode")

                MuscleMapView(mode: mode, week: week, selected: $selected)
                    .frame(maxWidth: .infinity)
                    .frame(height: 380)
                    .id(mode)
                    .transition(.opacity)

                MuscleLegend(mode: mode).frame(maxWidth: .infinity)

                if let m = selected { detail(m).transition(.opacity) }

                VStack(alignment: .leading, spacing: Space.g2) {
                    Text(mode == .sets ? "A set counts once for the muscle it trains and half for each one that helps. 10 to 20 a week is the range most lifters grow in."
                         : "Muscles recover over 2 to 3 days after hard sets, and are fully fresh after a week off.")
                        .tCap()
                }

                VStack(spacing: 0) {
                    let list = sorted
                    ForEach(Array(list.enumerated()), id: \.element.id) { i, m in
                        Button { withAnimation(Motion.brisk) { selected = m } } label: {
                            Row(divider: i < list.count - 1) {
                                HStack(spacing: Space.g3) {
                                    RoundedRectangle(cornerRadius: 3).fill(shade(m)).frame(width: 12, height: 12)
                                    Text(m.name).tTitle()
                                }
                            } trailing: {
                                Text(value(m)).font(.display(20, .heavy)).monospacedDigit()
                                    .foregroundStyle(selected == m ? Sprint.coral : .white)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(m.name), \(value(m))")
                    }
                }
            }
            .sprintScreen()
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .background(Sprint.bg)
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var sorted: [Muscle] {
        mode == .sets ? Muscle.allCases.sorted { week.setsOf($0) > week.setsOf($1) }
            : Muscle.allCases.sorted { week.recoveryOf($0) < week.recoveryOf($1) }
    }

    private func shade(_ m: Muscle) -> Color {
        mode == .sets ? MuscleShade.color(sets: week.setsOf(m)) : MuscleShade.color(recovery: week.recoveryOf(m))
    }

    private func value(_ m: Muscle) -> String {
        mode == .sets ? MuscleShade.setsText(week.setsOf(m)) : "\(Int((week.recoveryOf(m) * 100).rounded()))%"
    }

    private func detail(_ m: Muscle) -> some View {
        HStack(alignment: .center, spacing: Space.g3) {
            VStack(alignment: .leading, spacing: 2) {
                Text(m.name).tTitle()
                Text(mode == .sets ? MuscleShade.setsLine(week.setsOf(m)) : MuscleShade.recoveryLine(week.recoveryOf(m))).tSub()
            }
            Spacer(minLength: 0)
            Text(value(m))
                .font(.display(40, .black)).monospacedDigit()
                .foregroundStyle(mode == .sets ? Sprint.coral : .white)
                .contentTransition(.numericText())
        }
        .panel()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("muscleDetail")
    }
}

/// Home's card: both maps small, the one line that matters, and a way in.
struct MusclesCard: View {
    var mode: MuscleMode = .sets
    var open: () -> Void
    private let week = MuscleWeek.demo

    private var lines: (String, String) {
        if mode == .sets {
            let big: [Muscle] = [.hamstrings, .quads, .chest, .lats, .upperback, .glutes]
            let short = big.filter { week.setsOf($0) < 5 }
            let tail = short.first.map { "\($0.name) are short, \(MuscleShade.setsText(week.setsOf($0))) of 10. Thursday's RDLs close it." } ?? "Everything big is in range."
            return ("Back and chest are in range.", tail)
        }
        return ("Back and arms are ready.", "Legs need another day after Monday.")
    }

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: Space.g3) {
                HStack {
                    Text(mode == .sets ? "Muscles this week" : "Recovery").tCap()
                    Spacer()
                    Text("See all").font(.footnote.weight(.semibold)).foregroundStyle(Sprint.coral)
                }
                HStack(spacing: Space.g4) {
                    MuscleMapView(mode: mode, week: week, selected: .constant(nil), interactive: false)
                        .frame(width: 104, height: 130)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: Space.g2) {
                        Text(lines.0).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                        Text(lines.1).tSub()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .panel()
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the muscle map")
        .accessibilityIdentifier(mode == .sets ? "musclesCard" : "recoveryCard")
    }
}
