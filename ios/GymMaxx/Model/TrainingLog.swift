import Foundation
import os

/// One finished workout, kept on the phone for the streak, the first 12
/// sessions and the Monday recap.
nonisolated struct WorkoutLog: Codable, Hashable, Sendable {
    /// When the workout started: the day and week it counts in, so one that
    /// runs past midnight stays on the day it began. It also tells one
    /// workout from another, so the same one is never added twice. Logs
    /// saved before 3 Dec 2026 hold the finish time here.
    var date: Date
    var volume: Int
    var records: [String]
    /// Hours slept the night before, when Health had it.
    var sleep: Double?
    /// "Bench 215 × 5", the best set, for the recap.
    var topSet: String?
    /// When it was finished; nil in logs saved before 3 Dec 2026.
    var finished: Date? = nil
    /// The workout's name ("Push Day", the program day's), as the Done
    /// screen showed it. Nil in logs saved before 3 Dec 2026, which still
    /// read: a missing key decodes as nil, so the store's version stays 1.
    var name: String? = nil
    /// A note on the whole workout, from the logger or Done. Nil without
    /// one, and in logs saved before notes existed (no key, same version).
    var note: String? = nil
}

/// A week of training against your weekly target. Rest days that readiness
/// recommended lower that week's target, so recovering never costs you.
struct TrainingWeek: Identifiable, Hashable {
    enum State: Hashable { case hit, frozen, missed, current }
    let start: Date
    let sessions: Int
    let target: Int
    let state: State
    var id: Date { start }
}

/// The weekly streak, the first 12 sessions and the comeback, from your log.
/// Freezes are earned (one for every 4 weeks on target, up to 2) and used
/// automatically on a missed week. They're never sold.
@MainActor
enum TrainingLog {
    static let logKey = "workoutLog"
    static let restDaysKey = "recommendedRestDays"
    static let maxFreezes = 2
    static let firstGoal = 12

    /// The shape of the saved log. Raise it when `WorkoutLog` changes in a
    /// way older builds can't read. Bare lists from before it read as 1.
    static let version = 1
    private static let logger = Logger(subsystem: "com.skyhuddle.bruut", category: "history")

    /// Where the log is kept. The app uses `.standard`; unit tests point it
    /// at a suite of their own.
    static var defaults: UserDefaults = .standard {
        didSet { cached = nil }
    }
    private static var store: HistoryStore<WorkoutLog> {
        HistoryStore(key: logKey, version: version, defaults: defaults, log: logger)
    }

    /// Built once: a Calendar is costly to make and this one is read on
    /// every Home redraw. It follows the phone's time zone as it changes.
    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.firstWeekday = 2   // Monday
        c.timeZone = .autoupdatingCurrent
        return c
    }()

    /// Sessions a week you're aiming for, from onboarding.
    static var target: Int { min(6, max(2, defaults.object(forKey: "daysPerWeek") as? Int ?? 4)) }

    /// Workouts finished during a UI test run, on top of the demo history.
    private static var testRun: [WorkoutLog] = []

    static var logs: [WorkoutLog] {
        // Home, Train and Profile read this many times a redraw, so the
        // decoded list is kept until the saved bytes, the first-workout
        // flag or the day change.
        let data = defaults.data(forKey: logKey)
        let firstDone = defaults.object(forKey: "firstWorkoutDone") as? Bool
        let day = calendar.startOfDay(for: .now)
        if let c = cached, c.data == data, c.firstDone == firstDone, c.day == day { return c.list + testRun }
        let list: [WorkoutLog]
        if Motion.uiTesting {
            // UI tests: the demo history, or what's saved, read without
            // writing anything.
            list = seededIfNeeded() ?? store.peek()
        } else {
            // Real accounts only ever see what they logged. Saved bytes that
            // don't read are kept aside by the store and read as an empty
            // log; they're never written over.
            list = store.load()
        }
        cached = Cached(data: data, firstDone: firstDone, day: day, list: list)
        return list + testRun
    }

    private struct Cached { let data: Data?; let firstDone: Bool?; let day: Date; let list: [WorkoutLog] }
    private static var cached: Cached?

    /// Replaces the saved log. The one it replaces stays as the backup.
    static func save(_ list: [WorkoutLog]) {
        store.save(list)
    }

    /// Called when a workout is finished. A workout already in the log (the
    /// same start `date`) adds nothing, so finishing twice can't count twice.
    static func add(_ log: WorkoutLog) {
        if Motion.uiTesting {
            guard !testRun.contains(where: { $0.date == log.date }) else { return }
            testRun.append(log)
            return
        }
        var list = logs
        guard !list.contains(where: { $0.date == log.date }) else {
            logger.info("Skipped a workout that was already in the log")
            return
        }
        list.append(log)
        save(list)
    }

    /// Writes (or clears, with nil or blank) the note on a workout already
    /// in the log, found by its start: the Done screen's note. Nothing else
    /// on the workout changes. False when it isn't in the log.
    @discardableResult
    static func setNote(_ note: String?, forWorkoutAt date: Date) -> Bool {
        let clean = Notes.clean(note)
        if Motion.uiTesting {
            guard let i = testRun.firstIndex(where: { $0.date == date }) else { return false }
            testRun[i].note = clean
            return true
        }
        var list = store.load()
        guard let i = list.firstIndex(where: { $0.date == date }) else { return false }
        guard list[i].note != clean else { return true }
        list[i].note = clean
        save(list)
        return true
    }

    /// New accounts start with an empty log.
    static func startFresh() { save([]) }

    /// Remembers that readiness recommended rest today. Every one is kept:
    /// each lowered its week's target, and the streak is counted again
    /// from the first week, so dropping old ones (only the last 60 were
    /// kept) could turn a week you hit into a miss and break the streak.
    /// One number a day at most.
    static func noteRecommendedRest(on day: Date = .now) {
        guard !Motion.uiTesting else { return }
        var days = defaults.array(forKey: restDaysKey) as? [Double] ?? []
        let d = calendar.startOfDay(for: day).timeIntervalSince1970
        guard !days.contains(d) else { return }
        days.append(d)
        defaults.set(days, forKey: restDaysKey)
    }

    // MARK: Weeks

    struct Summary {
        let weeks: [TrainingWeek]
        let streak: Int
        let freezes: Int
        var current: TrainingWeek? { weeks.last.flatMap { $0.state == .current ? $0 : nil } }
    }

    static func summary(now: Date = .now, weeksBack: Int = 12) -> Summary {
        summary(logs: logs, restDays: (defaults.array(forKey: restDaysKey) as? [Double] ?? []).map { Date(timeIntervalSince1970: $0) },
                target: target, now: now, weeksBack: weeksBack)
    }

    static func summary(logs: [WorkoutLog], restDays: [Date], target: Int, now: Date, weeksBack: Int) -> Summary {
        let cal = calendar
        guard let thisWeek = cal.dateInterval(of: .weekOfYear, for: now)?.start else { return Summary(weeks: [], streak: 0, freezes: 0) }
        guard let first = logs.map(\.date).min(), let firstWeek = cal.dateInterval(of: .weekOfYear, for: first)?.start else {
            return Summary(weeks: [TrainingWeek(start: thisWeek, sessions: 0, target: target, state: .current)], streak: 0, freezes: 0)
        }
        var weeks: [TrainingWeek] = []
        var streak = 0, freezes = 0, sinceEarned = 0
        var start = firstWeek
        while start <= thisWeek {
            let end = cal.date(byAdding: .day, value: 7, to: start) ?? start
            let sessions = Set(logs.filter { $0.date >= start && $0.date < end }.map { cal.startOfDay(for: $0.date) }).count
            let rests = Set(restDays.filter { $0 >= start && $0 < end }.map { cal.startOfDay(for: $0) }).count
            let goal = max(1, target - rests)
            let state: TrainingWeek.State
            if start == thisWeek {
                state = .current
                if sessions >= goal { streak += 1 }
            } else if sessions >= goal {
                state = .hit
                streak += 1
                sinceEarned += 1
                if sinceEarned == 4 { freezes = min(maxFreezes, freezes + 1); sinceEarned = 0 }
            } else if freezes > 0 {
                state = .frozen
                freezes -= 1
                streak += 1
            } else {
                state = .missed
                streak = 0
                sinceEarned = 0
            }
            weeks.append(TrainingWeek(start: start, sessions: sessions, target: goal, state: state))
            start = end
        }
        return Summary(weeks: Array(weeks.suffix(weeksBack)), streak: streak, freezes: freezes)
    }

    // MARK: First 12 and comeback

    static var sessionCount: Int { logs.count }

    /// Days since the last workout, nil with no history.
    static func daysSinceLast(now: Date = .now) -> Int? {
        guard let last = logs.map(\.date).max() else { return nil }
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: last), to: calendar.startOfDay(for: now)).day
    }

    /// A full week or more without training, after a streak worth keeping.
    static var isLapsed: Bool { (daysSinceLast() ?? 0) >= 8 }

    // MARK: Monday recap

    struct Recap {
        let weekNumber: Int
        let sessions: Int
        let target: Int
        let streak: Int
        let volumeChange: Int
        let records: [String]
        let nights: [(day: String, sleep: Double, record: Bool)]
        var sleepLine: String {
            let withSleep = nights.filter { $0.sleep > 0 }
            guard !withSleep.isEmpty else { return "Wear your Watch to bed and this card shows how sleep moves your lifts." }
            let good = withSleep.filter { $0.sleep >= 7 }
            let recordNights = withSleep.filter(\.record)
            if !recordNights.isEmpty, recordNights.allSatisfy({ $0.sleep >= 7 }) {
                switch recordNights.count {
                case 1: return "Your record came after a 7+ hour night."
                case 2: return "Both records came on 7+ hour nights."
                default: return "All \(recordNights.count) records came on 7+ hour nights."
                }
            }
            if let low = withSleep.min(by: { $0.sleep < $1.sleep }), low.sleep < 7 {
                return String(format: "%@ came after %.1f hours, your shortest night before a session.", low.day, low.sleep)
            }
            return "\(good.count) of \(withSleep.count) sessions came after 7+ hours."
        }
    }

    /// Last full week, Monday to Sunday.
    static func recap(now: Date = .now) -> Recap {
        let cal = calendar
        let thisWeek = cal.dateInterval(of: .weekOfYear, for: now)?.start ?? now
        let lastWeek = cal.date(byAdding: .day, value: -7, to: thisWeek) ?? thisWeek
        let before = cal.date(byAdding: .day, value: -7, to: lastWeek) ?? lastWeek
        let all = logs
        let week = all.filter { $0.date >= lastWeek && $0.date < thisWeek }.sorted { $0.date < $1.date }
        let prior = all.filter { $0.date >= before && $0.date < lastWeek }
        let vol = week.reduce(0) { $0 + $1.volume }, priorVol = prior.reduce(0) { $0 + $1.volume }
        let change = priorVol > 0 ? Int((Double(vol - priorVol) / Double(priorVol) * 100).rounded()) : 0
        let s = summary(now: cal.date(byAdding: .day, value: -1, to: thisWeek) ?? now)
        return Recap(weekNumber: cal.component(.weekOfYear, from: lastWeek),
                     sessions: week.count, target: target, streak: s.streak,
                     volumeChange: change, records: week.flatMap(\.records),
                     nights: week.map { (day: Self.dayName.string(from: $0.date), sleep: $0.sleep ?? 0, record: !$0.records.isEmpty) })
    }

    private static let dayName: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "EEE"
        return f
    }()

    // MARK: Demo history

    /// UI test runs (-uiTesting) start with 12 weeks of training so every
    /// card has something to show. Nothing else is ever seeded: real
    /// accounts, a plain Simulator run and Erase all data start empty, and
    /// the demo is never saved.
    private static func seededIfNeeded() -> [WorkoutLog]? {
        guard Motion.uiTesting else { return nil }
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-firstWorkoutDone"), !defaults.bool(forKey: "firstWorkoutDone") { return [] }
        if args.contains("-firstSessions") { return demo(weeks: [3, 2], lapsed: false) }
        // Progress's young log: one week, this one, and nothing before it.
        if args.contains("-firstWeek") { return demo(weeks: [3], lapsed: false) }
        guard defaults.object(forKey: "firstWorkoutDone") as? Bool ?? true else { return nil }
        // Four short weeks that miss the target, then eleven on it and this
        // one: an 11-week streak, and over 90 days of history so every
        // 90-day line has somewhere to start.
        return demo(weeks: [3, 2, 3, 2] + Array(repeating: 4, count: 11) + [4], lapsed: args.contains("-lapsed"))
    }

    /// The demo's workouts (`DemoLog`): Monday, Wednesday, Friday and
    /// Saturday, the Training Max Waves week, `weeks[i]` of them in each
    /// week, the last week the current one. Only days already started count.
    private static func demo(weeks: [Int], lapsed: Bool) -> [WorkoutLog] {
        let cal = calendar
        // Train's walk (-demoAtHomeNow) pins the demo to Home's moment
        // (-homeNow), this week's workouts on the days -homeWeek trained,
        // so the day cards show the week the mockups draw. UI tests only.
        let pinned = ProcessInfo.processInfo.arguments.contains("-demoAtHomeNow")
        let now = pinned ? HomeDemo.now : Date.now
        var thisWeek = cal.dateInterval(of: .weekOfYear, for: now)?.start ?? now
        if lapsed { thisWeek = cal.date(byAdding: .day, value: -14, to: thisWeek) ?? thisWeek }
        let dayOffsets = [0, 2, 4, 5]
        let pinnedWeek: [Int]? = pinned ? HomeDemo.week.map { $0.trained.sorted() } : nil
        var days: [Date] = []
        for (w, count) in weeks.enumerated() {
            guard let start = cal.date(byAdding: .day, value: (w - weeks.count + 1) * 7, to: thisWeek) else { continue }
            let offsets: [Int] = (w == weeks.count - 1) ? (pinnedWeek ?? Array(dayOffsets.prefix(count))) : Array(dayOffsets.prefix(count))
            for offset in offsets {
                if let day = cal.date(byAdding: .day, value: offset, to: start) { days.append(day) }
            }
        }
        // Newest first: each workout starts at its own day's time, and one
        // that hasn't started yet is left out.
        var starts: [Date] = []
        for day in days.sorted(by: >) {
            let start = DemoLog.start(of: day, sessionsBack: starts.count, calendar: cal)
            if start <= now { starts.append(start) }
        }
        return DemoLog.build(dates: starts).logs
    }
}
