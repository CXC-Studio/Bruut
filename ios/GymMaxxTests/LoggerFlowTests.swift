#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// The logger's flow: the lift you're on open and the rest folded, the
/// line against last time while a number is typed, the Undo toast in place
/// of confirm dialogs (remove a set, move, swap or skip a lift), what's
/// first up, and the opt-in 3-2-1.
@MainActor
@Suite("Logger flow", .serialized)
struct LoggerFlowTests {
    private func set(_ weight: Int, _ reps: Int, done: Bool = false) -> SetEntry {
        var s = SetEntry(weight: weight, reps: reps, prevWeight: 0, prevReps: 0)
        s.done = done
        return s
    }

    /// The bench (4 sets) and the cable fly (3), nothing logged, saving nothing.
    private func session() -> WorkoutSession {
        WorkoutSession.persists = false
        let s = WorkoutSession()
        s.lifts = [Mock.lifts[0], Mock.lifts[2]]
        s.reset()
        s.isActive = true
        return s
    }

    @Test func pendingDropsKeepTheLiftOpen() {
        let row = set(85, 8, done: true)
        var drop = DropEntry(parent: row.id, weight: 65, reps: 6)
        #expect(!LoggerLayout.finished([row], drops: [drop], skipped: false))
        drop.done = true
        #expect(LoggerLayout.finished([row], drops: [drop], skipped: false))
        #expect(!LoggerLayout.finished([row], drops: [drop], skipped: true))
        #expect(!LoggerLayout.finished([], drops: [], skipped: false))
        #expect(!LoggerLayout.finished([row, set(75, 6)], drops: [drop], skipped: false))
    }

    @Test func finishedLiftCanReopenWithoutRevokingLoggedWork() {
        let s = session()
        let lift = s.lifts[0]
        let original = set(95, 5, done: true)
        s.sets[lift.id] = [original]
        s.select(1)
        let volume = s.volume
        #expect(LoggerLayout.appendToFinished(lift.id, in: s))
        #expect(s.lift.id == lift.id)
        #expect(s.openSet == 1)
        #expect(s.currentSets.first == original)
        #expect(s.currentSets.last?.origin == .extra)
        #expect(s.volume == volume)
        #expect(!LoggerLayout.appendToFinished(lift.id, in: s))
        #expect(s.currentSets.count == 2)
    }

    @Test func staleDoneActionCannotReopenStoppedWork() {
        let s = session()
        let lift = s.lifts[0]
        let original = set(95, 5, done: true)
        s.sets[lift.id] = [original]
        s.stopExercise(lift.id)
        #expect(!LoggerLayout.appendToFinished(lift.id, in: s))
        #expect(s.sets[lift.id] == [original])
    }

    @Test func settlingClearsTheNearestCutLineAndBand() {
        let target = CGRect(x: 0, y: 160, width: 375, height: 60)
        let line = CGRect(x: 0, y: 292, width: 200, height: 16)
        let y = LoggerScroll.offset(viewport: 300, total: 900, target: target, starts: [12, 120],
                                     lines: [line], bands: [18], clearance: 10)
        #expect(y == 18)
        #expect(y + 300 - line.maxY >= 4)
        #expect(y >= 0)
    }

    @Test func compactScreenPrioritizesHeadersAndNextSet() {
        let target = CGRect(x: 0, y: 500, width: 375, height: 60)
        let y = LoggerScroll.offset(viewport: 405, total: 900, target: target, starts: [12, 98, 198],
                                     lines: [], bands: [], clearance: 10)
        #expect(y == 186)
        #expect(y + 405 - target.maxY >= 10)
    }

    @Test func receiptStreakCountsWeeksSeparatelyFromDaysAndVisits() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        func visit(_ day: Int, _ hour: Int = 10) -> WorkoutLog {
            let when = calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
            return WorkoutLog(date: when, volume: 100, records: [])
        }
        let logs = [visit(2), visit(8), visit(8, 16), visit(9), visit(9), visit(13)]
        let now = visit(10).date
        // The streak is weeks on target, as Progress and Profile count it:
        // one day in each week reaches a target of one, not a target of two.
        func streak(target: Int) -> Int {
            TrainingLog.summary(logs: logs, restDays: [], target: target, now: now, weeksBack: 12).streak
        }
        #expect(streak(target: 2) == 0)
        let receipt = DoneSummary.week(logs: logs, now: now, calendar: calendar, streak: streak(target: 1))
        #expect(receipt.streak == 2)
        #expect(receipt.done == 1)
        #expect(receipt.detail == "2 workouts · 1 day")
        #expect(receipt.squares.count == 7)
        #expect(receipt.squares[1].kind == .trained)
        #expect(receipt.squares[2].kind == .open)
    }

    // MARK: Against last time

    @Test func overSameUnderAndFirst() {
        let over = LastTimeLine.make(field: .weight, value: 235, last: 230, kit: .barbell, liftIsNew: false, setNumber: 1)
        #expect(over.tone == .over)
        #expect(over.word == "over")
        #expect(over.text == "5 lb over last time")

        let same = LastTimeLine.make(field: .weight, value: 230, last: 230, kit: .barbell, liftIsNew: false, setNumber: 1)
        #expect(same.tone == .same)
        #expect(same.text == "Same as last time")

        let under = LastTimeLine.make(field: .weight, value: 220, last: 230, kit: .barbell, liftIsNew: false, setNumber: 1)
        #expect(under.tone == .under)
        #expect(under.text == "10 lb under last time")

        let first = LastTimeLine.make(field: .weight, value: 135, last: nil, kit: .barbell, liftIsNew: true, setNumber: 1)
        #expect(first.tone == .first)
        #expect(first.text == "First time on this lift")

        // Logged before, but never this many sets.
        let extra = LastTimeLine.make(field: .reps, value: 8, last: nil, kit: .barbell, liftIsNew: false, setNumber: 5)
        #expect(extra.tone == .first)
        #expect(extra.text == "No set 5 last time")
    }

    @Test func repsSayReps() {
        let one = LastTimeLine.make(field: .reps, value: 9, last: 8, kit: .barbell, liftIsNew: false, setNumber: 2)
        #expect(one.text == "1 rep over last time")
        let two = LastTimeLine.make(field: .repsRight, value: 6, last: 8, kit: .dumbbell, liftIsNew: false, setNumber: 2)
        #expect(two.tone == .under)
        #expect(two.text == "2 reps under last time")
    }

    /// Less help is the harder set, so it reads as the good direction.
    @Test func assistReadsTheOtherWay() {
        let less = LastTimeLine.make(field: .weight, value: 40, last: 50, kit: .assisted, liftIsNew: false, setNumber: 1)
        #expect(less.tone == .over)
        #expect(less.text == "10 lb less assist than last time")
        let more = LastTimeLine.make(field: .weight, value: 60, last: 50, kit: .assisted, liftIsNew: false, setNumber: 1)
        #expect(more.tone == .under)
        #expect(more.text == "10 lb more assist than last time")
        // Reps on an assisted lift are plain reps.
        let reps = LastTimeLine.make(field: .reps, value: 10, last: 8, kit: .assisted, liftIsNew: false, setNumber: 1)
        #expect(reps.text == "2 reps over last time")
    }

    @Test func theLineFollowsTheBoxBeingTyped() throws {
        try withLiftHistory { _ in
            let s = session()
            // The set you're on, its first box.
            #expect(s.editComparison != nil)
            // A ticked set has no line.
            var list = try #require(s.sets["bench"])
            list[0].done = true
            s.sets["bench"] = list
            s.activeSet = 0
            #expect(s.editComparison == nil)
            WorkoutSession.persists = true
        }
    }

    // MARK: Layout

    @Test func theLiftYoureOnIsOpenTheRestFold() {
        let ids = ["bench", "incline", "fly", "ohp"]
        let middle = LoggerLayout.blocks(ids: ids, open: [2])
        #expect(middle.map(\.lifts) == [[0, 1], [2], [3]])
        #expect(middle.map(\.open) == [false, true, false])
        #expect(middle.map(\.id) == ["fold-bench", "open-fly", "fold-ohp"])

        let first = LoggerLayout.blocks(ids: ids, open: [0])
        #expect(first.map(\.lifts) == [[0], [1, 2, 3]])

        // A superset: both open, side by side.
        let pair = LoggerLayout.blocks(ids: ids, open: [1, 2])
        #expect(pair.map(\.lifts) == [[0], [1], [2], [3]])
        #expect(pair.map(\.open) == [false, true, true, false])

        let none: [LoggerLayout.Block] = []
        #expect(LoggerLayout.blocks(ids: [], open: [0]) == none)
    }

    @Test func schemeReadsLikeAPlan() {
        let even: [SetEntry] = [set(100, 8), set(100, 8), set(100, 8)]
        let mixed: [SetEntry] = [set(100, 10), set(100, 8), set(100, 10)]
        #expect(LoggerLayout.scheme(even, reps: 8) == "3 × 8")
        #expect(LoggerLayout.scheme(mixed, reps: 8) == "3 × 8–10")
        #expect(LoggerLayout.scheme([], reps: 8) == "No sets")
    }

    @Test func foldedRowsSayWhereTheLiftIs() {
        let lift = Mock.lifts[0]
        let done: [SetEntry] = [set(225, 6, done: true), set(230, 6, done: true)]
        #expect(LoggerLayout.fold(done, skipped: false, lift: lift, drops: 0) == .done("2 sets · 230 × 6"))
        #expect(LoggerLayout.fold(done, skipped: false, lift: lift, drops: 1) == .done("2 sets + 1 drop · 230 × 6"))
        let half: [SetEntry] = [set(230, 6, done: true), set(230, 6)]
        #expect(LoggerLayout.fold(half, skipped: false, lift: lift, drops: 0) == .partway("1 of 2 sets"))
        #expect(LoggerLayout.fold(half, skipped: true, lift: lift, drops: 0) == .skipped("1 of 2 sets"))
        let todo: [SetEntry] = [set(230, 6), set(230, 6), set(230, 6)]
        #expect(LoggerLayout.fold(todo, skipped: true, lift: lift, drops: 0) == .skipped(""))
        #expect(LoggerLayout.fold(todo, skipped: false, lift: lift, drops: 0) == .upcoming("3 × 6"))
    }

    @Test func countsSayDropsApart() {
        #expect(WorkoutSession.countText(sets: 4, drops: 0) == "4 sets")
        #expect(WorkoutSession.countText(sets: 1, drops: 1) == "1 set + 1 drop")
        #expect(WorkoutSession.countText(sets: 3, drops: 2) == "3 sets + 2 drops")
    }

    // MARK: Undo toast

    @Test func aRemovedSetComesBackWithUndo() {
        withLiftHistory { _ in
            let s = session()
            let before = (s.sets["bench"] ?? []).map(\.id)
            #expect(s.removeSet(2, from: "bench"))
            #expect(s.sets["bench"]?.count == 3)
            #expect(s.undoOffer?.message == "Set 3 removed")
            s.undoChange()
            #expect((s.sets["bench"] ?? []).map(\.id) == before)
            #expect(s.undoOffer == nil)
            WorkoutSession.persists = true
        }
    }

    @Test func anotherChangeTakesTheToastAway() {
        withLiftHistory { _ in
            let s = session()
            #expect(s.removeSet(2, from: "bench"))
            #expect(s.undoOffer != nil)
            // Undo would now throw away the new set too, so it's gone.
            s.addSet(to: "bench")
            #expect(s.undoOffer == nil)
            let count = s.sets["bench"]?.count
            s.undoChange()
            #expect(s.sets["bench"]?.count == count)
            WorkoutSession.persists = true
        }
    }

    @Test func aMoveComesBackWithUndo() {
        withLiftHistory { _ in
            let s = session()
            s.moveLift("fly", to: 0)
            #expect(s.lifts.map(\.id) == ["fly", "bench"])
            // Still on the bench.
            #expect(s.lift.id == "bench")
            #expect(s.undoOffer?.message == "Cable Fly moved to 1")
            s.undoChange()
            #expect(s.lifts.map(\.id) == ["bench", "fly"])
            #expect(s.lift.id == "bench")
            WorkoutSession.persists = true
        }
    }

    // MARK: Skip and swap

    @Test func skippingMovesOnAndLeavesItsSetsOut() {
        withLiftHistory { _ in
            let s = session()
            let flySets = s.sets["fly"]?.count ?? 0
            s.skipLift("bench")
            #expect(s.skipped == ["bench"])
            #expect(s.lift.id == "fly")
            #expect(s.setsOpen == flySets)
            #expect(s.setsTotal == flySets)
            #expect(!s.hasOpenSets("bench"))
            #expect(s.undoOffer?.message == "Bench Press skipped")
            s.undoChange()
            #expect(s.skipped.isEmpty)
            #expect(s.lift.id == "bench")
            WorkoutSession.persists = true
        }
    }

    @Test func pickingASkippedLiftBringsItBack() {
        withLiftHistory { _ in
            let s = session()
            s.skipLift("bench")
            s.select(0)
            #expect(s.skipped.isEmpty)
            #expect(s.openSet == 0)
            WorkoutSession.persists = true
        }
    }

    @Test func aSkippedLiftHasNothingToLog() {
        withLiftHistory { _ in
            WorkoutSession.persists = false
            let s = WorkoutSession()
            s.lifts = [Mock.lifts[0]]
            s.reset()
            s.isActive = true
            s.skipLift("bench")
            // Nowhere else to go: the dock has nothing to log.
            #expect(s.lift.id == "bench")
            #expect(s.openSet == nil)
            #expect(s.setsOpen == 0)
            WorkoutSession.persists = true
        }
    }

    @Test func swapALiftThenUndo() throws {
        try withLiftHistory { _ in
            let s = session()
            let e = try #require(ExerciseLibrary.named("Incline Bench Press"))
            let before = (s.sets["bench"] ?? []).map(\.id)
            #expect(s.swapLift("bench", for: e))
            #expect(s.lifts[0].name == "Incline Bench Press")
            #expect(s.sets["bench"] == nil)
            #expect(!(s.sets[s.lifts[0].id] ?? []).isEmpty)
            #expect(s.undoOffer?.message == "Bench Press swapped for Incline Bench Press")
            s.undoChange()
            #expect(s.lifts[0].id == "bench")
            #expect((s.sets["bench"] ?? []).map(\.id) == before)
            WorkoutSession.persists = true
        }
    }

    @Test func aStartedLiftCantBeSwapped() throws {
        try withLiftHistory { _ in
            let s = session()
            let e = try #require(ExerciseLibrary.named("Incline Bench Press"))
            var list = try #require(s.sets["bench"])
            list[0].done = true
            s.sets["bench"] = list
            #expect(!s.swapLift("bench", for: e))
            #expect(s.lifts[0].id == "bench")
            WorkoutSession.persists = true
        }
    }

    // MARK: First up and the 3-2-1

    @Test func firstUpUntilASetIsIn() throws {
        try withLiftHistory { _ in
            let s = session()
            let n = s.currentSets.count
            #expect(s.firstUp == WorkoutSession.firstUpText(name: "Bench Press", sets: n))
            var list = try #require(s.sets["bench"])
            list[0].done = true
            s.sets["bench"] = list
            #expect(s.firstUp == nil)
            #expect(WorkoutSession.firstUpText(name: "Bench Press", sets: 4) == "First up · Bench Press, 4 sets")
            #expect(WorkoutSession.firstUpText(name: "Squat", sets: 1) == "First up · Squat, 1 set")
            WorkoutSession.persists = true
        }
    }

    /// Runs `body` with the 3-2-1 setting as given (nil: never set), then
    /// puts back what was there.
    private func withCountdown<T>(_ on: Bool?, _ body: () throws -> T) rethrows -> T {
        let d = UserDefaults.standard
        let key = WorkoutSession.countdownKey
        let before = d.object(forKey: key)
        if let on { d.set(on, forKey: key) } else { d.removeObject(forKey: key) }
        defer {
            if let before { d.set(before, forKey: key) } else { d.removeObject(forKey: key) }
        }
        return try body()
    }

    @Test func theCountdownIsOffByDefault() {
        withLiftHistory { _ in
            withCountdown(nil) {
                let s = session()
                s.startedAt = TestDay.one
                #expect(WorkoutSession.countdownKey == "startCountdown")
                #expect(!s.countdownOn)
                #expect(!s.claimCountdown())
                WorkoutSession.persists = true
            }
        }
    }

    @Test func turnedOnItPlaysOncePerWorkout() throws {
        try withLiftHistory { _ in
            try withCountdown(true) {
                let s = session()
                s.startedAt = TestDay.one
                #expect(s.claimCountdown())
                #expect(!s.claimCountdown())
                // A new workout plays it again; one with a set in doesn't.
                s.startedAt = TestDay.two
                var list = try #require(s.sets["bench"])
                list[0].done = true
                s.sets["bench"] = list
                #expect(!s.claimCountdown())
                WorkoutSession.persists = true
            }
        }
    }
}
#endif
