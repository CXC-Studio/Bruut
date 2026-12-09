import Foundation

// Bruut's voice, as pure sentence builders: short, dry, from real numbers
// only. No exclamation marks, no emoji, no praise. Every sentence ends in a
// full stop; a `word` (a state word set in the display face) has none.
// Pure, so each case (one, many, none) is tested without a screen.

nonisolated enum Voice {

    // MARK: Numbers

    /// "1 set", "2 sets", "0 sets".
    static func count(_ n: Int, _ one: String, _ many: String) -> String {
        "\(n) \(n == 1 ? one : many)"
    }

    /// One to ten spelled out at the start of a sentence ("Two short."),
    /// "No" for zero, figures above ten.
    static func spelled(_ n: Int) -> String {
        let words = ["No", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten"]
        return (0...10).contains(n) ? words[n] : "\(n)"
    }

    /// 41250 → "41,250", the same on every phone, so a sentence reads the
    /// same in a test as on screen.
    static func grouped(_ n: Int) -> String {
        let digits = String(abs(n))
        var out = ""
        for (i, c) in digits.enumerated() {
            if i > 0, (digits.count - i) % 3 == 0 { out.append(",") }
            out.append(c)
        }
        return n < 0 ? "−" + out : out
    }

    /// "About 48 min", or nil without an estimate.
    static func about(_ minutes: Int?) -> String? {
        guard let minutes, (minutes > 0) else { return nil }
        return "About \(minutes) min"
    }

    // MARK: The week

    /// Train's hero line: "2 done this week. 2 to go." / "Week done." /
    /// "Nothing planned this week."
    static func week(done: Int, target: Int) -> String {
        guard (target > 0) else { return "Nothing planned this week." }
        if done >= target { return "Week done." }
        let left = target - done
        if done <= 0 { return "None done this week. \(left) to go." }
        return "\(done) done this week. \(left) to go."
    }

    /// The week's verdict as a state word: "Week done", "Record week",
    /// "Two short", "Nothing planned".
    static func weekWord(done: Int, target: Int, records: Int) -> String {
        guard (target > 0) else { return "Nothing planned" }
        if done >= target { return records > 0 ? "Record week" : "Week done" }
        return "\(spelled(target - done)) short"
    }

    /// The verdict as a sentence: "Two short." / "Week done." / "Record week."
    static func weekVerdict(done: Int, target: Int, records: Int) -> String {
        weekWord(done: done, target: target, records: records) + "."
    }

    /// What's left before Sunday: "Week done." / "One more by Sunday." /
    /// "Two more by Sunday."
    static func bySunday(left: Int) -> String {
        left <= 0 ? "Week done." : "\(spelled(left)) more by Sunday."
    }

    /// Volume against last week: "Volume up 12% on last week." / "Volume
    /// down 5% on last week." / "Volume level with last week."
    static func volume(change: Int) -> String {
        if change > 0 { return "Volume up \(change)% on last week." }
        if change < 0 { return "Volume down \(-change)% on last week." }
        return "Volume level with last week."
    }

    /// "No streak yet", "1-week streak", "6-week streak".
    static func streak(_ weeks: Int) -> String {
        weeks <= 0 ? "No streak yet" : "\(weeks)-week streak"
    }

    // MARK: Today

    /// Under the plan's name: "6 lifts, 19 sets. Bench Press first." An
    /// empty plan says how it works.
    static func plan(lifts: Int, sets: Int, first: String?) -> String {
        guard (lifts > 0) else { return "Empty workout. Add lifts as you go." }
        let size = "\(count(lifts, "lift", "lifts")), \(count(sets, "set", "sets"))."
        guard let first, !first.isEmpty else { return size }
        return "\(size) \(first) first."
    }

    /// A workout under way: "8 of 19 sets done. Incline DB Press now."
    static func underWay(done: Int, total: Int, now: String?) -> String {
        guard (total > 0) else { return "Empty workout. Add lifts as you go." }
        if done >= total { return total == 1 ? "Set done. Finish when you're ready." : "All \(total) sets done. Finish when you're ready." }
        let next = now.map { " \($0) now." } ?? ""
        if done <= 0 { return "Nothing logged yet.\(next)" }
        return "\(done) of \(count(total, "set", "sets")) done.\(next)"
    }

    /// Today saved: "Push Day saved. 62 min, 18 sets, 41,250 lb." Only the
    /// numbers there are.
    static func trained(name: String, minutes: Int?, sets: Int, volume: Int) -> String {
        var parts: [String] = []
        if let minutes, (minutes > 0) { parts.append("\(minutes) min") }
        if sets > 0 { parts.append(count(sets, "set", "sets")) }
        if volume > 0 { parts.append("\(grouped(Units.whole(volume))) \(Units.current.symbol)") }
        let head = "\(name.isEmpty ? "Workout" : name) saved."
        return parts.isEmpty ? head : "\(head) \(parts.joined(separator: ", "))."
    }

    /// A record today: "Bench Press beat its best." / "Bench Press and 2
    /// more beat their best."
    static func records(_ lifts: [String]) -> String {
        guard let first = lifts.first else { return "No records today." }
        if lifts.count == 1 { return "\(first) beat its best." }
        return "\(first) and \(lifts.count - 1) more beat their best."
    }

    /// Readiness asked for rest: "Readiness 41 after 5.2 h of sleep. Rest,
    /// and the streak is safe."
    static func rest(readiness: Int, sleep: Double) -> String {
        let hours = (sleep * 10).rounded() / 10
        let text = hours == hours.rounded() ? "\(Int(hours))" : "\(hours)"
        return "Readiness \(readiness) after \(text) h of sleep. Rest, and the streak is safe."
    }

    // MARK: Scope

    /// A confirmation that says what it touches: "Just for today. Push Day
    /// stays as it is."
    static func justToday(plan: String) -> String {
        let name = plan.trimmingCharacters(in: .whitespaces)
        return "Just for today. \(name.isEmpty ? "Your plan" : name) stays as it is."
    }

    /// The comeback: "Three lifts at 90% of last time. Just for today. Push
    /// Day stays as it is."
    static func comeback(lifts: Int, plan: String) -> String {
        guard (lifts > 0) else { return "Start light and get the rhythm back. \(justToday(plan: plan))" }
        let what = lifts == 1 ? "One lift" : "\(spelled(lifts)) lifts"
        return "\(what) at 90% of last time. \(justToday(plan: plan))"
    }

    /// Picking a program: "From your next workout. Your log stays as it is."
    /// or "Replaces 5/3/1 from your next workout. Your log stays as it is."
    static func programStart(current: String) -> String {
        let name = current.trimmingCharacters(in: .whitespaces)
        let lead = name.isEmpty ? "From your next workout." : "Replaces \(name) from your next workout."
        return "\(lead) Your log stays as it is."
    }

    /// Going back to a program you've been on: "Picks up where you left
    /// off: week 2 of 5 · next: Upper · B. Replaces PPL from your next
    /// workout. Your log stays as it is."
    static func programResume(status: String?, current: String) -> String {
        let name = current.trimmingCharacters(in: .whitespaces)
        var place = "Picks up where you left off"
        if let status, let first = status.first {
            let rest = String(status.dropFirst())
            place += ": \(first.lowercased())\(rest)"
        }
        let lead = name.isEmpty ? " from your next workout." : ". Replaces \(name) from your next workout."
        return "\(place)\(lead) Your log stays as it is."
    }

    /// What Restart from day 1 touches, said before it happens.
    static let programRestart = "Back to day 1 from your next workout, with the program's weights worked out fresh. Your log and records stay as they are."

    /// Leaving a program: "Your own plan from the next workout. 5/3/1 keeps
    /// its maxes."
    static func programLeave(current: String) -> String {
        let name = current.trimmingCharacters(in: .whitespaces)
        return "Your own plan from the next workout. \(name.isEmpty ? "The program" : name) keeps its maxes."
    }

    /// A session too short to celebrate: "2 sets, 6 min. Saved to your log."
    static func short(sets: Int, minutes: String) -> String {
        "\(count(sets, "set", "sets")), \(minutes) min. Saved to your log."
    }
}

/// How long a workout should take, from your own history when there is
/// some, else from the plan: every set's working time plus the rest after it
/// (none after the last set).
nonisolated enum WorkoutEstimate {
    /// One lift's share of the plan: how many sets, and the rest after each.
    nonisolated struct Block: Equatable, Sendable {
        let sets: Int
        let rest: Int
    }

    /// The time a working set takes before its rest, without history.
    static let workSeconds = 40

    /// Minutes, rounded, at least 1; nil with no sets.
    /// - Parameter minutesPerSet: your measured pace (`TrainPace`), which
    ///   wins when it's there.
    static func minutes(_ blocks: [Block], minutesPerSet: Double?) -> Int? {
        let sets = blocks.reduce(0) { $0 + max(0, $1.sets) }
        guard (sets > 0) else { return nil }
        if let pace = minutesPerSet, (pace > 0) {
            return max(1, Int((pace * Double(sets)).rounded()))
        }
        var seconds = 0
        for b in blocks where b.sets > 0 {
            seconds += b.sets * (workSeconds + max(0, b.rest))
        }
        // No rest after the last set of the workout.
        if let last = blocks.last(where: { $0.sets > 0 }) { seconds -= max(0, last.rest) }
        return max(1, Int((Double(seconds) / 60).rounded()))
    }
}
