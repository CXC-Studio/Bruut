import Foundation
import HealthKit
import Observation

/// What Apple Health knows about your body, for the calculators. Every field
/// is optional because Health may not have it, and a calculator that can't
/// run says what it's missing instead of guessing.
struct BodyStats: Hashable {
    /// Trend weight: the average of the last week of weigh-ins, in lb.
    var weightLb: Double?
    var heightCm: Double?
    /// Percent, 0 to 100, and the app that measured it.
    var bodyFat: Double?
    var bodyFatSource: String?
    var age: Int?
    var male: Bool?
    var stepsToday: Int?
    /// Average kcal a day on days with food logged, over the window.
    var eatenAverage: Double?
    /// Trend weight change in lb a week, from a straight line through weigh-ins.
    var trendPerWeek: Double?
    /// Days of food and weigh-ins behind the adaptive number.
    var days = 0
    /// Days with food logged in the window, for `days` once Bruut's own
    /// weigh-ins are counted in (BodyStore.overlay).
    var foodDays = 0

    static let empty = BodyStats()

    /// The made-up lifter from the mockups, for the Simulator and UI tests.
    static let sample = BodyStats(weightLb: 185.2, heightCm: 180.3, bodyFat: 15, bodyFatSource: "Smart scale",
                                  age: 28, male: true, stepsToday: 8_410, eatenAverage: 2_480, trendPerWeek: -0.5, days: 28)
}

protocol BodyReader {
    func requestAccess() async throws
    func read() async throws -> BodyStats
}

/// Apple Health, read only. Nothing leaves the phone.
struct HealthKitBody: BodyReader {
    private let store = HKHealthStore()
    private let mass = HKQuantityType(.bodyMass)
    private let height = HKQuantityType(.height)
    private let fat = HKQuantityType(.bodyFatPercentage)
    private let steps = HKQuantityType(.stepCount)
    private let eaten = HKQuantityType(.dietaryEnergyConsumed)

    func requestAccess() async throws {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let read: Set<HKObjectType> = [mass, height, fat, steps, eaten,
                                       HKCharacteristicType(.dateOfBirth), HKCharacteristicType(.biologicalSex)]
        try await store.requestAuthorization(toShare: [], read: read)
    }

    func read() async throws -> BodyStats {
        guard HKHealthStore.isHealthDataAvailable() else { return .empty }
        var s = BodyStats()
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        let from = cal.date(byAdding: .day, value: -28, to: today) ?? today
        let window = HKQuery.predicateForSamples(withStart: from, end: .now)

        // Weight: the trend from the last 28 days, or the latest weigh-in.
        let weighIns = try await HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: mass, predicate: window)],
            sortDescriptors: [SortDescriptor(\.startDate)]).result(for: store)
        let points = weighIns.map { ($0.startDate, $0.quantity.doubleValue(for: .pound())) }
        if let last = points.last {
            let week = points.filter { $0.0 > last.0.addingTimeInterval(-7 * 86_400) }
            s.weightLb = week.map(\.1).reduce(0, +) / Double(week.count)
            s.trendPerWeek = BodyMath.slopePerWeek(points)
        } else if let latest = try await latest(mass) {
            s.weightLb = latest.quantity.doubleValue(for: .pound())
        }
        if let h = try await latest(height) { s.heightCm = h.quantity.doubleValue(for: .meterUnit(with: .centi)) }
        if let f = try await latest(fat) {
            s.bodyFat = f.quantity.doubleValue(for: .percent()) * 100
            s.bodyFatSource = f.sourceRevision.source.name
        }
        if let dob = try? store.dateOfBirthComponents(), let born = cal.date(from: dob) {
            s.age = cal.dateComponents([.year], from: born, to: .now).year
        }
        if let sex = try? store.biologicalSex().biologicalSex {
            s.male = sex == .male ? true : sex == .female ? false : nil
        }
        let stepSum = HKStatisticsQueryDescriptor(
            predicate: .quantitySample(type: steps, predicate: HKQuery.predicateForSamples(withStart: today, end: .now)),
            options: .cumulativeSum)
        s.stepsToday = (try await stepSum.result(for: store)?.sumQuantity()?.doubleValue(for: .count())).map { Int($0) }

        // Food: days with anything logged, so a skipped day doesn't read as a fast.
        let daily = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: eaten, predicate: window),
            options: .cumulativeSum, anchorDate: from, intervalComponents: DateComponents(day: 1))
        let collection = try await daily.result(for: store)
        var kcal: [Double] = []
        collection.enumerateStatistics(from: from, to: today) { stats, _ in
            if let v = stats.sumQuantity()?.doubleValue(for: .kilocalorie()), v > 400 { kcal.append(v) }
        }
        if !kcal.isEmpty { s.eatenAverage = kcal.reduce(0, +) / Double(kcal.count) }
        s.foodDays = kcal.count
        let weighDays = Set(points.map { cal.startOfDay(for: $0.0) }).count
        s.days = min(kcal.count, weighDays >= 6 ? kcal.count : 0)
        return s
    }

    private func latest(_ type: HKQuantityType) async throws -> HKQuantitySample? {
        try await HKSampleQueryDescriptor(predicates: [.quantitySample(type: type, predicate: nil)],
                                          sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)],
                                          limit: 1).result(for: store).first
    }
}

struct SampleBody: BodyReader {
    func requestAccess() async throws {}
    func read() async throws -> BodyStats { .sample }
}

// MARK: - The math

/// Every calculator's formula, in one place, so each screen can show its
/// working. Sources are in bruut-research/calculators-research.md.
nonisolated enum BodyMath {
    static let lbPerKg = 2.204_622_6

    /// Mifflin-St Jeor resting burn, kcal a day.
    static func mifflin(kg: Double, cm: Double, age: Int, male: Bool) -> Double {
        10 * kg + 6.25 * cm - 5 * Double(age) + (male ? 5 : -161)
    }

    /// Activity multiplier from daily steps and lifting days.
    static func activity(steps: Int, liftDays: Int) -> Double {
        let walk = steps < 5_000 ? 0.1 : steps < 10_000 ? 0.2 : 0.3
        let lift = liftDays <= 0 ? 0 : liftDays <= 2 ? 0.075 : liftDays <= 4 ? 0.15 : 0.25
        return 1.2 + walk + lift
    }

    /// What you burn, from what you ate and how your trend weight moved.
    /// A pound of trend weight is about 3,500 kcal.
    static func adaptive(eaten: Double, trendPerWeek: Double) -> Double {
        eaten - trendPerWeek * 3_500 / 7
    }

    static func bmi(kg: Double, m: Double) -> Double { kg / (m * m) }

    /// Fat-free mass index, normalised to 1.8 m.
    static func ffmi(kg: Double, bodyFat: Double, m: Double) -> Double {
        kg * (1 - bodyFat / 100) / (m * m) + 6.1 * (1.8 - m)
    }

    static func ffmiWord(_ v: Double) -> String {
        v < 20 ? "Typical" : v < 22 ? "Trained" : v < 25 ? "Very muscular" : "Rare"
    }

    /// Epley. A single is its own max.
    static func epley(weight: Double, reps: Int) -> Double {
        reps <= 1 ? weight : weight * (1 + Double(reps) / 30)
    }

    /// Reps you could do at a percent of your max, by the same formula.
    static func reps(atPercent p: Double) -> Int {
        max(1, Int((30 * (100 / p - 1)).rounded()))
    }

    static func round(_ v: Double, to step: Double) -> Double { (v / step).rounded() * step }

    /// DOTS, from total and bodyweight in kg.
    static func dots(totalKg: Double, bodyKg: Double, male: Bool) -> Double {
        let c = male ? [-307.75076, 24.0900756, -0.1918759221, 0.0007391293, -0.000001093]
                     : [-57.96288, 13.6175032, -0.1126655495, 0.0005158568, -0.0000010706]
        let w = min(max(bodyKg, 40), male ? 210 : 150)
        let d = c[0] + c[1] * w + c[2] * w * w + c[3] * pow(w, 3) + c[4] * pow(w, 4)
        return totalKg * 500 / d
    }

    /// Wilks 2020.
    static func wilks(totalKg: Double, bodyKg: Double, male: Bool) -> Double {
        let c = male ? [47.46178854, 8.472061379, 0.07369410346, -0.001395833811, 7.07665973070743e-6, -1.20804336482315e-8]
                     : [-125.4255398, 13.71219419, -0.03307250631, -0.001050400051, 9.38773881462799e-6, -2.3334613884954e-8]
        let w = min(max(bodyKg, 40), male ? 200.95 : 150.95)
        let d = c[0] + c[1] * w + c[2] * w * w + c[3] * pow(w, 3) + c[4] * pow(w, 4) + c[5] * pow(w, 5)
        return totalKg * 600 / d
    }

    /// IPF GL points, raw (classic) three lifts.
    static func ipfGL(totalKg: Double, bodyKg: Double, male: Bool) -> Double {
        let (a, b, c) = male ? (1199.72839, 1025.18162, 0.00921) : (610.32796, 1045.59282, 0.03048)
        return totalKg * 100 / (a - b * exp(-c * bodyKg))
    }

    /// Least-squares slope through (date, lb) points, in lb a week. Needs two
    /// weeks of weigh-ins, because a few days of water says nothing.
    static func slopePerWeek(_ points: [(Date, Double)]) -> Double? {
        guard points.count >= 6, let first = points.first?.0, let last = points.last?.0,
              last.timeIntervalSince(first) >= 13 * 86_400 else { return nil }
        let xs = points.map { $0.0.timeIntervalSince(first) / 86_400 }, ys = points.map(\.1)
        let mx = xs.reduce(0, +) / Double(xs.count), my = ys.reduce(0, +) / Double(ys.count)
        let num = zip(xs, ys).reduce(0) { $0 + ($1.0 - mx) * ($1.1 - my) }
        let den = xs.reduce(0) { $0 + ($1 - mx) * ($1 - mx) }
        return den > 0 ? num / den * 7 : nil
    }
}

// MARK: - Goals

/// Cut, hold or bulk, at a rate that's a percent of bodyweight a week.
enum BodyGoal: String, CaseIterable, Identifiable {
    case cut = "Cut", hold = "Hold", bulk = "Bulk"
    var id: Self { self }
    var rates: [Double] { self == .cut ? [0.5, 0.75, 1] : self == .bulk ? [0.25, 0.5] : [] }
}

/// The one goal: what you train for, onboarding's answer (`goal`: 0 get
/// stronger, 1 build muscle, 2 lose fat, 3 just show up). The body goal
/// (Your numbers) and the step phase (Steps) follow it until you pick your
/// own there, instead of each defaulting to a cut for everyone.
enum TrainingGoal {
    static let key = "goal"

    /// The body goal an answer means: a cut only for "Lose fat, keep
    /// muscle"; anything else holds your weight. Never a bulk unasked.
    static func bodyGoal(answer: Int) -> BodyGoal { answer == 2 ? .cut : .hold }

    /// The body goal as it stands: the one you set in Your numbers, else
    /// your answer's.
    static func bodyGoal(_ defaults: UserDefaults) -> BodyGoal {
        BodyGoal(rawValue: defaults.string(forKey: BodyKeys.goal) ?? "") ?? bodyGoal(answer: defaults.integer(forKey: key))
    }

    /// The step phase a body goal means.
    static func stepPhase(_ goal: BodyGoal) -> StepPhase {
        switch goal {
        case .cut: .cut
        case .hold: .maintain
        case .bulk: .bulk
        }
    }
}

/// Calories and macros for a goal, from maintenance and trend weight.
struct Targets: Hashable {
    let kcal: Int
    let delta: Int
    let lbPerWeek: Double
    let protein: Int
    let carbs: Int
    let fat: Int

    init(goal: BodyGoal, rate: Double, maintenance: Double, lb: Double) {
        let lbwk = goal == .hold ? 0 : rate / 100 * lb
        let d = goal == .cut ? -lbwk * 500 : lbwk * 500
        kcal = Int(BodyMath.round(maintenance + d, to: 10))
        delta = Int(BodyMath.round(abs(d), to: 10))
        lbPerWeek = lbwk
        // Protein goes up on a cut to hold muscle; fat stays above a floor.
        protein = Int(BodyMath.round(lb * (goal == .cut ? 1 : 0.8), to: 5))
        fat = Int(BodyMath.round(lb * (goal == .cut ? 0.35 : 0.43), to: 5))
        carbs = max(0, Int(((Double(kcal) - Double(protein * 4) - Double(fat * 9)) / 4).rounded()))
    }
}

/// Saved results. Plain defaults on the phone, like the rest of the profile.
enum BodyKeys {
    static let calorieBase = "calorieBase"
    static let calorieTarget = "calorieTarget"
    static let proteinTarget = "proteinTarget"
    static let carbTarget = "carbTarget"
    static let fatTarget = "fatTarget"
    static let goal = "bodyGoal"
    static let rate = "bodyGoalRate"
    static let goalWeight = "goalWeight"
    static let maxGoal = "maxGoal"
    static let scoreGoal = "scoreGoal"
    static let nudgeSeen = "maintenanceNudgeSeen"
}

// MARK: - The store

/// Your numbers: body stats from Health plus your best lifts from the log.
@Observable
final class BodyNumbers {
    static let shared = BodyNumbers()

    /// What the reader gave: Apple Health alone, or the sample.
    private var healthStats = BodyStats.empty
    /// Health's numbers with the weigh-ins and body fat you log in Bruut on
    /// top (BodyStore.overlay). Everything that uses body weight reads this.
    private(set) var stats = BodyStats.empty
    private(set) var loaded = false

    /// Numbers from the made-up lifter, not from Health.
    var isSample: Bool { reader is SampleBody }

    private var reader: any BodyReader {
        Motion.uiTesting || !HKHealthStore.isHealthDataAvailable() ? SampleBody() : HealthKitBody()
    }

    func connect() async {
        try? await reader.requestAccess()
        await refresh()
    }

    func refresh() async {
        if let s = try? await reader.read() { healthStats = s }
        if !isSample { await BodyStore.shared.refreshIfNeeded() }
        restack()
        loaded = true
    }

    /// Puts Bruut's own weigh-ins and body fat back on top of Health's.
    /// BodyStore calls this after every change.
    func restack() {
        let next = isSample ? healthStats : BodyStore.shared.overlay(healthStats)
        if next != stats { stats = next }
    }

    private var defaults: UserDefaults { .standard }

    // MARK: Inputs

    var lb: Double? { stats.weightLb }
    var kg: Double? { lb.map { $0 / BodyMath.lbPerKg } }
    var meters: Double? { stats.heightCm.map { $0 / 100 } }
    var male: Bool { stats.male ?? true }
    var liftDays: Int { (defaults.object(forKey: "daysPerWeek") as? Int) ?? 4 }

    // MARK: Maintenance

    /// Adaptive needs two weeks of food and weigh-ins.
    var adaptive: Double? {
        guard stats.days >= 14, let e = stats.eatenAverage, let t = stats.trendPerWeek else { return nil }
        return BodyMath.round(BodyMath.adaptive(eaten: e, trendPerWeek: t), to: 10)
    }

    var resting: Double? {
        guard let kg, let cm = stats.heightCm, let age = stats.age else { return nil }
        return BodyMath.mifflin(kg: kg, cm: cm, age: age, male: male)
    }

    var activity: Double { BodyMath.activity(steps: stats.stepsToday ?? 6_000, liftDays: liftDays) }

    var formula: Double? { resting.map { BodyMath.round($0 * activity, to: 10) } }

    /// The calorie base: the one you set, else adaptive, else the formula.
    var maintenance: Double? {
        if let set = defaults.object(forKey: BodyKeys.calorieBase) as? Int, set > 0, adaptive == nil { return Double(set) }
        return adaptive ?? formula
    }

    // MARK: Goals

    var goal: BodyGoal {
        get { TrainingGoal.bodyGoal(defaults) }
        set { defaults.set(newValue.rawValue, forKey: BodyKeys.goal) }
    }

    var rate: Double {
        get { (defaults.object(forKey: BodyKeys.rate) as? Double) ?? goal.rates.first ?? 0 }
        set { defaults.set(newValue, forKey: BodyKeys.rate) }
    }

    var goalWeight: Double {
        get {
            if let g = defaults.object(forKey: BodyKeys.goalWeight) as? Double { return g }
            // Only read where your weight is known (the pace needs it); never
            // a weight made up for you.
            return lb.map { BodyMath.round($0 - 10, to: 5) } ?? 0
        }
        set { defaults.set(newValue, forKey: BodyKeys.goalWeight) }
    }

    func targets(goal: BodyGoal, rate: Double) -> Targets? {
        guard let m = maintenance, let lb else { return nil }
        return Targets(goal: goal, rate: rate, maintenance: m, lb: lb)
    }

    var savedTarget: Int? { (defaults.object(forKey: BodyKeys.calorieTarget) as? Int).flatMap { $0 > 0 ? $0 : nil } }

    func save(_ t: Targets, goal: BodyGoal, rate: Double) {
        self.goal = goal
        self.rate = rate
        defaults.set(t.kcal, forKey: BodyKeys.calorieTarget)
        defaults.set(t.protein, forKey: BodyKeys.proteinTarget)
        defaults.set(t.carbs, forKey: BodyKeys.carbTarget)
        defaults.set(t.fat, forKey: BodyKeys.fatTarget)
        if let m = maintenance { defaults.set(Int(m), forKey: BodyKeys.calorieBase) }
    }

    /// The target the Eat tab shows: yours, or today's from the sample.
    var dailyTarget: Int? {
        savedTarget ?? targets(goal: goal, rate: rate).map(\.kcal)
    }

    /// When adaptive maintenance has moved since the base was set, Eat asks
    /// once whether to move the target with it.
    var maintenanceMove: (from: Int, to: Int)? {
        if isSample { return Motion.uiTesting && defaults.string(forKey: BodyKeys.nudgeSeen) == nil ? (2_730, 2_690) : nil }
        guard let base = defaults.object(forKey: BodyKeys.calorieBase) as? Int, let now = adaptive,
              abs(Int(now) - base) >= 30, defaults.string(forKey: BodyKeys.nudgeSeen) != "\(Int(now))" else { return nil }
        return (base, Int(now))
    }

    func answerNudge(update: Bool, target: Int) {
        guard let move = maintenanceMove else { return }
        defaults.set("\(move.to)", forKey: BodyKeys.nudgeSeen)
        guard update else { return }
        let shift = move.to - move.from
        defaults.set(move.to, forKey: BodyKeys.calorieBase)
        defaults.set(target + shift, forKey: BodyKeys.calorieTarget)
    }

    // MARK: Lifts

    struct BestSet: Hashable { let lift: String; let weight: Int; let reps: Int; let when: String }

    /// Best recent set on the main lifts, only ones you lifted: the sample
    /// uses the mockup's lifter; otherwise your log, or a five-rep weight
    /// you typed at setup (an older onboarding asked). A lift with neither
    /// is left out: never a made-up number.
    var bestSets: [BestSet] {
        if isSample {
            return [BestSet(lift: "Squat", weight: 315, reps: 5, when: "Nov 26"),
                    BestSet(lift: "Bench Press", weight: 225, reps: 6, when: "Nov 28"),
                    BestSet(lift: "Deadlift", weight: 405, reps: 4, when: "Nov 21")]
        }
        // The logged set with the best estimated max, so this agrees with
        // Profile and the program; setup's answer until there is one.
        func best(_ shown: String, _ logged: String, _ key: String) -> BestSet? {
            func e1(_ s: LoggedSet) -> Int { SmartSets.estimatedMax(weight: s.weight, reps: s.reps) ?? 0 }
            if let s = LiftHistory.sets(for: logged).filter({ e1($0) > 0 }).max(by: { e1($0) < e1($1) }) {
                return BestSet(lift: shown, weight: s.weight, reps: s.reps, when: s.date.formatted(.dateTime.month(.abbreviated).day()))
            }
            guard let five = defaults.object(forKey: key) as? Int, five > 0 else { return nil }
            return BestSet(lift: shown, weight: five, reps: 5, when: "From setup")
        }
        return [best("Squat", MainLift.squat.exercise, "start-squat"),
                best("Bench Press", MainLift.bench.exercise, "start-bench"),
                best("Deadlift", MainLift.deadlift.exercise, "start-deadlift")].compactMap { $0 }
    }

    func estimatedMax(_ lift: String) -> Int {
        guard let s = bestSets.first(where: { $0.lift.hasPrefix(lift) }) else { return 0 }
        return Int(BodyMath.epley(weight: Double(s.weight), reps: s.reps))
    }

    /// Squat, bench and deadlift all have a best: a total means something.
    var hasTotal: Bool { bestSets.count == 3 }

    var totalLb: Int { estimatedMax("Squat") + estimatedMax("Bench") + estimatedMax("Deadlift") }

    enum Score: String, CaseIterable, Identifiable {
        case dots = "DOTS", wilks = "Wilks", gl = "IPF GL"
        var id: Self { self }
        var note: String {
            switch self {
            case .dots: "DOTS: what most federations use now."
            case .wilks: "Wilks 2020. A bigger scale, so don't compare it to DOTS."
            case .gl: "IPF GL: the IPF's own points for raw lifting."
            }
        }
        var decimals: Bool { self == .gl }
    }

    /// Nil without a body weight, or (for your own total) until squat,
    /// bench and deadlift are all logged: a part total is no score.
    func score(_ s: Score, totalLb: Int? = nil) -> Double? {
        guard let kg, totalLb != nil || hasTotal else { return nil }
        let t = Double(totalLb ?? self.totalLb) / BodyMath.lbPerKg
        switch s {
        case .dots: return BodyMath.dots(totalKg: t, bodyKg: kg, male: male)
        case .wilks: return BodyMath.wilks(totalKg: t, bodyKg: kg, male: male)
        case .gl: return BodyMath.ipfGL(totalKg: t, bodyKg: kg, male: male)
        }
    }

    /// DOTS from the best estimated maxes, month by month. Only the sample has
    /// a history until the log keeps per-lift maxes.
    /// Sample trend that ends on today's score, so the line meets the number.
    var dotsHistory: [Double] { isSample ? [-16, -14, -15, -10, -8, -5, -2, 0].map { (score(.dots) ?? 0) + $0 } : [] }
}
