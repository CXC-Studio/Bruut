import Foundation

/// What the Done screen says about each lift, beyond the totals in
/// `WorkoutSummary`: the record shown on the gold award, the other records,
/// each lift against its last real session, and what progression will start
/// it on next time. Worked out once from the finished workout's lifts and
/// sets. Everything it compares with (`lift.history`, `lift.best`) was read
/// when the workout began, so today is never compared with itself.
struct CompletionReport {
    /// A lift's top set against the top set of its last session.
    struct Trend: Equatable {
        enum Kind: Equatable { case up, same, down, first }
        let kind: Kind
        /// "+5 lb", "+2 reps", "5 lb less help", "Same", "−5 lb", "Baseline".
        let short: String
        /// For VoiceOver: "up 5 lb on last time".
        let spoken: String
    }

    /// One lift of the workout, in a compact row.
    struct LiftRow: Identifiable {
        let id: String
        let lift: String
        /// Sets ticked, and sets the lift had.
        let sets: Int
        let planned: Int
        /// "75 lb each × 10", or nil when the lift was skipped.
        let best: String?
        let record: Bool
        /// Nil when the lift was skipped.
        let trend: Trend?
        /// The lift's icon on its row.
        let glyph: EquipmentGlyph.Kind
        /// "4 × 6": sets ticked by the top set's reps. Empty when skipped.
        let scheme: String
        /// The top set's number as a lift row shows it: "230", "BW", "+25".
        /// Empty when skipped.
        let top: String
        /// "each" for a dumbbell pair, "assist" for an assisted lift.
        let unit: String?
        var skipped: Bool { sets == 0 }
        /// "3 of 4 sets"
        var setsText: String { "\(sets) of \(planned) \(planned == 1 ? "set" : "sets")" }
    }

    /// A set that beat the lift's best from before this workout.
    struct RecordRow: Identifiable {
        /// Which rule the record passed, in the order the award prefers them.
        enum Kind: Int, Comparable {
            case heavier = 0, lessHelp, moreReps, estimatedMax, other
            static func < (a: Kind, b: Kind) -> Bool { a.rawValue < b.rawValue }
        }

        var id: String { lift }
        let lift: String
        /// "75 lb each × 10"
        let set: String
        /// "was 70 × 10", "est. max 276 lb, was 270", "was 12 reps".
        let was: String
        /// The whole sentence from `RecordWording`, for VoiceOver.
        let line: String
        let kind: Kind
        /// How far past the old number, as a fraction of it (0.07 is 7%).
        let gain: Double
        /// The lift's place in the workout.
        let order: Int
    }

    /// One suggestion for the lift's next session.
    struct NextLine: Identifiable {
        var id: String { lift }
        let lift: String
        /// "Go up: 80 lb each × 10", "Repeat 75 lb each until every set hits 10".
        let text: String
        /// "Go up", "Less help", "One more rep", "Repeat".
        let verdict: String
        let glyph: EquipmentGlyph.Kind
        /// "3 × 10", or "3 sets" when the reps differ.
        let scheme: String
        /// The first set's number: "80", "BW", "+25".
        let top: String
        /// "each" for a dumbbell pair, "assist" for an assisted lift.
        let unit: String?
    }

    /// What progression suggests, worked out once: the sentence, and the
    /// parts a lift row shows.
    struct NextPlan {
        let text: String
        let verdict: String
        let scheme: String
        /// The first set's weight.
        let weight: Int
    }

    /// Lifts trained in workout order, then the skipped ones.
    let rows: [LiftRow]
    /// Best first: see `rank(_:)`.
    let records: [RecordRow]
    let next: [NextLine]

    static let empty = CompletionReport(rows: [], records: [], next: [])

    /// The record on the large gold award.
    var plate: RecordRow? { records.first }
    /// The records listed under the award.
    var otherRecords: [RecordRow] { Array(records.dropFirst()) }
    /// Lifts with at least one set ticked, of the lifts in the workout; the
    /// same definitions `WorkoutSummary` uses.
    var liftsDone: Int { rows.filter { !$0.skipped }.count }
    var liftsPlanned: Int { rows.count }
    var sets: Int { rows.reduce(0) { $0 + $1.sets } }

    // MARK: Building

    /// - Parameters:
    ///   - programLifts: ids of lifts whose sets a program sets; they get no
    ///     "next time" line, since the program picks them.
    ///   - kit: the kit for an equipment kind; Settings' kit when nil.
    static func make(lifts: [Lift], sets: [String: [SetEntry]], programLifts: Set<String> = [],
                     kit: (@MainActor (Equipment) -> Progression.Kit)? = nil) -> CompletionReport {
        var trained: [LiftRow] = []
        var skipped: [LiftRow] = []
        var records: [RecordRow] = []
        var next: [NextLine] = []
        for (order, lift) in lifts.enumerated() {
            let list = sets[lift.id] ?? []
            let done = list.filter(\.done)
            guard let top = topSet(done, lift: lift) else {
                skipped.append(LiftRow(id: lift.id, lift: lift.name, sets: 0, planned: list.count,
                                       best: nil, record: false, trend: nil,
                                       glyph: lift.glyph, scheme: "", top: "", unit: nil))
                continue
            }
            var isRecord = false
            if let best = topSet(done.filter(\.isRecord), lift: lift) {
                isRecord = true
                records.append(record(best, lift: lift, order: order))
            }
            trained.append(LiftRow(id: lift.id, lift: lift.name, sets: done.count, planned: list.count,
                                   best: setText(top, lift: lift), record: isRecord, trend: trend(top, lift: lift),
                                   glyph: lift.glyph, scheme: "\(done.count) × \(repsText(top, lift: lift))",
                                   top: number(top.weight, lift: lift), unit: unit(lift)))
            if !programLifts.contains(lift.id) {
                let k = kit?(lift.equipment) ?? Progression.kit(for: lift.equipment)
                if let n = nextPlan(done: done, planned: list.count, lift: lift, kit: k) {
                    next.append(NextLine(lift: lift.name, text: n.text, verdict: n.verdict, glyph: lift.glyph,
                                         scheme: n.scheme, top: number(n.weight, lift: lift), unit: unit(lift)))
                }
            }
        }
        return CompletionReport(rows: trained + skipped, records: rank(records), next: next)
    }

    /// The award goes to the strongest kind of record: a heavier weight, then
    /// less help, then more reps (at the same weight, or bodyweight), then a
    /// higher estimated max. Within a kind, the biggest step past the old
    /// number as a fraction of it; then the earlier lift in the workout.
    static func rank(_ list: [RecordRow]) -> [RecordRow] {
        list.sorted { a, b in
            if a.kind != b.kind { return a.kind < b.kind }
            if a.gain != b.gain { return a.gain > b.gain }
            return a.order < b.order
        }
    }

    // MARK: Sets

    /// A set with its unit: "230 lb × 6", "75 lb each × 10", "+25 lb × 6",
    /// "40 lb assist × 8", "12 reps", "10/9 reps" for a one-side lift.
    static func setText(_ s: SetEntry, lift: Lift) -> String {
        let reps = repsText(s, lift: lift)
        if lift.equipment == .bodyweight { return "\(reps) reps" }
        return "\(lift.weightText(s.weight)) × \(reps)"
    }

    /// "6", or "10/9" for a one-side lift.
    static func repsText(_ s: SetEntry, lift: Lift) -> String {
        lift.unilateral ? "\(s.reps)/\(s.repsRight ?? s.reps)" : "\(s.reps)"
    }

    /// A weight the way a lift row shows it: "230", "BW", "+25".
    static func number(_ weight: Int, lift: Lift) -> String {
        switch lift.equipment {
        case .bodyweight: return "BW"
        case .weighted: return "+\(Units.number(weight))"
        default: return Units.number(weight)
        }
    }

    /// The small word under a lift row's number: "each" for a dumbbell
    /// pair, "assist" for an assisted lift.
    static func unit(_ lift: Lift) -> String? {
        if lift.isPair { return "each" }
        if lift.equipment == .assisted { return "assist" }
        return nil
    }

    /// The set that best shows the lift, by the same rule as the summary:
    /// most reps for bodyweight, least help for assisted, else the heaviest
    /// (then the most reps).
    static func topSet(_ list: [SetEntry], lift: Lift) -> SetEntry? {
        switch lift.equipment {
        case .bodyweight:
            return list.max { $0.totalReps < $1.totalReps }
        case .assisted:
            return list.min { a, b in a.weight != b.weight ? a.weight < b.weight : a.reps > b.reps }
        default:
            return list.max { a, b in a.weight != b.weight ? a.weight < b.weight : a.reps < b.reps }
        }
    }

    /// A one-side set counts its weaker side.
    private static func effectiveReps(_ s: SetEntry, _ lift: Lift) -> Int {
        lift.unilateral ? min(s.reps, s.repsRight ?? s.reps) : s.reps
    }

    // MARK: Records

    /// A record set against the best from before this workout, with which
    /// rule it passed. The rules and their order match `LiftHistory.beats`
    /// and `RecordWording.describe`.
    static func record(_ s: SetEntry, lift: Lift, order: Int) -> RecordRow {
        let best = LiftHistory.seed(lift)
        let reps = effectiveReps(s, lift)
        let line = RecordWording.describe(set: s, lift: lift, over: best).line
        let kind: RecordRow.Kind
        let gain: Double
        let was: String
        switch lift.equipment {
        case .bodyweight:
            kind = .moreReps
            gain = fraction(reps - best.reps, of: best.reps)
            was = "was \(best.reps) reps"
        case .assisted:
            if s.weight < best.weight {
                kind = .lessHelp
                gain = fraction(best.weight - s.weight, of: best.weight)
                was = "was \(Units.text(best.weight)) assist"
            } else {
                kind = .moreReps
                gain = fraction(reps - best.reps, of: best.reps)
                was = "was \(best.reps) reps at \(Units.text(best.weight)) assist"
            }
        default:
            let e1 = SmartSets.estimatedMax(weight: s.weight, reps: reps) ?? 0
            let prior = LiftHistory.mostReps(best, at: s.weight, rule: .load)
            if s.weight > best.weight {
                kind = .heavier
                gain = fraction(s.weight - best.weight, of: best.weight)
                was = "was \(Units.number(best.weight)) × \(best.reps)"
            } else if s.weight == best.weight && reps > best.reps {
                kind = .moreReps
                gain = fraction(reps - best.reps, of: best.reps)
                was = "was \(Units.number(best.weight)) × \(best.reps)"
            } else if e1 > best.e1rm {
                kind = .estimatedMax
                gain = fraction(e1 - best.e1rm, of: best.e1rm)
                was = "est. max \(Units.text(e1)), was \(Units.number(best.e1rm))"
            } else if prior != Int.max, reps > prior {
                // More reps than ever at this weight or heavier.
                kind = .moreReps
                gain = fraction(reps - prior, of: prior)
                was = "was \(Units.number(s.weight)) × \(prior)"
            } else {
                kind = .other
                gain = 0
                was = "best set yet"
            }
        }
        return RecordRow(lift: lift.name, set: setText(s, lift: lift), was: was, line: line,
                         kind: kind, gain: gain, order: order)
    }

    private static func fraction(_ step: Int, of base: Int) -> Double {
        guard base > 0 else { return 0 }
        return Double(step) / Double(base)
    }

    // MARK: Against last time

    private static let firstTime = Trend(kind: .first, short: "Baseline", spoken: "first time, your baseline")

    /// The top set against the top set of the lift's last session, by the
    /// same rules as the summary. Outside UI tests that history is only what
    /// this phone logged.
    static func trend(_ s: SetEntry, lift: Lift) -> Trend {
        guard let last = lift.history.first, !last.sets.isEmpty else { return firstTime }
        let parsed: [(weight: Int, reps: Int)] = last.sets.map { (text: String) -> (weight: Int, reps: Int) in
            let parts = text.split(separator: "×")
            let w = Int(parts.first ?? "") ?? 0
            let r = Int(parts.last ?? "") ?? 0
            return (weight: w, reps: r)
        }
        let reps = effectiveReps(s, lift)
        switch lift.equipment {
        case .bodyweight:
            let was = parsed.map(\.reps).max() ?? 0
            return repsTrend(reps - was)
        case .assisted:
            guard let was = parsed.min(by: { a, b in a.weight != b.weight ? a.weight < b.weight : a.reps > b.reps }) else { return firstTime }
            let less = was.weight - s.weight
            let u = Units.current
            let gap = Units.gap(was.weight, s.weight)
            if less > 0 { return Trend(kind: .up, short: "\(gap) \(u.symbol) less help", spoken: "\(gap) \(u.spoken) less help than last time") }
            if less < 0 { return Trend(kind: .down, short: "\(gap) \(u.symbol) more help", spoken: "\(gap) \(u.spoken) more help than last time") }
            return repsTrend(reps - was.reps)
        default:
            guard let was = parsed.max(by: { a, b in a.weight != b.weight ? a.weight < b.weight : a.reps < b.reps }) else { return firstTime }
            let d = s.weight - was.weight
            let u = Units.current
            let gap = Units.gap(s.weight, was.weight)
            if d > 0 { return Trend(kind: .up, short: "+\(gap) \(u.symbol)", spoken: "up \(gap) \(u.spoken) on last time") }
            if d < 0 { return Trend(kind: .down, short: "−\(gap) \(u.symbol)", spoken: "\(gap) \(u.spoken) under last time") }
            return repsTrend(reps - was.reps)
        }
    }

    private static func repsTrend(_ d: Int) -> Trend {
        if d > 0 {
            let unit = d == 1 ? "rep" : "reps"
            return Trend(kind: .up, short: "+\(d) \(unit)", spoken: "up \(d) \(unit) on last time")
        }
        if d < 0 {
            let unit = d == -1 ? "rep" : "reps"
            return Trend(kind: .down, short: "−\(-d) \(unit)", spoken: "\(-d) \(unit) under last time")
        }
        return Trend(kind: .same, short: "Same", spoken: "same as last time")
    }

    // MARK: Next time

    /// What progression will start the lift on next time, with today's sets
    /// as last time and no readiness (tomorrow's isn't known). Nil when
    /// `Progression` has nothing to say.
    static func nextText(done: [SetEntry], planned: Int, lift: Lift, kit: Progression.Kit) -> String? {
        nextPlan(done: done, planned: planned, lift: lift, kit: kit)?.text
    }

    /// The same suggestion, with the parts the Done screen's row shows.
    static func nextPlan(done: [SetEntry], planned: Int, lift: Lift, kit: Progression.Kit) -> NextPlan? {
        let last = done.map { s in
            Progression.Numbers(weight: s.weight, reps: s.reps, repsRight: lift.unilateral ? s.repsRight : nil)
        }
        guard let firstLast = last.first,
              let plan = Progression.plan(kit: kit, targetReps: lift.reps, count: max(planned, last.count),
                                          last: last, readiness: nil),
              let first = plan.sets.first else { return nil }
        let base = Progression.usable(firstLast, kit: kit)
        let numbers = numbersText(plan.sets, lift: lift)
        let reps: [String] = plan.sets.map { (n: Progression.Numbers) -> String in
            if let right = n.repsRight { return "\(n.reps)/\(right)" }
            return "\(n.reps)"
        }
        let scheme = Set(reps).count == 1 ? "\(plan.sets.count) × \(reps[0])" : "\(plan.sets.count) sets"
        let text: String
        let verdict: String
        if plan.choice == .progress {
            if kit.equipment.hasWeight && first.weight != base.weight {
                verdict = kit.equipment == .assisted ? "Less help" : "Go up"
            } else {
                verdict = "One more rep"
            }
            text = "\(verdict): \(numbers)"
        } else {
            verdict = "Repeat"
            let target = lift.reps
            if !kit.equipment.hasWeight {
                text = "Repeat until every set hits \(target) reps"
            } else if Set(plan.sets.map(\.weight)).count == 1 {
                text = "Repeat \(lift.weightText(first.weight)) until every set hits \(target)"
            } else {
                text = "Repeat today's weights until every set hits \(target)"
            }
        }
        return NextPlan(text: text, verdict: verdict, scheme: scheme, weight: first.weight)
    }

    /// "80 lb each × 10", "80 lb each × 10, 10, 9", "from 135 lb × 8", "13 reps".
    static func numbersText(_ sets: [Progression.Numbers], lift: Lift) -> String {
        guard let first = sets.first else { return "" }
        let reps: (Progression.Numbers) -> String = { n in
            n.repsRight.map { "\(n.reps)/\($0)" } ?? "\(n.reps)"
        }
        let all = sets.map(reps)
        let repsText = Set(all).count == 1 ? all[0] : all.joined(separator: ", ")
        if lift.equipment == .bodyweight { return "\(repsText) reps" }
        if sets.allSatisfy({ $0.weight == first.weight }) {
            return "\(lift.weightText(first.weight)) × \(repsText)"
        }
        return "from \(lift.weightText(first.weight)) × \(reps(first))"
    }
}
