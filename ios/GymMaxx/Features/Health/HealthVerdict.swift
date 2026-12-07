import Foundation

/// The Health tab's words (DESIGN.md, "Health: A, the Verdict tab"): the
/// verdict word and its tone, the sentence that says what readiness does
/// to today's workout, and the no-data block that leads with the plan.
/// Pure and nonisolated, so the tests read the same rules the tab draws.
nonisolated enum HealthVerdict {
    /// The verdict's colour: green for Ready, amber, the warning colour,
    /// for Hold and Back off. Never red.
    nonisolated enum Tone: Equatable, Sendable { case green, amber }

    /// "Ready.", "Hold.", "Back off.".
    static func word(_ band: ReadinessBand) -> String { band.word + "." }

    static func tone(_ band: ReadinessBand) -> Tone { band == .ready ? .green : .amber }

    /// What readiness does to today's workout, by the name Start opens.
    static func sentence(band: ReadinessBand, day: TrainToday, name: String) -> String {
        switch day {
        case .toDo:
            switch band {
            case .ready: return "\(name) runs as written."
            case .hold: return "\(name) keeps its weights, one set lighter."
            case .backOff: return "Rest, or a light technique day."
            }
        case .underWay:
            switch band {
            case .ready: return "\(name) is under way."
            case .hold: return "\(name) is under way, one set lighter."
            case .backOff: return "\(name) is under way. Keep it light."
            }
        case .done:
            return "\(name) is done for today."
        case .rest:
            switch band {
            case .ready: return "Rest day. Nothing to adjust."
            case .hold: return "Rest day, and well timed."
            case .backOff: return "Rest today, as readiness asks."
            }
        }
    }

    /// The no-data block's caps: "TODAY · PULL", "TODAY · REST DAY".
    static func quietCaps(day: TrainToday, name: String) -> String {
        switch day {
        case .toDo: "Today · \(name)"
        case .underWay: "Today · under way"
        case .done: "Today · done"
        case .rest: "Today · rest day"
        }
    }

    /// The no-data title, the plan as it stands, on two lines.
    static func quietTitle(day: TrainToday, name: String) -> String {
        switch day {
        case .toDo: "\(name) runs\nas written."
        case .underWay: "\(name) is\nunder way."
        case .done: "\(name) is done\nfor today."
        case .rest: "Rest day."
        }
    }

    /// Why there's no readiness, in one grey line.
    /// - Parameters:
    ///   - asked: Bruut has asked Apple Health for access.
    ///   - nights: nights of sleep Apple Health shared.
    ///   - lastNight: one of them ended today.
    ///   - needed: nights readiness needs before it scores one.
    static func quietWhy(asked: Bool, nights: Int, lastNight: Bool, needed: Int, day: TrainToday) -> String {
        let plan = day == .toDo ? "it" : "your plan"
        if !asked || nights == 0 {
            return "Readiness can adjust \(plan) once a watch shares your sleep and heart rate with Apple Health."
        }
        if !lastNight {
            return "Nothing from last night in Apple Health, so readiness sits out today."
        }
        return "Readiness starts after \(needed) nights of sleep in Apple Health. \(nights) so far."
    }

    /// "▲ 6", "▼ 4", "= 0" before the score.
    static func change(_ d: Int) -> String {
        d > 0 ? "▲ \(d)" : d < 0 ? "▼ \(-d)" : "="
    }
}

/// The plain-language why on Readiness: last night's readings against
/// your normal, inside first.
nonisolated enum ReadinessWhy {
    /// One reading: its name in a sentence, and where it sat.
    nonisolated struct Item: Equatable, Sendable {
        let name: String
        /// -1 under your normal, 0 inside, 1 over.
        let side: Int
    }

    static func sentence(_ items: [Item]) -> String {
        guard !items.isEmpty else { return "" }
        let inside = items.filter { $0.side == 0 }.map(\.name)
        let out = items.filter { $0.side != 0 }
        var parts: [String] = []
        if out.isEmpty {
            return "\(capitalised(list(inside))) all sit inside your normal."
        }
        if !inside.isEmpty {
            parts.append("\(capitalised(list(inside))) \(inside.count == 1 ? "sits" : "sit") inside your normal.")
        }
        if out.count == 1, let o = out.first {
            parts.append("\(capitalised(o.name)) runs \(o.side > 0 ? "a touch high" : "a touch low").")
        } else {
            let high = out.filter { $0.side > 0 }.map(\.name)
            let low = out.filter { $0.side < 0 }.map(\.name)
            if !high.isEmpty { parts.append("\(capitalised(list(high))) \(high.count == 1 ? "runs" : "run") high.") }
            if !low.isEmpty { parts.append("\(capitalised(list(low))) \(low.count == 1 ? "runs" : "run") low.") }
        }
        return parts.joined(separator: " ")
    }

    /// "sleep, HRV and resting heart rate".
    static func list(_ names: [String]) -> String {
        switch names.count {
        case 0: return ""
        case 1: return names[0]
        case 2: return "\(names[0]) and \(names[1])"
        default: return names.dropLast().joined(separator: ", ") + " and " + (names.last ?? "")
        }
    }

    private static func capitalised(_ s: String) -> String {
        s.prefix(1).uppercased() + s.dropFirst()
    }
}
