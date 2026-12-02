#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// An empty workout: it opens with no lifts and nothing to log, takes lifts
/// as you add them, is logged under a name from what you trained, and
/// leaves today's plan as it was. A routine or recent workout started from
/// Train leaves the plan alone too. Nothing here saves the workout in
/// progress, the Live Activity, Apple Health or notifications.
@MainActor
@Suite("Empty workout", .serialized)
struct EmptyWorkoutTests {
    /// A session with no workout under way.
    private func idle() -> WorkoutSession {
        WorkoutSession.persists = false
        let s = WorkoutSession()
        if s.isActive { s.discard() }
        return s
    }

    private var bench: Exercise? { ExerciseLibrary.named("Bench Press") }

    @Test func itOpensWithNoLifts() {
        withLiftHistory { _ in
            let s = idle()
            s.startEmpty()
            #expect(s.isActive)
            #expect(s.showsLogger)
            #expect(s.lifts.isEmpty)
            #expect(s.isEmptyWorkout)
            #expect(s.currentSets.isEmpty)
            #expect(s.openSet == nil)
            #expect(s.setsTotal == 0)
            #expect(s.lift.id == WorkoutSession.noLift.id)
            // Nothing to log, and nothing breaks trying.
            #expect(!s.log(0))
            #expect(s.setsDone == 0)
            #expect(s.finishNeedsConfirm)
            s.discard()
            WorkoutSession.persists = true
        }
    }

    @Test func addALiftThenLog() throws {
        try withLiftHistory { _ in
            let s = idle()
            s.startEmpty()
            let e = try #require(bench)
            s.addLift(e)
            #expect(s.lifts.count == 1)
            #expect(!s.isEmptyWorkout)
            #expect(s.lift.name == "Bench Press")
            #expect(!s.currentSets.isEmpty)
            #expect(s.openSet == 0)
            _ = s.log(0)
            #expect(s.currentSets[0].done)
            #expect(s.setsDone == 1)
            s.discard()
            WorkoutSession.persists = true
        }
    }

    @Test func finishingLogsItAndLeavesTodaysPlan() throws {
        try withTrainingLog { _ in
            try withLiftHistory { _ in
                let planBefore = UserDefaults.standard.data(forKey: TodayPlan.key)
                let s = idle()
                s.startEmpty()
                #expect(s.keepsPlan)
                s.addLift(try #require(bench))
                _ = s.log(0)
                s.finish()
                #expect(s.finishedAt != nil)
                #expect(!LiftHistory.sets(for: "Bench Press").isEmpty)
                #expect(TrainingLog.logs.contains { $0.name == "Bench Press" })
                #expect(UserDefaults.standard.data(forKey: TodayPlan.key) == planBefore)
                s.close()
                WorkoutSession.persists = true
            }
        }
    }

    @Test func discardingAnEmptyWorkoutKeepsNothing() {
        withLiftHistory { _ in
            let s = idle()
            s.startEmpty()
            s.discard()
            #expect(!s.isActive)
            #expect(!s.showsLogger)
            #expect(!s.keepsPlan)
            // Today's plan is back for the next Start.
            #expect(!s.lifts.isEmpty)
            #expect(LiftHistory.all.isEmpty)
            WorkoutSession.persists = true
        }
    }

    @Test func aRoutineStartedFromTrainKeepsThePlan() {
        withLiftHistory { _ in
            let s = idle()
            s.start(lifts: [Mock.lifts[1], Mock.lifts[2]], name: "Upper A")
            #expect(s.isActive)
            #expect(s.keepsPlan)
            #expect(s.title == "Upper A")
            #expect(s.lifts.map(\.id) == [Mock.lifts[1].id, Mock.lifts[2].id])
            s.discard()
            WorkoutSession.persists = true
        }
    }

    @Test func theChoiceSavesAndReadsBack() throws {
        let snapshot = WorkoutSnapshot(lifts: [], sets: [:], liftIndex: 0, activeSet: 0,
                                       startedAt: TestDay.one, liftStarts: [:], pausedAt: nil, pausedTotal: 0,
                                       restEndsAt: nil, restTotal: 150, restLabel: "", restPending: false,
                                       newRecords: [], bests: [:], picks: [:], warmupsDone: [:], warmupsHidden: [],
                                       pairs: [:], pairRest: [:], fromProgram: false, title: nil,
                                       targetNotes: nil, programLifts: nil, rampedLifts: nil,
                                       pendingRecords: nil, warmupSets: nil, keepsPlan: true)
        let back = try JSONDecoder().decode(WorkoutSnapshot.self, from: JSONEncoder().encode(snapshot))
        #expect(back.keepsPlan == true)
        #expect(back.lifts.isEmpty)
    }
}
#endif
