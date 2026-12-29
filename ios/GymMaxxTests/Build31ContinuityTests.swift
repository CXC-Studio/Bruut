#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

@MainActor
@Suite("Build 31 continuity", .serialized)
struct Build31ContinuityTests {
    let now = Date(timeIntervalSince1970: 1_764_000_000)

    @Test func aGoTapCanOnlyLogTheSamePrescription() {
        let bench = Mock.lifts[0]
        let row = SetEntry(weight: 230, reps: 6, prevWeight: 225, prevReps: 5)
        let end = now.addingTimeInterval(15)
        let state = WorkoutSession.activityState(lift: bench, sets: [row], activeSet: 0, restEndsAt: end,
                                                restTotal: 90, record: nil, done: 1, total: 2, finished: false, now: now)
        let card = WorkoutControl.Request(sessionID: UUID(), startedAt: now, liftID: bench.id, rowID: row.id, state: state)
        var ready = card
        ready.state.phase = .ready
        ready.state.restStarts = nil
        ready.state.restEnds = nil
        #expect(!card.matches(ready, action: .log, now: now))
        #expect(card.matches(ready, action: .log, now: end))
        #expect(!card.matches(ready, action: .moreRest, now: end))
        #expect(!card.allows(.skipRest, at: end))
        var changed = ready
        changed.state.load = "235 × 6"
        #expect(!card.matches(changed, action: .log, now: end))
        changed = ready
        changed.rowID = UUID()
        #expect(!card.matches(changed, action: .log, now: end))
        changed = ready
        changed.sessionID = UUID()
        #expect(!card.matches(changed, action: .log, now: end))
        changed = ready
        changed.state.resumeOnly = true
        #expect(!changed.hasTarget)
        #expect(!card.matches(changed, action: .log, now: end))
    }

    @Test func aFinishedLiftAndAnOpenDropStayReadOnly() throws {
        try withLiftHistory { _ in
            let prior = (WorkoutSession.persists, WorkoutControl.handler)
            WorkoutSession.persists = false
            defer { WorkoutSession.persists = prior.0; WorkoutControl.handler = prior.1 }
            let session = WorkoutSession()
            let a = Mock.lifts[0], b = Mock.lifts[1]
            session.lifts = [a, b]
            session.reset()
            session.isActive = true
            session.liftIndex = 0
            let open = SetEntry(weight: 185, reps: 5, prevWeight: 0, prevReps: 0)
            var done = SetEntry(weight: 135, reps: 5, prevWeight: 0, prevReps: 0)
            done.done = true
            session.sets = [a.id: [done], b.id: [open]]
            #expect(session.debugActivityState.resumeOnly == true)
            #expect(session.debugActivityState.total == 2)
            #expect(session.upNext?.row.id == open.id)
            session.liftIndex = 1
            session.skipped = [a.id]
            session.sets[a.id] = [done, SetEntry(weight: 160, reps: 5, prevWeight: 0, prevReps: 0)]
            #expect(session.debugActivityState.track == "d|c")
            #expect(session.debugActivityState.total == 2)
            session.sets[a.id] = [SetEntry(weight: 160, reps: 5, prevWeight: 0, prevReps: 0)]
            #expect(session.debugActivityState.track == "c")
            #expect(session.debugActivityState.total == 1)
            session.sets[b.id] = [done]
            session.drops[b.id] = [DropEntry(parent: done.id, weight: 95, reps: 7)]
            #expect(session.debugActivityState.resumeOnly == true)
            #expect(session.finishNeedsConfirm)
            session.drops[b.id] = []
            #expect(session.debugActivityState.resumeOnly == nil)
            session.startedAt = now
            session.pausedTotal = 300
            session.pausedAt = now.addingTimeInterval(1200)
            #expect(session.debugActivityState.pausedElapsed == 900)
            #expect(session.debugActivityState.trainingStart == now.addingTimeInterval(300))
            #expect(session.debugActivityState.resumeOnly == true)
        }
    }

    @Test func boardDistinguishesNewEqualAndLongerSets() {
        typealias Row = ProgressSnapshot.LoggedTop
        let month = now.addingTimeInterval(-60)
        let original = Row(lift: "Bench Press", date: now.addingTimeInterval(-120), weight: 225, reps: 5)
        let current = Row(lift: original.lift, date: now, weight: 225, reps: 6)
        #expect(ProgressSnapshot.board([current], monthStart: month, unit: .lb).first?.changeText == "New")
        #expect(ProgressSnapshot.board([original], monthStart: month, unit: .lb).first?.changeText == "0")
        #expect(ProgressSnapshot.board([original, current], monthStart: month, unit: .lb).first?.changeText == "+1 rep")
        #expect(WidgetText.code("123") == "Lift")
        #expect(WidgetText.code("肩") == "肩")
    }

    @Test func pressMediaMatchesOnlyTheSeatedDumbbellVariant() throws {
        let seated = Lift.fresh(try #require(ExerciseLibrary.named("Seated DB Press")))
        #expect(ShoulderPressDemo.available(for: seated))
        for name in ["Standing DB Press", "Machine Shoulder Press", "Bench Press"] {
            let exercise = try #require(ExerciseLibrary.named(name))
            #expect(!ShoulderPressDemo.available(for: Lift.fresh(exercise)))
        }
    }

    @Test func aHoldKeepsItsUnitInTheRecap() throws {
        let plank = Lift.fresh(try #require(ExerciseLibrary.named("Plank")))
        let push = Lift.fresh(try #require(ExerciseLibrary.named("Push-Up")))
        let row = SetEntry(weight: 0, reps: 20, prevWeight: 0, prevReps: 0)
        #expect(CompletionReport.setText(row, lift: plank) == "20 sec")
        #expect(CompletionReport.setText(row, lift: push) == "20 reps")
        #expect(Loading.nudge(110, up: true, .kettlebell) == 110)
        #expect(Loading.nudge(110, up: false, .kettlebell) == 106)
    }
}
#endif
