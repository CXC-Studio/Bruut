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

    /// A later week as it will stand if nothing more is logged.
    nonisolated struct WeekAhead: Codable, Hashable, Sendable {
        /// Its Monday.
        var start: Date
        var streak: Int
        var week: [Bool]
    }

    /// The weeks after this one, up to the one where the streak has ended:
    /// the last stands for every week after it too. Nil in a snapshot from
    /// an older build.
    var weeks: [WeekAhead]? = nil

    static let sample = WidgetSnapshot(streak: 12,
                                       week: [true, true, false, false],
                                       workoutName: "Push Day", workoutDetail: "Bench 230 × 6 · 6 lifts · 60 min", programWeek: 4)

    /// Nothing known yet.
    static let empty = WidgetSnapshot(streak: 0, week: [],
                                      workoutName: "", workoutDetail: "", programWeek: 0)

    private static var defaults: UserDefaults? { UserDefaults(suiteName: group) }

    /// True once the app has written a snapshot (load() falls back to `empty`).
    static var isStored: Bool { defaults?.data(forKey: key) != nil }

    /// The streak and the week are known. `empty` knows neither, and a
    /// widget says so instead of drawing a zero.
    var knowsWeek: Bool { !week.isEmpty }

    /// The snapshot as it stands on `date`. Whatever is logged after it was
    /// written writes a new one, so on a later day nothing more has been: the
    /// plan is still the next workout for the days Today saves, and the
    /// streak and the week follow the calendar.
    func current(on date: Date, calendar: Calendar = .autoupdatingCurrent) -> WidgetSnapshot {
        let start = calendar.startOfDay(for: date)
        guard planVersion == 4, date >= day else { return .empty }
        guard start != day else { return self }
        let gone = calendar.dateComponents([.day], from: day, to: start).day ?? .max
        var out = gone < TodaySnapshot.daysSaved ? self : withoutPlan
        out.day = start
        guard knowsWeek else { return out }
        let monday = WidgetWeek.start(of: date, calendar: calendar)
        let mine = WidgetWeek.start(of: WidgetWeek.noon(day), calendar: calendar)
        guard WidgetWeek.weeks(from: mine, to: monday) > 0 else { return out }
        if let ahead = weeks?.last(where: { $0.start <= date }) {
            out.streak = ahead.streak
            out.week = ahead.week
        } else if !week.contains(false), WidgetWeek.weeks(from: mine, to: monday) == 1 {
            // An older build's: last week was on target, so its streak holds.
            out.week = Array(repeating: false, count: week.count)
        } else {
            // It may have ended, or a freeze may have kept it. Say neither.
            out.streak = 0
            out.week = []
        }
        return out
    }

    /// The streak and the week, with no workout named.
    var withoutPlan: WidgetSnapshot {
        var out = self
        out.activeStart = nil
        out.workoutName = ""
        out.workoutDetail = ""
        out.programWeek = 0
        return out
    }

    /// As it was written, whatever day it is now.
    static func stored() -> WidgetSnapshot? {
        guard TrainingMode.featuresOn, let data = defaults?.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    static func load(now: Date = .now) -> WidgetSnapshot { stored()?.current(on: now) ?? .empty }

    func save() {
        guard TrainingMode.featuresOn, let data = try? JSONEncoder().encode(self) else { return }
        Self.defaults?.set(data, forKey: Self.key)
    }

    /// Erase all data: removes everything the app wrote to the App
    /// Group, so the widgets fall back to `empty`.
    static func erase() {
        defaults?.removeObject(forKey: key)
        defaults?.removePersistentDomain(forName: group)
    }
}

/// The app's week, Monday first whatever the phone's calendar says
/// (`TrainingLog.calendar`), for the widgets' own dates.
nonisolated enum WidgetWeek {
    static func calendar(like c: Calendar) -> Calendar {
        var out = HeatmapSnapshot.calendar(firstWeekday: 2)
        out.timeZone = c.timeZone
        return out
    }

    static func start(of date: Date, calendar: Calendar) -> Date {
        let c = Self.calendar(like: calendar)
        return c.dateInterval(of: .weekOfYear, for: date)?.start ?? c.startOfDay(for: date)
    }

    /// Whole weeks between two Mondays, each as its own time zone had it.
    static func weeks(from a: Date, to b: Date) -> Int {
        Int((b.timeIntervalSince(a) / (7 * 86_400)).rounded())
    }

    /// The middle of a saved day, which is still in it after a change of
    /// time zone.
    static func noon(_ day: Date) -> Date { day.addingTimeInterval(12 * 3600) }
}

/// When a training widget changes by itself: now, the next 7 AM, and the
/// start of each day after this one, the first with nothing saved included.
nonisolated enum DayClock {
    static func marks(after now: Date, calendar cal: Calendar = .autoupdatingCurrent) -> [Date] {
        var dates = [now]
        let today = cal.startOfDay(for: now)
        for i in 1...TodaySnapshot.daysSaved {
            if let next = cal.date(byAdding: .day, value: i, to: today) { dates.append(cal.startOfDay(for: next)) }
        }
        if let seven = cal.date(bySettingHour: 7, minute: 0, second: 0, of: now), seven > now {
            dates.append(seven)
        } else if let tomorrow = dates.dropFirst().first,
                  let seven = cal.date(bySettingHour: 7, minute: 0, second: 0, of: tomorrow) {
            dates.append(seven)
        }
        return dates.sorted()
    }
}
