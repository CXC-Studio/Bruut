import Foundation
import HealthKit
import Observation
import SwiftUI

/// One night: hours asleep, and that day's HRV and resting heart rate if the
/// Watch took them. When Apple Health has them, when you fell asleep and
/// woke, and the night's stages (a watch's Awake, REM, Core and Deep).
struct Night: Identifiable, Hashable {
    let date: Date
    let sleep: Double
    let hrv: Double?
    var restingHR: Double? = nil
    /// The start of the night's first asleep sample.
    var bed: Date? = nil
    /// The end of the night's last asleep sample.
    var up: Date? = nil
    /// Only when the samples carry stages; an "asleep" night has none.
    var stages: SleepStages? = nil
    var id: Date { date }
}

/// A night's stages as Apple Health recorded them, in order.
nonisolated struct SleepStages: Hashable, Sendable {
    nonisolated enum Stage: Int, Hashable, Sendable, CaseIterable {
        case awake, rem, core, deep
    }

    nonisolated struct Span: Hashable, Sendable {
        let stage: Stage
        let start: Date
        let end: Date
        var seconds: TimeInterval { max(0, end.timeIntervalSince(start)) }
    }

    /// Oldest first.
    let spans: [Span]

    /// Seconds in a stage, overlaps counted once per sample.
    func seconds(_ stage: Stage) -> TimeInterval {
        spans.filter { $0.stage == stage }.reduce(0) { $0 + $1.seconds }
    }

    var start: Date? { spans.map(\.start).min() }
    var end: Date? { spans.map(\.end).max() }

    /// Stages from samples: nil unless at least one is REM, Core or Deep
    /// (a night recorded only as "asleep" has no stages to draw).
    static func from(_ spans: [Span]) -> SleepStages? {
        guard spans.contains(where: { $0.stage != .awake }) else { return nil }
        return SleepStages(spans: spans.sorted { $0.start < $1.start })
    }
}

/// What the one Apple Health request asks for (`HealthKitRecovery
/// .requestAccess`): onboarding's Apple Health step lists exactly these
/// (`OnboardingWords.healthRows`), and a test holds the two together.
enum HealthAsk: String, CaseIterable {
    case sleep, hrv, restingHeartRate, workouts, weight, bodyFat, waist, steps, distance, flights, activeEnergy

    /// Read: every kind.
    static let read: [HealthAsk] = allCases
    /// Saved: Bruut's own workouts, so they count in Fitness and the rings.
    static let save: [HealthAsk] = [.workouts]

    var objectType: HKObjectType {
        switch self {
        case .sleep: return HKCategoryType(.sleepAnalysis)
        case .hrv: return HKQuantityType(.heartRateVariabilitySDNN)
        case .restingHeartRate: return HKQuantityType(.restingHeartRate)
        case .workouts: return HKObjectType.workoutType()
        case .weight: return HKQuantityType(.bodyMass)
        case .bodyFat: return HKQuantityType(.bodyFatPercentage)
        case .waist: return HKQuantityType(.waistCircumference)
        case .steps: return HKQuantityType(.stepCount)
        case .distance: return HKQuantityType(.distanceWalkingRunning)
        case .flights: return HKQuantityType(.flightsClimbed)
        case .activeEnergy: return HKQuantityType(.activeEnergyBurned)
        }
    }
}

/// Reads sleep, HRV and resting heart rate that the iPhone and Watch
/// already saved, so readiness can start without a strap.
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

    /// One request covers everything Health and readiness read: sleep, HRV,
    /// resting heart rate, workouts, weigh-ins, body fat and waist for the
    /// Body pane, and steps (with distance, flights and active energy, as
    /// Steps.swift reads them), so onboarding's one Connect also fills
    /// Home's Steps tile on day one. Saving weight is asked for only when
    /// you turn on "Save to Apple Health" there (HealthKitBodySync).
    func requestAccess() async throws {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let read: Set<HKObjectType> = Set(HealthAsk.read.map { $0.objectType })
        let share: Set<HKSampleType> = Set(HealthAsk.save.compactMap { $0.objectType as? HKSampleType })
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
        let restingQuery = HKSampleQueryDescriptor(predicates: [.quantitySample(type: resting, predicate: range)], sortDescriptors: [SortDescriptor(\.startDate)])
        let sleepSamples = try await sleepQuery.result(for: store)
        let hrvSamples = try await hrvQuery.result(for: store)
        let restingSamples = try await restingQuery.result(for: store)

        // Asleep stages only, merged so the Watch and the phone aren't counted twice.
        let asleep = Set(HKCategoryValueSleepAnalysis.allAsleepValues.map(\.rawValue))
        var byNight: [Date: [(Date, Date)]] = [:]
        for s in sleepSamples where asleep.contains(s.value) {
            byNight[cal.startOfDay(for: s.endDate), default: []].append((s.startDate, s.endDate))
        }
        // The stages, when a watch recorded them (the same samples, read
        // by kind): awake, REM, core and deep.
        var spansByNight: [Date: [SleepStages.Span]] = [:]
        for s in sleepSamples {
            let stage: SleepStages.Stage?
            switch HKCategoryValueSleepAnalysis(rawValue: s.value) {
            case .awake?: stage = .awake
            case .asleepREM?: stage = .rem
            case .asleepCore?: stage = .core
            case .asleepDeep?: stage = .deep
            default: stage = nil
            }
            guard let stage else { continue }
            spansByNight[cal.startOfDay(for: s.endDate), default: []]
                .append(SleepStages.Span(stage: stage, start: s.startDate, end: s.endDate))
        }
        var hrvByDay: [Date: [Double]] = [:]
        for s in hrvSamples {
            hrvByDay[cal.startOfDay(for: s.startDate), default: []].append(s.quantity.doubleValue(for: .secondUnit(with: .milli)))
        }
        let bpm = HKUnit.count().unitDivided(by: .minute())
        var restingByDay: [Date: [Double]] = [:]
        for s in restingSamples {
            restingByDay[cal.startOfDay(for: s.startDate), default: []].append(s.quantity.doubleValue(for: bpm))
        }

        return (0..<count).reversed().compactMap { back -> Night? in
            guard let day = cal.date(byAdding: .day, value: -back, to: today), let spans = byNight[day] else { return nil }
            let hours = Self.merged(spans) / 3600
            guard hours > 1 else { return nil }
            let h = hrvByDay[day].map { $0.reduce(0, +) / Double($0.count) }
            let r = restingByDay[day].map { $0.reduce(0, +) / Double($0.count) }
            let bed = spans.map { $0.0 }.min()
            let up = spans.map { $0.1 }.max()
            // Awake spans count only inside the night, between bed and up.
            let stageSpans = (spansByNight[day] ?? []).filter { span in
                guard span.stage == .awake, let bed, let up else { return true }
                return span.end > bed && span.start < up
            }
            return Night(date: day, sleep: hours, hrv: h, restingHR: r, bed: bed, up: up,
                         stages: SleepStages.from(stageSpans))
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

/// The week from the mockups, for the simulator and UI tests only: three
/// of them, so there are two weeks of normal before last night.
struct MockRecovery: RecoveryReader {
    func requestAccess() async throws {}
    func nights(_ count: Int) async throws -> [Night] {
        let week: [(Double, Double, Double)] = [(7.4, 62, 58), (6.1, 48, 61), (7.9, 66, 57), (8.2, 70, 56), (5.6, 41, 62), (7.0, 58, 59), (7.8, 64, 58)]
        let data = week + week + week
        let today = Calendar.current.startOfDay(for: .now)
        return data.enumerated().map { i, d in
            Night(date: Calendar.current.date(byAdding: .day, value: i - data.count + 1, to: today) ?? today,
                  sleep: d.0, hrv: d.1, restingHR: d.2)
        }
    }
}

/// What a phone with Health switched off looks like: no data at all.
struct EmptyRecovery: RecoveryReader {
    func requestAccess() async throws {}
    func nights(_ count: Int) async throws -> [Night] { [] }
}

/// Today's readiness: a score from last night against your own normal, the
/// band it falls in, and why in plain words. Only ever built from real
/// Apple Health data (or the mock reader under UI tests).
struct TodayReadiness: Hashable {
    let score: Int
    let band: ReadinessBand
    let why: String
}

extension ReadinessBand {
    /// Green for Ready; amber, the warning colour, for Hold and Back off.
    /// Never the brand red, so a caution never reads as a call to action.
    @MainActor var tint: Color { self == .ready ? Sprint.green : Sprint.amber }
}

/// The one source of readiness in the app. Home, Train, the program day,
/// the logger, Health, onboarding and the widget all read `today`, which is
/// nil unless Apple Health has last night's sleep and a normal to compare it
/// with. Nil never becomes a number: every caller shows an empty state and
/// programs run as written. Kept on the phone.
@Observable
final class Recovery {
    static let shared = Recovery()
    /// True when there's no readiness today. Home and Settings read it.
    static let offKey = "healthOff"
    /// Set once Bruut has asked Apple Health for access.
    static let askedKey = "healthAsked"
    /// Days of nights read, for your normal.
    static let window = 30
    /// Nights needed before last night, so there's a normal to compare
    /// with: two weeks, so one odd night or two can't be your normal.
    static let baselineNeeded = 14

    /// Oldest first, only nights with sleep.
    private(set) var nights: [Night] = []
    private(set) var asked = UserDefaults.standard.bool(forKey: Recovery.askedKey)
    /// The first read has come back, with or without data.
    private(set) var loaded = false

    private var reader: any RecoveryReader {
        // UI tests launch with -healthOff YES to see the empty state.
        if ProcessInfo.processInfo.arguments.contains("-healthOff"), UserDefaults.standard.bool(forKey: Self.offKey) { return EmptyRecovery() }
        if Motion.uiTesting { return MockRecovery() }
        // A device without Health has no data, never the sample week.
        return HKHealthStore.isHealthDataAvailable() ? HealthKitRecovery() : EmptyRecovery()
    }

    /// Bruut hasn't asked Apple Health yet, so the next step is to ask.
    /// Apple never says whether reading was allowed, so after asking, no
    /// permission and no data look the same.
    var needsAccess: Bool {
        // The walk's owner state (-healthAsk YES): Bruut hasn't asked yet.
        if Motion.uiTesting { return ProcessInfo.processInfo.arguments.contains("-healthAsk") }
        return !asked && HKHealthStore.isHealthDataAvailable()
    }

    /// The walk's phone with no readiness or sleep (-healthOff YES): the
    /// demo calls and nights stay away too. UI tests only.
    static var walkOff: Bool {
        Motion.uiTesting && ProcessInfo.processInfo.arguments.contains("-healthOff")
            && UserDefaults.standard.bool(forKey: offKey)
    }

    func connect() async {
        try? await reader.requestAccess()
        asked = true
        UserDefaults.standard.set(true, forKey: Self.askedKey)
        await refresh()
    }

    func refresh() async {
        nights = (try? await reader.nights(Self.window)) ?? []
        loaded = true
        UserDefaults.standard.set(today == nil, forKey: Self.offKey)
    }

    // MARK: Nights

    /// Last night, only when it ended today. An older night never stands in.
    var lastNight: Night? {
        guard let last = nights.last, Calendar.current.isDateInToday(last.date) else { return nil }
        return last
    }

    /// The nights your normal comes from: every night in the window except
    /// last night.
    var baseline: [Night] { lastNight == nil ? nights : Array(nights.dropLast()) }

    /// The last week, for charts.
    var recentNights: [Night] { Array(nights.suffix(7)) }

    var sleepAverage: Double { Self.mean(recentNights.map(\.sleep)) ?? 0 }
    var hrvAverage: Double { Self.mean(recentNights.compactMap(\.hrv)) ?? 0 }

    // MARK: Readiness

    /// True when there's a readiness today.
    var hasData: Bool { today != nil }

    /// 0 to 100 from last night against your normal: HRV up is good,
    /// resting heart rate up is not, and sleep counts either way. Nil with
    /// no sleep last night, or fewer than `baselineNeeded` nights before it.
    var today: TodayReadiness? {
        guard let last = lastNight, baseline.count >= Self.baselineNeeded else { return nil }
        let value = Self.score(last, baseline: baseline)
        return TodayReadiness(score: value, band: ReadinessBand(score: value), why: why(last))
    }

    /// One night's score against the nights before it: HRV up is good,
    /// resting heart rate up is not, and sleep counts either way against
    /// your own normal, not a fixed 7 hours, so someone who always sleeps
    /// 6½ isn't held back every day. A night at your normal on all three
    /// is 73, Ready. 20 to 99.
    static func score(_ night: Night, baseline: [Night]) -> Int {
        var score = 73.0
        if let h = night.hrv, let normal = mean(baseline.compactMap(\.hrv)), normal > 0 {
            score += (h - normal) / normal * 50
        }
        if let r = night.restingHR, let normal = mean(baseline.compactMap(\.restingHR)), normal > 0 {
            score -= (r - normal) / normal * 50
        }
        score += (night.sleep - (mean(baseline.map(\.sleep)) ?? 7)) * 8
        return Int(min(99, max(20, score)).rounded())
    }

    /// Each night's score, oldest first, judged against the nights before it
    /// in the window, the way today's is: for "▲ 6 on yesterday", the
    /// 7-day average and the week's squares. Nights without enough before
    /// them are left out.
    var history: [(date: Date, score: Int)] { Self.scores(nights) }

    /// `history` for any nights, oldest first.
    static func scores(_ nights: [Night]) -> [(date: Date, score: Int)] {
        var out: [(date: Date, score: Int)] = []
        for i in nights.indices where i >= baselineNeeded {
            let n = nights[i]
            out.append((date: Calendar.current.startOfDay(for: n.date), score: score(n, baseline: Array(nights[..<i]))))
        }
        return out
    }

    /// Why there's no readiness today, and the next step. Plain words, no number.
    var emptyState: (title: String, detail: String) {
        if needsAccess {
            return ("Connect Apple Health", "Readiness comes from your sleep, HRV and resting heart rate in Apple Health. It stays on this phone.")
        }
        if nights.isEmpty {
            return ("No readiness yet", "Readiness appears after a few nights of sleep in Apple Health. Wear your Apple Watch to bed, and check Bruut can read Sleep and Heart in Settings > Privacy & Security > Health.")
        }
        if lastNight == nil {
            return ("No sleep from last night", "Readiness needs last night's sleep in Apple Health. Wear your Apple Watch to bed for tomorrow's call.")
        }
        return ("Learning your normal", "Readiness appears after \(Self.baselineNeeded + 1) nights of sleep in Apple Health. \(nights.count) so far.")
    }

    /// One line on what moved the score, in plain words.
    private func why(_ last: Night) -> String {
        var parts: [String] = []
        if let h = last.hrv, let normal = Self.mean(baseline.compactMap(\.hrv)), normal > 0 {
            parts.append("HRV " + Self.against(h, normal))
        }
        if let r = last.restingHR, let normal = Self.mean(baseline.compactMap(\.restingHR)), normal > 0 {
            parts.append("resting heart rate " + Self.against(r, normal))
        }
        parts.append("\(Self.hm(last.sleep)) of sleep")
        let text = parts.joined(separator: ", ")
        return "\(text.prefix(1).uppercased())\(text.dropFirst())."
    }

    /// "above your normal", "below your normal" or "near your normal",
    /// within 5% counting as near.
    private static func against(_ value: Double, _ normal: Double) -> String {
        let change = (value - normal) / normal
        if abs(change) < 0.05 { return "near your normal" }
        return change > 0 ? "above your normal" : "below your normal"
    }

    static func mean(_ values: [Double]) -> Double? {
        values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }

    /// Hours as h:mm, like 7:24.
    static func hm(_ hours: Double) -> String {
        let m = Int((hours * 60).rounded())
        return "\(m / 60):\(String(format: "%02d", m % 60))"
    }
}

/// Saves a finished workout to Apple Health so it counts in Fitness.
enum WorkoutSaver {
    enum Status: Equatable { case saved, failed, waiting }

    /// `export` adds the workout's numbers as metadata: working sets, drop
    /// sets counted on their own (never as working sets or records),
    /// volume and records. Health has no per-set type for strength work.
    static func save(start: Date, end: Date, export: WorkoutHealthExport? = nil) async -> Status {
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
            if let numbers = export?.metadata, !numbers.isEmpty {
                // Made here from plain numbers, so nothing shared crosses over.
                var metadata: [String: Any] = [:]
                for (key, value) in numbers { metadata[key] = NSNumber(value: value) }
                // The numbers are extra: the workout still saves without them.
                try? await builder.addMetadata(metadata)
            }
            _ = try await builder.finishWorkout()
            return .saved
        } catch {
            return .failed
        }
    }
}
