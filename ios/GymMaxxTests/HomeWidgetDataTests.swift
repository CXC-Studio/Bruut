#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// A Gregorian calendar in a fixed zone, so every run sees the same days.
private func gregorian(firstWeekday: Int = 2, zone: String = "America/New_York") -> Calendar {
    var c = Calendar(identifier: .gregorian)
    c.firstWeekday = firstWeekday
    c.timeZone = TimeZone(identifier: zone)!
    c.locale = Locale(identifier: "en_US_POSIX")
    return c
}

private func at(_ cal: Calendar, _ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12) -> Date {
    cal.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
}

private func workout(_ date: Date, volume: Int = 10_000, record: Bool = false) -> HeatmapSnapshot.Workout {
    HeatmapSnapshot.Workout(date: date, volume: volume, hasRecord: record)
}

/// The widget snapshots (what the app writes to the App Group) and the
/// widget heatmap's maths. Pure: nothing is read from or saved to the phone.
@MainActor
@Suite("Home Screen widget data")
struct HomeWidgetDataTests {
    // MARK: Encode and decode

    @Test func heatmapSnapshotRoundTrips() throws {
        let cal = gregorian()
        let now = at(cal, 2026, 12, 2, 15)
        let snap = HeatmapSnapshot.make([workout(at(cal, 2026, 12, 1), record: true),
                                         workout(at(cal, 2026, 11, 20), volume: 4_000)],
                                        calendar: cal, now: now)
        let data = try JSONEncoder().encode(snap)
        let back = try JSONDecoder().decode(HeatmapSnapshot.self, from: data)
        #expect(back == snap)
        // Small enough for UserDefaults many times over.
        #expect(data.count < 8_000)
    }

    @Test func waterSnapshotAndInboxRoundTrip() throws {
        let cal = gregorian()
        let water = WaterSnapshot(day: cal.startOfDay(for: at(cal, 2026, 12, 2)), milliliters: 1_234.5,
                                  goal: 3_000, glass: 350, ounces: false)
        let back = try JSONDecoder().decode(WaterSnapshot.self, from: JSONEncoder().encode(water))
        #expect(back == water)

        let inbox = [PendingWater(id: UUID(), date: at(cal, 2026, 12, 2, 9), milliliters: 250),
                     PendingWater(id: UUID(), date: at(cal, 2026, 12, 2, 10), milliliters: nil)]
        let inboxBack = try JSONDecoder().decode([PendingWater].self, from: JSONEncoder().encode(inbox))
        #expect(inboxBack == inbox)
        #expect(inboxBack[1].milliliters == nil)
    }

    // MARK: The snapshot's days

    @Test func makeCountsEachDayItsWorkoutsVolumeAndRecords() {
        let cal = gregorian()
        let now = at(cal, 2026, 12, 2, 15)
        let snap = HeatmapSnapshot.make([
            workout(at(cal, 2026, 12, 2, 7), volume: 5_000),
            workout(at(cal, 2026, 12, 2, 18), volume: 3_000, record: true),
            workout(at(cal, 2026, 11, 30), volume: -50),
            // Outside the window: too old, and a clock set ahead.
            workout(at(cal, 2024, 1, 1)),
            workout(at(cal, 2026, 12, 5)),
        ], calendar: cal, now: now, days: 30)

        #expect(snap.workouts.count == 30)
        #expect(snap.volumes.count == 30)
        #expect(snap.start == at(cal, 2026, 11, 3, 0))
        #expect(snap.firstWeekday == 2)
        let today = snap.day(now, calendar: cal)
        #expect(today == HeatmapSnapshot.Day(workouts: 2, volume: 8_000, record: true))
        // A negative volume counts the workout but adds no weight.
        #expect(snap.day(at(cal, 2026, 11, 30), calendar: cal) == HeatmapSnapshot.Day(workouts: 1, volume: 0, record: false))
        #expect(snap.workouts.reduce(0, +) == 3)
        #expect(snap.records == [29])
        // Days outside the snapshot read as nothing.
        #expect(snap.day(at(cal, 2026, 12, 3), calendar: cal) == .empty)
        #expect(snap.day(at(cal, 2026, 10, 1), calendar: cal) == .empty)
    }

    @Test func dayOffsetsHoldAcrossTheClockChange() {
        let cal = gregorian()
        // US clocks went back on 1 November 2026.
        let now = at(cal, 2026, 11, 3, 9)
        let snap = HeatmapSnapshot.make([workout(at(cal, 2026, 10, 31, 23)), workout(at(cal, 2026, 11, 1, 0))],
                                        calendar: cal, now: now, days: 5)
        #expect(snap.start == at(cal, 2026, 10, 30, 0))
        #expect(snap.workouts == [0, 1, 1, 0, 0])
    }

    // MARK: Greens

    @Test func tierMatchesTheProfileHeatmap() {
        let peaks = [0, 1, 3, 900, 10_000]
        let volumes = [0, 1, 300, 333, 334, 600, 667, 900, 10_000, 20_000]
        let day = at(gregorian(), 2026, 12, 2)
        for peak in peaks {
            for volume in volumes {
                let profile = HeatmapDay(date: day, isToday: false, isFuture: false,
                                         workouts: [CalendarWorkout(start: day, volume: volume)])
                #expect(HeatmapGrid.tier(volume: volume, peak: peak) == profile.tier(peak: peak),
                        "volume \(volume), peak \(peak)")
            }
        }
    }

    /// The widget's five weeks look exactly like the Profile card's: the
    /// same days, levels, greens and today.
    @Test func fiveWeeksMatchTheProfileHeatmap() {
        let cal = gregorian()
        let now = at(cal, 2026, 12, 2, 15)
        let logs = [
            WorkoutLog(date: at(cal, 2026, 11, 3, 18), volume: 12_000, records: []),
            WorkoutLog(date: at(cal, 2026, 11, 10, 18), volume: 4_000, records: ["Bench Press"]),
            WorkoutLog(date: at(cal, 2026, 11, 24, 7), volume: 6_000, records: []),
            WorkoutLog(date: at(cal, 2026, 11, 24, 19), volume: 2_000, records: []),
            WorkoutLog(date: at(cal, 2026, 12, 2, 8), volume: 0, records: []),
            WorkoutLog(date: at(cal, 2026, 9, 1, 8), volume: 90_000, records: []),
        ]
        let profile = WorkoutHeatmap.make(logs: logs, sets: [], calendar: cal, now: now)
        let snap = HeatmapSnapshot.make(logs.map { workout($0.date, volume: $0.volume, record: !$0.records.isEmpty) },
                                        calendar: cal, now: now)
        let widget = HeatmapGrid.weeks(5, snapshot: snap, calendar: cal, now: now)

        #expect(widget.count == 5)
        #expect(widget.allSatisfy { $0.count == 7 })
        let peak = profile.peakVolume
        for (w, column) in widget.enumerated() {
            for (d, cell) in column.enumerated() {
                let day = profile.weeks[w][d]
                #expect(cell.date == day.date)
                #expect(cell.isToday == day.isToday)
                #expect(cell.workouts == day.workouts.count)
                switch day.level {
                case .future: #expect(cell.level == .future)
                case .rest: #expect(cell.level == .rest)
                case .trained: #expect(cell.level == .trained)
                case .record: #expect(cell.level == .record)
                }
                #expect(cell.tier == day.tier(peak: peak))
            }
        }
        // Wednesday of the last week is today, and the days after it are to come.
        #expect(widget[4][2].isToday)
        #expect(widget[4][3...].allSatisfy { $0.level == .future })
        // The 90,000 lb day is outside the grid, so it doesn't flatten the greens.
        #expect(widget[0][1].tier == 3)
    }

    @Test func weeksWithoutASnapshotAreRestDays() {
        let cal = gregorian()
        let now = at(cal, 2026, 12, 2, 15)
        let grid = HeatmapGrid.weeks(17, snapshot: nil, calendar: cal, now: now)
        #expect(grid.count == 17)
        #expect(grid.flatMap { $0 }.allSatisfy { $0.level == .rest || $0.level == .future })
        #expect(grid.flatMap { $0 }.filter(\.isToday).count == 1)
        #expect(HeatmapGrid.weeks(0, snapshot: nil, calendar: cal, now: now).isEmpty)
    }

    @Test func daysPastTheSnapshotAreRestNotFuture() {
        let cal = gregorian()
        let written = at(cal, 2026, 11, 30, 20)
        let snap = HeatmapSnapshot.make([workout(written)], calendar: cal, now: written)
        // Two days later, without the app.
        let now = at(cal, 2026, 12, 2, 9)
        let week = HeatmapGrid.weeks(1, snapshot: snap, calendar: cal, now: now)[0]
        #expect(week[0].level == .trained)         // Monday 30 Nov
        #expect(week[1].level == .rest)            // Tuesday
        #expect(week[2].level == .rest)            // today
        #expect(week[2].isToday)
        #expect(week[3].level == .future)
    }

    @Test func rowsTurnColumnsAround() {
        let cal = gregorian()
        let columns = HeatmapGrid.weeks(3, snapshot: nil, calendar: cal, now: at(cal, 2026, 12, 2))
        let rows = HeatmapGrid.rows(columns)
        #expect(rows.count == 7)
        #expect(rows.allSatisfy { $0.count == 3 })
        #expect(rows[2][1]?.date == columns[1][2].date)
    }

    @Test func monthNamesSitOverTheWeekTheMonthBegins() {
        let cal = gregorian()
        // Monday 2 Nov to Sunday 6 Dec 2026: 1 Dec is the Tuesday of the last week.
        let columns = HeatmapGrid.weeks(5, snapshot: nil, calendar: cal, now: at(cal, 2026, 12, 2))
        let marks = HeatmapGrid.monthStarts(columns, calendar: cal)
        #expect(marks == [MonthMark(column: 4, date: at(cal, 2026, 12, 1, 0))])
        // Six weeks back from 2 Nov puts 1 Nov (a Sunday) in the first column.
        let wider = HeatmapGrid.weeks(6, snapshot: nil, calendar: cal, now: at(cal, 2026, 12, 2))
        #expect(HeatmapGrid.monthStarts(wider, calendar: cal).map(\.column) == [0, 5])
    }

    // MARK: Months

    @Test func twelveMonthsEndWithThisOneAndPadToWeeks() {
        let cal = gregorian()
        let now = at(cal, 2026, 12, 2, 15)
        let snap = HeatmapSnapshot.make([workout(at(cal, 2026, 1, 15)), workout(at(cal, 2026, 12, 1))],
                                        calendar: cal, now: now)
        let months = HeatmapGrid.months(12, snapshot: snap, calendar: cal, now: now)
        #expect(months.count == 12)
        #expect(months.first?.start == at(cal, 2026, 1, 1, 0))
        #expect(months.last?.start == at(cal, 2026, 12, 1, 0))
        #expect(months.allSatisfy { m in m.rows.allSatisfy { $0.count == 7 } })
        // December 2026 starts on a Tuesday: one blank before it on a Monday-first week.
        let december = months[11]
        #expect(december.rows[0][0] == nil)
        #expect(december.rows[0][1]?.date == at(cal, 2026, 12, 1, 0))
        #expect(december.cells.count == 31)
        #expect(december.cells.filter(\.isToday).count == 1)
        #expect(HeatmapGrid.workouts(in: months.flatMap(\.cells)) == 2)
        #expect(months[0].cells.first { $0.date == at(cal, 2026, 1, 15, 0) }?.level == .trained)
    }

    @Test func workoutsThisMonthAndItsLine() {
        let cal = gregorian()
        let now = at(cal, 2026, 12, 2, 15)
        let snap = HeatmapSnapshot.make([workout(at(cal, 2026, 12, 1)), workout(at(cal, 2026, 12, 2, 7)),
                                         workout(at(cal, 2026, 12, 2, 19)), workout(at(cal, 2026, 11, 30))],
                                        calendar: cal, now: now)
        #expect(HeatmapGrid.workouts(inMonthOf: now, snapshot: snap, calendar: cal) == 3)
        #expect(HeatmapGrid.workouts(inMonthOf: now, snapshot: nil, calendar: cal) == 0)
        #expect(HeatmapGrid.monthLine(0) == "No workouts yet this month")
        #expect(HeatmapGrid.monthLine(1) == "1 workout this month")
        #expect(HeatmapGrid.monthLine(12) == "12 workouts this month")
    }

    // MARK: Water

    @Test func waterTotalIsTodaysOnly() {
        let cal = gregorian()
        let snap = WaterSnapshot(day: at(cal, 2026, 12, 2, 0), milliliters: 1_000, goal: 2_000, glass: 350, ounces: false)
        #expect(snap.total(on: at(cal, 2026, 12, 2, 23), calendar: cal) == 1_000)
        #expect(snap.progress(on: at(cal, 2026, 12, 2, 23), calendar: cal) == 0.5)
        #expect(snap.total(on: at(cal, 2026, 12, 3, 0), calendar: cal) == 0)

        let same = snap.adding(350, at: at(cal, 2026, 12, 2, 20), calendar: cal)
        #expect(same.milliliters == 1_350)
        #expect(same.day == snap.day)
        let next = snap.adding(350, at: at(cal, 2026, 12, 3, 8), calendar: cal)
        #expect(next.day == at(cal, 2026, 12, 3, 0))
        #expect(next.milliliters == 350)
        // A tap dated before the saved day changes nothing.
        #expect(snap.adding(350, at: at(cal, 2026, 12, 1, 8), calendar: cal) == snap)
    }

    @Test func waterTextMatchesWaterUnit() {
        let oz = WaterSnapshot(day: .now, milliliters: 0, goal: 0, glass: WaterUnit.ounces.inMilliliters(12), ounces: true)
        let ml = WaterSnapshot(day: .now, milliliters: 0, goal: 0, glass: 345, ounces: false)
        for amount in [0.0, 1, 29.5, 355, 1_049.6, 2_957.35] {
            #expect(oz.number(amount) == WaterUnit.ounces.number(amount))
            #expect(ml.number(amount) == WaterUnit.milliliters.number(amount))
            #expect(ml.number(amount, preset: true) == WaterUnit.milliliters.number(amount, style: .preset))
        }
        #expect(oz.glassText == "+12 oz")
        #expect(ml.glassText == "+350 ml")
        #expect(ml.number(.infinity) == "0")
        // Your drink at a litre or more reads in litres, as the app says it.
        let litre = WaterSnapshot(day: .now, milliliters: 0, goal: 0, glass: 1_000, ounces: false)
        let big = WaterSnapshot(day: .now, milliliters: 0, goal: 0, glass: 1_500, ounces: false)
        let jug = WaterSnapshot(day: .now, milliliters: 0, goal: 0, glass: WaterUnit.ounces.inMilliliters(32), ounces: true)
        #expect(litre.glassText == "+1 L")
        #expect(big.glassText == "+1.5 L")
        #expect(big.drinkText == WaterUnit.milliliters.drinkLabel(1_500))
        #expect(jug.glassText == "+32 oz")
    }
}
#endif
