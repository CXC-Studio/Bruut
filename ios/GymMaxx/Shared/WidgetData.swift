import Foundation

/// What the Home Screen widgets show, written by the app whenever Home
/// appears and read by the widget extension through the shared App Group.
/// Without the App Group (an unsigned build), the widgets show the sample.
nonisolated struct WidgetSnapshot: Codable, Hashable, Sendable {
    static let group = "group.com.skyhuddle.bruut"
    static let key = "widgetSnapshot"

    /// nil when Apple Health has nothing, so the widget asks for a check-in.
    var readiness: Int?
    var verdict: String
    /// Weeks in a row on target.
    var streak: Int
    /// This week's target, one entry a session: true once it's done.
    var week: [Bool]
    var workoutName: String
    var workoutDetail: String
    var programWeek: Int
    /// Today's steps, the goal and the hourly bars, for the Lock Screen.
    var steps: Int? = nil
    var stepGoal: Int? = nil
    var stepHours: [Int]? = nil

    static let sample = WidgetSnapshot(readiness: 84, verdict: "Go heavy", streak: 12,
                                       week: [true, true, false, false],
                                       workoutName: "Push Day", workoutDetail: "Bench 230 × 6 · 6 lifts · 60 min", programWeek: 4,
                                       steps: 8_421, stepGoal: 10_000,
                                       stepHours: [0, 0, 0, 0, 0, 0, 120, 640, 910, 380, 260, 540, 1_180, 420, 310, 280, 650, 1_290, 441, 0, 0, 0, 0, 0])

    private static var defaults: UserDefaults? { UserDefaults(suiteName: group) }

    /// True once the app has written a snapshot (load() falls back to the sample).
    static var isStored: Bool { defaults?.data(forKey: key) != nil }

    static func load() -> WidgetSnapshot {
        guard let data = defaults?.data(forKey: key), let snap = try? JSONDecoder().decode(WidgetSnapshot.self, from: data) else { return .sample }
        return snap
    }

    func save() {
        guard let data = try? JSONEncoder().encode(self) else { return }
        Self.defaults?.set(data, forKey: Self.key)
    }

    /// Delete account and data: removes everything the app wrote to the App
    /// Group, so the widgets fall back to the sample.
    static func erase() {
        defaults?.removeObject(forKey: key)
        defaults?.removePersistentDomain(forName: group)
    }
}
