import Foundation

// The Steps chart's arithmetic: bucketing steps by hour, day and month,
// averages, the period's best bar, goal-met flags, the goal streak and
// "your usual by now". Pure and nonisolated: it reads nothing from the
// phone, so it takes a calendar and a "now" and is tested with fixed ones.
//
// Every day is found with the calendar (`startOfDay`, adding a day), never
// by adding 86,400 seconds, so a 23- or 25-hour day around a clock change
// is still one day, and hours are bucketed by their wall-clock hour.

/// The chart's four ranges.
nonisolated enum StepRange: String, CaseIterable, Identifiable, Sendable {
    case day = "Day", week = "Week", month = "Month", year = "Year"
    var id: Self { self }

    /// The calendar unit one page of this range covers.
    var component: Calendar.Component {
        switch self {
        case .day: .day
        case .week: .weekOfYear
        case .month: .month
        case .year: .year
        }
    }
}

/// One day as the chart judges it.
nonisolated struct StepDayValue: Hashable, Sendable {
    /// The start of the day.
    let date: Date
    let steps: Int
    /// The goal the day had. 0 means paused (sick mode).
    let goal: Int
    /// A sick day or a save: it counts as met whatever the steps.
    var excused = false

    var met: Bool { excused || ((goal > 0) && (steps >= goal)) }
}

/// One hour's steps from Apple Health, keyed by the hour's start.
nonisolated struct StepHourSample: Hashable, Sendable {
    let start: Date
    let steps: Int
}

/// One bar: an hour (Day), a day (Week, Month) or a month (Year).
nonisolated struct StepBar: Identifiable, Hashable, Sendable {
    let index: Int
    let start: Date
    let end: Date
    /// The hour's or the day's steps; on Year, the month's average a day.
    let steps: Int
    /// The goal the bar is judged against: the day's goal, the month's
    /// average goal, the hourly target on Day. Nil when there's none.
    let goal: Int?
    let met: Bool
    /// This hour, today or this month.
    let isCurrent: Bool
    /// Not here yet: drawn empty and skipped by the scrub.
    let isFuture: Bool
    /// The period's highest bar (one only, the first if tied).
    var isBest = false
    var id: Int { index }
}

/// One page of the chart.
nonisolated struct StepPeriod: Hashable, Sendable {
    let range: StepRange
    let interval: DateInterval
    let bars: [StepBar]
    /// Every step in the period so far.
    let total: Int
    /// Steps a day over the days counted; on Day, steps an hour so far.
    let average: Int
    /// Days (hours on Day) that have happened and that Health has history for.
    let counted: Int
    /// Of those, how many met their goal (hours at the target on Day).
    let met: Int
    /// Where the dashed goal line goes, or nil for none.
    let goalLine: Int?
    /// The page holds now.
    let isCurrent: Bool

    var best: StepBar? { bars.first { $0.isBest } }
    /// The last bar that has happened, where a scrub stops.
    var lastIndex: Int? { bars.last { !$0.isFuture }?.index }
}

nonisolated enum StepBuckets {
    // MARK: Pages

    /// The page of `range` holding `date`: that day, week, month or year.
    static func interval(_ range: StepRange, containing date: Date, calendar cal: Calendar) -> DateInterval {
        if let span = cal.dateInterval(of: range.component, for: date) { return span }
        let start = cal.startOfDay(for: date)
        return DateInterval(start: start, end: cal.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86_400))
    }

    /// `date` moved by `pages` pages of `range`.
    static func shift(_ date: Date, _ range: StepRange, by pages: Int, calendar cal: Calendar) -> Date {
        cal.date(byAdding: range.component, value: pages, to: date) ?? date
    }

    /// The day after `day`'s start, found with the calendar.
    private static func nextDay(_ day: Date, _ cal: Calendar) -> Date? {
        cal.date(byAdding: .day, value: 1, to: day).map { cal.startOfDay(for: $0) }
    }

    // MARK: Hours

    /// One day's hour samples in 24 wall-clock buckets, midnight first. The
    /// hour repeated when clocks go back adds into one bar; the hour skipped
    /// when they go forward stays empty.
    static func hours(_ samples: [StepHourSample], on day: Date, calendar cal: Calendar) -> [Int] {
        var out = Array(repeating: 0, count: 24)
        let start = cal.startOfDay(for: day)
        for s in samples where cal.isDate(s.start, inSameDayAs: start) {
            let h = cal.component(.hour, from: s.start)
            if (h >= 0) && (h < 24) { out[h] += s.steps }
        }
        return out
    }

    // MARK: A period

    /// The bars and totals for the page of `range` holding `date`.
    /// - Parameters:
    ///   - days: every day Health has, keyed by the start of the day.
    ///   - hours: the day's 24 hours, for `.day`.
    ///   - hourTarget: the hourly nudge, the line and the green on `.day`.
    ///   - firstDay: the first day with history. Days before it aren't
    ///     counted in averages. Nil works it out from `days`.
    static func period(_ range: StepRange, containing date: Date, days: [Date: StepDayValue],
                       hours: [Int] = [], hourTarget: Int = 250, firstDay: Date? = nil,
                       now: Date, calendar cal: Calendar) -> StepPeriod {
        let span = interval(range, containing: date, calendar: cal)
        let first = firstDay.map { cal.startOfDay(for: $0) } ?? days.keys.min()
        var p: StepPeriod
        switch range {
        case .day:
            p = dayPeriod(span, hours: hours, target: hourTarget, now: now, cal: cal)
        case .week, .month:
            p = dailyPeriod(range, span, days: days, first: first, now: now, cal: cal)
        case .year:
            p = yearPeriod(span, days: days, first: first, now: now, cal: cal)
        }
        p = markBest(p)
        return p
    }

    private static func dayPeriod(_ span: DateInterval, hours: [Int], target: Int, now: Date, cal: Calendar) -> StepPeriod {
        var bars: [StepBar] = []
        for h in 0..<24 {
            let start = cal.date(bySettingHour: h, minute: 0, second: 0, of: span.start) ?? span.start
            let end = h == 23 ? span.end : (cal.date(bySettingHour: h + 1, minute: 0, second: 0, of: span.start) ?? span.end)
            let future = start > now
            let steps = (!future && hours.indices.contains(h)) ? hours[h] : 0
            bars.append(StepBar(index: h, start: start, end: end, steps: steps, goal: target,
                                met: !future && (target > 0) && (steps >= target),
                                isCurrent: (start <= now) && (now < end), isFuture: future))
        }
        let past = bars.filter { !$0.isFuture }
        let total = past.map(\.steps).reduce(0, +)
        return StepPeriod(range: .day, interval: span, bars: bars, total: total,
                          average: past.isEmpty ? 0 : total / past.count, counted: past.count,
                          met: past.filter(\.met).count, goalLine: target > 0 ? target : nil,
                          isCurrent: span.contains(now))
    }

    private static func dailyPeriod(_ range: StepRange, _ span: DateInterval, days: [Date: StepDayValue], first: Date?,
                                    now: Date, cal: Calendar) -> StepPeriod {
        let today = cal.startOfDay(for: now)
        var bars: [StepBar] = []
        var counted: [StepDayValue] = []
        var day = cal.startOfDay(for: span.start)
        var i = 0
        while day < span.end {
            guard let next = nextDay(day, cal), (next > day) else { break }
            let v = days[day]
            let future = day > today
            let steps = future ? 0 : (v?.steps ?? 0)
            bars.append(StepBar(index: i, start: day, end: next, steps: steps, goal: v?.goal,
                                met: !future && (v?.met ?? false), isCurrent: day == today, isFuture: future))
            if !future, let first, (day >= first) {
                counted.append(v ?? StepDayValue(date: day, steps: 0, goal: 0))
            }
            day = next
            i += 1
        }
        let total = counted.map(\.steps).reduce(0, +)
        let current = span.contains(now)
        // This week's or month's line is today's goal; a past page's is the
        // goal most of its days had.
        var line = commonGoal(counted)
        if current, let g = days[today]?.goal, (g > 0) { line = g }
        return StepPeriod(range: range, interval: span, bars: bars, total: total,
                          average: counted.isEmpty ? 0 : total / counted.count, counted: counted.count,
                          met: counted.filter(\.met).count, goalLine: line, isCurrent: current)
    }

    private static func yearPeriod(_ span: DateInterval, days: [Date: StepDayValue], first: Date?,
                                   now: Date, cal: Calendar) -> StepPeriod {
        let today = cal.startOfDay(for: now)
        var bars: [StepBar] = []
        var all: [StepDayValue] = []
        var monthStart = span.start
        for m in 0..<12 {
            guard let month = cal.dateInterval(of: .month, for: monthStart) else { break }
            var counted: [StepDayValue] = []
            var day = cal.startOfDay(for: month.start)
            while day < month.end {
                guard let next = nextDay(day, cal), (next > day) else { break }
                if (day <= today), let first, (day >= first) {
                    counted.append(days[day] ?? StepDayValue(date: day, steps: 0, goal: 0))
                }
                day = next
            }
            let sum = counted.map(\.steps).reduce(0, +)
            let goals = counted.map(\.goal).filter { $0 > 0 }
            let avg = counted.isEmpty ? 0 : sum / counted.count
            let goal = goals.isEmpty ? nil : goals.reduce(0, +) / goals.count
            let future = month.start > today
            bars.append(StepBar(index: m, start: month.start, end: month.end, steps: avg, goal: goal,
                                met: !counted.isEmpty && ((goal ?? 0) > 0) && (avg >= (goal ?? 0)),
                                isCurrent: month.contains(now), isFuture: future))
            all += counted
            monthStart = month.end
        }
        let total = all.map(\.steps).reduce(0, +)
        return StepPeriod(range: .year, interval: span, bars: bars, total: total,
                          average: all.isEmpty ? 0 : total / all.count, counted: all.count,
                          met: all.filter(\.met).count, goalLine: commonGoal(all), isCurrent: span.contains(now))
    }

    /// The goal most days in the list had, so one changed day doesn't move the line.
    private static func commonGoal(_ days: [StepDayValue]) -> Int? {
        var counts: [Int: Int] = [:]
        for d in days where d.goal > 0 { counts[d.goal, default: 0] += 1 }
        return counts.max { a, b in a.value == b.value ? a.key < b.key : a.value < b.value }?.key
    }

    /// Flags the highest bar that has steps.
    private static func markBest(_ p: StepPeriod) -> StepPeriod {
        var bars = p.bars
        var top: Int?
        for b in bars where !b.isFuture && b.steps > 0 {
            if top == nil || b.steps > bars[top ?? 0].steps { top = b.index }
        }
        if let top, bars.indices.contains(top) { bars[top].isBest = true }
        return StepPeriod(range: p.range, interval: p.interval, bars: bars, total: p.total, average: p.average,
                          counted: p.counted, met: p.met, goalLine: p.goalLine, isCurrent: p.isCurrent)
    }

    // MARK: Comparisons

    /// The change in steps a day against the page before, in whole percent,
    /// or nil when either page has nothing to compare.
    static func change(_ current: StepPeriod, from previous: StepPeriod) -> Int? {
        guard (current.counted > 0), (previous.counted > 0), (previous.average > 0) else { return nil }
        return Int((Double(current.average - previous.average) / Double(previous.average) * 100).rounded())
    }

    /// Days in a row that met their goal, ending today. Today counts once
    /// met; until then the run is still alive from yesterday.
    static func goalStreak(_ days: [Date: StepDayValue], today now: Date, calendar cal: Calendar) -> Int {
        let today = cal.startOfDay(for: now)
        var run = days[today]?.met == true ? 1 : 0
        var day = today
        while let back = cal.date(byAdding: .day, value: -1, to: day) {
            day = cal.startOfDay(for: back)
            guard days[day]?.met == true else { break }
            run += 1
        }
        return run
    }

    /// Your usual steps by this time of day: over the last `window` days
    /// before today that have any steps, the mean of each day's steps from
    /// midnight to the same clock time (the current hour taken pro rata).
    /// Nil with fewer than `minDays` such days.
    static func usualByNow(_ samples: [StepHourSample], now: Date, window: Int = 28, minDays: Int = 7,
                           calendar cal: Calendar) -> Int? {
        let today = cal.startOfDay(for: now)
        guard let from = cal.date(byAdding: .day, value: -window, to: today) else { return nil }
        let hourNow = cal.component(.hour, from: now)
        let fraction = Double(cal.component(.minute, from: now)) / 60
        var byNow: [Date: Double] = [:]
        var whole: [Date: Int] = [:]
        for s in samples {
            let day = cal.startOfDay(for: s.start)
            guard (day >= from), (day < today) else { continue }
            whole[day, default: 0] += s.steps
            let h = cal.component(.hour, from: s.start)
            if h < hourNow {
                byNow[day, default: 0] += Double(s.steps)
            } else if h == hourNow {
                byNow[day, default: 0] += Double(s.steps) * fraction
            }
        }
        let active = whole.filter { $0.value > 0 }.map(\.key)
        guard active.count >= minDays else { return nil }
        let sum = active.map { byNow[$0] ?? 0 }.reduce(0, +)
        return Int((sum / Double(active.count)).rounded())
    }
}
