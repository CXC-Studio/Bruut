#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Build 29: Home's card F (the lineup), the week counted against the
/// program's real training days, gold only on records that still stand,
/// and the Calculators hub's rough ranges.
@MainActor
@Suite("Build 29: lineup, week, records, ranges")
struct Build29Tests {
    // MARK: Card F

    private func lifts(_ n: Int) -> [HomeLineupLift] {
        (0..<n).map { i in
            HomeLineupLift(id: i, name: "Lift \(i)", icon: "bench", value: "\(100 + i * 5)", big: "\(100 + i * 5)",
                           unit: "lb", detail: "3 × 8")
        }
    }

    @Test func upToSixLiftsFitAndSevenScroll() {
        #expect(HomeLineupFit.columns == 6)
        for n in 1...6 { #expect(!HomeLineupFit.scrolls(n), "\(n) lifts should fit as columns") }
        #expect(HomeLineupFit.scrolls(7))
        #expect(HomeLineupFit.scrolls(8))
        // A scrolling row cuts the sixth circle in half at the edge, so it
        // says there is more without a "+N".
        let circle = HomeLineupFit.circle(count: 7, small: false)
        let column = HomeLineupFit.column(width: 314, circle: circle)
        #expect(abs(column * 5 + circle / 2 - 314) < 0.01)
        // Build 30 ("Refined"): every lift has a circle, 50 pt, and 44 from
        // six lifts or on the small phone (they were 56 and 50).
        #expect(HomeLineupFit.circle(count: 5, small: false) == 50)
        #expect(HomeLineupFit.circle(count: 6, small: false) == 44)
        #expect(HomeLineupFit.circle(count: 3, small: true) == 44)
    }

    @Test func eachStateMarksItsCircles() {
        var today = lifts(5)
        today[0].mark = .next
        #expect(today.filter { $0.mark == .next }.count == 1)
        #expect(today[0].spoken == "Lift 0, 100 lb, next")
        #expect(today[1].spoken == "Lift 1, 105 lb")

        var live = today
        live[0].mark = .done
        live[1].mark = .next
        live[1].dots = [true, false, false]
        #expect(live[0].isDone && !live[1].isDone)
        #expect(live[1].spoken.hasSuffix("under way"))

        let done = HomeLineupBuild.done([
            TrainDoneLift(name: "Barbell Row", sets: 3, weight: 160, reps: 8, record: true, even: true),
            TrainDoneLift(name: "Pull-Up", sets: 3, weight: 0, reps: 10, record: false, even: true),
            TrainDoneLift(name: "Assisted Dip", sets: 3, weight: 40, reps: 8, record: false, even: true,
                          equipment: Equipment.assisted.rawValue),
        ])
        let marks = done.map { $0.mark }
        let allDone = done.allSatisfy { $0.isDone }
        #expect(marks == [.record, .done, .done])
        #expect(allDone)
        #expect(done[1].value == "BW" && done[1].unit == nil)
        #expect(done[2].value == HomeLineupWords.minus + "40")
        #expect(done[0].spoken.hasSuffix("done, a new record"))
    }

    @Test func supersetsShareABarOnlySideBySide() {
        var row = lifts(4)
        HomeLineupBuild.markPairs(&row, ids: ["a", "b", "c", "d"], pairs: ["b": "c"])
        #expect(row.map(\.pair) == [nil, 1, 1, nil])
        var apart = lifts(4)
        HomeLineupBuild.markPairs(&apart, ids: ["a", "b", "c", "d"], pairs: ["a": "c"])
        #expect(apart.allSatisfy { $0.pair == nil })
    }

    @Test func theLineupsWords() {
        #expect(HomeLineupWords.plates([45, 45, 25, 5]) == "2×45 + 25 + 5\u{A0}a\u{A0}side")
        #expect(HomeLineupWords.plates([]) == "just the bar")
        #expect(HomeLineupWords.each("Single-Arm DB Row") == "each arm")
        #expect(HomeLineupWords.each("Dumbbell Curl") == "each hand")
        #expect(HomeLineupWords.holdScheme(sets: 3, seconds: 40) == "3 × 40 s")
        #expect(HomeLineupWords.planMeta(lifts: 5, minutes: 29) == "5 lifts · 29 min")
        #expect(HomeLineupWords.planMeta(lifts: 1, minutes: nil) == "1 lift")
        #expect(HomeLineupWords.planMeta(lifts: 0, minutes: 10) == "")
        #expect(HomeLineupWords.restMeta(name: "Pull", when: "tomorrow", minutes: 29) == "Pull tomorrow · 29 min")
    }

    // MARK: The week's count

    @Test func aSixDayProgramCountsSixDays() throws {
        let ppl = try #require(TrainingProgram.named("6-Day Push Pull Legs"))
        let week = ProgramRun.week(for: ppl)
        #expect(ProgramRun.trainingDays(in: week) == 6)
        #expect(ProgramRun.trainingDays(in: Array("x-x-x-p")) == 4)
        #expect(ProgramRun.trainingDays(in: Array("-------")) == 0)
        // Three done of the six: "3 of 6", never "3 of 4".
        let w = HomeWeek.make(trained: [0, 2, 4], plan: Array("AAAAA-A"), today: 6,
                              target: ProgramRun.trainingDays(in: week))
        #expect(w.count == "3 of 6")
        #expect(!w.met)
        #expect(!w.restsToday)
    }

    // MARK: Gold only on standing records

    @Test func aLaterRecordOnTheSameLiftBeatsTheOneBefore() {
        let day = 86_400.0
        let t0 = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let records: [(id: String, lift: String, date: Date)] = [
            ("bench-1", "Bench Press", t0),
            ("bench-2", "bench press", t0.addingTimeInterval(7 * day)),
            ("bench-3", "Bench Press", t0.addingTimeInterval(14 * day)),
            ("row-1", "Barbell Row", t0.addingTimeInterval(3 * day)),
        ]
        let beaten = RecordStanding.beaten(records)
        #expect(beaten["bench-1"] == t0.addingTimeInterval(7 * day))
        #expect(beaten["bench-2"] == t0.addingTimeInterval(14 * day))
        // The newest on each lift still stands.
        #expect(beaten["bench-3"] == nil)
        #expect(beaten["row-1"] == nil)
        #expect(beaten.count == 2)
        #expect(RecordStanding.beaten([(id: 1, lift: "Squat", date: t0)]).isEmpty)
        #expect(RecordStanding.beatenText(t0).hasPrefix("beaten "))
    }

    // MARK: Rough ranges, never a target

    @Test func theHubShowsRangesNotTargets() {
        let kcal = CalcRange.kcal(2_600)
        #expect(kcal == 2_400...2_800)
        #expect(kcal.lowerBound % 50 == 0 && kcal.upperBound % 50 == 0)
        #expect(CalcRange.text(kcal) == "2,400–2,800")
        #expect(CalcRange.text(150...150) == "150")
        let protein = CalcRange.grams(low: 151.2, high: 183.9)
        #expect(protein == 150...185)
        #expect(CalcRange.grams(low: 190, high: 160) == 160...190)
        let split = CalcRange.macros(kcal: kcal, protein: protein)
        #expect(split.fat.lowerBound <= split.fat.upperBound)
        #expect(split.carbs.lowerBound <= split.carbs.upperBound)
        #expect(split.carbs.lowerBound >= 0)
        #expect(CalcRange.kcal(0) == 0...0)
    }

    // MARK: The finish receipt

    private typealias Row = CompletionReport.LiftRow
    private typealias Trend = CompletionReport.Trend

    private func row(_ id: String, trend: Trend?, sets: Int = 3, record: Bool = false, top: String = "65",
                     scheme: String = "3 × 8") -> Row {
        Row(id: id, lift: id, sets: sets, planned: 3, best: sets == 0 ? nil : "\(top) lb × 8", record: record,
            trend: sets == 0 ? nil : trend, glyph: .dumbbell, scheme: sets == 0 ? "" : scheme,
            top: sets == 0 ? "" : top, unit: nil)
    }

    private func record(_ lift: String) -> CompletionReport.RecordRow {
        CompletionReport.RecordRow(lift: lift, set: "250 lb × 6", was: "was 245 × 1", line: "", kind: .heavier,
                                   gain: 0.02, order: 0)
    }

    @Test func theUpListHoldsOnlyLiftsThatWentUp() {
        let up = Trend(kind: .up, short: "+5 lb", spoken: "up 5 lb on last time", was: "60 × 8")
        let rows = [
            row("Bench Press", trend: up, record: true, top: "250", scheme: "3 × 6"),
            row("Single-Arm DB Row", trend: up),
            row("Pull-Up", trend: Trend(kind: .up, short: "+2 reps", spoken: "up 2 reps on last time", was: "25 reps"),
                top: "BW", scheme: "3 × 10"),
            row("Rear Delt Fly", trend: Trend(kind: .same, short: "Same", spoken: "same as last time")),
            row("Hammer Curl", trend: Trend(kind: .down, short: "−5 lb", spoken: "5 lb under last time")),
            row("Cable Fly", trend: Trend(kind: .first, short: "Baseline", spoken: "first time")),
            row("Lateral Raise", trend: up, sets: 0),
        ]
        let report = CompletionReport(rows: rows, records: [record("Bench Press")], next: [])
        let r = DoneReceipt.make(report: report, volume: 7_745, lastVolume: 7_505, number: 59)
        // Level, down, first-time and skipped lifts aren't listed, and the
        // record lift isn't repeated under its card.
        #expect(r.ups.map(\.lift) == ["Single-Arm DB Row", "Pull-Up"])
        #expect(r.ups[0].gain == "5 lb")
        #expect(r.ups[0].line == "65 × 8 · was 60 × 8")
        #expect(r.ups[1].gain == "2 reps")
        #expect(r.ups[1].line == "10 reps · was 25 reps")
        // The total line shows only when the total went up.
        #expect(r.totalUp == 240)
        #expect(DoneReceipt.make(report: report, volume: 7_745, lastVolume: 7_745, number: 59).totalUp == nil)
        #expect(DoneReceipt.make(report: report, volume: 7_745, lastVolume: 9_000, number: 59).totalUp == nil)
        #expect(DoneReceipt.make(report: report, volume: 7_745, lastVolume: nil, number: 59).totalUp == nil)
        // Nothing went up: nothing listed.
        let flat = CompletionReport(rows: [row("Squat", trend: Trend(kind: .down, short: "−5 lb", spoken: ""))],
                                    records: [], next: [])
        #expect(DoneReceipt.make(report: flat, volume: 100, lastVolume: 200, number: 12).ups.isEmpty)
    }

    @Test func skippedLiftsCollapseToOneLine() {
        let done = row("Bench Press", trend: nil)
        let rows = [done] + (1...5).map { row("Lift \($0)", trend: nil, sets: 0) }
        let r = DoneReceipt.make(report: CompletionReport(rows: rows, records: [], next: []),
                                 volume: 4_500, lastVolume: nil, number: 59)
        #expect(r.skipped == 5)
        #expect(r.ups.isEmpty)
        #expect(DoneReceipt.skippedLine(5) == "5 lifts skipped")
        #expect(DoneReceipt.skippedLine(1) == "1 lift skipped")
        let none = DoneReceipt.make(report: CompletionReport(rows: [done], records: [], next: []),
                                    volume: 10, lastVolume: nil, number: 3)
        #expect(none.skipped == 0)
    }

    @Test func goldShowsOnlyOnARecordDay() {
        let rows = [row("Bench Press", trend: nil, record: true)]
        let withRecord = CompletionReport(rows: rows, records: [record("Bench Press")], next: [])
        let without = CompletionReport(rows: rows, records: [], next: [])
        #expect(DoneReceipt.make(report: withRecord, volume: 1, lastVolume: nil, number: 59).gold)
        #expect(!DoneReceipt.make(report: without, volume: 1, lastVolume: nil, number: 59).gold)
        // First sets aren't records: the first workout has no gold.
        let first = DoneReceipt.make(report: withRecord, volume: 1, lastVolume: nil, number: 1)
        #expect(first.firstEver)
        #expect(!first.gold)
        #expect(first.ups.isEmpty)
        #expect(first.totalUp == nil)
        #expect(DoneReceipt.streakLine(streak: 0, firstEver: true) == "Week one")
        #expect(DoneReceipt.streakLine(streak: 16, firstEver: false) == "16 weeks in a row")
        #expect(DoneReceipt.streakLine(streak: 1, firstEver: false) == "This week")
    }

    @Test func workoutNIsNumberedFromTheLog() {
        let began = Date(timeIntervalSince1970: 1_800_000_000)
        let before = (1...58).map { WorkoutLog(date: began.addingTimeInterval(-Double($0) * 86_400), volume: 100, records: []) }
        // Not yet in the log, and already in it: "Workout 59" both ways.
        #expect(DoneReceipt.number(logs: before, began: began) == 59)
        let saved = before + [WorkoutLog(date: began, volume: 100, records: [])]
        #expect(DoneReceipt.number(logs: saved, began: began) == 59)
        // A workout logged later (an edit back in time) doesn't count.
        let later = saved + [WorkoutLog(date: began.addingTimeInterval(3_600), volume: 100, records: [])]
        #expect(DoneReceipt.number(logs: later, began: began) == 59)
        #expect(DoneReceipt.number(logs: [], began: began) == 1)
        // The receipt never says "Workout 0".
        let none = CompletionReport(rows: [], records: [], next: [])
        #expect(DoneReceipt.make(report: none, volume: 0, lastVolume: nil, number: 0).number == 1)
    }

    @Test func theReceiptWeekMarksDoneDaysAndToday() {
        let days = DoneWeekDay.week(trained: [0: "Push Day", 2: "Pull Day", 6: "Push Day"], today: 6)
        #expect(days.count == 7)
        #expect(days.filter(\.done).map(\.index) == [0, 2, 6])
        #expect(days.filter(\.isToday).map(\.index) == [6])
        #expect(days[6].spoken(medal: true).contains("a record"))
        #expect(!days[0].spoken(medal: true).contains("a record"))
        #expect(DoneView.bare("250 lb × 6") == "250 × 6")
        #expect(DoneView.old("was 245 × 1") == "245 × 1")
        #expect(DoneView.old("est. max 276 lb, was 270") == nil)
    }
}
#endif
