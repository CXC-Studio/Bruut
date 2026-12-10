import Foundation
import HealthKit

// Today's steps, read from Apple Health one way only: by the app (StepsStore),
// by its background wake-ups (StepsWake) and by the Steps widgets themselves
// (StepsTimeline). Compiled into the app and the widget extension, so they
// can't disagree on the day or on the count.
//
// - The day is the phone's calendar day: local midnight to now.
// - The count is Health's statistics query, which merges the iPhone and the
//   Watch so a step is never counted twice, summed hour by hour.
// - Health is encrypted while the phone is locked: a read then fails, and
//   whoever asked keeps what it had. Nothing here ever asks for permission.

nonisolated enum TodaySteps {
    /// One read of today.
    nonisolated struct Reading: Hashable, Sendable {
        /// Local midnight of the day read.
        var day: Date
        /// Steps in each hour, midnight first (24).
        var hours: [Int]
        /// Walking and running distance today, in miles.
        var miles: Double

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
            if hours.indices.contains(h) { hours[h] = s.steps }
        }
        return hours
    }

    /// Today from Apple Health, or nil when it can't be read: no Health on
    /// this device, a locked phone, or any error. Never a prompt.
    static func read(now: Date = .now, calendar: Calendar = .current, store: HKHealthStore = HKHealthStore()) async -> Reading? {
        guard HKHealthStore.isHealthDataAvailable() else { return nil }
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
                sums.append((stats.startDate, Int(stats.sumQuantity()?.doubleValue(for: .count()) ?? 0)))
            }
            let miles = try await distance.result(for: store)?.sumQuantity()?.doubleValue(for: .mile()) ?? 0
            return Reading(day: r.start, hours: hours(sums, calendar: calendar), miles: miles)
        } catch {
            return nil
        }
    }

    // MARK: The widgets

    /// What a Steps widget shows: the saved snapshot (the app's, with the
    /// goal and the week) with a fresh read of today on it.
    ///
    /// - No fresh read (a locked phone, an error): the snapshot as it was.
    ///   One from an earlier day reads as nothing walked yet today
    ///   (`StepsFace.make`), never as yesterday's count.
    /// - A read of today lower than a snapshot of today: the snapshot. A day's
    ///   count only goes up, so a lower one is a read that came up short.
    /// - No snapshot: nothing (the app hasn't set the goal yet).
    static func merged(_ fresh: Reading?, into snap: StepsSnapshot?, now: Date, calendar: Calendar) -> StepsSnapshot? {
        guard var out = snap else { return nil }
        guard let fresh, calendar.isDate(fresh.day, inSameDayAs: now) else { return snap }
        let sameDay = calendar.isDate(out.day, inSameDayAs: now)
        if sameDay, fresh.total < out.steps { return snap }
        let today = calendar.startOfDay(for: now)
        out.asOf = now
        out.day = today
        out.steps = fresh.total
        out.hours = fresh.hours.count == 24 ? fresh.hours : Array(repeating: 0, count: 24)
        out.miles = fresh.miles
        let entry = StepsSnapshot.Day(day: today, steps: fresh.total, goal: out.goal)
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
