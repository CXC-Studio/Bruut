import Foundation

// What a finished workout actually held, in words: each lift's sets written
// compactly ("4 × 5 · 185 lb", "185 lb × 5, 5, 4", "4 sets · top 205 lb ×
// 3"), every set for the detail screen, and the shared number and duration
// wording. Pure: the view layer says how a lift's weight reads (`SetStyle`)
// from the exercise library, and everything else is worked out here.

/// One lift's saved sets from one workout, in the order they were done.
nonisolated struct LiftSets: Hashable, Sendable, Identifiable {
    let name: String
    let sets: [LoggedSet]
    var id: String { name.lowercased() }

    /// A workout's sets by lift: lifts in the order first done (the order
    /// they were saved in), each lift's sets by position. Names that differ
    /// only in case are one lift.
    static func group(_ sets: [LoggedSet]) -> [LiftSets] {
        var order: [String] = []
        var names: [String: String] = [:]
        var byLift: [String: [LoggedSet]] = [:]
        for s in sets {
            let key = s.lift.lowercased()
            if names[key] == nil {
                names[key] = s.lift
                order.append(key)
            }
            byLift[key, default: []].append(s)
        }
        return order.map { key in
            LiftSets(name: names[key] ?? key,
                     sets: (byLift[key] ?? []).sorted { $0.position < $1.position })
        }
    }
}

/// How a lift's weight reads, from its equipment.
nonisolated enum SetStyle: Hashable, Sendable {
    /// "185 lb": barbells, machines, cables, a single bell.
    case load
    /// "50 lb each hand": a dumbbell or kettlebell pair.
    case pair
    /// "+25 lb": weighted bodyweight lifts.
    case weighted
    /// "40 lb assist": less is better.
    case assisted
    /// Reps only.
    case bodyweight
}

/// One set as the detail screen lists it.
nonisolated struct WorkoutSetRow: Hashable, Sendable, Identifiable {
    /// From 1.
    let number: Int
    /// "185 lb × 5", "12 reps", "50 lb each hand × 10/9".
    let text: String
    let record: Bool
    /// The lift's best set this workout (the first of equal ones).
    let isTop: Bool
    /// "8", "8.5"; nil when none was logged.
    let rpe: String?
    /// "Set 2, 185 pounds, 5 reps, record".
    let spoken: String
    var id: Int { number }
}

/// A lift as one board row: sets in the middle, the top weight as the number.
nonisolated struct BoardLine: Hashable, Sendable {
    /// "4 × 5", "8, 6, 6", "6 sets".
    let sets: String
    /// "235", "+25", "BW".
    let number: String
    /// "each" or "assist", under the number; nil for plain weight.
    let unit: String?
}

/// One lift of a finished workout, summed up.
nonisolated struct LiftSummary: Hashable, Sendable, Identifiable {
    let name: String
    /// In the order done.
    let sets: [LoggedSet]
    let style: SetStyle
    /// A set beat the lift's best: saved on the set, or named in the log.
    let record: Bool

    var id: String { name.lowercased() }

    init(_ group: LiftSets, style: SetStyle = .load, record: Bool = false) {
        name = group.name
        sets = group.sets
        self.style = style
        self.record = record || group.sets.contains { $0.record }
    }

    // MARK: Sets

    private var timed: Bool { style == .bodyweight && FullBodyRules.timedLifts.contains(name) }

    /// "5", or "10/9" for a one-side lift whose sides differed.
    static func repsText(_ s: LoggedSet) -> String {
        if let right = s.repsRight, right != s.reps { return "\(s.reps)/\(right)" }
        return "\(s.reps)"
    }

    /// The reps that count: the weaker side's for a one-side lift.
    static func countedReps(_ s: LoggedSet) -> Int { min(s.reps, s.repsRight ?? s.reps) }

    /// "185 lb", "50 lb each hand", "+25 lb", "40 lb assist", "Body weight".
    func weightText(_ w: Int) -> String {
        let t = Units.text(w)
        switch style {
        case .load: return t
        case .pair: return "\(t) each hand"
        case .weighted: return w > 0 ? "+\(t)" : "Body weight"
        case .assisted: return "\(t) assist"
        case .bodyweight: return "Body weight"
        }
    }

    /// "185 lb × 5", "12 reps", "+25 lb × 8".
    func setText(_ s: LoggedSet) -> String {
        if timed { return "\(s.reps) sec" }
        if style == .bodyweight { return "\(Self.repsText(s)) reps" }
        return "\(weightText(s.weight)) × \(Self.repsText(s))"
    }

    /// The set that best shows the lift: most reps for bodyweight, least
    /// help for assisted, else the heaviest (then the most reps). Sets with
    /// reps come first; the first of equal sets wins.
    var top: LoggedSet? {
        let counted = sets.filter { $0.reps > 0 }
        var best: LoggedSet?
        for s in counted.isEmpty ? sets : counted {
            guard let b = best else { best = s; continue }
            if isBetter(s, than: b) { best = s }
        }
        return best
    }

    private func isBetter(_ a: LoggedSet, than b: LoggedSet) -> Bool {
        let ra = Self.countedReps(a)
        let rb = Self.countedReps(b)
        switch style {
        case .bodyweight:
            if ra != rb { return ra > rb }
            return a.weight > b.weight
        case .assisted:
            if a.weight != b.weight { return a.weight < b.weight }
            return ra > rb
        case .load, .pair, .weighted:
            if a.weight != b.weight { return a.weight > b.weight }
            return ra > rb
        }
    }

    /// The lift in one short line:
    /// - one set: "185 lb × 5"
    /// - same weight and reps: "4 × 5 · 185 lb", "3 × 12 reps"
    /// - same weight: "185 lb × 5, 5, 4", "12, 10, 8 reps"
    /// - weights that changed: "4 sets · top 205 lb × 3"
    var compact: String {
        guard let first = sets.first else { return "No sets" }
        let n = sets.count
        let reps = sets.map { Self.repsText($0) }
        let sameReps = Set(reps).count == 1
        let sameWeight = sets.allSatisfy { $0.weight == first.weight }
        if n == 1 { return setText(first) }
        if timed {
            if sameReps { return "\(n) × \(reps[0]) sec" }
            if n <= 6 { return reps.joined(separator: ", ") + " sec" }
            return "\(countLabel(n, "hold")) · best \(top?.reps ?? first.reps) sec"
        }
        if style == .bodyweight {
            if sameReps { return "\(n) × \(reps[0]) reps" }
            if n <= 6 { return "\(reps.joined(separator: ", ")) reps" }
        } else if sameWeight {
            if sameReps { return "\(n) × \(reps[0]) · \(weightText(first.weight))" }
            if n <= 6 { return "\(weightText(first.weight)) × \(reps.joined(separator: ", "))" }
        }
        guard let top else { return countLabel(n, "set") }
        return "\(countLabel(n, "set")) · top \(setText(top))"
    }

    /// The lift as a board row: the sets in the middle column ("4 × 5",
    /// "8, 6, 6", "6 sets") and the top set's weight as the number on the
    /// right ("235", "+25", "BW"), with a tiny unit under it for a pair or
    /// an assisted lift.
    var board: BoardLine {
        let n = sets.count
        let reps = sets.map { Self.repsText($0) }
        let middle: String
        if n == 0 {
            middle = "–"
        } else if Set(reps).count == 1 {
            middle = "\(n) × \(reps[0])"
        } else if n <= 4 {
            middle = reps.joined(separator: ", ")
        } else {
            middle = countLabel(n, "set")
        }
        guard let top else { return BoardLine(sets: middle, number: "–", unit: nil) }
        if timed { return BoardLine(sets: countLabel(n, "hold"), number: String(top.reps), unit: "sec") }
        let w = Units.number(top.weight)
        switch style {
        case .bodyweight: return BoardLine(sets: middle, number: "BW", unit: nil)
        case .weighted: return BoardLine(sets: middle, number: top.weight > 0 ? "+\(w)" : "BW", unit: nil)
        case .assisted: return BoardLine(sets: middle, number: w, unit: "assist")
        case .pair: return BoardLine(sets: middle, number: w, unit: "each")
        case .load: return BoardLine(sets: middle, number: w, unit: nil)
        }
    }

    /// The best of the sets saved as records; nil when none was.
    var recordSet: LoggedSet? {
        let marked = sets.filter { $0.record }
        guard !marked.isEmpty else { return nil }
        return LiftSummary(LiftSets(name: name, sets: marked), style: style).top
    }

    /// Every set for the detail screen, the top set (when there's more than
    /// one set) and record sets marked.
    var rows: [WorkoutSetRow] {
        let best = sets.count > 1 ? top : nil
        var topTaken = false
        var out: [WorkoutSetRow] = []
        for (i, s) in sets.enumerated() {
            var isTop = false
            if !topTaken, let best, s == best {
                isTop = true
                topTaken = true
            }
            var spoken = "Set \(i + 1), \(spokenSet(s))"
            if let rpe = s.rpe { spoken += ", RPE \(WorkoutText.rpe(rpe))" }
            if s.record { spoken += ", record" }
            out.append(WorkoutSetRow(number: i + 1, text: setText(s), record: s.record, isTop: isTop,
                              rpe: s.rpe.map { WorkoutText.rpe($0) }, spoken: spoken))
        }
        return out
    }

    // MARK: VoiceOver

    /// "185 pounds, 5 reps", "12 reps", "50 pounds each hand, 10 and 9 reps".
    func spokenSet(_ s: LoggedSet) -> String {
        if timed { return countLabel(s.reps, "second") }
        let reps: String
        if let right = s.repsRight, right != s.reps {
            reps = "\(s.reps) and \(right) reps"
        } else {
            reps = countLabel(s.reps, "rep")
        }
        if style == .bodyweight { return reps }
        return "\(spokenWeight(s.weight)), \(reps)"
    }

    private func spokenWeight(_ w: Int) -> String {
        // Pounds as they always read; kilograms on the half kilo.
        let amount = Units.current == .kg ? Units.spoken(w, .kg) : countLabel(w, "pound")
        switch style {
        case .load: return amount
        case .pair: return "\(amount) each hand"
        case .weighted: return w > 0 ? "plus \(amount)" : "body weight"
        case .assisted: return "\(amount) of assistance"
        case .bodyweight: return "body weight"
        }
    }

    /// "Bench Press, 4 sets of 5 at 185 pounds, record".
    var spoken: String {
        var parts = [name]
        if let first = sets.first {
            let n = sets.count
            let sameReps = Set(sets.map { Self.repsText($0) }).count == 1
            let sameWeight = sets.allSatisfy { $0.weight == first.weight }
            if n == 1 {
                parts.append("1 set, \(spokenSet(first))")
            } else if sameReps, style == .bodyweight {
                parts.append("\(n) sets of \(countLabel(first.reps, timed ? "second" : "rep"))")
            } else if sameReps, sameWeight {
                parts.append("\(n) sets of \(first.reps) at \(spokenWeight(first.weight))")
            } else if let top {
                parts.append("\(n) sets, top set \(spokenSet(top))")
            }
        }
        if record { parts.append("record") }
        return parts.joined(separator: ", ")
    }
}

/// Numbers and durations as the calendar writes them.
nonisolated enum WorkoutText {
    /// "11,550", grouped for the locale.
    static func number(_ n: Int, locale: Locale = .autoupdatingCurrent) -> String {
        n.formatted(.number.grouping(.automatic).locale(locale))
    }

    /// Short enough for a quarter of the screen: "11,550" up to 99,999,
    /// then "125k", then "1.3M".
    static func compact(_ n: Int, locale: Locale = .autoupdatingCurrent) -> String {
        if n < 100_000 { return number(n, locale: locale) }
        let thousands = Int((Double(n) / 1_000).rounded())
        if thousands < 1_000 { return "\(thousands)k" }
        let millions = Double(n) / 1_000_000
        return millions.formatted(.number.precision(.fractionLength(0...1)).locale(locale)) + "M"
    }

    /// A change with its sign: "+2,900", "−1,200" (a true minus), "0".
    static func signed(_ n: Int, locale: Locale = .autoupdatingCurrent) -> String {
        if n > 0 { return "+" + number(n, locale: locale) }
        if n < 0 { return "−" + number(-n, locale: locale) }
        return "0"
    }

    /// "Under 1 min", "42 min", "1 h", "1 h 5 min".
    static func duration(_ seconds: TimeInterval) -> String {
        guard seconds >= 60 else { return "Under 1 min" }
        let minutes = Int((seconds / 60).rounded())
        guard minutes >= 60 else { return "\(minutes) min" }
        let h = minutes / 60
        let m = minutes % 60
        return m == 0 ? "\(h) h" : "\(h) h \(m) min"
    }

    /// "under a minute", "42 minutes", "1 hour 5 minutes".
    static func spokenDuration(_ seconds: TimeInterval) -> String {
        guard seconds >= 60 else { return "under a minute" }
        let minutes = Int((seconds / 60).rounded())
        guard minutes >= 60 else { return countLabel(minutes, "minute") }
        let h = minutes / 60
        let m = minutes % 60
        return m == 0 ? countLabel(h, "hour") : "\(countLabel(h, "hour")) \(countLabel(m, "minute"))"
    }

    /// "8", or "8.5".
    static func rpe(_ value: Double) -> String {
        if value == value.rounded() { return "\(Int(value))" }
        return String(format: "%.1f", value)
    }
}
