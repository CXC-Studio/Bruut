#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Moving lifts around a workout, the name an ad-hoc workout gets when it's
/// finished, and the logged-set tock: how it climbs within a lift, how far
/// its takes vary, and how the last set resolves. Pure: nothing plays,
/// nothing reads settings or history.
@MainActor
@Suite("Logger order, names and sounds", .serialized)
struct LoggerOrderAndSoundTests {
    private func open(_ weight: Int, _ reps: Int) -> SetEntry {
        SetEntry(weight: weight, reps: reps, prevWeight: 0, prevReps: 0)
    }

    // MARK: Moving lifts

    @Test func aLiftMovesAndTheOthersCloseUp() {
        let ids = ["bench", "incline", "fly", "row"]
        #expect(WorkoutSession.moved(ids, from: 0, to: 2) == ["incline", "fly", "bench", "row"])
        #expect(WorkoutSession.moved(ids, from: 3, to: 0) == ["row", "bench", "incline", "fly"])
        #expect(WorkoutSession.moved(ids, from: 1, to: 2) == ["bench", "fly", "incline", "row"])
    }

    @Test func aMoveNowhereOrOffTheEndChangesNothing() {
        let ids = ["bench", "incline", "fly"]
        #expect(WorkoutSession.moved(ids, from: 1, to: 1) == ids)
        #expect(WorkoutSession.moved(ids, from: 0, to: -1) == ids)
        #expect(WorkoutSession.moved(ids, from: 2, to: 3) == ids)
        #expect(WorkoutSession.moved(ids, from: 5, to: 0) == ids)
    }

    @Test func aReorderedWorkoutSavesAndReadsBackInItsNewOrder() throws {
        let lifts = WorkoutSession.moved(Array(Mock.lifts.prefix(3)), from: 0, to: 2)
        let snapshot = WorkoutSnapshot(lifts: lifts.map(\.saved), sets: [:], liftIndex: 2, activeSet: 0,
                                       startedAt: TestDay.one, liftStarts: [:], pausedAt: nil, pausedTotal: 0,
                                       restEndsAt: nil, restTotal: 150, restLabel: "", restPending: false,
                                       newRecords: [], bests: [:], picks: [:], warmupsDone: [:], warmupsHidden: [],
                                       pairs: [:], pairRest: [:], fromProgram: false, title: nil,
                                       targetNotes: nil, programLifts: nil, rampedLifts: nil)
        let back = try JSONDecoder().decode(WorkoutSnapshot.self, from: JSONEncoder().encode(snapshot))
        #expect(back.lifts.map(\.id) == lifts.map(\.id))
        #expect(back.lifts.last?.id == Mock.lifts[0].id)
        #expect(back.liftIndex == 2)
    }

    // MARK: Names

    @Test func anAdHocWorkoutIsNamedAfterWhatWasTrained() {
        #expect(WorkoutSession.autoName(["Bench Press"]) == "Bench Press")
        #expect(WorkoutSession.autoName(["Bench Press", "Back Squat"]) == "Bench Press & Back Squat")
        #expect(WorkoutSession.autoName(["Bench Press", "Back Squat", "Pull-Up"]) == "Bench Press + 2 more")
        #expect(WorkoutSession.autoName([]) == TodayPlan.defaultName)
    }

    // MARK: The tock

    @Test func theTockClimbsOneStepForEachSetAlreadyIn() {
        let list = [entry(200, 5), entry(200, 5), open(200, 5), open(200, 5)]
        let third = WorkoutSession.tockStep(list, logged: 2)
        #expect(third.step == 2)
        #expect(!third.last)
        var done = list
        done[2].done = true
        let fourth = WorkoutSession.tockStep(done, logged: 3)
        #expect(fourth.step == 3)
        // Ticked before the last open set: the same climb, and it resolves.
        var lastIn = done
        lastIn[3].done = true
        #expect(WorkoutSession.tockStep(lastIn, logged: 3).last)
    }

    @Test func aSetTickedOutOfOrderCountsTheSetsAlreadyIn() {
        // Set 4 ticked first: nothing else is in, so it's the first step.
        var list = [open(200, 5), open(200, 5), open(200, 5), open(200, 5)]
        list[3].done = true
        let first = WorkoutSession.tockStep(list, logged: 3)
        #expect(first.step == 0)
        #expect(!first.last)
    }

    @Test func eachStepIsASemitoneUp() {
        // The middle of the spread is between takes 5 and 6; compare takes alike.
        let ratio = SetSounds.pitch(step: 1, variant: 4) / SetSounds.pitch(step: 0, variant: 4)
        #expect(abs(ratio - pow(2, 1.0 / 12)) < 0.0001)
        let twelve = SetSounds.pitch(step: 12, variant: 4) / SetSounds.pitch(step: 0, variant: 4)
        // The climb stops at maxStep.
        let capped = pow(2, Double(SetSounds.maxStep) / 12)
        #expect(abs(twelve - capped) < 0.0001)
    }

    @Test func theTakesStayWithinAFewPercent() {
        let pitches = (0..<SetSounds.variants).map { SetSounds.pitch(step: 0, variant: $0) }
        let lowest = pitches.min() ?? 0
        let highest = pitches.max() ?? 0
        #expect(lowest >= 0.97)
        #expect(highest <= 1.03)
        #expect(Set(pitches).count == SetSounds.variants)
    }

    @Test func theLastSetResolvesWithAThirdNote() {
        let plain = SetSounds.notes(SetSounds.Take(step: 2, variant: 0, last: false))
        let last = SetSounds.notes(SetSounds.Take(step: 2, variant: 0, last: true))
        #expect(plain.notes.count == 2)
        #expect(last.notes.count == 3)
        #expect(last.length > plain.length)
        let wav = SetSounds.wav(last.notes, length: last.length)
        // A 44-byte header and two bytes a sample.
        #expect(wav.count == 44 + Int(44_100.0 * last.length) * 2)
    }
}
#endif
