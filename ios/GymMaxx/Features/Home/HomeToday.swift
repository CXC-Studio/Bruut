import Foundation

// What Home's hero and week strip say, worked out from the log as plain
// values, so each state is tested without a screen. Nothing here is
// sampled: every field comes from TrainingLog, LiftHistory, Recovery or the
// session, and the screenshot walk gets its states from the same rules
// over its seeded log.

/// The one thing Home's hero says today, in the order one beats another:
/// a workout under way, then day one, then a workout already saved today,
/// then the comeback after a week off, then a rest day readiness asked for,
/// then the plan (a deload week on the waves program says so on the plan).
nonisolated enum HomeDay: Equatable, Sendable {
    case dayOne
    case underWay
    case trained(record: Bool)
    case comeback
    case rest
    case plan(deload: Bool)

    static func resolve(firstDone: Bool, active: Bool, trainedToday: Bool, recordToday: Bool,
                        lapsed: Bool, restRecommended: Bool, deload: Bool) -> HomeDay {
        if active { return .underWay }
        if !firstDone { return .dayOne }
        if trainedToday { return .trained(record: recordToday) }
        if lapsed { return .comeback }
        if restRecommended { return .rest }
        return .plan(deload: deload)
    }

    /// Start is the band's action (primary) only when training is the next step.
    var startIsPrimary: Bool {
        switch self {
        case .dayOne, .underWay, .comeback, .plan: true
        case .trained, .rest: false
        }
    }
}

/// The day's name as Home sets it: the part before " · ", so "Pull ·
/// deadlift" is "Pull" and the title fits one line. A name without the
/// separator, or with nothing before it, stays as it is. The title, the
/// Start button and the sentences under the title all use it.
nonisolated enum HomeName {
    static let separator = " · "

    static func short(_ name: String) -> String {
        guard let cut = name.range(of: separator) else { return name }
        let head = name[..<cut.lowerBound].trimmingCharacters(in: .whitespaces)
        return head.isEmpty ? name : head
    }
}

/// Today's main lift in Home's stats row, and the shorter forms it can
/// take when the row is tight: the name, then its usual short words
/// ("Seated Overhead Press" is "Seated OHP"), then its leading words
/// dropped one at a time, never below two ("Bulgarian Split Squat" is
/// "Split Squat"). The row shows the first form that fits.
nonisolated enum HomeLiftName {
    /// The library's own short forms, longest first.
    static let shortWords: [(long: String, short: String)] = [
        ("Romanian Deadlift", "RDL"), ("Overhead Press", "OHP"), ("Dumbbell", "DB"), ("Kettlebell", "KB"),
    ]

    static func forms(_ name: String) -> [String] {
        let full = name.trimmingCharacters(in: .whitespaces)
        guard !full.isEmpty else { return [name] }
        var out = [full]
        var shorter = full
        for pair in shortWords {
            shorter = shorter.replacingOccurrences(of: pair.long, with: pair.short, options: .caseInsensitive)
        }
        if shorter != full { out.append(shorter) }
        var words = shorter.split(separator: " ").map(String.init)
        while words.count > 2 {
            words.removeFirst()
            out.append(words.joined(separator: " "))
        }
        return out
    }
}

/// Today's saved training, for the green TRAINED band: every workout logged
/// today added up, named after the newest one (or "2 workouts").
nonisolated struct HomeTrained: Equatable, Sendable {
    var name: String
    var workouts: Int
    /// Time trained; nil when no workout today has a finish time.
    var minutes: Int?
    var sets: Int
    var volume: Int
    /// Lifts that set a record today, once each, in the order they came.
    var records: [String]
    /// The day's sets for its set track: one list per lift per workout, in
    /// the order they were done, `true` for a set that was a record.
    var lifts: [[Bool]] = []

    static func today(logs: [WorkoutLog], sets: [LoggedSet], now: Date, calendar: Calendar) -> HomeTrained? {
        let todays = logs.filter { calendar.isDate($0.date, inSameDayAs: now) && ($0.date <= now) }
            .sorted { $0.date < $1.date }
        guard let newest = todays.last else { return nil }
        let starts = Set(todays.map(\.date))
        let todaysSets = sets.filter { starts.contains($0.date) }
        let count = todaysSets.count
        let seconds: [TimeInterval] = todays.compactMap { log in
            log.finished.map { max(0, $0.timeIntervalSince(log.date)) }
        }
        let minutes: Int? = seconds.isEmpty ? nil : Int((seconds.reduce(0, +) / 60).rounded())
        var records: [String] = []
        for log in todays {
            for r in log.records where !records.contains(r) { records.append(r) }
        }
        let name = todays.count == 1 ? (newest.name ?? "Workout") : "\(todays.count) workouts"
        return HomeTrained(name: name, workouts: todays.count, minutes: minutes, sets: count,
                           volume: todays.reduce(0) { $0 + $1.volume }, records: records,
                           lifts: Self.lifts(todaysSets))
    }

    /// The sets grouped by lift within each workout, lifts in the order
    /// they were first done: what the set track draws.
    static func lifts(_ sets: [LoggedSet]) -> [[Bool]] {
        let ordered = sets.sorted { a, b in
            a.date == b.date ? (a.position < b.position) : (a.date < b.date)
        }
        var order: [String] = []
        var groups: [String: [Bool]] = [:]
        for s in ordered {
            let key = "\(s.date.timeIntervalSinceReferenceDate)|\(s.lift.lowercased())"
            if groups[key] == nil { order.append(key) }
            groups[key, default: []].append(s.record)
        }
        return order.map { groups[$0] ?? [] }
    }

    /// "Push Day · 62 min · 18 sets · 41,250 lb": only the parts there are.
    var line: String {
        var parts: [String] = [name]
        if let minutes { parts.append(minutes < 1 ? "<1 min" : "\(minutes) min") }
        if sets > 0 { parts.append("\(sets) \(sets == 1 ? "set" : "sets")") }
        if volume > 0 { parts.append("\(volume.formatted(.number.grouping(.automatic))) lb") }
        return parts.joined(separator: " · ")
    }
}

/// One day of this week on Home's strip, Monday first.
nonisolated struct HomeWeekDay: Equatable, Sendable, Identifiable {
    enum Kind: Equatable, Sendable {
        /// A workout was saved that day; `record` when one set a record.
        case trained, record
        /// A rest day readiness recommended (it lowers the week's target).
        case rest
        /// Earlier this week with nothing logged.
        case open
        /// Today with nothing logged yet, and the days to come.
        case today, future
    }

    let date: Date
    let letter: String
    let kind: Kind
    let isToday: Bool
    var id: Date { date }

    static let letters = ["M", "T", "W", "T", "F", "S", "S"]

    /// The calendar week holding `now`: trained days from the log, record
    /// days from its records, recommended rest days, today outlined.
    static func week(logs: [WorkoutLog], restDays: [Date], now: Date, calendar: Calendar) -> [HomeWeekDay] {
        guard let start = calendar.dateInterval(of: .weekOfYear, for: now)?.start else { return [] }
        let today = calendar.startOfDay(for: now)
        return (0..<7).compactMap { i -> HomeWeekDay? in
            guard let day = calendar.date(byAdding: .day, value: i, to: start) else { return nil }
            let onDay = logs.filter { calendar.isDate($0.date, inSameDayAs: day) && ($0.date <= now) }
            let kind: Kind
            if onDay.contains(where: { !$0.records.isEmpty }) {
                kind = .record
            } else if !onDay.isEmpty {
                kind = .trained
            } else if restDays.contains(where: { calendar.isDate($0, inSameDayAs: day) }) && (day <= today) {
                kind = .rest
            } else if day < today {
                kind = .open
            } else if day == today {
                kind = .today
            } else {
                kind = .future
            }
            return HomeWeekDay(date: day, letter: letters[i], kind: kind, isToday: day == today)
        }
    }
}
