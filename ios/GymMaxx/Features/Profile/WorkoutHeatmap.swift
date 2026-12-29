import Foundation

// The workout calendar's data: the Profile heatmap (five weeks) and the
// expanded calendar (one grid per month), built from the workout log and
// the saved sets. Pure: no defaults, no clock, no UI, so tests hand it logs,
// a calendar and "now".
//
// A trained day is green, a shade deeper the more weight it moved against
// the busiest day on show (three shades, see `HeatmapDay.tier(peak:)`). A
// record that day adds a gold dot, never a different fill. A workout counts
// on the day it started.

/// One finished workout as the calendar shows it: the log entry, with its
/// saved sets matched in by the workout's time.
nonisolated struct CalendarWorkout: Hashable, Sendable, Identifiable {
    /// When it started: the day it counts on. Logs saved before 3 Dec 2026
    /// hold the finish time here instead.
    let start: Date
    /// When it was finished; nil in logs saved before 3 Dec 2026.
    let finished: Date?
    let pausedSeconds: TimeInterval?
    let volume: Int
    /// The lifts that set a record.
    let records: [String]
    /// The best set, like "Bench 215 × 5", when one was saved.
    let topSet: String?
    /// Lift names in the order they were done. Empty when no sets were
    /// saved for it (UI test runs never save sets).
    let lifts: [String]
    /// Each lift's sets in the order they were done, lifts in workout order.
    let liftSets: [LiftSets]
    /// Working sets ticked.
    let sets: Int
    /// The workout's saved name; nil in logs saved before names were kept.
    let name: String?

    var id: Date { start }

    init(start: Date, finished: Date? = nil, volume: Int = 0, records: [String] = [],
         topSet: String? = nil, lifts: [String] = [], liftSets: [LiftSets] = [],
         sets: Int = 0, name: String? = nil, pausedSeconds: TimeInterval? = nil) {
        self.start = start
        self.finished = finished
        self.pausedSeconds = pausedSeconds
        self.volume = volume
        self.records = records
        self.topSet = topSet
        self.lifts = lifts.isEmpty ? liftSets.map { $0.name } : lifts
        self.liftSets = liftSets
        self.sets = sets
        self.name = name
    }

    /// A log entry with the sets saved under the same workout time.
    init(log: WorkoutLog, sets: [LoggedSet]) {
        let groups = LiftSets.group(sets)
        self.init(start: log.date, finished: log.finished, volume: log.volume, records: log.records,
                  topSet: log.topSet, lifts: groups.map { $0.name }, liftSets: groups,
                  sets: sets.count, name: log.name, pausedSeconds: log.pausedSeconds)
    }

    /// Training time, when both times were saved and it looks like a real
    /// workout (a minute to six hours). Older logs have no start.
    var duration: TimeInterval? {
        guard let elapsed, elapsed >= 60 else { return nil }
        return elapsed
    }

    /// Training time without pauses, including sessions under a minute.
    /// Nil for older logs, or a clock that jumped (negative, or past six hours).
    var elapsed: TimeInterval? {
        guard let finished else { return nil }
        let pause = pausedSeconds ?? 0
        guard pause.isFinite, pause >= 0 else { return nil }
        let d = finished.timeIntervalSince(start) - pause
        return (d >= 0) && (d <= 6 * 3600) ? d : nil
    }

    /// "42 min", "1 h 5 min", "Under 1 min"; nil when it isn't known.
    var durationText: String? { elapsed.map { WorkoutText.duration($0) } }

    /// The names the app gives a workout nobody named. Saved as is, they
    /// say nothing about what was done.
    static let placeholderNames: Set<String> = ["your workout", "workout", "quick workout", "empty workout"]

    /// True when the title is made from the lifts, not a saved name.
    var isNamedByLifts: Bool {
        guard let name, !name.isEmpty else { return true }
        return CalendarWorkout.placeholderNames.contains(name.lowercased())
    }

    /// The saved name when there is a real one ("Push Day", "Bench Press
    /// day"). Otherwise named by its lifts: "Deadlift", "Bench Press &
    /// Back Squat", "Bench Press + 4 more", or "Workout" when no sets were
    /// saved.
    var title: String {
        if !isNamedByLifts, let name { return name }
        switch lifts.count {
        case 0: return "Workout"
        case 1: return lifts[0]
        case 2: return "\(lifts[0]) & \(lifts[1])"
        default: return "\(lifts[0]) + \(lifts.count - 1) more"
        }
    }

    /// True when a lift set a record in this workout: a set saved as one,
    /// or the lift in the log's record list.
    func isRecord(_ lift: String) -> Bool {
        let key = lift.lowercased()
        if records.contains(where: { $0.lowercased() == key }) { return true }
        return liftSets.first(where: { $0.id == key })?.sets.contains(where: { $0.record }) ?? false
    }

    /// The lifts that set a record, in workout order: those with sets
    /// first, then any the log names without saved sets.
    var recordLifts: [LiftSets] {
        var out = liftSets.filter { isRecord($0.name) }
        for name in records where !out.contains(where: { $0.id == name.lowercased() }) {
            out.append(LiftSets(name: name, sets: []))
        }
        return out
    }

    /// For each workout with a real name, the last earlier workout of the
    /// same name, keyed by start: what the battle strip compares with.
    /// Workouts named by their lifts, or with no volume, are never matched.
    static func lastTimes(_ all: [CalendarWorkout]) -> [Date: CalendarWorkout] {
        var out: [Date: CalendarWorkout] = [:]
        var latest: [String: CalendarWorkout] = [:]
        for w in all.sorted(by: { $0.start < $1.start }) {
            guard !w.isNamedByLifts, let name = w.name, w.volume > 0 else { continue }
            let key = name.lowercased()
            if let previous = latest[key] { out[w.start] = previous }
            latest[key] = w
        }
        return out
    }
}

/// One day on the calendar.
nonisolated struct HeatmapDay: Hashable, Sendable, Identifiable {
    /// Three looks, plus days still to come. How deep a trained day's green
    /// is comes from `tier(peak:)`.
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
    var lifts: Int { liftNames.count }
    var records: Int { workouts.reduce(0) { $0 + $1.records.count } }
    var hasRecord: Bool { records > 0 }
    var volume: Int { workouts.reduce(0) { $0 + $1.volume } }

    /// Different lifts across the day's workouts, in the order first done.
    var liftNames: [String] {
        var seen: Set<String> = []
        var out: [String] = []
        for name in workouts.flatMap({ $0.lifts }) where !seen.contains(name.lowercased()) {
            seen.insert(name.lowercased())
            out.append(name)
        }
        return out
    }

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

    /// How deep the green is, 1 to 3, by the day's volume against `peak`
    /// (the busiest day on show): up to a third is 1, up to two thirds 2,
    /// above that 3. 0 for a day not trained. With no volume to compare
    /// (nothing weighed, or no peak), a trained day sits in the middle.
    func tier(peak: Int) -> Int {
        guard trained else { return 0 }
        guard (peak > 0), (volume > 0) else { return 2 }
        let share = Double(volume) / Double(peak)
        if share > 2.0 / 3.0 { return 3 }
        if share > 1.0 / 3.0 { return 2 }
        return 1
    }

    /// "Bench Press + 4 more", or "2 workouts".
    var title: String {
        switch workouts.count {
        case 0:
            if isFuture { return "Still to come" }
            return isToday ? "Nothing logged yet" : "Rest day"
        case 1: return workouts[0].title
        default: return "\(workouts.count) workouts"
        }
    }

    /// The day's lifts, the first `showing` by name: "Bench Press, Back
    /// Squat + 3 more". Nil when no sets were saved.
    func liftLine(showing: Int) -> String? {
        let names = liftNames
        guard !names.isEmpty else { return nil }
        let shown = names.prefix(max(1, showing))
        let rest = names.count - shown.count
        let list = shown.joined(separator: ", ")
        return rest > 0 ? "\(list) + \(rest) more" : list
    }

    /// The lifts line belongs under the title unless the title already is
    /// the lifts (one workout named by them).
    var showsLiftLine: Bool {
        guard trained, !liftNames.isEmpty else { return false }
        return workouts.count > 1 || !workouts[0].isNamedByLifts
    }

    // MARK: The state band

    /// The day's state, which picks the band's colour: green trained, gold
    /// record, steel rest, neutral for today with nothing yet and days to come.
    nonisolated enum Band: Hashable, Sendable { case trained, record, rest, today, future }

    var band: Band {
        if isFuture { return .future }
        if trained { return hasRecord ? .record : .trained }
        return isToday ? .today : .rest
    }

    /// The band's title: "Trained", "New record", "Rest day", "Nothing
    /// yet", "Still to come".
    var bandTitle: String {
        switch band {
        case .trained: return "Trained"
        case .record: return recordLifts.count > 1 ? "New records" : "New record"
        case .rest: return "Rest day"
        case .today: return "Nothing yet"
        case .future: return "Still to come"
        }
    }

    /// Lifts that set a record across the day's workouts, each once.
    var recordLifts: [LiftSets] {
        var out: [LiftSets] = []
        for g in workouts.flatMap({ $0.recordLifts }) where !out.contains(where: { $0.id == g.id }) {
            out.append(g)
        }
        return out
    }

    /// A trained day's line: "Push Day · 16 sets · 21,300 lb · 48 min",
    /// or "2 workouts · 26 sets · …" for a busy day.
    func trainedLine(locale: Locale = .autoupdatingCurrent) -> String {
        guard trained else { return "" }
        var parts = [workouts.count > 1 ? countLabel(workouts.count, "workout") : workouts[0].title]
        if sets > 0 { parts.append(countLabel(sets, "set")) }
        if volume > 0 { parts.append("\(WorkoutText.number(Units.whole(volume), locale: locale)) \(Units.current.symbol)") }
        if let d = duration { parts.append(WorkoutText.duration(d)) }
        return parts.joined(separator: " · ")
    }

    /// A record day's line: the lift and its record set, "Bench Press ·
    /// 235 lb × 5", with "+ 1 more" when several lifts set one. `styles`
    /// says how each lift's weight reads, by lowercased name. Older logs
    /// with no saved sets fall back to the log's best set.
    func recordLine(styles: [String: SetStyle] = [:]) -> String {
        let lifts = recordLifts
        guard let first = lifts.first else { return "" }
        let summary = LiftSummary(first, style: styles[first.id] ?? .load, record: true)
        var line: String
        if let chosen = summary.recordSet ?? summary.top {
            line = "\(HomeLiftName.shown(first.name)) · \(summary.setText(chosen))"
        } else if let best = workouts.compactMap({ $0.topSet }).first {
            line = best
        } else {
            line = first.name
        }
        if lifts.count > 1 { line += " + \(lifts.count - 1) more" }
        return line
    }

    /// A rest day's line, against the weekly target: "3 of 4 days trained
    /// that week", or "this week" for the current one.
    static func restLine(weekDays: Int, target: Int, thisWeek: Bool) -> String {
        let when = thisWeek ? "this week" : "that week"
        return "\(weekDays) of \(target) days trained \(when)"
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
    /// The busiest day's volume, which the greens are graded against.
    var peakVolume: Int { days.map(\.volume).max() ?? 0 }
    /// Days with a record.
    var recordDays: Int { days.filter(\.hasRecord).count }

    /// The line under the card's count: "workouts · 3 days this week".
    var heroCaption: String {
        if workouts == 0 { return "Finished workouts fill in their day" }
        let noun = workouts == 1 ? "workout" : "workouts"
        return daysThisWeek == 0 ? noun : "\(noun) · \(countLabel(daysThisWeek, "day")) this week"
    }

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
    var workoutCount: Int { days.reduce(0) { $0 + $1.workouts.count } }
    var records: Int { days.reduce(0) { $0 + $1.records } }
    var sets: Int { days.reduce(0) { $0 + $1.sets } }
    var volume: Int { days.reduce(0) { $0 + $1.volume } }
    var daysTrained: Int { days.filter(\.trained).count }
    var peakVolume: Int { days.map(\.volume).max() ?? 0 }
    /// Days with a record.
    var recordDays: Int { days.filter(\.hasRecord).count }

    /// The line under the month's count: "workouts · 11 days trained".
    var heroCaption: String {
        if workoutCount == 0 { return "No workouts this month" }
        let noun = workoutCount == 1 ? "workout" : "workouts"
        return "\(noun) · \(countLabel(daysTrained, "day")) trained"
    }

    /// Days trained in the calendar week holding `day`, across every month
    /// given (a week can start in the month before).
    static func daysTrained(inWeekOf day: Date, months: [CalendarMonth], calendar: Calendar) -> Int {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: day) else { return 0 }
        var seen: Set<Date> = []
        for m in months {
            for d in m.days where d.trained && (d.date >= week.start) && (d.date < week.end) {
                seen.insert(d.date)
            }
        }
        return seen.count
    }

    /// "9 workouts · 2 records".
    var summary: String {
        let n = workoutCount
        if n == 0 { return "No workouts" }
        return records == 0 ? countLabel(n, "workout") : "\(countLabel(n, "workout")) · \(countLabel(records, "record"))"
    }

    /// The numbers under the month's grid: workouts, sets (left out when
    /// none were saved for workouts that happened), pounds lifted and
    /// records. Each is a short value over a label, so four always fit.
    func stats(locale: Locale = .autoupdatingCurrent) -> [MonthStat] {
        var out = [MonthStat(value: "\(workoutCount)", label: workoutCount == 1 ? "Workout" : "Workouts",
                             spoken: countLabel(workoutCount, "workout"))]
        if sets > 0 || workoutCount == 0 {
            out.append(MonthStat(value: "\(sets)", label: sets == 1 ? "Set" : "Sets", spoken: countLabel(sets, "set")))
        }
        out.append(MonthStat(value: WorkoutText.compact(Units.whole(volume), locale: locale), label: Units.current == .kg ? "Kg lifted" : "Lb lifted",
                             spoken: "\(WorkoutText.number(Units.whole(volume), locale: locale)) \(Units.current.spoken) lifted"))
        out.append(MonthStat(value: "\(records)", label: records == 1 ? "Record" : "Records",
                             spoken: countLabel(records, "record"), isRecord: records > 0))
        return out
    }

    /// The day to show when this month is opened: today when it's in the
    /// month, else the latest day trained. Nil for a month with neither.
    func defaultDay(today: Date) -> Date? {
        if days.contains(where: { $0.date == today }) { return today }
        return days.last(where: \.trained)?.date
    }

    /// The day the calendar opens on: the asked-for day when it's on the
    /// calendar, today when trained, else the latest day trained, else today.
    static func initialDay(focus: Date?, in months: [CalendarMonth], today: Date, calendar: Calendar) -> Date {
        let all = months.flatMap { $0.days }
        if let focus {
            let day = calendar.startOfDay(for: focus)
            if all.contains(where: { $0.date == day }) { return day }
        }
        if all.contains(where: { $0.date == today && $0.trained }) { return today }
        return all.last(where: { $0.trained && !$0.isFuture })?.date ?? today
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

    /// The months to page through, oldest first and the current month last.
    /// With no history it's the current month alone, so the calendar always
    /// has a grid to show.
    static func browsable(logs: [WorkoutLog], sets: [LoggedSet], calendar: Calendar, now: Date) -> [CalendarMonth] {
        let list = months(logs: logs, sets: sets, calendar: calendar, now: now)
        if !list.isEmpty { return Array(list.reversed()) }
        let today = calendar.startOfDay(for: now)
        guard let start = calendar.dateInterval(of: .month, for: today)?.start else { return [] }
        return [month(start, today: today, calendar: calendar, byDay: [:])]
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

/// One number under the month's grid: "31.0k" over "Lb lifted".
nonisolated struct MonthStat: Hashable, Sendable, Identifiable {
    let value: String
    let label: String
    /// What VoiceOver reads: "31,020 pounds lifted".
    let spoken: String
    /// Records draw their number in gold when there are any.
    var isRecord = false
    var id: String { label }
}

/// "1 workout", "3 workouts".
nonisolated func countLabel(_ n: Int, _ noun: String) -> String {
    "\(n) \(n == 1 ? noun : noun + "s")"
}
