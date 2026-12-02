#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// What the whole-workout Live Activity shows, from the workout as it
/// stands: the set LOG SET logs, rest, a record, all sets in, finished,
/// and when it goes stale. Pure: no ActivityKit, settings or history.
@MainActor
@Suite("Workout Live Activity state", .serialized)
struct LiveActivityStateTests {
    private typealias State = WorkoutActivityAttributes.ContentState

    private let now = TestDay.one
    private var bench: Lift { Mock.lifts[0] }

    private func open(_ weight: Int, _ reps: Int) -> SetEntry {
        SetEntry(weight: weight, reps: reps, prevWeight: 0, prevReps: 0)
    }

    private func state(_ sets: [SetEntry], active: Int = 0, restEnds: Date? = nil, record: String? = nil,
                       finished: Bool = false) -> State {
        WorkoutSession.activityState(lift: bench, sets: sets, activeSet: active, restEndsAt: restEnds, restTotal: 150,
                                     record: record, done: sets.filter(\.done).count, total: sets.count,
                                     finished: finished, now: now)
    }

    @Test func showsTheSetAboutToBeLogged() {
        let s = state([entry(230, 6), open(235, 6), open(235, 5)], active: 1)
        #expect(s.phase == .ready)
        #expect(s.lift == "Bench Press")
        #expect(s.set == 2)
        #expect(s.of == 3)
        #expect(s.load == "235 × 6")
        #expect(s.restStarts == nil)
        #expect(s.restEnds == nil)
        #expect(s.done == 1)
        #expect(s.total == 3)
    }

    @Test func aDoneActiveSetFallsBackToTheFirstOpenOne() {
        let s = state([entry(230, 6), entry(230, 6), open(240, 4)], active: 0)
        #expect(s.set == 3)
        #expect(s.load == "240 × 4")
    }

    @Test func restRunningShowsItsWindowAndStillTheNextSet() {
        let end = now.addingTimeInterval(90)
        let s = state([entry(230, 6), open(230, 6)], active: 1, restEnds: end)
        #expect(s.phase == .resting)
        #expect(s.restEnds == end)
        #expect(s.restStarts == end.addingTimeInterval(-150))
        #expect(s.load == "230 × 6")
        #expect(s.isResting(at: now))
        #expect(!s.isResting(at: end.addingTimeInterval(1)))
    }

    @Test func restThatHasRunOutIsReady() {
        let s = state([entry(230, 6), open(230, 6)], active: 1, restEnds: now.addingTimeInterval(-5))
        #expect(s.phase == .ready)
        #expect(s.restEnds == nil)
    }

    @Test func everySetInIsAllIn() {
        let s = state([entry(230, 6), entry(230, 6)], active: 1)
        #expect(s.phase == .allIn)
        #expect(s.load.isEmpty)
        #expect(s.set == 2)
    }

    @Test func aRecordIsCarriedAndFinishedWins() {
        let r = state([entry(235, 5), open(235, 5)], active: 1, record: "235 × 5")
        #expect(r.record == "235 × 5")
        let f = state([entry(235, 5), open(235, 5)], active: 1, restEnds: now.addingTimeInterval(60), finished: true)
        #expect(f.phase == .finished)
    }

    @Test func bodyweightLoadsReadAsReps() {
        let pullUp = Mock.lifts.first { $0.equipment == .bodyweight }
        guard let pullUp else { return }
        let s = WorkoutSession.activityState(lift: pullUp, sets: [open(0, 12)], activeSet: 0, restEndsAt: nil,
                                             restTotal: 90, record: nil, done: 0, total: 1, finished: false, now: now)
        #expect(s.load == "12 reps")
    }

    @Test func itGoesStaleAtTheEndOfRestOrHoursLater() {
        let end = now.addingTimeInterval(120)
        let resting = state([entry(230, 6), open(230, 6)], active: 1, restEnds: end)
        #expect(WorkoutActivityTiming.staleDate(for: resting, now: now) == end)
        let ready = state([entry(230, 6), open(230, 6)], active: 1)
        #expect(WorkoutActivityTiming.staleDate(for: ready, now: now) == now.addingTimeInterval(WorkoutActivityTiming.forgottenAfter))
        let finished = state([entry(230, 6)], finished: true)
        #expect(WorkoutActivityTiming.staleDate(for: finished, now: now) == nil)
    }

    @Test func theStateIsSmallAndRoundTrips() throws {
        let s = state([entry(230, 6), open(230, 6)], active: 1, restEnds: now.addingTimeInterval(60), record: "230 × 6")
        let data = try JSONEncoder().encode(s)
        #expect(data.count < 512)
        #expect(try JSONDecoder().decode(State.self, from: data) == s)
    }
}
#endif
