#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// The finished workout: its saved name, the Done screen's counts for a
/// partial workout, which record gets the gold award, and the "next time"
/// lines progression gives. Kits are built here. The cable record test
/// also supplies isolated history and restores the station selection.
@MainActor
@Suite("Workout completion", .serialized)
struct CompletionTests {
    // MARK: Helpers

    private static func kit(_ e: Equipment) -> Progression.Kit {
        Progression.Kit(equipment: e, step: 5, rack: DumbbellRack(preset: DumbbellRack.presets[0]), bells: Loading.kettlebells)
    }

    /// A set left unticked.
    private func open(_ weight: Int, _ reps: Int) -> SetEntry {
        SetEntry(weight: weight, reps: reps, prevWeight: 0, prevReps: 0)
    }

    /// A ticked set that beat the lift's best.
    private func record(_ weight: Int, _ reps: Int) -> SetEntry {
        var s = entry(weight, reps)
        s.isRecord = true
        return s
    }

    /// A demo lift with a known best from before today.
    private func lift(_ index: Int, best: Int, reps: Int, e1rm: Int? = nil) -> Lift {
        var l = Mock.lifts[index]
        l.best = best
        l.bestReps = reps
        l.bestWhen = "Nov 18"
        l.e1rm = e1rm ?? (SmartSets.estimatedMax(weight: best, reps: reps) ?? 0)
        return l
    }

    private var bench: Lift { Mock.lifts[0] }      // Barbell, 4 × 6
    private var incline: Lift { Mock.lifts[1] }    // Dumbbell pair, 3 × 10

    // MARK: Saved name

    @Test func aLogWithANameReadsBackAndAnOlderOneReadsWithout() throws {
        let named = WorkoutLog(date: TestDay.one, volume: 8_450, records: ["Bench Press"],
                               finished: TestDay.one.addingTimeInterval(3_000), name: "Push Day")
        let back = try JSONDecoder().decode(WorkoutLog.self, from: JSONEncoder().encode(named))
        #expect(back.name == "Push Day")
        #expect(back == named)

        // Saved before the name existed: no key, reads as nil.
        let old = #"{"date":800000000,"volume":12000,"records":["Bench Press"],"sleep":7.5}"#
        let older = try JSONDecoder().decode(WorkoutLog.self, from: Data(old.utf8))
        #expect(older.name == nil)
        #expect(older.volume == 12_000)
        #expect(older.records == ["Bench Press"])

        // No name: no key written, so older builds read it as before.
        let plain = try JSONEncoder().encode(WorkoutLog(date: TestDay.two, volume: 1_000, records: []))
        let object = try JSONSerialization.jsonObject(with: plain)
        let json = try #require(object as? [String: Any])
        #expect(json["name"] == nil)
    }

    @Test func theNameIsKeptInTheWorkoutLog() {
        withTrainingLog { d in
            TrainingLog.add(WorkoutLog(date: TestDay.one, volume: 1_000, records: [], name: "Legs"))
            TrainingLog.add(WorkoutLog(date: TestDay.two, volume: 2_000, records: []))
            // Setting the store again drops the cache: read from the saved bytes.
            TrainingLog.defaults = d
            let logs = TrainingLog.logs.sorted { $0.date < $1.date }
            #expect(logs.map(\.name) == ["Legs", nil])
        }
    }

    // MARK: Counts

    @Test func aPartialWorkoutCountsLiftsWithASetAndListsSkippedOnesLast() {
        let fly = Mock.lifts[2]
        let sets: [String: [SetEntry]] = [
            bench.id: [entry(230, 6), entry(230, 6), open(230, 6), open(230, 6)],
            incline.id: [entry(75, 10), entry(75, 10), entry(75, 10)],
            fly.id: [open(35, 12), open(35, 12), open(35, 12)],
        ]
        let report = CompletionReport.make(lifts: [bench, fly, incline], sets: sets, kit: { Self.kit($0) })
        #expect(report.liftsDone == 2)
        #expect(report.liftsPlanned == 3)
        #expect(report.sets == 5)
        #expect(report.records.isEmpty)
        #expect(report.plate == nil)

        // Trained lifts in workout order, the skipped one last.
        #expect(report.rows.map(\.lift) == ["Bench Press", "Incline DB Press", "Cable Fly"])
        let b = report.rows[0]
        #expect(b.setsText == "2 of 4 sets")
        #expect(b.best == "230 lb × 6")
        // Last session's top set was 225 × 6.
        #expect(b.trend?.kind == .up)
        #expect(b.trend?.short == "+5 lb")
        let i = report.rows[1]
        #expect(i.best == "75 lb each hand × 10")
        #expect(i.trend?.kind == .same)
        let f = report.rows[2]
        #expect(f.skipped)
        #expect(f.best == nil)
        #expect(f.trend == nil)

        // The summary says the same counts the same way.
        let summary = WorkoutSummary(name: "Push Day", finished: TestDay.one, duration: 1_800, sets: report.sets,
                                     volume: 0, liftsDone: report.liftsDone, liftsPlanned: report.liftsPlanned,
                                     records: [], lines: [], muscles: "")
        #expect(summary.liftsText == "2 of 3 lifts")
        #expect(summary.setsText == "5 sets")
    }

    @Test func aLiftNeverLoggedIsABaseline() {
        let lift = newBench()
        let report = CompletionReport.make(lifts: [lift], sets: [lift.id: [entry(135, 5)]], kit: { Self.kit($0) })
        #expect(report.rows.first?.trend?.kind == .first)
        #expect(report.rows.first?.trend?.short == "Baseline")
    }

    // MARK: The award

    @Test func theAwardGoesToTheHeaviestStepThenRepsThenEstimatedMax() throws {
        let b = lift(0, best: 225, reps: 5)                 // 235 × 3: 10 lb heavier, 4%
        let i = lift(1, best: 70, reps: 10)                 // 75 × 10: 5 lb heavier, 7%
        // Cable bests require a real, matching station and a finished visit.
        let scratch = scratchDefaults()
        let oldHistory = LiftHistory.defaults
        let oldLog = TrainingLog.defaults
        let defaults = UserDefaults.standard
        let stations = defaults.object(forKey: StationBook.key)
        let gym = defaults.object(forKey: HomeKit.gymKey)
        defer {
            LiftHistory.defaults = oldHistory
            TrainingLog.defaults = oldLog
            scratch.defaults.removePersistentDomain(forName: scratch.name)
            defaults.set(stations, forKey: StationBook.key)
            defaults.set(gym, forKey: HomeKit.gymKey)
        }
        LiftHistory.defaults = scratch.defaults
        TrainingLog.defaults = scratch.defaults
        defaults.removeObject(forKey: StationBook.key)
        defaults.set(0, forKey: HomeKit.gymKey)
        var f = lift(2, best: 35, reps: 12)
        f.exerciseID = "c-fly"
        try #require(StationBook.create(name: "Fixture", ratio: "", kit: f.kit, exerciseID: f.exerciseID))
        let prior = entry(35, 12)
        let request = LiftPrescription(lift: f, rows: [prior], temporary: false)
        let attempt = LiftAttempt(name: f.name, request: request, rows: [prior], skipped: false)
        var old = logged(f.name, TestDay.one, 0, 35, 12)
        old.rowID = prior.id
        old.prescription = request
        old.exerciseID = f.exerciseID
        old.stationID = try #require(request.stationID)
        old.gymKind = request.gymKind
        old.occurrence = f.id
        old.hands = f.hands
        old.unilateral = f.unilateral
        old.equipment = f.kit
        LiftHistory.add([old])
        TrainingLog.add(WorkoutLog(date: TestDay.one, volume: 420, records: [],
                                   finished: TestDay.one.addingTimeInterval(500),
                                   attempts: [attempt], sessionID: UUID()))
        try #require(LiftHistory.seed(f).weight == 35)
        let o = lift(3, best: 140, reps: 5, e1rm: 150)      // 130 × 8: est. max only
        let sets: [String: [SetEntry]] = [
            b.id: [record(235, 3), entry(225, 5)],
            i.id: [record(75, 10), entry(75, 9)],
            f.id: [record(35, 14)],
            o.id: [record(130, 8)],
        ]
        let report = CompletionReport.make(lifts: [b, i, f, o], sets: sets, kit: { Self.kit($0) })
        #expect(report.records.map(\.lift) == ["Incline DB Press", "Bench Press", "Cable Fly", "Seated OHP"])
        #expect(report.records.map(\.kind) == [.heavier, .heavier, .moreReps, .estimatedMax])

        let plate = try #require(report.plate)
        #expect(plate.lift == "Incline DB Press")
        #expect(plate.set == "75 lb each hand × 10")
        #expect(plate.was == "was 70 × 10")
        #expect(report.otherRecords.count == 3)
        #expect(report.otherRecords[1].was == "was 35 × 12")
        let e1 = try #require(SmartSets.estimatedMax(weight: 130, reps: 8))
        #expect(report.otherRecords[2].was == "est. max \(e1) lb, was 150")

        // Every record lift is marked in its row too.
        #expect(report.rows.filter(\.record).count == 4)
    }

    @Test func equalRecordsKeepWorkoutOrder() {
        let a = CompletionReport.RecordRow(lift: "A", set: "", was: "", line: "", kind: .heavier, gain: 0.05, order: 1)
        let b = CompletionReport.RecordRow(lift: "B", set: "", was: "", line: "", kind: .heavier, gain: 0.05, order: 0)
        #expect(CompletionReport.rank([a, b]).map(\.lift) == ["B", "A"])
    }

    // MARK: Next time

    @Test func aDumbbellPairGoesUpToTheNextPairWhenEverySetHit() {
        let done = [entry(75, 10), entry(75, 10), entry(75, 10)]
        let text = CompletionReport.nextText(done: done, planned: 3, lift: incline, kit: Self.kit(.dumbbell))
        #expect(text == "Go up: 80 lb each hand × 10")

        // A set short: the same pair until every set hits 10.
        let short = [entry(75, 10), entry(75, 10), entry(75, 8)]
        let again = CompletionReport.nextText(done: short, planned: 3, lift: incline, kit: Self.kit(.dumbbell))
        #expect(again == "Repeat 75 lb each hand until every set hits 10")
    }

    @Test func aBarbellGoesUpOneStepWhenEverySetHit() {
        let done = [entry(230, 6), entry(230, 6), entry(230, 6), entry(230, 6)]
        let text = CompletionReport.nextText(done: done, planned: 4, lift: bench, kit: Self.kit(.barbell))
        #expect(text == "Go up: 235 lb × 6")

        let short = [entry(230, 6), entry(230, 6), entry(230, 5)]
        let again = CompletionReport.nextText(done: short, planned: 4, lift: bench, kit: Self.kit(.barbell))
        #expect(again == "Repeat 230 lb until every set hits 6")
    }

    @Test func nextTimeIsOnlyForLiftsTrainedTodayAndNotForAProgramsLifts() {
        let sets: [String: [SetEntry]] = [
            bench.id: [entry(230, 6), entry(230, 6), entry(230, 6), entry(230, 6)],
            incline.id: [open(75, 10), open(75, 10), open(75, 10)],
        ]
        let free = CompletionReport.make(lifts: [bench, incline], sets: sets, kit: { Self.kit($0) })
        #expect(free.next.map(\.lift) == ["Bench Press"])

        // A program sets its own numbers: no suggestion here.
        let program = CompletionReport.make(lifts: [bench, incline], sets: sets, programLifts: [bench.id], kit: { Self.kit($0) })
        #expect(program.next.isEmpty)
    }
}
#endif
