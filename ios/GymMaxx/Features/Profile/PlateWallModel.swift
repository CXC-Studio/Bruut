import Foundation

// The Plate Wall's data: every record in the saved sets as a gold plate,
// grouped by lift. Pure: the sets and the way a lift name becomes a Lift
// are handed in, so tests give it their own history.
//
// What counts as a record is the app's own verdict, not a new rule. When a
// set is ticked, WorkoutSession asks `LiftHistory.beats` whether it passed
// the best from every earlier workout (raised by the sets ticked before it
// that day) and saves the answer as `LoggedSet.record`. The Done screen and
// the workout log then keep one record per lift per workout: the top
// record set (`CompletionReport.topSet`). A plate is exactly that set, and
// what it beat is the best the earlier workouts add up to, folded the same
// way `LiftHistory.apply` folds it (`LiftHistory.raise`), said the way the
// record sheet says it (`RecordWording.describe`). So the wall, the Done
// screen and Profile's record count always agree.

/// One record: the top record set of one lift in one workout.
struct RecordPlate: Identifiable, Hashable {
    /// The lift's name as the rack shows it (its newest spelling).
    let lift: String
    /// The workout's time, shared by every set from it.
    let date: Date
    let weight: Int
    /// Same scale as LiftBest.load, including the originally entered fractional mark.
    let recordLoad: Int64
    /// Reps, or the left side's for a one-side lift.
    let reps: Int
    let repsRight: Int?
    /// Engraved on the plate: "230 × 5", "70 × 9", "12 reps", "+25 × 6",
    /// "40 assist × 8".
    let setText: String
    /// The set with its unit: "230 lb × 5", "70 lb each × 9", "12 reps".
    let fullText: String
    /// The rule it passed: "Heaviest weight", "More reps at this weight".
    let kindTitle: String
    /// "+5", "+2", "−10". Empty when there was nothing to compare with.
    let gain: String
    /// "lb heavier", "reps at 230", "lb est. max", "lb less help".
    let gainLabel: String
    /// The whole sentence: "Heaviest yet: 5 lb over your best of 225 × 5 (Nov 18)".
    let line: String
    /// The best it beat, as a set: "225 × 5", "12 reps", "est. max 270".
    /// Empty when unknown.
    let before: String
    /// The best from every workout before this one.
    let previousBest: LiftBest
    /// The workout that set that best; nil when unknown.
    let previousDate: Date?

    var id: String { "\(lift.lowercased())|\(Int(date.timeIntervalSinceReferenceDate.rounded()))" }

    /// "Nov 14, 2026", as the plate's tag shows it.
    var dateText: String { PlateWall.tagText(date) }
}

/// Build 29: gold only on standing records. Each record beats the best
/// before it, so a lift's newest record stands and every earlier one was
/// beaten by the next record on the same lift.
nonisolated enum RecordStanding {
    /// For each record, the date the next record on the same lift beat
    /// it; a record missing from the result still stands. Lift names
    /// match without regard to case.
    static func beaten<ID: Hashable>(_ records: [(id: ID, lift: String, date: Date)]) -> [ID: Date] {
        var out: [ID: Date] = [:]
        for list in Dictionary(grouping: records, by: { $0.lift.lowercased() }).values {
            let sorted = list.sorted { $0.date < $1.date }
            for (i, r) in sorted.enumerated() where i + 1 < sorted.count {
                out[r.id] = sorted[i + 1].date
            }
        }
        return out
    }

    /// "beaten Nov 18".
    static func beatenText(_ date: Date) -> String {
        "beaten \(date.formatted(.dateTime.month(.abbreviated).day()))"
    }
}

extension PlateWall {
    /// Each beaten plate's id and the day it was beaten.
    static func beaten(_ plates: [RecordPlate]) -> [String: Date] {
        RecordStanding.beaten(plates.map { (id: $0.id, lift: $0.lift, date: $0.date) })
    }
}

/// One lift's plates on one bar, newest first.
struct PlateRack: Identifiable, Hashable {
    let lift: String
    /// Newest first; never empty.
    let plates: [RecordPlate]

    var id: String { lift.lowercased() }
    var newest: RecordPlate? { plates.first }
}

@MainActor
enum PlateWall {
    // MARK: Plates

    /// Every record in the saved sets as a plate, newest first: one per
    /// lift per workout, the top set among the sets saved as records.
    static func plates(from sets: [LoggedSet], lift resolve: (String) -> Lift?) -> [RecordPlate] {
        var out: [RecordPlate] = []
        for mine in Dictionary(grouping: sets, by: { $0.lift.lowercased() }).values {
            guard let name = mine.max(by: { $0.date < $1.date })?.lift else { continue }
            let lift = resolve(name) ?? fallback(name)
            guard lift.keepsRecords else { continue }
            let mine = LiftHistory.recordRows(comparable(mine, with: lift))
            var best = LiftBest.empty
            var bestDate: Date? = nil
            for workout in byWorkout(mine) {
                let flagged = workout.sets.filter(\.record).map { entry($0) }
                if let top = CompletionReport.topSet(flagged, lift: lift) {
                    out.append(plate(name: name, date: workout.date, set: top, lift: lift, best: best, bestDate: bestDate))
                }
                // Then the workout raises the best for the next one.
                for s in workout.sets {
                    let next = fold(best, s, lift: lift)
                    if next.load != best.load || next.reps != best.reps { bestDate = workout.date }
                    best = next
                }
            }
        }
        return out.sorted { a, b in a.date != b.date ? a.date > b.date : a.lift < b.lift }
    }

    /// Plates grouped by lift on their own bars: plates newest first, the
    /// bar with the newest plate first.
    static func racks(_ plates: [RecordPlate]) -> [PlateRack] {
        let groups = Dictionary(grouping: plates, by: { $0.lift.lowercased() })
        let racks = groups.values.compactMap { list -> PlateRack? in
            let sorted = list.sorted { $0.date > $1.date }
            guard let first = sorted.first else { return nil }
            return PlateRack(lift: first.lift, plates: sorted)
        }
        return racks.sorted { a, b in
            let da = a.newest?.date ?? .distantPast, db = b.newest?.date ?? .distantPast
            return da != db ? da > db : a.lift < b.lift
        }
    }

    // MARK: The rule, replayed

    /// The sets with `record` worked out again the way the logger works it
    /// out as each set is ticked: against the best from every earlier
    /// workout, raised by the sets before it that day. A lift's first
    /// workout has nothing to beat. Used for the screenshot walk's demo
    /// history, and by tests to check the saved flags follow the rule.
    static func flagged(_ sets: [LoggedSet], lift resolve: (String) -> Lift?) -> [LoggedSet] {
        var out: [LoggedSet] = []
        for mine in Dictionary(grouping: sets, by: { $0.lift.lowercased() }).values {
            guard let name = mine.max(by: { $0.date < $1.date })?.lift else { continue }
            let lift = resolve(name) ?? fallback(name)
            var seed = LiftBest.empty
            for workout in byWorkout(mine) {
                var today = lift.keepsRecords ? seed : LiftBest.empty
                let marked = LiftHistory.recordRows(workout.sets)
                for (original, row) in zip(workout.sets, marked) {
                    var copy = original
                    let e = entry(row)
                    copy.record = LiftHistory.beats(e, lift: lift, best: today)
                    today = LiftHistory.raised(today, by: e, lift: lift)
                    out.append(copy)
                }
                for s in marked { seed = fold(seed, s, lift: lift) }
            }
        }
        return out.sorted { a, b in a.date != b.date ? a.date < b.date : a.position < b.position }
    }

    /// A lift's best after `sets`, folded the way `LiftHistory.apply` folds
    /// the saved sets.
    static func best(of sets: [LoggedSet], lift: Lift, from start: LiftBest = .empty) -> LiftBest {
        var b = start
        for workout in byWorkout(LiftHistory.recordRows(comparable(sets, with: lift))) {
            for s in workout.sets { b = fold(b, s, lift: lift) }
        }
        return b
    }

    /// Raw history remains available even when its station is unknown.
    private static func comparable(_ rows: [LoggedSet], with lift: Lift) -> [LoggedSet] {
        guard !Motion.uiTesting else { return rows }
        if StationBook.requires(lift.kit) {
            return LiftHistory.compatible(rows, with: lift)
        }
        // A deleted stack exercise may no longer resolve in the catalog.
        return rows.filter { $0.stationID == nil && !StationBook.requires($0.equipment ?? "") }
    }

    /// Reuse the record wall's station check before comparing loads across
    /// visits. Assistance is a counterweight, never a load to rank or estimate.
    static func loadGroups(_ rows: [LoggedSet]) -> [[LoggedSet]] {
        let groups = Dictionary(grouping: rows, by: { $0.lift.lowercased() })
        return LiftHistory.withSnapshot {
            groups.values.compactMap { group -> [LoggedSet]? in
                guard let name = group.first?.lift else { return nil }
                let lift = resolve(name) ?? fallback(name)
                guard lift.equipment != .assisted else { return nil }
                let eligible = comparable(group, with: lift)
                return eligible.isEmpty ? nil : eligible
            }
        }
    }

    // MARK: From the phone

    /// The library lift for a logged name. A program's extra volume sets
    /// (", volume") are the same lift but never count records.
    static func resolve(_ name: String) -> Lift? {
        guard var lift = LiftKit.lift(named: name) else { return nil }
        if name.hasSuffix(", volume") { lift.keepsRecords = false }
        return lift
    }

    private struct CacheKey: Equatable {
        let sets: [LoggedSet]
        let registry: Data?
        let custom: Data?
        let gym: Int
    }
    private static var cache: (key: CacheKey, plates: [RecordPlate])?

    /// Keep the copy-on-write list itself. A rename or correction can
    /// preserve both the row count and newest date.
    /// The screenshot walk (-uiTesting) shows a demo history instead.
    static func current(now: Date = .now) -> [RecordPlate] {
        let sets = currentSets(now: now)
        let key = CacheKey(sets: sets, registry: UserDefaults.standard.data(forKey: StationBook.key),
                           custom: CustomExercises.defaults.data(forKey: CustomExercises.key),
                           gym: UserDefaults.standard.integer(forKey: "gymKind"))
        if let c = cache, c.key == key { return c.plates }
        let list = plates(from: sets, lift: resolve)
        cache = (key, list)
        return list
    }

    /// The sets the Year in Iron and the wall read: this phone's, or the
    /// demo's under -uiTesting.
    static func currentSets(now: Date = .now) -> [LoggedSet] {
        Motion.uiTesting ? demoSets(now: now) : LiftHistory.committedSets(now: now)
    }

    // MARK: Demo (UI tests only)

    /// Sets for the demo workouts TrainingLog seeds under -uiTesting
    /// (`DemoLog`), flagged by the real rule. Never saved, never shown
    /// outside UI test runs.
    static func demoSets(now: Date) -> [LoggedSet] {
        guard Motion.uiTesting else { return [] }
        if let edited = WorkoutEdit.demoLists {
            // Build 28: the demo as edited in this test, and the sets of
            // anything finished since.
            let base = DemoLog.build(dates: TrainingLog.demoBaseLogs.map(\.date)).sets
            return (edited.sets + base.filter { !WorkoutEdit.demoSeen.contains($0.date) }).filter { $0.date <= now }
        }
        return demo(dates: TrainingLog.logs.map(\.date).filter { $0 <= now })
    }

    /// The demo's drop sets, kept apart from the working sets as the app
    /// keeps them. Empty outside UI test runs.
    static func demoDrops(now: Date = .now) -> [LoggedSet] {
        guard Motion.uiTesting else { return [] }
        if let edited = WorkoutEdit.demoLists {
            let base = DemoLog.build(dates: TrainingLog.demoBaseLogs.map(\.date)).drops
            return (edited.drops + base.filter { !WorkoutEdit.demoSeen.contains($0.date) }).filter { $0.date <= now }
        }
        return DemoLog.build(dates: TrainingLog.logs.map(\.date).filter { $0 <= now }).drops
    }

    /// The drop sets the calendar and a lift's page read: this phone's, or
    /// the demo's under -uiTesting.
    static func currentDrops(now: Date = .now) -> [LoggedSet] {
        Motion.uiTesting ? demoDrops(now: now) : LiftHistory.allDrops
    }

    /// The demo history for workouts on `dates`. Split out so it stays
    /// testable without the -uiTesting flag.
    static func demo(dates: [Date]) -> [LoggedSet] {
        DemoLog.build(dates: dates).sets
    }

    // MARK: Pieces

    /// One workout's sets for a lift, in set order, workouts oldest first.
    private static func byWorkout(_ sets: [LoggedSet]) -> [(date: Date, sets: [LoggedSet])] {
        let groups = Dictionary(grouping: sets, by: { (s: LoggedSet) in s.date })
        let list: [(date: Date, sets: [LoggedSet])] = groups.map { (entry: (key: Date, value: [LoggedSet])) in
            (date: entry.key, sets: entry.value.sorted { (a: LoggedSet, b: LoggedSet) in a.position < b.position })
        }
        return list.sorted { (a: (date: Date, sets: [LoggedSet]), b: (date: Date, sets: [LoggedSet])) in a.date < b.date }
    }

    /// One set folded into a best, as `LiftHistory.apply` does it.
    private static func fold(_ best: LiftBest, _ s: LoggedSet, lift: Lift) -> LiftBest {
        let reps = lift.unilateral ? min(s.reps, s.repsRight ?? s.reps) : s.reps
        return LiftHistory.raise(best, weight: s.weight, reps: reps, rule: LiftHistory.rule(lift), when: dayText(s.date), mark: s.enteredLoad)
    }

    /// A saved set as the logger's ticked set.
    private static func entry(_ s: LoggedSet) -> SetEntry {
        SetEntry(weight: s.weight, reps: s.reps, prevWeight: 0, prevReps: 0, done: true, isRecord: s.record,
                 repsRight: s.repsRight, rpe: s.rpe,
                 enteredLoad: s.enteredLoad ?? EnteredLoad(String(s.weight), unit: .lb))
    }

    private static func plate(name: String, date: Date, set s: SetEntry, lift: Lift, best: LiftBest, bestDate: Date?) -> RecordPlate {
        let reps = lift.unilateral ? "\(s.reps)/\(s.repsRight ?? s.reps)" : "\(s.reps)"
        let full = CompletionReport.setText(s, lift: lift)
        let engraved: String
        let label = s.recordMark.map { $0.unit == Units.current ? $0.token : "\($0.token) \($0.unit.symbol)" }
            ?? Units.number(s.weight)
        switch lift.equipment {
        case .bodyweight: engraved = "\(reps) reps"
        case .weighted: engraved = "+\(label) × \(reps)"
        case .assisted: engraved = "\(label) assist × \(reps)"
        default: engraved = "\(label) × \(reps)"
        }
        // A record always had a best to beat; a history that lost it still
        // shows the set, without a comparison it can't back up.
        guard !best.isEmpty else {
            return RecordPlate(lift: name, date: date, weight: s.weight, recordLoad: s.recordLoad, reps: s.reps, repsRight: s.repsRight,
                               setText: engraved, fullText: full, kindTitle: RecordWording.Kind.best.title,
                               gain: "", gainLabel: "", line: "Your best set yet", before: "",
                               previousBest: best, previousDate: nil)
        }
        let beat = RecordWording.describe(set: s, lift: lift, over: best)
        let dated = beat.kind != .estimatedMax && beat.kind != .best &&
            (beat.kind != .moreReps || s.recordLoad == best.load)
        return RecordPlate(lift: name, date: date, weight: s.weight, recordLoad: s.recordLoad, reps: s.reps, repsRight: s.repsRight,
                           setText: engraved, fullText: full, kindTitle: beat.kind.title,
                           gain: beat.gain, gainLabel: beat.label, line: beat.line, before: beat.before,
                           previousBest: best, previousDate: dated ? bestDate : nil)
    }

    /// A lift the library doesn't know: a plain barbell lift, the rule the
    /// app uses for any kit it can't name.
    static func fallback(_ name: String) -> Lift {
        Lift(id: name, name: name, kit: "Barbell", sets: 0, reps: 0, today: 0, best: 0, bestReps: 0, bestWhen: "",
             e1rm: 0, gain: 0, trend: [], history: [], repBests: [], volume: "0", primary: "", secondary: "",
             steps: [], cue: "", mistake: "", keepsRecords: !name.hasSuffix(", volume"))
    }

    /// "Nov 18", the way a best's day is written in the record lines.
    static func dayText(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).day())
    }

    /// The day with its year, in the phone's order: "Nov 14, 2026".
    static func tagText(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).year())
    }
}

extension RecordPlate {
    var isMainRecord: Bool { HomeGlance.isMainLift(lift) }

    var newHeaviest: Bool {
        isMainRecord && previousBest.load > 0 && recordLoad > previousBest.load
    }

    /// The newest day first. Prefer a main lift, then the heaviest, with a
    /// stable tie break for multiple visits on the same day.
    static func lead(_ plates: [RecordPlate], calendar: Calendar) -> RecordPlate? {
        guard let newest = plates.map(\.date).max() else { return nil }
        return plates.filter { calendar.isDate($0.date, inSameDayAs: newest) }.max {
            if $0.isMainRecord != $1.isMainRecord { return $1.isMainRecord }
            if $0.recordLoad != $1.recordLoad { return $0.recordLoad < $1.recordLoad }
            if $0.date != $1.date { return $0.date < $1.date }
            return $0.lift > $1.lift
        }
    }
}
