import Foundation

/// Calendar presentation only. TrainingLog still owns eligibility and awards.
nonisolated struct TrainingCalendar {
    let calendar: Calendar
    let today: Date
    let visits: [Date]
    let days: Set<Date>
    let weeks: Set<Date>
    let week: Date

    init(visits: [Date], now: Date, calendar: Calendar) {
        var cal = calendar
        cal.firstWeekday = 2
        self.calendar = cal
        today = cal.startOfDay(for: now)
        week = cal.dateInterval(of: .weekOfYear, for: now)?.start ?? today
        let valid = visits.filter { $0 <= now }.sorted()
        self.visits = valid
        days = Set(valid.map { cal.startOfDay(for: $0) })
        weeks = Set(valid.compactMap { cal.dateInterval(of: .weekOfYear, for: $0)?.start })
    }

    func add(_ component: Calendar.Component, _ n: Int, to date: Date) -> Date {
        calendar.date(byAdding: component, value: n, to: date) ?? date
    }

    func month(_ date: Date) -> Date {
        calendar.dateInterval(of: .month, for: date)?.start ?? date
    }

    /// Complete Monday–Sunday rows, including the neighbouring month.
    func grid(_ date: Date) -> [Date] {
        let first = month(date)
        let start = calendar.dateInterval(of: .weekOfYear, for: first)?.start ?? first
        let next = add(.month, 1, to: first)
        let n = calendar.dateComponents([.day], from: start, to: next).day ?? 0
        return (0..<((n + 6) / 7 * 7)).map { add(.day, $0, to: start) }
    }

    func weekStarts(_ count: Int) -> [Date] {
        (0..<count).reversed().map { add(.day, -7 * $0, to: week) }
    }

    var trainedThisWeek: Bool { weeks.contains(week) }

    /// Weeks in a row with any workout. The streak the app shows is
    /// `TrainingLog.summary(now:).streak`, weeks on target.
    /// The current week can still be kept. Multiple workouts in a week
    /// add to the visit count and count once toward the run.
    var streak: Int {
        var cursor = trainedThisWeek ? week : add(.day, -7, to: week)
        var count = 0
        while weeks.contains(cursor), count < weeks.count {
            count += 1
            cursor = add(.day, -7, to: cursor)
        }
        return count
    }

    static func short(lifts: [String]) -> Bool {
        Set(lifts.map { $0.lowercased() }).count <= 3
    }
}
