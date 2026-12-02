import SwiftUI

// Bruut's own lifting icons (sections 23 to 25). Tabs and settings keep
// Apple's SF Symbols; these cover what SF Symbols has no glyph for: the
// bar, a single dumbbell, the bell, cable, machine, bands and bodyweight,
// the stations and gear from section 33 (trap bar, EZ bar, rack, Smith, leg
// press, lat pulldown, pec deck, landmine, benches, belt and plate), plus the
// record mark, the streak flame and the plate badges.
//
// They are drawn as SwiftUI shapes on Apple's 24-point grid with round caps
// and joins, so they sit on the same line as SF Symbols and follow their
// weights. Shipping them as SF Symbols custom templates (all 27 weights and
// scales) needs the SF Symbols app on a Mac; the path data in GlyphData is
// what that template would be drawn from.

nonisolated enum Glyph {
    /// A path from GlyphData ops, scaled from the grid into the rect.
    static func path(_ ops: [Double], in rect: CGRect, grid: CGSize = CGSize(width: 24, height: 24)) -> Path {
        let sx = rect.width / grid.width, sy = rect.height / grid.height
        func pt(_ i: Int) -> CGPoint {
            CGPoint(x: rect.minX + CGFloat(ops[i]) * sx, y: rect.minY + CGFloat(ops[i + 1]) * sy)
        }
        var p = Path()
        var i = 0
        while i < ops.count {
            switch Int(ops[i]) {
            case 0: p.move(to: pt(i + 1)); i += 3
            case 1: p.addLine(to: pt(i + 1)); i += 3
            case 2: p.addCurve(to: pt(i + 5), control1: pt(i + 1), control2: pt(i + 3)); i += 7
            default: p.closeSubpath(); i += 1
            }
        }
        return p
    }

    /// Stroke widths on the 24 grid, matched to SF Symbols' regular,
    /// semibold and bold.
    static func stroke(_ weight: Font.Weight) -> CGFloat {
        switch weight {
        case .ultraLight, .thin, .light, .regular: 1.7
        case .bold, .heavy, .black: 2.5
        default: 2.1
        }
    }
}

// MARK: - Equipment

nonisolated struct EquipmentGlyph: Shape {
    enum Kind: String, CaseIterable, Sendable {
        case barbell, dumbbell, kettlebell, cable, machine, bands, bodyweight
        // Section 33: stations, bars and gear SF Symbols has no glyph for.
        case trapbar, ezbar, rack, smith, legpress, latpull, pecdeck, landmine, bench, incline, belt, plate

        /// Filled, these cut their inner lines back out.
        var hasKnock: Bool { self == .machine || self == .belt || self == .plate }

        var title: String {
            switch self {
            case .barbell: "Barbell"
            case .dumbbell: "Dumbbell"
            case .kettlebell: "Kettlebell"
            case .cable: "Cable"
            case .machine: "Machine"
            case .bands: "Bands"
            case .bodyweight: "Bodyweight"
            case .trapbar: "Trap bar"
            case .ezbar: "EZ bar"
            case .rack: "Squat rack"
            case .smith: "Smith machine"
            case .legpress: "Leg press"
            case .latpull: "Lat pulldown"
            case .pecdeck: "Pec deck"
            case .landmine: "Landmine"
            case .bench: "Flat bench"
            case .incline: "Incline bench"
            case .belt: "Lifting belt"
            case .plate: "Plates"
            }
        }
    }
    enum Layer: Sendable { case stroke, fill, knock }

    let kind: Kind
    var layer: Layer = .stroke

    private var ops: [Double] {
        switch (kind, layer) {
        case (.barbell, .stroke): GlyphData.barbellStroke
        case (.barbell, .fill): GlyphData.barbellFill
        case (.dumbbell, .stroke): GlyphData.dumbbellStroke
        case (.dumbbell, .fill): GlyphData.dumbbellFill
        case (.kettlebell, .stroke): GlyphData.kettlebellStroke
        case (.kettlebell, .fill): GlyphData.kettlebellFill
        case (.cable, .stroke): GlyphData.cableStroke
        case (.cable, .fill): GlyphData.cableFill
        case (.machine, .stroke): GlyphData.machineStroke
        case (.machine, .fill): GlyphData.machineFill
        case (.machine, .knock): GlyphData.machineKnock
        case (.bands, .stroke): GlyphData.bandsStroke
        case (.bands, .fill): GlyphData.bandsFill
        case (.bodyweight, .stroke): GlyphData.bodyweightStroke
        case (.bodyweight, .fill): GlyphData.bodyweightFill
        case (.trapbar, .stroke): GlyphData.trapbarStroke
        case (.trapbar, .fill): GlyphData.trapbarFill
        case (.ezbar, .stroke): GlyphData.ezbarStroke
        case (.ezbar, .fill): GlyphData.ezbarFill
        case (.rack, .stroke): GlyphData.rackStroke
        case (.rack, .fill): GlyphData.rackFill
        case (.smith, .stroke): GlyphData.smithStroke
        case (.smith, .fill): GlyphData.smithFill
        case (.legpress, .stroke): GlyphData.legpressStroke
        case (.legpress, .fill): GlyphData.legpressFill
        case (.latpull, .stroke): GlyphData.latpullStroke
        case (.latpull, .fill): GlyphData.latpullFill
        case (.pecdeck, .stroke): GlyphData.pecdeckStroke
        case (.pecdeck, .fill): GlyphData.pecdeckFill
        case (.landmine, .stroke): GlyphData.landmineStroke
        case (.landmine, .fill): GlyphData.landmineFill
        case (.bench, .stroke): GlyphData.benchStroke
        case (.bench, .fill): GlyphData.benchFill
        case (.incline, .stroke): GlyphData.inclineStroke
        case (.incline, .fill): GlyphData.inclineFill
        case (.belt, .stroke): GlyphData.beltStroke
        case (.belt, .fill): GlyphData.beltFill
        case (.belt, .knock): GlyphData.beltKnock
        case (.plate, .stroke): GlyphData.plateStroke
        case (.plate, .fill): GlyphData.plateFill
        case (.plate, .knock): GlyphData.plateKnock
        default: []
        }
    }

    func path(in rect: CGRect) -> Path { Glyph.path(ops, in: rect) }
}

/// One equipment icon. Outline by default; filled when selected, like SF
/// Symbols' `.fill` pairs. Takes the foreground style, so it tints like any
/// symbol: white at rest, coral when picked. Never gold.
struct EquipmentIcon: View {
    let kind: EquipmentGlyph.Kind
    var filled = false
    var size: CGFloat = 17
    var weight: Font.Weight = .semibold
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    var body: some View {
        let side = size * scale
        let line = StrokeStyle(lineWidth: side / 24 * Glyph.stroke(weight), lineCap: .round, lineJoin: .round)
        ZStack {
            EquipmentGlyph(kind: kind, layer: .fill).fill(.foreground)
                .opacity(filled ? 1 : 0)
            EquipmentGlyph(kind: kind).stroke(.foreground, style: line)
            if kind.hasKnock {
                // Filled shapes keep their inner lines (the stack's plates,
                // the belt's prong, the plate's hub) by cutting them out.
                EquipmentGlyph(kind: kind, layer: .knock).stroke(Color.black, style: line)
                    .blendMode(.destinationOut)
                    .opacity(filled ? 1 : 0)
            }
        }
        .compositingGroup()
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }
}

extension Equipment {
    var glyph: EquipmentGlyph.Kind {
        switch self {
        case .barbell: .barbell
        case .dumbbell: .dumbbell
        case .kettlebell: .kettlebell
        case .cable: .cable
        case .machine: .machine
        case .bodyweight, .weighted, .assisted: .bodyweight
        }
    }
}

// MARK: - Record mark

/// The record mark: a gold plate with an up chevron. It takes the place of
/// a set's check on the set that beat a record, and marks records in lists.
/// Gold is for records only.
struct RecordMark: View {
    var size: CGFloat = 20
    /// The outline sits on gold-washed rows where a solid plate would shout.
    var outline = false

    var body: some View {
        ZStack {
            if outline {
                Circle().stroke(Sprint.gold, lineWidth: size / 24 * 1.7).padding(size / 24 * 3.4)
            } else {
                Circle().fill(Sprint.gold).padding(size / 24 * 3.4 - size / 24 * 0.8)
            }
            Chevron()
                .stroke(outline ? Sprint.gold : Color.black,
                        style: StrokeStyle(lineWidth: size / 24 * (outline ? 1.7 : 2), lineCap: .round, lineJoin: .round))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    nonisolated private struct Chevron: Shape {
        func path(in r: CGRect) -> Path {
            let s = r.width / 24
            var p = Path()
            p.move(to: CGPoint(x: r.minX + 8.5 * s, y: r.minY + 14.2 * s))
            p.addLine(to: CGPoint(x: r.minX + 12 * s, y: r.minY + 10 * s))
            p.addLine(to: CGPoint(x: r.minX + 15.5 * s, y: r.minY + 14.2 * s))
            return p
        }
    }
}

/// The inline "PR" tag: the record mark and two letters, in gold.
struct RecordTag: View {
    var body: some View {
        HStack(spacing: 3) {
            RecordMark(size: 14)
            Text("PR").font(.display(13, .black))
        }
        .foregroundStyle(Sprint.gold)
        .padding(.leading, 2).padding(.trailing, 6)
        .frame(height: 18)
        .background(Sprint.goldSoft, in: .capsule)
        .accessibilityElement()
        .accessibilityLabel("Record")
    }
}

// MARK: - Streak flame

nonisolated struct FlameShape: Shape {
    var inner = false
    func path(in rect: CGRect) -> Path {
        Glyph.path(inner ? GlyphData.flameInner : GlyphData.flameOuter, in: rect)
    }
}

/// The weekly streak flame. It fills a quarter per session toward the
/// week's goal, lights when the week is done, and goes grey with a
/// snowflake on a rest week that a snowflake covered.
struct StreakFlame: View {
    enum Phase: Equatable { case lit, building(Double), frozen }
    let state: Phase
    var size: CGFloat = 24
    var tint: Color = Sprint.coral

    var body: some View {
        let line = StrokeStyle(lineWidth: size / 24 * 1.6, lineCap: .round, lineJoin: .round)
        ZStack {
            switch state {
            case .lit:
                FlameShape().fill(tint)
                FlameShape().stroke(tint, style: line)
                // The inner tongue is cut out, so it shows what's behind.
                ZStack {
                    FlameShape(inner: true).fill(Color.black)
                    FlameShape(inner: true).stroke(Color.black, style: line)
                }
                .blendMode(.destinationOut)
            case .building(let p):
                FlameShape().fill(tint.opacity(0.9))
                    .mask(alignment: .bottom) {
                        // Bottom of the flame is 21.5 of 24; the tip is 2.5.
                        Rectangle().frame(height: size * (2.5 + 19 * min(1, max(0, p))) / 24)
                    }
                FlameShape().stroke(tint, style: line)
                FlameShape(inner: true).stroke(p >= 0.5 ? Color.black : tint, style: line)
                    .blendMode(p >= 0.5 ? .destinationOut : .normal)
            case .frozen:
                FlameShape().stroke(Color(red: 0.43, green: 0.43, blue: 0.43), style: line)
                FlameShape(inner: true).stroke(Color(red: 0.43, green: 0.43, blue: 0.43), style: line)
                Image(systemName: "snowflake")
                    .font(.system(size: size * 0.38, weight: .bold))
                    .foregroundStyle(Color(red: 0.55, green: 0.8, blue: 1))
                    .offset(x: size * 0.36, y: size * 0.28)
            }
        }
        .compositingGroup()
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Plate badges

/// The 12 earned badges, each a weight plate. Strength badges are gold
/// because each one is a record; streaks are coral; the rest white.
nonisolated struct LiftBadge: Identifiable, Hashable, Sendable {
    enum Tone: Sendable { case gold, coral, white }
    enum Mark: Hashable, Sendable { case text(String), flame }

    let id: String
    let name: String
    let mark: Mark
    let tone: Tone
    let rule: String
    /// "Deadlift 315, Nov 25" once earned.
    var earned: String?
    /// 0 to 1 toward it while locked, with what's left in words.
    var progress: Double = 0
    var toGo: String = ""
    /// When it was earned, so the weekly recap can show one earned that week.
    var earnedOn: Date? = nil

    var locked: Bool { earned == nil }

    /// The 12 badges, earned or not, from your log. The screenshot walk
    /// shows the demo state.
    @MainActor static var all: [LiftBadge] { Motion.uiTesting ? demo : fromLog() }

    /// The mockup's lifter, for the screenshot walk: 7 of 12 earned.
    static let demo: [LiftBadge] = [
        .init(id: "first", name: "First workout", mark: .text("1"), tone: .white, rule: "Log your first session.", earned: "Oct 6"),
        .init(id: "one-plate", name: "One plate", mark: .text("135"), tone: .gold, rule: "Lift 135 lb on any barbell lift: a 45 lb plate a side.", earned: "Bench 135 × 8, Oct 9"),
        .init(id: "two-plates", name: "Two plates", mark: .text("225"), tone: .gold, rule: "Lift 225 lb on any barbell lift.", earned: "Squat 225 × 3, Nov 18"),
        .init(id: "three-plates", name: "Three plates", mark: .text("315"), tone: .gold, rule: "Lift 315 lb on any barbell lift.", earned: "Deadlift 315, Nov 25"),
        .init(id: "four-plates", name: "Four plates", mark: .text("405"), tone: .gold, rule: "Lift 405 lb on any barbell lift.", progress: 0.78, toGo: "Deadlift 365 now. 40 lb to go."),
        .init(id: "bw-bench", name: "Bodyweight bench", mark: .text("1×"), tone: .gold, rule: "Bench your body weight for one rep.", progress: 0.9, toGo: "Bench 225 at 184 lb body weight. Close."),
        .init(id: "bw-squat", name: "Double bodyweight squat", mark: .text("2×"), tone: .gold, rule: "Squat twice your body weight for one rep.", progress: 0.77, toGo: "Squat 285 now. 83 lb to go."),
        .init(id: "weeks-4", name: "4 weeks", mark: .flame, tone: .coral, rule: "Hit your weekly target four weeks running.", earned: "Nov 3"),
        .init(id: "weeks-12", name: "12 weeks", mark: .flame, tone: .coral, rule: "Hit your weekly target twelve weeks running.", earned: "Nov 24"),
        .init(id: "weeks-26", name: "26 weeks", mark: .flame, tone: .coral, rule: "Hit your weekly target 26 weeks running.", progress: 12.0 / 26, toGo: "12 of 26 weeks."),
        .init(id: "weeks-52", name: "52 weeks", mark: .flame, tone: .coral, rule: "A full year of weeks on target.", progress: 12.0 / 52, toGo: "12 of 52 weeks."),
        .init(id: "hundred", name: "100 workouts", mark: .text("100"), tone: .white, rule: "Log 100 sessions.", earned: nil, progress: 0.41, toGo: "41 of 100."),
    ]

    @MainActor static var earnedCount: Int { all.filter { !$0.locked }.count }

    /// Each badge worked out from the workout log, the logged sets and
    /// your body weight from Apple Health. Nothing is earned until it happens.
    @MainActor private static func fromLog() -> [LiftBadge] {
        func day(_ d: Date) -> String { d.formatted(.dateTime.month(.abbreviated).day()) }
        func fresh(_ id: String) -> LiftBadge? {
            guard var b = demo.first(where: { $0.id == id }) else { return nil }
            b.earned = nil
            b.progress = 0
            b.toGo = ""
            b.earnedOn = nil
            return b
        }

        let logs = TrainingLog.logs.sorted { $0.date < $1.date }
        let barbell = LiftHistory.all
            .filter { $0.reps > 0 && ExerciseLibrary.named($0.lift)?.equipment == .barbell }
            .sorted { $0.date < $1.date }
        var out: [LiftBadge] = []

        // First workout and 100 workouts.
        if var b = fresh("first") {
            if let first = logs.first {
                b.earned = day(first.date)
                b.earnedOn = first.date
            } else {
                b.toGo = "Log your first session."
            }
            out.append(b)
        }

        // Plates: the first barbell set at or over each weight.
        for (id, target) in [("one-plate", 135), ("two-plates", 225), ("three-plates", 315), ("four-plates", 405)] {
            guard var b = fresh(id) else { continue }
            if let s = barbell.first(where: { $0.weight >= target }) {
                b.earned = "\(s.lift) \(s.weight) × \(s.reps), \(day(s.date))"
                b.earnedOn = s.date
            } else if let best = barbell.max(by: { $0.weight < $1.weight }) {
                b.progress = min(1, Double(best.weight) / Double(target))
                b.toGo = "\(best.lift) \(best.weight) now. \(target - best.weight) lb to go."
            } else {
                b.toGo = "No barbell sets logged yet."
            }
            out.append(b)
        }

        // Body weight lifts: your trend weight, from Health › Body (what you
        // log there and what Apple Health has).
        let body = BodyNumbers.shared.lb
        for (id, word, times) in [("bw-bench", "bench", 1.0), ("bw-squat", "squat", 2.0)] {
            guard var b = fresh(id) else { continue }
            let mine = barbell.filter { $0.lift.lowercased().contains(word) }
            guard let body, body > 0 else {
                b.toGo = "Needs your body weight. Log it in Health › Body."
                out.append(b)
                continue
            }
            let goal = body * times
            if let s = mine.first(where: { Double($0.weight) >= goal }) {
                b.earned = "\(s.lift) \(s.weight) × \(s.reps), \(day(s.date))"
                b.earnedOn = s.date
            } else if let best = mine.max(by: { $0.weight < $1.weight }) {
                b.progress = min(1, Double(best.weight) / goal)
                b.toGo = "\(best.lift) \(best.weight) at \(Int(body.rounded())) lb body weight."
            } else {
                b.toGo = "No \(word) sets logged yet."
            }
            out.append(b)
        }

        // Weeks on target in a row: the first week each run length was
        // reached. A run grows one week at a time, so a run of 12 passed 4.
        let summary = TrainingLog.summary(weeksBack: 600)
        var run = 0
        var reached: [Int: Date] = [:]
        for week in summary.weeks {
            switch week.state {
            case .hit, .frozen: run += 1
            case .missed: run = 0
            case .current: if week.sessions >= week.target { run += 1 }
            }
            if reached[run] == nil, run > 0 { reached[run] = week.start }
        }
        for (id, weeks) in [("weeks-4", 4), ("weeks-12", 12), ("weeks-26", 26), ("weeks-52", 52)] {
            guard var b = fresh(id) else { continue }
            if let start = reached[weeks] {
                b.earned = "Week of \(day(start))"
                b.earnedOn = start
            } else {
                b.progress = min(1, Double(summary.streak) / Double(weeks))
                b.toGo = "\(summary.streak) of \(weeks) weeks."
            }
            out.append(b)
        }

        if var b = fresh("hundred") {
            if logs.count >= 100 {
                b.earned = day(logs[99].date)
                b.earnedOn = logs[99].date
            } else {
                b.progress = Double(logs.count) / 100
                b.toGo = "\(logs.count) of 100."
            }
            out.append(b)
        }
        return out
    }
}

/// A round weight plate with an inner rim. Earned ones are solid in their
/// colour; locked ones are a dim outline with a progress bar under them.
struct PlateBadge: View {
    let badge: LiftBadge
    var size: CGFloat = 64
    var showsProgress = true

    private var color: Color {
        switch badge.tone {
        case .gold: Sprint.gold
        case .coral: Sprint.coral
        case .white: Color(white: 0.95)
        }
    }

    var body: some View {
        let u = size / 60
        VStack(spacing: 6 * u) {
            ZStack {
                if badge.locked {
                    Circle().stroke(Color(white: 0.23), lineWidth: 2 * u).padding(3 * u)
                    Circle().stroke(Sprint.line, lineWidth: 1.2 * u).padding(9 * u)
                } else {
                    Circle().fill(color).padding(2 * u)
                    Circle().stroke(Color.black.opacity(0.28), lineWidth: 1.2 * u).padding(9 * u)
                }
                switch badge.mark {
                case .text(let t):
                    Text(t)
                        .font(.system(size: 19 * u * (t.count > 3 ? 0.85 : 1), weight: .black).width(.condensed).italic())
                        .foregroundStyle(badge.locked ? Color(white: 0.29) : Color.black)
                        .minimumScaleFactor(0.6)
                        .padding(.horizontal, 12 * u)
                case .flame:
                    if badge.locked {
                        ZStack {
                            FlameShape().stroke(Color(white: 0.29), lineWidth: 1.6 * u)
                            FlameShape(inner: true).stroke(Color(white: 0.29), lineWidth: 1.6 * u)
                        }
                        .frame(width: 26 * u, height: 26 * u)
                    } else {
                        StreakFlame(state: .lit, size: 26 * u, tint: Color.black)
                    }
                }
            }
            .frame(width: size, height: size)
            if showsProgress && badge.locked {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Sprint.s2)
                        Capsule().fill(Sprint.faint).frame(width: geo.size.width * badge.progress)
                    }
                }
                .frame(width: size * 0.6, height: 3)
            }
        }
        .accessibilityHidden(true)
    }
}
