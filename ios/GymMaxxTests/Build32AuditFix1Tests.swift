#if DEBUG
import Foundation
import SwiftUI
import Testing
@testable import GymMaxx

/// Build 32, audit fix 1: End workout silences alerts and nothing else. The
/// day's card after a workout ended early, the day after, and a workout with
/// one exercise ended that is still open.
@MainActor
@Suite("Build 32 audit: Home after End workout", .serialized)
struct Build32AuditFix1Tests {
    private var cal: Calendar { TrainingLog.calendar }

    /// Monday December 7 to Sunday December 13, 2026.
    private func at(_ day: Int, _ hour: Int = 12) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    private func workout(_ name: String) throws -> TodayWorkout {
        let items = try ["Bench Press", "Barbell Row"].map { lift in
            TodayWorkout.Item(lift: try #require(LiftKit.lift(named: lift)),
                              sets: Array(repeating: .init(weight: 100, reps: 5), count: 3))
        }
        return TodayWorkout(source: .plan, name: name, program: nil, week: nil, day: nil, deload: false, items: items,
                            readiness: .green, comeback: 0)
    }

    /// Thursday's workout, ended before its last sets and saved.
    private func stopped() -> (log: WorkoutLog, sets: [LoggedSet]) {
        var log = WorkoutLog(date: at(10, 17), volume: 1000, records: [])
        log.finished = at(10, 18)
        log.name = "Push"
        log.stopped = true
        return (log, [logged("Bench Press", log.date, 0, 100, 5), logged("Bench Press", log.date, 1, 100, 5)])
    }

    /// Home on `day` with Thursday's stopped workout in the log, its state
    /// worked out as Home does. Trains every weekday.
    private func context(_ day: Int, active: Bool = false, logs: Bool = true) throws -> HomeContext {
        let now = at(day, 20)
        let past = stopped()
        let list = logs ? TrainingLog.verifiedVisits([past.log], now: now) : []
        let done = HomeTrained.today(logs: list, sets: past.sets, now: now, calendar: cal)
        let state = HomeDay.resolve(firstDone: true, active: active, trainedToday: done != nil, recordToday: false,
                                    lapsed: false, restRecommended: false, deload: false)
        let today = day - 7
        let plan: [Character] = Array("ABABA--")
        let trained: Set<Int> = logs && day >= 10 ? [3] : []
        return HomeContext(now: now, cal: cal, weekStart: HomeGlance.weekStart(now, calendar: cal), today: today, logs: list,
                           sets: past.sets, plates: [], week: HomeWeek.make(trained: trained, plan: plan, today: today, target: 5),
                           plan: plan, state: state, done: done, workout: try workout(day == 10 ? "Push" : "Pull"),
                           routine: nil, back: [],
                           trainDays: TrainDays.make(trained: trained, plan: plan, today: today, state: TrainToday.from(state)),
                           firstDone: true)
    }

    /// Runs `body` as after End workout: the alerts are off.
    private func silenced(_ body: () throws -> Void) rethrows {
        let before = UserDefaults.standard.bool(forKey: TrainingCueGate.key)
        NotificationPlanner.suppressAfterStop()
        defer { if !before { NotificationPlanner.resumeAfterStop() } }
        #expect(NotificationPlanner.isSuppressed)
        try body()
    }

    private func quietSession(_ body: (WorkoutSession) throws -> Void) rethrows {
        let prior = WorkoutSession.persists
        let handler = WorkoutControl.handler
        WorkoutSession.persists = false
        defer {
            WorkoutSession.persists = prior
            WorkoutControl.handler = handler
        }
        try body(WorkoutSession())
    }

    // MARK: Saved

    @Test func aStoppedWorkoutLeavesTheFinishedDaysCard() throws {
        try silenced {
            let c = try context(10)
            #expect(c.state == .trained(record: false))
            try quietSession { s in
                let card = HomeBuild.day(3, c, session: s)
                #expect(card.done)
                #expect(card.title == "Push")
                if case .see = card.key {} else { Issue.record("The finished day has no See workout") }
                #expect(HomeBuild.row(c, session: s)[3].look == .done)
                // Tomorrow's can be trained now, as after any workout.
                let next = HomeCardRules.keyed(HomeBuild.day(4, c, session: s), day: HomeBuild.row(c, session: s)[4],
                                               active: s.isActive)
                if case .trainNow = next.key {} else { Issue.record("Tomorrow lost its Train now") }
            }
            #expect(!c.comingUp().isEmpty)
        }
    }

    @Test func theNextDayIsAnOrdinaryDayWithStart() throws {
        try silenced {
            let c = try context(11)
            #expect(c.state == .plan(deload: false))
            try quietSession { s in
                let card = HomeBuild.day(4, c, session: s)
                #expect(card.title == "Pull")
                guard case .start(let label, let id) = card.key else { Issue.record("No Start the day after"); return }
                #expect(label == "Start Pull")
                #expect(id == "startWorkout")
                #expect(HomeBuild.row(c, session: s)[3].look == .done)
            }
        }
    }

    // MARK: Still open

    private func open(_ s: WorkoutSession) throws {
        s.lifts = [Lift.planned(try #require(ExerciseLibrary.named("Bench Press")), scheme: "2 × 5", weight: 185, occurrenceID: "a"),
                   Lift.planned(try #require(ExerciseLibrary.named("Barbell Row")), scheme: "2 × 5", weight: 135, occurrenceID: "b")]
        s.reset()
        s.isActive = true
        s.startedAt = at(10, 19)
        s.sets["a"]?[0].done = true
    }

    @Test func oneExerciseEndedKeepsResume() throws {
        let c = try context(10, active: true, logs: false)
        try quietSession { s in
            try open(s)
            s.stopExercise("a")
            #expect(s.hasStoppedWork && !s.pausedForSafety)
            let card = HomeBuild.day(3, c, session: s)
            if case .resume = card.key {} else { Issue.record("No Resume with one exercise ended") }
            #expect(card.titleID == "todayHero")
            #expect(card.opens == .logger)
            // On to the other exercise.
            #expect(card.workingSet?.name == HomeLiftName.shown("Barbell Row"))
        }
    }

    @Test func theWholeWorkoutEndedStillOpensToBeSaved() throws {
        let c = try context(10, active: true, logs: false)
        try quietSession { s in
            try open(s)
            s.stopExercise("a", wholeWorkout: true)
            #expect(s.pausedForSafety)
            let card = HomeBuild.day(3, c, session: s)
            if case .see = card.key {} else { Issue.record("The ended workout has no way in") }
            #expect(card.opens == .logger)
            #expect(card.liveSince == nil)
        }
    }

    // MARK: Who may read the flag

    /// The alerts, the rest timer's sound and the Lock Screen's activity.
    /// A screen that reads it would lose something after End workout again.
    @Test func onlyAlertsReadTheStopFlag() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("GymMaxx")
        let allowed: Set<String> = ["Notifications.swift", "RestAlerts.swift", "WorkoutLiveActivity.swift", "GymMaxxApp.swift"]
        let walker = try #require(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil))
        var readers: Set<String> = []
        for case let url as URL in walker where url.pathExtension == "swift" {
            let text = try String(contentsOf: url, encoding: .utf8)
            if text.contains("isSuppressed") { readers.insert(url.lastPathComponent) }
            // The app's one reader is what shows an alert while the app is open.
            if url.lastPathComponent == "GymMaxxApp.swift" {
                #expect(text.components(separatedBy: "isSuppressed").count == 2)
            }
        }
        #expect(readers.isSubset(of: allowed))
    }
}
#endif
