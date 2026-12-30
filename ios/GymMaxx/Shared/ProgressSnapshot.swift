import Foundation

// What the round-2 widgets draw beyond the Today, heatmap and water
// snapshots: the workout under way (workout track, plate load, rest), the
// record board, the battle against last time, the next record, the week at
// a glance, week rings and the month, and today's steps. The app writes
// them to the App Group (HomeWidgets in App/AppIntentsWidgetSync.swift and
// WorkoutLiveActivity); the widget extension reads them. Pure value types
// and rules only, compiled into both targets and tested in the app's tests.

// MARK: - The workout under way

/// The Live Activity's state, saved for Home Screen and StandBy widgets
/// too: the same numbers, so the two never disagree. Nil (removed) when no
/// workout is running.
nonisolated struct SessionSnapshot: Codable, Hashable, Sendable {
    static let key = "sessionSnapshot"
    static let widgetKind = "session"
    static let smallKind = "session-small"

    /// Reject unversioned live previews on upgrade without touching saved sessions.
    var previewVersion: Int = 9
    var name: String
    var start: Date
    var state: WorkoutActivityAttributes.ContentState
    /// When it was written, for "as of" once it's old.
    var updated: Date
    /// Each lift's three letters, in workout order (WidgetText.code).
    var codes: [String]? = nil

    static func load() -> SessionSnapshot? { AppGroupStore.load(SessionSnapshot.self, key: key) }
    func save() { AppGroupStore.save(self, key: Self.key) }
    static func clear() { AppGroupStore.defaults?.removeObject(forKey: key) }

    /// A finished or very old workout isn't shown as under way.
    func isLive(at now: Date) -> Bool {
        previewVersion == 9 && start <= updated && updated <= now && state.phase != .finished && state.total > 0
            && now.timeIntervalSince(updated) < Self.liveInterval
    }

    /// Today and Progress stop offering an old session at the same instant.
    static let liveInterval: TimeInterval = 3 * 3600
    var expires: Date { updated.addingTimeInterval(Self.liveInterval) }

    /// Evaluate a future timeline entry against its own date. Never promote an
    /// active-session preview to the next prescription after the session ends.
    static func entry(at date: Date, today: TodaySnapshot?, widget: WidgetSnapshot,
                      session: SessionSnapshot?, calendar: Calendar = .autoupdatingCurrent)
        -> (plan: TodaySnapshot?, summary: WidgetSnapshot, live: SessionSnapshot?) {
        let live = session.flatMap { $0.isLive(at: date) ? $0 : nil }
        let summary = widget.current(on: date, calendar: calendar)
        let plan = today?.on(date, calendar: calendar).flatMap { $0.activeStart == live?.start ? $0 : nil }
        // The streak and the week don't end with the session.
        return (plan, summary.activeStart == live?.start ? summary : summary.withoutPlan, live)
    }

    /// For the widget gallery only.
    static func sample(now: Date) -> SessionSnapshot {
        let s = WorkoutActivityAttributes.ContentState(
            phase: .ready, lift: "Overhead Press", set: 2, of: 3, load: "135 × 6", restStarts: nil, restEnds: nil,
            record: nil, done: 8, total: 18, liftDone: 1, glyph: LiftGlyph.barbell, track: "dddd|ddd|dco|ooo|ooo|oo",
            plates: [45])
        return SessionSnapshot(name: "Push Day", start: now.addingTimeInterval(-24 * 60), state: s, updated: now,
                               codes: ["BEN", "INC", "OHP", "DIP", "LAT", "PSH"])
    }
}

// MARK: - Progress

nonisolated struct ProgressSnapshot: Codable, Hashable, Sendable {
    static let key = "progressSnapshot"
    /// The widget kinds that read it.
    static let widgetKinds = ["week", "next-record", "records", "battle", "month", "next-up", "week-lock"]

    /// One row of the record board.
    nonisolated struct BoardRow: Codable, Hashable, Sendable {
        var lift: String
        var code: String
        /// "405 × 3"
        var best: String
        /// Display units over the best from before this month; nil with nothing before.
        var change: Double?
        /// The best was set this month: the gold plate.
        var thisMonth: Bool
        var repGain: Int? = nil
        var belowGrid: Bool? = nil

        var changeText: String {
            guard let delta = change else { return "New" }
            if let gain = repGain, gain > 0 { return "+\(gain) \(gain == 1 ? "rep" : "reps")" }
            if belowGrid == true { return "<0.5 kg" }
            if delta == 0 { return "0" }
            if abs(delta) < 0.005 { return delta > 0 ? "<0.01" : ">−0.01" }
            return (delta > 0 ? "+" : "") + Units.trim(delta)
        }
    }

    /// One lift, last time against the time before.
    nonisolated struct Battle: Codable, Hashable, Sendable {
        var lift: String
        var code: String
        var before: Date
        var beforeWeight: Int
        var beforeReps: Int
        var latest: Date
        var latestWeight: Int
        var latestReps: Int
    }

    /// The next round number above one lift's best.
    nonisolated struct NextRecord: Codable, Hashable, Sendable {
        var lift: String
        var code: String
        var best: Int
        var target: Int
        var fraction: Double {
            let value = Units.value(best)
            let s = Double(Milestone.step(for: Int(value)))
            return min(1, max(0, 1 - (Units.value(target) - value) / s))
        }
    }

    /// One day of this week.
    nonisolated struct WeekDay: Codable, Hashable, Sendable {
        var day: Date
        /// The workout's three letters, nil on a day without one.
        var code: String?
        var record: Bool
    }

    /// This week against last week.
    nonisolated struct Week: Codable, Hashable, Sendable {
        var start: Date
        var number: Int
        var days: [WeekDay]
        var done: Int
        var target: Int
        var volume: Int
        var lastVolume: Int
        var sets: Int
        var lastSets: Int
        var records: Int
    }

    /// This month's workouts against a goal of the weekly target × weeks.
    nonisolated struct Month: Codable, Hashable, Sendable {
        var start: Date
        /// Days trained in order: "d", or "r" for a record day.
        var marks: String
        var goal: Int
    }

    var day: Date
    /// "Nov": the month the board's changes are against.
    var against: String
    var board: [BoardRow]
    var battle: Battle?
    var next: NextRecord?
    var week: Week?
    var month: Month?

    // Legacy summaries might include rows without valid completion evidence.
    var summaryVersion: Int = 2
    var displayUnit: WeightUnit = Units.current
    /// The weekly target with no rest day taken off it, for the weeks and
    /// months after this one. Nil in a snapshot from an older build.
    var weeklyTarget: Int? = nil

    /// The snapshot as it stands on `date`. Records, the battle and the
    /// milestone are true until something is logged, which writes a new one.
    /// The week and the month start again with the calendar, at a true zero:
    /// nothing has been logged in them. Nil for another build's rows, after a
    /// change of unit, and before it was written.
    func current(on date: Date, calendar: Calendar = .autoupdatingCurrent) -> ProgressSnapshot? {
        guard summaryVersion == 2, displayUnit == Units.current else { return nil }
        guard date >= day else { return nil }
        let cal = WidgetWeek.calendar(like: calendar)
        var out = self
        out.day = calendar.startOfDay(for: date)
        if let week { out.week = Self.week(week, on: date, target: weeklyTarget ?? week.target, calendar: cal) }
        guard let now = cal.dateInterval(of: .month, for: date), WidgetWeek.noon(day) < now.start else { return out }
        let target = weeklyTarget ?? week?.target
        out.month = month.flatMap { _ in
            target.map { Month(start: now.start, marks: "",
                               goal: Self.monthGoal(target: $0, daysInMonth: cal.range(of: .day, in: .month, for: date)?.count ?? 30)) }
        }
        // Every best is now from before the month: no change, and no gold.
        let before = cal.date(byAdding: .month, value: -1, to: now.start) ?? now.start
        out.against = before.formatted(.dateTime.month(.abbreviated))
        out.board = board.map { row in
            BoardRow(lift: row.lift, code: row.code, best: row.best, change: 0, thisMonth: false)
        }
        return out
    }

    /// `week` on a later date: itself until its Sunday is over, then a week
    /// with nothing in it.
    private static func week(_ week: Week, on date: Date, target: Int, calendar cal: Calendar) -> Week {
        guard let start = cal.dateInterval(of: .weekOfYear, for: date)?.start else { return week }
        let gone = WidgetWeek.weeks(from: week.start, to: start)
        guard gone > 0 else { return week }
        let days = (0..<7).compactMap { i in
            cal.date(byAdding: .day, value: i, to: start).map { WeekDay(day: cal.startOfDay(for: $0), code: nil, record: false) }
        }
        return Week(start: start, number: cal.component(.weekOfYear, from: date), days: days, done: 0, target: target,
                    volume: 0, lastVolume: gone == 1 ? week.volume : 0, sets: 0, lastSets: gone == 1 ? week.sets : 0, records: 0)
    }

    /// As it was written, whatever day it is now.
    static func stored() -> ProgressSnapshot? { AppGroupStore.load(ProgressSnapshot.self, key: key) }
    static func load(now: Date = .now) -> ProgressSnapshot? { stored()?.current(on: now) }
    func save() { AppGroupStore.save(self, key: Self.key) }

    // MARK: Rules, from the set log

    /// One logged working set, as the rules need it.
    nonisolated struct LoggedTop: Hashable, Sendable {
        var lift: String
        var date: Date
        var weight: Int
        var reps: Int
    }

    /// The better of two sets: heavier, then more reps.
    static func better(_ a: LoggedTop, _ b: LoggedTop) -> Bool {
        a.weight != b.weight ? a.weight > b.weight : a.reps > b.reps
    }

    /// The five lifts with the heaviest bests (bodyweight left out), each
    /// with its change over the best from before `monthStart`.
    static func board(_ sets: [LoggedTop], monthStart: Date, limit: Int = 5, unit: WeightUnit = Units.current) -> [BoardRow] {
        let byLift = Dictionary(grouping: sets.filter { $0.weight > 0 }, by: \.lift)
        let rows: [(LoggedTop, BoardRow)] = byLift.compactMap { lift, list in
            guard let best = list.max(by: { better($1, $0) }) else { return nil }
            let before = list.filter { $0.date < monthStart }.max(by: { better($1, $0) })
            let row = BoardRow(lift: lift, code: WidgetText.code(lift), best: "\(Units.number(best.weight, unit)) × \(best.reps)",
                               change: before.map { Units.value(best.weight, unit) - Units.value($0.weight, unit) },
                               thisMonth: best.date >= monthStart && (before.map { better(best, $0) } ?? true),
                               repGain: before.flatMap { prior in
                                   prior.weight == best.weight && best.reps > prior.reps ? best.reps - prior.reps : nil
                               },
                               belowGrid: before.flatMap { prior in
                                   unit == .kg && best.weight > prior.weight &&
                                   Units.value(best.weight, unit) == Units.value(prior.weight, unit) ? true : nil
                               })
            return (best, row)
        }
        return rows.sorted { better($0.0, $1.0) || (!better($1.0, $0.0) && $0.1.lift < $1.1.lift) }
            .prefix(limit).map(\.1)
    }

    /// The most recently trained lift with two sessions: its top set in the
    /// last session against the one before.
    static func battle(_ sets: [LoggedTop]) -> Battle? {
        let weighted = sets.filter { $0.weight > 0 }
        let byLift = Dictionary(grouping: weighted, by: \.lift)
        let candidates: [Battle] = byLift.compactMap { lift, list in
            let sessions = Dictionary(grouping: list, by: \.date).sorted { $0.key > $1.key }
            guard sessions.count >= 2,
                  let latest = sessions[0].value.max(by: { better($1, $0) }),
                  let before = sessions[1].value.max(by: { better($1, $0) }) else { return nil }
            return Battle(lift: lift, code: WidgetText.code(lift), before: before.date, beforeWeight: before.weight,
                          beforeReps: before.reps, latest: latest.date, latestWeight: latest.weight, latestReps: latest.reps)
        }
        return candidates.max { a, b in a.latest != b.latest ? a.latest < b.latest : a.lift > b.lift }
    }

    /// The next round number above the best of the battle's lift (the one
    /// trained most recently), nil without a weighted best.
    static func nextRecord(_ sets: [LoggedTop], lift: String?, unit: WeightUnit = Units.current) -> NextRecord? {
        guard let lift else { return nil }
        guard let best = sets.filter({ $0.lift == lift && $0.weight > 0 }).map(\.weight).max() else { return nil }
        // In kilograms the next round number is a round number of kilograms.
        if unit == .kg {
            guard let next = Milestone.next(above: Int(Units.value(best, .kg))) else { return nil }
            return NextRecord(lift: lift, code: WidgetText.code(lift), best: best, target: Units.pounds(Double(next), .kg))
        }
        guard let target = Milestone.next(above: best) else { return nil }
        return NextRecord(lift: lift, code: WidgetText.code(lift), best: best, target: target)
    }

    /// The month's goal: the weekly target × the month's weeks, rounded.
    static func monthGoal(target: Int, daysInMonth: Int) -> Int {
        max(1, Int((Double(target * daysInMonth) / 7).rounded()))
    }
}

// MARK: - Steps

/// Today's steps and the last week, written by the app from StepsStore
/// (the extension can't read Apple Health on its own schedule).
nonisolated struct StepsSnapshot: Codable, Hashable, Sendable {
    static let key = "stepsSnapshot"
    static let widgetKind = "steps"
    /// Older than this, the widget says when it's from.
    static let freshFor: TimeInterval = 30 * 60

    nonisolated struct Day: Codable, Hashable, Sendable {
        var day: Date
        var steps: Int
        var goal: Int
        var excused: Bool? = nil
        var met: Bool { excused == true || (goal > 0 && steps >= goal) }
    }

    /// When the app last read Health.
    var asOf: Date
    var day: Date
    var steps: Int
    var goal: Int
    /// Steps in each hour, 0 to 23.
    var hours: [Int]
    /// The last seven days, today last.
    var week: [Day]
    // Added for the phase 6 widgets (Dec 2026). Optional with no value by
    // default, so a snapshot from an older build still decodes and the
    // memberwise init keeps its old shape.
    /// Today's walking and running distance in miles, from Health: the
    /// "3.4 mi" under Track, Hourly and Stride.
    var miles: Double? = nil
    /// Your usual day, hour by hour (24, midnight first): each hour's mean
    /// over the recent days that have steps. Hourly's ghost bars. Nil
    /// without a week of history.
    var usual: [Int]? = nil
    /// V9 inputs for rolling past midnight or the 36-hour cutoff.
    var floor: Int? = nil
    var paused: Bool? = nil
    var legFinish: Date? = nil
    var adjustAfterLegs: Bool? = nil
    var personalGoal: Int? = nil

    /// The widget kinds that draw this snapshot: the small Steps widget
    /// (Style in Edit Widget) and the medium, large and Lock Screen ones.
    static let widgetKinds = ["steps", "steps-more"]

    func isFresh(at now: Date) -> Bool { (0..<Self.freshFor).contains(now.timeIntervalSince(asOf)) }
    func steps(on now: Date, calendar: Calendar) -> Int { calendar.isDate(day, inSameDayAs: now) ? steps : 0 }

    /// "1,579 to go" or "Goal reached · +2,410".
    static func status(steps: Int, goal: Int) -> String {
        guard goal > 0 else { return "" }
        return steps >= goal ? "Goal reached · +\((steps - goal).formatted())" : "\((goal - steps).formatted()) to go"
    }

    /// Days in a row the goal was met, ending today (or yesterday, while
    /// today is still under way).
    static func streak(_ days: [Day]) -> Int {
        var list = days
        if let last = list.last, !last.met { list.removeLast() }
        var n = 0
        for d in list.reversed() {
            guard d.met else { break }
            n += 1
        }
        return n
    }

    static func load() -> StepsSnapshot? { AppGroupStore.load(StepsSnapshot.self, key: key) }
    func save() { AppGroupStore.save(self, key: Self.key) }

    /// For the widget gallery only.
    static func sample(now: Date) -> StepsSnapshot {
        let cal = Calendar.autoupdatingCurrent
        let today = cal.startOfDay(for: now)
        let past = [9_400, 11_200, 6_800, 10_400, 12_900, 7_300]
        var week: [Day] = past.enumerated().compactMap { i, s in
            cal.date(byAdding: .day, value: i - 6, to: today).map { Day(day: $0, steps: s, goal: 10_000) }
        }
        week.append(Day(day: today, steps: 8_421, goal: 10_000))
        return StepsSnapshot(asOf: now, day: today, steps: 8_421, goal: 10_000,
                             hours: [0, 0, 0, 0, 0, 0, 120, 640, 910, 380, 260, 540, 1_180, 420, 310, 280, 650, 1_290, 441, 0, 0, 0, 0, 0],
                             week: week, miles: 3.9,
                             usual: [0, 0, 0, 0, 0, 0, 180, 640, 780, 430, 360, 520, 900, 470, 410, 380, 720, 960, 700, 460, 260, 130, 40, 0])
    }
}
