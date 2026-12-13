#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Data the app used to drop without a word: water taps from the widget
/// past the newest 200, and recommended rest days past the last 60.
@MainActor
@Suite("Nothing dropped", .serialized)
struct DataKeptTests {
    private var utc: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return c
    }

    @Test func recapUsesDaysAndAdjustedGoalWhileKeepingBothSessions() throws {
        try withTrainingLog { d in
            d.set(4, forKey: "daysPerWeek")
            let cal = TrainingLog.calendar
            let monday = try #require(cal.dateInterval(of: .weekOfYear, for: TestDay.one)?.start)
            for hour in [8, 18] {
                let started = try #require(cal.date(byAdding: .hour, value: hour, to: monday))
                TrainingLog.add(WorkoutLog(date: started, volume: 200, records: [], sleep: 7, topSet: nil))
            }
            let rest = try #require(cal.date(byAdding: .day, value: 2, to: monday))
            d.set([rest.timeIntervalSince1970], forKey: TrainingLog.restDaysKey)
            let recap = TrainingLog.recap(now: try #require(cal.date(byAdding: .day, value: 7, to: monday)))
            #expect(recap.sessions == 1)
            #expect(recap.target == 3)
            #expect(TrainingLog.logs.compactMap(\.sleep) == [7, 7])
        }
    }

    @Test func everyWidgetTapWaitsForTheApp() {
        let scratch = scratchDefaults()
        AppGroupStore.override = scratch.defaults
        defer {
            AppGroupStore.override = nil
            scratch.defaults.removePersistentDomain(forName: scratch.name)
        }
        for i in 0..<250 {
            WaterInbox.append(PendingWater(id: UUID(), date: TestDay.one.addingTimeInterval(Double(i) * 60), milliliters: 250))
        }
        let all = WaterInbox.load()
        // All 250: the first tap is still there (only 200 were kept).
        #expect(all.count == 250)
        #expect(all.first?.date == TestDay.one)
        #expect(WaterInbox.milliliters(on: TestDay.one, calendar: utc, glass: 250) == 250 * 250)
        // Taken in, they go; the rest wait.
        WaterInbox.remove(Set(all.prefix(100).map(\.id)))
        #expect(WaterInbox.load().count == 150)
    }

    /// A rest day readiness recommended lowers its week's target for good:
    /// seventy of them later, the first week is still hit.
    @Test func everyRecommendedRestDayIsKept() throws {
        try withTrainingLog { d in
            let cal = TrainingLog.calendar
            let week = try #require(cal.dateInterval(of: .weekOfYear, for: TestDay.one)?.start)
            func day(_ n: Int, hour: Int = 10) -> Date {
                cal.date(byAdding: .hour, value: hour, to: cal.date(byAdding: .day, value: n, to: week) ?? week) ?? week
            }
            // Three of four sessions, and a rest day readiness asked for.
            for n in 0..<3 {
                TrainingLog.add(WorkoutLog(date: day(n), volume: 1_000, records: [], sleep: nil, topSet: nil))
            }
            let old = ([3] + Array(7..<76)).map { cal.startOfDay(for: day($0)).timeIntervalSince1970 }
            d.set(old, forKey: TrainingLog.restDaysKey)
            let kept = d.array(forKey: TrainingLog.restDaysKey) as? [Double] ?? []
            #expect(kept.count == 70)
            let first = try #require(TrainingLog.summary(now: day(76), weeksBack: 30).weeks.first)
            #expect(first.start == week)
            #expect(first.target == 3)
            #expect(first.state == .hit)
        }
    }
}
#endif
