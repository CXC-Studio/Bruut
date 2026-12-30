import Foundation

// Progress's numbers (mockups/app-v1 src/t-progress.js) from one source and
// one start date: the verified workout log (`TrainingLog.verifiedVisits`,
// the list Home, the calendar and the volume page read), the saved sets
// (`PlateWall.currentSets`) and the records (`PlateWall.current`). The
// range picks the first week; every card on the tab counts from it, so the
// Volume, Workouts, Est. max and Records cards always agree with each other
// and with the pages they open.

/// The range switch: the last month, the last three months, or everything.
enum PrgRange: String, CaseIterable, Identifiable, Hashable {
    case month = "1m"
    case quarter = "3m"
    case all = "all"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .month: "1M"
        case .quarter: "3M"
        case .all: "All"
        }
    }

    var spoken: String {
        switch self {
        case .month: "Last month"
        case .quarter: "Last three months"
        case .all: "Everything"
        }
    }

    /// Weeks shown, this week included; nil for all of them.
    var weeks: Int? {
        switch self {
        case .month: 4
        case .quarter: 13
        case .all: nil
        }
    }

    /// The screenshot walk's range (`-progressRange 1m`), UI tests only.
    static var launch: PrgRange? {
        guard Motion.uiTesting else { return nil }
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-progressRange"), i + 1 < args.count else { return nil }
        return PrgRange(rawValue: args[i + 1])
    }
}

/// One bar: a week, or a few weeks together when "All" is long.
struct PrgBucket: Identifiable, Hashable {
    let start: Date
    /// Workouts started in it.
    let workouts: Int
    /// Pounds lifted (weight × reps), as the log saved it.
    let volume: Int
    /// Holds this week.
    let current: Bool
    /// Weeks joined in it: 1 unless "All" is long.
    var weeks: Int = 1
    var id: Date { start }

    /// Workouts a week in it.
    var workoutsPerWeek: Double { Double(workouts) / Double(max(1, weeks)) }
    /// Pounds a week in it.
    var volumePerWeek: Double { Double(volume) / Double(max(1, weeks)) }
}

/// The tab's numbers for one range.
struct PrgSummary {
    let range: PrgRange
    /// The first day counted: a Monday, never before the first workout's.
    let from: Date
    let now: Date
    /// The verified workouts from `from` to now, oldest first.
    let logs: [WorkoutLog]
    /// Every verified workout up to now.
    let allWorkouts: Int
    /// One bar per week (or per few weeks), oldest first, this week last.
    let bars: [PrgBucket]
    /// Weeks counted from `from`, this one included.
    let weekCount: Int
    /// Records from `from`, newest first.
    let records: [RecordPlate]
    let streak: Int
    /// This week's goal, as Home counts it.
    let target: Int
    /// Days trained this week, as Home counts them: two workouts in a day
    /// are one.
    let daysThisWeek: Int

    /// This week against its goal, in Home's words: "3 of 6 done".
    var weekText: String { PrgWeekWords.done(daysThisWeek, of: target) }

    var workouts: Int { logs.count }
    var volume: Int { logs.reduce(0) { $0 + max(0, $1.volume) } }
    var hasHistory: Bool { allWorkouts > 0 }

    /// The finished weeks' average a week: weeks before this one only.
    var volumePerWeek: Double {
        let full = max(0, weekCount - 1)
        guard full > 0 else { return 0 }
        let past = logs.filter { $0.date < thisWeek }.reduce(0) { $0 + max(0, $1.volume) }
        return Double(past) / Double(full)
    }

    var workoutsPerWeek: Double {
        let full = max(0, weekCount - 1)
        guard full > 0 else { return Double(logs.filter { $0.date >= thisWeek }.count) }
        return Double(logs.filter { $0.date < thisWeek }.count) / Double(full)
    }

    private var thisWeek: Date { bars.last?.start ?? from }

    /// The Workouts card's line: the average of the finished weeks, or
    /// "This week" while there is none to average.
    var workoutsText: String {
        guard weekCount > 1 else { return "This week" }
        return workoutsPerWeek.formatted(.number.precision(.fractionLength(1))) + " a week"
    }

    /// The Volume card's line, by the same rule.
    var volumeText: String { weekCount > 1 ? PrgVolume.perWeek(volumePerWeek) : "This week" }

    /// "Sep 1", the day the range starts.
    var fromText: String { from.formatted(.dateTime.month(.abbreviated).day()) }

    /// - Parameters:
    ///   - logs: verified workouts (`TrainingLog.verifiedVisits`).
    ///   - plates: records (`PlateWall.current`).
    ///   - maxBars: weeks are joined into fewer bars past this many.
    static func make(range: PrgRange, now: Date, logs: [WorkoutLog], plates: [RecordPlate], calendar cal: Calendar,
                     streak: Int, target: Int, maxBars: Int = 26) -> PrgSummary {
        let past = logs.filter { $0.date <= now }.sorted { $0.date < $1.date }
        let thisWeek = cal.dateInterval(of: .weekOfYear, for: now)?.start ?? cal.startOfDay(for: now)
        let joined = past.first.map { min(thisWeek, cal.dateInterval(of: .weekOfYear, for: $0.date)?.start ?? thisWeek) }
        let firstWeek: Date
        if let n = range.weeks {
            firstWeek = cal.date(byAdding: .day, value: -7 * (n - 1), to: thisWeek) ?? thisWeek
        } else {
            firstWeek = joined ?? thisWeek
        }
        // No count starts before the week of the first workout, so a new log
        // is never averaged over weeks from before it began. The bars keep
        // the range's own width, empty where there was no log yet.
        let from = max(firstWeek, joined ?? firstWeek)
        var starts: [Date] = []
        var week = firstWeek
        while week <= thisWeek, starts.count < 2_000 {
            starts.append(week)
            guard let next = cal.date(byAdding: .day, value: 7, to: week), next > week else { break }
            week = next
        }
        if starts.isEmpty { starts = [thisWeek] }
        let inRange = past.filter { $0.date >= firstWeek }
        let per = max(1, Int((Double(starts.count) / Double(max(1, maxBars))).rounded(.up)))
        var bars: [PrgBucket] = []
        // Group from this week back, so the newest bar is always this week
        // on its own when weeks are joined.
        var end = starts.count
        while end > 0 {
            let size = end == starts.count && per > 1 ? 1 : per
            let begin = max(0, end - size)
            let lo = starts[begin]
            let hi = end < starts.count ? starts[end] : .distantFuture
            let mine = inRange.filter { $0.date >= lo && $0.date < hi }
            bars.insert(PrgBucket(start: lo, workouts: mine.count, volume: mine.reduce(0) { $0 + max(0, $1.volume) },
                                  current: end == starts.count, weeks: end - begin), at: 0)
            end = begin
        }
        let days = Set(past.filter { $0.date >= thisWeek }.map { cal.startOfDay(for: $0.date) }).count
        let records = plates.filter { $0.date >= firstWeek && $0.date <= now }.sorted { $0.date > $1.date }
        return PrgSummary(range: range, from: from, now: now, logs: inRange, allWorkouts: past.count, bars: bars,
                          weekCount: max(1, starts.filter { $0 >= from }.count), records: records, streak: streak, target: target,
                          daysThisWeek: days)
    }

    /// From this phone: the same log, records and streak Home reads, and
    /// the same weekly goal: the program's own days, or yours without one.
    static func current(range: PrgRange, now: Date, program: String) -> PrgSummary {
        let logs = TrainingLog.verifiedVisits(TrainingLog.logs, now: now)
        return make(range: range, now: now, logs: logs, plates: PlateWall.current(now: now), calendar: TrainingLog.calendar,
                    streak: TrainingLog.summary(now: now).streak, target: HomeView.weekTarget(now: now, program: program))
    }
}

// MARK: - Week words

/// One count for the week on Home and Progress: "3 of 6 done", or "3 done"
/// with no goal.
enum PrgWeekWords {
    static func done(_ days: Int, of target: Int) -> String {
        target > 0 ? "\(days) of \(target) done" : "\(days) done"
    }
}

// MARK: - Volume words

enum PrgVolume {
    /// A volume in the unit you lift in, short: "412.5k", "1.3M", "840".
    static func short(_ pounds: Int) -> String {
        HomeGlance.shortVolume(Units.whole(pounds))
    }

    /// "12k a week": thousands, whole.
    static func perWeek(_ pounds: Double) -> String {
        let shown = Double(Units.whole(Int(pounds.rounded())))
        if shown < 1_000 { return "\(Int(shown.rounded())) a week" }
        return "\(Int((shown / 1_000).rounded()))k a week"
    }
}

// MARK: - Main lifts

/// One main lift on Progress: its estimated max (the same rule as Home's
/// tile, `MaxTileModel`), the set behind it, how far it moved in the
/// range, and its best estimate after each workout in the range.
struct PrgLift: Identifiable {
    let lift: MainLift
    /// Pounds; nil with nothing logged.
    let value: Int?
    /// The set the estimate stands on, as the row shows it: "225 × 5".
    let set: String?
    /// Pounds gained (or lost) since the range began; nil with no earlier
    /// estimate to compare with.
    let change: Int?
    /// Each workout's best estimate in the range, in the display unit.
    let points: [Double]
    /// The best before the first of `points`, in the display unit; nil with
    /// nothing earlier.
    var from: Double? = nil
    var id: String { lift.rawValue }

    /// Up over the range, as the row's change says it.
    var rose: Bool { (change ?? 0) > 0 && changeText != "0" }

    /// "Bench Press", "Standing Overhead Press".
    var name: String { HomeLiftName.shown(lift.exercise) }

    /// The four lifts, in Home's order.
    static func current(from: Date, now: Date) -> [PrgLift] {
        let tiles = MaxTileModel.current(now: now)
        let all = PlateWall.currentSets(now: now).filter { $0.date <= now && $0.dropOf == nil }
        return MainLift.allCases.map { lift in
            let name = lift.exercise.lowercased()
            let sets = all.filter { $0.lift.lowercased() == name }
            let value = tiles.first { $0.lift == lift }?.value
            let behind: StrengthTrend.Best?
            if Motion.uiTesting {
                behind = StrengthTrend.best(sets, through: now)
            } else {
                behind = ProgramEngine.representativeSet(lift.exercise, now: now).map {
                    StrengthTrend.Best(e1rm: $0.value, weight: $0.row.weight, reps: $0.row.reps, date: $0.row.date)
                }
            }
            let inRange = sets.filter { $0.date >= from }
            let days = Dictionary(grouping: inRange, by: { TrainingLog.calendar.startOfDay(for: $0.date) })
            let points: [Double] = days.keys.sorted().compactMap { day in
                StrengthTrend.best(days[day] ?? [], through: now).map { Units.value($0.e1rm) }
            }
            let before = StrengthTrend.best(sets, through: from.addingTimeInterval(-1))?.e1rm
                ?? days.keys.min().flatMap { StrengthTrend.best(days[$0] ?? [], through: now)?.e1rm }
            let change: Int? = value.flatMap { v in before.map { v - $0 } }
            let shown = Array(points.suffix(24))
            // The best so far when the drawn points begin.
            var from: Double? = before.map { Units.value($0) }
            if let dropped = points.dropLast(shown.count).max() { from = max(from ?? dropped, dropped) }
            return PrgLift(lift: lift, value: value,
                           set: behind.map { "\(Units.number($0.weight)) × \($0.reps)" },
                           change: change, points: shown, from: from)
        }
    }

    /// "+15", "−5", "0" in the display unit.
    var changeText: String? {
        guard let change, let value else { return nil }
        let gap = Units.gap(value, value - change)
        if gap == "0" { return "0" }
        return (change > 0 ? "+" : "−") + gap
    }
}
