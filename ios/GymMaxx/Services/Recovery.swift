import Foundation
import HealthKit
import Observation

/// One night: hours asleep, and that morning's HRV if the Watch took one.
struct Night: Identifiable, Hashable {
    let date: Date
    let sleep: Double
    let hrv: Double?
    var id: Date { date }
}

/// Reads sleep and HRV that the iPhone and Watch already saved, so
/// readiness works on day one instead of after a week of wearing a strap.
protocol RecoveryReader {
    func requestAccess() async throws
    func nights(_ count: Int) async throws -> [Night]
}

/// Apple Health on the phone. Read only, apart from saving workouts.
struct HealthKitRecovery: RecoveryReader {
    private let store = HKHealthStore()
    private let sleep = HKCategoryType(.sleepAnalysis)
    private let hrv = HKQuantityType(.heartRateVariabilitySDNN)
    private let resting = HKQuantityType(.restingHeartRate)

    func requestAccess() async throws {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let read: Set<HKObjectType> = [sleep, hrv, resting, HKObjectType.workoutType()]
        let share: Set<HKSampleType> = [HKObjectType.workoutType()]
        try await store.requestAuthorization(toShare: share, read: read)
    }

    func nights(_ count: Int) async throws -> [Night] {
        guard HKHealthStore.isHealthDataAvailable() else { return [] }
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        guard let from = cal.date(byAdding: .day, value: -count, to: today) else { return [] }
        let range = HKQuery.predicateForSamples(withStart: from.addingTimeInterval(-12 * 3600), end: .now)

        let sleepQuery = HKSampleQueryDescriptor(predicates: [.categorySample(type: sleep, predicate: range)], sortDescriptors: [SortDescriptor(\.startDate)])
        let hrvQuery = HKSampleQueryDescriptor(predicates: [.quantitySample(type: hrv, predicate: range)], sortDescriptors: [SortDescriptor(\.startDate)])
        let sleepSamples = try await sleepQuery.result(for: store)
        let hrvSamples = try await hrvQuery.result(for: store)

        // Asleep stages only, merged so the Watch and the phone aren't counted twice.
        let asleep = Set(HKCategoryValueSleepAnalysis.allAsleepValues.map(\.rawValue))
        var byNight: [Date: [(Date, Date)]] = [:]
        for s in sleepSamples where asleep.contains(s.value) {
            byNight[cal.startOfDay(for: s.endDate), default: []].append((s.startDate, s.endDate))
        }
        var hrvByDay: [Date: [Double]] = [:]
        for s in hrvSamples {
            hrvByDay[cal.startOfDay(for: s.startDate), default: []].append(s.quantity.doubleValue(for: .secondUnit(with: .milli)))
        }

        return (0..<count).reversed().compactMap { back -> Night? in
            guard let day = cal.date(byAdding: .day, value: -back, to: today), let spans = byNight[day] else { return nil }
            let hours = Self.merged(spans) / 3600
            guard hours > 1 else { return nil }
            let h = hrvByDay[day].map { $0.reduce(0, +) / Double($0.count) }
            return Night(date: day, sleep: hours, hrv: h)
        }
    }

    /// Total seconds covered by overlapping spans.
    private static func merged(_ spans: [(Date, Date)]) -> TimeInterval {
        let sorted = spans.sorted { $0.0 < $1.0 }
        var total: TimeInterval = 0
        var current: (Date, Date)?
        for s in sorted {
            if let c = current, s.0 <= c.1 {
                current = (c.0, max(c.1, s.1))
            } else {
                if let c = current { total += c.1.timeIntervalSince(c.0) }
                current = s
            }
        }
        if let c = current { total += c.1.timeIntervalSince(c.0) }
        return total
    }
}

/// The week from the mockups, for the simulator and UI tests.
struct MockRecovery: RecoveryReader {
    func requestAccess() async throws {}
    func nights(_ count: Int) async throws -> [Night] {
        let data: [(Double, Double)] = [(7.4, 62), (6.1, 48), (7.9, 66), (8.2, 70), (5.6, 41), (7.0, 58), (7.8, 64)]
        let today = Calendar.current.startOfDay(for: .now)
        return data.enumerated().map { i, d in
            Night(date: Calendar.current.date(byAdding: .day, value: i - data.count + 1, to: today) ?? today, sleep: d.0, hrv: d.1)
        }
    }
}

/// Readiness from the last week of nights. Kept on the phone.
@Observable
final class Recovery {
    static let shared = Recovery()
    static let offKey = "healthOff"

    private(set) var nights: [Night] = []
    private(set) var asked = false
    /// The first read has come back, with or without data.
    private(set) var loaded = false

    /// Health either wasn't allowed or has nothing yet. Apple never says
    /// which, so both get the same fallback.
    var hasData: Bool { nights.count >= 3 }

    private var reader: any RecoveryReader {
        // UI tests launch with -healthOff YES to see the fallback.
        if ProcessInfo.processInfo.arguments.contains("-healthOff"), UserDefaults.standard.bool(forKey: Self.offKey) { return EmptyRecovery() }
        return Motion.uiTesting || !HKHealthStore.isHealthDataAvailable() ? MockRecovery() : HealthKitRecovery()
    }

    func connect() async {
        try? await reader.requestAccess()
        asked = true
        await refresh()
    }

    func refresh() async {
        nights = (try? await reader.nights(7)) ?? []
        loaded = true
        UserDefaults.standard.set(!hasData, forKey: Self.offKey)
        if hasData { UserDefaults.standard.set(readiness, forKey: "readinessToday") }
    }

    var sleepAverage: Double { nights.isEmpty ? 0 : nights.map(\.sleep).reduce(0, +) / Double(nights.count) }
    var hrvAverage: Double {
        let h = nights.compactMap(\.hrv)
        return h.isEmpty ? 0 : h.reduce(0, +) / Double(h.count)
    }

    /// 0 to 100. HRV against your own week, plus last night's sleep.
    var readiness: Int {
        guard let last = nights.last else { return 70 }
        var score = 73.0
        if let h = last.hrv, hrvAverage > 0 { score += (h - hrvAverage) / hrvAverage * 50 }
        score += (last.sleep - 7) * 8
        return Int(min(99, max(20, score)).rounded())
    }

    var verdict: String { readiness >= 75 ? "Ready to push" : readiness >= 60 ? "Ready to train" : "Take it lighter" }

    var why: String {
        guard let last = nights.last else { return "" }
        let sleep = String(format: "%.1f h of sleep", last.sleep)
        guard let h = last.hrv, hrvAverage > 0 else { return "\(sleep.prefix(1).uppercased())\(sleep.dropFirst())." }
        return h >= hrvAverage ? "HRV above your week, \(sleep)." : "HRV below your week, \(sleep)."
    }
}

/// What a phone with Health switched off looks like: no data at all.
struct EmptyRecovery: RecoveryReader {
    func requestAccess() async throws {}
    func nights(_ count: Int) async throws -> [Night] { [] }
}

/// Saves a finished workout to Apple Health so it counts in Fitness.
enum WorkoutSaver {
    enum Status: Equatable { case saved, failed, waiting }

    static func save(start: Date, end: Date) async -> Status {
        if Motion.uiTesting { return ProcessInfo.processInfo.arguments.contains("-forceSyncFail") ? .failed : .saved }
        guard HKHealthStore.isHealthDataAvailable() else { return .failed }
        let store = HKHealthStore()
        let config = HKWorkoutConfiguration()
        config.activityType = .traditionalStrengthTraining
        config.locationType = .indoor
        let builder = HKWorkoutBuilder(healthStore: store, configuration: config, device: .local())
        do {
            try await builder.beginCollection(at: start)
            try await builder.endCollection(at: end)
            _ = try await builder.finishWorkout()
            return .saved
        } catch {
            return .failed
        }
    }
}
