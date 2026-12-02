import Foundation

/// How today's working weight is picked, per lift.
enum Suggestion: String, CaseIterable, Identifiable {
    case match = "Match", beat = "Beat", adapt = "Adapt"
    var id: String { rawValue }
}

/// Plates for one side of a barbell.
nonisolated enum Plates {
    static let standard: [Double] = [45, 35, 25, 10, 5, 2.5]

    /// The fewest plates that make the load exactly, heaviest first: 165 lb
    /// is 35 + 25 a side, not 45 + 10 + 5, and with only 45, 35 and 25 it
    /// still loads. A load the plates can't make exactly falls back to a
    /// greedy fill. `left` is what couldn't be loaded per side.
    static func perSide(_ total: Double, bar: Double = 45, plates: [Double] = standard) -> (list: [Double], left: Double) {
        let exact = max(0, (total - bar) / 2)
        if let fewest = SmartSets.fewestPlates(perSide: exact, plates: plates),
           abs(fewest.reduce(0, +) - exact) < 0.001 {
            return (fewest, 0)
        }
        var side = exact
        var list: [Double] = []
        for p in plates {
            while side + 0.001 >= p { list.append(p); side -= p }
        }
        return (list, side)
    }

    static func text(_ p: Double) -> String { p.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(p)) : String(p) }

    /// "45 + 25 + 10", or "Just the bar".
    static func line(_ list: [Double]) -> String { list.isEmpty ? "Just the bar" : list.map(text).joined(separator: " + ") }

    /// What changes from last time's bar: "Add 2.5 a side", "Same as last time".
    static func change(from old: [Double], to new: [Double]) -> String {
        var pool = old
        var added: [Double] = []
        for p in new {
            if let i = pool.firstIndex(of: p) { pool.remove(at: i) } else { added.append(p) }
        }
        switch (added.isEmpty, pool.isEmpty) {
        case (true, true): return "Same as last time"
        case (false, true): return "Add \(line(added)) a side"
        case (true, false): return "Take off \(line(pool)) a side"
        case (false, false): return "Swap \(line(pool)) for \(line(added))"
        }
    }
}

/// Plain or Raw. Raw jokes about the situation, never about you, and never swears.
enum CoachVoice: String, CaseIterable, Identifiable {
    case plain = "Plain", raw = "Raw"
    var id: String { rawValue }

    static let storageKey = "coachVoice"
    static var current: CoachVoice {
        CoachVoice(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? "") ?? .plain
    }

    func restUp(_ next: String) -> String {
        self == .plain ? "Rest's up. \(next)." : "Rest's over. \(next). The bar didn't get lighter."
    }
    func sameAgain(_ w: Int) -> String {
        self == .plain ? "Same as last time. Try \(w + 5) today?" : "\(w) again? The bar remembers you."
    }
    func record(_ line: String) -> String {
        self == .plain ? "New best: \(line)." : "\(line). New record. Act like you've been here before."
    }
    func shortSleep(_ w: Int) -> String {
        self == .plain ? "Readiness is low, so Adapt picks \(w) today." : "Rough night. Lift like it. \(w)."
    }
    func stalled(_ lift: String, weeks: Int) -> String {
        self == .plain ? "\(lift) hasn't moved in \(weeks) weeks." : "\(lift) has been parked for \(weeks) weeks. Time to move it."
    }
    func missedDay() -> String {
        self == .plain ? "Rest day used. Your streak is safe." : "Skipped a day. Your streak survived."
    }

    /// The five moments shown on the voice picker.
    static func samples(_ v: CoachVoice) -> [(String, String)] {
        [("Rest is up", v.restUp("Set 3: 230 × 6")),
         ("Same weight again", v.sameAgain(225)),
         ("New record", v.record("85 × 9")),
         ("Short sleep", v.shortSleep(215)),
         ("Missed a day", v.missedDay())]
    }
}

/// A lift that hasn't moved, and what to swap it for.
struct Stall {
    let liftID: String
    let weeks: Int
    let detail: String
    let swaps: [(name: String, why: String)]
    let retest: String

    static let all: [String: Stall] = [
        "ohp": Stall(
            liftID: "ohp", weeks: 3,
            detail: "135 × 8 four sessions running. A 4 week swap usually fixes it.",
            swaps: [
                ("Standing OHP", "Same press on your feet. Legs and core get you past the sticking point."),
                ("Seated DB Press", "Each arm works alone, so the weaker side catches up."),
                ("Arnold Press", "Dumbbells again, with a turn that adds front delt work."),
                ("Landmine Press", "Easier on the shoulders, and you can still go heavy."),
            ],
            retest: "Mon, Dec 28"
        ),
    ]
}

/// Hard sets per muscle over the last 7 days, against a target range.
struct MuscleVolume: Identifiable {
    let name: String
    let sets: Int
    let target: ClosedRange<Int>
    var note: String = ""
    var id: String { name }
    var inRange: Bool { target.contains(sets) }
    var short: Bool { sets < target.lowerBound }

    static let week: [MuscleVolume] = [
        .init(name: "Chest", sets: 13, target: 10...16),
        .init(name: "Back", sets: 14, target: 10...16),
        .init(name: "Shoulders", sets: 8, target: 10...16, note: "Today adds 7"),
        .init(name: "Quads", sets: 12, target: 10...16),
        .init(name: "Hamstrings", sets: 4, target: 10...16, note: "Tuesday adds 3"),
        .init(name: "Triceps", sets: 7, target: 8...14, note: "Today adds 3"),
    ]
}
