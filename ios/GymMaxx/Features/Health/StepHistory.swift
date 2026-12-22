import HealthKit
import Observation

/// Steps from Apple Health beyond the Steps store's ten weeks: daily steps
/// and distance up to ten years back (the Week, Month and Year charts and
/// the awards), the last four weeks hour by hour ("your usual by now"),
/// and any one day's hours on demand (the Day chart paged back). Today's
/// live numbers stay with `StepsStore`. Nothing is saved: it's read again
/// from Health.
@Observable
final class StepHistory {
    static let shared = StepHistory()

    struct Day: Hashable {
        let date: Date
        let steps: Int
        /// Walking and running distance, when Health has it.
        let miles: Double?
    }

    /// Oldest first, one per day that has samples.
    private(set) var days: [Day] = []
    /// Hour by hour for the four weeks before today.
    private(set) var recentHours: [StepHourSample] = []
    private(set) var loaded = false
    /// Bumped on every load, so views can rebuild what they derive.
    private(set) var version = 0
    @ObservationIgnored private var loadedAt: Date?
    @ObservationIgnored private var loadedZone: TimeZone?
    @ObservationIgnored private var masks: [Date: Set<Int>] = [:]
    @ObservationIgnored private var hourCache: [Date: [Int]] = [:]

    @ObservationIgnored private var generation = UUID()
    private var mayRead: Bool {
        ExternalAccess.featuresOn && (Motion.uiTesting || HealthAccess.shared.asked)
    }

    func clearCachedReadings() {
        generation = UUID()
        loadedAt = nil
        loadedZone = nil
        hourCache = [:]
        masks = [:]
        days = []
        recentHours = []
        loaded = false
        version += 1
    }

    /// Days of hours kept for "your usual by now".
    static let hourWindow = 28

    /// Reads Health again unless it did so in the last ten minutes.
    func load(force: Bool = false) async {
        guard mayRead else { clearCachedReadings(); return }
        if !force, loadedZone == Calendar.current.timeZone, let at = loadedAt, (0..<600).contains(Date.now.timeIntervalSince(at)),
           Calendar.current.isDateInToday(at) { return }
        generation = UUID()
        let ticket = generation
        loadedAt = .now
        loadedZone = Calendar.current.timeZone
        hourCache = [:]
        masks = [:]
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        if Motion.uiTesting {
            // The screenshot walk's lifter: the sample steps, 60 weeks back,
            // with the sample day's shape spread over each day.
            // Oldest first, as Health's are; a mile is about 2,180 steps.
            let demo = ((try? await MockSteps().days(420)) ?? []).sorted { $0.0 < $1.0 }
            guard ticket == generation, mayRead else { return }
            days = demo.map { Day(date: $0.0, steps: $0.1, miles: (Double($0.1) / 2_180 * 10).rounded() / 10) }
            // The sample day's shape, with the evening it hasn't walked yet
            // (the mockup's 11,206 day), so "vs usual" compares by this time.
            var shape = (try? await MockSteps().today())?.hours ?? []
            guard ticket == generation, mayRead else { return }
            let hourNow = cal.component(.hour, from: .now)
            for (k, v) in [1_450, 1_620, 610, 202].enumerated() where shape.indices.contains(hourNow + 1 + k) {
                shape[hourNow + 1 + k] = v
            }
            recentHours = Self.spread(demo.suffix(Self.hourWindow + 1).dropLast().map { ($0.0, $0.1) }, shape: shape, cal: cal)
            finish()
            return
        }
        guard HKHealthStore.isHealthDataAvailable() else {
            clearCachedReadings()
            return
        }
        let store = HKHealthStore()
        guard let from = cal.date(byAdding: .year, value: -10, to: today),
              let hoursFrom = cal.date(byAdding: .day, value: -Self.hourWindow, to: today) else {
            clearCachedReadings()
            return
        }
        let steps = (try? await Self.daily(store, HKQuantityType(.stepCount), .count(), from: from)) ?? [:]
        guard ticket == generation, mayRead else { return }
        let miles = (try? await Self.daily(store, HKQuantityType(.distanceWalkingRunning), .mile(), from: from)) ?? [:]
        guard ticket == generation, mayRead else { return }
        let hours = (try? await Self.hourly(store, from: hoursFrom, to: today)) ?? []
        guard ticket == generation, mayRead else { return }
        guard loadedZone == Calendar.current.timeZone,
              today == Calendar.current.startOfDay(for: .now) else {
            clearCachedReadings()
            return
        }
        days = steps.keys.sorted().map { d in
            Day(date: d, steps: Int(steps[d] ?? 0), miles: miles[d])
        }
        recentHours = hours
        finish()
    }

    private func finish() {
        // A page may have requested hours while this load was suspended.
        // Discard answers derived from the preceding set of samples.
        hourCache = [:]
        masks = [:]
        loaded = true
        version += 1
    }

    /// An empty set means no hourly samples. Only synthetic fixtures
    /// assume a complete 24-hour shape.
    func hourMask(on day: Date) -> Set<Int>? {
        if Motion.uiTesting { return nil }
        let cal = Calendar.current
        let start = cal.startOfDay(for: day)
        guard mayRead else { return [] }
        if let mask = masks[start] { return mask }
        return Set(recentHours.filter { cal.isDate($0.start, inSameDayAs: day) }
            .map { cal.component(.hour, from: $0.start) })
    }

    /// One day's 24 hours, midnight first. From the four weeks already read
    /// when it's in them, otherwise one query to Health, kept until the
    /// next load.
    func hours(on day: Date) async -> [Int] {
        let cal = Calendar.current
        guard mayRead else { return [] }
        let ticket = generation
        let start = cal.startOfDay(for: day)
        if let cached = hourCache[start] { return cached }
        let windowStart = cal.date(byAdding: .day, value: -Self.hourWindow, to: cal.startOfDay(for: .now)) ?? start
        var out: [Int]
        if start >= windowStart || Motion.uiTesting {
            if start >= windowStart {
                out = StepBuckets.hours(recentHours, on: start, calendar: cal)
            } else {
                // Demo days older than the window: the sample shape again.
                let total = days.first { cal.isDate($0.date, inSameDayAs: start) }?.steps ?? 0
                let shape = (try? await MockSteps().today())?.hours ?? []
                out = StepBuckets.hours(Self.spread([(start, total)], shape: shape, cal: cal), on: start, calendar: cal)
            }
        } else if HKHealthStore.isHealthDataAvailable(),
                  let end = cal.date(byAdding: .day, value: 1, to: start) {
            let samples = (try? await Self.hourly(HKHealthStore(), from: start, to: end)) ?? []
            guard ticket == generation, mayRead else { return [] }
            masks[start] = Set(samples.filter { cal.isDate($0.start, inSameDayAs: start) }
                .map { cal.component(.hour, from: $0.start) })
            out = StepBuckets.hours(samples, on: start, calendar: cal)
        } else {
            out = Array(repeating: 0, count: 24)
        }
        guard ticket == generation, mayRead else { return [] }
        hourCache[start] = out
        return out
    }

    // MARK: Reading Health

    /// One sum a day, keyed by the start of the day. Days with no samples
    /// are left out.
    private static func daily(_ store: HKHealthStore, _ type: HKQuantityType, _ unit: HKUnit, from: Date) async throws -> [Date: Double] {
        let cal = Calendar.current
        let range = HKQuery.predicateForSamples(withStart: from, end: .now)
        let query = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: type, predicate: range),
            options: .cumulativeSum, anchorDate: from, intervalComponents: DateComponents(day: 1))
        let collection = try await query.result(for: store)
        var out: [Date: Double] = [:]
        collection.enumerateStatistics(from: from, to: .now) { stats, _ in
            if let v = stats.sumQuantity()?.doubleValue(for: unit), v >= 0, v < 1_000_000_000 {
                out[cal.startOfDay(for: stats.startDate)] = v
            }
        }
        return out
    }

    /// Steps an hour between two times, keyed by each hour's start. Watch
    /// and iPhone contribute to HealthKit’s aggregate, never separate sums.
    private static func hourly(_ store: HKHealthStore, from: Date, to: Date) async throws -> [StepHourSample] {
        let range = HKQuery.predicateForSamples(withStart: from, end: to)
        let query = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(.stepCount), predicate: range),
            options: .cumulativeSum, anchorDate: from, intervalComponents: DateComponents(hour: 1))
        let collection = try await query.result(for: store)
        var out: [StepHourSample] = []
        collection.enumerateStatistics(from: from, to: to) { stats, _ in
            if let v = stats.sumQuantity()?.doubleValue(for: .count()), v >= 0, v < 1_000_000_000 {
                out.append(StepHourSample(start: stats.startDate, steps: Int(v)))
            }
        }
        return out
    }

    /// Demo only: each day's total spread over the sample day's hours.
    private static func spread(_ totals: [(Date, Int)], shape: [Int], cal: Calendar) -> [StepHourSample] {
        let sum = shape.reduce(0, +)
        guard sum > 0 else { return [] }
        var out: [StepHourSample] = []
        for (date, total) in totals {
            let day = cal.startOfDay(for: date)
            for (h, v) in shape.enumerated() where v > 0 {
                guard let start = cal.date(bySettingHour: h, minute: 0, second: 0, of: day) else { continue }
                out.append(StepHourSample(start: start, steps: v * total / sum))
            }
        }
        return out
    }
}

// MARK: - A day in words

/// How a day of steps reads in the day list (`DateStack`): the state word,
/// its tone and the detail line. Pure, for the tests.
nonisolated enum StepDayWords {
    nonisolated struct Row: Equatable, Sendable {
        let state: String
        let tone: DateStackTone
        let detail: String
    }

    /// - "Goal met", green: "12,400 · 5.1 mi" (DESIGN.md, Steps 7; km beside
    ///   kilograms), or "12,400 steps" without a distance
    /// - today short of it: "2,100 to go", white: "7,900 so far"
    /// - an earlier day short of it: "2,100 short", white
    /// - a sick day or a save: "Excused", steel: it keeps the streak
    /// - the goal paused: "Goal paused", steel
    /// - no prior goal: "No saved goal", steel
    static func row(_ day: StepDayValue, miles: Double? = nil, isToday: Bool,
                    locale: Locale = .autoupdatingCurrent, unit: WeightUnit = Units.current) -> Row {
        func n(_ v: Int) -> String { v.formatted(.number.grouping(.automatic).locale(locale)) }
        var distance: String?
        if let miles, (miles >= 0.05) {
            let far: Double = DistanceWords.value(miles, unit)
            distance = far.formatted(.number.precision(.fractionLength(1)).locale(locale)) + " " + DistanceWords.symbol(unit)
        }
        // The steps, then the distance; the word "steps" only when the
        // number stands alone.
        var parts = [isToday ? "\(n(day.steps)) so far" : distance == nil ? "\(n(day.steps)) steps" : n(day.steps)]
        if let distance { parts.append(distance) }
        let detail = parts.joined(separator: " · ")

        if day.excused {
            return Row(state: day.goal == 0 ? "Goal paused" : "Excused", tone: .rest, detail: detail)
        }
        if day.goal <= 0 {
            return Row(state: "No saved goal", tone: .rest, detail: detail)
        }
        if day.steps == 0, !isToday {
            return Row(state: "0 steps", tone: .open, detail: "Goal " + n(day.goal))
        }
        if day.met {
            return Row(state: "Goal met", tone: .met, detail: detail)
        }
        let short = n(day.goal - day.steps)
        if isToday {
            return Row(state: "\(short) to go", tone: .open, detail: detail)
        }
        return Row(state: "\(short) short", tone: .open, detail: detail)
    }
}
