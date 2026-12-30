import Foundation

/// One lift's real history, the way the strength time machine reads it:
/// one point per workout, never anything in between.
///
/// - Top set: the session's heaviest weight, ties going to the most reps
///   (the least help for assisted lifts, the most reps for bodyweight). A
///   one-side lift counts its weaker side's reps.
/// - Est. 1RM: the session's best estimate, only from sets of 1 to 10 reps,
///   worked out by `SmartSets.estimatedMax` (Epley) like everywhere else. A
///   session with no such set has no estimate and no point on that chart.
/// - Volume: weight × reps over every set, counted by `Lift.volume(of:)`,
///   the same as the workout summary and the log: both hands for a pair of
///   dumbbells, one for a single bell or a one-side lift.
/// - Reps at: the most reps done at one exact weight in the session, for
///   one of the lift's key weights. Sessions without that weight are left
///   out.
///
/// Dumbbell weights stay per hand ("75 lb each"); only volume is a total.
/// Built once per lift and kept in view state, so scrubbing never sorts or
/// groups anything.
struct LiftSeries {
    /// What the chart plots. Each has one meaning, never a blend.
    nonisolated enum Metric: String, CaseIterable, Identifiable, Sendable {
        case topSet, estimate, volume, repsAt
        var id: Self { self }

        var title: String {
            switch self {
            case .topSet: "Top set"
            case .estimate: "Est. 1RM"
            case .volume: "Volume"
            case .repsAt: "Reps at"
            }
        }
    }

    /// How a long span is thinned once it has too many sessions to read.
    nonisolated enum Thinning: Sendable {
        case week, month

        var component: Calendar.Component { self == .week ? .weekOfYear : .month }
        /// "Best session each week".
        var note: String { self == .week ? "Best session each week" : "Best session each month" }
    }

    /// How far back the chart looks, counted from today.
    nonisolated enum Span: String, CaseIterable, Identifiable, Sendable {
        case month, threeMonths, year, all
        var id: Self { self }

        var short: String {
            switch self {
            case .month: "1M"
            case .threeMonths: "3M"
            case .year: "1Y"
            case .all: "All"
            }
        }

        var spoken: String {
            switch self {
            case .month: "Last month"
            case .threeMonths: "Last 3 months"
            case .year: "Last year"
            case .all: "All time"
            }
        }

        /// The first moment inside the span, or nil for all time.
        func start(now: Date, calendar: Calendar) -> Date? {
            switch self {
            case .month: return calendar.date(byAdding: .month, value: -1, to: now)
            case .threeMonths: return calendar.date(byAdding: .month, value: -3, to: now)
            case .year: return calendar.date(byAdding: .year, value: -1, to: now)
            case .all: return nil
            }
        }

        /// What the span thins to past `LiftSeries.thinAbove` sessions: the
        /// best session of each week for a year, of each month for all
        /// time. The short spans keep every session.
        var thinning: Thinning? {
            switch self {
            case .year: .week
            case .all: .month
            case .month, .threeMonths: nil
            }
        }
    }

    /// A set's weight and the reps that count: the weaker side's for a
    /// one-side lift.
    nonisolated struct SetLine: Hashable, Sendable {
        let weight: Int
        let reps: Int
    }

    /// One workout's sets of this lift.
    nonisolated struct Session: Identifiable, Hashable, Sendable {
        /// The workout's own time, shared by all its sets.
        let date: Date
        let top: SetLine
        /// Best estimated max from sets of 1 to 10 reps; nil when none.
        let estimate: Int?
        /// The set the estimate came from.
        let estimateFrom: SetLine?
        let volume: Int
        let setCount: Int
        /// A set in it was saved as a record.
        let record: Bool
        /// The sets in the order they were done.
        let sets: [LoggedSet]
        var id: Date { date }
    }

    /// One plotted session for one metric and span. `id` is its place in
    /// the span, oldest first.
    nonisolated struct Point: Identifiable, Hashable, Sendable {
        let id: Int
        let session: Session
        let value: Double
        /// Against the session before it, inside the span or not. Nil for
        /// the first session ever with this metric.
        let change: Double?
        /// Against the first point in the span; 0 for the first point.
        let sinceFirst: Double
        /// A new all-time best for this metric: better than every session
        /// before it, in the span or not. Never the first session logged,
        /// which is the baseline. The chart draws these in gold.
        var best = false
        var date: Date { session.date }
    }

    /// The points a chart draws, and how they were thinned, if they were.
    nonisolated struct Plot: Sendable {
        let points: [Point]
        let thinned: Thinning?
    }

    /// A session's top set against the one before it.
    nonisolated enum Change: Equatable, Sendable {
        /// The first session logged: nothing to compare with.
        case first
        case up(String)
        case same
        case down(String)
    }

    /// Past this many sessions a year or all-time chart thins to the best
    /// session of each week or month, so points stay far enough apart to
    /// scrub one at a time.
    static let thinAbove = 60

    let lift: Lift
    let rule: LiftHistory.Rule
    /// Oldest first.
    let sessions: [Session]
    /// Each workout's drop sets, by the workout's time, for showing under
    /// their sets only: never part of `sessions`, so no chart, best or
    /// record reads them.
    var drops: [Date: [DropLine]] = [:]

    var isEmpty: Bool { sessions.isEmpty }

    /// Every saved set of the lift, oldest workout first.
    var allSets: [LoggedSet] { sessions.flatMap(\.sets) }

    // MARK: Building

    /// The series for the lift sheet: this phone's sets, or under UI tests
    /// a fixed demo history drawn from the demo lift's trend, so the
    /// screenshots show the time machine with the same numbers every run.
    static func forSheet(_ lift: Lift) -> LiftSeries {
        var series = build(Motion.uiTesting ? demoSets(for: lift) : LiftHistory.compatibleSets(for: lift), lift: lift)
        if !Motion.uiTesting {
            let rows = LiftHistory.compatible(LiftHistory.drops(for: lift.name), with: lift)
            let byWorkout = Dictionary(grouping: rows, by: { $0.date })
            series.drops = byWorkout.mapValues { LiftHistory.dropLines($0) }.filter { !$0.value.isEmpty }
        }
        return series
    }

    static func build(_ sets: [LoggedSet], lift: Lift) -> LiftSeries {
        let rule = LiftHistory.rule(lift)
        let estimates = hasEstimate(lift, rule)
        let byWorkout = Dictionary(grouping: sets, by: { $0.date })
        var sessions: [Session] = []
        for date in byWorkout.keys.sorted() {
            let list = (byWorkout[date] ?? []).sorted { $0.position < $1.position }
            if let s = session(date: date, sets: list, lift: lift, rule: rule, estimates: estimates) {
                sessions.append(s)
            }
        }
        return LiftSeries(lift: lift, rule: rule, sessions: sessions)
    }

    private static func session(date: Date, sets: [LoggedSet], lift: Lift, rule: LiftHistory.Rule, estimates: Bool) -> Session? {
        let lines = sets.map { Self.line($0, lift: lift) }
        guard let best = Self.top(of: lines, rule: rule) else { return nil }
        var estimate: Int?
        var from: SetLine?
        if estimates {
            for l in lines {
                if let e = SmartSets.estimatedMax(weight: l.weight, reps: l.reps), e > (estimate ?? 0) {
                    estimate = e
                    from = l
                }
            }
        }
        let volume = sets.reduce(0) { $0 + lift.volume(of: entry($1)) }
        return Session(date: date, top: best, estimate: estimate, estimateFrom: from, volume: volume,
                       setCount: sets.count, record: sets.contains { $0.record }, sets: sets)
    }

    /// The reps that count: the weaker side's for a one-side lift.
    static func line(_ s: LoggedSet, lift: Lift) -> SetLine {
        SetLine(weight: s.weight, reps: lift.unilateral ? min(s.reps, s.repsRight ?? s.reps) : s.reps)
    }

    func line(_ s: LoggedSet) -> SetLine { Self.line(s, lift: lift) }

    /// A saved set as the logger's set, so volume is counted by the same
    /// code as the workout summary.
    static func entry(_ s: LoggedSet) -> SetEntry {
        SetEntry(weight: s.weight, reps: s.reps, prevWeight: 0, prevReps: 0, repsRight: s.repsRight)
    }

    /// One set's volume, counted like the workout summary counts it.
    func volume(of s: LoggedSet) -> Int { lift.volume(of: Self.entry(s)) }

    /// True when `a` is a better top set than `b`.
    static func isBetter(_ a: SetLine, than b: SetLine, rule: LiftHistory.Rule) -> Bool {
        switch rule {
        case .load: return a.weight > b.weight || (a.weight == b.weight && a.reps > b.reps)
        case .assist: return a.weight < b.weight || (a.weight == b.weight && a.reps > b.reps)
        case .reps: return a.reps > b.reps || (a.reps == b.reps && a.weight > b.weight)
        }
    }

    /// The best set by the lift's rule, from sets with reps where there are
    /// any. The first of equal sets wins.
    static func top(of lines: [SetLine], rule: LiftHistory.Rule) -> SetLine? {
        let counted = lines.filter { $0.reps > 0 }
        var best: SetLine?
        for l in counted.isEmpty ? lines : counted {
            if let b = best, !isBetter(l, than: b, rule: rule) { continue }
            best = l
        }
        return best
    }

    private static func hasEstimate(_ lift: Lift, _ rule: LiftHistory.Rule) -> Bool {
        // A band's number is its level, never pounds to work a max out from.
        rule == .load && lift.equipment != .weighted && lift.equipment != .band
    }

    // MARK: Metrics

    /// An estimated max only means something for a lift that moves a load.
    var hasEstimate: Bool { Self.hasEstimate(lift, rule) }

    /// The chart's metric chips for this lift. Reps at a weight only when
    /// some weight was done in at least two sessions.
    var metrics: [Metric] {
        var out: [Metric] = hasEstimate ? [.topSet, .estimate, .volume] : countsVolume ? [.topSet, .volume] : [.topSet]
        if !keyWeights().isEmpty { out.append(.repsAt) }
        return out
    }

    /// Volume only means weight moved for kit that loads a weight: a
    /// bodyweight lift's "volume" would be your body weight times reps, so
    /// it's left out, as the Muscles screen leaves it out. A band's level is
    /// no weight either.
    var countsVolume: Bool { ![Equipment.bodyweight, .weighted, .assisted, .band].contains(lift.equipment) }

    /// Logged by band level (`BandLevel`), not by weight.
    var isBand: Bool { lift.equipment == .band }

    /// Whether a bigger number is better: not for an assisted lift's top
    /// set, where less help is the progress.
    func higherIsBetter(_ metric: Metric) -> Bool {
        !(metric == .topSet && rule == .assist)
    }

    /// A session's value for a metric, as charts, heroes and changes show
    /// it: in your unit (`shown`). Weights are still compared in stored
    /// pounds, so nothing about which session is best changes.
    func value(_ metric: Metric, of s: Session, at weight: Int? = nil) -> Double? {
        rawValue(metric, of: s, at: weight).map { shown(metric, $0) }
    }

    /// The same in stored pounds.
    func rawValue(_ metric: Metric, of s: Session, at weight: Int? = nil) -> Double? {
        switch metric {
        case .topSet: return Double(rule == .reps ? s.top.reps : s.top.weight)
        case .estimate: return s.estimate.map { Double($0) }
        case .volume: return Double(s.volume)
        case .repsAt:
            guard let weight else { return nil }
            let most = s.sets.filter { $0.weight == weight }.map { line($0).reps }.max() ?? 0
            return most > 0 ? Double(most) : nil
        }
    }

    /// The weights worth a "reps at" chart: done in the most sessions (at
    /// least two), up to `limit`, then heaviest first. Lifts that move a
    /// load only; a weight of 0 never counts.
    func keyWeights(limit: Int = 4) -> [Int] {
        guard rule == .load else { return [] }
        var count: [Int: Int] = [:]
        for s in sessions {
            for w in Set(s.sets.filter { $0.reps > 0 }.map(\.weight)) where w > 0 {
                count[w, default: 0] += 1
            }
        }
        let picked = count.filter { $0.value >= 2 }
            .sorted { a, b in a.value != b.value ? a.value > b.value : a.key > b.key }
            .prefix(limit)
            .map(\.key)
        return picked.sorted(by: >)
    }

    // MARK: Spans

    func inSpan(_ span: Span, now: Date = .now, calendar: Calendar = .current) -> [Session] {
        guard let start = span.start(now: now, calendar: calendar) else { return sessions }
        return sessions.filter { $0.date >= start }
    }

    /// The shortest span with at least two sessions in it, so a sparse
    /// history still shows a line; all time when nothing shorter has two.
    /// One month is offered but never opened on: too few points to read.
    func defaultSpan(now: Date = .now, calendar: Calendar = .current) -> Span {
        for span in [Span.threeMonths, .year] where inSpan(span, now: now, calendar: calendar).count >= 2 {
            return span
        }
        return .all
    }

    /// The plotted sessions for a metric and span, oldest first, each with
    /// its change against the session before and the first in the span.
    /// Sessions with no value for the metric are left out, never filled in.
    func points(_ metric: Metric, in span: Span, at weight: Int? = nil,
                now: Date = .now, calendar: Calendar = .current) -> [Point] {
        let start = span.start(now: now, calendar: calendar)
        let up = higherIsBetter(metric)
        var out: [Point] = []
        var previous: Double?
        var first: Double?
        var top: Double?
        for s in sessions {
            guard let v = value(metric, of: s, at: weight) else { continue }
            let isBest = top.map { up ? v > $0 : v < $0 } ?? false
            if start.map({ s.date >= $0 }) ?? true {
                let base = first ?? v
                first = base
                out.append(Point(id: out.count, session: s, value: v, change: previous.map { v - $0 },
                                 sinceFirst: v - base, best: isBest))
            }
            previous = v
            top = top.map { up ? max($0, v) : min($0, v) } ?? v
        }
        return out
    }

    /// What the chart draws: `points`, thinned to the best session of each
    /// week or month when a long span has more than `thinAbove`.
    func plot(_ metric: Metric, in span: Span, at weight: Int? = nil,
              now: Date = .now, calendar: Calendar = .current) -> Plot {
        let all = points(metric, in: span, at: weight, now: now, calendar: calendar)
        guard all.count > Self.thinAbove, let t = span.thinning else { return Plot(points: all, thinned: nil) }
        return Plot(points: Self.thin(all, by: t, calendar: calendar, higherIsBetter: higherIsBetter(metric)), thinned: t)
    }

    /// The best point of each week or month, still a real session each.
    /// Ties go to the newer session. A kept point keeps its own change
    /// against the session before it; "since" restarts from the first kept.
    static func thin(_ points: [Point], by t: Thinning, calendar: Calendar, higherIsBetter: Bool) -> [Point] {
        var kept: [Point] = []
        var lastKey: Date?
        for p in points {
            let key = calendar.dateInterval(of: t.component, for: p.date)?.start ?? p.date
            if let lastKey, lastKey == key, let held = kept.last {
                let heldBetter = higherIsBetter ? held.value > p.value : held.value < p.value
                if !heldBetter { kept[kept.count - 1] = p }
            } else {
                lastKey = key
                kept.append(p)
            }
        }
        let base = kept.first?.value ?? 0
        return kept.enumerated().map { i, p in
            Point(id: i, session: p.session, value: p.value, change: p.change, sinceFirst: p.value - base, best: p.best)
        }
    }

    // MARK: Bests

    /// The session with the best top set ever, the first time it was done.
    var bestSet: Session? {
        var best: Session?
        for s in sessions {
            if let b = best, !Self.isBetter(s.top, than: b.top, rule: rule) { continue }
            best = s
        }
        return best
    }

    /// The session with the highest estimated max, the first time it was reached.
    var bestEstimate: Session? {
        var best: Session?
        for s in sessions {
            guard let e = s.estimate else { continue }
            if let b = best?.estimate, e <= b { continue }
            best = s
        }
        return best
    }

    var mostVolume: Session? {
        var best: Session?
        for s in sessions where s.volume > (best?.volume ?? -1) { best = s }
        return best
    }

    // MARK: Hero

    /// What the History hero leads with: the best estimated max for a lift
    /// that moves a load, else the best top set (most reps, least help,
    /// most added).
    var heroMetric: Metric { hasEstimate ? .estimate : .topSet }

    /// The best value of a metric from the sessions on or before `date`
    /// (all of them for nil), and the session that first reached it.
    func best(_ metric: Metric, through date: Date? = nil) -> (session: Session, value: Double)? {
        let up = higherIsBetter(metric)
        var out: (session: Session, value: Double)?
        for s in sessions {
            if let date, s.date > date { break }
            guard let v = value(metric, of: s) else { continue }
            if let b = out, !(up ? v > b.value : v < b.value) { continue }
            out = (session: s, value: v)
        }
        return out
    }

    /// How much the best improved in the last `days`: today's best against
    /// the best on record `days` ago, positive when better (less help
    /// counts as better). 0 when it held. Nil when nothing was logged
    /// before then, so there's nothing honest to compare with.
    func improvement(_ metric: Metric, days: Int, now: Date = .now, calendar: Calendar = .current) -> Double? {
        guard let cut = calendar.date(byAdding: .day, value: -days, to: now),
              let then = best(metric, through: cut), let current = best(metric) else { return nil }
        return higherIsBetter(metric) ? current.value - then.value : then.value - current.value
    }

    // MARK: Session against session

    /// A top set against the one before it: heavier (or less help), more
    /// reps at the same weight, or the same. "+5 lb", "+2 reps", "−5 lb".
    static func compare(_ now: SetLine, to before: SetLine, rule: LiftHistory.Rule, unit: String,
                        weightUnit: WeightUnit = Units.current) -> Change {
        let reps: (Int) -> String = { count in
            if unit == "sec" { return "\(abs(count)) sec" }
            return abs(count) == 1 ? "1 rep" : "\(abs(count)) reps"
        }
        if unit == bandUnit, now.weight != before.weight {
            let d = now.weight - before.weight
            return d > 0 ? .up("+" + bands(d)) : .down("−" + bands(d))
        }
        switch rule {
        case .reps:
            let d = now.reps - before.reps
            return d > 0 ? .up("+" + reps(d)) : d < 0 ? .down("−" + reps(d)) : .same
        case .assist:
            let less = before.weight - now.weight
            let gap = Units.gap(before.weight, now.weight, weightUnit)
            if less > 0 { return .up("\(gap) \(weightUnit.symbol) less help") }
            if less < 0 { return .down("\(gap) \(weightUnit.symbol) more help") }
        case .load:
            let d = now.weight - before.weight
            let gap = Units.gap(now.weight, before.weight, weightUnit)
            if d > 0 { return .up("+\(gap) \(unit)") }
            if d < 0 { return .down("−\(gap) \(unit)") }
        }
        let d = now.reps - before.reps
        return d > 0 ? .up("+" + reps(d)) : d < 0 ? .down("−" + reps(d)) : .same
    }

    /// The session's top set against the session before it.
    func change(of session: Session) -> Change {
        guard let i = sessions.firstIndex(where: { $0.date == session.date }), i > 0 else { return .first }
        return Self.compare(session.top, to: sessions[i - 1].top, rule: rule, unit: unit(.topSet))
    }

    /// The set in a session the Plate Wall hangs as its record: the top set
    /// among the ones saved as records, picked the way the Done screen and
    /// the wall pick it. Nil when none was a record.
    func recordIndex(in session: Session) -> Int? {
        let flagged = session.sets.indices.filter { session.sets[$0].record }
        guard !flagged.isEmpty,
              let top = CompletionReport.topSet(flagged.map { Self.entry(session.sets[$0]) }, lift: lift) else { return nil }
        return flagged.first { session.sets[$0].weight == top.weight && session.sets[$0].reps == top.reps
            && session.sets[$0].repsRight == top.repsRight }
    }

    /// The index of the session's top set in its sets.
    func topIndex(in session: Session) -> Int? {
        session.sets.firstIndex { line($0) == session.top }
    }

    /// Change in estimated max over the last `weeks`: the newest session's
    /// estimate against the first one's inside the window. Nil without two
    /// sessions with an estimate in it.
    func estimateChange(weeks: Int = 12, now: Date = .now, calendar: Calendar = .current) -> Int? {
        guard let start = calendar.date(byAdding: .day, value: -7 * weeks, to: now) else { return nil }
        let inWindow = sessions.filter { $0.date >= start }.compactMap(\.estimate)
        guard inWindow.count >= 2, let first = inWindow.first, let last = inWindow.last else { return nil }
        return last - first
    }

    // MARK: Words

    /// What a band's level counts in, where a weight has its pounds.
    static let bandUnit = "band"

    /// "1 band", "2 bands".
    static func bands(_ n: Int) -> String { countLabel(abs(n), bandUnit) }

    /// A metric's number and its unit as a page prints them: "241" and "lb",
    /// or a band by its level, which has no unit: "Band 3".
    func amount(_ metric: Metric, _ v: Double) -> (value: String, unit: String?) {
        if isBand, metric == .topSet { return (value: "Band \(BandLevel.clamp(Int(v.rounded())))", unit: nil) }
        return (value: Self.valueText(v), unit: unit(metric))
    }

    /// The same on one line: "241 lb", "Band 3".
    func amountText(_ metric: Metric, _ v: Double) -> String {
        let a = amount(metric, v)
        return a.value + (a.unit.map { " " + $0 } ?? "")
    }

    /// How far a metric moved, without its sign: "15 lb", "1 band".
    func gapText(_ metric: Metric, _ v: Double) -> String {
        if isBand, metric == .topSet { return Self.bands(Int(v.rounded())) }
        return "\(Self.valueText(abs(v))) \(unit(metric))"
    }

    /// The unit after a metric's number.
    func unit(_ metric: Metric) -> String { unit(metric, Units.current) }

    func unit(_ metric: Metric, _ weightUnit: WeightUnit) -> String {
        let u = weightUnit.symbol
        switch metric {
        case .topSet:
            switch lift.equipment {
            case .bodyweight: return lift.isTimedHold ? "sec" : "reps"
            case .assisted: return "\(u) assist"
            case .weighted: return "\(u) added"
            case .band: return Self.bandUnit
            default: return lift.isPair ? "\(u) each hand" : u
            }
        case .estimate: return lift.isPair ? "\(u) each hand" : u
        case .volume: return u
        case .repsAt: return "reps"
        }
    }

    /// A metric's value as it's shown: weights in your unit (kilograms on
    /// the half-kilo grid, volume in whole kilograms), reps as they are.
    func shown(_ metric: Metric, _ v: Double, _ weightUnit: WeightUnit = Units.current) -> Double {
        guard weightUnit == .kg else { return v }
        switch metric {
        case .topSet: return rule == .reps || isBand ? v : Units.value(Int(v.rounded()), .kg)
        case .estimate: return Units.value(Int(v.rounded()), .kg)
        case .volume: return Double(Units.whole(Int(v.rounded()), .kg))
        case .repsAt: return v
        }
    }

    /// The caption over the readout's number. Estimates say so; a pair's
    /// volume says both bells count.
    func caption(_ metric: Metric, at weight: Int? = nil) -> String {
        switch metric {
        case .topSet: return lift.isTimedHold ? "Longest hold" : "Top set"
        case .estimate: return "Est. 1RM · estimate"
        case .volume:
            guard lift.isPair else { return "Volume · weight × reps" }
            return lift.equipment == .kettlebell ? "Volume · both bells" : "Volume · both dumbbells"
        case .repsAt:
            return weight.map { "Most reps at \(lift.weightText($0))" } ?? "Most reps at one weight"
        }
    }

    /// "75 lb each hand × 10", "225 lb × 5", "+25 lb × 8", "40 lb assist × 6", "12 reps".
    func setText(_ l: SetLine) -> String {
        if lift.isTimedHold { return "\(l.reps) sec" }
        return lift.equipment == .bodyweight ? "\(l.reps) reps" : "\(lift.weightText(l.weight)) × \(l.reps)"
    }

    /// "75 × 10", or "12 reps" for bodyweight.
    func compactSet(_ l: SetLine) -> String {
        let w = Units.number(l.weight)
        switch lift.equipment {
        case .bodyweight: return lift.isTimedHold ? "\(l.reps) sec" : "\(l.reps) reps"
        case .weighted: return "+\(w) × \(l.reps)"
        case .band: return "Band \(BandLevel.clamp(l.weight)) × \(l.reps)"
        default: return "\(w) × \(l.reps)"
        }
    }

    /// The same set for VoiceOver: "75 pounds each, 10 reps".
    func spokenSet(_ l: SetLine) -> String {
        if lift.isTimedHold { return countLabel(l.reps, "second") }
        guard lift.equipment != .bodyweight else { return "\(l.reps) reps" }
        let weight = Units.current == .kg ? lift.weightText(l.weight).replacingOccurrences(of: "kg", with: "kilograms")
            : lift.weightText(l.weight).replacingOccurrences(of: "lb", with: "pounds")
        return "\(weight), \(l.reps) \(l.reps == 1 ? "rep" : "reps")"
    }

    /// A set in a session row: "75×10", "50×8/10" left and right, "12".
    func chipText(_ s: LoggedSet) -> String {
        let reps = lift.unilateral ? "\(s.reps)/\(s.repsRight ?? s.reps)" : "\(s.reps)"
        let w = Units.number(s.weight)
        switch lift.equipment {
        case .bodyweight: return lift.isTimedHold ? reps + " sec" : reps
        case .weighted: return "+\(w)×\(reps)"
        case .band: return "Band \(BandLevel.clamp(s.weight))×\(reps)"
        default: return "\(w)×\(reps)"
        }
    }

    /// "1,250", or "102.5" for a kilogram weight on the half.
    static func valueText(_ v: Double) -> String {
        Units.current == .kg && abs(v - v.rounded()) >= 0.05 ? Units.trim(v) : Int(v.rounded()).formatted()
    }

    /// "+5", "−1,250", "+2.5", or nil when nothing changed.
    static func delta(_ d: Double) -> String? {
        if Units.current == .kg, abs(d) >= 0.25, abs(d - d.rounded()) >= 0.05 { return (d > 0 ? "+" : "−") + Units.trim(abs(d)) }
        let n = Int(d.rounded())
        guard n != 0 else { return nil }
        return (n > 0 ? "+" : "−") + abs(n).formatted()
    }

    /// "Fri, Nov 27", with the year when it isn't this year's.
    static func dayText(_ date: Date, now: Date = .now) -> String {
        if Calendar.current.isDate(date, equalTo: now, toGranularity: .year) {
            return date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        }
        return date.formatted(.dateTime.month(.abbreviated).day().year())
    }

    /// "Nov 27", with the year when it isn't this year's.
    static func shortDay(_ date: Date, now: Date = .now) -> String {
        if Calendar.current.isDate(date, equalTo: now, toGranularity: .year) {
            return date.formatted(.dateTime.month(.abbreviated).day())
        }
        return date.formatted(.dateTime.month(.abbreviated).day().year())
    }

    static func spokenDay(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.wide).month(.wide).day().year())
    }

    // MARK: UI test demo

    /// A fixed history for UI tests only, made from the demo lift's trend:
    /// a session every 9 days ending two days ago, the top set worked back
    /// from each trend value, a record wherever the top weight first goes
    /// up. Never shown outside `-uiTesting`.
    static func demoSets(for lift: Lift, now: Date = .now) -> [LoggedSet] {
        guard lift.equipment.hasWeight, !lift.trend.isEmpty else { return [] }
        let cal = Calendar.current
        let end = cal.date(byAdding: .hour, value: 18, to: cal.startOfDay(for: now)) ?? now
        let reps = max(1, lift.reps)
        let count = lift.trend.count
        var out: [LoggedSet] = []
        var heaviest = 0
        for (i, e1) in lift.trend.enumerated() {
            let date = cal.date(byAdding: .day, value: -2 - 9 * (count - 1 - i), to: end) ?? end
            let heavy = max(5, Int((e1 / (1 + Double(min(reps, 10)) / 30) / 5).rounded()) * 5)
            let record = i > 0 && heavy > heaviest
            heaviest = max(heaviest, heavy)
            for j in 0..<max(1, lift.sets) {
                let r = max(1, reps - j / 2)
                out.append(LoggedSet(lift: lift.name, date: date, position: j, weight: j < 2 ? heavy : heavy - 5, reps: r,
                                     repsRight: lift.unilateral ? r : nil, rpe: nil, record: record && j == 0))
            }
        }
        return out
    }
}
