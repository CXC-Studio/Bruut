import HealthKit
import Observation
import SwiftUI

// Step awards: six medals worked out from your steps in Apple Health.
// Nothing is earned until it happens. Each family has its own silhouette;
// every earned medal is gold, every locked one a quiet neutral with a bar.

// MARK: - Model

nonisolated struct StepAward: Identifiable, Hashable, Sendable {
    /// Sets the medal's shape.
    nonisolated enum Family: Hashable, Sendable {
        /// A single day: a rosette with ribbon tails.
        case day
        /// Day after day: a coin with a beaded rim.
        case streak
        /// Distance on foot: a shield.
        case distance
        /// All time: an octagon.
        case lifetime
    }

    let id: String
    let name: String
    var mark: String
    let family: Family
    /// What it is, in one or two sentences.
    let rule: String
    /// Where the numbers come from.
    let source: String
    /// How it was earned, like "23,012 steps on Sat, Nov 14, 2026".
    var earned: String?
    /// The short date under the medal, like "Nov 14".
    var earnedShort: String?
    /// 0 to 1 toward it while locked, with what's left in words.
    var progress: Double = 0
    var toGo: String = ""

    var locked: Bool { earned == nil }
}

/// Daily steps and distance from Apple Health, as far back as ten years,
/// for the all-time awards. The Steps store only keeps ten weeks.
@Observable
final class StepAwardHistory {
    static let shared = StepAwardHistory()

    struct Day: Hashable {
        let date: Date
        let steps: Int
        /// Walking and running distance, when Health has it.
        let miles: Double?
    }

    private(set) var days: [Day] = []
    private(set) var loaded = false
    @ObservationIgnored private var loadedAt: Date?

    /// Reads Health again unless it did so in the last ten minutes.
    func load(force: Bool = false) async {
        if !force, let at = loadedAt, Date.now.timeIntervalSince(at) < 600 { return }
        loadedAt = .now
        if Motion.uiTesting {
            // The screenshot walk's lifter: the sample steps, 60 weeks back.
            let demo = (try? await MockSteps().days(420)) ?? []
            days = demo.map { Day(date: $0.0, steps: $0.1, miles: nil) }
            loaded = true
            return
        }
        guard HKHealthStore.isHealthDataAvailable() else {
            loaded = true
            return
        }
        let store = HKHealthStore()
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        guard let from = cal.date(byAdding: .year, value: -10, to: today) else { return }
        let steps = (try? await Self.daily(store, HKQuantityType(.stepCount), .count(), from: from)) ?? [:]
        let miles = (try? await Self.daily(store, HKQuantityType(.distanceWalkingRunning), .mile(), from: from)) ?? [:]
        days = steps.keys.sorted().map { d in
            Day(date: d, steps: Int(steps[d] ?? 0), miles: miles[d])
        }
        loaded = true
    }

    /// One sum a day, keyed by the start of the day. Days with no samples
    /// are left out.
    private static func daily(_ store: HKHealthStore, _ type: HKQuantityType, _ unit: HKUnit, from: Date) async throws -> [Date: Double] {
        let cal = Calendar.current
        let range = HKQuery.predicateForSamples(withStart: from, end: .now)
        let query = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: type, predicate: range),
            options: .cumulativeSum, anchorDate: from, intervalComponents: DateComponents(day: 1))
        let collection = try await query.result(for: store)
        var out: [Date: Double] = [:]
        collection.enumerateStatistics(from: from, to: .now) { stats, _ in
            if let v = stats.sumQuantity()?.doubleValue(for: unit) {
                out[cal.startOfDay(for: stats.startDate)] = v
            }
        }
        return out
    }
}

// MARK: - Working them out

enum StepAwards {
    /// A rough walking stride, only for days Health has no distance for.
    static let stepsPerMile = 2_100.0

    struct Day {
        let date: Date
        let steps: Int
        let miles: Double
    }

    /// The six awards from what Health and the Steps store hold.
    static func all(store: StepsStore, history: StepAwardHistory) -> [StepAward] {
        let days = timeline(store: store, history: history)
        return [best(days), bigDay(days), perfectMonth(store), marathonWeek(days), centuryMonth(days), million(days)]
    }

    /// Every day from the first one with steps to today, oldest first,
    /// with no gaps. Today comes from the live count.
    static func timeline(store: StepsStore, history: StepAwardHistory) -> [Day] {
        let cal = Calendar.current
        var steps: [Date: Int] = [:]
        var miles: [Date: Double] = [:]
        for d in history.days {
            let key = cal.startOfDay(for: d.date)
            steps[key] = d.steps
            if let m = d.miles { miles[key] = m }
        }
        for d in store.history {
            let key = cal.startOfDay(for: d.date)
            steps[key] = max(steps[key] ?? 0, d.steps)
        }
        let today = cal.startOfDay(for: .now)
        steps[today] = max(steps[today] ?? 0, store.count)
        if store.today.miles > 0 { miles[today] = max(miles[today] ?? 0, store.today.miles) }

        guard let first = steps.keys.min() else { return [] }
        var out: [Day] = []
        var day = first
        while day <= today {
            let s = steps[day] ?? 0
            out.append(Day(date: day, steps: s, miles: miles[day] ?? Double(s) / stepsPerMile))
            guard let next = cal.date(byAdding: .day, value: 1, to: day) else { break }
            day = cal.startOfDay(for: next)
        }
        return out
    }

    private static let healthSource = "From Apple Health, where your Watch and iPhone are counted once."
    private static let distanceSource = "Walking and running distance from Apple Health. Days without it are worked out from steps, about 2,100 a mile."

    // MARK: Day

    static func best(_ days: [Day]) -> StepAward {
        var a = StepAward(id: "steps-best", name: "Best day", mark: "0", family: .day,
                          rule: "Your most steps in one day. It moves every time you beat it, so it's always your record.",
                          source: healthSource)
        if let top = days.max(by: { $0.steps < $1.steps }), top.steps > 0 {
            a.mark = compact(top.steps)
            a.earned = "\(top.steps.formatted()) steps on \(long(top.date))"
            a.earnedShort = short(top.date)
        } else {
            a.toGo = "Your first day of steps in Apple Health sets it."
        }
        return a
    }

    static func bigDay(_ days: [Day]) -> StepAward {
        let goal = 20_000
        var a = StepAward(id: "steps-20k", name: "20K day", mark: "20K", family: .day,
                          rule: "Walk 20,000 steps in a single day.",
                          source: healthSource)
        if let hit = days.first(where: { $0.steps >= goal }) {
            a.earned = "\(hit.steps.formatted()) steps on \(long(hit.date))"
            a.earnedShort = short(hit.date)
        } else {
            let top = days.map(\.steps).max() ?? 0
            a.progress = Double(top) / Double(goal)
            a.toGo = top > 0
                ? "Your best day so far is \(top.formatted()). \((goal - top).formatted()) to go."
                : "No steps in Apple Health yet."
        }
        return a
    }

    // MARK: Streak

    /// Judged against the goal each day had, from the Steps store's ten weeks.
    static func perfectMonth(_ store: StepsStore) -> StepAward {
        var a = StepAward(id: "steps-month", name: "Perfect month", mark: "30", family: .streak,
                          rule: "Hit your step goal every day of a calendar month. Leg-recovery days, sick days and saves all count.",
                          source: "Each day is judged against the goal it had, so changing your floor never rewrites the past. Bruut looks back ten weeks.")
        let cal = Calendar.current
        let history = store.history
        let today = cal.startOfDay(for: .now)
        var byDay: [Date: StepDay] = [:]
        for d in history { byDay[cal.startOfDay(for: d.date)] = d }

        func allHit(_ month: DateInterval) -> Bool {
            var day = month.start
            while day < month.end {
                guard byDay[day]?.hit == true else { return false }
                guard let next = cal.date(byAdding: .day, value: 1, to: day) else { return false }
                day = cal.startOfDay(for: next)
            }
            return true
        }

        // Finished months the history fully covers, newest first.
        if let first = history.first.map({ cal.startOfDay(for: $0.date) }),
           var month = cal.dateInterval(of: .month, for: today) {
            while let prevStart = cal.date(byAdding: .month, value: -1, to: month.start),
                  let prev = cal.dateInterval(of: .month, for: prevStart),
                  (prev.start >= first) {
                if allHit(prev) {
                    a.earned = "Every day of \(prev.start.formatted(.dateTime.month(.wide).year()))"
                    a.earnedShort = prev.start.formatted(.dateTime.month(.abbreviated).year())
                    break
                }
                month = prev
            }
        }
        if a.earned != nil { return a }

        guard let month = cal.dateInterval(of: .month, for: today) else { return a }
        let length = cal.range(of: .day, in: .month, for: today)?.count ?? 30
        let sofar = history.filter { d in
            let day = cal.startOfDay(for: d.date)
            return (day >= month.start) && (day < month.end)
        }
        let hits = sofar.filter(\.hit).count
        let slipped = sofar.contains { !$0.hit && !cal.isDateInToday($0.date) }
        let name = month.start.formatted(.dateTime.month(.wide))
        a.progress = Double(hits) / Double(max(length, 1))
        if history.isEmpty {
            a.toGo = "Needs your steps from Apple Health."
        } else if slipped {
            let next = month.end.formatted(.dateTime.month(.abbreviated).day())
            a.progress = 0
            a.toGo = "A day slipped in \(name). The next try starts \(next)."
        } else {
            a.toGo = "\(hits) of \(length) days in \(name) so far. Keep every day."
        }
        return a
    }

    // MARK: Distance

    static func marathonWeek(_ days: [Day]) -> StepAward {
        let target = 26.2
        var a = StepAward(id: "steps-marathon", name: "Marathon week", mark: "26.2", family: .distance,
                          rule: "Cover a marathon, 26.2 miles, on foot in any seven days in a row.",
                          source: distanceSource)
        var window = 0.0
        for (i, d) in days.enumerated() {
            window += d.miles
            if i >= 7 { window -= days[i - 7].miles }
            if window >= target {
                a.earned = "\(miles(window)) miles in the 7 days to \(long(d.date))"
                a.earnedShort = short(d.date)
                return a
            }
        }
        let last = days.suffix(7).map(\.miles).reduce(0, +)
        a.progress = last / target
        a.toGo = "\(miles(last)) of 26.2 miles in the last 7 days."
        return a
    }

    static func centuryMonth(_ days: [Day]) -> StepAward {
        let target = 100.0
        var a = StepAward(id: "steps-century", name: "Century month", mark: "100", family: .distance,
                          rule: "Cover 100 miles on foot in one calendar month. That's about 7,000 steps a day.",
                          source: distanceSource)
        let cal = Calendar.current
        var months: [(start: Date, miles: Double)] = []
        for d in days {
            guard let start = cal.dateInterval(of: .month, for: d.date)?.start else { continue }
            if let last = months.last, last.start == start {
                months[months.count - 1].miles += d.miles
            } else {
                months.append((start: start, miles: d.miles))
            }
        }
        if let hit = months.first(where: { $0.miles >= target }) {
            a.earned = "\(miles(hit.miles)) miles in \(hit.start.formatted(.dateTime.month(.wide).year()))"
            a.earnedShort = hit.start.formatted(.dateTime.month(.abbreviated).year())
            return a
        }
        let thisMonth = cal.dateInterval(of: .month, for: .now)?.start
        let now = months.last.flatMap { $0.start == thisMonth ? $0.miles : nil } ?? 0
        a.progress = now / target
        a.toGo = "\(miles(now)) of 100 miles in \(Date.now.formatted(.dateTime.month(.wide)))."
        return a
    }

    // MARK: Lifetime

    static func million(_ days: [Day]) -> StepAward {
        let goal = 1_000_000
        var a = StepAward(id: "steps-million", name: "Million steps", mark: "1M", family: .lifetime,
                          rule: "1,000,000 steps in Apple Health, all time.",
                          source: "From Apple Health, up to ten years back. Your Watch and iPhone are counted once.")
        var total = 0
        var crossed: Date?
        for d in days {
            total += d.steps
            if crossed == nil, total >= goal { crossed = d.date }
        }
        if let crossed {
            a.earned = "Passed 1,000,000 on \(long(crossed)). \(total.formatted()) steps in all."
            a.earnedShort = short(crossed)
        } else {
            a.progress = Double(total) / Double(goal)
            a.toGo = "\(total.formatted()) of 1,000,000 steps so far."
        }
        return a
    }

    // MARK: Formatting

    /// "23K", "8.4K" or "640": four characters at most, so it fits a medal.
    static func compact(_ n: Int) -> String {
        if n >= 10_000 { return "\(Int((Double(n) / 1000).rounded()))K" }
        if n >= 1_000 { return String(format: "%.1fK", Double(n) / 1000) }
        return "\(n)"
    }

    static func long(_ d: Date) -> String {
        d.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().year())
    }

    /// "Nov 14" this year, "Nov 2025" before it.
    static func short(_ d: Date) -> String {
        Calendar.current.isDate(d, equalTo: .now, toGranularity: .year)
            ? d.formatted(.dateTime.month(.abbreviated).day())
            : d.formatted(.dateTime.month(.abbreviated).year())
    }

    static func miles(_ m: Double) -> String {
        m.formatted(.number.precision(.fractionLength(1)))
    }
}

// MARK: - The medal

/// Medal colours. Gold is only ever an earned award.
private enum MedalInk {
    /// The rim and engraving on an earned medal: gold in shadow.
    static let goldRim = Color(red: 0.80, green: 0.58, blue: 0.17)
    /// The number on an earned medal.
    static let goldInk = Color(red: 0.30, green: 0.19, blue: 0.0)
}

/// One award drawn as a flat medal: a silhouette per family, a face, an
/// engraved inner line and the number. Earned is gold with a lighter upper
/// half for shading; locked is neutral grey. No glow, no gradient.
struct StepMedal: View {
    let award: StepAward
    var size: CGFloat = 64

    private var earned: Bool { !award.locked }
    private var rim: Color { earned ? MedalInk.goldRim : Sprint.s3 }
    private var face: Color { earned ? Sprint.gold : Sprint.s1 }
    private var ink: Color { earned ? MedalInk.goldInk : Sprint.faint }

    var body: some View {
        ZStack {
            switch award.family {
            case .day:
                ZStack(alignment: .top) {
                    RibbonTailsShape()
                        .fill(rim)
                        .frame(width: size * 0.6, height: size * 0.55)
                        .offset(y: size * 0.45)
                    medal(RosetteShape(), width: size * 0.8, height: size * 0.8, ring: 0.15)
                }
                .frame(width: size, height: size, alignment: .top)
            case .streak:
                ZStack {
                    medal(Circle(), width: size * 0.92, height: size * 0.92, ring: 0.2)
                    BeadRingShape(count: 20)
                        .fill(rim.opacity(earned ? 0.85 : 1))
                        .padding(size * 0.075)
                        .frame(width: size * 0.92, height: size * 0.92)
                }
            case .distance:
                medal(ShieldShape(), width: size * 0.84, height: size * 0.96, ring: 0.15, numberLift: 0.05)
            case .lifetime:
                medal(OctagonShape(), width: size * 0.94, height: size * 0.94, ring: 0.17)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    /// The layers every family shares, in `shape`.
    private func medal<S: Shape>(_ shape: S, width: CGFloat, height: CGFloat, ring: CGFloat, numberLift: CGFloat = 0) -> some View {
        let edge = size * 0.06
        return ZStack {
            shape.fill(rim)
            shape.fill(face).padding(edge)
            if earned {
                // Flat shading: the upper half of the face a step lighter.
                shape.fill(Color.white.opacity(0.16))
                    .padding(edge)
                    .mask {
                        VStack(spacing: 0) {
                            Rectangle()
                            Color.clear
                        }
                    }
            }
            shape.stroke(rim.opacity(earned ? 0.75 : 1), lineWidth: max(1, size * 0.022))
                .padding(size * ring)
            Text(award.mark)
                // Upright compressed figures, like every number (L3). Sized
                // from the medal, which already follows Dynamic Type.
                .font(.system(size: size * 0.28, weight: .black).width(.compressed))
                .monospacedDigit()
                .foregroundStyle(ink)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .frame(width: width * 0.6)
                .offset(y: -size * numberLift)
        }
        .frame(width: width, height: height)
    }
}

// MARK: - Shapes

/// A scalloped rosette: a circle whose edge rises and falls in lobes.
nonisolated struct RosetteShape: Shape {
    var lobes = 14
    var depth: CGFloat = 0.07

    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) / 2
        let steps = lobes * 12
        var p = Path()
        for i in 0...steps {
            let t = Double(i) / Double(steps) * 2 * Double.pi
            let wave = CGFloat(cos(Double(lobes) * t))
            let rr = r * (1 - depth / 2 + depth / 2 * wave)
            let pt = CGPoint(x: c.x + rr * CGFloat(sin(t)), y: c.y - rr * CGFloat(cos(t)))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }
}

/// Two ribbon tails with notched ends, hanging from the top centre.
nonisolated struct RibbonTailsShape: Shape {
    func path(in rect: CGRect) -> Path {
        let x = rect.minX, y = rect.minY, w = rect.width, h = rect.height
        var p = Path()
        // Left tail.
        p.move(to: CGPoint(x: x + w * 0.36, y: y))
        p.addLine(to: CGPoint(x: x + w * 0.56, y: y))
        p.addLine(to: CGPoint(x: x + w * 0.30, y: y + h))
        p.addLine(to: CGPoint(x: x + w * 0.19, y: y + h * 0.84))
        p.addLine(to: CGPoint(x: x + w * 0.04, y: y + h * 0.92))
        p.closeSubpath()
        // Right tail.
        p.move(to: CGPoint(x: x + w * 0.64, y: y))
        p.addLine(to: CGPoint(x: x + w * 0.44, y: y))
        p.addLine(to: CGPoint(x: x + w * 0.70, y: y + h))
        p.addLine(to: CGPoint(x: x + w * 0.81, y: y + h * 0.84))
        p.addLine(to: CGPoint(x: x + w * 0.96, y: y + h * 0.92))
        p.closeSubpath()
        return p
    }
}

/// A heraldic shield: flat shoulders curving to a point.
nonisolated struct ShieldShape: Shape {
    func path(in rect: CGRect) -> Path {
        let x = rect.minX, y = rect.minY, w = rect.width, h = rect.height
        var p = Path()
        p.move(to: CGPoint(x: x + w * 0.5, y: y))
        p.addQuadCurve(to: CGPoint(x: x + w, y: y + h * 0.13), control: CGPoint(x: x + w * 0.76, y: y + h * 0.1))
        p.addLine(to: CGPoint(x: x + w, y: y + h * 0.5))
        p.addQuadCurve(to: CGPoint(x: x + w * 0.5, y: y + h), control: CGPoint(x: x + w * 0.97, y: y + h * 0.84))
        p.addQuadCurve(to: CGPoint(x: x, y: y + h * 0.5), control: CGPoint(x: x + w * 0.03, y: y + h * 0.84))
        p.addLine(to: CGPoint(x: x, y: y + h * 0.13))
        p.addQuadCurve(to: CGPoint(x: x + w * 0.5, y: y), control: CGPoint(x: x + w * 0.24, y: y + h * 0.1))
        p.closeSubpath()
        return p
    }
}

/// A regular octagon with a flat top.
nonisolated struct OctagonShape: Shape {
    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) / 2
        var p = Path()
        for i in 0..<8 {
            let a = (Double(i) + 0.5) / 8 * 2 * Double.pi
            let pt = CGPoint(x: c.x + r * CGFloat(sin(a)), y: c.y - r * CGFloat(cos(a)))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }
}

/// Small beads in a ring just inside the edge, like a coin's milled rim.
nonisolated struct BeadRingShape: Shape {
    var count = 20

    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let side = min(rect.width, rect.height)
        let bead = side * 0.035
        let r = side / 2 - bead
        var p = Path()
        for i in 0..<count {
            let a = Double(i) / Double(count) * 2 * Double.pi
            let pt = CGPoint(x: c.x + r * CGFloat(sin(a)), y: c.y - r * CGFloat(cos(a)))
            p.addEllipse(in: CGRect(x: pt.x - bead, y: pt.y - bead, width: bead * 2, height: bead * 2))
        }
        return p
    }
}

// MARK: - The section

/// The awards grid on Steps: three across (two at accessibility sizes),
/// fixed-height cells, medal sizes that follow Dynamic Type.
struct StepAwardsSection: View {
    @State private var store = StepsStore.shared
    @State private var history = StepAwardHistory.shared
    @State private var open: StepAward?
    @ScaledMetric(relativeTo: .body) private var medalBase: CGFloat = 64
    @ScaledMetric(relativeTo: .caption2) private var statusHeight: CGFloat = 14
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let awards = StepAwards.all(store: store, history: history)
        let earned = awards.filter { !$0.locked }.count
        let medal = min(medalBase, 104)
        let columns = Array(repeating: GridItem(.flexible(), spacing: Space.g2, alignment: .top),
                            count: typeSize.isAccessibilitySize ? 2 : 3)
        VStack(alignment: .leading, spacing: Space.g3) {
            HStack(alignment: .firstTextBaseline) {
                Text("Awards").tM()
                Spacer(minLength: Space.g2)
                Text("\(earned) of \(awards.count) earned").tCap().monospacedDigit()
            }
            LazyVGrid(columns: columns, alignment: .center, spacing: Space.g4) {
                ForEach(awards) { a in
                    cell(a, medal: medal)
                }
            }
        }
        .panel()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("stepAwards")
        .sheet(item: $open) { StepAwardSheet(award: $0) }
        // Waits for Steps to ask for Health access first, so the first
        // read isn't an empty one.
        .task(id: store.loaded) {
            if store.loaded { await history.load() }
        }
    }

    private func cell(_ a: StepAward, medal: CGFloat) -> some View {
        Button { open = a } label: {
            VStack(spacing: Space.g2) {
                StepMedal(award: a, size: medal)
                Text(a.name)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(a.locked ? Sprint.muted : Color.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(2, reservesSpace: true)
                    .minimumScaleFactor(0.85)
                    .frame(maxWidth: .infinity)
                Group {
                    if a.locked {
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Sprint.s2)
                                Capsule().fill(Sprint.muted)
                                    .frame(width: geo.size.width * max(0, min(1, a.progress)))
                            }
                        }
                        .frame(width: medal * 0.7, height: 4)
                    } else {
                        Text(a.earnedShort ?? "")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Sprint.muted)
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
                .frame(height: statusHeight)
            }
            .padding(.vertical, Space.g1)
            .frame(maxWidth: .infinity, minHeight: Space.minHit)
            .contentShape(.rect)
        }
        .pressFeel()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(a.locked ? "\(a.name), not yet earned" : "\(a.name), earned")
        .accessibilityValue(a.locked ? a.toGo : (a.earned ?? ""))
        .accessibilityHint("Shows what it is")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("stepAward-\(a.id)")
    }
}

// MARK: - The sheet

/// One award: the medal big, what it is, and when you earned it or how far
/// there is to go.
struct StepAwardSheet: View {
    let award: StepAward
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = Motion.uiTesting

    var body: some View {
        ScrollView {
            VStack(spacing: Space.g4) {
                HStack {
                    Spacer()
                    CloseButton { dismiss() }
                }
                StepMedal(award: award, size: 136)
                    .scaleEffect(appeared || reduceMotion ? 1 : 0.7)
                    .opacity(appeared ? 1 : 0)
                VStack(spacing: Space.g1) {
                    Caps(text: award.locked ? "Not yet" : "Earned", color: award.locked ? Sprint.muted : Sprint.gold)
                    Text(award.name)
                        .font(.display(32, .heavy))
                        .textCase(.uppercase)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                if let earned = award.earned {
                    Text(earned)
                        .font(.title3.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    VStack(spacing: Space.g2) {
                        HStack(spacing: Space.g3) {
                            Bar(value: award.progress, tint: Color.white.opacity(0.75), height: 8)
                            Text("\(Int((max(0, min(1, award.progress)) * 100).rounded()))%")
                                .font(.subheadline.weight(.bold)).monospacedDigit()
                                .foregroundStyle(Sprint.muted)
                                .fixedSize()
                        }
                        .frame(maxWidth: 280)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Progress")
                        .accessibilityValue("\(Int((max(0, min(1, award.progress)) * 100).rounded())) percent")
                        Text(award.toGo)
                            .font(.subheadline.weight(.semibold))
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                VStack(alignment: .leading, spacing: Space.g3) {
                    VStack(alignment: .leading, spacing: Space.g1) {
                        Caps(text: "What it is")
                        Text(award.rule).font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    VStack(alignment: .leading, spacing: Space.g1) {
                        Caps(text: "How it's counted")
                        Text(award.source).tSub()
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .card()
                if let earned = award.earned {
                    ShareLink(item: "\(award.name) on Bruut. \(earned).") {
                        Label("Share", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(.sprint(.secondary, .medium))
                }
            }
            .padding(.horizontal, Space.g4)
            .padding(.top, Space.g3)
            .padding(.bottom, Space.g4)
        }
        .scrollIndicators(.hidden)
        .background(Sprint.bg)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .onAppear {
            // Earned medals land with a haptic; locked ones just show.
            if !award.locked && !Motion.uiTesting { Feel.entered() }
            if reduceMotion {
                appeared = true
            } else {
                // Bounce is for celebrations: an earned medal. A locked one settles.
                withAnimation(award.locked ? Motion.settle : Motion.bounce) { appeared = true }
            }
        }
    }
}
