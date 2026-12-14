import Foundation

/// Opt-in decline check for successive straight working sets. The two-rep
/// threshold is a conservative product rule. No physiological inference.
nonisolated enum LiveCoach {
    nonisolated enum Advice: String, Codable, Hashable, Sendable {
        case quiet, rest, review, stop
    }

    nonisolated enum Response: String, Codable, Hashable, Sendable {
        case dismissed, restartedRest, stopped
    }

    nonisolated enum Origin: String, Codable, Sendable {
        case typed, carried, previous, accepted, extra
    }

    /// A timer associated with a completed row. A deadline measures the
    /// timer only. Neither the deadline nor the log times measure rest.
    nonisolated struct Timing: Codable, Hashable, Sendable {
        let loggedAt: Date
        let prescribed: Int
        var timerStarted: Date?
        var deadline: Date?
        var interrupted = false
        var shortGapBefore: Int?

        func shortGap(to next: Date, elapsed: TimeInterval?) -> Int? {
            guard !interrupted, (1...86_400).contains(prescribed),
                  let timerStarted, let deadline,
                  deadline == timerStarted.addingTimeInterval(Double(prescribed)),
                  timerStarted >= loggedAt, timerStarted.timeIntervalSince(loggedAt) < 1,
                  next < deadline, let elapsed, elapsed.isFinite else { return nil }
            let gap = next.timeIntervalSince(loggedAt)
            guard gap >= 20, gap < Double(prescribed), gap < 86_400,
                  abs(elapsed - gap) <= 1 else { return nil }
            // Rounding down must not turn a nearly complete timer into a
            // qualifying short interval just above the threshold.
            let boundary = Double(prescribed) * 0.75
            if gap > boundary && gap.rounded(.down) <= boundary { return nil }
            return Int(gap.rounded(.down))
        }
    }

    /// The event belongs to this occurrence and this completed row. Its
    /// outcome is linked by row ID only when the next set is actually logged.
    nonisolated struct Decision: Codable, Hashable, Sendable {
        let version: Int
        let liftID: String
        let afterRow: UUID
        let nextRow: UUID
        let at: Date
        let target: Int
        let actual: [Int]
        let prior: [Int]?
        let intervals: [Int?]
        let restSeconds: Int
        let precedingSets: Int
        let advice: Advice
        let referenceDate: Date?
        var shownAt: Date?
        var response: Response?
        var completedNext: Int?
        var addedSeconds: Int?

        var message: String {
            switch advice {
            case .rest: "Want the timer set to \(RestPolicy.duration(restSeconds))?"
            case .review: "Reps dropped. Review set \(actual.count + 1) or stop here."
            case .stop: "Stop here. Save your completed sets."
            case .quiet: ""
            }
        }

        var reason: String {
            if advice == .quiet { return "" }
            if advice == .stop { return message }
            let reps = actual.map(String.init).joined(separator: "/")
            let dated = referenceDate.map { " on " + $0.formatted(date: .abbreviated, time: .omitted) } ?? ""
            let previous = prior.map { " You logged " + $0.map(String.init).joined(separator: "/") + dated + "." } ?? ""
            let gaps = intervals.suffix(2).compactMap { $0 }
            let rest = advice == .rest && gaps.count == 2
                ? " The last logs were \(gaps[0]) and \(gaps[1]) seconds apart. Both timers were still running. Log gaps can include data entry and don’t measure actual rest."
                : " The log can’t tell us how long you rested."
            return "You logged \(reps) against \(target) per set. The last two were at least two short.\(previous)\(rest) Your targets haven’t changed."
        }
    }

    nonisolated struct State: Codable, Equatable, Sendable {
        private(set) var stopped: Set<String> = []
        /// The whole workout was stopped. The stored name is kept so saved sessions still decode.
        private(set) var pausedForSafety = false
        var decisions: [Decision] = []
        var todayRest: [String: Int]?
        var timerSource: RestPolicy.Source?

        func canCue(_ liftID: String) -> Bool {
            !pausedForSafety && !stopped.contains(liftID)
        }

        mutating func stop(_ liftID: String, wholeWorkout: Bool) {
            stopped.insert(liftID)
            pausedForSafety = pausedForSafety || wholeWorkout
            for i in decisions.indices where (pausedForSafety || decisions[i].liftID == liftID) && decisions[i].response == nil {
                decisions[i].response = .stopped
            }
        }
    }

    static func decide(targets: [Int], completed: [Int], comparable: [Int]?, intervals: [Int?],
                       restSeconds: Int, eligible: Bool, dismissed: Bool, stopped: Bool,
                       automatic: Bool = false) -> Advice {
        if stopped { return .stop }
        guard eligible, !dismissed, completed.count >= 3, completed.count < targets.count,
              let target = targets.first, (1...9999).contains(target), targets.allSatisfy({ $0 == target }),
              let first = completed.first, let last = completed.last, first >= target - 1,
              completed.allSatisfy({ (1...9999).contains($0) }), first - last >= 2,
              last <= completed[completed.count - 2],
              intervals.count < completed.count else { return .quiet }
        if let comparable {
            guard comparable.count >= completed.count, comparable.count <= targets.count,
                  comparable.allSatisfy({ (1...9999).contains($0) }) else { return .quiet }
        }
        for i in completed.indices.suffix(2) {
            guard target - completed[i] >= 2 else { return .quiet }
            if let comparable {
                guard comparable[i] - completed[i] >= 2 else { return .quiet }
            }
        }
        let gaps = intervals.suffix(2).compactMap { $0 }
        // Product guard against backfilled taps and nearly complete timers.
        if intervals.count == completed.count - 1,
           (30...3600).contains(restSeconds), gaps.count == 2,
           gaps.allSatisfy({ $0 >= 20 && $0 <= restSeconds * 3 / 4 }) { return .rest }
        // A current-session drop alone is enough for an explicit review.
        // For an unsolicited cue, require clock evidence or a comparison.
        if automatic && comparable == nil { return .quiet }
        return .review
    }
}

/// Seconds alone cannot distinguish an inherited legacy 150 from a new choice.
nonisolated enum RestPolicy {
    static var hints: Bool { UserDefaults.standard.object(forKey: "coachHintsV1") as? Bool ?? true }
    nonisolated enum Origin: String, Codable, Sendable { case plan, suggested }
    nonisolated enum Work: Int, Sendable { case strength = 180, compound = 120, accessory = 90 }
    nonisolated enum Source: String, Codable, Sendable {
        case pair = "After both lifts"
        case trial = "Trial today"
        case today = "This lift today"
        case plan = "Plan"
        case preference = "Your default"
        case suggested = "Suggestion"
        case inherited = "Legacy default"
        case adjusted = "This timer only"
    }
    nonisolated struct Selection: Codable, Hashable, Sendable {
        let seconds: Int
        let source: Source
    }

    static func resolve(pair: Int? = nil, trial: Int? = nil, override: Int? = nil,
                        plan: Int? = nil, preference: Int? = nil, work: Work) -> Selection {
        let options: [(Int?, Source)] = [(pair, .pair), (trial, .trial), (override, .today),
                                         (plan, .plan), (preference, .preference)]
        for (value, source) in options {
            if let value, (0...86_400).contains(value) {
                return Selection(seconds: value, source: source)
            }
        }
        return Selection(seconds: work.rawValue, source: .suggested)
    }

    static func base(seconds: Int, origin: Origin?, preference: Int?) -> Selection {
        if origin == nil && seconds == 150 {
            guard let preference, (0...86_400).contains(preference) else {
                return Selection(seconds: 150, source: .inherited)
            }
            return Selection(seconds: preference, source: .preference)
        }
        let work = Work(rawValue: seconds) ?? .compound
        return resolve(plan: origin == .suggested ? nil : seconds,
                       preference: work == .accessory ? nil : preference, work: work)
    }

    static func duration(_ seconds: Int) -> String {
        seconds >= 120 && seconds.isMultiple(of: 60) ? "\(seconds / 60) minutes" : "\(seconds) seconds"
    }

    /// Compare positions within each visit, including its own baseline goal.
    static func misses(requests: [[Int]], actual: [[Int]]) -> Int? {
        guard !requests.isEmpty, requests.count == actual.count else { return nil }
        var misses = 0
        for (goal, reps) in zip(requests, actual) {
            guard goal.count == reps.count, (1...100).contains(goal.count),
                  goal.allSatisfy({ (1...9999).contains($0) }),
                  reps.allSatisfy({ (1...9999).contains($0) }) else { return nil }
            if zip(goal, reps).contains(where: { $0 > $1 }) { misses += 1 }
        }
        return misses
    }
}
