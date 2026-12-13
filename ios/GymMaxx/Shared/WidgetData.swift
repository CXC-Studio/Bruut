import Foundation

/// What the Home Screen widgets show, written by the app whenever Home
/// appears and read by the widget extension through the shared App Group.
/// Until the app has written one (or without the App Group), the widgets
/// show `empty`: dashes, never the sample. The sample is only for the
/// widget gallery's preview and placeholder.
nonisolated struct WidgetSnapshot: Codable, Hashable, Sendable {
    static let group = "group.com.skyhuddle.bruut"
    static let key = "widgetSnapshot"

    /// Mandatory on decode. Old cached plans may contain a readiness-adjusted
    /// weight. Show the empty state until the app publishes a fresh snapshot.
    var planVersion: Int = 4
    /// Day of the app calculation. A new plan requires a new calculation.
    var day: Date = Calendar.autoupdatingCurrent.startOfDay(for: .now)
    var activeStart: Date? = nil
    /// Weeks in a row on target.
    var streak: Int
    /// This week's target, one entry a session: true once it's done.
    var week: [Bool]
    var workoutName: String
    var workoutDetail: String
    var programWeek: Int

    static let sample = WidgetSnapshot(streak: 12,
                                       week: [true, true, false, false],
                                       workoutName: "Push Day", workoutDetail: "Bench 230 × 6 · 6 lifts · 60 min", programWeek: 4)

    /// Nothing known yet.
    static let empty = WidgetSnapshot(streak: 0, week: [],
                                      workoutName: "", workoutDetail: "", programWeek: 0)

    private static var defaults: UserDefaults? { UserDefaults(suiteName: group) }

    /// True once the app has written a snapshot (load() falls back to `empty`).
    static var isStored: Bool { defaults?.data(forKey: key) != nil }

    func current(on date: Date, calendar: Calendar = .autoupdatingCurrent) -> WidgetSnapshot {
        guard planVersion == 4, day == calendar.startOfDay(for: date) else { return .empty }
        return self
    }

    static func load(now: Date = .now) -> WidgetSnapshot {
        guard TrainingMode.adultConfirmed, let data = defaults?.data(forKey: key),
              let snap = try? JSONDecoder().decode(WidgetSnapshot.self, from: data) else { return .empty }
        return snap.current(on: now)
    }

    func save() {
        guard TrainingMode.adultConfirmed, let data = try? JSONEncoder().encode(self) else { return }
        Self.defaults?.set(data, forKey: Self.key)
    }

    /// Erase all data: removes everything the app wrote to the App
    /// Group, so the widgets fall back to `empty`.
    static func erase() {
        defaults?.removeObject(forKey: key)
        defaults?.removePersistentDomain(forName: group)
    }
}
