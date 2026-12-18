import Foundation
import os

/// Voluntary and separate from set notes and from progression.
nonisolated enum LiftTechnique: String, Codable, Sendable {
    case betterControl, consistentRange, changedTechnique

    var observation: String {
        switch self {
        case .betterControl: "You reported better control."
        case .consistentRange: "You reported consistent range of motion."
        case .changedTechnique: "You reported a change in technique. No comparison this time."
        }
    }
}

/// Frozen before logging. Set identity survives removing a middle row,
/// adding a replacement, or resuming a workout after a restart.
nonisolated struct LiftPrescription: Codable, Hashable, Sendable {
    nonisolated struct Target: Codable, Hashable, Sendable {
        let id: UUID
        let numbers: Progression.Numbers
    }

    /// Unit is the display unit at Start. The integer targets remain historical pounds.
    let displayUnit: String?
    /// A different home/commercial setting is evidence of a change.
    /// The same value is not proof that a stack or pulley is the same.
    let gymKind: Int?
    /// Bound once when the prescription is prepared. A legacy nil remains unknown.
    let stationID: UUID?
    var hasCurrentStation: Bool {
        guard StationBook.requires(equipment) else { return true }
        guard let stationID, gymKind == Self.currentGym(for: equipment) else { return false }
        return stationID == StationBook.currentID(kit: equipment, exerciseID: exerciseID)
    }
    static func currentGym(for kit: String) -> Int? {
        StationBook.requires(kit) ? UserDefaults.standard.integer(forKey: "gymKind") : nil
    }
    let exerciseID: String?
    let hands: Int?
    let unilateral: Bool?
    let role: String?
    let occurrence: String
    let equipment: String
    // Keep the routine definition distinct from the current working targets.
    // A rep earned at a rack gap is not an edit to the routine.
    let routineReps: Int?
    let routineWeight: Int?
    let targets: [Target]
    var temporary: Bool
    let program: Bool

    /// Absent means a legacy request. Never infer acceptance from logged reps.
    var repStyle: RepStyle? = nil
    var stopped: Bool? = nil
    var technique: LiftTechnique? = nil
    var nextPlanEdited: Bool? = nil
    var editedTodayPlan: Bool? = nil
    var order: Int? = nil
    var prescribedRest: Int? = nil
    var restContext: Plateau.Context? = nil
    var accepted: [Target]? = nil
    var plateau: Plateau.Trial? = nil
    /// Range identity stays stable while a program asks for different rep vectors.
    var rangeKey: String? = nil
    var rangeHigh: Int? = nil
    var rangeProgram: String? = nil
    var shortenedBy: UUID? = nil
    var barMark: Double? = nil
    var pinStep: Double? = nil
    var rackVerified: Bool? = nil

    @MainActor init(lift: Lift, rows: [SetEntry], temporary: Bool, program: Bool = false) {
        displayUnit = Units.current.rawValue
        gymKind = Self.currentGym(for: lift.kit)
        stationID = StationBook.currentID(kit: lift.kit, exerciseID: lift.exerciseID)
        exerciseID = lift.exerciseID
        hands = lift.hands
        unilateral = lift.unilateral
        role = lift.keepsRecords ? "working" : "volume"
        occurrence = lift.id
        equipment = lift.kit
        routineReps = lift.reps
        routineWeight = lift.today
        targets = rows.map { Target(id: $0.id, numbers: .init(weight: $0.weight, reps: $0.reps, repsRight: $0.repsRight)) }
        self.temporary = temporary
        self.program = program
        repStyle = lift.repStyle
        prescribedRest = lift.restSeconds
        restContext = Plateau.Context(intent: UserDefaults.standard.object(forKey: "goal") as? Int)
        switch lift.equipment {
        // The bar this lift is loaded on (build 28: an EZ or trap bar too).
        case .barbell: barMark = LiftBars.bar(for: lift).weight
        case .machine, .cable: pinStep = Loading.stepValue(lift.equipment)
        case .dumbbell: rackVerified = Loading.hasValidRack(Units.current)
        default: break
        }
    }

    func qualifies(_ done: [SetEntry]) -> Bool {
        review(done).qualified
    }

    nonisolated struct Shortfall: Equatable, Sendable {
        let index: Int
        let side: String?
        let actual: Int
        let target: Int

        var description: String {
            let place = side.map { " (\($0))" } ?? ""
            return "Set \(index + 1)\(place) reached \(actual) of \(target)"
        }
    }

    /// Count only requested IDs. An extra row is still logged work, but
    /// cannot fill a gap. A different load tells us nothing about how many
    /// reps the lifter could have done at the requested load.
    nonisolated struct Review: Sendable {
        var completed = 0
        var shortfalls: [Shortfall] = []
        var differentLoad = false
        var complete = false
        var qualified = false
    }

    func review(_ done: [SetEntry]) -> Review {
        var result = Review()
        guard !targets.isEmpty, done.allSatisfy({ $0.replacementFor == nil || $0.replacementFor == $0.id }),
              targets.count <= 100, Set(targets.map(\.id)).count == targets.count,
              Set(done.map(\.id)).count == done.count else { return result }
        var comparable = true
        for (index, target) in targets.enumerated() {
            guard let row = done.first(where: { $0.id == target.id && $0.done }) else { continue }
            result.completed += 1
            let asked = target.numbers
            guard (0...100_000).contains(asked.weight), (1...9999).contains(asked.reps),
                  (1...9999).contains(asked.repsRight ?? 1),
                  (0...9999).contains(row.reps), (0...9999).contains(row.repsRight ?? 0),
                  (asked.repsRight != nil) == (row.repsRight != nil),
                  unilateral == nil || unilateral == (asked.repsRight != nil) else {
                comparable = false
                continue
            }
            switch equipment {
            case "Bodyweight": if asked.weight != 0 { comparable = false }
            case "Weighted", "Assisted": break
            default: if asked.weight == 0 { comparable = false }
            }
            guard row.weight == asked.weight,
                  row.enteredLoad?.matchesTarget(pounds: asked.weight, displayUnit: displayUnit) != false else {
                result.differentLoad = true
                continue
            }
            if row.reps < asked.reps {
                result.shortfalls.append(.init(index: index, side: asked.repsRight == nil ? nil : "left",
                                               actual: row.reps, target: asked.reps))
            }
            if let right = asked.repsRight, let actual = row.repsRight, actual < right {
                result.shortfalls.append(.init(index: index, side: "right", actual: actual, target: right))
            }
        }
        result.complete = comparable && !result.differentLoad && result.completed == targets.count
        result.qualified = result.complete && !temporary && rackVerified != false && shortenedBy == nil && stopped != true && result.shortfalls.isEmpty
        return result
    }

    /// Row IDs change on each visit. All prescription values and the
    /// movement's identity must still agree before comparing two visits.
    func sameRoutineTargets(as other: Self) -> Bool {
        !program && !other.program && !temporary && !other.temporary &&
        technique != .changedTechnique && other.technique != .changedTechnique &&
        stopped != true && other.stopped != true && repStyle?.scoring == other.repStyle?.scoring &&
        occurrence == other.occurrence && equipment == other.equipment &&
        exerciseID != nil && exerciseID == other.exerciseID &&
        hands == other.hands && unilateral == other.unilateral && role == other.role &&
        displayUnit == other.displayUnit && stationID == other.stationID && gymKind == other.gymKind &&
        barMark == other.barMark && pinStep == other.pinStep && rackVerified == other.rackVerified &&
        routineReps == other.routineReps && routineWeight == other.routineWeight &&
        targets.map(\.numbers) == other.targets.map(\.numbers)
    }
}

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
    /// The first completed row carries the whole prescription once per lift.
    /// Missing fields identify older logs. Preserve those without assuming success.
    var prescription: LiftPrescription? = nil
    var qualified: Bool? = nil
    var targetPosition: Int? = nil
    var matchedTarget: Bool? = nil
    var rowID: UUID? = nil
    var enteredLoad: EnteredLoad? = nil
    var exerciseID: String? = nil
    var equipment: String? = nil
    var hands: Int? = nil
    var unilateral: Bool? = nil
    var gymKind: Int? = nil
    /// Distinct routine slots can have the same exercise and set number.
    var occurrence: String? = nil
    var parentRowID: UUID? = nil
    var stationID: UUID? = nil
    /// A new attempt against the original missing row. Unrelated extras have no link.
    var replacementFor: UUID? = nil
    var timing: LiveCoach.Timing? = nil
    var origin: LiveCoach.Origin? = nil

    func matches(id: String?, kit: String, implements: Int, oneSide: Bool) -> Bool {
        matches(id: id, kit: kit, implements: implements, oneSide: oneSide,
                selected: StationBook.currentID(kit: kit, exerciseID: id))
    }

    func matches(id: String?, kit: String, implements: Int, oneSide: Bool, selected: UUID?) -> Bool {
        if StationBook.requires(kit) {
            guard let stationID, stationID == selected, let id, exerciseID == id, equipment == kit,
                  hands == implements, unilateral == oneSide, gymKind == LiftPrescription.currentGym(for: kit),
                  occurrence != nil, rowID != nil else { return false }
            if let prescription {
                guard prescription.stationID == stationID, prescription.exerciseID == id,
                      prescription.gymKind == gymKind, prescription.equipment == kit,
                      prescription.occurrence == occurrence else { return false }
            }
        }
        return (exerciseID == nil || exerciseID == id) &&
        (equipment == nil || equipment == kit) &&
        (hands == nil || hands == implements) &&
        (unilateral == nil || unilateral == oneSide) &&
        (gymKind == nil || gymKind == LiftPrescription.currentGym(for: kit))
    }

    var loadMeaning: String? {
        guard let equipment else { return nil }
        switch equipment {
        case "Bodyweight": return "reps only"
        case "Assisted": return "assistance"
        case "Weighted": return "added"
        case "Dumbbells", "Kettlebell": return "per implement"
        case "Cable", "Machine": return "stack setting"
        case "Barbell": return "total"
        default: return nil
        }
    }

    var eligibleForEstimate: Bool {
        qualified == true && matchedTarget == true && dropOf == nil && weight > 0 &&
            (1...10).contains(min(reps, repsRight ?? reps))
    }
}

/// One weight and the most reps done with it, for a lift's rep records.
nonisolated struct RepPoint: Codable, Hashable, Sendable {
    var weight: Int
    var reps: Int
    var mark: EnteredLoad? = nil

    /// Integer kg × 10¹¹ distinguishes 22.5 kg and 50 lb even when both
    /// stored projections are 50. Older rows have only a pound projection.
    static func load(_ pounds: Int, _ mark: EnteredLoad?) -> Int64 {
        mark?.scaledKilograms ?? (Int64(min(100_000, max(0, pounds))) * 45_359_237_000)
    }

    var load: Int64 { Self.load(weight, mark) }
    var valid: Bool {
        guard (0...100_000).contains(weight) else { return false }
        guard let mark else { return true }
        return Units.pounds(Double(mark.milliUnits) / 1000, mark.unit) == weight ||
            mark.matchesTarget(pounds: weight, displayUnit: mark.unit.rawValue)
    }
}

extension SetEntry {
    /// A confirmed default in kg uses the visible half-kilo mark. Replays
    /// from history supply their own unit instead of the current preference.
    nonisolated var recordMark: EnteredLoad? {
        enteredLoad ?? (Units.current == .kg ? EnteredLoad(Units.number(weight, .kg), unit: .kg) : nil)
    }
    nonisolated var recordLoad: Int64 { RepPoint.load(weight, recordMark) }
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
    var mark: EnteredLoad? = nil
    var load: Int64 { RepPoint.load(weight, mark) }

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
    static var store: HistoryStore<LoggedSet> {
        HistoryStore(key: key, version: version, defaults: defaults, log: log)
    }
    /// Drop sets, kept under a key of their own so nothing that reads the
    /// working sets (last time, bests, records, charts) ever counts them.
    static let dropsKey = "liftDropSets"
    static var dropStore: HistoryStore<LoggedSet> {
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

    private struct Cached {
        let data: Data?
        let list: [LoggedSet]
        let byLift: [String: [LoggedSet]]
        var readable = true
    }
    private static var cached: Cached?

    // MainActor, synchronous, read-only. Don't let a preview retain a
    // snapshot past its own call or serve the next preview from old bytes.
    private static var snapshot: (work: Cached, drops: Cached, logs: [WorkoutLog])?
    static var snapshotLogs: [WorkoutLog]? { snapshot?.logs }

    /// Build a plan from one set of inputs. Check them again before handing
    /// out advice. A writer changed them? Retry once, then withhold the plan.
    /// The closure can run twice, so it must not start a workout or save.
    static func withSnapshot<Row>(_ read: () -> [Row]) -> [Row] {
        guard snapshot == nil, !Motion.uiTesting else { return read() }
        for _ in 0..<2 {
            let db = defaults
            let logDB = TrainingLog.defaults
            let library = CustomExercises.defaults
            let customs = library.data(forKey: CustomExercises.key)
            let stations = UserDefaults.standard.data(forKey: StationBook.key)
            let gym = UserDefaults.standard.integer(forKey: "gymKind")
            let unit = Units.current
            let held = SavedWorkout.hold
            let work = current, drops = currentDrops
            let bytes = logDB.data(forKey: TrainingLog.logKey)
            snapshot = (work, drops, TrainingLog.readLogs(snapshot: bytes))
            previewEvidence = Evidence()
            let result = read()
            previewEvidence = nil
            snapshot = nil
            guard held == SavedWorkout.hold, db === defaults, logDB === TrainingLog.defaults,
                  work.data == db.data(forKey: key), drops.data == db.data(forKey: dropsKey),
                  drops.data != nil || drops.readable == (db.object(forKey: dropsKey) == nil),
                  bytes == logDB.data(forKey: TrainingLog.logKey),
                  library === CustomExercises.defaults,
                  customs == library.data(forKey: CustomExercises.key),
                  stations == UserDefaults.standard.data(forKey: StationBook.key),
                  gym == UserDefaults.standard.integer(forKey: "gymKind"),
                  unit == Units.current else { continue }
            return result
        }
        return []
    }

    private static func name(_ s: String) -> String { s.lowercased() }

    /// Every set in saved order, and the same grouped by lowercased lift
    /// name. Decoded once per change. Saved bytes that don't read are kept
    /// aside by the store and read as no history; they're never written over.
    private static var current: Cached {
        if let snapshot { return snapshot.work }
        guard !Motion.uiTesting else { return Cached(data: nil, list: [], byLift: [:]) }
        let data = defaults.data(forKey: key)
        if let c = cached, c.data == data { return c }
        let list = store.load(snapshot: data)
        let c = Cached(data: data, list: list, byLift: Dictionary(grouping: list, by: { name($0.lift) }))
        cached = c
        return c
    }

    static func hasStoredRows(at date: Date) -> Bool {
        current.list.contains { $0.date == date } || currentDrops.list.contains { $0.date == date }
    }

    private static func allowed(_ rows: [LoggedSet]) -> [LoggedSet] {
        let blocked = SavedWorkout.hold.dates
        return blocked.isEmpty ? rows : rows.filter { !blocked.contains($0.date) }
    }

    static var all: [LoggedSet] { allowed(current.list) }

    static func sets(for lift: String) -> [LoggedSet] { allowed(current.byLift[name(lift)] ?? []) }

    private static var cachedDrops: Cached?

    /// The drop sets, decoded once per change, like the working sets.
    private static var currentDrops: Cached {
        if let snapshot { return snapshot.drops }
        guard !Motion.uiTesting else { return Cached(data: nil, list: [], byLift: [:]) }
        let data = defaults.data(forKey: dropsKey)
        // A missing key and a value of the wrong type both return nil
        // from data(forKey:). Never cache those two states as equivalent.
        if let data, let c = cachedDrops, c.data == data { return c }
        let list: [LoggedSet]
        let readable: Bool
        if let data {
            let decoded = dropStore.decode(data)
            if decoded == nil { dropStore.preserve(data) }
            list = decoded ?? []
            readable = decoded != nil
        } else {
            list = []
            readable = defaults.object(forKey: dropsKey) == nil
        }
        let c = Cached(data: data, list: list, byLift: Dictionary(grouping: list, by: { name($0.lift) }),
                       readable: readable)
        cachedDrops = c
        return c
    }

    /// Nil means a drop could be hiding a duplicate working ID.
    private static var checkedDrops: [LoggedSet]? {
        let saved = currentDrops
        return saved.readable ? saved.list : nil
    }

    /// Every drop set kept, in saved order.
    static var allDrops: [LoggedSet] { allowed(currentDrops.list) }

    /// A lift's drop sets, from every workout.
    static func drops(for lift: String) -> [LoggedSet] { allowed(currentDrops.byLift[name(lift)] ?? []) }

    /// Called when a workout is finished. Working sets and drop sets
    /// (`dropOf` set) go to their own lists. A workout whose sets are
    /// already saved (the same `date`) adds nothing, so finishing twice
    /// can't double it.
    static func add(_ new: [LoggedSet]) {
        guard !Motion.uiTesting, !new.isEmpty else { return }
        let working = new.filter { $0.dropOf == nil }
        let dropped = new.filter { $0.dropOf != nil }
        if !working.isEmpty { append(working, to: store, existing: current.list) }
        if !dropped.isEmpty { append(dropped, to: dropStore, existing: currentDrops.list) }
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
    static func rename(_ old: String, to new: String, exerciseID: String? = nil) {
        guard !Motion.uiTesting, old != new else { return }
        let key = name(old)
        let blocked = SavedWorkout.hold.dates
        func belongs(_ set: LoggedSet) -> Bool {
            !blocked.contains(set.date) && name(set.lift) == key && (exerciseID == nil || set.exerciseID == nil || set.exerciseID == exerciseID)
        }
        for target in [store, dropStore] {
            let bytes = target.defaults.data(forKey: target.key)
            var list = target.load(snapshot: bytes)
            guard list.contains(where: belongs) else { continue }
            for i in list.indices where belongs(list[i]) { list[i].lift = new }
            target.save(list, replacing: bytes)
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
        latestNote(in: sets(for: lift))
    }

    static func lastNote(for lift: Lift) -> (date: Date, text: String)? {
        latestNote(in: compatibleSets(for: lift))
    }

    private static func latestNote(in rows: [LoggedSet]) -> (date: Date, text: String)? {
        let noted = rows.filter { ($0.note ?? "").isEmpty == false }
        guard let newest = noted.max(by: { a, b in a.date != b.date ? a.date < b.date : a.position < b.position }),
              let text = newest.note else { return nil }
        return (newest.date, text)
    }

    /// Valid working rows for history totals. Keep the original station on
    /// each row. Comparisons must also filter to the selected station.
    static func committedSets(now: Date = .now) -> [LoggedSet] {
        withSnapshot {
            guard let evidence = previewEvidence else { return [] }
            return all.filter { row in
                row.dropOf == nil && evidence.accepts(row, now: now) &&
                    validLabel(row.lift, id: row.exerciseID, kit: row.equipment, occurrence: row.occurrence)
            }
        }
    }

    /// Unknown stack identity cannot authorize a comparison. The original
    /// rows remain available in the complete log and export.
    static func compatibleSets(for lift: Lift) -> [LoggedSet] {
        compatible(sets(for: lift.name), with: lift)
    }

    /// A record needs a real completed row. It needn't be a progression
    /// success. Keep raw rows and immutable receipts available separately.
    @MainActor private struct Evidence {
        private var invalidDates: Set<Date> = []
        private var visits: [Date: (finished: Date?, attempts: [LiftAttempt]?)] = [:]
        private var conflicts: Set<UUID> = []
        private var dropsReadable = true

        init() {
            var sessions: [UUID: Date] = [:]
            var claimed: Set<UUID> = []
            let excluded = SavedWorkout.excludedSessions
            for log in TrainingLog.logs {
                if let id = log.sessionID, excluded?.contains(id) != false { invalidDates.insert(log.date) }
                if visits[log.date] != nil { invalidDates.insert(log.date) }
                visits[log.date] = (log.finished, log.attempts)
                if let id = log.sessionID, let other = sessions.updateValue(log.date, forKey: id) {
                    invalidDates.insert(other)
                    invalidDates.insert(log.date)
                }
                for attempt in log.attempts ?? [] {
                    var ids = Set(attempt.request.targets.map(\.id))
                    ids.formUnion(attempt.extra)
                    ids.formUnion(attempt.removed)
                    ids.formUnion(attempt.edited)
                    ids.formUnion(attempt.done)
                    for id in ids where !claimed.insert(id).inserted { conflicts.insert(id) }
                }
            }
            guard let drops = LiftHistory.checkedDrops else { dropsReadable = false; return }
            var seen: Set<UUID> = []
            for rows in [LiftHistory.all, drops] {
                for index in rows.indices {
                    if let id = rows[index].rowID, !seen.insert(id).inserted { conflicts.insert(id) }
                }
            }
        }

        func accepts(_ row: LoggedSet, now: Date) -> Bool {
            guard row.date <= now, !invalidDates.contains(row.date) else { return false }
            let marker = visits[row.date]
            if let end = marker?.finished, !(row.date...now).contains(end) { return false }
            let scoped = StationBook.requires(row.equipment ?? "")
            // Older bare rows predate row IDs and may predate the log.
            guard let id = row.rowID else {
                return !scoped && row.occurrence == nil && row.prescription == nil && row.stationID == nil
            }
            guard dropsReadable, let marker, !conflicts.contains(id), let slot = row.occurrence else { return false }
            let matches = marker.attempts?.filter { $0.request.occurrence == slot } ?? []
            // An older draft can be finished without a frozen request.
            guard matches.count == 1, let attempt = matches.first else {
                return matches.isEmpty && !scoped && row.prescription == nil && row.qualified == nil
                    && row.targetPosition == nil && row.stationID == nil
            }
            let request = attempt.request
            guard request.exerciseID == row.exerciseID, request.equipment == row.equipment,
                  request.hands == row.hands, request.unilateral == row.unilateral,
                  request.gymKind == row.gymKind, request.stationID == row.stationID,
                  !scoped || row.stationID != nil, row.prescription == nil || row.prescription == request,
                  LiftHistory.matchesName(attempt.name, current: row.lift, id: row.exerciseID) else { return false }
            return row.dropOf != nil || attempt.done.filter { $0 == id }.count == 1
        }
    }

    private static var previewEvidence: Evidence?

    /// A renamed custom exercise retains its ID on both the row and the
    /// original receipt. Name reuse alone never joins two custom lifts.
    private static func matchesName(_ original: String, current: String, id: String?) -> Bool {
        if original.lowercased() == current.lowercased() { return true }
        return id?.hasPrefix("custom-") == true && ExerciseLibrary.builtIn(original) == nil &&
            ExerciseLibrary.named(current)?.id == id
    }

    private static func validLabel(_ name: String, id: String?, kit: String?, occurrence: String?) -> Bool {
        guard let id else { return true }
        let volume = occurrence?.hasSuffix("-volume") == true && name.hasSuffix(", volume")
        let label = volume ? String(name.dropLast(", volume".count)) : name
        guard let exercise = ExerciseLibrary.named(label) else { return id.hasPrefix("custom-") }
        return exercise.id == id && (kit == nil || exercise.equipment.rawValue == kit)
    }

    static func compatible(_ rows: [LoggedSet], with lift: Lift, now: Date = .now) -> [LoggedSet] {
        guard !rows.isEmpty, validLabel(lift.name, id: lift.exerciseID, kit: lift.kit, occurrence: lift.id) else { return [] }
        let selected = StationBook.currentID(kit: lift.kit, exerciseID: lift.exerciseID)
        guard !StationBook.requires(lift.kit) || selected != nil else { return [] }
        let evidence = previewEvidence ?? Evidence()
        return rows.filter { row in
            guard row.lift.lowercased() == lift.name.lowercased(),
                  lift.exerciseID?.hasPrefix("custom-") != true || row.exerciseID == lift.exerciseID,
                  row.matches(id: lift.exerciseID, kit: lift.kit, implements: lift.hands,
                              oneSide: lift.unilateral, selected: selected) else { return false }
            return evidence.accepts(row, now: now)
        }
    }

    /// Compare the weaker side. Less assistance is harder. Keep exercises
    /// and machine contexts separate even on name-indexed library cards.
    static func topComparable(_ rows: [LoggedSet], for lift: Lift) -> LoggedSet? {
        let rule = rule(lift)
        let eligible = Motion.uiTesting ? rows : compatible(rows, with: lift)
        return eligible.filter { $0.dropOf == nil && $0.reps > 0 && $0.weight >= 0 &&
            (!lift.unilateral || ($0.repsRight ?? 0) > 0) }.max { a, b in
            let left = RepPoint.load(a.weight, a.enteredLoad)
            let right = RepPoint.load(b.weight, b.enteredLoad)
            if rule != .reps && left != right {
                return rule == .assist ? left > right : left < right
            }
            return min(a.reps, a.repsRight ?? a.reps) < min(b.reps, b.repsRight ?? b.reps)
        }
    }

    /// The newest workout's sets for a lift, in order, or none.
    static func lastWorkout(for lift: String) -> [LoggedSet] {
        let mine = sets(for: lift)
        guard let newest = mine.map(\.date).max() else { return [] }
        return mine.filter { $0.date == newest }.sorted { $0.position < $1.position }
    }

    /// Only a matching routine occurrence can advance a routine. The raw
    /// history (including lighter workouts) remains available for display.
    static func routineBaseline(for lift: Lift) -> LoggedSet? {
        let station = StationBook.requires(lift.kit)
        let selected = StationBook.currentID(kit: lift.kit, exerciseID: lift.exerciseID)
        guard !station || selected != nil else { return nil }
        let latest = sets(for: lift.name).filter {
            guard let request = $0.prescription else { return false }
            if station {
                guard request.stationID == selected,
                      $0.matches(id: lift.exerciseID, kit: lift.kit, implements: lift.hands,
                                 oneSide: lift.unilateral, selected: selected) else { return false }
            }
            return request.occurrence == lift.id && !request.temporary && !request.program
        }.max { $0.date < $1.date }
        // Check the most recent occurrence first. An older matching scheme
        // cannot earn a new step after an intervening edit.
        guard let latest, let request = latest.prescription, request.equipment == lift.kit, request.hasCurrentStation,
              request.targets.count == lift.sets, request.routineReps == lift.reps,
              request.targets.count <= 100, request.targets.allSatisfy({
                  (0...100_000).contains($0.numbers.weight) && (1...9999).contains($0.numbers.reps) &&
                      (1...9999).contains($0.numbers.repsRight ?? 1)
              }),
              request.routineWeight == lift.today, request.repStyle?.scoring == lift.repStyle?.scoring else { return nil }
        guard request.gymKind == nil || request.gymKind == LiftPrescription.currentGym(for: lift.kit),
              request.exerciseID == nil || request.exerciseID == lift.exerciseID,
              request.hands == nil || request.hands == lift.hands,
              request.unilateral == nil || request.unilateral == lift.unilateral,
              request.role == nil || request.role == (lift.keepsRecords ? "working" : "volume") else { return nil }
        var result = latest
        if latest.qualified != true ||
            newerOrdinaryAttempt(than: latest.date, request: request) ||
            verifiedReview(request, on: latest.date, for: lift)?.qualified != true {
            result.qualified = false
        }
        return result
    }

    // A newer receipt without its rows must not expose an older success.
    private static func newerOrdinaryAttempt(than date: Date, request: LiftPrescription) -> Bool {
        TrainingLog.logs.contains { log in
            log.date > date && log.attempts?.contains { attempt in
                let next = attempt.request
                return next.occurrence == request.occurrence && !next.program &&
                    (!next.temporary || next.stopped == true || attempt.done.isEmpty) &&
                    next.gymKind == request.gymKind && next.stationID == request.stationID
            } == true
        }
    }

    /// The set list and workout receipt live under distinct keys. Require
    /// one unambiguous, consistent pair before assigning credit or inferring
    /// a repeated shortfall. Raw rows remain available in the full history.
    /// `zeroReps` (build 22): with `exactSetCount`, a ticked row with no reps
    /// still counts as a planned set done (tried, none completed).
    static func verifiedReview(_ request: LiftPrescription, on date: Date, for lift: Lift,
                               exactSetCount: Bool = false, zeroReps: Bool = false, allowProgram: Bool = false,
                               now: Date = .now) -> LiftPrescription.Review? {
        guard !request.temporary, request.stopped != true, allowProgram || !request.program, request.occurrence == lift.id,
              validLabel(lift.name, id: lift.exerciseID, kit: lift.kit, occurrence: lift.id),
              let exercise = lift.exerciseID, request.exerciseID == exercise,
              !exercise.hasPrefix("custom-") || ExerciseLibrary.named(lift.name)?.id == exercise,
              request.equipment == lift.kit, request.hands == lift.hands,
              request.unilateral == lift.unilateral, request.role == (lift.keepsRecords ? "working" : "volume"),
              request.gymKind == LiftPrescription.currentGym(for: lift.kit), request.hasCurrentStation,
              request.displayUnit.flatMap(WeightUnit.init(rawValue:)) != nil else { return nil }
        let logs = TrainingLog.logs
        let markers = logs.filter { $0.date == date }
        guard date <= now, markers.count == 1, let attempts = markers[0].attempts else { return nil }
        // Older routines may have no Finish time. When one was recorded,
        // it must fall between Start and the instant being evaluated.
        if let end = markers[0].finished, !(date...now).contains(end) { return nil }
        if let id = markers[0].sessionID,
           SavedWorkout.excludedSessions?.contains(id) != false ||
           logs.contains(where: { $0.sessionID == id && $0.date != date }) {
            return nil
        }
        let matching = attempts.filter { $0.request.occurrence == lift.id }
        guard matching.count == 1, let attempt = matching.first,
              matchesName(attempt.name, current: lift.name, id: lift.exerciseID),
              attempt.request == request,
              !attempt.skipped, attempt.replacedBy == nil else { return nil }
        let targetIDs = Set(request.targets.map(\.id))
        let logged = Set(attempt.done)
        let extras = Set(attempt.extra)
        let removed = Set(attempt.removed)
        let edited = Set(attempt.edited)
        let claims = targetIDs.union(extras)
        guard targetIDs.count == request.targets.count, logged.count == attempt.done.count,
              extras.count == attempt.extra.count, removed.count == attempt.removed.count,
              edited.count == attempt.edited.count, targetIDs.isDisjoint(with: extras),
              removed.isSubset(of: targetIDs), logged.isSubset(of: claims), edited.isSubset(of: claims),
              removed.isDisjoint(with: logged), removed.isDisjoint(with: edited),
              !exactSetCount || (extras.isEmpty && logged == targetIDs) else { return nil }
        // Most requests have only a few IDs. Compare those UUIDs directly
        // during this review. Keep hashed lookup for larger requests.
        let shortList = claims.count <= 8 ? Array(claims) : nil
        func claimed(_ id: UUID) -> Bool {
            shortList?.contains(id) ?? claims.contains(id)
        }
        // A row belongs to one occurrence, even across exercises and visits.
        // Check every competing receipt, including other lifts on this visit.
        guard !logs.contains(where: { other in
            other.attempts?.contains(where: { peer in
                if other.date == date && peer.request.occurrence == lift.id { return false }
                return peer.request.targets.contains { claimed($0.id) } ||
                    peer.done.contains(where: claimed) || peer.extra.contains(where: claimed) ||
                    peer.removed.contains(where: claimed) || peer.edited.contains(where: claimed)
            }) == true
        }) else { return nil }
        // Turning a planned set into a drop legitimately preserves its ID.
        // The same ID cannot be logged as both working and drop work.
        guard let drops = checkedDrops, !drops.contains(where: { $0.rowID.map(logged.contains) == true }) else { return nil }
        // A name index alone can hide a duplicate filed under a different lift.
        // Read only the identity fields for unrelated rows. Copying every
        // LoggedSet through a filter is expensive on long histories.
        let history = all
        var rows: [LoggedSet] = []
        for i in history.indices {
            if (history[i].date == date && history[i].occurrence == lift.id) ||
                history[i].rowID.map(claimed) == true {
                rows.append(history[i])
            }
        }
        guard rows.count == logged.count, rows.compactMap(\.prescription) == [request] else { return nil }
        var evidence: [SetEntry] = []
        for row in rows {
            guard let id = row.rowID, logged.contains(id), row.date == date, row.dropOf == nil,
                  row.lift.lowercased() == lift.name.lowercased(), row.occurrence == lift.id,
                  row.stationID == request.stationID, row.gymKind == request.gymKind,
                  row.exerciseID == exercise, row.equipment == lift.kit, row.hands == lift.hands,
                  row.unilateral == lift.unilateral else { return nil }
            let index = request.targets.firstIndex { $0.id == id }
            let matched = index.map { request.targets[$0].numbers.weight == row.weight } ?? false
            guard row.targetPosition == index, row.matchedTarget == matched,
                  row.replacementFor == nil || (index != nil && row.replacementFor == id),
                  !exactSetCount || zeroReps || (row.reps > 0 && (row.repsRight ?? 1) > 0) else { return nil }
            evidence.append(SetEntry(id: id, weight: row.weight, reps: row.reps, prevWeight: 0, prevReps: 0,
                                     done: true, repsRight: row.repsRight, enteredLoad: row.enteredLoad))
        }
        let review = request.review(evidence)
        guard Set(evidence.map(\.id)) == logged, rows.allSatisfy({ $0.qualified == review.qualified }) else { return nil }
        return review
    }

    struct RoutineFeedback {
        let detail: String
        var practiceSets: Set<Int> = []
    }

    /// Two adjacent, ordinary visits on different days. A skip, altered
    /// prescription, different station, temporary day or gap breaks the pair.
    /// Only a repeated shortfall in the same set and side can offer practice.
    static func routineFeedback(for lift: Lift, baseline: LoggedSet, now: Date) -> RoutineFeedback? {
        guard let request = baseline.prescription,
              request.displayUnit == Units.current.rawValue,
              baseline.qualified != true else { return nil }
        let visits = TrainingLog.logs.compactMap { log -> (Date, LiftPrescription)? in
            guard let attempt = log.attempts?.first(where: { $0.request.occurrence == lift.id }) else { return nil }
            return (log.date, attempt.request)
        }.sorted { $0.0 > $1.0 }
        guard let latest = visits.first, latest.0 == baseline.date, latest.1 == request,
              let review = verifiedReview(request, on: baseline.date, for: lift, now: now) else { return nil }
        if review.completed < request.targets.count {
            return RoutineFeedback(detail: "\(review.completed) of \(request.targets.count) planned sets logged. Keep the original targets.")
        }
        if review.differentLoad {
            return RoutineFeedback(detail: "The load changed last time. Check the original targets.")
        }
        guard review.complete, let first = review.shortfalls.first else { return nil }
        // Styled lifts have distinct options and no practice selector.
        // Do not repeat a practice invitation for every ordinary shortfall.
        if let style = lift.repStyle {
            guard RestPolicy.hints, !style.maintaining, style.paused != true,
                  style.scoring == request.repStyle?.scoring, !lift.unilateral,
                  !request.temporary, request.stopped != true,
                  TrainingLog.logs.first(where: { $0.date == baseline.date })?.stopped != true
            else { return RoutineFeedback(detail: "") }
            let rows = sets(for: lift.name).filter { $0.date == baseline.date && $0.occurrence == lift.id }
            let actual = request.targets.compactMap { target in rows.first { $0.rowID == target.id }?.reps }
            let targets = request.targets.map { $0.numbers.reps }
            guard actual.count == targets.count, style.accepts(targets) else { return RoutineFeedback(detail: "") }
            let gap = CoachFacts.Gap(actual, targets: targets, style: style, high: style.high)
            return RoutineFeedback(detail: "Last visit · " + gap.explanation(targets: targets))
        }
        let single = RoutineFeedback(detail: "\(first.description). Try the same target again.")
        let calendar = Calendar.current
        func recent(_ a: Date, _ b: Date) -> Bool {
            let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: a),
                                               to: calendar.startOfDay(for: b)).day ?? 0
            return (1..<TrainingLog.returnDays).contains(days)
        }
        guard visits.count > 1, recent(baseline.date, now) else { return single }
        let (date, previous) = visits[1]
        guard recent(date, baseline.date), previous.sameRoutineTargets(as: request),
              Set(previous.targets.map(\.id)).isDisjoint(with: request.targets.map(\.id)),
              verifiedReview(request, on: baseline.date, for: lift, exactSetCount: true, now: now) != nil,
              let earlier = verifiedReview(previous, on: date, for: lift, exactSetCount: true, now: now),
              earlier.complete else { return single }
        let repeated = review.shortfalls.filter { miss in
            let n = request.targets[miss.index].numbers
            return min(n.reps, n.repsRight ?? n.reps) > 1 &&
                earlier.shortfalls.contains { $0.index == miss.index && $0.side == miss.side }
        }
        guard let miss = repeated.first,
              let prior = earlier.shortfalls.first(where: { $0.index == miss.index && $0.side == miss.side }) else {
            return single
        }
        let history = prior.actual == miss.actual ? " twice" :
            miss.actual > prior.actual ? ", up from \(prior.actual)" : " after \(prior.actual)"
        return RoutineFeedback(detail: "\(miss.description)\(history). Optional practice in Targets.",
                               practiceSets: Set(repeated.map(\.index)))
    }

    static func committedForEstimate(_ row: LoggedSet, now: Date = .now) -> Bool {
        guard let id = row.rowID, let slot = row.occurrence,
              validLabel(row.lift, id: row.exerciseID, kit: row.equipment, occurrence: slot),
              (previewEvidence ?? Evidence()).accepts(row, now: now),
              all.first(where: { $0.rowID == id }) == row else { return false }
        let markers = TrainingLog.logs.filter { $0.date == row.date }
        guard markers.count == 1, let attempts = markers[0].attempts else { return false }
        if let session = markers[0].sessionID,
           TrainingLog.logs.contains(where: { $0.sessionID == session && $0.date != row.date }) { return false }
        let matching = attempts.filter { $0.request.occurrence == slot && $0.done.contains(id) }
        guard matching.count == 1, let attempt = matching.first, attempt.name == row.lift, !attempt.skipped,
              !attempt.request.temporary, attempt.request.stopped != true, attempt.replacedBy == nil else { return false }
        let request = attempt.request
        return request.exerciseID == row.exerciseID && request.equipment == row.equipment &&
            request.hands == row.hands && request.unilateral == row.unilateral &&
            request.gymKind == row.gymKind && request.stationID == row.stationID && request.hasCurrentStation &&
            request.targets.contains { $0.id == id && $0.numbers.weight == row.weight }
    }

    /// Resolve unedited kg defaults only from the original occurrence.
    /// Copies are for comparisons. The saved evidence is never rewritten.
    static func recordRows(_ rows: [LoggedSet]) -> [LoggedSet] {
        var kilograms: [Date: Set<String>] = [:]
        for row in rows where row.prescription?.displayUnit == WeightUnit.kg.rawValue {
            guard let occurrence = row.occurrence, row.prescription?.occurrence == occurrence else { continue }
            kilograms[row.date, default: []].insert(occurrence)
        }
        guard !kilograms.isEmpty else { return rows }
        return rows.map { row in
            guard let occurrence = row.occurrence, kilograms[row.date]?.contains(occurrence) == true,
                  row.enteredLoad == nil else { return row }
            var copy = row
            copy.enteredLoad = EnteredLoad(Units.number(row.weight, .kg), unit: .kg)
            return copy
        }
    }

    /// The lift with its history, best and est. max from sets logged on
    /// this phone. A lift with none comes back as it was.
    static func apply(_ lift: Lift) -> Lift {
        let mine = recordRows(compatibleSets(for: lift))
        var out = lift
        if !Motion.uiTesting || StationBook.requires(lift.kit) {
            // Don't resurrect a best cached before a deletion, invalid
            // receipt, account switch or change of station.
            out.history = []
            out.best = 0
            out.bestReps = 0
            out.bestWhen = ""
            out.e1rm = 0
        }
        guard !mine.isEmpty else { return out }
        var seen: Set<String> = []
        let byWorkout = Dictionary(grouping: mine, by: { $0.date })
        let visibleDrops = compatible(drops(for: lift.name), with: lift)
        let dropsByWorkout = Dictionary(grouping: visibleDrops, by: { $0.date })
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
                                        drops: dropLines.isEmpty ? nil : dropLines,
                                        comparisonReps: lift.unilateral ? list.map { min($0.reps, $0.repsRight ?? $0.reps) } : nil,
                                        marks: list.map(\.enteredLoad)))
        }
        out.history = sessions
        // Bests come from the working sets only: a drop set is never a record.
        guard lift.keepsRecords else { return out }
        var b = LiftBest.empty
        for s in mine.sorted(by: { $0.date < $1.date }) {
            guard lift.unilateral == (s.repsRight != nil) else { continue }
            let reps = lift.unilateral ? min(s.reps, s.repsRight ?? s.reps) : s.reps
            b = raise(b, weight: s.weight, reps: reps, rule: rule(lift), when: bestDay.string(from: s.date), mark: s.enteredLoad)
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
        let lift = StationBook.requires(lift.kit) ? apply(lift) : lift
        var b = LiftBest(weight: lift.best, reps: lift.bestReps, e1rm: lift.e1rm, when: lift.bestWhen)
        let r = rule(lift)
        guard !b.isEmpty, r != .reps else { return b }
        var points: [RepPoint] = [RepPoint(weight: b.weight, reps: b.reps)]
        var exact = LiftBest.empty
        let hasMarks = lift.history.contains { $0.marks != nil }
        for session in lift.history.reversed() {
            for (index, text) in session.sets.enumerated() {
                let parts = text.split(separator: "×")
                guard parts.count == 2, let w = Int(parts[0]), let n = Int(parts[1]), n > 0 else { continue }
                let reps: Int
                if let counts = session.comparisonReps, counts.indices.contains(index) {
                    reps = counts[index]
                } else {
                    reps = n
                }
                if hasMarks {
                    let marks = session.marks
                    let mark = marks?.count == session.sets.count ? marks?[index] : nil
                    exact = raise(exact, weight: w, reps: reps, rule: r, when: b.when, mark: mark)
                } else {
                    points = frontier(adding: RepPoint(weight: w, reps: reps), to: points, rule: r)
                }
            }
        }
        if hasMarks {
            // A restored or edited summary can disagree with its source sets.
            // Never transfer that summary's date to a different winner.
            if b.weight != exact.weight || b.reps != exact.reps { exact.when = "" }
            return exact
        }
        b.frontier = points
        return b
    }

    /// The frontier with one more set: dropped if a set already there is at
    /// least as heavy (as little help) with at least as many reps, and
    /// anything it beats on both goes.
    static func frontier(adding p: RepPoint, to list: [RepPoint], rule: Rule) -> [RepPoint] {
        guard p.reps > 0, p.valid else { return list }
        if list.contains(where: { covers($0, p, rule: rule) }) { return list }
        let kept = list.filter { !covers(p, $0, rule: rule) } + [p]
        return kept.sorted { a, b in rule == .assist ? a.load < b.load : a.load > b.load }
    }

    /// `a` is at least as hard as `b` on weight and has at least its reps.
    private static func covers(_ a: RepPoint, _ b: RepPoint, rule: Rule) -> Bool {
        let asHard = rule == .assist ? a.load <= b.load : a.load >= b.load
        return asHard && a.reps >= b.reps
    }

    /// The most reps done before at this weight or heavier (for assisted
    /// lifts: with this much help or less). Without a frontier only the
    /// heaviest set is known: its reps at its own weight, and nothing
    /// lighter can be compared.
    static func mostReps(_ best: LiftBest, at weight: Int, rule: Rule, mark: EnteredLoad? = nil) -> Int {
        let load = RepPoint.load(weight, mark)
        let asHard: (Int64) -> Bool = { w in rule == .assist ? w <= load : w >= load }
        guard let points = best.frontier else {
            return best.load == load ? best.reps : Int.max
        }
        var most = points.filter { asHard($0.load) }.map(\.reps).max() ?? 0
        if asHard(best.load) { most = max(most, best.reps) }
        return most
    }

    /// Recover the set that supplied a rep threshold. A heavier load
    /// (or less assistance) can own the threshold at a different mark.
    static func repReference(_ best: LiftBest, at weight: Int, rule: Rule, mark: EnteredLoad? = nil) -> RepPoint? {
        let load = RepPoint.load(weight, mark)
        let reps = mostReps(best, at: weight, rule: rule, mark: mark)
        guard reps > 0, reps != Int.max else { return nil }
        let matches: (RepPoint) -> Bool = {
            $0.reps == reps && (rule == .assist ? $0.load <= load : $0.load >= load)
        }
        let top = RepPoint(weight: best.weight, reps: best.reps, mark: best.mark)
        if matches(top) { return top }
        return best.frontier?.first(where: matches)
    }

    private static func effectiveReps(_ s: SetEntry, _ lift: Lift) -> Int {
        lift.unilateral ? min(s.reps, s.repsRight ?? s.reps) : s.reps
    }

    /// A new best, against a lift that has one (a lift's first workout sets
    /// its baseline and has no records):
    /// - weighted lifts: heavier than ever; or more reps than ever at this
    ///   weight or heavier (any number of reps, so 135 × 12 after 135 × 10
    ///   counts).
    /// - assisted lifts: less help than ever, or more reps than ever with
    ///   this much help or less.
    /// - bodyweight: more reps than ever.
    /// Only all-time bests count: beating last time alone isn't a record.
    static func beats(_ s: SetEntry, lift: Lift, best: LiftBest) -> Bool {
        let reps = effectiveReps(s, lift)
        guard reps > 0, lift.unilateral == (s.repsRight != nil),
              RepPoint(weight: s.weight, reps: reps, mark: s.recordMark).valid,
              RepPoint(weight: best.weight, reps: best.reps, mark: best.mark).valid else { return false }
        let r = rule(lift)
        switch r {
        case .assist:
            // Zero assistance is an achieved load, distinct from no history.
            guard best.reps > 0, s.weight >= 0 else { return false }
            if s.recordLoad < best.load { return true }
            return reps > mostReps(best, at: s.weight, rule: r, mark: s.recordMark)
        case .reps:
            return best.reps > 0 && reps > best.reps
        case .load:
            guard best.weight > 0 else { return false }
            if s.recordLoad > best.load { return true }
            return reps > mostReps(best, at: s.weight, rule: r, mark: s.recordMark)
        }
    }

    /// The best after a set is ticked today. A lift with nothing to beat
    /// stays that way, so a new lift's first workout has no records.
    static func raised(_ best: LiftBest, by s: SetEntry, lift: Lift) -> LiftBest {
        guard !best.isEmpty, s.weight >= 0, lift.unilateral == (s.repsRight != nil) else { return best }
        return raise(best, weight: s.weight, reps: effectiveReps(s, lift), rule: rule(lift), when: "earlier today", mark: s.recordMark)
    }

    /// Folds one set into a best.
    static func raise(_ best: LiftBest, weight: Int, reps: Int, rule: Rule, when: String, mark: EnteredLoad? = nil) -> LiftBest {
        let point = RepPoint(weight: weight, reps: reps, mark: mark)
        guard reps > 0, point.valid else { return best }
        var b = best
        switch rule {
        case .assist:
            if b.isEmpty || point.load < b.load {
                b.weight = weight
                b.mark = mark
                b.reps = reps
            } else if point.load == b.load, reps > b.reps {
                b.mark = mark
                b.weight = weight
                b.reps = reps
            }
        case .reps:
            if reps > b.reps { b.reps = reps }
        case .load:
            if b.isEmpty || point.load > b.load {
                b.weight = weight
                b.mark = mark
                b.reps = reps
            } else if point.load == b.load, reps > b.reps {
                b.mark = mark
                b.weight = weight
                b.reps = reps
            }
            if let e1 = SmartSets.estimatedMax(weight: weight, reps: reps), e1 > b.e1rm { b.e1rm = e1 }
        }
        // Only the headline set owns this date. A different set can change
        // the estimate or rep frontier without superseding that set.
        if b.load != best.load || b.reps != best.reps { b.when = when }
        if rule != .reps {
            let start: [RepPoint] = best.frontier ?? (best.isEmpty ? [] : [RepPoint(weight: best.weight, reps: best.reps, mark: best.mark)])
            b.frontier = frontier(adding: point, to: start, rule: rule)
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
