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
    @ObservationIgnored private var hourCache: [Date: [Int]] = [:]

    /// Days of hours kept for "your usual by now".
    static let hourWindow = 28

    /// Reads Health again unless it did so in the last ten minutes.
    func load(force: Bool = false) async {
        if !force, let at = loadedAt, Date.now.timeIntervalSince(at) < 600 { return }
        loadedAt = .now
        hourCache = [:]
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        if Motion.uiTesting {
            // The screenshot walk's lifter: the sample steps, 60 weeks back,
            // with the sample day's shape spread over each day.
            // Oldest first, as Health's are; a mile is about 2,180 steps.
            let demo = ((try? await MockSteps().days(420)) ?? []).sorted { $0.0 < $1.0 }
            days = demo.map { Day(date: $0.0, steps: $0.1, miles: (Double($0.1) / 2_180 * 10).rounded() / 10) }
            // The sample day's shape, with the evening it hasn't walked yet
            // (the mockup's 11,206 day), so "vs usual" compares by this time.
            var shape = (try? await MockSteps().today())?.hours ?? []
            let hourNow = cal.component(.hour, from: .now)
            for (k, v) in [1_450, 1_620, 610, 202].enumerated() where shape.indices.contains(hourNow + 1 + k) {
                shape[hourNow + 1 + k] = v
            }
            recentHours = Self.spread(demo.suffix(Self.hourWindow + 1).dropLast().map { ($0.0, $0.1) }, shape: shape, cal: cal)
            finish()
            return
        }
        guard HKHealthStore.isHealthDataAvailable() else {
            finish()
            return
        }
        let store = HKHealthStore()
        guard let from = cal.date(byAdding: .year, value: -10, to: today),
              let hoursFrom = cal.date(byAdding: .day, value: -Self.hourWindow, to: today) else {
            finish()
            return
        }
        let steps = (try? await Self.daily(store, HKQuantityType(.stepCount), .count(), from: from)) ?? [:]
        let miles = (try? await Self.daily(store, HKQuantityType(.distanceWalkingRunning), .mile(), from: from)) ?? [:]
        days = steps.keys.sorted().map { d in
            Day(date: d, steps: Int(steps[d] ?? 0), miles: miles[d])
        }
        recentHours = (try? await Self.hourly(store, from: hoursFrom, to: today)) ?? []
        finish()
    }

    private func finish() {
        loaded = true
        version += 1
    }

    /// One day's 24 hours, midnight first. From the four weeks already read
    /// when it's in them, otherwise one query to Health, kept until the
    /// next load.
    func hours(on day: Date) async -> [Int] {
        let cal = Calendar.current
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
            out = StepBuckets.hours(samples, on: start, calendar: cal)
        } else {
            out = Array(repeating: 0, count: 24)
        }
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
            if let v = stats.sumQuantity()?.doubleValue(for: unit) {
                out[cal.startOfDay(for: stats.startDate)] = v
            }
        }
        return out
    }

    /// Steps an hour between two times, keyed by each hour's start. Watch
    /// and iPhone are merged by the statistics query, so nothing counts twice.
    private static func hourly(_ store: HKHealthStore, from: Date, to: Date) async throws -> [StepHourSample] {
        let range = HKQuery.predicateForSamples(withStart: from, end: to)
        let query = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(.stepCount), predicate: range),
            options: .cumulativeSum, anchorDate: from, intervalComponents: DateComponents(hour: 1))
        let collection = try await query.result(for: store)
        var out: [StepHourSample] = []
        collection.enumerateStatistics(from: from, to: to) { stats, _ in
            if let v = stats.sumQuantity()?.doubleValue(for: .count()) {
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

    /// - "Goal met", green: "12,400 · 5.1 mi" (DESIGN.md, Steps 7), or
    ///   "12,400 steps" without a distance
    /// - today short of it: "2,100 to go", white: "7,900 so far"
    /// - an earlier day short of it: "2,100 short", white
    /// - a sick day or a save: "Excused", steel: it keeps the streak
    /// - the goal paused: "Goal paused", steel
    /// - nothing from Health: "No steps recorded", steel
    static func row(_ day: StepDayValue, miles: Double? = nil, isToday: Bool,
                    locale: Locale = .autoupdatingCurrent) -> Row {
        func n(_ v: Int) -> String { v.formatted(.number.grouping(.automatic).locale(locale)) }
        let goal = n(day.goal)
        var distance: String?
        if let miles, (miles >= 0.05) {
            distance = miles.formatted(.number.precision(.fractionLength(1)).locale(locale)) + " mi"
        }
        // The steps, then the distance; the word "steps" only when the
        // number stands alone.
        var parts = [isToday ? "\(n(day.steps)) so far" : distance == nil ? "\(n(day.steps)) steps" : n(day.steps)]
        if let distance { parts.append(distance) }
        let detail = parts.joined(separator: " · ")

        if day.excused {
            return Row(state: "Excused", tone: .rest, detail: detail)
        }
        if day.goal <= 0 {
            return Row(state: "Goal paused", tone: .rest, detail: detail)
        }
        if day.met {
            return Row(state: "Goal met", tone: .met, detail: detail)
        }
        let short = n(day.goal - day.steps)
        if isToday {
            return Row(state: "\(short) to go", tone: .open, detail: detail)
        }
        if day.steps == 0 {
            return Row(state: "No steps recorded", tone: .rest, detail: "goal \(goal)")
        }
        return Row(state: "\(short) short", tone: .open, detail: detail)
    }
}
