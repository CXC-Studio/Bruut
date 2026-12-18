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
        // A scrolling column leaves part of a sixth showing at the edge, so
        // the row says there is more without a "+N".
        let column = HomeLineupFit.column(width: 362, small: false)
        #expect(column <= 64)
        #expect(column * 5.5 <= 362 - 10 + 0.5)
        #expect(HomeLineupFit.column(width: 0, small: true) == 61)
        // Six columns or the small phone take the 50 pt circle.
        #expect(HomeLineupFit.circle(count: 5, small: false) == 56)
        #expect(HomeLineupFit.circle(count: 6, small: false) == 50)
        #expect(HomeLineupFit.circle(count: 3, small: true) == 50)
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
        #expect(done.map(\.mark) == [.record, .done, .done])
        #expect(done.allSatisfy(\.isDone))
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
        #expect(HomeLineupWords.plates([45, 45, 25, 5]) == "45 + 45 + 25 + 5 a side")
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
}
#endif
