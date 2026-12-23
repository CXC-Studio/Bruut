import Foundation

// What Home's hero and week strip say, worked out from the log as plain
// values, so each state is tested without a screen. Nothing here is
// sampled: every field comes from TrainingLog, LiftHistory or the
// session, and the screenshot walk gets its states from the same rules
// over its seeded log.

/// The one thing Home's hero says today, in the order one beats another:
/// a workout under way, then day one, then a workout already saved today,
/// then the comeback after two weeks off, then a rest day in the plan,
/// then the plan (a deload week on the waves program says so on the plan).
nonisolated enum HomeDay: Equatable, Sendable {
    case dayOne
    case underWay
    case trained(record: Bool)
    case comeback
    case rest
    case plan(deload: Bool)

    /// `restPlanned`: the program has no workout today and the week is on
    /// track without one (`HomeWeek.restsToday`).
    static func resolve(firstDone: Bool, active: Bool, trainedToday: Bool, recordToday: Bool,
                        lapsed: Bool, restRecommended: Bool, deload: Bool, restPlanned: Bool = false) -> HomeDay {
        if active { return .underWay }
        if !firstDone { return .dayOne }
        if trainedToday { return .trained(record: recordToday) }
        if lapsed { return .comeback }
        if restRecommended || restPlanned { return .rest }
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
        // Words come off the front down to two, but never the kit: "DB
        // Bench Press" stays a dumbbell lift rather than reading as the
        // barbell's "Bench Press".
        while words.count > 2, !kitWords.contains(words[0].lowercased()) {
            words.removeFirst()
            out.append(words.joined(separator: " "))
        }
        return out
    }

    /// Leading words that say the kit: a shorter form never drops them.
    static let kitWords: Set<String> = ["db", "kb", "ez", "ez-bar", "dumbbell", "kettlebell", "barbell", "bb",
                                        "cable", "smith", "machine", "band", "trap-bar"]

    /// A lift's name as the screens print it. A program's extra volume sets
    /// are kept in the log as "<lift>, volume" (that key never changes); on
    /// screen they read "Back Squat · volume".
    /// The two overhead presses the library keeps as "OHP" are written out,
    /// here only: the log, the programs and the icons go by the short name.
    static func shown(_ name: String) -> String {
        guard name.hasSuffix(volumeSuffix) else { return written[name] ?? name }
        let lift = String(name.dropLast(volumeSuffix.count))
        return (written[lift] ?? lift) + " · volume"
    }

    static let written = ["Standing OHP": "Standing Overhead Press", "Seated OHP": "Seated Overhead Press"]

    /// The short form of a name written out by `shown`, for a line it
    /// doesn't fit; any other name as it is.
    static func brief(_ name: String) -> String {
        written.reduce(name) { $0.replacingOccurrences(of: $1.value, with: $1.key) }
    }

    static let volumeSuffix = ", volume"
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
    /// When the last of today's workouts was finished; nil when none has a
    /// finish time (logs saved before 3 Dec 2026).
    var finished: Date? = nil
    /// The first set today that was a record, for the record strip.
    var best: HomeRecordSet? = nil
    /// The lifts done today, once each, in the order they were first done:
    /// the muscles the card's figure lights.
    var names: [String] = []

    static func today(logs: [WorkoutLog], sets: [LoggedSet], now: Date, calendar: Calendar, day: Date? = nil) -> HomeTrained? {
        let todays = logs.filter { calendar.isDate($0.date, inSameDayAs: day ?? now) && TrainingLog.occurred($0, by: now) }
            .sorted { $0.date < $1.date }
        guard let newest = todays.last else { return nil }
        let starts = Set(todays.map(\.date))
        let todaysSets = sets.filter { starts.contains($0.date) }
        let ordered = todaysSets.sorted { a, b in a.date == b.date ? (a.position < b.position) : (a.date < b.date) }
        let best = ordered.first(where: \.record).map { HomeRecordSet(lift: $0.lift, weight: $0.weight, reps: $0.reps) }
        var names: [String] = []
        for s in ordered where !names.contains(where: { $0.lowercased() == s.lift.lowercased() }) { names.append(s.lift) }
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
                           lifts: Self.lifts(todaysSets), finished: todays.compactMap(\.finished).max(),
                           best: best, names: names)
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
        if volume > 0 { parts.append("\(Units.whole(volume).formatted(.number.grouping(.automatic))) \(Units.current.symbol)") }
        return parts.joined(separator: " · ")
    }
}

/// One day of this week on Home's strip, Monday first.
nonisolated struct HomeWeekDay: Equatable, Sendable, Identifiable {
    enum Kind: Equatable, Sendable {
        /// A workout was saved that day; `record` when one set a record.
        case trained, record
        /// A rest day from the plan.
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
            let onDay = logs.filter { calendar.isDate($0.date, inSameDayAs: day) && TrainingLog.occurred($0, by: now) }
            let kind: Kind
            if onDay.contains(where: { !$0.records.isEmpty }) {
                kind = .record
            } else if !onDay.isEmpty {
                kind = .trained
            } else if restDays.contains(where: { $0 <= now && calendar.isDate($0, inSameDayAs: day) }) && (day <= today) {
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

// MARK: - The workout card

/// A record set today, for the strip under the tiles: "New record · Barbell
/// Row 160 × 8".
nonisolated struct HomeRecordSet: Equatable, Sendable {
    let lift: String
    let weight: Int
    let reps: Int

    /// "160" and "× 8"; a set with no weight says "BW".
    var weightText: String { weight > 0 ? (Units.current == .kg ? Units.number(weight) : weight.formatted()) : "BW" }
    var repsText: String { "× \(reps)" }
}

/// This week along the workout card's foot (home.html, CE2): seven days,
/// Monday first, from the log (the days trained), the program you picked
/// (the days it plans, the same week Train's squares show) and the weekly
/// target (Train's "2 of 4" and Progress's weeks on target).
nonisolated struct HomeWeek: Equatable, Sendable {
    nonisolated enum Kind: Equatable, Sendable {
        /// A workout was saved that day: green with a tick.
        case trained
        /// The program trains that day and it's still to come (today
        /// included): dark with its letter and a dot.
        case planned
        /// A rest day, a day gone by without a workout, or any day when no
        /// program is picked: faint with its letter.
        case quiet
    }

    nonisolated struct Day: Equatable, Sendable, Identifiable {
        let index: Int
        let letter: String
        let kind: Kind
        let isToday: Bool
        var id: Int { index }
    }

    static let letters = ["M", "T", "W", "T", "F", "S", "S"]
    static let names = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    /// Today's place in its week, 0 for the week's first day (Monday on
    /// the log's calendar): the card's ringed square.
    static func dayIndex(_ now: Date, calendar: Calendar) -> Int {
        let start = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? calendar.startOfDay(for: now)
        return min(6, max(0, calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: now)).day ?? 0))
    }

    let days: [Day]
    /// Today, 0 for Monday.
    let today: Int
    /// Days trained this week.
    let done: Int
    /// The week's target.
    let target: Int
    /// The program trains today (nil plan: false).
    let todayPlanned: Bool
    /// Days the program trains after today this week.
    let plannedAhead: Int
    /// A program's week is known.
    let hasPlan: Bool
    /// The next day the program trains after today, 0 for Monday, +7 for
    /// next week; nil without a plan.
    let next: Int?

    /// - Parameters:
    ///   - trained: days trained this week, 0 for Monday.
    ///   - plan: the program's week, a letter per day and "-" for rest;
    ///     nil when no program is picked.
    static func make(trained: Set<Int>, plan: [Character]?, today rawToday: Int, target: Int) -> HomeWeek {
        let today = min(6, max(0, rawToday))
        let planned: (Int) -> Bool = { i in
            guard let plan, i >= 0, i < plan.count else { return false }
            return plan[i] != "-"
        }
        let days: [Day] = (0..<7).map { i in
            let kind: Kind = trained.contains(i) ? .trained : (planned(i) && i >= today ? .planned : .quiet)
            return Day(index: i, letter: letters[i], kind: kind, isToday: i == today)
        }
        let ahead = ((today + 1)..<7).filter { planned($0) && !trained.contains($0) }.count
        var next: Int? = nil
        if plan != nil {
            next = ((today + 1)..<(today + 8)).first { planned($0 % 7) }
        }
        return HomeWeek(days: days, today: today, done: trained.filter { (0..<7).contains($0) }.count,
                        target: max(0, target), todayPlanned: planned(today), plannedAhead: ahead,
                        hasPlan: plan != nil, next: next)
    }

    /// The target is met: the count turns green.
    var met: Bool { target > 0 && done >= target }

    /// "3 of 4", read with "this week" under it.
    var count: String { target > 0 ? "\(done) of \(target)" : "\(done)" }

    /// Today is a rest day the program planned: it has no workout today,
    /// and the days it trains after today still reach the target. A day
    /// off the plan that the week needs to catch up is a training day.
    var restsToday: Bool {
        guard hasPlan, !todayPlanned else { return false }
        return max(0, target - done) <= plannedAhead
    }

    /// "Mon", or "tomorrow": the next day the program trains.
    var nextDay: String? {
        guard let next else { return nil }
        if next == today + 1 { return "tomorrow" }
        return Self.names[next % 7]
    }
}

/// The workout card's words (home.html, CE2): the caps eyebrow over the
/// title and its place in the week. Sentence case here; the card sets the
/// eyebrow in caps.
nonisolated enum HomeCardWords {
    /// 1st, 2nd, 3rd, 4th, 11th, 12th, 13th, 21st.
    static func ordinal(_ n: Int) -> String {
        let tens = n % 100
        if (11...13).contains(tens) { return "\(n)th" }
        switch n % 10 {
        case 1: return "\(n)st"
        case 2: return "\(n)nd"
        case 3: return "\(n)rd"
        default: return "\(n)th"
        }
    }

    /// Today's workout's place in the week, in plain words, when today
    /// isn't trained yet (owner, 10 Dec 2026: "4th of 4" didn't read): "Last
    /// one this week" when it meets the target, "First of the week", "2 of 4
    /// this week", or past the target "Extra one this week".
    static func place(done: Int, target: Int) -> String? {
        guard target > 0 else { return nil }
        let nth = max(0, done) + 1
        if nth == target { return "Last one this week" }
        if nth > target { return "Extra one this week" }
        if nth == 1 { return "First of the week" }
        return "\(nth) of \(target) this week"
    }

    /// A rest day's line over the next workout: "Next · tomorrow",
    /// "Next · Wed", or "Next" without a plan.
    static func next(_ day: String?) -> String {
        day.map { "Next · \($0)" } ?? "Next"
    }

    /// The eyebrow in each state. `doneAt` is the last finish time today
    /// ("8:31 AM"), `daysOff` the days since the last workout.
    static func eyebrow(_ day: HomeDay, week: HomeWeek, trainedToday: Bool, doneAt: String?, daysOff: Int?) -> String {
        let spot = trainedToday ? nil : Self.place(done: week.done, target: week.target)
        switch day {
        case .plan(let deload):
            let head = deload ? "Lighter week" : "Today"
            return spot.map { "\(head) · \($0)" } ?? head
        case .trained:
            return doneAt.map { "Today · Done \($0)" } ?? "Today · Done"
        case .underWay:
            return spot.map { "Under way · \($0)" } ?? "Under way"
        case .rest:
            return "Today · Rest day"
        case .dayOne:
            return "Day one"
        case .comeback:
            guard let daysOff, daysOff > 1 else { return "Welcome back" }
            return "Welcome back · \(daysOff) days off"
        }
    }
}

/// What sits under the tiles, in the button's slot. The white Start
/// whenever training is the next step; "Train anyway", quiet, on a rest
/// day. Once today is trained there is no Start of any kind (the owner's
/// rule, later-button-options.png rule (a), CE2-later.png): the gold record
/// strip when today set one, else nothing, and the tiles close the screen.
/// A second workout starts from Train.
nonisolated enum HomeSlot: Equatable, Sendable {
    /// White, with the play mark: "Start Pull", "Resume", "Start Comeback".
    case start
    /// Day one: the white Start, and "Pick a program" quiet beside it.
    case startWithPrograms
    /// Trained with a record: the gold record strip, not a button.
    case record
    /// Trained without a record: the slot is left out.
    case empty
    /// Quiet grey: "Train anyway".
    case trainAnyway

    static func pick(_ day: HomeDay) -> HomeSlot {
        switch day {
        case .plan, .underWay, .comeback: .start
        case .dayOne: .startWithPrograms
        case .trained(let record): record ? .record : .empty
        case .rest: .trainAnyway
        }
    }

    /// The slot starts a workout.
    var starts: Bool {
        switch self {
        case .start, .startWithPrograms, .trainAnyway: true
        case .record, .empty: false
        }
    }
}

/// A trained day's three rows on the card (CE2-later): the time, the
/// weight moved and the records, in gold; the sets fill in for any that's
/// missing (an old log with no finish time, a bodyweight day, no record).
nonisolated enum HomeTrainedRows {
    nonisolated struct Row: Equatable, Sendable {
        let value: String
        let word: String
        var gold = false
    }

    static func rows(minutes: Int?, volume: Int, sets: Int, records: Int) -> [Row] {
        // Most wanted first; shown in the order time, weight, sets, records.
        var picked: [(order: Int, row: Row)] = []
        if let minutes, minutes > 0 { picked.append((order: 0, row: Row(value: "\(minutes)", word: "min"))) }
        if volume > 0 {
            picked.append((order: 1, row: Row(value: Units.whole(volume).formatted(.number.grouping(.automatic)), word: Units.current.symbol)))
        }
        if records > 0 {
            picked.append((order: 3, row: Row(value: "\(records)", word: records == 1 ? "record" : "records", gold: true)))
        }
        if sets > 0 { picked.append((order: 2, row: Row(value: "\(sets)", word: sets == 1 ? "set" : "sets"))) }
        return picked.prefix(3).sorted { $0.order < $1.order }.map(\.row)
    }
}

/// The card's title fitted beside the figure: one line at the full size
/// when it fits; else one line shrunk while it stays at least
/// `oneLineShare` of the full size; else, with two words or more, two
/// lines (split where the longer line is shortest) as big as fit; never
/// under `minimum`. `measure` is a line's width at a size.
nonisolated enum HomeTitleFit {
    nonisolated struct Fit: Equatable, Sendable {
        let lines: [String]
        let size: CGFloat
    }

    static let oneLineShare: CGFloat = 0.72

    static func fit(_ title: String, width: CGFloat, maximum: CGFloat, minimum: CGFloat,
                    measure: (String, CGFloat) -> CGFloat) -> Fit {
        let text = title.trimmingCharacters(in: .whitespaces)
        guard width > 0, maximum > 0, !text.isEmpty else { return Fit(lines: [text], size: max(minimum, maximum)) }
        let one = size(for: [text], width: width, maximum: maximum, measure: measure)
        if one >= maximum * oneLineShare { return Fit(lines: [text], size: max(minimum, one)) }
        let words = text.split(separator: " ").map(String.init)
        guard words.count > 1 else { return Fit(lines: [text], size: max(minimum, one)) }
        var bestLines: [String] = [text]
        var bestSize = one
        for cut in 1..<words.count {
            let lines = [words[..<cut].joined(separator: " "), words[cut...].joined(separator: " ")]
            let s = size(for: lines, width: width, maximum: maximum, measure: measure)
            if s > bestSize {
                bestLines = lines
                bestSize = s
            }
        }
        return Fit(lines: bestLines, size: max(minimum, bestSize))
    }

    /// The largest size up to `maximum` at which every line fits `width`.
    private static func size(for lines: [String], width: CGFloat, maximum: CGFloat,
                             measure: (String, CGFloat) -> CGFloat) -> CGFloat {
        var widest: CGFloat = 0
        for line in lines { widest = max(widest, measure(line, maximum)) }
        return widest > 0 ? min(maximum, maximum * width / widest) : maximum
    }
}
