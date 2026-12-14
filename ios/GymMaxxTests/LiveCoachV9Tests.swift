#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

@Suite("Live decisions and stop precedence")
struct LiveCoachV9Tests {
    private func decide(_ completed: [Int] = [6, 4, 3], prior: [Int]? = nil,
                        gaps: [Int?] = [65, 80], dismissed: Bool = false,
                        stopped: Bool = false, eligible: Bool = true) -> LiveCoach.Advice {
        LiveCoach.decide(targets: [6, 6, 6, 6], completed: completed, comparable: prior,
                         intervals: gaps, restSeconds: 180, eligible: eligible,
                         dismissed: dismissed, stopped: stopped)
    }

    @Test func declineRequiresTwoUnexpectedMisses() {
        #expect(decide() == .rest)
        #expect(decide(prior: [6, 6, 6]) == .rest)
        #expect(decide(prior: [6, 4, 3]) == .quiet)
        #expect(decide([6, 5, 5]) == .quiet)
        #expect(decide([6, 6, 3]) == .quiet)
        #expect(decide([6, 4, 6]) == .quiet)
        #expect(decide([6, 4, 3, 3]) == .quiet)
        #expect(decide([6, 0, 3]) == .quiet)
        #expect(decide(dismissed: true) == .quiet)
        #expect(decide(eligible: false) == .quiet)
        #expect(decide(dismissed: true, stopped: true, eligible: false) == .stop)
    }

    @Test func timingIsConservative() {
        #expect(decide(gaps: [65, nil]) == .review)
        #expect(decide(gaps: [65, 180]) == .review)
        #expect(decide(gaps: [180, 180]) == .review)
        #expect(decide(gaps: []) == .review)
        let at = Date(timeIntervalSinceReferenceDate: 1_000)
        var timing = LiveCoach.Timing(loggedAt: at, prescribed: 180, timerStarted: at,
                                     deadline: at.addingTimeInterval(180))
        #expect(timing.shortGap(to: at.addingTimeInterval(65), elapsed: 65) == 65)
        #expect(timing.shortGap(to: at.addingTimeInterval(65), elapsed: 120) == nil)
        #expect(timing.shortGap(to: at.addingTimeInterval(180), elapsed: 180) == nil)
        #expect(timing.shortGap(to: at.addingTimeInterval(-30), elapsed: 30) == nil)
        #expect(timing.shortGap(to: at.addingTimeInterval(30), elapsed: .infinity) == nil)
        timing.interrupted = true
        #expect(timing.shortGap(to: at.addingTimeInterval(65), elapsed: 65) == nil)
    }

    @Test func immediateStopSurvivesCoding() throws {
        var state = LiveCoach.State()
        state.stop("first", wholeWorkout: false)
        #expect(!state.canCue("first"))
        #expect(state.canCue("second"))
        state.stop("first", wholeWorkout: true)
        state.stop("second", wholeWorkout: false)
        let bytes = try JSONEncoder().encode(state)
        let copy = try JSONDecoder().decode(LiveCoach.State.self, from: bytes)
        #expect(copy == state)
        #expect(copy.pausedForSafety)
        #expect(!copy.canCue("other"))
    }
}
#endif
