import Foundation

/// A missing setup flag can accompany a restored adult log or draft.
/// Presence protects even newer or unreadable bytes. It grants no access.
@MainActor
enum OnboardingRecovery {
    static func prepare(adultConfirmed: Bool, defaults: UserDefaults, folder: URL) {
        guard adultConfirmed, TrainingMode.plansAvailable,
              !defaults.bool(forKey: "onboarded") else { return }
        let keys = [TrainingLog.logKey, LiftHistory.key, LiftHistory.dropsKey,
                    TodayPlan.key, SavedRoutines.key, ProgramRun.key, ProgramRun.shelfKey,
                    StationBook.key, "waveWeek"]
        // Answers and a program preview can exist halfway through setup.
        // Only committed training storage or a draft counts.
        let stored = keys.contains { defaults.object(forKey: $0) != nil }
        guard stored || FileManager.default.fileExists(
            atPath: folder.appendingPathComponent("workout-in-progress.json").path
        ) else { return }
        defaults.set(true, forKey: "onboarded")
    }
}
