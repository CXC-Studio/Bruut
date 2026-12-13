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
    var male: Bool?
    /// Trend weight change in lb a week, from a straight line through weigh-ins.
    var trendPerWeek: Double?

    static let empty = BodyStats()

    /// The made-up lifter from the mockups, for the Simulator and UI tests.
    static let sample = BodyStats(weightLb: 185.2, heightCm: 180.3, bodyFat: 15, bodyFatSource: "Smart scale",
                                  male: true, trendPerWeek: -0.5)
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

    func requestAccess() async throws {
        guard ExternalAccess.adultConfirmed, HKHealthStore.isHealthDataAvailable() else { return }
        let read: Set<HKObjectType> = [mass, height, fat, HKCharacteristicType(.biologicalSex)]
        try await store.requestAuthorization(toShare: [], read: read)
    }

    func read() async throws -> BodyStats {
        guard ExternalAccess.adultConfirmed, HKHealthStore.isHealthDataAvailable() else { return .empty }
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
        guard ExternalAccess.adultConfirmed, UserDefaults.standard.bool(forKey: BodyNumbers.askedKey) else { return .empty }
        if let sex = try? store.biologicalSex().biologicalSex {
            s.male = sex == .male ? true : sex == .female ? false : nil
        }
        return s
    }

    private func latest(_ type: HKQuantityType) async throws -> HKQuantitySample? {
        guard ExternalAccess.adultConfirmed, UserDefaults.standard.bool(forKey: BodyNumbers.askedKey) else { return nil }
        let window = HKQuery.predicateForSamples(withStart: nil, end: .now, options: .strictEndDate)
        return try await HKSampleQueryDescriptor(predicates: [.quantitySample(type: type, predicate: window)],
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
    static let lbPerKg = 1 / BodyUnits.kgPerLb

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

/// Kept for existing step preferences only.
enum BodyGoal: String {
    case cut = "Cut", hold = "Hold", bulk = "Bulk"
}

enum TrainingGoal {
    static let key = "goal"

    /// The body goal an answer means: a cut only for "Lose fat, keep
    /// muscle"; anything else holds your weight. Never a bulk unasked.
    static func bodyGoal(answer: Int) -> BodyGoal { answer == 2 ? .cut : .hold }

    /// Legacy phase preference, otherwise the onboarding answer.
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

enum BodyKeys {
    static let goal = "bodyGoal"
    static let goalWeight = "goalWeight"
    static let maxGoal = "maxGoal"
    static let scoreGoal = "scoreGoal"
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
        Motion.uiTesting ? SampleBody() : HealthKitBody()
    }

    @ObservationIgnored private var generation = UUID()
    @ObservationIgnored private var accessEpoch = UUID()

    /// This narrower prompt covers additional profile fields.
    static let askedKey = "bodyProfileAsked"

    func clearCachedReadings() {
        accessEpoch = UUID()
        generation = UUID()
        healthStats = .empty
        stats = .empty
        loaded = false
    }

    func connect() async {
        guard ExternalAccess.adultConfirmed else { return }
        let ticket = accessEpoch
        do { try await reader.requestAccess() } catch { return }
        guard ticket == accessEpoch, ExternalAccess.adultConfirmed, !Task.isCancelled else { return }
        defaults.set(true, forKey: Self.askedKey)
        await refresh()
    }

    func refresh() async {
        guard ExternalAccess.adultConfirmed else { clearCachedReadings(); return }
        generation = UUID()
        let ticket = generation
        // Without a profile request, keep Bruut entries and the separate
        // body-store overlay. Do not query height or biological sex.
        let next: BodyStats
        if isSample || defaults.bool(forKey: Self.askedKey) {
            next = (try? await reader.read()) ?? .empty
        } else {
            next = .empty
        }
        guard ticket == generation, ExternalAccess.adultConfirmed else { return }
        if !isSample { await BodyStore.shared.refreshIfNeeded() }
        guard ticket == generation, ExternalAccess.adultConfirmed, !Task.isCancelled else { return }
        healthStats = next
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
    var goal: BodyGoal { TrainingGoal.bodyGoal(defaults) }
    var canConnect: Bool { !isSample && HKHealthStore.isHealthDataAvailable() }

    // MARK: Lifts

    struct BestSet: Hashable {
        let lift: String
        let weight: Int
        let reps: Int
        let when: String
        var estimatedMax: Int { SmartSets.estimatedMax(weight: weight, reps: reps) ?? 0 }
    }

    /// Representative recent work on the main lifts. The sample
    /// uses the mockup's lifter; otherwise your log, or a five-rep weight
    /// you typed at setup (an older onboarding asked). A lift with neither
    /// is left out: never a made-up number.
    var bestSets: [BestSet] {
        if isSample {
            return [BestSet(lift: "Squat", weight: 315, reps: 5, when: "Nov 26"),
                    BestSet(lift: "Bench Press", weight: 225, reps: 6, when: "Nov 28"),
                    BestSet(lift: "Deadlift", weight: 405, reps: 4, when: "Nov 21")]
        }
        // The same eligible row and estimate as the program, never the
        // highest raw entry. An old setup answer is display-only.
        func best(_ shown: String, _ logged: String, _ key: String) -> BestSet? {
            if let s = ProgramEngine.representativeSet(logged)?.row {
                return BestSet(lift: shown, weight: s.weight, reps: min(s.reps, s.repsRight ?? s.reps),
                               when: s.date.formatted(.dateTime.month(.abbreviated).day()))
            }
            guard let five = defaults.object(forKey: key) as? Int, (1...100_000).contains(five) else { return nil }
            return BestSet(lift: shown, weight: five, reps: 5, when: "From setup")
        }
        return [best("Squat", MainLift.squat.exercise, "start-squat"),
                best("Bench Press", MainLift.bench.exercise, "start-bench"),
                best("Deadlift", MainLift.deadlift.exercise, "start-deadlift")].compactMap { $0 }
    }

    func estimatedMax(_ lift: String) -> Int {
        bestSets.first(where: { $0.lift.hasPrefix(lift) })?.estimatedMax ?? 0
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
        guard let kg, let male = stats.male, totalLb != nil || hasTotal else { return nil }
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
