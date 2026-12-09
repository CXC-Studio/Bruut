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
    /// A drop set: the position of the working set it followed. Nil for a
    /// working set. Drops are kept apart from the working sets (see
    /// `LiftHistory.drops(for:)`), so last time, bests and records never
    /// see them. `position` is then its place among that set's drops.
    var dropOf: Int? = nil
    /// The note written on the set, if any. Sets saved before notes existed
    /// have no key for it and read as nil; nothing else changes.
    var note: String? = nil
}

/// One weight and the most reps done with it, for a lift's rep records.
nonisolated struct RepPoint: Codable, Hashable, Sendable {
    var weight: Int
    var reps: Int
}

/// A lift's best so far: the heaviest weight with its reps (the least help
/// for assisted lifts), the most reps for bodyweight, the best estimated
/// max from sets of 1 to 10, and the most reps done at each weight
/// (`frontier`), so "more reps than ever at this weight or heavier" can
/// count as a record too.
nonisolated struct LiftBest: Codable, Hashable, Sendable {
    var weight: Int
    var reps: Int
    var e1rm: Int
    /// "Nov 18", or "earlier today" once a set in this workout raised it.
    var when: String
    /// The sets no other set beats on both weight and reps (heaviest
    /// first; for assisted lifts, least help first). Nil in a best saved
    /// before it existed: then only the heaviest set's reps are known.
    var frontier: [RepPoint]? = nil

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
        didSet {
            cached = nil
            cachedDrops = nil
        }
    }
    private static var store: HistoryStore<LoggedSet> {
        HistoryStore(key: key, version: version, defaults: defaults, log: log)
    }
    /// Drop sets, kept under a key of their own so nothing that reads the
    /// working sets (last time, bests, records, charts) ever counts them.
    static let dropsKey = "liftDropSets"
    private static var dropStore: HistoryStore<LoggedSet> {
        HistoryStore(key: dropsKey, version: version, defaults: defaults, log: log)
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

    private static var cachedDrops: Cached?

    /// The drop sets, decoded once per change, like the working sets.
    private static var currentDrops: Cached {
        guard !Motion.uiTesting else { return Cached(data: nil, list: [], byLift: [:]) }
        let data = defaults.data(forKey: dropsKey)
        if let c = cachedDrops, c.data == data { return c }
        let list = dropStore.load()
        let c = Cached(data: data, list: list, byLift: Dictionary(grouping: list, by: { name($0.lift) }))
        cachedDrops = c
        return c
    }

    /// Every drop set kept, in saved order.
    static var allDrops: [LoggedSet] { currentDrops.list }

    /// A lift's drop sets, from every workout.
    static func drops(for lift: String) -> [LoggedSet] { currentDrops.byLift[name(lift)] ?? [] }

    /// Called when a workout is finished. Working sets and drop sets
    /// (`dropOf` set) go to their own lists. A workout whose sets are
    /// already saved (the same `date`) adds nothing, so finishing twice
    /// can't double it.
    static func add(_ new: [LoggedSet]) {
        guard !Motion.uiTesting, !new.isEmpty else { return }
        let working = new.filter { $0.dropOf == nil }
        let dropped = new.filter { $0.dropOf != nil }
        if !working.isEmpty { append(working, to: store, existing: all) }
        if !dropped.isEmpty { append(dropped, to: dropStore, existing: allDrops) }
    }

    private static func append(_ new: [LoggedSet], to target: HistoryStore<LoggedSet>, existing: [LoggedSet]) {
        var list = existing
        let saved = Set(list.map(\.date))
        let fresh = new.filter { !saved.contains($0.date) }
        guard !fresh.isEmpty else {
            log.info("Skipped a workout's sets that were already saved")
            return
        }
        list.append(contentsOf: fresh)
        target.save(list)
    }

    /// A lift renamed (one you made): every set saved under the old name,
    /// working and drop, moves to the new one, so its history stays whole.
    /// Nothing else about the sets changes. The lists they replace stay as
    /// the backups.
    static func rename(_ old: String, to new: String) {
        guard !Motion.uiTesting, old != new else { return }
        let key = name(old)
        for target in [store, dropStore] {
            var list = target.load()
            guard list.contains(where: { name($0.lift) == key }) else { continue }
            for i in list.indices where name(list[i].lift) == key { list[i].lift = new }
            target.save(list)
        }
        cached = nil
        cachedDrops = nil
    }

    /// New installs and Erase all data start with no history. What was
    /// there stays in the backup key until Erase all data clears it.
    static func erase() {
        store.remove()
        dropStore.remove()
        cached = nil
        cachedDrops = nil
    }

    // MARK: Lifts from history

    /// The newest note written on a set of this lift, and the workout it
    /// was in: what the logger shows the next time the lift comes up.
    static func lastNote(for lift: String) -> (date: Date, text: String)? {
        let noted = sets(for: lift).filter { ($0.note ?? "").isEmpty == false }
        guard let newest = noted.max(by: { a, b in a.date != b.date ? a.date < b.date : a.position < b.position }),
              let text = newest.note else { return nil }
        return (newest.date, text)
    }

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
        let dropsByWorkout = Dictionary(grouping: drops(for: lift.name), by: { $0.date })
        var sessions: [LiftSession] = []
        for date in byWorkout.keys.sorted(by: >) {
            // Two workouts on one day still get their own row.
            var label = sessionDay.string(from: date)
            if seen.contains(label) { label += ", " + sessionTime.string(from: date) }
            seen.insert(label)
            let list = (byWorkout[date] ?? []).sorted { $0.position < $1.position }
            // Drop sets ride along for showing only: `sets` stays the working
            // sets, which last time, bests and records read.
            let dropLines = Self.dropLines(dropsByWorkout[date] ?? [])
            sessions.append(LiftSession(date: label, sets: list.map { "\($0.weight)×\($0.reps)" },
                                        drops: dropLines.isEmpty ? nil : dropLines))
        }
        out.history = sessions
        // Bests come from the working sets only: a drop set is never a record.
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

    /// A saved set line ("225×6", stored in pounds) as it's shown in your
    /// unit: "102×6" in kilograms. Anything that doesn't read stays as it is.
    nonisolated static func shownSet(_ text: String, _ unit: WeightUnit = Units.current) -> String {
        guard unit == .kg else { return text }
        let parts = text.split(separator: "×", maxSplits: 1)
        guard parts.count == 2, let w = Int(parts[0].trimmingCharacters(in: .whitespaces)) else { return text }
        return "\(Units.number(w, unit))×\(parts[1])"
    }

    /// One workout's drop sets as history lines, in set order, each under
    /// the set it followed.
    static func dropLines(_ drops: [LoggedSet]) -> [DropLine] {
        drops.filter { $0.dropOf != nil }
            .sorted { a, b in (a.dropOf ?? 0, a.position) < (b.dropOf ?? 0, b.position) }
            .map { DropLine(after: $0.dropOf ?? 0, set: "\($0.weight)×\($0.reps)") }
    }

    // MARK: Records

    /// What a lift's sets have to beat before anything is ticked today: its
    /// best, and the most reps it has done at each weight, read from its
    /// sessions ("225×6"). A lift with no best has nothing to beat.
    static func seed(_ lift: Lift) -> LiftBest {
        var b = LiftBest(weight: lift.best, reps: lift.bestReps, e1rm: lift.e1rm, when: lift.bestWhen)
        let r = rule(lift)
        guard !b.isEmpty, r != .reps else { return b }
        var points: [RepPoint] = [RepPoint(weight: b.weight, reps: b.reps)]
        for session in lift.history {
            for text in session.sets {
                let parts = text.split(separator: "×")
                guard parts.count == 2, let w = Int(parts[0]), let n = Int(parts[1]), n > 0 else { continue }
                points = frontier(adding: RepPoint(weight: w, reps: n), to: points, rule: r)
            }
        }
        b.frontier = points
        return b
    }

    /// The frontier with one more set: dropped if a set already there is at
    /// least as heavy (as little help) with at least as many reps, and
    /// anything it beats on both goes.
    static func frontier(adding p: RepPoint, to list: [RepPoint], rule: Rule) -> [RepPoint] {
        guard p.reps > 0 else { return list }
        if list.contains(where: { covers($0, p, rule: rule) }) { return list }
        let kept = list.filter { !covers(p, $0, rule: rule) } + [p]
        return kept.sorted { a, b in rule == .assist ? a.weight < b.weight : a.weight > b.weight }
    }

    /// `a` is at least as hard as `b` on weight and has at least its reps.
    private static func covers(_ a: RepPoint, _ b: RepPoint, rule: Rule) -> Bool {
        let asHard = rule == .assist ? a.weight <= b.weight : a.weight >= b.weight
        return asHard && a.reps >= b.reps
    }

    /// The most reps done before at this weight or heavier (for assisted
    /// lifts: with this much help or less). Without a frontier only the
    /// heaviest set is known: its reps at its own weight, and nothing
    /// lighter can be compared.
    static func mostReps(_ best: LiftBest, at weight: Int, rule: Rule) -> Int {
        let asHard: (Int) -> Bool = { w in rule == .assist ? w <= weight : w >= weight }
        guard let points = best.frontier else {
            return best.weight == weight ? best.reps : Int.max
        }
        var most = points.filter { asHard($0.weight) }.map(\.reps).max() ?? 0
        if asHard(best.weight) { most = max(most, best.reps) }
        return most
    }

    private static func effectiveReps(_ s: SetEntry, _ lift: Lift) -> Int {
        lift.unilateral ? min(s.reps, s.repsRight ?? s.reps) : s.reps
    }

    /// A new best, against a lift that has one (a lift's first workout sets
    /// its baseline and has no records):
    /// - weighted lifts: heavier than ever; or more reps than ever at this
    ///   weight or heavier (any number of reps, so 135 × 12 after 135 × 10
    ///   counts); or a higher estimated max (sets of 1 to 10).
    /// - assisted lifts: less help than ever, or more reps than ever with
    ///   this much help or less.
    /// - bodyweight: more reps than ever.
    /// Only all-time bests count: beating last time alone isn't a record.
    static func beats(_ s: SetEntry, lift: Lift, best: LiftBest) -> Bool {
        let reps = effectiveReps(s, lift)
        guard reps > 0 else { return false }
        let r = rule(lift)
        switch r {
        case .assist:
            guard best.weight > 0 else { return false }
            if s.weight < best.weight { return true }
            return reps > mostReps(best, at: s.weight, rule: r)
        case .reps:
            return best.reps > 0 && reps > best.reps
        case .load:
            guard best.weight > 0 else { return false }
            if s.weight > best.weight { return true }
            let e1 = SmartSets.estimatedMax(weight: s.weight, reps: reps) ?? 0
            if best.e1rm > 0, e1 > best.e1rm { return true }
            return reps > mostReps(best, at: s.weight, rule: r)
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
        // The date follows the heaviest set and the estimated max; a lighter
        // rep record only adds to the frontier.
        if b != best { b.when = when }
        if rule != .reps {
            let start: [RepPoint] = best.frontier ?? (best.isEmpty ? [] : [RepPoint(weight: best.weight, reps: best.reps)])
            b.frontier = frontier(adding: RepPoint(weight: weight, reps: reps), to: start, rule: rule)
        }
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
