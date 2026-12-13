import Foundation

// The Bento tab's words and pictures (design/bruut-ahead/DESIGN.md,
// "Progress: C, the Bento tab"), worked out from the log and the app's own
// rules. Pure: the log, the plates, the badges and the moment are handed
// in, so tests give them their own. Each tile has a quiet state for a
// young log: it says what is true in the same type, never a made-up
// number or a lone zero.

/// A line of words in runs: plain (the line's grey or white), bold white,
/// gold (records) or green (up, on target).
nonisolated struct ProgressWords: Equatable, Sendable {
    nonisolated enum Ink: Equatable, Sendable { case plain, bold, gold, green }
    nonisolated struct Run: Equatable, Sendable {
        let text: String
        let ink: Ink

        static func plain(_ t: String) -> Run { Run(text: t, ink: .plain) }
        static func bold(_ t: String) -> Run { Run(text: t, ink: .bold) }
        static func gold(_ t: String) -> Run { Run(text: t, ink: .gold) }
        static func green(_ t: String) -> Run { Run(text: t, ink: .green) }
    }

    let runs: [Run]

    init(_ runs: [Run]) { self.runs = runs }

    /// The words without their inks, for VoiceOver and tests.
    var string: String { runs.map(\.text).joined() }
    var isEmpty: Bool { runs.isEmpty }
}

/// The streak hero: the big numeral, its noun and state, and the two lines
/// on the right.
nonisolated struct ProgressHeroWords: Equatable, Sendable {
    let number: String
    let noun: String
    let state: String
    /// The green disc before the state.
    let tick: Bool
    let first: ProgressWords
    let second: ProgressWords
}

/// One square of the calendar's window.
nonisolated struct CalendarCell: Equatable, Sendable, Identifiable {
    nonisolated enum Kind: Equatable, Sendable {
        case trained, record, rest
        /// Still to come and the program trains that weekday.
        case planned
        /// Still to come, nothing planned.
        case future
    }
    let date: Date
    let kind: Kind
    let isToday: Bool
    var id: Date { date }
    var counts: Bool { kind == .trained || kind == .record }
}

/// The weeks the calendar tile (and the Calendar page's grid) draws, Monday
/// first, oldest week first, with the count of what it draws.
nonisolated struct CalendarWindow: Equatable, Sendable {
    let weeks: [[CalendarCell]]
    /// The green and gold squares drawn: always what the picture shows.
    let count: Int
    /// "in 5 weeks", "in 2 weeks", "this week"; empty when the count is 0.
    let span: String
    /// Said in place of the count when it is 0.
    let quiet: String
    /// Weeks back the span covers (1 to the window's weeks).
    let spanWeeks: Int
}

/// The Records tile.
nonisolated struct RecordsTileWords: Equatable, Sendable {
    let count: Int
    /// "NEWEST · DEC 4"; empty with no record.
    let caps: String
    /// "140", and " × 8 · seated OHP".
    let weight: String
    let tail: String
    var quiet: Bool { count == 0 }
}

/// The Badges tile.
nonisolated struct BadgesTileWords: Equatable, Sendable {
    let earned: Int
    let total: Int
    /// The newest earned badge's id; nil when none is earned.
    let medal: String?
    var quiet: Bool { earned == 0 }
    /// Earned of all, for the ring.
    var fraction: Double { total > 0 ? Double(earned) / Double(total) : 0 }
}

/// This month so far.
nonisolated struct MonthSoFarWords: Equatable, Sendable {
    let month: String
    let workouts: Int
    let line: ProgressWords
}

/// One main lift's cell on the maxes tile.
nonisolated struct MaxCellWords: Equatable, Sendable {
    nonisolated enum Change: Equatable, Sendable {
        case up(Int)
        case held
        /// One session: nothing to compare yet.
        case first
        /// Never logged.
        case missing
    }
    let value: String?
    let change: Change
    /// Draw the 90-day line.
    let line: Bool
}

nonisolated enum ProgressTileRules {
    // MARK: The hero

    /// - Parameters:
    ///   - streak: weeks on target, this week counted once it is hit.
    ///   - done: days trained this week; `target` this week's target.
    ///   - workouts: every workout logged so far.
    ///   - todayPending: today is a training day still to do.
    ///   - todayName: today's workout's short name ("Pull").
    ///   - daysLeft: days left in the week, today included (1 on Sunday).
    static func hero(streak: Int, done: Int, target: Int, workouts: Int, todayPending: Bool,
                     todayName: String, daysLeft: Int) -> ProgressHeroWords {
        let goal = max(1, target)
        if workouts == 0 {
            return ProgressHeroWords(number: "\(goal)", noun: "a week", state: "your target", tick: false,
                                     first: ProgressWords([.plain("Your first workout")]),
                                     second: ProgressWords([.plain("starts the streak")]))
        }
        let left = max(0, goal - done)
        if streak == 0 {
            // The week before the streak: this week is the hero.
            let second: ProgressWords
            if left == 0 {
                second = ProgressWords([.plain("This week is on target")])
            } else if todayPending, left == 1 {
                second = ProgressWords([.plain("\(todayName) today starts the streak")])
            } else if todayPending {
                second = ProgressWords([.plain("\(todayName) today, \(left - 1) more by Sunday")])
            } else {
                second = ProgressWords([.plain(more(left, daysLeft: daysLeft) + " starts the streak")])
            }
            return ProgressHeroWords(number: "\(min(done, goal))", noun: "of \(goal)", state: "this week", tick: false,
                                     first: ProgressWords([.bold("\(left)"), .plain(left == 1 ? " workout to go" : " workouts to go")]),
                                     second: second)
        }
        let first = ProgressWords([.bold("\(min(done, goal)) of \(goal)"), .plain(" this week")])
        let second: ProgressWords
        if left == 0 {
            second = ProgressWords([.plain("This week is on target")])
        } else if todayPending, left == 1 {
            second = ProgressWords([.plain("\(todayName) today makes it \(streak + 1)")])
        } else if todayPending {
            second = ProgressWords([.plain("\(todayName) today, \(left - 1) more by Sunday")])
        } else if left > daysLeft {
            second = ProgressWords([.plain("\(left) to go, \(daysLeft) \(daysLeft == 1 ? "day" : "days") left")])
        } else {
            second = ProgressWords([.plain(more(left, daysLeft: daysLeft) + " makes it \(streak + 1)")])
        }
        return ProgressHeroWords(number: "\(streak)", noun: streak == 1 ? "week" : "weeks", state: "on target", tick: true,
                                 first: first, second: second)
    }

    /// "1 more by Sunday", "1 more today" on the week's last day.
    private static func more(_ left: Int, daysLeft: Int) -> String {
        daysLeft <= 1 ? "\(left) more today" : "\(left) more by Sunday"
    }

    // MARK: The calendar's window

    /// `weeksBack` weeks ending with this one, then `weeksAhead` weeks.
    /// - Parameters:
    ///   - trained: the days trained (any time in the day).
    ///   - records: the days a record was set.
    ///   - planned: the weekdays the program trains, 0 for Monday.
    ///   - first: the first workout, for the span of a young log.
    ///   - shift: weeks earlier than this one the window ends (the
    ///     Calendar page's swipe back).
    static func window(trained: [Date], records: [Date], planned: Set<Int>, first: Date?, today: Date,
                       weeksBack: Int = 5, weeksAhead: Int = 0, shift: Int = 0, calendar cal: Calendar) -> CalendarWindow {
        let day0 = cal.startOfDay(for: today)
        let trainedDays = Set(trained.map { cal.startOfDay(for: $0) })
        let recordDays = Set(records.map { cal.startOfDay(for: $0) })
        guard let nowWeek = cal.dateInterval(of: .weekOfYear, for: day0)?.start,
              let thisWeek = cal.date(byAdding: .day, value: -7 * max(0, shift), to: nowWeek),
              let start = cal.date(byAdding: .day, value: -7 * (max(1, weeksBack) - 1), to: thisWeek) else {
            return CalendarWindow(weeks: [], count: 0, span: "", quiet: "", spanWeeks: 0)
        }
        var weeks: [[CalendarCell]] = []
        for w in 0..<(max(1, weeksBack) + max(0, weeksAhead)) {
            var row: [CalendarCell] = []
            for d in 0..<7 {
                guard let date = cal.date(byAdding: .day, value: w * 7 + d, to: start) else { continue }
                let kind: CalendarCell.Kind
                if date > day0 {
                    kind = planned.contains(d) ? .planned : .future
                } else if recordDays.contains(date) {
                    kind = .record
                } else if trainedDays.contains(date) {
                    kind = .trained
                } else if date == day0, planned.contains(d) {
                    kind = .planned
                } else {
                    kind = .rest
                }
                row.append(CalendarCell(date: date, kind: kind, isToday: date == day0))
            }
            weeks.append(row)
        }
        let count = weeks.prefix(max(1, weeksBack)).flatMap { $0 }.filter(\.counts).count
        // A log younger than the window: the span is the weeks since its first.
        var spanWeeks = max(1, weeksBack)
        if let first, let firstWeek = cal.dateInterval(of: .weekOfYear, for: first)?.start, firstWeek > start {
            let days = cal.dateComponents([.day], from: firstWeek, to: thisWeek).day ?? 0
            spanWeeks = min(max(1, weeksBack), days / 7 + 1)
        }
        let span = count == 0 ? "" : (spanWeeks == 1 ? "this week" : "in \(spanWeeks) weeks")
        let quiet = first == nil ? "Your first lands here" : "None in \(spanWeeks) \(spanWeeks == 1 ? "week" : "weeks")"
        return CalendarWindow(weeks: weeks, count: count, span: span, quiet: count == 0 ? quiet : "", spanWeeks: spanWeeks)
    }

    // MARK: Records

    /// "seated OHP", "bench press", "incline DB press": a lift's name in a
    /// line, its short forms kept.
    static func liftInLine(_ name: String) -> String {
        name.split(separator: " ").map { word -> String in
            let w = String(word)
            let letters = w.filter(\.isLetter)
            return (!letters.isEmpty && letters == letters.uppercased() && letters.count > 1) ? w : w.lowercased()
        }.joined(separator: " ")
    }

    /// "TODAY", "YESTERDAY" or "DEC 4": a record's day, in caps. Today only
    /// when the record was saved today, so never before today's workout.
    static func dayCaps(_ date: Date, now: Date, calendar cal: Calendar) -> String {
        if cal.isDate(date, inSameDayAs: now), date <= now { return "TODAY" }
        if let y = cal.date(byAdding: .day, value: -1, to: now), cal.isDate(date, inSameDayAs: y) { return "YESTERDAY" }
        return "\(monthCaps(date, calendar: cal)) \(cal.component(.day, from: date))"
    }

    /// "DEC": a month in caps, as the calendar tags its first square.
    static func monthCaps(_ date: Date, calendar cal: Calendar) -> String {
        let months = ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"]
        return months[max(0, min(11, cal.component(.month, from: date) - 1))]
    }

    /// - Parameter newest: the newest plate: its day, weight and set text
    ///   ("140 × 8") and lift. Plates set after `now` are left out.
    static func records(plates: [(date: Date, weight: Int, setText: String, lift: String)], now: Date,
                        calendar cal: Calendar) -> RecordsTileWords {
        let shown = plates.filter { $0.date <= now }
        guard let newest = shown.max(by: { $0.date < $1.date }) else {
            return RecordsTileWords(count: 0, caps: "", weight: "", tail: "")
        }
        // "140 × 8" → "140" and " × 8 · seated OHP"; a set without a
        // weight up front ("12 reps") is all tail.
        let text = newest.setText
        let head = text.prefix { $0.isNumber || $0 == "+" || $0 == "." }
        let weight = head.isEmpty ? "" : String(head)
        let rest = String(text.dropFirst(head.count))
        return RecordsTileWords(count: shown.count, caps: "NEWEST · \(dayCaps(newest.date, now: now, calendar: cal))",
                                weight: weight, tail: "\(rest) · \(liftInLine(newest.lift))")
    }

    // MARK: Badges

    /// Every badge, lift badges and step awards, as the Badges page counts
    /// them. The medal is the newest one earned, never one still to come.
    static func badges(_ all: [BadgeInfo], now: Date) -> BadgesTileWords {
        let earned = all.filter { !$0.locked && ($0.earnedOn ?? .distantPast) <= now }
        let newest = earned.enumerated().max { a, b in
            let da = a.element.earnedOn ?? .distantPast, db = b.element.earnedOn ?? .distantPast
            return da == db ? a.offset < b.offset : da < db
        }?.element
        return BadgesTileWords(earned: earned.count, total: all.count, medal: newest?.id)
    }

    // MARK: This month so far

    static func monthSoFar(logs: [WorkoutLog], recordDates: [Date], now: Date, calendar cal: Calendar) -> MonthSoFarWords {
        let month = cal.dateInterval(of: .month, for: now)
        let name = now.formatted(Date.FormatStyle(calendar: cal, timeZone: cal.timeZone).month(.wide))
        guard let month else { return MonthSoFarWords(month: name, workouts: 0, line: ProgressWords([])) }
        let mine = logs.filter { month.contains($0.date) && $0.date <= now }
        let records = recordDates.filter { month.contains($0) && $0 <= now }.count
        guard !mine.isEmpty else {
            return MonthSoFarWords(month: name, workouts: 0, line: ProgressWords([.plain("No workouts yet this month.")]))
        }
        let volume = mine.reduce(0) { $0 + max(0, $1.volume) }
        var runs: [ProgressWords.Run] = [.bold("\(mine.count)"), .plain(mine.count == 1 ? " workout" : " workouts")]
        if volume > 0 { runs += [.plain(" · "), .bold(shortPounds(Units.whole(volume))), .plain(" \(Units.current.symbol)")] }
        if records > 0 { runs += [.plain(" · "), .gold("\(records)"), .plain(records == 1 ? " record" : " records")] }
        return MonthSoFarWords(month: name, workouts: mine.count, line: ProgressWords(runs))
    }

    /// "52k", "1.2M", "940": pounds short enough for a line.
    static func shortPounds(_ n: Int) -> String {
        if n < 1_000 { return "\(n)" }
        if n < 1_000_000 { return "\(Int((Double(n) / 1_000).rounded()))k" }
        let m = (Double(n) / 100_000).rounded() / 10
        return m == m.rounded() ? "\(Int(m))M" : "\(m)M"
    }

    // MARK: A max

    /// - Parameters:
    ///   - value: the estimate now, nil when the lift was never logged.
    ///   - gain: its rise over 90 days (or since the first workout).
    ///   - sessions: the workouts it was in, up to now.
    static func maxCell(value: Int?, gain: Int?, sessions: Int, points: Int) -> MaxCellWords {
        guard let value else { return MaxCellWords(value: nil, change: .missing, line: false) }
        let change: MaxCellWords.Change
        if sessions <= 1 {
            change = .first
        } else if let gain, gain > 0 {
            change = .up(gain)
        } else {
            change = .held
        }
        return MaxCellWords(value: "\(value)", change: change, line: sessions > 1 && points > 1)
    }

    // MARK: The stats row

    /// "57 workouts · 13 records · ▲7% stronger": each only when it has
    /// something to say. Empty on day one.
    static func stats(workouts: Int, records: Int, stronger: Int?) -> [(value: String, word: String, gold: Bool)] {
        var out: [(value: String, word: String, gold: Bool)] = []
        if workouts > 0 { out.append(("\(workouts)", workouts == 1 ? "workout" : "workouts", false)) }
        if records > 0 { out.append(("\(records)", records == 1 ? "record" : "records", true)) }
        if let s = stronger, s > 0 { out.append(("▲\(s)%", "est. bests", false)) }
        return out
    }

    // MARK: Year in Iron

    /// The tile's line under the year. `december`: it's December now, so
    /// a year with nothing logged yet can still open this month.
    static func yearLine(_ status: YearInIronStatus, december: Bool = false) -> String {
        switch status {
        case .ready: "Your year, page by page. It's ready."
        case .waiting(_, _, let needed): "Your year, page by page. \(needed) more \(needed == 1 ? "workout opens" : "workouts open") it."
        case .nextYear: "Your year, page by page. Opens next December."
        // YearInIron.minimumWorkouts: 8 in the year, none in yet.
        case .hidden where december: "Your year, page by page. 8 workouts this month open it."
        case .hidden: "Your year, page by page. Opens in December."
        }
    }
}
