#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// A Monday-first Gregorian calendar in New York, so every run sees the same
/// days and the same clock changes (1 Nov 2026 back, 8 Mar 2026 forward).
private func newYork() -> Calendar {
    var c = Calendar(identifier: .gregorian)
    c.firstWeekday = 2
    c.timeZone = TimeZone(identifier: "America/New_York")!
    c.locale = Locale(identifier: "en_US_POSIX")
    return c
}

private func when(_ cal: Calendar, _ y: Int, _ m: Int, _ d: Int, _ h: Int = 12, _ min: Int = 0) -> Date {
    cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
}

/// Days from `start` on, one value each, every goal 10,000.
private func days(_ cal: Calendar, from start: Date, _ steps: [Int], goal: Int = 10_000) -> [Date: StepDayValue] {
    var out: [Date: StepDayValue] = [:]
    var day = cal.startOfDay(for: start)
    for s in steps {
        out[day] = StepDayValue(date: day, steps: s, goal: goal)
        day = cal.startOfDay(for: cal.date(byAdding: .day, value: 1, to: day)!)
    }
    return out
}

/// The Steps chart's bucketing, averages, best bar, goal flags, streak and
/// usual-by-now. Pure: a fixed calendar and "now", nothing from the phone.
@Suite("Step buckets")
struct StepBucketsTests {
    // MARK: Week

    @Test func weekIsMondayFirstAndAveragesOnlyDaysSoFar() {
        let cal = newYork()
        // Thursday 3 December 2026, 3 PM. The week is Mon 30 Nov to Sun 6 Dec.
        let now = when(cal, 2026, 12, 3, 15)
        let history = days(cal, from: when(cal, 2026, 11, 1), Array(repeating: 8_000, count: 29) + [12_000, 6_000, 11_000, 4_000])
        let p = StepBuckets.period(.week, containing: now, days: history, now: now, calendar: cal)

        #expect(p.bars.count == 7)
        #expect(cal.component(.weekday, from: p.bars[0].start) == 2)
        #expect(p.bars.map(\.steps) == [12_000, 6_000, 11_000, 4_000, 0, 0, 0])
        #expect(p.bars.map(\.met) == [true, false, true, false, false, false, false])
        #expect(p.bars[3].isCurrent)
        #expect(p.bars[4].isFuture)
        #expect(p.counted == 4)
        #expect(p.total == 33_000)
        // Today, still short, is in the total and out of the average.
        #expect(p.average == 9_666)
        #expect(p.met == 2)
        #expect(p.goalLine == 10_000)
        #expect(p.lastIndex == 3)
    }

    @Test func bestIsTheFirstHighestBarOnly() {
        let cal = newYork()
        let now = when(cal, 2026, 12, 6, 20)
        let history = days(cal, from: when(cal, 2026, 11, 30), [5_000, 9_000, 9_000, 2_000, 0, 1, 3])
        let p = StepBuckets.period(.week, containing: now, days: history, now: now, calendar: cal)

        #expect(p.bars.filter(\.isBest).count == 1)
        #expect(p.best?.index == 1)
    }

    @Test func excusedDaysCountAsMet() {
        let cal = newYork()
        let day = cal.startOfDay(for: when(cal, 2026, 12, 2))
        let sick = StepDayValue(date: day, steps: 1_200, goal: 0, excused: true)
        let paused = StepDayValue(date: day, steps: 1_200, goal: 0)

        #expect(sick.met)
        #expect(!paused.met)
    }

    // MARK: Month, across a clock change

    @Test func novemberHasThirtyDaysAcrossTheClockChange() {
        let cal = newYork()
        let now = when(cal, 2026, 12, 10)
        let history = days(cal, from: when(cal, 2026, 11, 1), Array(repeating: 10_500, count: 30))
        let p = StepBuckets.period(.month, containing: when(cal, 2026, 11, 15), days: history, now: now, calendar: cal)

        #expect(p.bars.count == 30)
        #expect(p.bars.allSatisfy { cal.date($0.start, matchesComponents: DateComponents(hour: 0, minute: 0)) })
        // 1 November is the 25-hour day; it's still one bar.
        #expect(cal.component(.day, from: p.bars[1].start) == 2)
        #expect(p.met == 30)
        #expect(p.average == 10_500)
        #expect(!p.isCurrent)
    }

    @Test func averagesSkipDaysBeforeHistoryStarts() {
        let cal = newYork()
        let now = when(cal, 2026, 12, 31, 22)
        // History starts on 20 December.
        let history = days(cal, from: when(cal, 2026, 12, 20), Array(repeating: 7_000, count: 12))
        let p = StepBuckets.period(.month, containing: now, days: history, now: now, calendar: cal)

        #expect(p.counted == 12)
        #expect(p.average == 7_000)
    }

    @Test func missingDaysDoNotTurnIntoZeroOrUnknownGoalsIntoMisses() {
        let cal = newYork()
        let now = when(cal, 2026, 12, 9, 15)
        let monday = cal.startOfDay(for: when(cal, 2026, 12, 7))
        let tuesday = cal.startOfDay(for: when(cal, 2026, 12, 8))
        let today = cal.startOfDay(for: now)
        var history = [monday: StepDayValue(date: monday, steps: 8_000, goal: 8_000),
                       today: StepDayValue(date: today, steps: 0, goal: 8_000)]
        for range in [StepRange.week, .month, .year] {
            let p = StepBuckets.period(range, containing: now, days: history, now: now, calendar: cal)
            #expect(p.total == 8_000 && p.average == 8_000 && p.counted == 2 && p.averaged == 1 && p.met == 1)
            #expect(p.goalDays == 2 && p.excused == 0)
        }
        let week = StepBuckets.period(.week, containing: now, days: history, now: now, calendar: cal)
        #expect(!week.bars[1].hasReading && week.bars[2].hasReading)
        #expect(StepBuckets.goalStreak(history, today: now, calendar: cal, exemptDates: [tuesday]) == 2)
        history[tuesday] = StepDayValue(date: tuesday, steps: 1_000, goal: 0)
        let mixed = StepBuckets.period(.week, containing: now, days: history, now: now, calendar: cal)
        #expect(mixed.goalDays == 2 && mixed.counted == 3 && mixed.goalLine == nil)
    }

    @Test func anHourWithZeroDiffersFromAnHourWithoutSamples() {
        let cal = newYork()
        let now = when(cal, 2026, 12, 9, 15)
        let p = StepBuckets.period(.day, containing: now, days: [:], hours: [0, 0, 100],
                                   hourMask: [1, 2], now: now, calendar: cal)
        #expect(!p.bars[0].hasReading && p.bars[1].hasReading)
        #expect(p.counted == 2 && p.average == 50)
    }

    // MARK: Year

    @Test func yearIsTwelveMonthlyDailyAverages() {
        let cal = newYork()
        let now = when(cal, 2026, 3, 10, 9)
        let history = days(cal, from: when(cal, 2026, 1, 1), Array(repeating: 12_000, count: 31) + Array(repeating: 6_000, count: 28) + Array(repeating: 9_000, count: 10))
        let p = StepBuckets.period(.year, containing: now, days: history, now: now, calendar: cal)

        #expect(p.bars.count == 12)
        #expect(p.bars[0].steps == 12_000)
        #expect(p.bars[0].met)
        #expect(p.bars[1].steps == 6_000)
        #expect(!p.bars[1].met)
        #expect(p.bars[2].steps == 9_000)
        #expect(p.bars[2].isCurrent)
        #expect(p.bars[3].isFuture)
        #expect(p.counted == 69)
        #expect(p.best?.index == 0)
    }

    // MARK: Day and hours

    @Test func hoursBucketByWallClockOnTheDayClocksGoBack() {
        let cal = newYork()
        // 1 November 2026: 1 AM happens twice, an hour apart.
        // 12:30 AM is unambiguous; half an hour on is the first 1 AM (EDT).
        let first = when(cal, 2026, 11, 1, 0, 30).addingTimeInterval(1_800)
        let second = first.addingTimeInterval(3_600)
        #expect(cal.component(.hour, from: second) == 1)
        let samples = [StepHourSample(start: first, steps: 100), StepHourSample(start: second, steps: 50),
                       StepHourSample(start: when(cal, 2026, 11, 1, 9), steps: 700)]
        let hours = StepBuckets.hours(samples, on: first, calendar: cal)

        #expect(hours.count == 24)
        #expect(hours[1] == 150)
        #expect(hours[9] == 700)
        #expect(hours.reduce(0, +) == 850)
    }

    @Test func dayPeriodStopsAtNowAndUsesTheHourlyTarget() {
        let cal = newYork()
        let now = when(cal, 2026, 12, 3, 9, 30)
        var hours = Array(repeating: 0, count: 24)
        hours[7] = 640
        hours[8] = 120
        hours[9] = 300
        let p = StepBuckets.period(.day, containing: now, days: [:], hours: hours, hourTarget: 250, now: now, calendar: cal)

        #expect(p.bars.count == 24)
        #expect(p.total == 1_060)
        #expect(p.counted == 10)
        #expect(p.met == 2)
        #expect(p.bars[9].isCurrent)
        #expect(p.bars[10].isFuture)
        #expect(p.best?.index == 7)
        #expect(p.goalLine == 250)
    }

    // MARK: Paging and comparisons

    @Test func shiftMovesWholePages() {
        let cal = newYork()
        let now = when(cal, 2026, 3, 31)
        let back = StepBuckets.shift(now, .month, by: -1, calendar: cal)
        let span = StepBuckets.interval(.month, containing: back, calendar: cal)

        #expect(cal.component(.month, from: span.start) == 2)
        #expect(cal.component(.day, from: span.start) == 1)
    }

    @Test func changeIsAgainstThePreviousAverage() {
        let cal = newYork()
        let now = when(cal, 2026, 12, 13, 21)
        let history = days(cal, from: when(cal, 2026, 11, 30), Array(repeating: 8_000, count: 7) + Array(repeating: 10_000, count: 7))
        let this = StepBuckets.period(.week, containing: now, days: history, now: now, calendar: cal)
        let last = StepBuckets.period(.week, containing: StepBuckets.shift(now, .week, by: -1, calendar: cal), days: history, now: now, calendar: cal)

        #expect(StepBuckets.change(this, from: last) == 2_000)
        #expect(StepBuckets.change(last, from: StepBuckets.period(.week, containing: when(cal, 2026, 11, 20), days: history, now: now, calendar: cal)) == nil)
    }

    // MARK: Streak and usual

    @Test func streakRunsBackFromTodayAndWaitsForToday() {
        let cal = newYork()
        let now = when(cal, 2026, 12, 6, 10)
        var history = days(cal, from: when(cal, 2026, 12, 1), [3_000, 11_000, 12_000, 10_000, 10_500, 2_000])
        #expect(StepBuckets.goalStreak(history, today: now, calendar: cal) == 4)

        let today = cal.startOfDay(for: now)
        history[today] = StepDayValue(date: today, steps: 10_000, goal: 10_000)
        #expect(StepBuckets.goalStreak(history, today: now, calendar: cal) == 5)
    }

    @Test func missingMorningDoesNotLowerTheUsualCount() {
        let cal = newYork()
        let now = when(cal, 2026, 12, 10, 9, 30)
        var samples = (1...6).map { StepHourSample(start: when(cal, 2026, 12, $0, 8), steps: 700) }
        samples.append(StepHourSample(start: when(cal, 2026, 12, 7, 18), steps: 200))
        #expect(StepBuckets.usualByNow(samples, now: now, calendar: cal) == nil)
        #expect(StepBuckets.usualDay(samples, now: now, calendar: cal) == nil)
        samples.append(StepHourSample(start: when(cal, 2026, 12, 8, 8), steps: 0))
        #expect(StepBuckets.usualByNow(samples, now: now, calendar: cal) == 600)
        #expect(StepBuckets.usualDay(samples, now: now, calendar: cal)?[8] == 600)
    }

    @Test func aRoundedMonthlyAverageCannotHideAnActualShortfall() {
        let cal = newYork()
        let now = when(cal, 2026, 12, 10)
        let first = cal.startOfDay(for: when(cal, 2026, 12, 1))
        var history = days(cal, from: first, [8000, 8000], goal: 8000)
        let second = cal.startOfDay(for: when(cal, 2026, 12, 2))
        history[second] = StepDayValue(date: second, steps: 8000, goal: 8001)
        let p = StepBuckets.period(.year, containing: now, days: history, now: now, calendar: cal)
        #expect(!p.bars[11].met)
        #expect(p.total == 16000 && p.counted == 2)
    }

    @Test func usualByNowAveragesEarlierDaysToTheSameClockTime() {
        let cal = newYork()
        let now = when(cal, 2026, 12, 10, 9, 30)
        var samples: [StepHourSample] = []
        for back in 1...7 {
            let day = cal.date(byAdding: .day, value: -back, to: cal.startOfDay(for: now))!
            samples.append(StepHourSample(start: cal.date(bySettingHour: 8, minute: 0, second: 0, of: day)!, steps: 1_000))
            samples.append(StepHourSample(start: cal.date(bySettingHour: 9, minute: 0, second: 0, of: day)!, steps: 600))
            samples.append(StepHourSample(start: cal.date(bySettingHour: 18, minute: 0, second: 0, of: day)!, steps: 5_000))
        }
        // By 9:30: all of 8 AM and half of 9 AM.
        #expect(StepBuckets.usualByNow(samples, now: now, calendar: cal) == 1_300)
        #expect(StepBuckets.usualByNow(Array(samples.prefix(6)), now: now, calendar: cal) == nil)
    }
}
#endif
