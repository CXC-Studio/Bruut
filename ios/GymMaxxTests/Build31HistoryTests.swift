#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// No live account or Health store. The persistence test uses isolated suites.
@MainActor
@Suite("Build 31 saved workouts", .serialized)
struct Build31HistoryTests {
    private let date = TestDay.one
    private let now = TestDay.three

    private func visit(seconds: TimeInterval = 120, working: Bool = true) -> HistoryLists {
        let log = WorkoutLog(date: date, volume: working ? 1060 : 560, records: [],
                             finished: date.addingTimeInterval(seconds), sessionID: UUID())
        let work = LoggedSet(lift: "Bench Press", date: date, position: 0, weight: 100, reps: 5,
                             record: false, rowID: UUID(), equipment: "Barbell", occurrence: "bench")
        let drop = LoggedSet(lift: "Bench Press", date: date, position: 0, weight: 70, reps: 8, record: false,
                             dropOf: 1, note: "Strict", rowID: UUID(), equipment: "Barbell",
                             occurrence: "bench", parentRowID: UUID())
        return HistoryLists(logs: [log], sets: working ? [work] : [], drops: [drop])
    }

    private func open(_ lists: HistoryLists) -> WorkoutDraft {
        WorkoutEdit.draft(lists.logs[0], sets: lists.sets, drops: lists.drops)
    }

    private func apply(_ draft: WorkoutDraft, _ lists: HistoryLists) throws -> HistoryLists {
        try WorkoutEdit.applying(draft, to: lists, receipt: lists.logs[0], now: now).get()
    }

    @Test func noteSavesKeepBothRowsAndNeverAskToUpdateHealth() throws {
        try withTrainingLog { _ in
            try withLiftHistory { _ in
                let original = visit(seconds: 20.25)
                let receipt = original.logs[0]
                LiftHistory.add(original.sets + original.drops)
                TrainingLog.add(receipt)
                var draft = open(original)
                draft.note = "Paused bench"
                let change = try WorkoutEdit.save(draft, over: receipt, now: now).get()
                #expect(!change.changesHealth)
                #expect(change.after?.finished == receipt.finished)
                #expect(change.after?.volume == 1060)
                #expect(TrainingLog.setNote("Second note", forWorkoutAt: date, sessionID: receipt.sessionID,
                                            previousNote: "Paused bench"))
                let saved = try #require(WorkoutEdit.current())
                #expect(saved.logs.first?.note == "Second note")
                #expect(saved.logs.first?.finished == receipt.finished)
                #expect(saved.sets == original.sets)
                #expect(saved.drops == original.drops)
            }
        }
    }

    @Test func aDropAloneIsStillAVisit() throws {
        let lists = visit(working: false)
        var draft = open(lists)
        #expect(draft.lifts.count == 1)
        #expect(draft.lifts.first?.independentDrops == lists.drops)
        draft.note = "Kept"
        let output = try apply(draft, lists)
        #expect(output.sets.isEmpty)
        #expect(output.drops == lists.drops)
        #expect(output.logs[0].volume == 560)
        #expect(output.logs[0].records.isEmpty)
    }

    @Test func aCorrectionDoesNotRequireTheDropsParentToBeChecked() throws {
        let lists = visit()
        var draft = open(lists)
        draft.lifts[0].sets[0].weight = 110
        let output = try apply(draft, lists)
        #expect(output.drops == lists.drops)
        #expect(output.logs[0].volume == 1110)
        draft.lifts[0].sets[0].done = false
        let onlyDrop = try apply(draft, lists)
        #expect(onlyDrop.sets.isEmpty)
        #expect(onlyDrop.drops == lists.drops)
        #expect(onlyDrop.logs[0].volume == 560)
    }

    @Test func aCheckedDropFollowsItsOpenPlannedParentByIdentity() throws {
        var lists = visit()
        let lift = newBench()
        let first = entry(100, 5)
        let second = SetEntry(weight: 100, reps: 5, prevWeight: 0, prevReps: 0)
        let plan = LiftPrescription(lift: lift, rows: [first, second], temporary: false)
        lists.logs[0].attempts = [LiftAttempt(name: lift.name, request: plan, rows: [first, second], skipped: false)]
        lists.sets[0].occurrence = lift.id
        lists.sets[0].rowID = first.id
        lists.drops[0].occurrence = lift.id
        lists.drops[0].parentRowID = second.id
        var draft = open(lists)
        #expect(draft.lifts[0].sets.last?.done == false)
        #expect(draft.lifts[0].independentDrops.isEmpty)
        draft.lifts[0].sets.removeFirst()
        let output = try apply(draft, lists)
        #expect(output.drops.count == 1)
        #expect(output.drops.first?.parentRowID == second.id)
        #expect(output.drops.first?.dropOf == 0)
        #expect(output.logs[0].volume == 560)
        #expect(output.logs[0].attempts?.first?.done == [])
    }

    @Test func simultaneousChangesAndOrphanedRowsBlockOverwrite() {
        let original = visit()
        var draft = open(original)
        draft.note = "Ignored"
        var changed = original
        changed.drops[0].weight = 75
        #expect(WorkoutEdit.applying(draft, to: changed, receipt: original.logs[0], now: now) == .failure(.missing))
        var other = original.drops[0]
        other.date = TestDay.two
        other.rowID = UUID()
        changed = original
        changed.drops.append(other)
        draft.start = TestDay.two
        #expect(WorkoutEdit.applying(draft, to: changed, receipt: original.logs[0], now: now) == .failure(.sameStart))
    }

    @Test func erasedAndIncompleteValuesCannotSave() throws {
        let lists = visit()
        for field in [EditSet.Field.weight, .reps, .right] {
            var draft = open(lists)
            for text in ["230", "23", "2", ""] {
                draft.lifts[0].sets[0].enter(text, in: field, unit: .lb)
            }
            #expect(draft.hasInvalidEntry)
            #expect(WorkoutEdit.applying(draft, to: lists, receipt: lists.logs[0], now: now) == .failure(.invalid))
        }
        var draft = open(lists)
        for text in ["2..5", "12.", "-3", "x", "1.2222"] {
            draft.lifts[0].sets[0].enter(text, in: .weight, unit: .kg)
            #expect(draft.hasInvalidEntry)
        }
        draft.lifts[0].sets[0].enter("22,5", in: .weight, unit: .kg)
        let output = try apply(draft, lists)
        #expect(output.sets[0].enteredLoad?.token == "22,5")
        #expect(output.sets[0].weight == 50)
        #expect(output.logs[0].volume == 810)
    }

    @Test func movedWorkoutsKeepSecondsAndPauses() throws {
        var lists = visit(seconds: 1200.25)
        lists.logs[0].pausedSeconds = 300
        var draft = open(lists)
        #expect(draft.minutes == 15)
        draft.start = TestDay.two
        let moved = try apply(draft, lists)
        let card = CalendarWorkout(log: moved.logs[0], sets: moved.sets)
        #expect(card.elapsed == 900.25)
        #expect(card.finished == TestDay.two.addingTimeInterval(1200.25))
        #expect(moved.drops[0].date == TestDay.two)
        draft.minutes = 20
        let timed = try apply(draft, lists)
        #expect(timed.logs[0].trainingDuration == 1200)
        #expect(timed.logs[0].finished == TestDay.two.addingTimeInterval(1500))
    }

    @Test func missingDurationSurvivesAnUnrelatedChange() throws {
        var lists = visit()
        lists.logs[0].finished = nil
        var draft = open(lists)
        draft.note = "Kept"
        #expect(try apply(draft, lists).logs[0].finished == nil)
        draft.minutes = 0
        #expect(WorkoutEdit.applying(draft, to: lists, receipt: lists.logs[0], now: now) == .failure(.invalid))
    }

    @Test func todaysScaleCannotChangeAnOldBenchSet() throws {
        var lists = visit()
        lists.drops = []
        lists.logs[0].volume = 2300
        lists.sets.append(LoggedSet(lift: "Push-Up", date: date, position: 0, weight: 0, reps: 10, record: false,
                                    rowID: UUID(), equipment: "Bodyweight", occurrence: "push"))
        for snapshot: Int? in [nil, 180] {
            lists.logs[0].bodyWeightAtFinish = snapshot
            var draft = open(lists)
            draft.lifts[1].sets[0].reps = 8
            #expect(try apply(draft, lists).logs[0].volume == 1940)
            draft.lifts.removeLast()
            #expect(try apply(draft, lists).logs[0].volume == 500)
        }
    }

    @Test func assistedWorkUsesTheSavedLoadOrDeclinesToGuess() throws {
        var lists = visit()
        lists.drops = []
        lists.logs[0].volume = 1800
        lists.sets.append(LoggedSet(lift: "Assisted Pull-Up", date: date, position: 0, weight: 50, reps: 10, record: false,
                                    rowID: UUID(), equipment: "Assisted", occurrence: "assist"))
        var draft = open(lists)
        draft.lifts[1].sets[0].weight = 45
        #expect(WorkoutEdit.applying(draft, to: lists, receipt: lists.logs[0], now: now) == .failure(.unknownLoad))
        lists.logs[0].bodyWeightAtFinish = 180
        #expect(try apply(draft, lists).logs[0].volume == 1850)
    }

    @Test func anInvalidOrFailedHealthWriteNeverDeletesTheExistingCopy() async {
        let export = WorkoutHealthExport(workingSets: 1, dropSets: 1, volume: 1060, records: 0)
        var deletes = 0
        var attempts = 0
        for end in [date, date.addingTimeInterval(20)] {
            let result = await WorkoutSaver.applyCorrection(start: date, end: end, export: export, remove: {
                deletes += 1
                return 1
            }, update: { _, _, _ in
                attempts += 1
                return .failed
            })
            #expect(result == .failed)
        }
        #expect(deletes == 0)
        #expect(attempts == 1)
        let deleted = await WorkoutSaver.applyCorrection(start: nil, end: nil, export: nil, remove: {
            deletes += 1
            return 1
        }, update: { _, _, _ in .failed })
        #expect(deleted == .saved)
        #expect(deletes == 1)
    }

    @Test func duplicateSessionIdentityPreventsEditingOrDeletingEitherVisit() {
        var lists = visit()
        var duplicate = lists.logs[0]
        duplicate.date = TestDay.two
        lists.logs.append(duplicate)
        let draft = open(lists)
        #expect(WorkoutEdit.applying(draft, to: lists, receipt: lists.logs[0], now: now) == .failure(.missing))
        #expect(WorkoutEdit.removing(lists.logs[0], from: lists) == .failure(.missing))
    }

    @Test func timedHoldsUseSecondsInSummariesAndNeverCreateRepVolume() {
        let row = LoggedSet(lift: "Plank", date: date, position: 0, weight: 0, reps: 20, record: false,
                            rowID: UUID(), equipment: "Bodyweight")
        let summary = LiftSummary(LiftSets(name: "Plank", sets: [row]), style: .bodyweight)
        #expect(summary.compact == "20 sec")
        #expect(summary.board.number == "20")
        #expect(summary.board.unit == "sec")
        #expect(!summary.spoken.contains("rep"))
        let original = visit()
        let before = original.sets + original.drops
        #expect(WorkoutEdit.editedVolume(original.logs[0], before: before, after: before + [row]) == 1060)
    }

    @Test func correctingOrRemovingALegacyHoldClearsItsOldRepVolume() throws {
        var lists = visit()
        lists.drops = []
        lists.logs[0].volume = 500 + 20 * 180
        lists.sets.append(LoggedSet(lift: "Plank", date: date, position: 0, weight: 0, reps: 20,
                                    record: false, rowID: UUID(), equipment: "Bodyweight", occurrence: "hold"))
        var draft = open(lists)
        draft.note = "Keep the original receipt"
        #expect(try apply(draft, lists).logs[0].volume == 4100)
        draft.lifts[1].sets[0].reps = 30
        let changed = try apply(draft, lists)
        #expect(changed.logs[0].volume == 500)
        #expect(changed.sets.last?.reps == 30)
        draft.lifts.removeLast()
        #expect(try apply(draft, lists).logs[0].volume == 500)
    }

    @Test func ambiguousLegacyHoldCorrectionsProtectTheReceipt() throws {
        var lists = visit()
        lists.drops = []
        lists.logs[0].volume = 500 + 20 * 180
        lists.sets.append(LoggedSet(lift: "Plank", date: date, position: 0, weight: 0, reps: 20,
                                    record: false, equipment: "Bodyweight", occurrence: "hold"))
        var draft = open(lists)
        draft.lifts.removeLast()
        #expect(WorkoutEdit.applying(draft, to: lists, receipt: lists.logs[0], now: now) == .failure(.unknownLoad))

        lists.sets[1].rowID = UUID()
        lists.sets.append(LoggedSet(lift: "Push-Up", date: date, position: 0, weight: 0, reps: 10,
                                    record: false, rowID: UUID(), equipment: "Bodyweight", occurrence: "push"))
        lists.logs[0].volume += 10 * 180
        draft = open(lists)
        draft.lifts.remove(at: 1)
        #expect(WorkoutEdit.applying(draft, to: lists, receipt: lists.logs[0], now: now) == .failure(.unknownLoad))
        lists.logs[0].bodyWeightAtFinish = 180
        lists.logs[0].volume = 500 + 10 * 180
        #expect(try apply(draft, lists).logs[0].volume == 2300)
    }

    @Test func previousMeasurementRequiresAnExplicitChoice() {
        var form = MsrForm(units: .imperial)
        #expect(form.isEmpty(.weight))
        #expect(form.weightKg == nil)
        form.usePrevious(184.6, in: .weight)
        #expect(form.text(.weight) == "184.6")
        form.press("1", in: .weight)
        #expect(form.text(.weight) == "1")
        form.usePrevious(184.6, in: .weight)
        #expect(form.text(.weight) == "1")
        #expect(form.firstBad == .weight)
    }
}
#endif
