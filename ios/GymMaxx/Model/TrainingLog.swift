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
    /// Historical archive only. New sessions never set this field.
    var sleep: Double?
    /// "Bench 215 × 5", the best set, for the recap.
    var topSet: String?
    /// When it was finished; nil in logs saved before 3 Dec 2026.
    var finished: Date? = nil
    /// The workout's name ("Push Day", the program day's), as the Done
    /// screen showed it. Nil in logs saved before 3 Dec 2026, which still
    /// read: a missing key decodes as nil, so the store's version stays 1.
    var name: String? = nil
    /// Includes skipped and replaced prescriptions. Missing on earlier logs.
    var attempts: [LiftAttempt]? = nil
    var note: String? = nil
    /// Stable on resume and retry. A date remains a compatibility join for older data.
    var sessionID: UUID? = nil
    /// The exact non-Waves start this Finish intended to consume.
    var programID: String? = nil
    var programStartID: UUID? = nil
    var liveDecisions: [LiveCoach.Decision]? = nil
    var stopped: Bool? = nil
    /// Completed primary leg work. Recheck surviving row IDs after edits.
    var stepLegRows: [UUID]? = nil
    /// Wall times remain exact. Older receipts predate pause accounting.
    var pausedSeconds: TimeInterval? = nil
    /// Pounds used to calculate this workout's bodyweight volume. A zero
    /// means no bodyweight was available. Older receipts have no snapshot.
    var bodyWeightAtFinish: Int? = nil

    var trainingDuration: TimeInterval? {
        guard let finished else { return nil }
        let wall = finished.timeIntervalSince(date)
        let paused = pausedSeconds ?? 0
        guard wall.isFinite, paused.isFinite, paused >= 0, paused <= wall else { return nil }
        return wall - paused
    }
}

/// A week of training against your weekly target. Preserve old rest
/// credits when replaying historical streaks.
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
    static var store: HistoryStore<WorkoutLog> {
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

    // Raw storage is reserved for ownership checks and lossless writes.
    // Every consumer, including the plateau response scan, gets the same view.
    static var logs: [WorkoutLog] {
        let raw = storedLogs
        let held = SavedWorkout.resolvedHold(receipts: raw)
        guard !held.ids.isEmpty || !held.dates.isEmpty else { return raw }
        return raw.filter { !held.contains($0) }
    }

    static var storedLogs: [WorkoutLog] {
        LiftHistory.snapshotLogs ?? readLogs(snapshot: defaults.data(forKey: logKey))
    }

    static func readLogs(snapshot data: Data?) -> [WorkoutLog] {
        overlaid(rawLogs(snapshot: data))
    }

    /// UI tests only: the demo's workouts before any edit made in the test
    /// (`WorkoutEdit.demoLists`), which the demo sets are built from.
    static var demoBaseLogs: [WorkoutLog] {
        rawLogs(snapshot: defaults.data(forKey: logKey))
    }

    /// Build 28: in UI tests an edited or deleted demo workout reads as
    /// edited, with anything finished in the test since added on top.
    private static func overlaid(_ list: [WorkoutLog]) -> [WorkoutLog] {
        guard Motion.uiTesting, let edited = WorkoutEdit.demoLists else { return list }
        return edited.logs + list.filter { !WorkoutEdit.demoSeen.contains($0.date) }
    }

    private static func rawLogs(snapshot data: Data?) -> [WorkoutLog] {
        // Home, Progress and Profile read this many times a redraw, so the
        // decoded list is kept until the saved bytes, the first-workout
        // flag or the day change.
        let firstDone = defaults.object(forKey: "firstWorkoutDone") as? Bool
        let day = calendar.startOfDay(for: .now)
        if let c = cached, c.data == data, c.firstDone == firstDone, c.day == day { return c.list + testRun }
        // Decode the bytes used as the cache key. A second defaults read
        // can see another writer's receipt in the middle of a rollback.
        let list: [WorkoutLog]
        if Motion.uiTesting {
            // UI tests: the demo history, or what's saved, read without
            // writing anything.
            list = seededIfNeeded() ?? data.flatMap(store.decode) ?? []
        } else {
            // Real accounts only ever see what they logged. Saved bytes that
            // don't read are kept aside by the store and read as an empty
            // log; they're never written over.
            list = store.load(snapshot: data)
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
        var list = storedLogs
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
    static func setNote(_ note: String?, forWorkoutAt date: Date, sessionID: UUID? = nil,
                        previousNote: String? = nil) -> Bool {
        let clean = Notes.clean(note)
        if Motion.uiTesting {
            guard let i = testRun.firstIndex(where: { $0.date == date }) else { return false }
            testRun[i].note = clean
            return true
        }
        guard let source = HistoryCommit.Checked(store) else { return false }
        var list = source.items
        let matching = list.indices.filter { list[$0].date == date }
        guard matching.count == 1, let i = matching.first, !SavedWorkout.resolvedHold(receipts: list).contains(list[i]) else { return false }
        if let sessionID {
            guard list[i].sessionID == sessionID, list[i].note == previousNote,
                  !list.contains(where: { $0.date != date && $0.sessionID == sessionID }) else { return false }
        }
        guard list[i].note != clean else { return defaults.data(forKey: logKey) == source.prior }
        list[i].note = clean
        guard let change = source.replacing(list) else { return false }
        return change.apply()
    }

    /// New accounts start with an empty log.
    static func startFresh() { save([]) }

    // MARK: Weeks

    struct Summary {
        let weeks: [TrainingWeek]
        let streak: Int
        let freezes: Int
        var current: TrainingWeek? { weeks.last.flatMap { $0.state == .current ? $0 : nil } }
    }

    private static var restDays: [Date] {
        (defaults.array(forKey: restDaysKey) as? [Double] ?? []).map { Date(timeIntervalSince1970: $0) }
    }

    static func summary(now: Date = .now, weeksBack: Int = 12) -> Summary {
        summary(logs: logs, restDays: restDays, target: target, now: now, weeksBack: weeksBack)
    }

    static func summary(verifiedLogs: [WorkoutLog], now: Date) -> Summary {
        summary(logs: verifiedLogs, restDays: restDays, target: target, now: now, weeksBack: 12)
    }

    static func summary(logs: [WorkoutLog], restDays: [Date], target: Int, now: Date, weeksBack: Int) -> Summary {
        weeklySummary(logs: verifiedVisits(logs, now: now), restDays: restDays.filter { $0 <= now },
                      target: target, weekOf: now, weeksBack: weeksBack)
    }

    private static func weeklySummary(logs: [WorkoutLog], restDays: [Date], target: Int,
                                      weekOf: Date, weeksBack: Int) -> Summary {
        let cal = calendar
        guard let thisWeek = cal.dateInterval(of: .weekOfYear, for: weekOf)?.start else { return Summary(weeks: [], streak: 0, freezes: 0) }
        guard let first = logs.map(\.date).min(), let firstWeek = cal.dateInterval(of: .weekOfYear, for: first)?.start else {
            return Summary(weeks: [TrainingWeek(start: thisWeek, sessions: 0, target: target, state: .current)], streak: 0, freezes: 0)
        }
        var weeks: [TrainingWeek] = []
        var streak = 0, freezes = 0, sinceEarned = 0
        var start = firstWeek
        while start <= thisWeek {
            guard let end = cal.date(byAdding: .day, value: 7, to: start), end > start else { break }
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

    static var sessionCount: Int { verifiedVisits(logs, now: .now).count }

    /// Days since the last workout, nil with no history.
    /// Now; in a UI test pinned to Home's moment (-demoAtHomeNow), that
    /// moment, so a gap is counted from the same day the demo is built on
    /// and the walk doesn't turn into a comeback as real days pass.
    static var pinnedNow: Date {
        Motion.uiTesting && ProcessInfo.processInfo.arguments.contains("-demoAtHomeNow") ? HomeDemo.now : .now
    }

    static func daysSinceLast(now: Date = pinnedNow) -> Int? {
        // A future Start or contradictory Finish cannot hide an actual gap.
        // Retain the Start-only evidence in older logs.
        guard let last = verifiedVisits(logs, now: now).lazy.map(\.date).max() else { return nil }
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: last), to: calendar.startOfDay(for: now)).day
    }

    /// Build 21: the last workout of any kind by `now` (the date behind
    /// `daysSinceLast`), nil with no history. Breaks are counted from it.
    static func lastVisit(now: Date = pinnedNow) -> Date? {
        verifiedVisits(logs, now: now).lazy.map(\.date).max()
    }

    /// One date per visit and one visit per supplied session ID. Count
    /// conflicts before filtering by time so a future duplicate cannot
    /// make the remaining copy look trustworthy.
    static func verifiedVisits(_ list: [WorkoutLog], now: Date) -> [WorkoutLog] {
        var dates: [Date: Int] = [:]
        var sessions: [UUID: Int] = [:]
        for entry in list {
            dates[entry.date, default: 0] += 1
            if let id = entry.sessionID { sessions[id, default: 0] += 1 }
        }
        return list.filter { entry in
            dates[entry.date] == 1 && (entry.sessionID.map { sessions[$0] == 1 } ?? true) &&
                occurred(entry, by: now)
        }
    }

    /// A legacy entry may have only a Start. When a Finish is present,
    /// it must follow or equal the Start and be available at evaluation.
    nonisolated static func occurred(_ entry: WorkoutLog, by now: Date) -> Bool {
        guard entry.date <= now else { return false }
        return entry.finished.map { entry.date <= $0 && $0 <= now } ?? true
    }

    /// Candidate policy shared by the Home offer, reminder and progression hold.
    static let returnDays = 14
    static var isLapsed: Bool { (daysSinceLast() ?? 0) >= returnDays }

    // MARK: Monday recap

    struct Recap {
        let weekNumber: Int
        let sessions: Int
        let target: Int
        let streak: Int
        let volumeChange: Int
        let records: [String]
    }

    /// Last full week, Monday to Sunday.
    static func recap(now: Date = .now) -> Recap {
        let cal = calendar
        let thisWeek = cal.dateInterval(of: .weekOfYear, for: now)?.start ?? now
        let lastWeek = cal.date(byAdding: .day, value: -7, to: thisWeek) ?? thisWeek
        let before = cal.date(byAdding: .day, value: -7, to: lastWeek) ?? lastWeek
        let all = verifiedVisits(logs, now: now)
        let week = all.filter { $0.date >= lastWeek && $0.date < thisWeek }.sorted { $0.date < $1.date }
        let prior = all.filter { $0.date >= before && $0.date < lastWeek }
        let vol = week.reduce(0) { $0 + $1.volume }, priorVol = prior.reduce(0) { $0 + $1.volume }
        let change = priorVol > 0 ? Int((Double(vol - priorVol) / Double(priorVol) * 100).rounded()) : 0
        // Use the same attendance definition and historical rest credits
        // as the streak. Retain every session for volume, records and charts.
        // Select the prior week using evidence available now. A Sunday
        // workout ending on Monday still belongs to the week it started.
        let s = weeklySummary(logs: all, restDays: restDays.filter { $0 <= now }, target: target,
                              weekOf: lastWeek, weeksBack: 1)
        let days = Set(week.map { cal.startOfDay(for: $0.date) }).count
        let program = UserDefaults.standard.string(forKey: TodayWorkout.programKey) ?? ""
        let goal = recapTarget(yours: s.current?.target ?? target, program: ProgramRun.trainingDays(program),
                               since: ProgramRun.activeSince(program).map { cal.startOfDay(for: $0) }, week: lastWeek)
        return Recap(weekNumber: cal.component(.weekOfYear, from: lastWeek),
                     sessions: days, target: goal, streak: s.streak,
                     volumeChange: change, records: week.flatMap(\.records))
    }

    /// The goal last week was counted against: the program's own days when
    /// you were on it for all of that week, as Home counted it then; your
    /// own goal for a week that was (even partly) before it.
    nonisolated static func recapTarget(yours: Int, program: Int?, since: Date?, week: Date) -> Int {
        guard let program, let since, since <= week else { return yours }
        return program
    }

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
        // The walk's -demoAtHomeNow pins the demo to Home's moment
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

extension TrainingLog {
    /// A skipped occurrence blocks reuse of an earlier qualification.
    /// Absence leaves no workout entry. A newer attempt supplies its own verdict.
    static func skipped(_ id: String, since date: Date) -> Bool {
        logs.contains { log in
            log.date > date && log.attempts?.contains {
                $0.request.occurrence == id && !$0.request.program && $0.done.isEmpty
            } == true
        }
    }
}
