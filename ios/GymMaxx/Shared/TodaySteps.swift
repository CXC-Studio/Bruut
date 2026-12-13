import Foundation
import HealthKit

// Today's steps, read from Apple Health one way only: by the app (StepsStore),
// by its background wake-ups (StepsWake) and by the Steps widgets themselves
// (StepsTimeline). Compiled into the app and the widget extension, so they
// use the same calendar day and aggregation rules.
//
// - The day is the phone's calendar day: local midnight to now.
// - Use HealthKit’s aggregate across sources. Never add independent
//   per-device totals to the hourly statistics.
// - Health is encrypted while the phone is locked: a read then fails, and
//   callers should treat the count as unavailable. Nothing here ever asks for permission.

nonisolated enum TodaySteps {
    /// One read of today.
    nonisolated struct Reading: Hashable, Sendable {
        /// Local midnight of the day read.
        var day: Date
        /// Steps in each hour, midnight first (24).
        var hours: [Int]
        /// Walking and running distance today, in miles.
        var miles: Double?
        var hourMask: Set<Int>? = nil

        var total: Int { hours.reduce(0, +) }
    }

    /// Today so far: from local midnight to now.
    static func range(now: Date, calendar: Calendar) -> (start: Date, end: Date) {
        (calendar.startOfDay(for: now), now)
    }

    /// Steps in each hour, from Health's hourly sums: 24, midnight first.
    static func hours(_ sums: [(start: Date, steps: Int)], calendar: Calendar) -> [Int] {
        var hours = Array(repeating: 0, count: 24)
        for s in sums {
            let h = calendar.component(.hour, from: s.start)
            // A fall-back day has two distinct 01:00 bins. Keep both.
            if hours.indices.contains(h), s.steps >= 0, s.steps <= Int.max / 24 - hours[h] {
                hours[h] += s.steps
            }
        }
        return hours
    }

    /// Today from Apple Health, or nil when it can't be read: no Health on
    /// this device, a locked phone, or any error. Never a prompt.
    static func read(now: Date = .now, calendar: Calendar = .current, store: HKHealthStore = HKHealthStore()) async -> Reading? {
        guard TrainingMode.stepsRequested, HKHealthStore.isHealthDataAvailable() else { return nil }
        let r = range(now: now, calendar: calendar)
        let predicate = HKQuery.predicateForSamples(withStart: r.start, end: r.end)
        let hourly = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(.stepCount), predicate: predicate),
            options: .cumulativeSum, anchorDate: r.start, intervalComponents: DateComponents(hour: 1))
        let distance = HKStatisticsQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(.distanceWalkingRunning), predicate: predicate),
            options: .cumulativeSum)
        do {
            let collection = try await hourly.result(for: store)
            var sums: [(start: Date, steps: Int)] = []
            collection.enumerateStatistics(from: r.start, to: r.end) { stats, _ in
                guard let n = stats.sumQuantity()?.doubleValue(for: .count()),
                      n.isFinite, n >= 0, n < Double(Int.max / 24) else { return }
                sums.append((stats.startDate, Int(n)))
            }
            guard !sums.isEmpty, TrainingMode.stepsRequested, !Task.isCancelled else { return nil }
            let miles = try? await distance.result(for: store)?.sumQuantity()?.doubleValue(for: .mile())
            guard TrainingMode.stepsRequested, !Task.isCancelled else { return nil }
            let validMiles = miles.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
            let mask = Set(sums.map { calendar.component(.hour, from: $0.start) })
            return Reading(day: r.start, hours: hours(sums, calendar: calendar), miles: validMiles, hourMask: mask)
        } catch {
            return nil
        }
    }

    // MARK: The widgets

    /// What a Steps widget shows: the saved snapshot (the app's, with the
    /// goal and the week) with a fresh read of today on it.
    ///
    /// A missing query cannot authenticate cached health data. The most
    /// recent reading wins even after a deletion or a partial re-share.
    static func merged(_ fresh: Reading?, into snap: StepsSnapshot?, now: Date, calendar: Calendar,
                       adjustAfterLegs: Bool = StepAdjustment.enabled(in: TrainingMode.store)) -> StepsSnapshot? {
        guard var out = snap, let fresh, fresh.day == calendar.startOfDay(for: now),
              fresh.hours.count == 24,
              fresh.hours.allSatisfy({ $0 >= 0 && $0 <= Int.max / 24 }) else { return nil }
        let today = calendar.startOfDay(for: now)
        // A V8 target may already be reduced. It cannot supply a floor or
        // consent. Wait for the app to publish current settings.
        guard let floor = out.floor else { return nil }
        if !adjustAfterLegs {
            out.adjustAfterLegs = false
            out.legFinish = nil
        }
        let active = adjustAfterLegs && out.adjustAfterLegs == true &&
            StepAdjustment.active(finish: out.legFinish, at: now)
        let base = out.paused == true ? 0 : (active ? StepAdjustment.lowered(floor) : StepAdjustment.floor(floor))
        if out.day != today { out.personalGoal = nil }
        out.goal = StepAdjustment.personal(out.personalGoal, base: base) ?? base
        out.asOf = now
        out.day = today
        out.steps = fresh.total
        out.hours = fresh.hours
        out.miles = fresh.miles
        let saved = out.week.last.flatMap { $0.day == today ? $0.excused : nil }
        let entry = StepsSnapshot.Day(day: today, steps: fresh.total, goal: out.goal,
                                      excused: out.paused == true || saved == true)
        if let last = out.week.last, calendar.isDate(last.day, inSameDayAs: today) {
            out.week[out.week.count - 1] = entry
        } else {
            out.week = Array((out.week + [entry]).suffix(7))
        }
        return out
    }

    /// When a Steps widget reads again: every 30 minutes from 6 AM to 11 PM,
    /// every hour overnight, and never later than midnight, when the day
    /// turns over. About 41 reloads a day, inside WidgetKit's usual budget
    /// of 40 to 70 for a widget that's looked at, with room for the app's
    /// own reloads when Health wakes it (at most hourly for steps).
    static func nextRefresh(after now: Date, calendar: Calendar) -> Date {
        let hour = calendar.component(.hour, from: now)
        let wait: TimeInterval = (6..<23).contains(hour) ? 30 * 60 : 60 * 60
        let next = now.addingTimeInterval(wait)
        guard let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) else { return next }
        return min(next, midnight)
    }
}
