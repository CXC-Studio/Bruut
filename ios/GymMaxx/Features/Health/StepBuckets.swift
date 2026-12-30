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
    /// The goal the day had. A zero without an exemption means the target is unknown.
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
    /// Empty slots preserve calendar spacing, but never become measured zeros.
    var hasReading = true
    var excused = false
    var id: Int { index }
}

/// One page of the chart.
nonisolated struct StepPeriod: Hashable, Sendable {
    let range: StepRange
    let interval: DateInterval
    let bars: [StepBar]
    /// Every step in the period so far.
    let total: Int
    /// Steps a day over the finished days counted, 0 with none: today would
    /// drag it down until midnight. On Day, steps an hour so far.
    let average: Int
    /// Days (hours on Day) that have happened and that Health has history for.
    let counted: Int
    /// Of those, how many met their goal (hours at the target on Day).
    let met: Int
    /// Where the dashed goal line goes, or nil for none.
    let goalLine: Int?
    /// The page holds now.
    let isCurrent: Bool

    /// Only measured days with a recorded target or explicit exemption.
    var goalDays = 0
    var excused = 0
    /// The finished days (hours so far on Day) the average is over.
    var averaged = 0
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
                       hours: [Int] = [], hourMask: Set<Int>? = nil, hourTarget: Int = 250, firstDay: Date? = nil,
                       now: Date, calendar cal: Calendar) -> StepPeriod {
        let span = interval(range, containing: date, calendar: cal)
        let first = firstDay.map { cal.startOfDay(for: $0) } ?? days.keys.min()
        var p: StepPeriod
        switch range {
        case .day:
            p = dayPeriod(span, hours: hours, hourMask: hourMask, target: hourTarget, now: now, cal: cal)
        case .week, .month:
            p = dailyPeriod(range, span, days: days, first: first, now: now, cal: cal)
        case .year:
            p = yearPeriod(span, days: days, first: first, now: now, cal: cal)
        }
        p = markBest(p)
        return p
    }

    private static func dayPeriod(_ span: DateInterval, hours: [Int], hourMask: Set<Int>?, target: Int, now: Date, cal: Calendar) -> StepPeriod {
        var bars: [StepBar] = []
        for h in 0..<24 {
            let start = cal.date(bySettingHour: h, minute: 0, second: 0, of: span.start) ?? span.start
            let end = h == 23 ? span.end : (cal.date(bySettingHour: h + 1, minute: 0, second: 0, of: span.start) ?? span.end)
            let future = start > now
            let measured = !future && hours.indices.contains(h) && (hourMask?.contains(h) ?? true)
                && cal.component(.hour, from: start) == h
            let steps = measured ? hours[h] : 0
            bars.append(StepBar(index: h, start: start, end: end, steps: steps, goal: target,
                                met: !future && (target > 0) && (steps >= target),
                                isCurrent: (start <= now) && (now < end), isFuture: future, hasReading: measured))
        }
        let past = bars.filter(\.hasReading)
        let total = past.map(\.steps).reduce(0, +)
        return StepPeriod(range: .day, interval: span, bars: bars, total: total,
                          average: past.isEmpty ? 0 : total / past.count, counted: past.count,
                          met: past.filter(\.met).count, goalLine: target > 0 ? target : nil,
                          isCurrent: span.start <= now && now < span.end, averaged: past.count)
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
                                met: !future && (v?.met ?? false), isCurrent: day == today, isFuture: future,
                                hasReading: !future && v != nil, excused: v?.excused == true))
            if !future, let first, day >= first, let v {
                counted.append(v)
            }
            day = next
            i += 1
        }
        let total = counted.map(\.steps).reduce(0, +)
        let current = span.start <= now && now < span.end
        let line = commonGoal(counted)
        let finished = counted.filter { $0.date < today }.map(\.steps)
        return StepPeriod(range: range, interval: span, bars: bars, total: total,
                          average: mean(finished) ?? 0, counted: counted.count,
                          met: counted.filter(\.met).count, goalLine: line, isCurrent: current,
                          goalDays: counted.filter { $0.goal > 0 || $0.excused }.count,
                          excused: counted.filter(\.excused).count, averaged: finished.count)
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
                if day <= today, let first, day >= first, let reading = days[day] {
                    counted.append(reading)
                }
                day = next
            }
            let sum = counted.map(\.steps).reduce(0, +)
            let goals = counted.filter { !$0.excused && $0.goal > 0 }.map(\.goal)
            // A month with only today in it has nothing finished to average.
            let avg = mean(counted.filter { $0.date < today }.map(\.steps)) ?? sum
            let goal = goals.isEmpty ? nil : goals.reduce(0, +) / goals.count
            let future = month.start > today
            bars.append(StepBar(index: m, start: month.start, end: month.end, steps: avg, goal: goal,
                                met: !goals.isEmpty && goals.count == counted.count && sum >= goals.reduce(0, +),
                                isCurrent: month.start <= now && now < month.end, isFuture: future,
                                hasReading: !counted.isEmpty))
            all += counted
            monthStart = month.end
        }
        let total = all.map(\.steps).reduce(0, +)
        let finished = all.filter { $0.date < today }.map(\.steps)
        return StepPeriod(range: .year, interval: span, bars: bars, total: total,
                          average: mean(finished) ?? 0, counted: all.count,
                          met: all.filter(\.met).count, goalLine: commonGoal(all), isCurrent: span.start <= now && now < span.end,
                          goalDays: all.filter { $0.goal > 0 || $0.excused }.count,
                          excused: all.filter(\.excused).count, averaged: finished.count)
    }

    private static func mean(_ steps: [Int]) -> Int? {
        steps.isEmpty ? nil : steps.reduce(0, +) / steps.count
    }

    /// A single line cannot describe different targets or unknown goals.
    private static func commonGoal(_ days: [StepDayValue]) -> Int? {
        guard let goal = days.first?.goal, goal > 0, days.allSatisfy({ !$0.excused && $0.goal == goal }) else { return nil }
        return goal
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
                          counted: p.counted, met: p.met, goalLine: p.goalLine, isCurrent: p.isCurrent,
                          goalDays: p.goalDays, excused: p.excused, averaged: p.averaged)
    }

    // MARK: Comparisons

    /// Steps a day more (or fewer) than the page before, or nil when either
    /// has no finished day. The week or month under way is measured against
    /// as many days of the one before, so a Tuesday never meets a full week.
    static func change(_ current: StepPeriod, from previous: StepPeriod) -> Int? {
        guard current.averaged > 0 else { return nil }
        var before = previous.averaged > 0 ? previous.average : nil
        if current.isCurrent, current.range == .week || current.range == .month,
           let today = current.bars.first(where: \.isCurrent)?.index {
            before = mean(previous.bars.filter { $0.index < today && $0.hasReading }.map(\.steps))
        }
        return before.map { current.average - $0 }
    }

    /// "1,200 more a day than last week by this point", or "fewer".
    static func changeWords(_ change: Int, _ period: StepPeriod) -> String {
        let name = period.range.rawValue.lowercased()
        let other = !period.isCurrent ? "the \(name) before" : period.range == .year ? "last year" : "last \(name) by this point"
        guard change != 0 else { return "same as \(other)" }
        return "\(abs(change).formatted()) \(change > 0 ? "more" : "fewer") a day than \(other)"
    }

    /// Days in a row that met their goal, ending today. Today counts once
    /// met; until then the run is still alive from yesterday.
    static func goalStreak(_ days: [Date: StepDayValue], today now: Date, calendar cal: Calendar,
                           exemptDates: Set<Date> = []) -> Int {
        let today = cal.startOfDay(for: now)
        var run = days[today]?.met == true || exemptDates.contains(today) ? 1 : 0
        var day = today
        while let back = cal.date(byAdding: .day, value: -1, to: day) {
            day = cal.startOfDay(for: back)
            guard days[day]?.met == true || exemptDates.contains(day) else { break }
            run += 1
        }
        return run
    }

    /// Ghost bars are means of observations for the same wall-clock hour.
    /// Do not include days with no sample for that hour. The drawing uses
    /// zero height when an hour lacks seven readings.
    static func usualDay(_ samples: [StepHourSample], now: Date, calendar cal: Calendar) -> [Int]? {
        let today = cal.startOfDay(for: now)
        guard let first = cal.date(byAdding: .day, value: -28, to: today) else { return nil }
        var hours = Array(repeating: [Date: Int](), count: 24)
        for s in samples where s.start >= first && s.start < today {
            let day = cal.startOfDay(for: s.start)
            let h = cal.component(.hour, from: s.start)
            guard hours.indices.contains(h) else { continue }
            hours[h][day, default: 0] += s.steps
        }
        guard hours.contains(where: { $0.count >= 7 }) else { return nil }
        return hours.map { $0.count < 7 ? 0 : $0.values.reduce(0, +) / $0.count }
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
        for s in samples {
            let day = cal.startOfDay(for: s.start)
            guard (day >= from), (day < today) else { continue }
            let h = cal.component(.hour, from: s.start)
            if h < hourNow {
                byNow[day, default: 0] += Double(s.steps)
            } else if h == hourNow && fraction > 0 {
                byNow[day, default: 0] += Double(s.steps) * fraction
            }
        }
        guard !byNow.isEmpty, byNow.count >= minDays else { return nil }
        let sum = byNow.values.reduce(0, +)
        return Int((sum / Double(byNow.count)).rounded())
    }
}
