import Foundation

// The workout calendar's data: the Profile heatmap (five weeks) and the
// expanded calendar (one grid per month), built from the workout log and
// the saved sets. Pure: no defaults, no clock, no UI, so tests hand it logs,
// a calendar and "now".
//
// The metric is consistency: a day is trained or it isn't. A record that
// day adds a gold dot, never a different fill, so there's no intensity
// scale to decode. A workout counts on the day it started.

/// One finished workout as the calendar shows it: the log entry, with its
/// saved sets matched in by the workout's time.
nonisolated struct CalendarWorkout: Hashable, Sendable, Identifiable {
    /// When it started: the day it counts on. Logs saved before 3 Dec 2026
    /// hold the finish time here instead.
    let start: Date
    /// When it was finished; nil in logs saved before 3 Dec 2026.
    let finished: Date?
    let volume: Int
    /// The lifts that set a record.
    let records: [String]
    /// The best set, like "Bench 215 × 5", when one was saved.
    let topSet: String?
    /// Lift names in the order they were done. Empty when no sets were
    /// saved for it (UI test runs never save sets).
    let lifts: [String]
    /// Working sets ticked.
    let sets: Int
    /// The workout's saved name; nil in logs saved before names were kept.
    let name: String?

    var id: Date { start }

    init(start: Date, finished: Date? = nil, volume: Int = 0, records: [String] = [],
         topSet: String? = nil, lifts: [String] = [], sets: Int = 0, name: String? = nil) {
        self.start = start
        self.finished = finished
        self.volume = volume
        self.records = records
        self.topSet = topSet
        self.lifts = lifts
        self.sets = sets
        self.name = name
    }

    /// A log entry with the sets saved under the same workout time.
    init(log: WorkoutLog, sets: [LoggedSet]) {
        var names: [String] = []
        var seen: Set<String> = []
        for s in sets {
            let key = s.lift.lowercased()
            if !seen.contains(key) {
                seen.insert(key)
                names.append(s.lift)
            }
        }
        self.init(start: log.date, finished: log.finished, volume: log.volume, records: log.records,
                  topSet: log.topSet, lifts: names, sets: sets.count, name: log.name)
    }

    /// Start to finish, when both were saved and it looks like a real
    /// workout (a minute to six hours). Older logs have no start.
    var duration: TimeInterval? {
        guard let finished else { return nil }
        let d = finished.timeIntervalSince(start)
        return d >= 60 && d <= 6 * 3600 ? d : nil
    }

    /// The saved name when there is one. Older workouts are named by their
    /// lifts: "Bench Press + 4 more", or "Workout" when no sets were saved.
    var title: String {
        if let name, !name.isEmpty { return name }
        guard let first = lifts.first else { return "Workout" }
        return lifts.count == 1 ? first : "\(first) + \(lifts.count - 1) more"
    }
}

/// One day on the calendar.
nonisolated struct HeatmapDay: Hashable, Sendable, Identifiable {
    /// Three looks, plus days still to come. Nothing grades how hard a day was.
    nonisolated enum Level: Hashable, Sendable { case future, rest, trained, record }

    /// Local midnight (or the day's first moment where midnight is skipped).
    let date: Date
    let isToday: Bool
    let isFuture: Bool
    /// Workouts that started this day, earliest first. Always empty for a
    /// future day.
    let workouts: [CalendarWorkout]

    var id: Date { date }
    var trained: Bool { !workouts.isEmpty }
    var sets: Int { workouts.reduce(0) { $0 + $1.sets } }
    /// Different lifts across the day's workouts.
    var lifts: Int { Set(workouts.flatMap(\.lifts).map { $0.lowercased() }).count }
    var records: Int { workouts.reduce(0) { $0 + $1.records.count } }
    var hasRecord: Bool { records > 0 }
    var volume: Int { workouts.reduce(0) { $0 + $1.volume } }

    /// Every workout's duration added up, when every one has one.
    var duration: TimeInterval? {
        guard trained else { return nil }
        var total: TimeInterval = 0
        for w in workouts {
            guard let d = w.duration else { return nil }
            total += d
        }
        return total
    }

    var level: Level {
        if isFuture { return .future }
        if !trained { return .rest }
        return hasRecord ? .record : .trained
    }

    /// "Bench Press + 4 more", or "2 workouts".
    var title: String {
        switch workouts.count {
        case 0: return isToday ? "Nothing logged yet" : "Rest day"
        case 1: return workouts[0].title
        default: return "\(workouts.count) workouts"
        }
    }
}

/// The last few weeks as columns of seven days, oldest week first, the
/// current week last, in the calendar's week order.
nonisolated struct WorkoutHeatmap: Hashable, Sendable {
    static let weekCount = 5

    /// Oldest week first; each holds seven days, starting on the calendar's
    /// first weekday.
    let weeks: [[HeatmapDay]]

    /// Every day, oldest first.
    var days: [HeatmapDay] { weeks.flatMap { $0 } }
    var workouts: Int { days.reduce(0) { $0 + $1.workouts.count } }
    var daysTrained: Int { days.filter(\.trained).count }
    var records: Int { days.reduce(0) { $0 + $1.records } }
    /// Days trained this week, the same count the weekly goal uses.
    var daysThisWeek: Int { weeks.last?.filter(\.trained).count ?? 0 }
    var today: HeatmapDay? { days.first(where: \.isToday) }
    /// The most recent day with a workout.
    var latestTrained: HeatmapDay? { days.last(where: \.trained) }

    /// "12 workouts · 3 days this week", under a "Last 5 weeks" label. This
    /// week counts days, like the weekly goal, so two workouts in a day
    /// never put the two out of step.
    var summary: String {
        if workouts == 0 { return "Finished workouts fill in their day" }
        let base = countLabel(workouts, "workout")
        return daysThisWeek == 0 ? base : "\(base) · \(countLabel(daysThisWeek, "day")) this week"
    }

    /// What VoiceOver reads for the whole grid.
    var spokenSummary: String {
        if workouts == 0 { return "Workout calendar, last \(weeks.count) weeks. No workouts yet." }
        var s = "Workout calendar, last \(weeks.count) weeks. \(countLabel(workouts, "workout")) on \(countLabel(daysTrained, "day"))"
        if records > 0 { s += ", \(countLabel(records, "record"))" }
        s += ". \(countLabel(daysThisWeek, "day")) this week."
        return s
    }

    /// The grid that ends with the week holding `now`.
    static func make(logs: [WorkoutLog], sets: [LoggedSet], calendar: Calendar, now: Date,
                     weeks span: Int = WorkoutHeatmap.weekCount) -> WorkoutHeatmap {
        let today = calendar.startOfDay(for: now)
        guard span > 0,
              let thisWeek = calendar.dateInterval(of: .weekOfYear, for: today)?.start,
              let first = calendar.date(byAdding: .weekOfYear, value: -(span - 1), to: thisWeek)
        else { return WorkoutHeatmap(weeks: []) }
        let byDay = workoutsByDay(logs: logs, sets: sets, calendar: calendar)
        var columns: [[HeatmapDay]] = []
        for w in 0..<span {
            var column: [HeatmapDay] = []
            for d in 0..<7 {
                guard let raw = calendar.date(byAdding: .day, value: w * 7 + d, to: first) else { continue }
                column.append(day(calendar.startOfDay(for: raw), today: today, byDay: byDay))
            }
            columns.append(column)
        }
        return WorkoutHeatmap(weeks: columns)
    }

    /// Every workout, by the local day it started on, earliest first, with
    /// its sets matched in by the workout's time.
    static func workoutsByDay(logs: [WorkoutLog], sets: [LoggedSet], calendar: Calendar) -> [Date: [CalendarWorkout]] {
        // Sets and their log share one timestamp; whole seconds absorb any
        // rounding from saving.
        let setsByWorkout = Dictionary(grouping: sets, by: { stamp($0.date) })
        var out: [Date: [CalendarWorkout]] = [:]
        for log in logs {
            let workout = CalendarWorkout(log: log, sets: setsByWorkout[stamp(log.date)] ?? [])
            out[calendar.startOfDay(for: log.date), default: []].append(workout)
        }
        return out.mapValues { list in list.sorted { $0.start < $1.start } }
    }

    static func day(_ date: Date, today: Date, byDay: [Date: [CalendarWorkout]]) -> HeatmapDay {
        let future = date > today
        return HeatmapDay(date: date, isToday: date == today, isFuture: future,
                          workouts: future ? [] : byDay[date] ?? [])
    }

    private static func stamp(_ d: Date) -> Int {
        Int(d.timeIntervalSinceReferenceDate.rounded())
    }
}

/// A month for the expanded calendar: its days in rows of seven, padded
/// with nil outside the month.
nonisolated struct CalendarMonth: Hashable, Sendable, Identifiable {
    /// The first of the month, local midnight.
    let start: Date
    /// Rows of seven in the calendar's week order; nil outside the month.
    let rows: [[HeatmapDay?]]

    var id: Date { start }
    var days: [HeatmapDay] { rows.flatMap { $0 }.compactMap { $0 } }
    /// Newest first.
    var workouts: [CalendarWorkout] { days.flatMap(\.workouts).sorted { $0.start > $1.start } }
    var records: Int { days.reduce(0) { $0 + $1.records } }

    /// "9 workouts · 2 records".
    var summary: String {
        let n = workouts.count
        if n == 0 { return "No workouts" }
        return records == 0 ? countLabel(n, "workout") : "\(countLabel(n, "workout")) · \(countLabel(records, "record"))"
    }

    /// Every month from the first workout's to the current one, newest
    /// first. Empty with no history.
    static func months(logs: [WorkoutLog], sets: [LoggedSet], calendar: Calendar, now: Date) -> [CalendarMonth] {
        let today = calendar.startOfDay(for: now)
        // A log dated after today (a clock set wrong) starts nothing.
        guard let earliest = logs.map(\.date).filter({ calendar.startOfDay(for: $0) <= today }).min(),
              let firstMonth = calendar.dateInterval(of: .month, for: earliest)?.start,
              let thisMonth = calendar.dateInterval(of: .month, for: today)?.start
        else { return [] }
        let byDay = WorkoutHeatmap.workoutsByDay(logs: logs, sets: sets, calendar: calendar)
        var out: [CalendarMonth] = []
        var start = thisMonth
        // Newest first; the cap only guards against a broken clock.
        while start >= firstMonth, out.count < 600 {
            out.append(month(start, today: today, calendar: calendar, byDay: byDay))
            guard let previous = calendar.date(byAdding: .month, value: -1, to: start) else { break }
            start = calendar.startOfDay(for: previous)
        }
        return out
    }

    static func month(_ start: Date, today: Date, calendar: Calendar, byDay: [Date: [CalendarWorkout]]) -> CalendarMonth {
        let length = calendar.range(of: .day, in: .month, for: start)?.count ?? 30
        let lead = (calendar.component(.weekday, from: start) - calendar.firstWeekday + 7) % 7
        var cells: [HeatmapDay?] = Array(repeating: nil, count: lead)
        for i in 0..<length {
            guard let raw = calendar.date(byAdding: .day, value: i, to: start) else { continue }
            cells.append(WorkoutHeatmap.day(calendar.startOfDay(for: raw), today: today, byDay: byDay))
        }
        while cells.count % 7 != 0 { cells.append(nil) }
        var rows: [[HeatmapDay?]] = []
        var i = 0
        while i < cells.count {
            rows.append(Array(cells[i..<(i + 7)]))
            i += 7
        }
        return CalendarMonth(start: start, rows: rows)
    }
}

/// "1 workout", "3 workouts".
nonisolated func countLabel(_ n: Int, _ noun: String) -> String {
    "\(n) \(n == 1 ? noun : noun + "s")"
}
