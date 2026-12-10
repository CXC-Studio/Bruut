#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Today's steps as the app, its background wake-ups and the Steps widgets
/// all read them (`TodaySteps`): the day boundary, a fresh read against the
/// saved snapshot, and how often the widgets read again.
@MainActor
@Suite("Today's steps")
struct TodayStepsTests {
    private var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/New_York") ?? .gmt
        return c
    }

    private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute)) ?? .now
    }

    private func hours(_ total: Int, at hour: Int = 9) -> [Int] {
        var h = Array(repeating: 0, count: 24)
        h[hour] = total
        return h
    }

    /// What the app saved: today (the 9th) at 6,000, goal 8,000, a week.
    private func saved(day: Int = 9, steps: Int = 6_000) -> StepsSnapshot {
        let week = (3...day).map { StepsSnapshot.Day(day: at($0, 0), steps: $0 == day ? steps : 9_000, goal: 8_000) }
        return StepsSnapshot(asOf: at(day, 10), day: at(day, 0), steps: steps, goal: 8_000, hours: hours(steps),
                             week: Array(week.suffix(7)), miles: 2.5, usual: Array(repeating: 300, count: 24))
    }

    // MARK: The day

    @Test func todayRunsFromLocalMidnightToNow() {
        let now = at(9, 15, 42)
        let r = TodaySteps.range(now: now, calendar: cal)
        #expect(r.start == at(9, 0))
        #expect(r.end == now)
        // Just after midnight it's the new day, with nothing before it.
        let early = at(10, 0, 5)
        #expect(TodaySteps.range(now: early, calendar: cal).start == at(10, 0))
    }

    @Test func hourlySumsLandInTheirHours() {
        let h = TodaySteps.hours([(start: at(9, 7), steps: 640), (start: at(9, 12), steps: 1_180)], calendar: cal)
        #expect(h.count == 24)
        #expect(h[7] == 640)
        #expect(h[12] == 1_180)
        #expect(h.reduce(0, +) == 1_820)
    }

    // MARK: A fresh read against the snapshot

    @Test func aFreshReadOfTodayGoesOnTheSnapshot() throws {
        let now = at(9, 16)
        let fresh = TodaySteps.Reading(day: at(9, 0), hours: hours(7_400, at: 15), miles: 3.1)
        let out = try #require(TodaySteps.merged(fresh, into: saved(), now: now, calendar: cal))
        #expect(out.steps == 7_400)
        #expect(out.hours[15] == 7_400)
        #expect(out.miles == 3.1)
        #expect(out.asOf == now)
        // The app's goal, week and usual day stay.
        #expect(out.goal == 8_000)
        #expect(out.usual == saved().usual)
        #expect(out.week.count == 7)
        #expect(out.week.last?.steps == 7_400)
        #expect(out.week.dropLast().map(\.steps) == saved().week.dropLast().map(\.steps))
    }

    /// The phone is locked (Health can't be read) or the read failed: the
    /// snapshot as the app saved it, never zero.
    @Test func noReadKeepsTheSnapshot() {
        let snap = saved()
        #expect(TodaySteps.merged(nil, into: snap, now: at(9, 16), calendar: cal) == snap)
        let face = StepsFace.make(snap, now: at(9, 16), calendar: cal)
        #expect(face.steps == 6_000)
    }

    /// A day's count only goes up: a lower read is one that came up short.
    @Test func aShortReadNeverLowersToday() {
        let snap = saved()
        let short = TodaySteps.Reading(day: at(9, 0), hours: hours(0), miles: 0)
        #expect(TodaySteps.merged(short, into: snap, now: at(9, 16), calendar: cal) == snap)
    }

    /// After midnight with no fresh read, yesterday's snapshot must not
    /// show yesterday's count as today's.
    @Test func yesterdaysSnapshotIsNeverTodaysCount() throws {
        let yesterday = saved(day: 9, steps: 11_200)
        let now = at(10, 0, 20)
        let kept = try #require(TodaySteps.merged(nil, into: yesterday, now: now, calendar: cal))
        let face = StepsFace.make(kept, now: now, calendar: cal)
        #expect(face.loaded)
        #expect(face.steps == 0)
        #expect(face.hours.allSatisfy { $0 == 0 })
        // A fresh read of the new day starts it, even below yesterday's count,
        // and yesterday stays in the week.
        let fresh = TodaySteps.Reading(day: at(10, 0), hours: hours(120, at: 0), miles: 0.1)
        let out = try #require(TodaySteps.merged(fresh, into: yesterday, now: now, calendar: cal))
        #expect(out.day == at(10, 0))
        #expect(out.steps == 120)
        #expect(StepsFace.make(out, now: now, calendar: cal).steps == 120)
        #expect(out.week.count == 7)
        #expect(out.week.last?.day == at(10, 0))
        #expect(out.week.dropLast().last?.steps == 11_200)
    }

    /// A read from before midnight, finished after it, is not today's.
    @Test func aReadOfAnotherDayIsIgnored() {
        let snap = saved()
        let stale = TodaySteps.Reading(day: at(8, 0), hours: hours(20_000), miles: 9)
        #expect(TodaySteps.merged(stale, into: snap, now: at(9, 16), calendar: cal) == snap)
    }

    @Test func noSnapshotYetShowsNothing() {
        let fresh = TodaySteps.Reading(day: at(9, 0), hours: hours(500), miles: 0.2)
        #expect(TodaySteps.merged(fresh, into: nil, now: at(9, 16), calendar: cal) == nil)
    }

    // MARK: How often the widgets read

    @Test func theWidgetsReadEveryHalfHourByDayAndHourlyAtNight() {
        #expect(TodaySteps.nextRefresh(after: at(9, 14), calendar: cal) == at(9, 14, 30))
        #expect(TodaySteps.nextRefresh(after: at(9, 6), calendar: cal) == at(9, 6, 30))
        #expect(TodaySteps.nextRefresh(after: at(9, 3), calendar: cal) == at(9, 4))
        #expect(TodaySteps.nextRefresh(after: at(9, 23, 10), calendar: cal) == at(10, 0))
        #expect(TodaySteps.nextRefresh(after: at(9, 22, 50), calendar: cal) == at(9, 23, 20))
        // Never past midnight: the day turns over.
        #expect(TodaySteps.nextRefresh(after: at(9, 23, 40), calendar: cal) == at(10, 0))
    }

    /// About 41 reads a day: inside WidgetKit's usual 40 to 70.
    @Test func aDaysReadsStayInsideTheBudget() {
        var t = at(9, 0)
        var reads = 0
        while t < at(10, 0) {
            t = TodaySteps.nextRefresh(after: t, calendar: cal)
            reads += 1
        }
        #expect((35...50).contains(reads), "\(reads) reads")
    }
}
#endif
