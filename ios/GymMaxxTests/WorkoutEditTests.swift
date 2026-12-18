#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Build 28: a finished workout can be corrected or deleted, and everything
/// read from the history follows: records and their gold, the lift's best,
/// est. max and history (its chart), the workout's volume and record line,
/// the weeks, the streak and the last visit, and the next suggested weights.
/// Every test works on lists of its own; the phone's are never touched.
@MainActor
@Suite("Editing and deleting a finished workout", .serialized)
struct WorkoutEditTests {
    private let bench = "Bench Press"

    private func isolated(_ body: () throws -> Void) throws {
        try withTrainingLog { _ in try withLiftHistory { _ in try body() } }
    }

    private func volume(_ weight: Int, _ reps: Int = 5) -> Int {
        newBench().volume(of: entry(weight, reps))
    }

    /// One bench set of five a workout, flagged and receipted the way
    /// Finish writes them.
    private func seed(_ days: [(Date, Int)]) {
        let rows = PlateWall.flagged(days.map { logged(bench, $0.0, 0, $0.1, 5) }, lift: { _ in newBench() })
        LiftHistory.add(rows)
        for (date, weight) in days {
            let record = rows.contains { $0.date == date && $0.record }
            TrainingLog.add(WorkoutLog(date: date, volume: volume(weight), records: record ? [bench] : [],
                                       topSet: record ? "\(bench) \(Units.number(weight)) × 5" : nil,
                                       finished: date.addingTimeInterval(3600)))
        }
    }

    private func records() -> [Date: Bool] {
        Dictionary(LiftHistory.all.map { ($0.date, $0.record) }, uniquingKeysWith: { $0 || $1 })
    }

    private func receipt(_ date: Date) throws -> WorkoutLog {
        try #require(TrainingLog.logs.first { $0.date == date })
    }

    /// Opens the workout the way the edit page does, changes it and saves.
    @discardableResult
    private func edit(_ date: Date, _ change: (inout WorkoutDraft) -> Void) throws -> WorkoutEdit.Change {
        let lists = try #require(WorkoutEdit.current())
        let original = try #require(WorkoutEdit.receipt(at: date))
        var draft = WorkoutEdit.draft(original, sets: lists.sets, drops: lists.drops)
        change(&draft)
        return try WorkoutEdit.save(draft, over: original).get()
    }

    private func delete(_ date: Date) throws -> WorkoutEdit.Undo {
        try WorkoutEdit.delete(try #require(WorkoutEdit.receipt(at: date))).get()
    }

    private func streak(now: Date) -> Int {
        TrainingLog.summary(logs: TrainingLog.logs, restDays: [], target: 1, now: now, weeksBack: 12).streak
    }

    // MARK: Records, the best and the chart

    /// The newest record edited down: it loses its gold, and the workout
    /// before it holds the best again.
    @Test func aRecordEditedDownGivesTheBestBackToTheOneBefore() throws {
        try isolated {
            seed([(TestDay.one, 180), (TestDay.two, 200), (TestDay.three, 220)])
            #expect(records() == [TestDay.one: false, TestDay.two: true, TestDay.three: true])
            let before = LiftHistory.apply(newBench())
            #expect(before.best == 220)
            let volumeBefore = try receipt(TestDay.three).volume

            try edit(TestDay.three) { $0.lifts[0].sets[0].weight = 190 }

            #expect(records() == [TestDay.one: false, TestDay.two: true, TestDay.three: false])
            let after = LiftHistory.apply(newBench())
            #expect(after.best == 200)
            #expect(after.e1rm < before.e1rm)
            #expect(after.history.first?.sets == ["190×5"])
            let edited = try receipt(TestDay.three)
            #expect(edited.records.isEmpty)
            #expect(edited.topSet == nil)
            #expect(edited.volume == volumeBefore - (volume(220) - volume(190)))
            // The workout before keeps its gold and its record line.
            #expect(try receipt(TestDay.two).records == [bench])
            #expect(TrainingLog.verifiedVisits(TrainingLog.logs, now: .now).count == 3)
        }
    }

    /// An earlier record edited down: a later workout it was holding back
    /// becomes the record, with its gold and its record line.
    @Test func aLaterWorkoutTakesTheRecordWhenAnEarlierOneIsEditedDown() throws {
        try isolated {
            seed([(TestDay.one, 200), (TestDay.two, 220), (TestDay.three, 210)])
            #expect(records() == [TestDay.one: false, TestDay.two: true, TestDay.three: false])

            try edit(TestDay.two) { $0.lifts[0].sets[0].weight = 190 }

            #expect(records() == [TestDay.one: false, TestDay.two: false, TestDay.three: true])
            #expect(LiftHistory.apply(newBench()).best == 210)
            #expect(try receipt(TestDay.two).records.isEmpty)
            let later = try receipt(TestDay.three)
            #expect(later.records == [bench])
            #expect(later.topSet == "\(bench) \(Units.number(210)) × 5")
        }
    }

    /// Edited back up, the record comes back.
    @Test func editingBackUpRestoresTheRecord() throws {
        try isolated {
            seed([(TestDay.one, 200), (TestDay.two, 220)])
            try edit(TestDay.two) { $0.lifts[0].sets[0].weight = 190 }
            #expect(records()[TestDay.two] == false)
            try edit(TestDay.two) { $0.lifts[0].sets[0].weight = 230 }
            #expect(records()[TestDay.two] == true)
            #expect(LiftHistory.apply(newBench()).best == 230)
            #expect(try receipt(TestDay.two).records == [bench])
        }
    }

    // MARK: Sets, times and the note

    @Test func setsAddedAndRemovedCountInTheVolume() throws {
        try isolated {
            seed([(TestDay.one, 200)])
            let start = try receipt(TestDay.one).volume
            try edit(TestDay.one) { draft in
                WorkoutEdit.addSet(to: &draft.lifts[0])
                draft.lifts[0].sets[1].reps = 3
            }
            #expect(LiftHistory.all.filter { $0.date == TestDay.one }.map(\.reps) == [5, 3])
            #expect(try receipt(TestDay.one).volume == start + volume(200, 3))
            // A set unticked is no longer logged.
            try edit(TestDay.one) { $0.lifts[0].sets[1].done = false }
            #expect(LiftHistory.all.filter { $0.date == TestDay.one }.count == 1)
            #expect(try receipt(TestDay.one).volume == start)
        }
    }

    @Test func aNewStartMovesTheWholeWorkout() throws {
        try isolated {
            seed([(TestDay.one, 200), (TestDay.two, 210)])
            let moved = TestDay.two.addingTimeInterval(-3 * 3600)
            try edit(TestDay.two) { draft in
                draft.start = moved
                draft.minutes = 50
                draft.note = "  Felt strong  "
            }
            #expect(TrainingLog.logs.contains { $0.date == TestDay.two } == false)
            let log = try receipt(moved)
            #expect(log.finished == moved.addingTimeInterval(50 * 60))
            #expect(log.note == "Felt strong")
            #expect(LiftHistory.all.filter { $0.date == moved }.count == 1)
            #expect(LiftHistory.all.contains { $0.date == TestDay.two } == false)
            #expect(TrainingLog.verifiedVisits(TrainingLog.logs, now: .now).map(\.date).contains(moved))
            #expect(records()[moved] == true)
        }
    }

    /// Nothing is written when the draft can't be saved.
    @Test func problemsAreCaughtBeforeAnythingIsWritten() throws {
        try isolated {
            seed([(TestDay.one, 200), (TestDay.two, 220)])
            let lists = try #require(WorkoutEdit.current())
            let original = try receipt(TestDay.two)
            let draft = WorkoutEdit.draft(original, sets: lists.sets, drops: lists.drops)

            var clash = draft
            clash.start = TestDay.one
            #expect(WorkoutEdit.applying(clash, to: lists, receipt: original, now: .now) == .failure(.sameStart))
            var later = draft
            later.start = Date.now.addingTimeInterval(3600)
            #expect(WorkoutEdit.applying(later, to: lists, receipt: original, now: .now) == .failure(.future))
            var empty = draft
            empty.lifts[0].sets[0].done = false
            #expect(WorkoutEdit.applying(empty, to: lists, receipt: original, now: .now) == .failure(.nothingDone))
            var stale = original
            stale.volume += 1
            #expect(WorkoutEdit.applying(draft, to: lists, receipt: stale, now: .now) == .failure(.missing))

            if case .success = WorkoutEdit.save(empty, over: original) { Issue.record("Saved a workout with no sets") }
            #expect(WorkoutEdit.current() == lists)
        }
    }

    // MARK: Deleting

    /// Deleting a workout takes its sets and records with it, and the weeks,
    /// the streak and the last visit are counted again.
    @Test func deletingRecountsRecordsWeeksStreakAndLastVisit() throws {
        try isolated {
            let day = 86_400.0
            let one = TestDay.one, two = one.addingTimeInterval(7 * day), three = one.addingTimeInterval(14 * day)
            let now = one.addingTimeInterval(15 * day)
            seed([(one, 200), (two, 220), (three, 210)])
            #expect(streak(now: now) == 3)
            #expect(TrainingLog.lastVisit(now: now) == three)

            _ = try delete(three)
            #expect(TrainingLog.lastVisit(now: now) == two)
            #expect(streak(now: now) == 2)

            _ = try delete(two)
            #expect(TrainingLog.logs.map(\.date) == [one])
            #expect(LiftHistory.all.map(\.date) == [one])
            #expect(LiftHistory.apply(newBench()).best == 200)
            #expect(streak(now: now) == 0)
        }
    }

    /// A deleted record hands its gold to the workout it was holding back.
    @Test func deletingARecordFlagsTheNextBest() throws {
        try isolated {
            seed([(TestDay.one, 200), (TestDay.two, 220), (TestDay.three, 210)])
            _ = try delete(TestDay.two)
            #expect(records() == [TestDay.one: false, TestDay.three: true])
            #expect(try receipt(TestDay.three).records == [bench])
            #expect(LiftHistory.apply(newBench()).best == 210)
        }
    }

    @Test func undoPutsEveryListBackAsItWas() throws {
        try isolated {
            seed([(TestDay.one, 200), (TestDay.two, 220), (TestDay.three, 210)])
            let before = try #require(WorkoutEdit.current())
            let undo = try delete(TestDay.two)
            #expect(WorkoutEdit.current() != before)
            #expect(WorkoutEdit.undo(undo))
            #expect(WorkoutEdit.current() == before)
            #expect(records() == [TestDay.one: false, TestDay.two: true, TestDay.three: false])
            #expect(LiftHistory.apply(newBench()).best == 220)
        }
    }

    /// Once anything else is written, undo leaves the lists alone.
    @Test func undoAfterAnotherWriteChangesNothing() throws {
        try isolated {
            seed([(TestDay.one, 200), (TestDay.two, 220)])
            let undo = try delete(TestDay.two)
            TrainingLog.add(WorkoutLog(date: TestDay.three, volume: 100, records: [],
                                       finished: TestDay.three.addingTimeInterval(600)))
            let now = try #require(WorkoutEdit.current())
            #expect(!WorkoutEdit.undo(undo))
            #expect(WorkoutEdit.current() == now)
        }
    }

    // MARK: Suggestions

    /// A routine set edited short of its target: the next workout repeats
    /// the weight instead of adding to it.
    @Test func theNextSuggestionFollowsAnEditedSet() throws {
        try isolated {
            let exercise = try #require(ExerciseLibrary.named("Bench Press"))
            let lift = Lift.planned(exercise, scheme: "3 × 5", weight: 135)
            let start = Date.now.addingTimeInterval(-2 * 86_400)
            let targets = (0..<3).map { _ in entry(135, 5) }
            let request = LiftPrescription(lift: lift, rows: targets, temporary: false)
            let attempt = LiftAttempt(name: lift.name, request: request, rows: targets, skipped: false)
            let work = targets.enumerated().map { index, row in
                LoggedSet(lift: lift.name, date: start, position: index, weight: 135, reps: 5,
                          record: false, prescription: index == 0 ? request : nil, qualified: true,
                          targetPosition: index, matchedTarget: true, rowID: row.id,
                          exerciseID: lift.exerciseID, equipment: lift.kit, hands: lift.hands,
                          unilateral: lift.unilateral, occurrence: lift.id)
            }
            LiftHistory.add(work)
            TrainingLog.add(WorkoutLog(date: start, volume: 3 * volume(135), records: [],
                                       finished: start.addingTimeInterval(3600), attempts: [attempt],
                                       sessionID: UUID()))
            let before = WorkoutSession.planned(lift, readiness: nil)
            #expect(before.plan?.choice == .progress)
            #expect(before.sets.allSatisfy { $0.weight > 135 })

            try edit(start) { $0.lifts[0].sets[2].reps = 3 }

            #expect(LiftHistory.all.first { $0.prescription != nil }?.qualified == false)
            let after = WorkoutSession.planned(lift, readiness: nil)
            #expect(after.plan?.choice == .repeatLast)
            #expect(after.sets.count == 3)
            #expect(after.sets.allSatisfy { $0.weight == 135 && $0.reps == 5 })
        }
    }

    // MARK: The pure steps

    @Test func removingTakesOnlyThatWorkout() throws {
        let logs = [WorkoutLog(date: TestDay.one, volume: 1000, records: []),
                    WorkoutLog(date: TestDay.two, volume: 1100, records: [bench])]
        var top = logged(bench, TestDay.two, 0, 220, 5)
        top.record = true
        var drop = logged(bench, TestDay.two, 0, 150, 8)
        drop.dropOf = 0
        let lists = HistoryLists(logs: logs, sets: [logged(bench, TestDay.one, 0, 200, 5), top], drops: [drop])
        let out = try WorkoutEdit.removing(logs[1], from: lists).get()
        #expect(out.logs == [logs[0]])
        #expect(out.sets == [lists.sets[0]])
        #expect(out.drops.isEmpty)
        #expect(WorkoutEdit.removing(logs[1], from: out) == .failure(.missing))
    }

    /// Drop sets follow their set to its new place, and go when it goes.
    @Test func dropSetsFollowTheirSet() throws {
        var drop = logged(bench, TestDay.one, 0, 150, 8)
        drop.dropOf = 1
        let log = WorkoutLog(date: TestDay.one, volume: 0, records: [])
        let lists = HistoryLists(logs: [log], sets: [logged(bench, TestDay.one, 0, 200, 5),
                                                     logged(bench, TestDay.one, 1, 190, 5)], drops: [drop])
        var draft = WorkoutEdit.draft(log, sets: lists.sets, drops: lists.drops)
        #expect(draft.lifts.count == 1)
        #expect(draft.lifts[0].drops == [drop])
        draft.lifts[0].sets.remove(at: 0)
        let moved = try WorkoutEdit.applying(draft, to: lists, receipt: log, now: .now).get()
        #expect(moved.sets.map(\.weight) == [190])
        #expect(moved.drops.map(\.dropOf) == [0])
        draft.lifts[0].sets.removeAll()
        WorkoutEdit.addSet(to: &draft.lifts[0])
        let gone = try WorkoutEdit.applying(draft, to: lists, receipt: log, now: .now).get()
        #expect(gone.drops.isEmpty)
    }
}
#endif
