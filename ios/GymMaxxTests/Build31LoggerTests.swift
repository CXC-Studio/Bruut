#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

@MainActor
@Suite("Build 31 workout entry", .serialized)
struct Build31LoggerTests {
    private func entry(_ weight: Int = 230, reps: Int = 6) -> SetEntry {
        .init(weight: weight, reps: reps, prevWeight: 225, prevReps: 5)
    }

    private func withSession(_ run: (WorkoutSession) throws -> Void) rethrows {
        let persists = WorkoutSession.persists
        let handler = WorkoutControl.handler
        WorkoutSession.persists = false
        defer { WorkoutSession.persists = persists; WorkoutControl.handler = handler }
        let s = WorkoutSession()
        let bench = Mock.lifts[0]
        s.lifts = [bench]
        s.reset()
        s.isActive = true
        s.pairs = [:]
        s.sets = [bench.id: [entry(), entry()]]
        defer { s.reset() }
        try run(s)
    }

    @Test func previousAndCurrentAreDistinctBeforeTheFirstTap() {
        let row = entry()
        let bench = Mock.lifts[0]
        #expect(LoggerStyle.last(row, bench)?.value == "\(Units.number(225)) × 5")
        #expect(WorkoutSession.setLine(row, lift: bench, unit: .lb) == "230 × 6")
    }

    @Test func erasedInputRestoresTheRowAndItsUntouchedFollowers() {
        withSession { s in
            let original = s.currentSets
            s.focus(0, .weight)
            for key in ["2", "3", "0", "⌫", "⌫", "⌫"] { s.key(key) }
            #expect(s.currentSets == original)
            #expect(s.buffer.isEmpty)
            s.focus(0, .reps)
            s.key("8")
            #expect(s.currentSets.map(\.reps) == [8, 8])
            s.key("⌫")
            #expect(s.currentSets == original)
        }
    }

    @Test func warmupAndDropBackspaceRestoreTheirExactDrafts() {
        withSession { s in
            let id = s.lift.id
            let warm = WarmupEntry(weight: 45, reps: 5)
            let drop = DropEntry(parent: s.currentSets[0].id, weight: 175, reps: 9)
            s.warmupSets[id] = [warm]
            s.drops[id] = [drop]
            s.focusWarmup(0, .weight, lift: id)
            s.key("2")
            s.key("⌫")
            #expect(s.warmupSets[id]?.first == warm)
            s.focusDrop(drop.id, .reps, lift: id)
            s.key("1")
            s.key("⌫")
            #expect(s.drops[id]?.first == drop)
        }
    }

    @Test func oneOpenDropRequiresFinishConfirmationWithOrWithoutANote() {
        withSession { s in
            let id = s.lift.id
            var first = entry()
            first.done = true
            s.sets[id] = [first]
            s.drops[id] = [DropEntry(parent: first.id, weight: 135, reps: 8)]
            #expect(s.finishNeedsConfirm)
            s.performLive(.finish)
            #expect(s.finishedAt == nil)
            s.drops[id]?[0].note = "Keep"
            #expect(s.finishNeedsConfirm)
            #expect(s.draftNoteWarning != nil)
            s.drops[id]?[0].done = true
            #expect(!s.finishNeedsConfirm)
        }
    }

    @Test func aCorrectionKeepsRestAndRejectsTheStaleCopy() {
        withSession { s in
            let id = s.lift.id
            var original = entry()
            original.done = true
            original.note = "Grip"
            original.rpe = 8
            s.sets[id] = [original, entry()]
            let drop = DropEntry(parent: original.id, weight: 135, reps: 8)
            s.drops[id] = [drop]
            s.activeSet = 1
            let deadline = Date.now.addingTimeInterval(92)
            s.restEndsAt = deadline
            #expect(s.correctLoggedSet(lift: id, original: original, weight: 230, reps: 7, right: nil, entered: nil))
            #expect(!s.correctLoggedSet(lift: id, original: original, weight: 230, reps: 9, right: nil, entered: nil))
            let current = s.currentSets[0]
            #expect(current.id == original.id)
            #expect(current.done && current.reps == 7 && current.rpe == 8 && current.note == "Grip")
            #expect(s.drops[id]?.first == drop)
            #expect(s.restEndsAt == deadline)
            #expect(s.activeSet == 1 && s.setsDone == 1 && s.volume == 1610)
        }
    }

    @Test func emptyFieldsDoNotCommitAndLargeChangesNeedApproval() {
        withSession { s in
            let id = s.lift.id
            var original = entry()
            original.done = true
            s.sets[id] = [original]
            var draft = LoggedSetCorrection(lift: s.lift, row: original, index: 0, field: .weight, unit: .lb)
            for _ in 0..<3 { draft.type("⌫") }
            #expect(!draft.valid)
            draft.field = .reps
            draft.type("9")
            #expect(!draft.valid)
            #expect(!s.correctLoggedSet(lift: id, original: original, weight: 500, reps: 5, right: nil, entered: nil))
            #expect(!s.correctLoggedSet(lift: id, original: original, weight: 230, reps: 0, right: nil, entered: nil))
            #expect(s.currentSets.first == original)
        }
    }

    @Test func correctingOnlyRepsKeepsThePriorPoundsEvenOnAKilogramDisplay() {
        var original = entry(232)
        original.done = true
        var draft = LoggedSetCorrection(lift: Mock.lifts[0], row: original, index: 0, field: .reps, unit: .kg)
        draft.type("7")
        #expect(draft.weight == 232)
        #expect(draft.reps == 7)
        draft.field = .weight
        for digit in Units.number(232, .kg) { draft.type(String(digit)) }
        #expect(draft.weight == 232)
        draft.inputs[.weight] = ""
        for key in ["1", "0", "2", ".", "5"] { draft.type(key) }
        #expect(draft.weight == Units.pounds(102.5, .kg))
        #expect(draft.entered?.unit == .kg)
        #expect(draft.entered?.token == "102.5")
    }

    @Test func timedRowsHaveSecondsAndZeroTonnage() throws {
        let hold = Lift.fresh(try #require(ExerciseLibrary.named("Plank")))
        let push = Lift.fresh(try #require(ExerciseLibrary.named("Push-Up")))
        let row = entry(0, reps: 20)
        #expect(hold.isTimedHold && !push.isTimedHold)
        #expect(hold.volume(of: row) == 0)
        #expect(WorkoutSession.setLine(row, lift: hold) == "20 sec")
        #expect(WorkoutSession.setLine(row, lift: push) == "20 reps")
        #expect(LoggerStyle.result(row, hold) == "20 sec")
    }

    @Test func aSkippedPartnerNeverTakesFocusInEitherDirection() {
        for active in [0, 1] {
            withSession { s in
                let bench = s.lift
                let other = Mock.lifts[2]
                s.lifts = [bench, other]
                s.sets[other.id] = [entry(30), entry(30)]
                s.liftIndex = active
                let soloRest = s.restAfter(s.lift.id)
                s.makeSuperset(bench.id, with: other.id, rest: 90)
                let skipped = s.lifts[1 - active].id
                s.skipLift(skipped)
                s.log(0)
                #expect(s.liftIndex == active && s.openSet == 1)
                #expect(s.restEndsAt != nil || s.restPending)
                #expect(s.restTotal == soloRest)
                #expect(s.upNext?.lift.id == s.lifts[active].id)
                s.undoLast()
                #expect(s.skipped.contains(skipped) && s.setsDone == 0 && s.openSet == 0)
            }
        }
    }

    @Test func finalSetClearsPendingManualRest() {
        withSession { s in
            s.sets[s.lift.id] = [entry()]
            s.restPending = true
            s.log(0)
            #expect(s.setsDone == 1)
            #expect(!s.restPending && s.restEndsAt == nil)
            s.startPendingRest()
            #expect(s.restEndsAt == nil)
        }
    }

    @Test func platePreviewDoesNotChangeTheSessionUntilUse() {
        withSession { s in
            var preview = PlateStack.fewest(for: 230, bar: 45, owned: [45, 25, 10, 5, 2.5])
            let removed = preview.remove(2.5)
            #expect(removed)
            #expect(preview.total == 225)
            #expect(s.currentSets.map(\.weight) == [230, 230])
            s.pickWeight(Units.pounds(preview.total, .lb), carryForward: false)
            #expect(s.currentSets.map(\.weight) == [225, 230])
        }
    }
}
#endif
