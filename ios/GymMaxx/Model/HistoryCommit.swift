import Foundation
import os

/// A Finish is serialized on MainActor. Prepare every changed list before
/// replacing any of them. The workout log is the final commit marker.
/// This covers synchronous failures. UserDefaults is not an atomic database.
@MainActor
enum HistoryCommit {
    enum Result { case saved, duplicate, failed }

    struct Change {
        let defaults: UserDefaults
        let key: String
        let prior: Data?
        let replacement: Data

        func apply() -> Bool {
            guard defaults.data(forKey: key) == prior,
                  prior != nil || defaults.object(forKey: key) == nil else { return false }
            if let prior {
                defaults.set(prior, forKey: key + "-backup")
                guard defaults.data(forKey: key + "-backup") == prior,
                      defaults.data(forKey: key) == prior else { return false }
            }
            defaults.set(replacement, forKey: key)
            return defaults.data(forKey: key) == replacement
        }

        func rollback() {
            guard defaults.data(forKey: key) == replacement else { return }
            if let prior { defaults.set(prior, forKey: key) }
            else { defaults.removeObject(forKey: key) }
        }
    }

    /// Decode the observed bytes exactly once. A read-modify-write must
    /// compare against those same bytes, even if another writer arrives
    /// between reading the list and staging its replacement.
    struct Checked<Item: Codable & Equatable> {
        let store: HistoryStore<Item>
        let prior: Data?
        let items: [Item]

        init?(_ store: HistoryStore<Item>) {
            self.store = store
            prior = store.defaults.data(forKey: store.key)
            if let prior {
                guard let list = store.decode(prior) else { return nil }
                items = list
            } else {
                guard store.defaults.object(forKey: store.key) == nil else { return nil }
                items = []
            }
        }

        func matches(after changes: [Change] = []) -> Bool {
            let expected = changes.first { $0.key == store.key && $0.defaults === store.defaults }?.replacement ?? prior
            guard let expected else { return store.defaults.object(forKey: store.key) == nil }
            return store.defaults.data(forKey: store.key) == expected
        }

        func replacing(_ list: [Item]) -> Change? {
            guard let bytes = try? JSONEncoder().encode(StoredList(version: store.version, items: list)),
                  store.decode(bytes) == list else { return nil }
            return Change(defaults: store.defaults, key: store.key, prior: prior, replacement: bytes)
        }
    }

    static func stage<Item: Codable & Equatable>(_ store: HistoryStore<Item>, _ items: [Item]) -> Change? {
        Checked(store)?.replacing(items)
    }

    static func commit(_ changes: [Change]) -> Bool {
        var written: [Change] = []
        for change in changes {
            guard change.apply() else {
                written.reversed().forEach { $0.rollback() }
                return false
            }
            written.append(change)
        }
        return true
    }

    static func readable<Item>(_ store: HistoryStore<Item>) -> Bool {
        if store.defaults.object(forKey: store.key) == nil { return true }
        if case .items = store.read() { return true }
        return false
    }

    /// A retry may follow edits after one list reached disk. Only withdraw
    /// exact rows pinned before that write, never a receipt or another revision.
    /// If interrupted here, each list is either absent or still matches the pin.
    static func withdrawPartial(_ pending: PendingHistory, session: UUID, start: Date) -> Bool {
        let ids = Set(pending.rows.compactMap(\.rowID))
        guard pending.receipt.sessionID == session, pending.receipt.date == start,
              !ids.isEmpty, ids.count == pending.rows.count,
              pending.rows.allSatisfy({ $0.date == start }),
              let receipts = Checked(TrainingLog.store),
              !receipts.items.contains(where: { $0.date == start || $0.sessionID == session }),
              let work = Checked(LiftHistory.store), let drops = Checked(LiftHistory.dropStore)
        else { return false }
        var changes: [Change] = []
        for isDrop in [false, true] {
            let source = isDrop ? drops : work
            let here = source.items.filter { $0.date == start }
            guard !source.items.contains(where: { $0.date != start && $0.rowID.map(ids.contains) == true }) else { return false }
            if here.isEmpty { continue }
            guard here == pending.rows.filter({ ($0.dropOf != nil) == isDrop }),
                  let update = source.replacing(source.items.filter { $0.date != start }) else { return false }
            changes.append(update)
        }
        guard receipts.matches(), work.matches(), drops.matches(), commit(changes) else { return false }
        guard receipts.matches(), work.matches(after: changes), drops.matches(after: changes) else {
            changes.reversed().forEach { $0.rollback() }
            return false
        }
        return true
    }

    static func alreadySaved(start: Date, sets: [String: [SetEntry]],
                             drops: [String: [DropEntry]], note: String?,
                             attempts: [LiftAttempt]? = nil, sessionID: UUID? = nil, pending: PendingHistory? = nil) -> Bool {
        guard let work = Checked(LiftHistory.store), let extrasStore = Checked(LiftHistory.dropStore),
              let receipts = Checked(TrainingLog.store) else { return false }
        let logs = receipts.items.filter { $0.date == start }
        guard logs.count == 1, let log = logs.first, log.note == note,
              sessionID == nil || log.sessionID == sessionID,
              attempts == nil || attempts == log.attempts else { return false }
        if let session = log.sessionID,
           receipts.items.contains(where: { $0.date != start && $0.sessionID == session }) { return false }
        let completed = sets.values.flatMap { $0.filter(\.done) }
        let written = work.items.filter { $0.date == start }
        let extras = drops.values.flatMap { $0.filter(\.done) }
        let savedDrops = extrasStore.items.filter { $0.date == start }
        if let pending {
            guard pending.receipt == log,
                  pending.rows.filter({ $0.dropOf == nil }) == written,
                  pending.rows.filter({ $0.dropOf != nil }) == savedDrops else { return false }
        }
        let ids = completed.map(\.id) + extras.map(\.id)
        let unique = Set(ids)
        guard !ids.isEmpty, unique.count == ids.count,
              completed.count == written.count, extras.count == savedDrops.count else { return false }
        for source in [work, extrasStore] where source.items.contains(where: {
            $0.date != start && $0.rowID.map(unique.contains) == true
        }) { return false }
        for (occurrence, rows) in sets {
            for (position, row) in rows.enumerated() where row.done {
                let slots = log.attempts?.filter { $0.done.contains(row.id) } ?? []
                let oldSlot = slots.count == 1 ? slots.first?.request.occurrence : nil
                guard let saved = written.first(where: { $0.rowID == row.id }),
                      saved.position == position, saved.record == row.isRecord,
                      saved.weight == row.weight, saved.reps == row.reps, saved.repsRight == row.repsRight,
                      saved.enteredLoad == row.enteredLoad, saved.rpe == row.rpe, saved.note == row.note,
                      (saved.occurrence ?? saved.prescription?.occurrence ?? oldSlot) == occurrence else { return false }
            }
        }
        for (occurrence, rows) in drops {
            var positions: [UUID: Int] = [:]
            for row in rows {
                let index = positions[row.parent, default: 0]
                positions[row.parent] = index + 1
                guard row.done else { continue }
                guard let parent = sets[occurrence]?.firstIndex(where: { $0.id == row.parent }),
                      let saved = savedDrops.first(where: { $0.rowID == row.id }),
                      saved.position == index, saved.dropOf == parent,
                      saved.occurrence == nil || saved.occurrence == occurrence,
                      saved.parentRowID == nil || saved.parentRowID == row.parent,
                      saved.weight == row.weight, saved.reps == row.reps, saved.repsRight == row.repsRight,
                      saved.note == row.note, saved.enteredLoad == row.enteredLoad else { return false }
            }
        }
        return receipts.matches() && extrasStore.matches() && work.matches()
    }

    static func finish(_ workout: WorkoutLog, rows: [LoggedSet]) -> Result {
        guard !Motion.uiTesting else { TrainingLog.add(workout); return .saved }
        // Even an unchanged list can hide a prior attempt or a reused row ID.
        guard let work = Checked(LiftHistory.store), let drops = Checked(LiftHistory.dropStore),
              let receipts = Checked(TrainingLog.store) else { return .failed }
        let logs = receipts.items
        if let id = workout.sessionID, logs.contains(where: { $0.sessionID == id && $0.date != workout.date }) {
            return .failed
        }
        let existingLogs = logs.filter { $0.date == workout.date }
        let ids = Set(rows.compactMap(\.rowID))
        guard !rows.isEmpty, rows.allSatisfy({ $0.date == workout.date }),
              ids.count == rows.count else { return .failed }
        var changes: [Change] = []
        for isDrop in [false, true] {
            let new = rows.filter { ($0.dropOf != nil) == isDrop }
            let source = isDrop ? drops : work
            let prior = source.items
            guard !prior.contains(where: { $0.date != workout.date && $0.rowID.map(ids.contains) == true })
            else { return .failed }
            let existing = prior.filter { $0.date == workout.date }
            // Retry after an interruption only for the exact same payload.
            if !existing.isEmpty || !existingLogs.isEmpty {
                guard existing == new else { return .failed }
                continue
            }
            if new.isEmpty { continue }
            guard let change = source.replacing(prior + new) else { return .failed }
            changes.append(change)
        }
        // A receipt must never retire the draft if another writer changed
        // even an unchanged list while the final marker was being written.
        func consistent() -> Bool {
            receipts.matches(after: changes) && drops.matches(after: changes) && work.matches(after: changes)
        }
        if !existingLogs.isEmpty { return existingLogs == [workout] && consistent() ? .duplicate : .failed }
        guard let log = receipts.replacing(logs + [workout]) else { return .failed }
        changes.append(log)
        guard commit(changes) else { return .failed }
        guard consistent() else {
            changes.reversed().forEach { $0.rollback() }
            return .failed
        }
        return .saved
    }
}
