#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Today's workout, from one rule: the waves' day only when you picked the
/// waves and your kit fits them, else today's plan. Then that Home, its
/// workout page and Start agree lift for lift, set for set.
@MainActor
@Suite("Today's workout", .serialized)
struct TodayWorkoutTests {
    private let waves = TrainingProgram.named("Training Max Waves")
    private let ppl = TrainingProgram.named("6-Day Push Pull Legs")

    /// A two-lift plan with its opening sets.
    private var plan: [TodayWorkout.Item] {
        let bench = Mock.lifts[0], row = Mock.lifts[1]
        return [
            TodayWorkout.Item(lift: bench, sets: Array(repeating: .init(weight: 230, reps: 6), count: 4)),
            TodayWorkout.Item(lift: row, sets: Array(repeating: .init(weight: 80, reps: 10), count: 3)),
        ]
    }

    private func wave(week: Int = 0, day: Int = 1, tm: Int = 200, readiness: ProgramMath.Readiness = .green,
                      comeback: Int = 0) -> TodayWorkout.Wave {
        TodayWorkout.Wave(week: week, day: day, trainingMax: tm, readiness: readiness, comeback: comeback)
    }

    private func resolve(_ program: TrainingProgram?, kit: Bool = true, wave w: TodayWorkout.Wave? = nil) -> TodayWorkout {
        TodayWorkout.resolve(program: program, kitFits: kit, wave: w ?? wave(), base: { TodayWorkout.baseLift($0) },
                             planName: "Push Day", plan: plan)
    }

    // MARK: The rule

    @Test func noProgramIsMyPlan() {
        let t = resolve(nil)
        #expect(t.source == .plan)
        #expect(t.editable)
        #expect(t.name == "Push Day")
        #expect(t.lifts.map(\.id) == plan.map(\.lift.id))
        #expect(t.setCount == 7)
        #expect(t.items[0].top == 230)
        #expect(t.items[0].scheme == "4 × 6")
        #expect(!t.deload)
    }

    /// Changed on purpose: every program now runs from its own days, so
    /// 6-Day Push Pull Legs is its first day, not the saved plan.
    @Test func aProgramWithDaysIsItsFirstDay() throws {
        let t = resolve(ppl)
        #expect(t.source == .programDay)
        #expect(t.ownDays)
        #expect(!t.isWaves)
        #expect(t.editable)
        #expect(t.name == "Push · bench")
        #expect(t.program == "6-Day Push Pull Legs")
        #expect(t.lifts.first?.name == "Bench Press")
        #expect(t.weeks == nil)
        #expect(t.weekText == "Week 1")
        #expect(t.topSet == nil)
    }

    @Test func aProgramWithoutTheKitIsThePlan() {
        let t = resolve(ppl, kit: false)
        #expect(t.source == .plan)
        #expect(t.lifts.map(\.id) == plan.map(\.lift.id))
    }

    @Test func theWavesWithTheKitAreTheProgramDay() throws {
        let t = resolve(waves, wave: wave(week: 0, day: 1, tm: 200))
        #expect(t.source == .programDay)
        #expect(!t.editable)
        #expect(t.name == "Bench day")
        #expect(t.program == "Training Max Waves")
        #expect(t.day == 1)
        #expect(t.week == 0)
        #expect(t.items.count == 2)
        let main = try #require(t.items.first)
        #expect(main.lift.name == "Bench Press")
        // 65, 75 and 85% of 200, the last as many as you can.
        #expect(main.sets.map(\.weight) == [130, 150, 170])
        #expect(main.sets.map(\.reps) == [5, 5, 5])
        #expect(main.sets.last?.allOut == true)
        #expect(main.scheme == "5, 5, 5+")
        let volume = try #require(t.items.last)
        #expect(volume.lift.name == "Bench Press, volume")
        #expect(!volume.lift.keepsRecords)
        #expect(volume.sets.count == 5)
        #expect(volume.sets.allSatisfy { $0.weight == 100 && $0.reps == 10 })
        #expect(t.setCount == 8)
    }

    /// The demo lifter's bests ("BEST 245") never reach a real account's
    /// waves day: the lift has only what this phone logged.
    @Test func aWavesDayCarriesNoDemoBests() throws {
        try withLiftHistory { _ in
            let bench = try #require(TodayWorkout.baseLift(.bench))
            #expect(bench.best == 0)
            #expect(bench.e1rm == 0)
            #expect(bench.history.isEmpty)
            let t = resolve(waves, wave: wave(week: 0, day: 1, tm: 200))
            #expect(t.items.allSatisfy { $0.lift.best == 0 && $0.lift.history.isEmpty })
            LiftHistory.add([logged("Bench Press", TestDay.one, 0, 185, 5)])
            let mine = try #require(TodayWorkout.baseLift(.bench))
            #expect(mine.best == 185)
            #expect(mine.history.count == 1)
        }
    }

    @Test func theWavesWithoutTheKitAreThePlan() {
        let t = resolve(waves, kit: false)
        #expect(t.source == .plan)
        #expect(t.lifts.map(\.id) == plan.map(\.lift.id))
    }

    /// Changed on purpose (Phase 0): the heavy week's top set used to be
    /// 95% × 1+, while the wave's end reset the max under 3 reps. It is
    /// now 95% × 3+, the one rule both read.
    @Test func midWaveTheTopSetIsHeavierAndShorter() throws {
        let t = resolve(waves, wave: wave(week: 2, day: 0, tm: 300))
        #expect(t.name == "Squat day")
        let main = try #require(t.items.first)
        #expect(main.lift.name == "Back Squat")
        #expect(main.sets.map(\.weight) == [225, 255, 285])
        #expect(main.sets.map(\.reps) == [5, 3, 3])
        #expect(t.topSet == TodayWorkout.PlannedSet(weight: 285, reps: 3, allOut: true))
        #expect(!t.deload)
    }

    @Test func theLighterWeekIsADeload() throws {
        let t = resolve(waves, wave: wave(week: 3, day: 3, tm: 100))
        #expect(t.deload)
        #expect(t.name == "Press day")
        let main = try #require(t.items.first)
        #expect(main.sets.map(\.weight) == [40, 50, 60])
        #expect(main.sets.allSatisfy { !$0.allOut })
    }

    @Test func aComebackDayRunsLighter() throws {
        let t = resolve(waves, wave: wave(week: 0, day: 1, tm: 200, comeback: 90))
        let main = try #require(t.items.first)
        // 130, 150, 170 at 90%, to the nearest 5.
        #expect(main.sets.map(\.weight) == [115, 135, 155])
    }

    @Test func theBoardsDrawTheSetsStartOpens() {
        let t = resolve(nil)
        let shown = t.items.map(\.shown)
        #expect(shown.map(\.sets) == [4, 3])
        #expect(shown.map(\.reps) == [6, 10])
        #expect(shown.map(\.today) == [230, 80])
    }

    // MARK: One workout everywhere

    /// Runs `body` with these settings, then puts back what was there.
    private func withDefaults(_ values: [String: Any?], _ body: () throws -> Void) rethrows {
        let d = UserDefaults.standard
        let before: [String: Any?] = Dictionary(uniqueKeysWithValues: values.keys.map { ($0, d.object(forKey: $0)) })
        for (k, v) in values {
            if let v { d.set(v, forKey: k) } else { d.removeObject(forKey: k) }
        }
        defer {
            for (k, v) in before {
                if let v { d.set(v, forKey: k) } else { d.removeObject(forKey: k) }
            }
        }
        try body()
    }

    /// Home's board, Train's board and the Start tab all read `today`; the
    /// workout `start()` opens is the same, lift for lift and set for set.
    private func startsWhatItShows() throws {
        WorkoutSession.persists = false
        let s = WorkoutSession()
        if s.isActive { s.discard() }
        let t = s.today
        let homeRows = t.items.map(\.shown)
        let home = HomeDay.resolve(firstDone: true, active: false, trainedToday: false, recordToday: false,
                                   lapsed: false, restRecommended: false, deload: t.deload)
        #expect(home == .plan(deload: t.deload))
        s.start()
        #expect(s.isActive)
        if t.ownDays {
            #expect(ProgramRun.saved?.open?.startID != nil)
            #expect(ProgramRun.saved?.open?.slots == t.open?.slots)
            #expect(ProgramRun.saved?.open?.session == t.open?.session)
        }
        #expect(s.lifts.map(\.id) == t.items.map(\.lift.id))
        for (i, item) in t.items.enumerated() {
            let opened = s.sets[item.lift.id] ?? []
            #expect(opened.map(\.weight) == item.sets.map(\.weight))
            #expect(opened.map(\.reps) == item.sets.map(\.reps))
            #expect(homeRows[i].sets == opened.count)
            #expect(homeRows[i].today == (opened.map(\.weight).max() ?? 0))
        }
        s.discard()
        WorkoutSession.persists = true
    }

    @Test func myPlanStartsWhatEveryScreenShows() throws {
        try withLiftHistory { _ in
            try withDefaults([TodayWorkout.programKey: nil]) {
                try startsWhatItShows()
            }
        }
    }

    @Test func aDumbbellDayStartsWhatEveryScreenShows() throws {
        try withLiftHistory { _ in
            try withProgramRun { runDefaults in
                try withDefaults([TodayWorkout.programKey: "Dumbbell Full Body", HomeKit.gymKey: 1, HomeKit.key: "none"]) {
                    let program = try #require(TrainingProgram.named("Dumbbell Full Body"))
                    runDefaults.set(program.name, forKey: ProgramRun.selectionKey)
                    ProgramRun.start(program)
                    WorkoutSession.persists = false
                    let s = WorkoutSession()
                    if s.isActive { s.discard() }
                    #expect(s.today.ownDays)
                    #expect(s.today.name == "Full body · A")
                    #expect(s.today.lifts.allSatisfy { ExerciseLibrary.named($0.name)?.stations.isEmpty == true })
                    try startsWhatItShows()
                    // Discard releases the pending day without consuming it.
                    #expect(ProgramRun.saved?.open == nil)
                    #expect(ProgramRun.saved?.done == 0)
                }
            }
        }
    }

    @Test func aBandsOnlySetupKeepsTheRunAndUsesTheOwnPlan() throws {
        try withLiftHistory { _ in
            try withProgramRun { _ in
                try withDefaults([TodayWorkout.programKey: "Dumbbell Full Body", HomeKit.gymKey: 2]) {
                    let program = try #require(TrainingProgram.named("Dumbbell Full Body"))
                    ProgramRun.start(program)
                    let saved = ProgramRun.saved
                    let session = WorkoutSession()
                    #expect(!session.today.isProgramDay)
                    #expect(ProgramChoice.forYou == nil)
                    #expect(ProgramRun.saved == saved)
                    let fallback = ProgramEngine.starterLifts()
                    #expect(!fallback.isEmpty)
                    #expect(fallback.allSatisfy { $0.kit == Equipment.bodyweight.rawValue })
                }
            }
        }
    }

    @Test func aWavesDayStartsWhatEveryScreenShows() throws {
        try withLiftHistory { _ in
            try withDefaults([TodayWorkout.programKey: "Training Max Waves", HomeKit.gymKey: nil,
                              "waveWeek": 1, "waveDay": 1, "tm.bench": 220]) {
                WorkoutSession.persists = false
                let s = WorkoutSession()
                if s.isActive { s.discard() }
                #expect(s.today.isProgramDay)
                #expect(s.today.name == "Bench day")
                try startsWhatItShows()
            }
        }
    }
}
#endif
