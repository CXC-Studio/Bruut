import Foundation
import HealthKit
import Observation

// Steps (section 30): one number you can trust, goals that know you lift,
// and the walking a cut quietly takes away. Everything stays on the phone.

/// Why today's goal is what it is.
nonisolated enum StepDayKind: String, Codable, Hashable, Sendable, CaseIterable {
    case normal, legDay, lowSleep, sick, save

    var short: String {
        switch self {
        case .normal: "Normal"
        case .legDay: "Leg day"
        case .lowSleep: "Low sleep"
        case .sick: "Sick"
        case .save: "Save"
        }
    }
}

/// Lifting phase, which sets the step floor.
nonisolated enum StepPhase: String, Codable, Hashable, Sendable, CaseIterable, Identifiable {
    case cut = "Cut", maintain = "Maintain", bulk = "Bulk"
    var id: String { rawValue }

    /// Coaches set a higher floor on a cut because walking drops with
    /// calories, and a lighter one on a bulk so steps don't eat the surplus.
    var floor: Int {
        switch self {
        case .cut: 10_000
        case .maintain: 8_000
        case .bulk: 7_000
        }
    }
}

/// One day of steps against the goal that day had. Goals only ever apply
/// forward, so a past day keeps the goal it was judged by.
nonisolated struct StepDay: Identifiable, Hashable, Sendable {
    let date: Date
    let steps: Int
    let goal: Int
    var kind: StepDayKind = .normal
    var id: Date { date }

    var hit: Bool { kind == .sick || kind == .save || (goal > 0 && steps >= goal) }
}

/// Today, hour by hour, and where the count came from.
nonisolated struct StepToday: Hashable, Sendable {
    /// 24 entries, midnight first.
    var hours: [Int]
    var watch: Int
    var phone: Int
    var miles: Double
    var floors: Int
    var activeKcal: Int

    var total: Int { hours.reduce(0, +) }
}

/// Fitbit's loved hourly nudge.
enum StepRules {
    static let hourTarget = 250
    /// Rough walking cost, kcal per step per lb of bodyweight. Shown only as
    /// "roughly", never as a precise burn.
    static let kcalPerStepPerLb = 0.0003
}

// MARK: - Goals that know you lift

enum StepGoal {
    /// Today's goal from the floor and the day, with the one line that says why.
    static func goal(floor: Int, kind: StepDayKind) -> (goal: Int, reason: String) {
        switch kind {
        case .normal, .save:
            return (floor, "Your floor for this phase. Raise it 500 a week if the scale stalls.")
        case .legDay:
            let g = rounded(Double(floor) * 0.7)
            return (g, "Legs recovering. \(g.formatted()) keeps blood moving and still counts as a full day.")
        case .lowSleep:
            let g = rounded(Double(floor) * 0.85)
            return (g, "Short night, so the goal is trimmed to \(g.formatted()).")
        case .sick:
            return (0, "Sick mode. Goals and the streak are paused until you turn it off.")
        }
    }

    private static func rounded(_ v: Double) -> Int { Int((v / 500).rounded()) * 500 }

    /// What today is, from Settings and what you lifted and slept.
    static func todayKind(sick: Bool, legsRecovering: Bool, lastSleep: Double?) -> StepDayKind {
        if sick { return .sick }
        if let arg = ProcessInfo.processInfo.arguments.firstIndex(of: "-stepDay"),
           ProcessInfo.processInfo.arguments.indices.contains(arg + 1),
           let k = StepDayKind(rawValue: ProcessInfo.processInfo.arguments[arg + 1]) { return k }
        if legsRecovering { return .legDay }
        if let s = lastSleep, s < 6 { return .lowSleep }
        return .normal
    }
}

// MARK: - Reading Apple Health

protocol StepsReader {
    func requestAccess() async throws
    func today() async throws -> StepToday?
    /// Daily totals, oldest first, for the last `count` days including today.
    func days(_ count: Int) async throws -> [(Date, Int)]
    /// Yesterday's steps up to this time of day, for "better than yesterday".
    func yesterdaySoFar() async throws -> Int?
}

extension StepsReader {
    func yesterdaySoFar() async throws -> Int? { nil }
}

/// Apple Health. Statistics queries merge the Watch and the iPhone, so a
/// step is never counted twice, which is why other apps disagree with Health.
struct HealthKitSteps: StepsReader {
    private let store = HKHealthStore()
    private let steps = HKQuantityType(.stepCount)
    private let distance = HKQuantityType(.distanceWalkingRunning)
    private let flights = HKQuantityType(.flightsClimbed)
    private let energy = HKQuantityType(.activeEnergyBurned)

    func requestAccess() async throws {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        try await store.requestAuthorization(toShare: [], read: [steps, distance, flights, energy])
    }

    func today() async throws -> StepToday? {
        guard HKHealthStore.isHealthDataAvailable() else { return nil }
        let cal = Calendar.current
        let start = cal.startOfDay(for: .now)
        let range = HKQuery.predicateForSamples(withStart: start, end: .now)
        let hourly = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: steps, predicate: range),
            options: .cumulativeSum, anchorDate: start, intervalComponents: DateComponents(hour: 1))
        let collection = try await hourly.result(for: store)
        var hours = Array(repeating: 0, count: 24)
        collection.enumerateStatistics(from: start, to: .now) { stats, _ in
            let h = cal.component(.hour, from: stats.startDate)
            hours[h] = Int(stats.sumQuantity()?.doubleValue(for: .count()) ?? 0)
        }

        // Where it came from: the Watch share and the rest, after merging.
        let bySource = HKStatisticsQueryDescriptor(predicate: .quantitySample(type: steps, predicate: range),
                                                   options: [.cumulativeSum, .separateBySource])
        var watch = 0
        if let stats = try await bySource.result(for: store) {
            for source in stats.sources ?? [] where source.bundleIdentifier.lowercased().contains("watch") {
                watch += Int(stats.sumQuantity(for: source)?.doubleValue(for: .count()) ?? 0)
            }
        }
        let total = hours.reduce(0, +)
        let miles = try await sum(distance, range, .mile())
        let floors = try await sum(flights, range, .count())
        let kcal = try await sum(energy, range, .kilocalorie())
        return StepToday(hours: hours, watch: min(watch, total), phone: max(0, total - watch),
                         miles: miles, floors: Int(floors), activeKcal: Int(kcal))
    }

    func days(_ count: Int) async throws -> [(Date, Int)] {
        guard HKHealthStore.isHealthDataAvailable() else { return [] }
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        guard let from = cal.date(byAdding: .day, value: -(count - 1), to: today) else { return [] }
        let range = HKQuery.predicateForSamples(withStart: from, end: .now)
        let daily = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: steps, predicate: range),
            options: .cumulativeSum, anchorDate: from, intervalComponents: DateComponents(day: 1))
        let collection = try await daily.result(for: store)
        var out: [(Date, Int)] = []
        collection.enumerateStatistics(from: from, to: .now) { stats, _ in
            out.append((stats.startDate, Int(stats.sumQuantity()?.doubleValue(for: .count()) ?? 0)))
        }
        return out
    }

    func yesterdaySoFar() async throws -> Int? {
        guard HKHealthStore.isHealthDataAvailable() else { return nil }
        let cal = Calendar.current
        let now = Date.now
        guard let start = cal.date(byAdding: .day, value: -1, to: cal.startOfDay(for: now)),
              let end = cal.date(byAdding: .day, value: -1, to: now) else { return nil }
        let range = HKQuery.predicateForSamples(withStart: start, end: end)
        let total = try await sum(steps, range, .count())
        return Int(total)
    }

    private func sum(_ type: HKQuantityType, _ range: NSPredicate, _ unit: HKUnit) async throws -> Double {
        let q = HKStatisticsQueryDescriptor(predicate: .quantitySample(type: type, predicate: range), options: .cumulativeSum)
        return try await q.result(for: store)?.sumQuantity()?.doubleValue(for: unit) ?? 0
    }
}

/// The mockup's day, for the simulator and screenshots.
struct MockSteps: StepsReader {
    func requestAccess() async throws {}

    /// The mockup's day (water-steps.html, Steps): 7,412 by 6:42 PM, the
    /// hour now still going. The hours slide so the day ends on the hour
    /// it is: the walk's moment (-homeNow), so both phones and every run
    /// show the same day whatever the machine's clock says.
    func today() async throws -> StepToday? {
        let mockup = [0, 0, 0, 0, 0, 0, 60, 720, 880, 310, 260, 640, 1_280, 420, 350, 290, 910, 1_204, 88, 0, 0, 0, 0, 0]
        let now = Calendar.current.component(.hour, from: HomeDemo.now)
        let shift = 18 - now
        var hours = (0..<24).map { (h: Int) -> Int in
            let i = h + shift
            return (h <= now && mockup.indices.contains(i)) ? mockup[i] : 0
        }
        // A big day for screenshots: past 2x the goal and a new best.
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-stepsBest") { hours = hours.map { $0 * 27 / 10 } }
        // Or a set count (-stepsToday 312), all in the hour now: an early
        // day for the screenshot walk.
        // A phone that never shared steps (-stepsNone): nothing at all.
        if args.contains("-stepsNone") { return StepToday(hours: Array(repeating: 0, count: 24), watch: 0, phone: 0, miles: 0, floors: 0, activeKcal: 0) }
        if let i = args.firstIndex(of: "-stepsToday"), i + 1 < args.count, let n = Int(args[i + 1]), n >= 0 {
            hours = Array(repeating: 0, count: 24)
            hours[min(23, max(0, now))] = n
        }
        let total = hours.reduce(0, +)
        let miles = (Double(total) / 2_180 * 10).rounded() / 10
        return StepToday(hours: hours, watch: max(0, total - 1_211), phone: min(total, 1_211), miles: miles, floors: 6, activeKcal: 312)
    }

    /// The demo yesterday was a little slower by this time.
    func yesterdaySoFar() async throws -> Int? { 6_800 }

    func days(_ count: Int) async throws -> [(Date, Int)] {
        if ProcessInfo.processInfo.arguments.contains("-stepsNone") { return [] }
        // Ten weeks with a cut starting about eight weeks back: walking
        // drifts down, dips after leg days, one big Saturday.
        let pattern = [11_240, 12_010, 7_180, 10_420, 9_880, 14_300, 8_120,
                       10_950, 11_380, 6_940, 10_210, 10_030, 21_480, 7_420]
        let cal = Calendar.current
        let today = cal.startOfDay(for: HomeDemo.now)
        return (0..<count).map { back in
            let i = count - 1 - back
            let date = cal.date(byAdding: .day, value: -back, to: today) ?? today
            let drift = 1 - min(0.24, Double(max(0, 56 - back)) / 56 * 0.24)
            var v = Int(Double(pattern[i % pattern.count]) * (back < 56 ? drift : 1))
            if back == 0 { v = 7_412 }
            return (date, v)
        }
    }
}

// MARK: - The store

/// Today's steps, the last ten weeks, the streak and the cut check.
@Observable
final class StepsStore {
    static let shared = StepsStore()
    static let phaseKey = "stepPhase"
    static let floorKey = "stepFloor"
    static let sickKey = "stepSick"
    static let savesKey = "stepSavesUsed"

    private(set) var today = StepToday(hours: Array(repeating: 0, count: 24), watch: 0, phone: 0, miles: 0, floors: 0, activeKcal: 0)
    private(set) var history: [StepDay] = []
    private(set) var loaded = false
    /// Yesterday's steps up to this time of day, when Health has them.
    private(set) var yesterdaySoFar: Int?

    private var defaults: UserDefaults { .standard }

    /// The phase you picked here, else the one your goal means
    /// (`TrainingGoal`): a cut, and its 10,000 floor, only when you're
    /// losing fat; 8,000 to maintain.
    var phase: StepPhase {
        get { StepPhase(rawValue: defaults.string(forKey: Self.phaseKey) ?? "") ?? TrainingGoal.stepPhase(TrainingGoal.bodyGoal(defaults)) }
        set { defaults.set(newValue.rawValue, forKey: Self.phaseKey) }
    }

    /// The floor you set, or the phase's default.
    var floor: Int {
        get { (defaults.object(forKey: Self.floorKey) as? Int) ?? phase.floor }
        set { defaults.set(newValue, forKey: Self.floorKey) }
    }

    var sick: Bool {
        get { defaults.bool(forKey: Self.sickKey) }
        set { defaults.set(newValue, forKey: Self.sickKey) }
    }

    var kind: StepDayKind {
        StepGoal.todayKind(sick: sick,
                           legsRecovering: legsRecovering,
                           lastSleep: Recovery.shared.lastNight?.sleep)
    }

    var goal: (goal: Int, reason: String) { StepGoal.goal(floor: floor, kind: kind) }

    /// A heavy lower-body session finished in the last 36 hours.
    static let heavyLegsKey = "heavyLegsAt"
    var legsRecovering: Bool {
        guard let at = defaults.object(forKey: Self.heavyLegsKey) as? Date else { return false }
        return Date.now.timeIntervalSince(at) < 36 * 3600
    }

    /// Goals apply forward: each day's goal is kept the day it's set, so
    /// changing the floor never rewrites history or breaks the streak.
    private static let goalLogKey = "stepGoalLog"
    /// The goal log's key for a day.
    func dayKey(_ d: Date) -> String { d.formatted(.iso8601.year().month().day()) }
    private func loggedGoal(_ d: Date) -> Int? { (defaults.dictionary(forKey: Self.goalLogKey) as? [String: Int])?[dayKey(d)] }
    /// Every goal kept so far, by `dayKey`. Read once for long histories:
    /// each read decodes the whole log.
    var goalLog: [String: Int] { (defaults.dictionary(forKey: Self.goalLogKey) as? [String: Int]) ?? [:] }
    private func logGoal(_ g: Int) {
        var log = (defaults.dictionary(forKey: Self.goalLogKey) as? [String: Int]) ?? [:]
        log[dayKey(.now)] = g
        defaults.set(log, forKey: Self.goalLogKey)
    }

    var count: Int { today.total }
    /// Apple Health has shared steps: today or any day of the ten weeks.
    /// Without any (no permission, or a phone that never counted) Steps
    /// shows its no-data state.
    var hasSteps: Bool { count > 0 || history.contains { $0.steps > 0 } }
    var best: StepDay? { history.filter { !Calendar.current.isDateInToday($0.date) }.max { $0.steps < $1.steps } }
    var isNewBest: Bool { count > (best?.steps ?? .max) }

    private var reader: any StepsReader {
        // A phone without Health gets zeros, never the sample day.
        Motion.uiTesting ? MockSteps() : HealthKitSteps()
    }

    func connect() async {
        try? await reader.requestAccess()
        await refresh()
    }

    func refresh() async {
        if let t = try? await reader.today() { today = t }
        if let y = try? await reader.yesterdaySoFar() { yesterdaySoFar = y }
        let days = (try? await reader.days(70)) ?? []
        let cal = Calendar.current
        history = days.enumerated().map { i, d in
            // Demo history marks leg-recovery days and one free save, so the
            // streak reads the way it would for a lifter.
            let weekday = cal.component(.weekday, from: d.0)
            var kind: StepDayKind = .normal
            if !(reader is HealthKitSteps) {
                if weekday == 5 { kind = .legDay }
                if i == days.count - 3 { kind = .save }
            }
            let g = loggedGoal(d.0) ?? StepGoal.goal(floor: floor, kind: kind).goal
            return StepDay(date: d.0, steps: d.1, goal: g, kind: kind)
        }
        if let last = history.indices.last, cal.isDateInToday(history[last].date) {
            history[last] = StepDay(date: history[last].date, steps: count, goal: goal.goal, kind: kind)
        }
        logGoal(goal.goal)
        loaded = true
        saveWidget()
    }

    // MARK: Streak: 5 of 7 keeps the week

    /// Full weeks in a row, Monday to Sunday, with 5 or more days hit.
    /// Leg-recovery days, sick days and saves all count.
    var streak: Int {
        let cal = TrainingLog.calendar
        guard let thisWeek = cal.dateInterval(of: .weekOfYear, for: .now)?.start else { return 0 }
        var weeks = 0
        var start = cal.date(byAdding: .weekOfYear, value: -1, to: thisWeek) ?? thisWeek
        while true {
            let end = cal.date(byAdding: .day, value: 7, to: start) ?? start
            let days = history.filter { $0.date >= start && $0.date < end }
            guard days.count == 7, days.filter(\.hit).count >= 5 else { break }
            weeks += 1
            start = cal.date(byAdding: .weekOfYear, value: -1, to: start) ?? start
        }
        // This week counts once it's safe.
        let current = history.filter { $0.date >= thisWeek }
        if current.filter(\.hit).count >= 5 { weeks += 1 }
        return weeks
    }

    /// Two free saves a month, never sold.
    var savesLeft: Int {
        let cal = Calendar.current
        let used = history.filter { $0.kind == .save && cal.isDate($0.date, equalTo: .now, toGranularity: .month) }.count
        return max(0, 2 - used)
    }

    var lastSeven: [StepDay] { Array(history.suffix(7)) }

    // MARK: Steps on a cut

    /// Seven-day average now against the week before the cut began.
    struct CutCheck {
        let before: Int
        let now: Int
        let since: Date
        var drop: Int { before - now }
        var percent: Int { before > 0 ? Int((Double(drop) / Double(before) * 100).rounded()) : 0 }
        func kcal(weight: Double) -> Int { Int((Double(drop) * StepRules.kcalPerStepPerLb * weight / 10).rounded()) * 10 }
    }

    /// Only when the cut is a few weeks in and walking fell more than 10%.
    var cutCheck: CutCheck? {
        guard phase == .cut, history.count >= 63 else { return nil }
        let cutStart = history[history.count - 57].date
        let before = history[(history.count - 63)..<(history.count - 56)].map(\.steps)
        let now = history.suffix(8).dropLast().map(\.steps)
        let b = before.reduce(0, +) / max(1, before.count), n = now.reduce(0, +) / max(1, now.count)
        guard b > 0, Double(b - n) / Double(b) > 0.1 else { return nil }
        return CutCheck(before: b, now: n, since: cutStart)
    }

    var weekAverage: Int {
        let w = history.suffix(8).dropLast()
        return w.isEmpty ? 0 : w.map(\.steps).reduce(0, +) / w.count
    }

    var priorWeekAverage: Int {
        let w = history.dropLast(8).suffix(7)
        return w.isEmpty ? 0 : w.map(\.steps).reduce(0, +) / w.count
    }

    // MARK: Lock Screen

    private func saveWidget() {
        var snap = WidgetSnapshot.load()
        snap.steps = count
        snap.stepGoal = goal.goal
        snap.stepHours = today.hours
        snap.save()
    }
}
