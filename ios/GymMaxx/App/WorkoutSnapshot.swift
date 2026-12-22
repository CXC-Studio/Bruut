import Foundation
import os

/// A lift as the workout in progress saves it. Plain values only, so the
/// snapshot can be encoded anywhere.
nonisolated struct SavedLift: Codable, Sendable {
    nonisolated struct RepBest: Codable, Sendable {
        var reps: Int
        var weight: Int
    }

    var id: String
    var name: String
    var kit: String
    var sets: Int
    var reps: Int
    var today: Int
    var best: Int
    var bestReps: Int
    var bestWhen: String
    var e1rm: Int
    var gain: Int
    var trend: [Double]
    var history: [LiftSession]
    var repBests: [RepBest]
    var volume: String
    var primary: String
    var secondary: String
    var steps: [String]
    var cue: String
    var mistake: String
    var restSeconds: Int
    var hands: Int
    var unilateral: Bool
    var keepsRecords: Bool
    var exerciseID: String? = nil
    var repStyle: RepStyle? = nil
    var restOrigin: RestPolicy.Origin? = nil
}

extension Lift {
    var saved: SavedLift {
        SavedLift(id: id, name: name, kit: kit, sets: sets, reps: reps, today: today,
                  best: best, bestReps: bestReps, bestWhen: bestWhen, e1rm: e1rm, gain: gain,
                  trend: trend, history: history,
                  repBests: repBests.map { SavedLift.RepBest(reps: $0.reps, weight: $0.weight) },
                  volume: volume, primary: primary, secondary: secondary, steps: steps, cue: cue, mistake: mistake,
                  restSeconds: restSeconds, hands: hands, unilateral: unilateral, keepsRecords: keepsRecords, exerciseID: exerciseID, repStyle: repStyle, restOrigin: restOrigin)
    }

    init(saved s: SavedLift) {
        let bests: [(reps: Int, weight: Int)] = s.repBests.map { (reps: $0.reps, weight: $0.weight) }
        self.init(id: s.id, name: s.name, kit: s.kit, sets: s.sets, reps: s.reps, today: s.today,
                  best: s.best, bestReps: s.bestReps, bestWhen: s.bestWhen, e1rm: s.e1rm, gain: s.gain,
                  trend: s.trend, history: s.history, repBests: bests,
                  volume: s.volume, primary: s.primary, secondary: s.secondary, steps: s.steps, cue: s.cue, mistake: s.mistake,
                  restSeconds: s.restSeconds, hands: s.hands, unilateral: s.unilateral, keepsRecords: s.keepsRecords, exerciseID: s.exerciseID, repStyle: s.repStyle, restOrigin: s.restOrigin)
    }

    /// The lift as a plan only: no last time, no best, no est. max and no
    /// trend. What it had came from the demo or from history, and history
    /// is put back from this phone's sets when the lift is used.
    var withoutHistory: Lift {
        var s = saved
        s.best = 0
        s.bestReps = 0
        s.bestWhen = ""
        s.e1rm = 0
        s.gain = 0
        s.trend = []
        s.history = []
        s.repBests = []
        s.volume = "0"
        return Lift(saved: s)
    }

    /// The same lift with a different weight to start from.
    func startingAt(_ weight: Int) -> Lift {
        var s = saved
        s.today = weight
        return Lift(saved: s)
    }
}

/// Everything needed to pick a workout back up after iOS ends the app:
/// the lifts and every set, where you were, the clock, the rest running,
/// supersets, warm-ups and today's records.
nonisolated struct PendingHistory: Codable, Sendable {
    let receipt: WorkoutLog
    let rows: [LoggedSet]
}

nonisolated struct WorkoutSnapshot: Codable, Sendable {
    static let currentVersion = 1

    var version = WorkoutSnapshot.currentVersion
    var lifts: [SavedLift]
    var sets: [String: [SetEntry]]
    var liftIndex: Int
    var activeSet: Int
    var startedAt: Date?
    var liftStarts: [String: Date]
    var pausedAt: Date?
    var pausedTotal: TimeInterval
    var restEndsAt: Date?
    var restTotal: Int
    var restLabel: String
    var restPending: Bool
    var newRecords: [String]
    /// Each lift's best so far today, by lift id.
    var bests: [String: LiftBest]
    /// Where each lift's sets started (Repeat, Progress or Lighter), as
    /// their names. Older saves hold Match, Beat or Adapt, which are dropped.
    var picks: [String: String]
    var warmupsDone: [String: Set<Int>]
    var warmupsHidden: Set<String>
    var pairs: [String: String]
    var pairRest: [String: Int]
    var fromProgram: Bool
    /// The workout's name. Optional so a snapshot saved before it existed
    /// still reads.
    var title: String?
    /// The progression line under each lift. Optional, like everything
    /// added after the first version, so older saves still read.
    var targetNotes: [String: String]?
    /// Lifts a program set, and those whose sets ramp.
    var programLifts: Set<String>?
    var rampedLifts: Set<String>?
    /// Record sets logged but not yet seen (logged from the Lock Screen
    /// with the app away), by set id, so their drop still plays after iOS
    /// ends the app.
    var pendingRecords: [UUID]?
    /// Warm-ups added for this workout, by lift. Nil in older saves.
    var warmupSets: [String: [WarmupEntry]]?
    /// Started without changing today's plan (an empty workout, a routine,
    /// a recent workout). Nil in older saves: the plan is saved as before.
    var keepsPlan: Bool?
    /// Drop sets made today, by lift. Nil in older saves.
    var drops: [String: [DropEntry]]? = nil
    /// Lifts skipped for today. Nil in older saves.
    var skipped: Set<String>? = nil
    /// The note on the whole workout. Nil without one, and in older saves.
    var workoutNote: String? = nil
    var prescriptions: [String: LiftPrescription]? = nil
    var replacements: [LiftAttempt]? = nil
    var programID: String? = nil
    var programDay: OpenDay? = nil
    var wavePosition: [Int]? = nil
    var sessionID: UUID? = nil
    var liveState: LiveCoach.State? = nil
    var heldRows: [String: SetEntry]? = nil
    var restSource: UUID? = nil
    /// Absent on older drafts and when no Finish was attempted.
    var finishPending: Bool? = nil
    /// Exact unreceipted payload authorized by this session. A pending flag alone
    /// cannot establish ownership of a prior partial write.
    var pendingHistory: PendingHistory? = nil
}

/// Today's plan on disk: the lifts Start opens next time.
nonisolated struct SavedPlan: Codable, Sendable {
    static let currentVersion = 1

    // Routine slots get their own namespace even if two routines have
    // the same title or contain the same exercise more than once.
    var routineID: UUID? = UUID()
    var version = SavedPlan.currentVersion
    var name: String
    var lifts: [SavedLift]
    /// The routine's progression default (build 19). Absent in every plan
    /// saved before it. Each lift still carries its own rule: the editor
    /// writes this default onto lifts that follow it.
    var progression: ProgressionSetup? = nil
    /// Supersets (build 30): the first lift's id, as saved in `lifts`, to
    /// its partner's, and the rest after both by the first lift's id.
    /// Absent without one, and in every plan saved before them.
    var pairs: [String: String]? = nil
    var pairRest: [String: Int]? = nil

    /// The same plan with these supersets, by its lifts' own ids.
    func pairing(_ pairs: [String: String], rest: [String: Int]) -> SavedPlan {
        let ids = lifts.map(\.id)
        let kept = PlanPairs.renamed(pairs, rest: rest, from: ids, to: ids)
        var plan = self
        plan.pairs = kept.pairs.isEmpty ? nil : kept.pairs
        plan.pairRest = kept.pairs.isEmpty ? nil : kept.rest
        return plan
    }
}

/// A plan's supersets, moved from one list of lift ids to another.
nonisolated enum PlanPairs {
    /// The supersets with each lift's old id changed to the new one in the
    /// same place. One is dropped when either lift is gone, and a lift is
    /// only ever in one. A rest that's missing or out of range is 1:30, the
    /// rest a superset starts with.
    static func renamed(_ pairs: [String: String], rest: [String: Int], from old: [String], to new: [String])
        -> (pairs: [String: String], rest: [String: Int]) {
        var kept: [String: String] = [:]
        var times: [String: Int] = [:]
        guard !pairs.isEmpty, old.count == new.count else { return (pairs: kept, rest: times) }
        var used: Set<String> = []
        for (i, id) in old.enumerated() {
            guard let other = pairs[id], other != id, let j = old.firstIndex(of: other),
                  !used.contains(id), !used.contains(other) else { continue }
            used.insert(id)
            used.insert(other)
            let seconds = rest[id] ?? 90
            kept[new[i]] = new[j]
            times[new[i]] = (15...3600).contains(seconds) ? seconds : 90
        }
        return (pairs: kept, rest: times)
    }
}

/// Today's plan between workouts, so a finished workout comes back as
/// itself next time instead of the demo. Kept in UserDefaults as plain
/// lifts; last time, bests and the weights to start from are filled in
/// from LiftHistory when it's used. UI tests never read or write it, and
/// Erase all data removes it with the rest of UserDefaults.
@MainActor
enum TodayPlan {
    static let key = "todayPlan"
    /// The name a plan has until a program names it.
    static let defaultName = "Your workout"
    private static let log = Logger(subsystem: "com.skyhuddle.bruut", category: "workout")

    /// `pairs` are the plan's supersets by lift id: every save replaces the
    /// whole plan, so a caller that leaves them out saves it without any.
    @discardableResult static func save(name: String, lifts: [Lift], pairs: [String: String] = [:],
                                        pairRest: [String: Int] = [:]) -> Bool {
        guard !Motion.uiTesting, !lifts.isEmpty else { return false }
        let prior = UserDefaults.standard.data(forKey: key)
        // A fallback workout can finish even when a previous build's plan
        // cannot be opened. Never let that fallback erase the original.
        if let prior, decode(prior) == nil { return false }
        let plan = SavedPlan(name: name, lifts: lifts.map { $0.withoutHistory.saved }).pairing(pairs, rest: pairRest)
        return write(plan, replacing: prior)
    }

    @discardableResult private static func write(_ plan: SavedPlan, replacing prior: Data?) -> Bool {
        do {
            let data = try JSONEncoder().encode(plan)
            let db = UserDefaults.standard
            guard db.data(forKey: key) == prior,
                  prior != nil || db.object(forKey: key) == nil else { return false }
            db.set(data, forKey: key)
            return db.data(forKey: key) == data
        } catch {
            log.error("Couldn't save today's plan: \(error.localizedDescription, privacy: .private)")
        }
        return false
    }

    /// A lift you made was renamed: today's plan uses the new name.
    static func rename(_ old: String, to new: String, exerciseID: String? = nil) {
        guard !Motion.uiTesting, let prior = UserDefaults.standard.data(forKey: key),
              var plan = decode(prior) else { return }
        var changed = false
        for j in plan.lifts.indices where plan.lifts[j].name.lowercased() == old.lowercased() {
            guard exerciseID == nil || plan.lifts[j].exerciseID == nil || plan.lifts[j].exerciseID == exerciseID else { continue }
            plan.lifts[j].name = new
            changed = true
        }
        guard changed else { return }
        write(plan, replacing: prior)
    }

    /// The saved plan, or nil when there's none or it can't be read.
    static func load() -> SavedPlan? {
        guard !Motion.uiTesting, let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return decode(data)
    }

    private static func decode(_ data: Data) -> SavedPlan? {
        do {
            let plan = try JSONDecoder().decode(SavedPlan.self, from: data)
            guard plan.version == SavedPlan.currentVersion, !plan.lifts.isEmpty else { return nil }
            return plan
        } catch {
            log.error("Couldn't read today's plan: \(error.localizedDescription, privacy: .private)")
            return nil
        }
    }
}

/// The workout in progress on disk, in Application Support. Written
/// atomically, read once at launch, retired only by its owning workout.
/// MainActor serializes these comparisons inside the app process.
@MainActor
enum SavedWorkout {
    private static let log = Logger(subsystem: "com.skyhuddle.bruut", category: "workout")

    private static let filename = "workout-in-progress.json"
    private static let unreadablePrefix = "workout-in-progress-unreadable-"

    private static var url: URL {
        URL.applicationSupportDirectory.appending(path: filename)
    }

    private static func currentBytes() throws -> Data? {
        do { return try Data(contentsOf: url) }
        catch let error as CocoaError where error.code == .fileReadNoSuchFile { return nil }
    }

    // No free-text reason or reps. Scoped to the interrupted session, so
    // an older draft can never resume its cues after a failed stop save.
    private static let stopKey = "workoutStopV1"
    private struct StopMarker: Codable {
        let sessionID: UUID
        let affected: Set<String>
        let all: Bool
    }

    static func pinStop(sessionID: UUID, state: LiveCoach.State) {
        let marker = StopMarker(sessionID: sessionID, affected: state.stopped, all: state.pausedForSafety)
        if let data = try? JSONEncoder().encode(marker) {
            UserDefaults.standard.set(data, forKey: stopKey)
        }
    }

    static func restoreStop(sessionID: UUID, state: LiveCoach.State) -> LiveCoach.State {
        guard let data = UserDefaults.standard.data(forKey: stopKey),
              let marker = try? JSONDecoder().decode(StopMarker.self, from: data),
              marker.sessionID == sessionID else { return state }
        var recovered = state
        for id in marker.affected { recovered.stop(id, wholeWorkout: marker.all) }
        return recovered
    }

    static func clearStop(sessionID: UUID) {
        guard let data = UserDefaults.standard.data(forKey: stopKey),
              let marker = try? JSONDecoder().decode(StopMarker.self, from: data),
              marker.sessionID == sessionID else { return }
        UserDefaults.standard.removeObject(forKey: stopKey)
    }

    /// Another session can reconcile and retire the previous workout.
    /// Only a new workout may reuse an empty slot. Never replace a rival.
    static func pendingIfPresent(_ prior: Data) throws -> Data? {
        guard let bytes = try currentBytes() else { return nil }
        guard bytes == prior else { throw CocoaError(.fileWriteFileExists) }
        return prior
    }

    // Retry is an ownership probe, never an instruction to move a rival aside.
    static func owned(_ prior: Data) -> WorkoutSnapshot? {
        guard (try? currentBytes()) == prior,
              let s = try? JSONDecoder().decode(WorkoutSnapshot.self, from: prior),
              s.version == WorkoutSnapshot.currentVersion else { return nil }
        return s
    }

    // Recovery copies use the existing snapshot format. A UUID filename is
    // an independent witness if the defaults marker is lost during a crash.
    private static let excludedKey = "archivedWorkoutConflictsV1"
    private static let conflictPrefix = "workout-conflict-"
    struct Hold: Equatable {
        var ids = Set<UUID>()
        var dates = Set<Date>()
        mutating func include(_ s: WorkoutSnapshot) {
            if let id = s.sessionID { ids.insert(id) }
            if let date = s.startedAt { dates.insert(date) }
        }
        func contains(_ log: WorkoutLog) -> Bool {
            dates.contains(log.date) || log.sessionID.map(ids.contains) == true
        }
    }

    private static var index: Hold?
    // Some readers ask for history before WorkoutSession restores. Quarantine
    // the pinned attempt until the exact receipt is reconciled on launch.
    private static var pending: Hold = {
        var held = Hold()
        if let data = try? currentBytes(),
           let snapshot = try? JSONDecoder().decode(WorkoutSnapshot.self, from: data),
           snapshot.version == WorkoutSnapshot.currentVersion,
           snapshot.pendingHistory != nil || snapshot.finishPending == true {
            held.include(snapshot)
        }
        return held
    }()
    private static var marked: Set<UUID>? {
        let db = UserDefaults.standard
        guard db.object(forKey: excludedKey) != nil else { return [] }
        guard let bytes = db.data(forKey: excludedKey) else { return nil }
        return try? JSONDecoder().decode(Set<UUID>.self, from: bytes)
    }

    struct RecoveryCopy: Identifiable {
        let id: String
        let snapshot: WorkoutSnapshot

        // Plain text is local to Settings. Never sent to a widget or service.
        var detail: String {
            func line(_ row: SetEntry) -> String {
                let load = row.enteredLoad.map { "\($0.token) \($0.unit.rawValue)" } ?? "\(row.weight) lb"
                let right = row.repsRight.map { " / \($0)" } ?? ""
                let note = row.note.map { " · \($0)" } ?? ""
                return "\(row.done ? "Logged" : "Open") · \(load) × \(row.reps)\(right)\(note)"
            }
            var lines = [snapshot.title ?? "Workout", snapshot.sessionID?.uuidString ?? id]
            if let start = snapshot.startedAt { lines.append(start.formatted()) }
            if snapshot.liveState?.stopped.isEmpty == false { lines.append("Stop recorded") }
            if let note = snapshot.workoutNote { lines.append(note) }
            for lift in snapshot.lifts {
                lines.append(lift.name)
                for row in snapshot.sets[lift.id] ?? [] { lines.append(line(row)) }
                for drop in snapshot.drops?[lift.id] ?? [] {
                    var row = drop.asSet
                    row.note = drop.note
                    row.enteredLoad = drop.enteredLoad
                    lines.append("Drop · " + line(row))
                }
            }
            return lines.joined(separator: "\n")
        }
    }

    private static func scan() -> (Hold, [RecoveryCopy])? {
        let folder = url.deletingLastPathComponent()
        guard let files = try? FileManager.default.contentsOfDirectory(at: folder,
                includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey]) else { return nil }
        var held = Hold()
        var copies: [RecoveryCopy] = []
        let markers = marked ?? []
        for file in files where file.pathExtension == "json" {
            let stem = file.deletingPathExtension().lastPathComponent
            let explicit = stem.hasPrefix(conflictPrefix)
            let legacy = stem.hasPrefix(unreadablePrefix) && Int(stem.dropFirst(unreadablePrefix.count)) != nil
            guard explicit || legacy else { continue }
            let expected = explicit ? UUID(uuidString: String(stem.dropFirst(conflictPrefix.count))) : nil
            if let expected { held.ids.insert(expected) }
            guard let values = try? file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
                  values.isRegularFile == true, values.isSymbolicLink != true,
                  let bytes = try? Data(contentsOf: file),
                  let draft = try? JSONDecoder().decode(WorkoutSnapshot.self, from: bytes),
                  draft.version == WorkoutSnapshot.currentVersion,
                  let id = draft.sessionID, let start = draft.startedAt else { continue }
            if explicit {
                guard id == expected else { continue }
            } else if !markers.contains(id) {
                // Older deferred program copies can be valid, fully receipted
                // days. Never classify an arbitrary unreadable backup as a dispute.
                guard let pin = draft.pendingHistory,
                      !HistoryCommit.alreadySaved(start: start, sets: draft.sets, drops: draft.drops ?? [:],
                          note: draft.workoutNote, sessionID: id, pending: pin) else { continue }
            }
            held.include(draft)
            copies.append(RecoveryCopy(id: stem, snapshot: draft))
        }
        return (held, copies.sorted { $0.id < $1.id })
    }

    static func recoveryCopies() -> [RecoveryCopy]? {
        guard let (held, copies) = scan() else { return nil }
        index = held
        return copies
    }

    static var archived: Hold {
        if index == nil { index = scan()?.0 }
        var held = index ?? Hold()
        held.ids.formUnion(marked ?? [])
        return held
    }

    static var hold: Hold { resolvedHold(receipts: TrainingLog.storedLogs) }

    /// Rows and drops have a date, but no session ID. A protected or damaged
    /// draft may leave only its ID. Resolve all exact dates from raw receipts
    /// for this read, without caching inferred ownership or filtering the store.
    static func resolvedHold(receipts: @autoclosure () -> [WorkoutLog]) -> Hold {
        var held = archived
        held.ids.formUnion(pending.ids)
        held.dates.formUnion(pending.dates)
        guard !held.ids.isEmpty else { return held }
        for receipt in receipts() {
            if let id = receipt.sessionID, held.ids.contains(id) {
                held.dates.insert(receipt.date)
            }
        }
        return held
    }
    static var excludedSessions: Set<UUID>? { hold.ids }

    static func holdDraft(_ s: WorkoutSnapshot) {
        pending.include(s)
    }

    static func release(_ id: UUID) {
        if pending.ids.contains(id) { pending = Hold() }
    }

    // The user explicitly asked to retain the draft, but another writer now
    // owns the slot. Preserve only the last verified bytes, never move the rival
    // or report that an unverified, possibly newer edit has been saved.
    static func preserveDisplaced(_ prior: Data, session: UUID, start: Date) {
        guard let draft = try? JSONDecoder().decode(WorkoutSnapshot.self, from: prior),
              draft.version == WorkoutSnapshot.currentVersion, draft.sessionID == session,
              draft.startedAt == start else { return }
        let path = url.deletingLastPathComponent().appending(path: "\(conflictPrefix)\(session.uuidString).json")
        do {
            try prior.write(to: path, options: [.withoutOverwriting, .completeFileProtectionUntilFirstUserAuthentication])
            index = nil
        } catch { return }
    }

    static func archiveConflict(_ prior: Data, session: UUID, start: Date) -> Bool {
        guard (try? currentBytes()) == prior,
              let draft = try? JSONDecoder().decode(WorkoutSnapshot.self, from: prior),
              draft.version == WorkoutSnapshot.currentVersion,
              draft.sessionID == session, draft.startedAt == start,
              // If an older writer dropped Stop, do not retire its only
              // remaining witness or re-encode the incomplete draft.
              restoreStop(sessionID: session, state: draft.liveState ?? .init()) == (draft.liveState ?? .init()),
              var ids = marked else { return false }
        let destination = url.deletingLastPathComponent().appending(path: "\(conflictPrefix)\(session.uuidString).json")
        ids.insert(session)
        guard let bytes = try? JSONEncoder().encode(ids) else { return false }
        UserDefaults.standard.set(bytes, forKey: excludedKey)
        guard marked == ids, (try? currentBytes()) == prior else { return false }
        // A failed move leaves the live draft in place. An occupied destination
        // must not be overwritten, even when the other copy has the same UUID.
        do { try FileManager.default.moveItem(at: url, to: destination) }
        catch { return false }
        index = nil
        guard (try? Data(contentsOf: destination)) == prior,
              recoveryCopies()?.contains(where: { $0.id == destination.deletingPathExtension().lastPathComponent }) == true
        else { return false }
        release(session)
        return true
    }

    static func archivePending(_ prior: Data) -> Bool {
        guard (try? currentBytes()) == prior else { return false }
        let stamp = Int(Date.now.timeIntervalSince1970 * 1_000)
        let copy = url.deletingLastPathComponent().appending(path: "\(unreadablePrefix)\(stamp).json")
        do {
            try FileManager.default.moveItem(at: url, to: copy)
            return true
        } catch { return false }
    }

    static func save(_ snapshot: WorkoutSnapshot, replacing prior: Data?,
                     preservingPrior: Bool = false) throws -> Data {
        try FileManager.default.createDirectory(at: URL.applicationSupportDirectory, withIntermediateDirectories: true)
        guard try currentBytes() == prior else { throw CocoaError(.fileWriteFileExists) }
        let data = try JSONEncoder().encode(snapshot)
        // Only a new workout may displace a logged, unreconciled draft.
        // Preserve its exact bytes in the existing recovery namespace.
        if preservingPrior, let prior {
            let stamp = Int(Date.now.timeIntervalSince1970 * 1_000)
            let copy = url.deletingLastPathComponent().appending(path: "\(unreadablePrefix)\(stamp).json")
            try FileManager.default.copyItem(at: url, to: copy)
            guard try Data(contentsOf: copy) == prior, try currentBytes() == prior else {
                throw CocoaError(.fileWriteFileExists)
            }
        }
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        if snapshot.pendingHistory != nil { holdDraft(snapshot) }
        return data
    }

    /// The saved workout, or nil. One that can't be read (a bad byte, a
    /// shape or version this build doesn't know) is moved aside to
    /// "workout-in-progress-unreadable-<time>.json", never deleted, so the
    /// sets in it aren't lost to an update.
    static func load() -> (snapshot: WorkoutSnapshot, bytes: Data)? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        do {
            let snapshot = try JSONDecoder().decode(WorkoutSnapshot.self, from: data)
            guard snapshot.version == WorkoutSnapshot.currentVersion else { keepAside(); return nil }
            return (snapshot, data)
        } catch {
            log.error("Couldn't read the saved workout: \(error.localizedDescription, privacy: .public)")
            keepAside()
            return nil
        }
    }

    /// Moves an unreadable saved workout out of the way, keeping its bytes.
    private static func keepAside(now: Date = .now) {
        let aside = URL.applicationSupportDirectory
            .appending(path: "\(unreadablePrefix)\(Int(now.timeIntervalSince1970)).json")
        do {
            try FileManager.default.moveItem(at: url, to: aside)
            log.error("Kept an unreadable saved workout as \(aside.lastPathComponent, privacy: .public)")
        } catch {
            log.error("Couldn't keep the unreadable saved workout: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Ending a workout leaves recovery copies available.
    static func delete(replacing prior: Data?) {
        guard let prior, (try? currentBytes()) == prior else { return }
        try? FileManager.default.removeItem(at: url)
    }

    /// Only an explicit full erase also removes earlier unreadable workouts.
    static func eraseAll(in folder: URL = .applicationSupportDirectory) {
        if folder == URL.applicationSupportDirectory {
            UserDefaults.standard.removeObject(forKey: excludedKey)
            index = nil
            pending = Hold()
        }
        let fm = FileManager.default
        try? fm.removeItem(at: folder.appending(path: filename))
        guard let files = try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isRegularFileKey]) else { return }
        for file in files where file.pathExtension == "json" {
            let stem = file.deletingPathExtension().lastPathComponent
            if stem.hasPrefix(conflictPrefix), UUID(uuidString: String(stem.dropFirst(conflictPrefix.count))) != nil,
               (try? file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true {
                try? fm.removeItem(at: file)
                continue
            }
            guard stem.hasPrefix(unreadablePrefix) else { continue }
            let timestamp = file.deletingPathExtension().lastPathComponent.dropFirst(unreadablePrefix.count)
            guard Int(timestamp) != nil, (try? file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { continue }
            try? fm.removeItem(at: file)
        }
    }
}
