#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

@MainActor
@Suite("V9 working history and load review", .serialized)
struct CoachMemoryV9Tests {
    @Test func recordMarksSurvivePoundProjectionAndRestore() throws {
        let lift = newBench()
        let kg = try #require(EnteredLoad("22.5", unit: .kg))
        let lb = try #require(EnteredLoad("50", unit: .lb))
        let before = LiftHistory.raise(.empty, weight: 50, reps: 9, rule: .load, when: "Mar 1", mark: kg)
        var current = entry(50, 8)
        current.enteredLoad = lb
        #expect(LiftHistory.beats(current, lift: lift, best: before))
        let words = RecordWording.describe(set: current, lift: lift, over: before)
        #expect(words.kind == .heaviest)
        #expect(words.line.contains("22.5 kg"))
        #expect(words.line.contains("50 lb"))
        let best = LiftHistory.raised(before, by: current, lift: lift)
        let data = try JSONEncoder().encode(best)
        let decoded = try JSONDecoder().decode(LiftBest.self, from: data)
        #expect(decoded.frontier?.count == 2)
        #expect(decoded.mark == lb)
        #expect(LiftHistory.mostReps(decoded, at: 50, rule: .load, mark: kg) == 9)
        #expect(LiftHistory.mostReps(decoded, at: 50, rule: .load, mark: lb) == 8)
        let oldData = Data(#"{"weight":50,"reps":9,"e1rm":65,"when":"Mar 1"}"#.utf8)
        let legacy = try JSONDecoder().decode(LiftBest.self, from: oldData)
        #expect(legacy.mark == nil && legacy.reps == 9)
    }

    @Test func onlyTheActualSetOwnsItsDate() {
        let before = LiftBest(weight: 405, reps: 1, e1rm: 405, when: "Mar 1")
        let next = LiftHistory.raise(before, weight: 365, reps: 5, rule: .load, when: "Mar 5")
        #expect(next.e1rm == 426)
        #expect(next.when == "Mar 1")
        let changed = LiftHistory.raise(next, weight: 405, reps: 2, rule: .load, when: "Mar 7")
        #expect(changed.when == "Mar 7")
    }

    @Test func useTheActualMarkAtTheCap() throws {
        let a = try #require(EnteredLoad("22,500", unit: .kg))
        let b = try #require(EnteredLoad("50", unit: .lb))
        #expect(LiftHistory.reviewLoad(55, unit: .lb, last: a))
        #expect(!LiftHistory.reviewLoad(55, unit: .lb, last: b))
        #expect(LiftHistory.reviewLoad(55, unit: .lb, last: nil))
        #expect(!LiftHistory.reviewLoad(61, unit: .kg, last: EnteredLoad("25", unit: .kg)))
        #expect(LiftHistory.reviewLoad(61, unit: .kg, last: EnteredLoad("24.999", unit: .kg)))
        #expect(LiftHistory.reviewLoad(49, unit: .lb, last: b, assisted: true))
        let row = SetEntry(weight: 120, reps: 10, prevWeight: 80, prevReps: 10)
        #expect(LiftHistory.restoredLoadNeedsConfirmation(row, target: 120, unit: .lb, assisted: false))
        #expect(!LiftHistory.restoredLoadNeedsConfirmation(row, target: 80, unit: .lb, assisted: false))
    }

    @Test func onlyTheOriginalSlotCanBeReplaced() throws {
        let rows = [entry(95, 6), entry(95, 6), entry(95, 6)]
        var request = LiftPrescription(lift: newBench(), rows: rows, temporary: false)
        var attempt = [rows[0], rows[2], entry(95, 6)]
        #expect(!request.qualifies(attempt))
        var replacement = rows[1]
        replacement.replacementFor = replacement.id
        replacement.done = false
        #expect(!request.qualifies(attempt + [replacement]))
        replacement.done = true
        attempt.append(replacement)
        #expect(request.qualifies(attempt))
        #expect(!request.qualifies(attempt + [replacement]))
        request.stopped = true
        let data = try JSONEncoder().encode(request)
        let restored = try JSONDecoder().decode(LiftPrescription.self, from: data)
        #expect(restored.stopped == true)
        #expect(!restored.qualifies(attempt))
    }

    @Test func stableRepsDoNotProveFailure() {
        let same = Array(repeating: [10, 9, 8], count: 4)
        #expect(Plateau.trend(same, target: 8) == .stable)
        #expect(Plateau.trend(same, target: 10) == .repeatedShortfall)
        #expect(Plateau.trend(same, target: 10, maintenance: true) == .maintenance)
        #expect(Plateau.trend([[10, 9, 8], [9, 9, 9]], target: 8) == .mixed)
        #expect(Plateau.trend([[10, 9, 8], [10, 10, 8]], target: 8) == .improving)
        #expect(Plateau.trend([[10, 9, 8], [10, 8, 8], [9, 8, 8]], target: 8) == .declining)
        #expect(Plateau.trend([[10, 9], [10, 9, 8]], target: 8) == .insufficient)
    }

    @Test func neverRoundAnUnsupportedRackSize() {
        #expect(DumbbellRack.enteredSize("22,50", unit: .kg) == 225)
        #expect(DumbbellRack.enteredSize("22.49", unit: .kg) == nil)
        #expect(DumbbellRack.enteredSize("nan", unit: .kg) == nil)
        #expect(DumbbellRack.enteredSize("10.5", unit: .lb) == nil)
        #expect(DumbbellRack(storageText: #"{"version":2,"slots":[50]}"#) == nil)
        #expect(DumbbellRack(storageText: #"{"slots":[100],"missing":[100]}"#) == nil)
        #expect(StationBook.requires(" Smith "))
        var rack = DumbbellRack.standard
        let inserted = rack.add(pounds: Int.max)
        #expect(!inserted)
    }
}
#endif
