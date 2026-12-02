#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// The Today's Workout and State widgets' data and rules, and the widgets'
/// text rules: what the app writes, which state wins, and how a tag or a
/// time reads. Pure: nothing is read from or saved to the phone.
@MainActor
@Suite("Today and State widgets")
struct WidgetStateTests {
    private var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.firstWeekday = 2
        c.timeZone = TimeZone(identifier: "America/New_York")!
        return c
    }

    private var now: Date { cal.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 15))! }
    private var tomorrow: Date { cal.date(byAdding: .day, value: 1, to: now)! }

    private let trained = TodaySnapshot.Trained(name: "Push Day", seconds: 3_720, sets: 18, volume: 41_250, records: 1)

    private func today(trained: TodaySnapshot.Trained? = nil, record: String? = nil, restDay: Bool = false,
                       deload: Bool = false) -> TodaySnapshot {
        TodaySnapshot(day: cal.startOfDay(for: now), name: "Push Day", programWeek: deload ? 4 : 0, deload: deload,
                      lifts: [.init(name: "Bench Press", sets: 4, reps: 6, top: "230", glyph: LiftGlyph.barbell),
                              .init(name: "Dip", sets: 3, reps: 10, top: "BW", glyph: LiftGlyph.barbell)],
                      trained: trained, record: record, restDay: restDay)
    }

    private func widget(readiness: Int? = nil, streak: Int = 0, week: [Bool] = []) -> WidgetSnapshot {
        WidgetSnapshot(readiness: readiness, verdict: "", streak: streak, week: week,
                       workoutName: "Push Day", workoutDetail: "Bench 230 × 6", programWeek: 0)
    }

    // MARK: Snapshot

    @Test func theSnapshotRoundTripsAndIsSmall() throws {
        let snap = today(trained: trained, record: "Bench Press · 235 × 5")
        let data = try JSONEncoder().encode(snap)
        #expect(data.count < 2_000)
        #expect(try JSONDecoder().decode(TodaySnapshot.self, from: data) == snap)
    }

    @Test func todaysStatesEndAtMidnight() {
        let snap = today(trained: trained, record: "Bench Press · 235 × 5", restDay: true)
        #expect(snap.todaysTrained(on: now, calendar: cal) == trained)
        #expect(snap.todaysRecord(on: now, calendar: cal) == "Bench Press · 235 × 5")
        #expect(snap.isRestDay(on: now, calendar: cal))
        #expect(snap.todaysTrained(on: tomorrow, calendar: cal) == nil)
        #expect(snap.todaysRecord(on: tomorrow, calendar: cal) == nil)
        #expect(!snap.isRestDay(on: tomorrow, calendar: cal))
    }

    @Test func thePlanReadsInOneLine() {
        let snap = today()
        #expect(snap.sizeLine == "2 lifts · 7 sets")
        #expect(snap.detailLine == "Bench 230 × 6 · 2 lifts · 7 sets")
        #expect(TodaySnapshot.trainedLine(trained) == "Push · 62 min · 18 sets · \(WidgetText.number(41_250)) lb")
    }

    // MARK: Which state wins

    @Test func aRecordBeatsEverything() {
        let s = DayState.pick(today: today(trained: trained, record: "Bench Press · 235 × 5"),
                              widget: widget(readiness: 84, streak: 3, week: [true, true]), now: now, calendar: cal)
        #expect(s == .record("Bench Press · 235 × 5"))
    }

    @Test func trainedBeatsReadiness() {
        let s = DayState.pick(today: today(trained: trained), widget: widget(readiness: 40), now: now, calendar: cal)
        #expect(s == .trained(trained))
    }

    @Test func readinessGivesItsBand() {
        #expect(DayState.pick(today: today(), widget: widget(readiness: 84), now: now, calendar: cal) == .readiness(.ready, score: 84))
        #expect(DayState.pick(today: today(), widget: widget(readiness: 61), now: now, calendar: cal) == .readiness(.hold, score: 61))
        #expect(DayState.pick(today: today(), widget: widget(readiness: 38), now: now, calendar: cal) == .readiness(.backOff, score: 38))
    }

    @Test func aStreakShowsOnlyOnceTheWeekIsOnTarget() {
        let on = DayState.pick(today: today(), widget: widget(streak: 6, week: [true, true, true]), now: now, calendar: cal)
        #expect(on == .streak(weeks: 6))
        let notYet = DayState.pick(today: today(), widget: widget(streak: 6, week: [true, false, false]), now: now, calendar: cal)
        #expect(notYet == .upNext(name: "Push Day", detail: today().detailLine))
    }

    @Test func restDayThenDeloadThenUpNext() {
        let rest = DayState.pick(today: today(restDay: true), widget: widget(week: [true, false]), now: now, calendar: cal)
        #expect(rest == .restDay(done: 1, target: 2))
        let deload = DayState.pick(today: today(deload: true), widget: widget(), now: now, calendar: cal)
        #expect(deload == .deload(week: 4))
        // Yesterday's record and workout are over: today is up next.
        let stale = DayState.pick(today: today(trained: trained, record: "Bench Press · 235 × 5"), widget: widget(),
                                  now: tomorrow, calendar: cal)
        #expect(stale == .upNext(name: "Push Day", detail: today().detailLine))
        // Nothing written yet: the main snapshot's plan.
        #expect(DayState.pick(today: nil, widget: widget(), now: now, calendar: cal) == .upNext(name: "Push Day", detail: "Bench 230 × 6"))
    }

    // MARK: Text rules

    @Test func tagsAreShortCaps() {
        #expect(WidgetText.tag("Push Day") == "PUSH")
        #expect(WidgetText.tag("Upper B") == "UPPER B")
        #expect(WidgetText.tag("Your workout") == "WORKOUT")
        #expect(WidgetText.tag("Bench & Overhead Press") == "BENCH")
        #expect(WidgetText.tag("  ") == "WORKOUT")
        #expect(WidgetText.tag("Day") == "DAY")
    }

    @Test func durationsReadLikeTheTimer() {
        #expect(WidgetText.duration(0) == "0:00")
        #expect(WidgetText.duration(2_885) == "48:05")
        #expect(WidgetText.duration(3_730) == "62:10")
        #expect(WidgetText.minutes(30) == "<1 min")
        #expect(WidgetText.minutes(3_720) == "62 min")
    }

    @Test func liftsGetAPictogram() {
        #expect(LiftGlyph.symbol(for: "Bench Press") == LiftGlyph.barbell)
        #expect(LiftGlyph.symbol(for: "Back Squat") == LiftGlyph.legs)
        #expect(LiftGlyph.symbol(for: "Barbell Row") == LiftGlyph.pull)
        #expect(LiftGlyph.symbol(for: "Deadlift") == LiftGlyph.pull)
        #expect(LiftGlyph.symbol(for: "Incline DB Press") == LiftGlyph.dumbbell)
        #expect(LiftGlyph.symbol(for: "Lateral Raise") == LiftGlyph.dumbbell)
        #expect(LiftGlyph.symbol(for: "Hanging Leg Raise") == LiftGlyph.core)
        #expect(LiftGlyph.symbol(for: "Something New") == LiftGlyph.dumbbell)
    }
}
#endif
