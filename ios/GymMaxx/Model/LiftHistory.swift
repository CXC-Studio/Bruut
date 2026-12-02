import Foundation
import os

/// One finished working set, kept on the phone. Warm-ups aren't sets in
/// the logger, so they never land here.
nonisolated struct LoggedSet: Codable, Hashable, Sendable {
    /// The lift's name, the way records and the workout log name it.
    var lift: String
    /// The workout's own time, shared by every set from it: when it was
    /// started from 3 Dec 2026, when it was finished before that. It also
    /// tells one workout from another, so the same one is never added twice.
    var date: Date
    /// Position in the workout, from 0.
    var position: Int
    var weight: Int
    /// Reps, or the left side's for a one-side lift.
    var reps: Int
    var repsRight: Int?
    var rpe: Double?
    var record: Bool
}

/// A lift's best so far: the heaviest weight with its reps (the least help
/// for assisted lifts), the most reps for bodyweight, and the best
/// estimated max from sets of 1 to 10.
nonisolated struct LiftBest: Codable, Hashable, Sendable {
    var weight: Int
    var reps: Int
    var e1rm: Int
    /// "Nov 18", or "earlier today" once a set in this workout raised it.
    var when: String

    static let empty = LiftBest(weight: 0, reps: 0, e1rm: 0, when: "")
    /// Nothing to beat yet: a new lift, or one that never counts records.
    var isEmpty: Bool { weight == 0 && reps == 0 && e1rm == 0 }
}

/// Every finished set, by lift, saved next to the workout log. Last time,
/// progression prefill and Targets, and the record a set has to beat come
/// from here once a lift has history; until then they come from the plan
/// or the demo lifts. UI tests never read or write it, so the screenshot
/// walk shows the same demo numbers every run.
@MainActor
enum LiftHistory {
    static let key = "liftSets"
    /// The shape of the saved sets. Raise it when `LoggedSet` changes in a
    /// way older builds can't read. Bare lists from before it read as 1.
    static let version = 1
    private static let log = Logger(subsystem: "com.skyhuddle.bruut", category: "history")
    /// Where the sets are kept. The app uses `.standard`; unit tests point
    /// it at a suite of their own.
    static var defaults: UserDefaults = .standard {
        didSet { cached = nil }
    }
    private static var store: HistoryStore<LoggedSet> {
        HistoryStore(key: key, version: version, defaults: defaults, log: log)
    }

    enum Rule { case load, assist, reps }

    static func rule(_ lift: Lift) -> Rule {
        switch lift.equipment {
        case .assisted: .assist
        case .bodyweight: .reps
        default: .load
        }
    }

    // MARK: Store

    private struct Cached { let data: Data?; let list: [LoggedSet]; let byLift: [String: [LoggedSet]] }
    private static var cached: Cached?

    private static func name(_ s: String) -> String { s.lowercased() }

    /// Every set in saved order, and the same grouped by lowercased lift
    /// name. Decoded once per change. Saved bytes that don't read are kept
    /// aside by the store and read as no history; they're never written over.
    private static var current: Cached {
        guard !Motion.uiTesting else { return Cached(data: nil, list: [], byLift: [:]) }
        let data = defaults.data(forKey: key)
        if let c = cached, c.data == data { return c }
        let list = store.load()
        let c = Cached(data: data, list: list, byLift: Dictionary(grouping: list, by: { name($0.lift) }))
        cached = c
        return c
    }

    static var all: [LoggedSet] { current.list }

    static func sets(for lift: String) -> [LoggedSet] { current.byLift[name(lift)] ?? [] }

    /// Called when a workout is finished. A workout whose sets are already
    /// saved (the same `date`) adds nothing, so finishing twice can't
    /// double it.
    static func add(_ new: [LoggedSet]) {
        guard !Motion.uiTesting, !new.isEmpty else { return }
        var list = all
        let saved = Set(list.map(\.date))
        let fresh = new.filter { !saved.contains($0.date) }
        guard !fresh.isEmpty else {
            log.info("Skipped a workout's sets that were already saved")
            return
        }
        list.append(contentsOf: fresh)
        store.save(list)
    }

    /// New installs and Erase all data start with no history. What was
    /// there stays in the backup key until Erase all data clears it.
    static func erase() {
        store.remove()
        cached = nil
    }

    // MARK: Lifts from history

    /// The newest workout's sets for a lift, in order, or none.
    static func lastWorkout(for lift: String) -> [LoggedSet] {
        let mine = sets(for: lift)
        guard let newest = mine.map(\.date).max() else { return [] }
        return mine.filter { $0.date == newest }.sorted { $0.position < $1.position }
    }

    /// The lift with its history, best and est. max from sets logged on
    /// this phone. A lift with none comes back as it was.
    static func apply(_ lift: Lift) -> Lift {
        let mine = sets(for: lift.name)
        guard !mine.isEmpty else { return lift }
        var out = lift
        var seen: Set<String> = []
        let byWorkout = Dictionary(grouping: mine, by: { $0.date })
        var sessions: [LiftSession] = []
        for date in byWorkout.keys.sorted(by: >) {
            // Two workouts on one day still get their own row.
            var label = sessionDay.string(from: date)
            if seen.contains(label) { label += ", " + sessionTime.string(from: date) }
            seen.insert(label)
            let list = (byWorkout[date] ?? []).sorted { $0.position < $1.position }
            sessions.append(LiftSession(date: label, sets: list.map { "\($0.weight)×\($0.reps)" }))
        }
        out.history = sessions
        guard lift.keepsRecords else { return out }
        var b = LiftBest.empty
        for s in mine.sorted(by: { $0.date < $1.date }) {
            let reps = lift.unilateral ? min(s.reps, s.repsRight ?? s.reps) : s.reps
            b = raise(b, weight: s.weight, reps: reps, rule: rule(lift), when: bestDay.string(from: s.date))
        }
        out.best = b.weight
        out.bestReps = b.reps
        out.e1rm = b.e1rm
        out.bestWhen = b.when
        return out
    }

    // MARK: Records

    /// What a lift's sets have to beat before anything is ticked today.
    static func seed(_ lift: Lift) -> LiftBest {
        LiftBest(weight: lift.best, reps: lift.bestReps, e1rm: lift.e1rm, when: lift.bestWhen)
    }

    private static func effectiveReps(_ s: SetEntry, _ lift: Lift) -> Int {
        lift.unilateral ? min(s.reps, s.repsRight ?? s.reps) : s.reps
    }

    /// A new best. Assisted lifts count less help; bodyweight counts reps;
    /// everything else a heavier weight or a higher estimated max, worked
    /// out the same way as everywhere else in the app.
    static func beats(_ s: SetEntry, lift: Lift, best: LiftBest) -> Bool {
        let reps = effectiveReps(s, lift)
        guard reps > 0 else { return false }
        switch rule(lift) {
        case .assist: return best.weight > 0 && s.weight < best.weight
        case .reps: return best.reps > 0 && reps > best.reps
        case .load:
            guard best.weight > 0 else { return false }
            let e1 = SmartSets.estimatedMax(weight: s.weight, reps: reps) ?? 0
            return (best.e1rm > 0 && e1 > best.e1rm) || s.weight > best.weight
        }
    }

    /// The best after a set is ticked today. A lift with nothing to beat
    /// stays that way, so a new lift's first workout has no records.
    static func raised(_ best: LiftBest, by s: SetEntry, lift: Lift) -> LiftBest {
        guard !best.isEmpty else { return best }
        return raise(best, weight: s.weight, reps: effectiveReps(s, lift), rule: rule(lift), when: "earlier today")
    }

    /// Folds one set into a best.
    static func raise(_ best: LiftBest, weight: Int, reps: Int, rule: Rule, when: String) -> LiftBest {
        guard reps > 0 else { return best }
        var b = best
        switch rule {
        case .assist:
            if b.isEmpty || weight < b.weight {
                b.weight = weight
                b.reps = reps
            } else if weight == b.weight, reps > b.reps {
                b.reps = reps
            }
        case .reps:
            if reps > b.reps { b.reps = reps }
        case .load:
            if b.isEmpty || weight > b.weight {
                b.weight = weight
                b.reps = reps
            } else if weight == b.weight, reps > b.reps {
                b.reps = reps
            }
            if let e1 = SmartSets.estimatedMax(weight: weight, reps: reps), e1 > b.e1rm { b.e1rm = e1 }
        }
        if b != best { b.when = when }
        return b
    }

    // MARK: Formatting

    private static let sessionDay: DateFormatter = {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("EEEMMMd")
        return f
    }()

    private static let sessionTime: DateFormatter = {
        let f = DateFormatter()
        f.timeStyle = .short
        return f
    }()

    private static let bestDay: DateFormatter = {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("MMMd")
        return f
    }()
}
