import Foundation

// Build 28: a finished workout can be corrected or deleted. The edit page
// works on a draft; saving rewrites the workout's receipt, its working
// sets and its drop sets in one commit (the way Finish writes them), then
// replays the record rule (`PlateWall.flagged`) for every lift it touched
// from the edited day on, so a record that no longer holds loses its gold
// and the one before it is the record again. Everything else the app shows
// (charts, volume, weeks, streaks, Home and Train, suggestions, the share
// card) is read from these three lists, so it follows on its own.

/// One set on the edit page.
nonisolated struct EditSet: Identifiable, Hashable, Sendable {
    /// The row's ID: the saved row's, a planned target's, or a new one.
    var id: UUID
    /// Stored pounds.
    var weight: Int
    /// Reps, or the left side's for a one-side lift.
    var reps: Int
    var repsRight: Int?
    var done: Bool
    /// The weight as typed, in its unit (22.5 kg); nil for whole pounds.
    var entered: EnteredLoad?
    /// The saved row it came from. Nil for a planned set that wasn't logged
    /// and for a set added here.
    var row: LoggedSet?
}

/// One lift on the edit page, with its sets and what it was planned as.
nonisolated struct EditLift: Identifiable, Hashable, Sendable {
    /// The routine slot (`LoggedSet.occurrence`), or the name for older rows.
    let id: String
    let name: String
    let occurrence: String?
    let exerciseID: String?
    let equipment: String?
    let hands: Int?
    let unilateral: Bool
    let gymKind: Int?
    let stationID: UUID?
    /// What Start asked for, when the workout kept it.
    let request: LiftPrescription?
    /// The receipt's entry for this lift, when there is one.
    let attempt: LiftAttempt?
    var sets: [EditSet]
    /// The drop sets saved under this lift's sets. Not edited here: they
    /// follow their set, and go when it goes.
    let drops: [LoggedSet]
    /// Rows from this build carry IDs; rows saved before IDs existed don't.
    let withIDs: Bool
    /// The set IDs on the page when it opened.
    let shown: [UUID]

    var oneSide: Bool { unilateral }
}

/// The workout as the edit page holds it.
nonisolated struct WorkoutDraft: Equatable, Sendable {
    var start: Date
    /// Start to finish; nil when it wasn't saved (older logs).
    var minutes: Int?
    var note: String
    var lifts: [EditLift]

    var doneSets: Int { lifts.reduce(0) { $0 + $1.sets.filter(\.done).count } }
}

/// The three saved lists a workout lives in.
nonisolated struct HistoryLists: Equatable, Sendable {
    var logs: [WorkoutLog]
    var sets: [LoggedSet]
    var drops: [LoggedSet]
}

extension LiftAttempt {
    /// Every field, for a corrected receipt.
    init(name: String, request: LiftPrescription, skipped: Bool, replacedBy: String?,
         done: [UUID], removed: [UUID], extra: [UUID], edited: [UUID]) {
        self.name = name
        self.request = request
        self.skipped = skipped
        self.replacedBy = replacedBy
        self.done = done
        self.removed = removed
        self.extra = extra
        self.edited = edited
    }
}

@MainActor
enum WorkoutEdit {
    enum Problem: Error, Equatable {
        /// The workout is no longer in the log as it was opened.
        case missing
        /// Another workout already starts at that moment.
        case sameStart
        /// The start or the end is later than now.
        case future
        /// No set is ticked: delete the workout instead.
        case nothingDone
        /// A number out of range.
        case invalid
        /// The lists couldn't be read or written.
        case failed

        var message: String {
            switch self {
            case .missing: "This workout changed. Open it again."
            case .sameStart: "Another workout starts then."
            case .future: "That's later than now."
            case .nothingDone: "Tick a set, or delete the workout."
            case .invalid: "Check the numbers."
            case .failed: "Couldn't save. Try again."
            }
        }
    }

    // MARK: Draft

    /// The page's draft for a saved workout and its rows.
    static func draft(_ receipt: WorkoutLog, sets: [LoggedSet], drops: [LoggedSet]) -> WorkoutDraft {
        let rows = sets.filter { $0.date == receipt.date && $0.dropOf == nil }
        let extras = drops.filter { $0.date == receipt.date }
        var order: [String] = []
        var grouped: [String: [LoggedSet]] = [:]
        for row in rows {
            let key = row.occurrence ?? "name:" + row.lift.lowercased()
            if grouped[key] == nil { order.append(key) }
            grouped[key, default: []].append(row)
        }
        let attempts = (receipt.attempts ?? []).filter { $0.replacedBy == nil }
        for attempt in attempts where grouped[attempt.request.occurrence] == nil && !order.contains(attempt.request.occurrence) {
            order.append(attempt.request.occurrence)
        }
        var lifts: [EditLift] = []
        for key in order {
            let mine = (grouped[key] ?? []).sorted { $0.position < $1.position }
            let attempt = attempts.first { $0.request.occurrence == key }
            let request = attempt?.request ?? mine.compactMap(\.prescription).first
            let first = mine.first
            guard let name = first?.lift ?? attempt?.name else { continue }
            var list: [EditSet] = mine.map {
                EditSet(id: $0.rowID ?? UUID(), weight: $0.weight, reps: $0.reps, repsRight: $0.repsRight,
                        done: true, entered: $0.enteredLoad, row: $0)
            }
            if let request, let attempt {
                let logged = Set(mine.compactMap(\.rowID))
                let removed = Set(attempt.removed)
                for target in request.targets where !logged.contains(target.id) && !removed.contains(target.id) {
                    let n = target.numbers
                    list.append(EditSet(id: target.id, weight: n.weight, reps: n.reps, repsRight: n.repsRight,
                                        done: false, entered: nil, row: nil))
                }
            }
            let owned = extras.filter { drop in
                guard (drop.occurrence ?? "name:" + drop.lift.lowercased()) == key ||
                        (drop.occurrence == nil && drop.lift.lowercased() == name.lowercased()) else { return false }
                return true
            }
            lifts.append(EditLift(id: key, name: name, occurrence: first?.occurrence ?? request?.occurrence,
                                  exerciseID: first?.exerciseID ?? request?.exerciseID,
                                  equipment: first?.equipment ?? request?.equipment,
                                  hands: first?.hands ?? request?.hands,
                                  unilateral: first?.unilateral ?? request?.unilateral ?? (first?.repsRight != nil),
                                  gymKind: first?.gymKind ?? request?.gymKind,
                                  stationID: first?.stationID,
                                  request: request, attempt: attempt, sets: list, drops: owned,
                                  withIDs: first.map { $0.rowID != nil } ?? true, shown: list.map(\.id)))
        }
        let minutes = receipt.finished.map { Int(($0.timeIntervalSince(receipt.date) / 60).rounded()) }
            .flatMap { (0...360).contains($0) ? $0 : nil }
        return WorkoutDraft(start: receipt.date, minutes: minutes, note: receipt.note ?? "", lifts: lifts)
    }

    /// A lift picked from the library, as a new lift on the page.
    static func newLift(_ e: Exercise) -> EditLift {
        let lift = Lift.fresh(e)
        let request = LiftPrescription(lift: lift, rows: [], temporary: true)
        let first = EditSet(id: UUID(), weight: lift.today, reps: lift.reps, repsRight: lift.unilateral ? lift.reps : nil,
                            done: true, entered: nil, row: nil)
        return EditLift(id: lift.id, name: lift.name, occurrence: lift.id, exerciseID: lift.exerciseID,
                        equipment: lift.kit, hands: lift.hands, unilateral: lift.unilateral,
                        gymKind: request.gymKind,
                        stationID: request.stationID, request: request, attempt: nil, sets: [first], drops: [],
                        withIDs: true, shown: [])
    }

    /// A new set under the lift's last one, as done.
    static func addSet(to lift: inout EditLift) {
        let last = lift.sets.last
        lift.sets.append(EditSet(id: UUID(), weight: last?.weight ?? 0, reps: last?.reps ?? 0,
                                 repsRight: lift.unilateral ? (last?.repsRight ?? last?.reps ?? 0) : nil,
                                 done: true, entered: last?.entered, row: nil))
    }

    // MARK: Building

    /// The library lift for a saved row, held the way the row was.
    static func lift(for row: LoggedSet) -> Lift {
        lift(name: row.lift, kit: row.equipment, hands: row.hands, unilateral: row.unilateral ?? (row.repsRight != nil))
    }

    static func lift(name: String, kit: String?, hands: Int?, unilateral: Bool) -> Lift {
        var lift = PlateWall.resolve(name) ?? Lift(
            id: name, name: name, kit: kit ?? "Barbell", sets: 0, reps: 0, today: 0, best: 0, bestReps: 0, bestWhen: "",
            e1rm: 0, gain: 0, trend: [], history: [], repBests: [], volume: "0", primary: "", secondary: "",
            steps: [], cue: "", mistake: "", keepsRecords: !name.hasSuffix(", volume"))
        if let hands { lift.hands = hands }
        lift.unilateral = unilateral
        return lift
    }

    /// A row's volume, counted the way the workout's was at Finish.
    static func volume(_ rows: [LoggedSet]) -> Int {
        rows.reduce(0) { $0 + lift(for: $1).volume(of: LiftSeries.entry($1)) }
    }

    /// The draft as the receipt and rows it saves, before records are
    /// replayed. Nil, with the reason, when it can't be saved.
    static func build(_ draft: WorkoutDraft, from receipt: WorkoutLog, now: Date) -> Result<(WorkoutLog, [LoggedSet], [LoggedSet]), Problem> {
        guard draft.doneSets > 0 else { return .failure(.nothingDone) }
        let end = draft.minutes.map { draft.start.addingTimeInterval(Double($0) * 60) }
        guard draft.start <= now, (end ?? draft.start) <= now else { return .failure(.future) }
        if let minutes = draft.minutes, !(0...360).contains(minutes) { return .failure(.invalid) }
        var rows: [LoggedSet] = []
        var drops: [LoggedSet] = []
        var attempts: [String: LiftAttempt] = [:]
        for lift in draft.lifts {
            for s in lift.sets where s.done {
                guard (0...100_000).contains(s.weight), (0...9999).contains(s.reps),
                      (0...9999).contains(s.repsRight ?? 0) else { return .failure(.invalid) }
            }
            // Only a lift the receipt planned (or one added here) has its
            // plan rewritten; older rows keep what they were saved with.
            let request = lift.attempt != nil || lift.shown.isEmpty ? lift.request : nil
            let entries = lift.sets.map {
                SetEntry(id: $0.id, weight: $0.weight, reps: $0.reps, prevWeight: 0, prevReps: 0, done: $0.done,
                         repsRight: $0.repsRight, enteredLoad: $0.entered)
            }
            let qualified = request.map { $0.qualifies(entries) }
            var first = true
            for (i, s) in lift.sets.enumerated() where s.done {
                var row = s.row ?? LoggedSet(lift: lift.name, date: draft.start, position: i, weight: s.weight,
                                             reps: s.reps, repsRight: s.repsRight, rpe: nil, record: false)
                if s.row == nil {
                    row.rowID = lift.withIDs ? s.id : nil
                    row.occurrence = lift.withIDs ? lift.occurrence : nil
                    row.exerciseID = lift.exerciseID
                    row.equipment = lift.equipment
                    row.hands = lift.hands
                    row.unilateral = lift.withIDs ? lift.unilateral : nil
                    row.gymKind = lift.gymKind
                    row.stationID = lift.stationID
                }
                row.lift = lift.name
                row.date = draft.start
                row.position = i
                row.weight = s.weight
                row.reps = s.reps
                row.repsRight = s.repsRight
                row.enteredLoad = s.entered
                row.record = false
                if let request {
                    let index = request.targets.firstIndex { $0.id == s.id }
                    let matched = index.map { request.targets[$0].numbers.weight == s.weight } ?? false
                    row.prescription = first ? request : nil
                    row.targetPosition = index
                    row.matchedTarget = matched && !request.temporary
                    row.qualified = qualified
                }
                first = false
                rows.append(row)
                // Its drop sets follow it, under its new place.
                if let old = s.row {
                    for var drop in lift.drops where drop.parentRowID.map({ $0 == old.rowID }) ?? (drop.dropOf == old.position) {
                        drop.date = draft.start
                        drop.dropOf = i
                        drops.append(drop)
                    }
                }
            }
            guard let request else { continue }
            let doneIDs = lift.sets.filter(\.done).map(\.id)
            let present = Set(lift.sets.map(\.id))
            let targets = request.targets.map(\.id)
            let deleted = Set(lift.shown).subtracting(present)
            let original = lift.attempt
            var extra = (original?.extra ?? []).filter { !deleted.contains($0) }
            for id in doneIDs where !targets.contains(id) && !extra.contains(id) { extra.append(id) }
            let removed = targets.filter { !present.contains($0) || ((original?.removed ?? []).contains($0) && !doneIDs.contains($0)) }
            let claims = Set(targets).union(extra)
            var edited = (original?.edited ?? []).filter { claims.contains($0) && !removed.contains($0) }
            for s in lift.sets where s.done && claims.contains(s.id) && !edited.contains(s.id) {
                let before = s.row
                if before == nil || before?.weight != s.weight || before?.reps != s.reps ||
                    before?.repsRight != s.repsRight || before?.enteredLoad != s.entered {
                    edited.append(s.id)
                }
            }
            attempts[request.occurrence] = LiftAttempt(
                name: original?.name ?? lift.name, request: request,
                skipped: (original?.skipped ?? false) && doneIDs.isEmpty, replacedBy: nil,
                done: doneIDs, removed: removed, extra: extra, edited: edited)
        }
        var out = receipt
        let kept = Set(draft.lifts.compactMap { $0.request?.occurrence })
        var list: [LiftAttempt] = []
        for attempt in receipt.attempts ?? [] {
            if attempt.replacedBy != nil { list.append(attempt); continue }
            let key = attempt.request.occurrence
            guard kept.contains(key), let fresh = attempts.removeValue(forKey: key) else { continue }
            list.append(fresh)
        }
        for lift in draft.lifts {
            if let key = lift.request?.occurrence, let fresh = attempts.removeValue(forKey: key) { list.append(fresh) }
        }
        if receipt.attempts != nil || !list.isEmpty { out.attempts = list }
        out.date = draft.start
        out.finished = end ?? (receipt.finished.map { draft.start.addingTimeInterval($0.timeIntervalSince(receipt.date)) })
        out.note = Notes.clean(draft.note)
        let survivors = Set(rows.compactMap(\.rowID))
        out.stepLegRows = receipt.stepLegRows.map { $0.filter(survivors.contains) }
        return .success((out, rows, drops))
    }

    // MARK: Records

    /// The rows with `record` worked out again for the lifts named, on and
    /// after `cutoff`: each against the best of every earlier workout of the
    /// same lift on the same setup. Rows before it, and other lifts, keep
    /// their flags.
    static func reflag(_ rows: [LoggedSet], lifts names: Set<String>, from cutoff: Date) -> [LoggedSet] {
        let wanted = Set(names.map { $0.lowercased() })
        guard !wanted.isEmpty else { return rows }
        struct Key: Hashable { let name: String; let station: UUID?; let oneSide: Bool }
        var groups: [Key: [LoggedSet]] = [:]
        for row in rows where wanted.contains(row.lift.lowercased()) {
            let scoped = StationBook.requires(row.equipment ?? "")
            let key = Key(name: row.lift.lowercased(), station: scoped ? row.stationID : nil,
                          oneSide: row.unilateral ?? (row.repsRight != nil))
            groups[key, default: []].append(row)
        }
        struct Slot: Hashable { let date: Date; let position: Int; let name: String; let id: UUID? }
        var flags: [Slot: Bool] = [:]
        for (_, group) in groups {
            guard let sample = group.first else { continue }
            let model = lift(for: sample)
            for row in PlateWall.flagged(group, lift: { _ in model }) {
                flags[Slot(date: row.date, position: row.position, name: row.lift.lowercased(), id: row.rowID)] = row.record
            }
        }
        return rows.map { row in
            guard row.date >= cutoff, wanted.contains(row.lift.lowercased()),
                  let flag = flags[Slot(date: row.date, position: row.position, name: row.lift.lowercased(), id: row.rowID)]
            else { return row }
            var copy = row
            copy.record = flag
            return copy
        }
    }

    /// A receipt's record lifts and record line from its rows, the way
    /// Finish writes them: lifts in workout order, the first one's top
    /// record set. Lifts it doesn't have rows for keep what was saved.
    static func summarize(_ receipt: WorkoutLog, rows: [LoggedSet], force: Bool = false) -> WorkoutLog {
        let mine = rows.filter { $0.date == receipt.date }
        guard !mine.isEmpty else { return receipt }
        let named = Set(mine.map { $0.lift.lowercased() })
        var records: [String] = []
        for row in mine where row.record && !records.contains(where: { $0.lowercased() == row.lift.lowercased() }) {
            records.append(row.lift)
        }
        let others = receipt.records.filter { !named.contains($0.lowercased()) }
        var out = receipt
        out.records = records + others
        guard force || out.records != receipt.records else { return out }
        if let first = records.first {
            let flagged = mine.filter { $0.record && $0.lift == first }
            let model = lift(for: flagged[0])
            let entries = flagged.map {
                SetEntry(weight: $0.weight, reps: $0.reps, prevWeight: 0, prevReps: 0, done: true, isRecord: true,
                         repsRight: $0.repsRight, enteredLoad: $0.enteredLoad)
            }
            if let top = CompletionReport.topSet(entries, lift: model) {
                out.topSet = "\(first) \(WorkoutSession.setLine(top, lift: model))"
            }
        } else if others.isEmpty {
            out.topSet = nil
        }
        return out
    }

    // MARK: Applying to the lists

    /// The lists with one workout replaced by the draft's.
    static func applying(_ draft: WorkoutDraft, to lists: HistoryLists, receipt original: WorkoutLog,
                         now: Date) -> Result<HistoryLists, Problem> {
        let matching = lists.logs.indices.filter { lists.logs[$0].date == original.date }
        guard matching.count == 1, let index = matching.first, lists.logs[index] == original else { return .failure(.missing) }
        if draft.start != original.date, lists.logs.contains(where: { $0.date == draft.start }) { return .failure(.sameStart) }
        let built: (WorkoutLog, [LoggedSet], [LoggedSet])
        switch build(draft, from: original, now: now) {
        case .failure(let problem): return .failure(problem)
        case .success(let value): built = value
        }
        var (receipt, rows, drops) = built
        let oldRows = lists.sets.filter { $0.date == original.date }
        let oldDrops = lists.drops.filter { $0.date == original.date }
        // The rest of the workout's volume stays as Finish counted it.
        receipt.volume = max(0, original.volume - volume(oldRows + oldDrops) + volume(rows + drops))
        let ids = Set((rows + drops).compactMap(\.rowID))
        let others = (lists.sets + lists.drops).filter { $0.date != original.date }
        guard ids.count == (rows + drops).compactMap(\.rowID).count,
              !others.contains(where: { $0.rowID.map(ids.contains) == true }) else { return .failure(.invalid) }
        var out = lists
        out.sets = splice(lists.sets, removing: original.date, inserting: rows)
        out.drops = splice(lists.drops, removing: original.date, inserting: drops)
        out.logs[index] = receipt
        let touched = Set((oldRows + rows).map { $0.lift.lowercased() })
        return .success(settle(out, lifts: touched, from: min(original.date, draft.start), edited: draft.start))
    }

    /// The lists without one workout.
    static func removing(_ original: WorkoutLog, from lists: HistoryLists) -> Result<HistoryLists, Problem> {
        let matching = lists.logs.indices.filter { lists.logs[$0].date == original.date }
        guard matching.count == 1, let index = matching.first, lists.logs[index] == original else { return .failure(.missing) }
        let oldRows = lists.sets.filter { $0.date == original.date }
        var out = lists
        out.logs.remove(at: index)
        out.sets.removeAll { $0.date == original.date }
        out.drops.removeAll { $0.date == original.date }
        return .success(settle(out, lifts: Set(oldRows.map { $0.lift.lowercased() }), from: original.date))
    }

    /// Records replayed and receipts' record lines rewritten after a change.
    static func settle(_ lists: HistoryLists, lifts: Set<String>, from cutoff: Date, edited: Date? = nil) -> HistoryLists {
        var out = lists
        out.sets = reflag(lists.sets, lifts: lifts, from: cutoff)
        let changed = Set(zip(lists.sets, out.sets).filter { $0.0.record != $0.1.record }.map(\.1.date))
        let byDate = Dictionary(grouping: out.sets, by: \.date)
        out.logs = out.logs.map { log in
            guard log.date >= cutoff, changed.contains(log.date) || log.records.contains(where: { lifts.contains($0.lowercased()) })
                    || (byDate[log.date] ?? []).contains(where: { lifts.contains($0.lift.lowercased()) }) else { return log }
            return summarize(log, rows: byDate[log.date] ?? [], force: log.date == edited || changed.contains(log.date))
        }
        return out
    }

    /// The rows of one workout swapped for new ones, where the old ones were.
    private static func splice(_ list: [LoggedSet], removing date: Date, inserting rows: [LoggedSet]) -> [LoggedSet] {
        let at = list.firstIndex { $0.date == date } ?? list.count
        var out = list
        out.removeAll { $0.date == date }
        out.insert(contentsOf: rows, at: min(at, out.count))
        return out
    }

    // MARK: Saving

    /// UI tests (-uiTesting) edit the demo lifter in memory, never on disk.
    static var demoLists: HistoryLists?
    /// The demo's workouts that existed when it was first edited: anything
    /// finished in the test after that is added on top.
    static var demoSeen: Set<Date> = []

    /// What a saved change can be taken back to.
    struct Undo {
        fileprivate let changes: [HistoryCommit.Change]
        fileprivate let demo: HistoryLists?
        let removed: WorkoutLog
    }

    /// What Apple Health needs to follow a change.
    struct Change {
        let before: WorkoutLog
        /// Nil when the workout was deleted.
        let after: WorkoutLog?
        let export: WorkoutHealthExport?
    }

    /// The saved lists now. In UI tests, the demo's (or its edited copy).
    static func current() -> HistoryLists? {
        if Motion.uiTesting {
            // The demo as the test has it: edited, with anything finished since.
            return HistoryLists(logs: TrainingLog.logs, sets: PlateWall.demoSets(now: .distantFuture),
                                drops: PlateWall.demoDrops(now: .distantFuture))
        }
        guard let receipts = HistoryCommit.Checked(TrainingLog.store), let work = HistoryCommit.Checked(LiftHistory.store),
              let drops = HistoryCommit.Checked(LiftHistory.dropStore) else { return nil }
        return HistoryLists(logs: receipts.items, sets: work.items, drops: drops.items)
    }

    /// The saved receipt for a workout the history shows, read fresh.
    static func receipt(at date: Date) -> WorkoutLog? {
        guard let lists = current() else { return nil }
        let matching = lists.logs.filter { $0.date == date }
        guard matching.count == 1, let receipt = matching.first else { return nil }
        if !Motion.uiTesting, SavedWorkout.resolvedHold(receipts: lists.logs).contains(receipt) { return nil }
        return receipt
    }

    /// Saves the draft over the workout. Returns what Health needs.
    static func save(_ draft: WorkoutDraft, over original: WorkoutLog, now: Date = .now) -> Result<Change, Problem> {
        guard let lists = current() else { return .failure(.failed) }
        let next: HistoryLists
        switch applying(draft, to: lists, receipt: original, now: now) {
        case .failure(let problem): return .failure(problem)
        case .success(let value): next = value
        }
        guard commit(next, over: lists) != nil else { return .failure(.failed) }
        let after = next.logs.first { $0.date == draft.start }
        return .success(Change(before: original, after: after, export: export(at: draft.start)))
    }

    /// What Health is told about the saved workout at `date`.
    static func export(at date: Date) -> WorkoutHealthExport? {
        guard let lists = current(), let log = lists.logs.first(where: { $0.date == date }) else { return nil }
        let rows = lists.sets.filter { $0.date == date }
        let drops = lists.drops.filter { $0.date == date }
        return WorkoutHealthExport(workingSets: rows.count, dropSets: drops.count, volume: log.volume,
                                   records: rows.filter(\.record).count)
    }

    /// Deletes the workout. The undo puts every list back as it was, as
    /// long as nothing else has written since.
    static func delete(_ original: WorkoutLog) -> Result<Undo, Problem> {
        guard let lists = current() else { return .failure(.failed) }
        let next: HistoryLists
        switch removing(original, from: lists) {
        case .failure(let problem): return .failure(problem)
        case .success(let value): next = value
        }
        guard let changes = commit(next, over: lists) else { return .failure(.failed) }
        return .success(Undo(changes: changes, demo: Motion.uiTesting ? lists : nil, removed: original))
    }

    /// Puts a deleted workout back. False when the lists moved on.
    static func undo(_ undo: Undo) -> Bool {
        if Motion.uiTesting {
            guard let demo = undo.demo else { return false }
            demoLists = demo
            return true
        }
        // Only when every list still holds exactly what the delete wrote.
        for change in undo.changes {
            guard change.defaults.data(forKey: change.key) == change.replacement else { return false }
        }
        undo.changes.reversed().forEach { $0.rollback() }
        return undo.changes.allSatisfy { $0.defaults.data(forKey: $0.key) == $0.prior }
    }

    /// Writes the three lists together; a list that didn't change isn't
    /// written. Nil when another writer got there first or a write failed.
    private static func commit(_ next: HistoryLists, over lists: HistoryLists) -> [HistoryCommit.Change]? {
        if Motion.uiTesting {
            // `next` holds every demo workout there is now.
            demoSeen = Set(TrainingLog.demoBaseLogs.map(\.date))
            demoLists = next
            return []
        }
        guard let receipts = HistoryCommit.Checked(TrainingLog.store), let work = HistoryCommit.Checked(LiftHistory.store),
              let drops = HistoryCommit.Checked(LiftHistory.dropStore),
              receipts.items == lists.logs, work.items == lists.sets, drops.items == lists.drops else { return nil }
        var changes: [HistoryCommit.Change] = []
        if next.sets != lists.sets {
            guard let change = work.replacing(next.sets) else { return nil }
            changes.append(change)
        }
        if next.drops != lists.drops {
            guard let change = drops.replacing(next.drops) else { return nil }
            changes.append(change)
        }
        // The log last: it's the marker, as at Finish.
        if next.logs != lists.logs {
            guard let change = receipts.replacing(next.logs) else { return nil }
            changes.append(change)
        }
        guard HistoryCommit.commit(changes) else { return nil }
        guard receipts.matches(after: changes), work.matches(after: changes), drops.matches(after: changes) else {
            changes.reversed().forEach { $0.rollback() }
            return nil
        }
        return changes
    }
}
