import Foundation

@MainActor
enum OnboardingRecovery {
    /// Presence alone protects older, newer and unreadable data. Never decode or
    /// replace a workout as part of choosing a first screen.
    static func hasTraining(defaults: UserDefaults, folder: URL) -> Bool {
        let keys = [TrainingLog.logKey, LiftHistory.key, LiftHistory.dropsKey,
                    TodayPlan.key, SavedRoutines.key, ProgramRun.key, ProgramRun.shelfKey,
                    StationBook.key, "waveWeek"]
        return keys.contains { defaults.object(forKey: $0) != nil }
            || FileManager.default.fileExists(atPath: folder.appendingPathComponent("workout-in-progress.json").path)
    }

    static func prepare(adultConfirmed: Bool, defaults: UserDefaults, folder: URL) {
        guard adultConfirmed else { return }
        prepareTraining(allowed: true, defaults: defaults, folder: folder)
    }

    static func prepareTraining(allowed: Bool, defaults: UserDefaults, folder: URL) {
        guard allowed, TrainingMode.plansAvailable, !defaults.bool(forKey: "onboarded"),
              hasTraining(defaults: defaults, folder: folder) else { return }
        defaults.set(true, forKey: "onboarded")
    }
}
