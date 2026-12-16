#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// What the whole-workout Live Activity shows, from the workout as it
/// stands: the set LOG SET logs, rest, a record, all sets in, finished,
/// when it goes stale, and which look each moment gets. Pure: no
/// ActivityKit, settings or history.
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
        let s = WorkoutSession.activityState(lift: bench, sets: [entry(230, 6), open(230, 6)], activeSet: 1,
                                             restEndsAt: now.addingTimeInterval(60), restTotal: 150,
                                             record: "230 × 6", done: 1, total: 18, finished: false, now: now,
                                             recordLift: "Bench Press", volume: 41_250, records: 2,
                                             lastLogged: now.addingTimeInterval(-30))
        let data = try JSONEncoder().encode(s)
        #expect(data.count < 512)
        #expect(try JSONDecoder().decode(State.self, from: data) == s)
    }

    // MARK: The state set's fields

    @Test func theLiftsOwnSetsAndTheRecordsLiftAreCarried() {
        let s = state([entry(230, 6), entry(235, 5), open(235, 5)], active: 2, record: "235 × 5")
        #expect(s.liftDone == 2)
        // With no lift given, the record is the shown lift's.
        #expect(s.recordLift == "Bench Press")
        let moved = WorkoutSession.activityState(lift: bench, sets: [open(70, 8)], activeSet: 0, restEndsAt: nil,
                                                 restTotal: 150, record: "235 × 5", done: 4, total: 10,
                                                 finished: false, now: now, recordLift: "Incline DB Press")
        #expect(moved.recordLift == "Incline DB Press")
        #expect(state([entry(230, 6), open(230, 6)], active: 1).recordLift == nil)
    }

    @Test func theFinishedCardCarriesVolumeRecordsAndTime() {
        let f = WorkoutSession.activityState(lift: bench, sets: [entry(230, 6)], activeSet: 0, restEndsAt: nil,
                                             restTotal: 150, record: nil, done: 18, total: 18, finished: true,
                                             now: now, volume: 41_250, records: 1, duration: 3_730)
        #expect(f.phase == .finished)
        #expect(f.volume == 41_250)
        #expect(f.records == 1)
        #expect(f.duration == 3_730)
        // Time trained is only for the finished card.
        let running = WorkoutSession.activityState(lift: bench, sets: [open(230, 6)], activeSet: 0, restEndsAt: nil,
                                                   restTotal: 150, record: nil, done: 0, total: 18, finished: false,
                                                   now: now, duration: 60)
        #expect(running.duration == nil)
    }

    @Test func aStateFromAnOlderBuildStillDecodes() throws {
        let json = #"{"phase":"ready","lift":"Bench Press","set":2,"of":4,"load":"230 × 6","done":5,"total":18}"#
        let s = try JSONDecoder().decode(State.self, from: Data(json.utf8))
        #expect(s.set == 2)
        #expect(s.liftDone == nil)
        #expect(s.volume == nil)
        #expect(s.lastLogged == nil)
    }

    // MARK: Looks

    @Test func eachMomentGetsItsLook() {
        let sets = [entry(230, 6), open(230, 6), open(230, 6), open(230, 6)]
        #expect(LiveLook.pick(state(sets, active: 1), isStale: false) == .setReady)
        let last = [entry(230, 6), entry(230, 6), entry(230, 6), open(230, 6)]
        #expect(LiveLook.pick(state(last, active: 3), isStale: false) == .lastSet)
        let resting = state(sets, active: 1, restEnds: now.addingTimeInterval(90))
        #expect(LiveLook.pick(resting, isStale: false) == .resting)
        // The activity goes stale at the end of rest: GO.
        #expect(LiveLook.pick(resting, isStale: true) == .go)
        #expect(LiveLook.pick(state(sets, active: 1, record: "230 × 6"), isStale: false) == .record)
        #expect(LiveLook.pick(state(sets, active: 1, restEnds: now.addingTimeInterval(90), record: "230 × 6"),
                              isStale: false) == .record)
        // GO beats a record: the set to log is the thing to do now.
        #expect(LiveLook.pick(state(sets, active: 1, restEnds: now.addingTimeInterval(90), record: "230 × 6"),
                              isStale: true) == .go)
        #expect(LiveLook.pick(state(sets, active: 1), isStale: true) == .stillTraining)
        let allIn = state([entry(230, 6), entry(230, 6)], active: 1)
        #expect(LiveLook.pick(allIn, isStale: false) == .allIn)
        #expect(LiveLook.pick(allIn, isStale: true) == .stillTraining)
        #expect(LiveLook.pick(state([entry(230, 6)], finished: true), isStale: true) == .complete)
    }

    @Test func restBeforeANewLiftsFirstSetIsNextLiftUp() {
        // Rest after the last lift's last set: the shown lift is the next one, on set 1.
        let next = WorkoutSession.activityState(lift: bench, sets: [open(70, 8), open(70, 8)], activeSet: 0,
                                                restEndsAt: now.addingTimeInterval(120), restTotal: 150, record: nil,
                                                done: 4, total: 10, finished: false, now: now)
        #expect(LiveLook.pick(next, isStale: false) == .nextLift)
        // Rest before the very first set of the workout is plain rest.
        let first = WorkoutSession.activityState(lift: bench, sets: [open(70, 8)], activeSet: 0,
                                                 restEndsAt: now.addingTimeInterval(120), restTotal: 150, record: nil,
                                                 done: 0, total: 10, finished: false, now: now)
        #expect(LiveLook.pick(first, isStale: false) == .resting)
        // A one-set lift is never its own "last set".
        #expect(LiveLook.pick(state([open(230, 6)]), isStale: false) == .setReady)
    }

    @Test func aQuietWorkoutAsksAfterFortyFiveMinutes() {
        #expect(WorkoutActivityTiming.forgottenAfter == 45 * 60)
        // The finished result stays on the Lock Screen for one hour after Done
        // (owner decision, motion spec S11).
        #expect(WorkoutActivityTiming.finishedLingers == 60 * 60)
    }

    // MARK: Round 3

    @Test func theLiftsRingClampsToZeroToOne() {
        let half = state([entry(230, 6), entry(230, 6), open(230, 6), open(230, 6)], active: 2)
        #expect(LiveLook.liftProgress(half) == 0.5)
        // An older state without liftDone: "set 3" means two done.
        var old = half
        old.liftDone = nil
        #expect(LiveLook.liftProgress(old) == 0.5)
        // Out-of-range counts clamp.
        var over = half
        over.liftDone = 9
        #expect(LiveLook.liftProgress(over) == 1)
        var empty = half
        empty.of = 0
        empty.liftDone = 0
        #expect(LiveLook.liftProgress(empty) == 0)
    }

    @Test func onlyARestThatRunsOutWakesTheScreen() {
        let end = now.addingTimeInterval(-0.5)
        let resting = state([entry(230, 6), open(230, 6)], active: 1, restEnds: now.addingTimeInterval(90))
        var ran = resting
        ran.restEnds = end
        let ready = state([entry(230, 6), open(230, 6)], active: 1)
        #expect(WorkoutActivityTiming.restRanOut(from: ran, to: ready, now: now))
        // Skipped early: the rest's end was still ahead.
        #expect(!WorkoutActivityTiming.restRanOut(from: resting, to: ready, now: now))
        // A set was logged instead.
        let logged = state([entry(230, 6), entry(230, 6)], active: 1)
        #expect(!WorkoutActivityTiming.restRanOut(from: ran, to: logged, now: now))
        #expect(!WorkoutActivityTiming.restRanOut(from: nil, to: ready, now: now))
    }

    // MARK: Round 2

    @Test func anEmptyWorkoutIsAddYourFirstLiftNeverAllIn() {
        let s = WorkoutSession.activityState(lift: WorkoutSession.noLift, sets: [], activeSet: 0, restEndsAt: nil,
                                             restTotal: 150, record: nil, done: 0, total: 0, finished: false, now: now,
                                             track: "")
        #expect(s.phase == .ready)
        #expect(s.set == 0)
        #expect(s.of == 0)
        #expect(s.total == 0)
        #expect(s.track == nil)
        #expect(LiveLook.pick(s, isStale: false) == .empty)
        #expect(LiveLook.pick(s, isStale: true) == .empty)
        // Finished, it's still the finished card.
        let f = WorkoutSession.activityState(lift: WorkoutSession.noLift, sets: [], activeSet: 0, restEndsAt: nil,
                                             restTotal: 150, record: nil, done: 0, total: 0, finished: true, now: now)
        #expect(LiveLook.pick(f, isStale: false) == .complete)
    }

    @Test func theStateCarriesTheTrackGlyphAndPlates() {
        let s = WorkoutSession.activityState(lift: bench, sets: [entry(225, 5), open(225, 5)], activeSet: 1, restEndsAt: nil,
                                             restTotal: 150, record: nil, done: 1, total: 5, finished: false, now: now,
                                             track: "dc|ooo", bar: 45, plates: [45, 35, 25, 10, 5, 2.5])
        #expect(s.track == "dc|ooo")
        #expect(s.glyph == LiftGlyph.key(kit: bench.kit, name: bench.name))
        if bench.equipment.usesPlates {
            // 225 on a 45 lb bar: 90 a side, the fewest plates.
            #expect(s.plates == [45, 45])
        }
        // A load the plates can't make exactly shows none.
        let odd = WorkoutSession.activityState(lift: bench, sets: [open(226, 5)], activeSet: 0, restEndsAt: nil,
                                               restTotal: 150, record: nil, done: 0, total: 1, finished: false, now: now,
                                               bar: 45, plates: [45, 25, 10, 5, 2.5])
        #expect(odd.plates == nil)
    }
}
#endif
