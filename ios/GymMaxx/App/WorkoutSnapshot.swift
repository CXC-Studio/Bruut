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
}

extension Lift {
    var saved: SavedLift {
        SavedLift(id: id, name: name, kit: kit, sets: sets, reps: reps, today: today,
                  best: best, bestReps: bestReps, bestWhen: bestWhen, e1rm: e1rm, gain: gain,
                  trend: trend, history: history,
                  repBests: repBests.map { SavedLift.RepBest(reps: $0.reps, weight: $0.weight) },
                  volume: volume, primary: primary, secondary: secondary, steps: steps, cue: cue, mistake: mistake,
                  restSeconds: restSeconds, hands: hands, unilateral: unilateral, keepsRecords: keepsRecords)
    }

    init(saved s: SavedLift) {
        let bests: [(reps: Int, weight: Int)] = s.repBests.map { (reps: $0.reps, weight: $0.weight) }
        self.init(id: s.id, name: s.name, kit: s.kit, sets: s.sets, reps: s.reps, today: s.today,
                  best: s.best, bestReps: s.bestReps, bestWhen: s.bestWhen, e1rm: s.e1rm, gain: s.gain,
                  trend: s.trend, history: s.history, repBests: bests,
                  volume: s.volume, primary: s.primary, secondary: s.secondary, steps: s.steps, cue: s.cue, mistake: s.mistake,
                  restSeconds: s.restSeconds, hands: s.hands, unilateral: s.unilateral, keepsRecords: s.keepsRecords)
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
}

/// Today's plan on disk: the lifts Start opens next time.
nonisolated struct SavedPlan: Codable, Sendable {
    static let currentVersion = 1

    var version = SavedPlan.currentVersion
    var name: String
    var lifts: [SavedLift]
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

    static func save(name: String, lifts: [Lift]) {
        guard !Motion.uiTesting, !lifts.isEmpty else { return }
        let plan = SavedPlan(name: name, lifts: lifts.map { $0.withoutHistory.saved })
        do {
            let data = try JSONEncoder().encode(plan)
            UserDefaults.standard.set(data, forKey: key)
        } catch {
            log.error("Couldn't save today's plan: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// A lift you made was renamed: today's plan uses the new name.
    static func rename(_ old: String, to new: String) {
        guard var plan = load() else { return }
        var changed = false
        for j in plan.lifts.indices where plan.lifts[j].name.lowercased() == old.lowercased() {
            plan.lifts[j].name = new
            changed = true
        }
        guard changed else { return }
        save(name: plan.name, lifts: plan.lifts.map { Lift(saved: $0) })
    }

    /// The saved plan, or nil when there's none or it can't be read.
    static func load() -> SavedPlan? {
        guard !Motion.uiTesting, let data = UserDefaults.standard.data(forKey: key) else { return nil }
        do {
            let plan = try JSONDecoder().decode(SavedPlan.self, from: data)
            guard plan.version == SavedPlan.currentVersion, !plan.lifts.isEmpty else { return nil }
            return plan
        } catch {
            log.error("Couldn't read today's plan: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }
}

/// The workout in progress on disk, in Application Support. Written
/// atomically, read once at launch, deleted when the workout ends. Nothing
/// here throws: a failed save is logged and the workout carries on.
@MainActor
enum SavedWorkout {
    private static let log = Logger(subsystem: "com.skyhuddle.bruut", category: "workout")

    private static var url: URL {
        URL.applicationSupportDirectory.appending(path: "workout-in-progress.json")
    }

    static func save(_ snapshot: WorkoutSnapshot) {
        do {
            try FileManager.default.createDirectory(at: URL.applicationSupportDirectory, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(snapshot)
            // Readable after the first unlock, so a save on the way to the
            // background still lands with the phone locked.
            try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch {
            log.error("Couldn't save the workout in progress: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// The saved workout, or nil. One that can't be read (a bad byte, a
    /// shape or version this build doesn't know) is moved aside to
    /// "workout-in-progress-unreadable-<time>.json", never deleted, so the
    /// sets in it aren't lost to an update.
    static func load() -> WorkoutSnapshot? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        do {
            let snapshot = try JSONDecoder().decode(WorkoutSnapshot.self, from: data)
            guard snapshot.version == WorkoutSnapshot.currentVersion else { keepAside(); return nil }
            return snapshot
        } catch {
            log.error("Couldn't read the saved workout: \(error.localizedDescription, privacy: .public)")
            keepAside()
            return nil
        }
    }

    /// Moves an unreadable saved workout out of the way, keeping its bytes.
    private static func keepAside(now: Date = .now) {
        let aside = URL.applicationSupportDirectory
            .appending(path: "workout-in-progress-unreadable-\(Int(now.timeIntervalSince1970)).json")
        do {
            try FileManager.default.moveItem(at: url, to: aside)
            log.error("Kept an unreadable saved workout as \(aside.lastPathComponent, privacy: .public)")
        } catch {
            log.error("Couldn't keep the unreadable saved workout: \(error.localizedDescription, privacy: .public)")
        }
    }

    static func delete() {
        try? FileManager.default.removeItem(at: url)
    }
}
