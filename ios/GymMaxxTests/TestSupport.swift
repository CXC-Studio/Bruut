// Debug only: @testable import needs a build with testability, and a
// Release build of the scheme's tests (the speed runs) compiles this away.
#if DEBUG
import Foundation
@testable import GymMaxx

/// Fixed times, so every run sees the same dates.
enum TestDay {
    static let one = Date(timeIntervalSince1970: 1_790_000_000)
    static let two = Date(timeIntervalSince1970: 1_790_200_000)
    static let three = Date(timeIntervalSince1970: 1_790_400_000)
}

/// A UserDefaults suite of its own for one test.
func scratchDefaults() -> (name: String, defaults: UserDefaults) {
    let name = "GymMaxxTests-" + UUID().uuidString
    return (name, UserDefaults(suiteName: name)!)
}

/// Runs `body` with LiftHistory reading and writing a suite of its own,
/// removed afterwards. The app's own data is never touched.
@MainActor
func withLiftHistory<T>(_ body: (UserDefaults) throws -> T) rethrows -> T {
    let scratch = scratchDefaults()
    let before = LiftHistory.defaults
    LiftHistory.defaults = scratch.defaults
    defer {
        LiftHistory.defaults = before
        scratch.defaults.removePersistentDomain(forName: scratch.name)
    }
    return try body(scratch.defaults)
}

/// Runs `body` with TrainingLog reading and writing a suite of its own,
/// removed afterwards.
@MainActor
func withTrainingLog<T>(_ body: (UserDefaults) throws -> T) rethrows -> T {
    let scratch = scratchDefaults()
    let before = TrainingLog.defaults
    TrainingLog.defaults = scratch.defaults
    defer {
        TrainingLog.defaults = before
        scratch.defaults.removePersistentDomain(forName: scratch.name)
    }
    return try body(scratch.defaults)
}

/// Unreadable payloads a store kept aside under "<key>-unreadable-<time>".
func keptUnreadable(in defaults: UserDefaults, key: String) -> [Data] {
    defaults.dictionaryRepresentation()
        .filter { $0.key.hasPrefix(key + "-unreadable-") }
        .sorted { $0.key < $1.key }
        .compactMap { $0.value as? Data }
}

func logged(_ lift: String, _ date: Date, _ position: Int, _ weight: Int, _ reps: Int) -> LoggedSet {
    LoggedSet(lift: lift, date: date, position: position, weight: weight, reps: reps,
              repsRight: nil, rpe: nil, record: false)
}

/// A ticked set.
func entry(_ weight: Int, _ reps: Int) -> SetEntry {
    var s = SetEntry(weight: weight, reps: reps, prevWeight: 0, prevReps: 0)
    s.done = true
    return s
}

/// A barbell lift as a plan with nothing logged and nothing carried over
/// from the demo: no last time, best or est. max.
@MainActor
func newBench() -> Lift {
    var lift = Mock.lifts[0]
    lift.best = 0
    lift.bestReps = 0
    lift.bestWhen = ""
    lift.e1rm = 0
    lift.history = []
    return lift
}
#endif

#if DEBUG
/// Runs `body` with the program run kept in a suite of its own, removed
/// afterwards, so a test never moves the phone's own program.
@MainActor
func withProgramRun<T>(_ body: (UserDefaults) throws -> T) rethrows -> T {
    let scratch = scratchDefaults()
    let before = ProgramRun.defaults
    ProgramRun.defaults = scratch.defaults
    defer {
        ProgramRun.defaults = before
        scratch.defaults.removePersistentDomain(forName: scratch.name)
    }
    return try body(scratch.defaults)
}

/// Runs `body` with the waves' place (`ProgramState`) kept in a suite of
/// its own, removed afterwards.
@MainActor
func withProgramState<T>(_ body: (UserDefaults) throws -> T) rethrows -> T {
    let scratch = scratchDefaults()
    let before = ProgramState.defaults
    ProgramState.defaults = scratch.defaults
    defer {
        ProgramState.defaults = before
        scratch.defaults.removePersistentDomain(forName: scratch.name)
    }
    return try body(scratch.defaults)
}
#endif
