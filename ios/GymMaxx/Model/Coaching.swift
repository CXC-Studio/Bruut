import Foundation

/// Plates for one side of a barbell.
nonisolated enum Plates {
    static let standard: [Double] = [45, 35, 25, 10, 5, 2.5]

    /// The fewest plates that make the load exactly, heaviest first: 165 lb
    /// is 35 + 25 a side, not 45 + 10 + 5, and with only 45, 35 and 25 it
    /// still loads. A load the plates can't make exactly falls back to a
    /// greedy fill. `left` is what couldn't be loaded per side.
    static func perSide(_ total: Double, bar: Double = 45, plates: [Double] = standard) -> (list: [Double], left: Double) {
        guard total.isFinite, bar.isFinite, total <= 100_000, bar >= 0, plates.allSatisfy({ $0.isFinite && $0 >= 0.25 && $0 <= 1000 }) else { return ([], .infinity) }
        guard total >= bar else { return ([], (bar - total) / 2) }
        let exact = (total - bar) / 2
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
        NotificationPlanner.rest(next: next).body(raw: self == .raw)
    }
    func sameAgain(_ w: Int) -> String {
        self == .plain ? "Repeat \(Units.text(w)) today." : "\(Units.text(w)) again. The bar remembers you."
    }
    func record(_ line: String) -> String {
        self == .plain ? "New best: \(line)." : "\(line). New record. Act like you've been here before."
    }
    func missedDay() -> String {
        self == .plain ? "Pick up where you left off." : "Missed a day? Pick up where you left off."
    }

    /// The moments shown on the voice picker.
    static func samples(_ v: CoachVoice) -> [(String, String)] {
        [("Rest timer", v.restUp("")),
         ("Same weight again", v.sameAgain(225)),
         ("New record", v.record("\(Units.text(85)) × 9")),
         ("Missed a day", v.missedDay())]
    }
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
