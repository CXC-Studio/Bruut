import Foundation
import HealthKit
import Observation

// Apple Health observations and locally chosen step goals.

/// Why today's goal is what it is.
nonisolated enum StepDayKind: String, Codable, Hashable, Sendable, CaseIterable {
    // lowSleep is retained for decoding older records only.
    case normal, legDay, lowSleep, sick, save

    var short: String {
        switch self {
        case .normal: "Normal"
        case .legDay: "Leg day"
        case .lowSleep: "Earlier goal"
        case .sick: "Paused"
        case .save: "Save"
        }
    }
}

/// Legacy phase keys. The step floor is no longer derived from a diet goal.
nonisolated enum StepPhase: String, Codable, Hashable, Sendable, CaseIterable, Identifiable {
    case cut = "Cut", maintain = "Maintain", bulk = "Bulk"
    var id: String { rawValue }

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
    var miles: Double?
    var floors: Int
    var hourMask: Set<Int>? = nil

    var total: Int { hours.reduce(0, +) }
}

/// Fitbit's loved hourly nudge.
enum StepRules {
    static let hourTarget = 250
}

// MARK: - Goals that know you lift

enum StepGoal {
    /// Today's goal from the floor and the day, with the one line that says why.
    static func goal(floor: Int, kind: StepDayKind, adjustAfterLegs: Bool = false) -> (goal: Int, reason: String) {
        let floor = StepAdjustment.floor(floor)
        switch kind {
        case .normal, .save, .lowSleep:
            return (floor, "Your current step floor.")
        case .legDay:
            guard adjustAfterLegs else { return (floor, "Your current step floor.") }
            let g = StepAdjustment.lowered(floor)
            return (g, "A lighter step goal after leg training. \(g.formatted()) still counts as a full day.")
        case .sick:
            return (0, "Step goal paused. This setting only affects steps.")
        }
    }

    /// Why today's goal is lower, on the page itself: "Legs yesterday. Goal
    /// is 5,500 until 7:12 PM." `finish` is when that workout ended.
    static func legLine(goal: Int, finish: Date?, now: Date, calendar cal: Calendar) -> String {
        guard let finish else { return "Goal is \(goal.formatted()) after leg training." }
        let end = finish.addingTimeInterval(StepAdjustment.window)
        func back(_ date: Date) -> Int {
            cal.dateComponents([.day], from: cal.startOfDay(for: date), to: cal.startOfDay(for: now)).day ?? 0
        }
        let when = switch back(finish) {
        case 0: "today"
        case 1: "yesterday"
        default: "on " + finish.formatted(.dateTime.weekday(.wide))
        }
        let until = end.formatted(date: .omitted, time: .shortened) + (back(end) == -1 ? " tomorrow" : "")
        return "Legs \(when). Goal is \(goal.formatted()) until \(until)."
    }

    /// A step goal never depends on sleep availability, duration or a score.
    static func todayKind(sick: Bool, legsRecovering: Bool, adjustAfterLegs: Bool = false) -> StepDayKind {
        if sick { return .sick }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-uiTesting"),
           let arg = ProcessInfo.processInfo.arguments.firstIndex(of: "-stepDay"),
           ProcessInfo.processInfo.arguments.indices.contains(arg + 1),
           let k = StepDayKind(rawValue: ProcessInfo.processInfo.arguments[arg + 1]), k != .lowSleep,
           k != .legDay || adjustAfterLegs { return k }
        #endif
        return adjustAfterLegs && legsRecovering ? .legDay : .normal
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

/// Apple Health statistics provide the aggregate. They do not give a reliable split by device.
struct HealthKitSteps: StepsReader {
    private let store = HKHealthStore()
    private let steps = HKQuantityType(.stepCount)
    private let flights = HKQuantityType(.flightsClimbed)

    func requestAccess() async throws {
        guard ExternalAccess.featuresOn, HKHealthStore.isHealthDataAvailable() else { return }
        try await store.requestAuthorization(toShare: [], read: Set(HealthAsk.read.map { $0.objectType }))
    }

    func today() async throws -> StepToday? {
        // The hours and miles as the widgets and the background wake-ups
        // read them (TodaySteps): one day boundary, one count. Nil when
        // Health can't be read.
        let now = Date.now
        guard let reading = await TodaySteps.read(now: now, calendar: .current, store: store) else { return nil }
        guard ExternalAccess.featuresOn, HealthAccess.shared.asked, !Task.isCancelled else { return nil }
        let hours = reading.hours
        let range = HKQuery.predicateForSamples(withStart: reading.day, end: now)

        // The aggregate does not identify an exact device split.
        // An unavailable optional metric must not suppress valid steps.
        let raw = (try? await sum(flights, range, .count())) ?? 0
        let floors = raw > 0 && raw < Double(Int.max) ? Int(raw) : 0
        guard ExternalAccess.featuresOn, HealthAccess.shared.asked, !Task.isCancelled else { return nil }
        return StepToday(hours: hours, watch: 0, phone: 0,
                         miles: reading.miles, floors: floors, hourMask: reading.hourMask)
    }

    func days(_ count: Int) async throws -> [(Date, Int)] {
        guard ExternalAccess.featuresOn, HealthAccess.shared.asked, HKHealthStore.isHealthDataAvailable() else { return [] }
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
            if let n = stats.sumQuantity()?.doubleValue(for: .count()),
               n.isFinite, n >= 0, n < Double(Int.max / 24) {
                out.append((stats.startDate, Int(n)))
            }
        }
        return out
    }

    func yesterdaySoFar() async throws -> Int? {
        guard ExternalAccess.featuresOn, HealthAccess.shared.asked, HKHealthStore.isHealthDataAvailable() else { return nil }
        let cal = Calendar.current
        let now = Date.now
        guard let start = cal.date(byAdding: .day, value: -1, to: cal.startOfDay(for: now)),
              let end = cal.date(byAdding: .day, value: -1, to: now) else { return nil }
        let range = HKQuery.predicateForSamples(withStart: start, end: end)
        let q = HKStatisticsQueryDescriptor(predicate: .quantitySample(type: steps, predicate: range), options: .cumulativeSum)
        guard let n = try await q.result(for: store)?.sumQuantity()?.doubleValue(for: .count()),
              n.isFinite, n >= 0, n < Double(Int.max / 24) else { return nil }
        return Int(n)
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
        if args.contains("-stepsNone") { return nil }
        if let i = args.firstIndex(of: "-stepsToday"), i + 1 < args.count, let n = Int(args[i + 1]), n >= 0 {
            hours = Array(repeating: 0, count: 24)
            hours[min(23, max(0, now))] = n
        }
        let total = hours.reduce(0, +)
        let miles = (Double(total) / 2_180 * 10).rounded() / 10
        return StepToday(hours: hours, watch: max(0, total - 1_211), phone: min(total, 1_211), miles: miles, floors: 6)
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

/// Today's steps, the last ten weeks and the streak.
@Observable
final class StepsStore {
    static let shared = StepsStore()
    static let phaseKey = "stepPhase"
    static let floorKey = "stepFloor"
    static let sickKey = "stepSick"
    static let heavyLegsKey = "heavyLegsAt"

    private(set) var today = StepToday(hours: Array(repeating: 0, count: 24), watch: 0, phone: 0, miles: nil, floors: 0)
    private(set) var history: [StepDay] = []
    private(set) var loaded = false
    private var readingDay: Date?

    /// A completed query without a sample is not a measured zero.
    var hasTodayReading: Bool {
        guard loaded, let readingDay, ExternalAccess.featuresOn,
              Motion.uiTesting || HealthAccess.shared.asked else { return false }
        return readingDay == Calendar.current.startOfDay(for: .now)
    }
    /// Yesterday's steps up to this time of day, when Health has them.
    private(set) var yesterdaySoFar: Int?

    private var defaults: UserDefaults { .standard }

    private var ledger = StepLedger()
    private(set) var legFinish: Date?
    private(set) var goalSaveFailed = false
    private(set) var revision = 0
    var targets: [String: StepTarget] { ledger.days }

    var floor: Int {
        get {
            _ = revision
            return StepAdjustment.floor(defaults.object(forKey: Self.floorKey) as? Int ?? 8_000)
        }
        set {
            guard (4_000...20_000).contains(newValue) else { return }
            defaults.set(newValue, forKey: Self.floorKey)
            updateLegGoal()
        }
    }

    /// Always off until chosen in step settings. Never infer from a leg
    /// session, old step target, or an Apple Health authorization.
    var adjustAfterLegs: Bool {
        get {
            _ = revision
            #if DEBUG
            if Motion.uiTesting, ProcessInfo.processInfo.arguments.contains("-stepLegOptIn") { return true }
            #endif
            return StepAdjustment.enabled(in: defaults)
        }
        set {
            StepAdjustment.setEnabled(newValue, in: defaults)
            updateLegGoal()
        }
    }

    var sick: Bool {
        get { _ = revision; return defaults.bool(forKey: Self.sickKey) }
        set {
            defaults.set(newValue, forKey: Self.sickKey)
            updateLegGoal()
        }
    }

    func dayKey(_ date: Date) -> String { StepLedger.dayKey(date, calendar: .current) }

    var legsRecovering: Bool { adjustAfterLegs && StepAdjustment.active(finish: legFinish, at: .now) }
    private var underlyingKind: StepDayKind {
        StepGoal.todayKind(sick: sick, legsRecovering: legsRecovering, adjustAfterLegs: adjustAfterLegs)
    }
    var kind: StepDayKind {
        if !sick, ledger.days[dayKey(.now)]?.saved == true { return .save }
        return underlyingKind
    }
    var personalGoal: Int? { ledger.days[dayKey(.now)]?.personalGoal }

    var usualGoal: Int {
        StepGoal.goal(floor: floor, kind: underlyingKind, adjustAfterLegs: adjustAfterLegs).goal
    }

    func chooseGoalForToday(_ value: Int?) {
        guard value == nil || StepAdjustment.personal(value, base: usualGoal) != nil else { return }
        recordGoal(replacePersonal: true, personal: value)
    }

    var goal: (goal: Int, reason: String) {
        var result = StepGoal.goal(floor: floor, kind: underlyingKind, adjustAfterLegs: adjustAfterLegs)
        if let adjusted = StepAdjustment.personal(personalGoal, base: result.goal) {
            result = (adjusted, "Your choice for today. Your usual settings resume at local midnight.")
        }
        guard kind == .save else { return result }
        return (result.goal, "Saved for your streak today. " + result.reason)
    }

    /// The page's line for a goal lowered after legs; nil on any other day,
    /// and when you chose today's goal yourself.
    var legLine: String? {
        guard kind == .legDay, personalGoal == nil else { return nil }
        return StepGoal.legLine(goal: goal.goal, finish: legFinish, now: .now, calendar: .current)
    }

    /// Called after a completed workout and when re-reading history.
    func updateLegGoal(publish: Bool = true) {
        guard TrainingMode.canTrain, !GymMaxxApp.hostsUnitTests else { return }
        let enabled = adjustAfterLegs
        if ExternalAccess.featuresOn && !Motion.uiTesting { StepAdjustment.setEnabled(enabled, in: TrainingMode.store) }
        if enabled {
            legFinish = StepLegWork.latest(logs: TrainingLog.logs, rows: LiftHistory.all,
                                           legacy: defaults.object(forKey: Self.heavyLegsKey) as? Date, now: .now)
        } else {
            legFinish = nil
        }
        recordGoal(publish: publish)
    }

    private func recordGoal(save: Bool = false, publish: Bool = true, replacePersonal: Bool = false, personal: Int? = nil) {
        let now = Date.now
        let calendar = Calendar.current
        let key = dayKey(now)
        let current = Motion.uiTesting ? ledger : StepLedger.read(defaults, calendar: calendar)
        guard var current else { goalWriteFailed(publish: publish); return }
        let wasSaved = current.days[key]?.saved == true
        if save && (wasSaved || current.savesLeft(on: now, calendar: calendar) == 0) { return }
        let kind = underlyingKind
        let selected = replacePersonal ? personal : current.days[key]?.personalGoal
        let base = StepGoal.goal(floor: floor, kind: kind, adjustAfterLegs: adjustAfterLegs).goal
        let target = StepTarget(goal: StepAdjustment.personal(selected, base: base) ?? base,
                                kind: kind, saved: save || wasSaved, personalGoal: selected)
        if Motion.uiTesting {
            current.days[key] = target
            ledger = current
        } else {
            guard let next = StepLedger.write(target, date: now, calendar: calendar, defaults: defaults)
            else { goalWriteFailed(publish: publish); return }
            ledger = next
        }
        goalSaveFailed = false
        revision += 1
        if publish {
            if let index = history.lastIndex(where: { calendar.isDate($0.date, inSameDayAs: now) }) {
                history[index] = StepDay(date: history[index].date, steps: count,
                                         goal: target.goal, kind: target.effectiveKind)
            }
            if ExternalAccess.featuresOn { HomeWidgets.publishSteps() }
        }
    }

    private func goalWriteFailed(publish: Bool) {
        goalSaveFailed = true
        revision += 1
        if publish && ExternalAccess.featuresOn { HomeWidgets.publishSteps() }
    }

    var savesLeft: Int { ledger.savesLeft(on: .now, calendar: .current) }
    var canSaveToday: Bool {
        hasTodayReading && !goalSaveFailed && kind != .sick && kind != .save &&
            savesLeft > 0 && count < goal.goal
    }

    func saveToday() {
        guard canSaveToday else { return }
        recordGoal(save: true)
    }

    var count: Int { hasTodayReading ? today.total : 0 }
    /// Apple Health has shared steps: today or any day of the ten weeks.
    /// Without any (no permission, or a phone that never counted) Steps
    /// shows its no-data state.
    var hasSteps: Bool { hasTodayReading || !history.isEmpty }
    var best: StepDay? { history.filter { !Calendar.current.isDateInToday($0.date) }.max { $0.steps < $1.steps } }
    var isNewBest: Bool { count > (best?.steps ?? .max) }

    private var reader: any StepsReader {
        // No Health means no reading. Only the test walk can select the sample.
        Motion.uiTesting ? MockSteps() : HealthKitSteps()
    }

    func connect() async {
        guard ExternalAccess.featuresOn else { return }
        await HealthAccess.shared.connect()
        await refresh()
    }

    @ObservationIgnored private var refreshID = UUID()

    func clearCachedReadings() {
        refreshID = UUID()
        readingDay = nil
        ledger = StepLedger()
        legFinish = nil
        goalSaveFailed = false
        today = StepToday(hours: Array(repeating: 0, count: 24), watch: 0, phone: 0, miles: nil, floors: 0)
        yesterdaySoFar = nil
        history = []
        loaded = false
    }

    func refresh() async {
        guard ExternalAccess.featuresOn else {
            clearCachedReadings()
            // Preferences and the local ledger do not require a step reading.
            updateLegGoal(publish: false)
            return
        }
        updateLegGoal(publish: false)
        guard Motion.uiTesting || HealthAccess.shared.asked else { return }
        let ticket = UUID()
        refreshID = ticket
        let source = reader
        let began = Calendar.current.startOfDay(for: .now)
        let nextToday = try? await source.today()
        guard ticket == refreshID, ExternalAccess.featuresOn, !Task.isCancelled else { return }
        let previous = try? await source.yesterdaySoFar()
        guard ticket == refreshID, ExternalAccess.featuresOn, !Task.isCancelled else { return }
        let days = (try? await source.days(70)) ?? []
        guard ticket == refreshID, ExternalAccess.featuresOn, !Task.isCancelled else { return }
        guard began == Calendar.current.startOfDay(for: .now) else { clearCachedReadings(); return }
        // A missing reading must never re-publish an earlier day's count.
        readingDay = nextToday == nil ? nil : began
        today = nextToday ?? StepToday(hours: Array(repeating: 0, count: 24),
                                      watch: 0, phone: 0, miles: nil, floors: 0)
        yesterdaySoFar = previous
        let cal = Calendar.current
        history = days.sorted { $0.0 < $1.0 }.enumerated().map { i, d in
            // Demo history marks leg-recovery days and one free save, so the
            // streak reads the way it would for a lifter.
            let weekday = cal.component(.weekday, from: d.0)
            let target = ledger.days[dayKey(d.0)]
            var kind: StepDayKind = target?.effectiveKind ?? .normal
            if Motion.uiTesting {
                if weekday == 5 && adjustAfterLegs { kind = .legDay }
                if i == days.count - 3 { kind = .save }
            }
            let g = target?.goal ?? (Motion.uiTesting ? StepGoal.goal(floor: floor, kind: kind, adjustAfterLegs: adjustAfterLegs).goal : 0)
            return StepDay(date: d.0, steps: d.1, goal: g, kind: kind)
        }
        history.removeAll { cal.isDateInToday($0.date) }
        if let nextToday {
            history.append(StepDay(date: began, steps: nextToday.total, goal: goal.goal, kind: kind))
        }
        loaded = true
        revision += 1
        HomeWidgets.publishSteps()
    }

    // MARK: Streak: 5 of 7 keeps the week

    /// Full weeks in a row, Monday to Sunday, with 5 or more days hit.
    /// Leg-recovery days, sick days and saves all count.
    var streak: Int {
        let cal = TrainingLog.calendar
        guard let thisWeek = cal.dateInterval(of: .weekOfYear, for: .now)?.start else { return 0 }
        let now = cal.startOfDay(for: .now)
        let observed = Set(history.filter(\.hit).map { cal.startOfDay(for: $0.date) })
        func hits(_ start: Date) -> Int {
            (0..<7).filter { offset in
                guard let day = cal.date(byAdding: .day, value: offset, to: start), day <= now else { return false }
                return observed.contains(day) || ledger.days[dayKey(day)]?.excused == true
            }.count
        }
        var weeks = hits(thisWeek) >= 5 ? 1 : 0
        var end = thisWeek
        while let start = cal.date(byAdding: .day, value: -7, to: end), start < end, hits(start) >= 5 {
            weeks += 1
            end = start
        }
        return weeks
    }

}
