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
    /// Match, Beat or Adapt, as their names.
    var picks: [String: String]
    var warmupsDone: [String: Set<Int>]
    var warmupsHidden: Set<String>
    var pairs: [String: String]
    var pairRest: [String: Int]
    var fromProgram: Bool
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

    /// The saved workout, or nil. One that can't be read is removed.
    static func load() -> WorkoutSnapshot? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        do {
            let snapshot = try JSONDecoder().decode(WorkoutSnapshot.self, from: data)
            guard snapshot.version == WorkoutSnapshot.currentVersion else { delete(); return nil }
            return snapshot
        } catch {
            log.error("Couldn't read the saved workout: \(error.localizedDescription, privacy: .public)")
            delete()
            return nil
        }
    }

    static func delete() {
        try? FileManager.default.removeItem(at: url)
    }
}
