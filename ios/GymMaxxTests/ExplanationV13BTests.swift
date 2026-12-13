#if DEBUG && targetEnvironment(simulator)
import Foundation
import Testing
@testable import GymMaxx

/// Run only in the disposable, unsigned simulator described in apple/report.md.
/// Finish commits the receipt, but draft persistence and Health export stay off.
@MainActor
@Suite("V13B synthetic workout receipts", .serialized)
struct ExplanationV13BTests {
    private func isolated(_ body: (String) throws -> Void) throws {
        try #require(!Motion.uiTesting)
        let scratch = scratchDefaults()
        let prior = (LiftHistory.defaults, TrainingLog.defaults, WorkoutSession.persists, WorkoutControl.handler)
        let prefs = UserDefaults.standard
        let keys = ["goal", "gymKind", Units.key, "coachHintsV1", "firstWorkoutDone", TodayPlan.key]
        let values = keys.map { prefs.object(forKey: $0) }
        defer {
            for (key, value) in zip(keys, values) { prefs.set(value, forKey: key) }
            LiftHistory.defaults = prior.0
            TrainingLog.defaults = prior.1
            WorkoutSession.persists = prior.2
            WorkoutControl.handler = prior.3
            scratch.defaults.removePersistentDomain(forName: scratch.name)
        }
        LiftHistory.defaults = scratch.defaults
        TrainingLog.defaults = scratch.defaults
        WorkoutSession.persists = false
        prefs.set(0, forKey: "goal")
        prefs.set(0, forKey: "gymKind")
        prefs.set("lb", forKey: Units.key)
        prefs.set(true, forKey: "coachHintsV1")
        try body(scratch.name)
    }

    @Test func unreadableConflictStillExcludesWorkAndDrops() throws {
        try isolated { _ in
            let good = UUID(), held = UUID()
            for (id, stamp) in [(good, TestDay.one), (held, TestDay.two)] {
                var work = logged("Bench Press", stamp, 0, 155, 10)
                work.rowID = UUID()
                work.occurrence = "bench"
                var drop = logged("Bench Press", stamp, 0, 125, 5)
                drop.rowID = UUID()
                drop.occurrence = "bench"
                drop.dropOf = 0
                let receipt = WorkoutLog(date: stamp, volume: 2175, records: [], sessionID: id)
                try #require(HistoryCommit.finish(receipt, rows: [work, drop]) == .saved)
            }
            try #require(TrainingLog.logs.count == 2)
            try #require(LiftHistory.all.count == 2 && LiftHistory.allDrops.count == 2)
            let key = "archivedWorkoutConflictsV1"
            let prefs = UserDefaults.standard
            try #require(prefs.object(forKey: key) == nil)
            let folder = URL.applicationSupportDirectory
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appending(path: "workout-conflict-\(held.uuidString).json")
            try Data([0xff]).write(to: url, options: .withoutOverwriting)
            defer {
                prefs.removeObject(forKey: key)
                try? FileManager.default.removeItem(at: url)
                _ = SavedWorkout.recoveryCopies()
            }
            prefs.set(try JSONEncoder().encode(Set([held])), forKey: key)
            for refresh in [false, true] {
                if refresh { try #require(SavedWorkout.recoveryCopies() != nil) }
                #expect(TrainingLog.storedLogs.count == 2)
                #expect(TrainingLog.logs.compactMap(\.sessionID) == [good])
                #expect(LiftHistory.all.map(\.date) == [TestDay.one])
                #expect(LiftHistory.allDrops.map(\.date) == [TestDay.one])
                #expect(LiftHistory.sets(for: "Bench Press").map(\.date) == [TestDay.one])
                #expect(LiftHistory.drops(for: "Bench Press").map(\.date) == [TestDay.one])
            }
        }
    }

    @Test func excludedReceiptDatesAreResolvedFromEachSnapshot() throws {
        try isolated { _ in
            let id = UUID()
            let key = "archivedWorkoutConflictsV1"
            let prefs = UserDefaults.standard
            try #require(prefs.object(forKey: key) == nil)
            defer { prefs.removeObject(forKey: key) }
            prefs.set(try JSONEncoder().encode(Set([id])), forKey: key)
            let first = WorkoutLog(date: TestDay.one, volume: 1, records: [], sessionID: id)
            let second = WorkoutLog(date: TestDay.two, volume: 2, records: [], sessionID: id)
            let other = WorkoutLog(date: TestDay.one, volume: 3, records: [], sessionID: UUID())
            let both = SavedWorkout.resolvedHold(receipts: [first, second, other])
            #expect(both.contains(other))
            #expect(both.dates.contains(TestDay.two))
            let changed = SavedWorkout.resolvedHold(receipts: [second, other])
            #expect(!changed.contains(other))
            #expect(changed.contains(second))
        }
    }

    @Test func t1NewlyCountedRep() throws {
        try check([13,9,8], [12,10,8], next: 160, missing: 0)
    }

    @Test func t2CountedTotalStillShortOnSetThree() throws {
        try check([13,9,8], [12,11,7], next: 155, missing: 1)
    }

    @Test func t3MinimumClearedWithUnchangedCredit() throws {
        try check([12,11,7], [12,10,8], next: 160, missing: 0)
    }

    private func check(_ before: [Int], _ after: [Int], next: Int, missing: Int) throws {
        try isolated { domain in
            var lift = Lift.planned(try #require(ExerciseLibrary.named("Bench Press")),
                                    scheme: "3 × 8", weight: 155, occurrenceID: "focus")
            let style = RepStyle(kind: .total, low: 8, high: 12, goal: 30)
            lift.repStyle = style
            lift.restSeconds = 90
            lift.restOrigin = .plan
            try #require(TodayPlan.save(name: "Synthetic bench", lifts: [lift]))
            for (index, reps) in [before, after].enumerated() {
                let session = WorkoutSession()
                session.start(lifts: [lift], name: "Synthetic bench")
                let request = try #require(session.prescriptions[lift.id])
                try #require(request.targets.map { $0.numbers.weight } == [155,155,155])
                try #require(request.repStyle == style)
                for i in reps.indices {
                    session.sets[lift.id]?[i].reps = reps[i]
                    _ = session.log(i)
                    try #require(session.sets[lift.id]?[i].done == true)
                }
                session.finish()
                session.finish()
                try #require(TrainingLog.logs.count == index + 1)
                let report = try #require(session.doneSummary?.report)
                if index == 1 {
                    let facts = try #require(report.rows.first?.coach)
                    #expect(facts.previous?.reps == before)
                    #expect(facts.today.reps == after)
                    #expect(facts.gap?.credited == 30)
                    #expect(facts.gap?.additions == missing)
                    #expect(facts.gap?.deficits == [0,0,missing])
                    let action = try #require(report.next.first?.text)
                    #expect(action.contains("\(next) lb"))
                    #expect(action.contains("30"))
                    let headline = facts.compact.lowercased()
                    #expect(headline.contains("30"))
                    #expect(headline.contains("met your goal") == (missing == 0))
                    if missing == 1 {
                        #expect(headline.contains("set 3"))
                        #expect(headline.contains("1 more"))
                        #expect(headline.contains("8"))
                    } else if before[2] == 7 {
                        #expect(headline.contains("set 3"))
                        #expect(headline.contains("reached 8"))
                    } else {
                        #expect(headline.contains("all 30 counted"))
                        #expect(headline.contains("set 2"))
                        #expect(headline.contains("9 to 10"))
                    }
                    print("V13B", facts.compact, facts.detail, facts.requirement, action)
                }
            }
            let fresh = try #require(UserDefaults(suiteName: domain))
            LiftHistory.defaults = fresh
            TrainingLog.defaults = fresh
            let saved = try #require(TodayPlan.load())
            let start = WorkoutSession()
            start.start(lifts: saved.lifts.map { Lift(saved: $0) }, name: saved.name)
            let plan = try #require(start.prescriptions[lift.id])
            #expect(plan.repStyle == style)
            #expect(plan.targets.map { $0.numbers.weight } == [next,next,next])
            #expect(plan.targets.map { $0.numbers.reps } == [8,8,8])
            #expect(start.restAfter(lift.id) == 90)
        }
    }
}
#endif
