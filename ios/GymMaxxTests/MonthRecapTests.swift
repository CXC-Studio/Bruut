#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// The monthly recap's volume by week: a bar for every week the month
/// touches, so the bars add up to the month's pounds, with the edge weeks
/// that are mostly in another month marked partial (drawn faint).
@MainActor
@Suite("Monthly recap weeks")
struct MonthRecapTests {
    private func calendar() -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.firstWeekday = 2
        c.timeZone = TimeZone(identifier: "America/New_York")!
        return c
    }

    private func november(_ day: Int, hour: Int = 18) -> Date {
        calendar().date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour))!
    }

    /// November 2026: Sunday the 1st is alone in its week, and Monday the
    /// 30th starts the last one. A leg day on the 30th counted in the
    /// month's total but had no bar (finding 9: 294k over bars of 269k).
    @Test func theBarsAddUpToTheMonth() {
        let cal = calendar()
        let month = november(1, hour: 0)..<cal.date(from: DateComponents(year: 2026, month: 12, day: 1))!
        let logs = [WorkoutLog(date: november(1), volume: 12_000, records: []),
                    WorkoutLog(date: november(2), volume: 20_000, records: []),
                    WorkoutLog(date: november(11), volume: 21_000, records: []),
                    WorkoutLog(date: november(18), volume: 22_000, records: []),
                    WorkoutLog(date: november(25), volume: 23_000, records: []),
                    WorkoutLog(date: november(30), volume: 25_600, records: [])]
        let weeks = MonthRecap.weekVolumes(of: month, logs: logs, calendar: cal)
        let total = logs.reduce(0) { $0 + $1.volume }
        #expect(weeks.reduce(0) { $0 + $1.volume } == total)
        #expect(weeks.count == 6)
        // The edge weeks: Nov 1 (its week's only day in November) and Nov 30.
        #expect(weeks.first?.partial == true)
        #expect(weeks.first?.start == month.lowerBound)
        #expect(weeks.first?.volume == 12_000)
        #expect(weeks.last?.partial == true)
        #expect(weeks.last?.volume == 25_600)
        #expect(weeks.last?.start == cal.startOfDay(for: november(30)))
        // The month's own weeks are the ones the target counts.
        #expect(weeks.filter { !$0.partial }.count == MonthRecap.weeks(of: month, calendar: cal).count)
    }

    /// An edge week with nothing logged in the month gets no bar.
    @Test func anEmptyEdgeWeekHasNoBar() {
        let cal = calendar()
        let month = november(1, hour: 0)..<cal.date(from: DateComponents(year: 2026, month: 12, day: 1))!
        let logs = [WorkoutLog(date: november(10), volume: 20_000, records: [])]
        let weeks = MonthRecap.weekVolumes(of: month, logs: logs, calendar: cal)
        #expect(weeks.count == 4)
        #expect(weeks.allSatisfy { !$0.partial })
        #expect(weeks.reduce(0) { $0 + $1.volume } == 20_000)
    }

    /// The bars' "67k" labels add up to the hero's thousands, not one off
    /// from rounding each on its own (67 + 68 + 67 + 67 + 26 = 295 for 294k).
    @Test func theWeekLabelsAddUpToTheHero() {
        let pounds = [67_400, 67_600, 67_450, 67_420, 25_600]
        let total = Int((Double(pounds.reduce(0, +)) / 1000).rounded())
        let shown = MonthRecap.thousands(pounds)
        #expect(total == 295)
        #expect(shown.reduce(0, +) == total)
        #expect(shown == [67, 68, 67, 67, 26])
        let november = [67_300, 68_200, 67_400, 66_800, 25_600]
        #expect(MonthRecap.thousands(november).reduce(0, +) == 295)
        #expect(MonthRecap.thousands([]).isEmpty)
    }

    /// The hero and Progress's tile keep to the month's own weeks.
    @Test func theHeroBarsLeaveOutPartialWeeks() {
        var m = MonthRecap(name: "November", previous: "October", score: nil, scoreChange: nil, workouts: 6,
                           workoutsChange: 0, volume: 124, volumeChange: 0, bodyweight: nil, bodyweightChange: nil,
                           records: 0, recordsChange: 0, best: "", volumeBars: [], bodyweightTrend: [])
        m.weekVolumes = [12_000, 20_000, 21_000, 22_000, 23_000, 25_600]
        m.weekPartial = [true, false, false, false, false, true]
        #expect(m.weekBars == [20_000, 21_000, 22_000, 23_000])
    }
}
#endif
