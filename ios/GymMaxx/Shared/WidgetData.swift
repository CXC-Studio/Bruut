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
    var streak: Int
    /// Last seven days, oldest first: true for a day with a workout.
    var week: [Bool]
    var workoutName: String
    var workoutDetail: String
    var programWeek: Int

    static let sample = WidgetSnapshot(readiness: 84, verdict: "Ready to push", streak: 24,
                                       week: [true, true, true, true, true, false, true],
                                       workoutName: "Push Day", workoutDetail: "Bench 230 × 6 · 6 lifts · 60 min", programWeek: 4)

    private static var defaults: UserDefaults? { UserDefaults(suiteName: group) }

    static func load() -> WidgetSnapshot {
        guard let data = defaults?.data(forKey: key), let snap = try? JSONDecoder().decode(WidgetSnapshot.self, from: data) else { return .sample }
        return snap
    }

    func save() {
        guard let data = try? JSONEncoder().encode(self) else { return }
        Self.defaults?.set(data, forKey: Self.key)
    }
}
