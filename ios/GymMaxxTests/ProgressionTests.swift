#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Where a lift's sets start: double progression from last time, kit-aware,
/// independent of Health and never flattening a program's ramp. Pure: no
/// settings are read, every rack is built here.
@MainActor
@Suite("Progression pre-fill")
struct ProgressionTests {
    typealias N = Progression.Numbers

    private func kit(_ e: Equipment, step: Int = 5, rack: DumbbellRack = DumbbellRack(preset: DumbbellRack.presets[0])) -> Progression.Kit {
        Progression.Kit(equipment: e, step: step, rack: rack, bells: Loading.kettlebells)
    }

    /// Fixed pairs 5 to 50, every 5.
    private var fixed50: DumbbellRack { DumbbellRack(slots: DumbbellRack.line(5, 50, every: 5)) }

    @Test func everySetHitMovesTheBarOneStep() throws {
        let last = [N(weight: 225, reps: 6), N(weight: 225, reps: 6), N(weight: 225, reps: 6)]
        let plan = try #require(Progression.plan(kit: kit(.barbell), targetReps: 6, count: 3, last: last, readiness: nil))
        #expect(plan.sets == [N(weight: 230, reps: 6), N(weight: 230, reps: 6), N(weight: 230, reps: 6)])
        #expect(plan.choice == .progress)
        #expect(plan.reason == "Up 5 lb: all sets hit last time")
    }

    @Test func aShortSetRepeatsTheAskedTarget() throws {
        let last = [N(weight: 225, reps: 6), N(weight: 225, reps: 6), N(weight: 225, reps: 5), N(weight: 225, reps: 5)]
        let plan = try #require(Progression.plan(kit: kit(.barbell), targetReps: 6, count: 4, last: last, readiness: nil))
        #expect(plan.sets == Array(repeating: N(weight: 225, reps: 6), count: 4))
        #expect(plan.choice == .repeatLast)
        #expect(plan.reason == "Same as last time until every set hits 6")
    }

    @Test func eachSetMovesFromItsOwnLastValue() throws {
        // A ramp stays a ramp. The fourth planned set was missing, so hold.
        let last = [N(weight: 135, reps: 8), N(weight: 155, reps: 8), N(weight: 175, reps: 8)]
        let plan = try #require(Progression.plan(kit: kit(.barbell), targetReps: 8, count: 4, last: last, readiness: nil))
        #expect(plan.sets.map(\.weight) == [135, 155, 175, 175])
    }

    @Test func aProgramsSetsAreNeverFlattened() throws {
        let wave = [N(weight: 185, reps: 5), N(weight: 210, reps: 3), N(weight: 235, reps: 1)]
        let last = [N(weight: 225, reps: 5)]
        let plan = try #require(Progression.plan(kit: kit(.barbell), targetReps: 5, count: 3, last: last,
                                                 readiness: .backOff, planned: wave))
        #expect(plan.sets == wave)
        #expect(plan.reason == nil)
        #expect(plan.choice == nil)
    }

    @Test func aLiftNeverLoggedGetsNoPrefill() {
        #expect(Progression.plan(kit: kit(.barbell), targetReps: 5, count: 3, last: [], readiness: .ready) == nil)
    }

    @Test func dumbbellsMoveToTheNextPairYouOwn() throws {
        // 70 to 75 is about 7%: a pair.
        let last = [N(weight: 70, reps: 10), N(weight: 70, reps: 10)]
        let plan = try #require(Progression.plan(kit: kit(.dumbbell), targetReps: 10, count: 2, last: last, readiness: nil))
        #expect(plan.sets.map(\.weight) == [75, 75])
        #expect(plan.sets.map(\.reps) == [10, 10])
    }

    @Test func lightDumbbellsTakeTheNextPairAsTheFirstStep() throws {
        // 20 to 25 is 25%, but it is the rack's usual 5 lb gap: the first
        // equipment step always passes the cap (build 19). Until build 18
        // this added a rep at 20 instead.
        let last = [N(weight: 20, reps: 12), N(weight: 20, reps: 12)]
        let plan = try #require(Progression.plan(kit: kit(.dumbbell), targetReps: 12, count: 2, last: last, readiness: nil))
        #expect(plan.sets == [N(weight: 25, reps: 12), N(weight: 25, reps: 12)])
        #expect(plan.reason == "Up 5 lb: all sets hit last time")
    }

    @Test func dumbbellsNeverGoPastYourHeaviestPair() throws {
        let rack = fixed50
        let hit = Array(repeating: N(weight: 50, reps: 10), count: 2)
        let up = try #require(Progression.plan(kit: kit(.dumbbell, rack: rack), targetReps: 10, count: 2, last: hit, readiness: nil))
        #expect(up.sets == [N(weight: 50, reps: 11), N(weight: 50, reps: 11)])
        #expect(up.reason == "One more rep: that's your heaviest pair")

        // Last time on a heavier pair than the rack has now: the heaviest you own.
        let over = [N(weight: 60, reps: 8)]
        let same = try #require(Progression.plan(kit: kit(.dumbbell, rack: rack), targetReps: 10, count: 1, last: over, readiness: nil))
        #expect(same.sets == [N(weight: 50, reps: 10)])

        // Picking Progress at the top still adds a rep, never weight.
        let picked = try #require(Progression.plan(kit: kit(.dumbbell, rack: rack), targetReps: 10, count: 1, last: over,
                                                   readiness: nil, choice: .progress))
        #expect(picked.sets.allSatisfy { $0.weight <= rack.heaviest })
    }

    @Test func aMissingPairIsSkipped() throws {
        // No 35s: last time's 35 becomes the 30s (a tie goes lighter).
        let small = DumbbellRack(slots: DumbbellRack.line(5, 50, every: 5), missing: [350])
        let repeated = try #require(Progression.plan(kit: kit(.dumbbell, rack: small), targetReps: 10, count: 1,
                                                     last: [N(weight: 35, reps: 8)], readiness: nil))
        #expect(repeated.sets == [N(weight: 30, reps: 10)])
        // From 30 the next pair you own is 40, a 33% jump: a rep instead.
        let short = try #require(Progression.plan(kit: kit(.dumbbell, rack: small), targetReps: 10, count: 1,
                                                  last: [N(weight: 30, reps: 10)], readiness: nil))
        #expect(short.sets == [N(weight: 30, reps: 11)])
        // No 105s: 100 goes to the 110s, exactly 10%, still a pair.
        let big = DumbbellRack(slots: DumbbellRack.line(5, 120, every: 5), missing: [1050])
        let up = try #require(Progression.plan(kit: kit(.dumbbell, rack: big), targetReps: 10, count: 1,
                                               last: [N(weight: 100, reps: 10)], readiness: nil))
        #expect(up.sets == [N(weight: 110, reps: 10)])
    }

    @Test func bodyweightAddsARepOnBothSides() throws {
        let last = [N(weight: 0, reps: 8, repsRight: 8), N(weight: 0, reps: 8, repsRight: 9)]
        let plan = try #require(Progression.plan(kit: kit(.bodyweight, step: 0), targetReps: 8, count: 2, last: last, readiness: nil))
        #expect(plan.sets == [N(weight: 0, reps: 9, repsRight: 9), N(weight: 0, reps: 9, repsRight: 10)])
        #expect(plan.reason == "One more rep: all sets hit last time")
    }

    @Test func oneSideCountsItsWeakerSide() throws {
        // Left hit 10, right only 9: not every set hit.
        let last = [N(weight: 40, reps: 10, repsRight: 9)]
        let plan = try #require(Progression.plan(kit: kit(.dumbbell), targetReps: 10, count: 1, last: last, readiness: nil))
        #expect(plan.choice == .repeatLast)
        #expect(plan.sets == [N(weight: 40, reps: 10, repsRight: 10)])
    }

    @Test func routineBandsNeverChangeDecisions() throws {
        for qualification: Bool? in [nil, false, true] {
            for reps in [5, 6, 7] {
                let last = [N(weight: 225, reps: reps)]
                let expected = try #require(Progression.plan(kit: kit(.barbell), targetReps: 6, count: 1,
                                                             last: last, readiness: nil, qualified: qualification))
                for band in ReadinessBand.allCases {
                    let observed = Progression.plan(kit: kit(.barbell), targetReps: 6, count: 1,
                                                    last: last, readiness: band, qualified: qualification)
                    #expect(observed == expected)
                }
            }
        }
    }

    @Test func deliberateRepeatStillWorks() throws {
        let last = [N(weight: 225, reps: 6)]
        let plan = try #require(Progression.plan(kit: kit(.barbell), targetReps: 6, count: 1, last: last,
                                                readiness: .ready, choice: .repeatLast))
        #expect(plan.sets == last)
        #expect(plan.choice == .repeatLast)
        #expect(plan.reason?.contains("picked in Targets") == true)
    }

    @Test func manualLighterChoiceWorksForEachKit() throws {
        let bar = try #require(Progression.plan(kit: kit(.barbell), targetReps: 6, count: 1,
                                                last: [N(weight: 225, reps: 6)], readiness: .backOff, choice: .lighter))
        #expect(bar.sets == [N(weight: 215, reps: 6)])
        #expect(bar.choice == .lighter)
        #expect(bar.reason == "Down 10 lb: picked in Targets")

        let bells = try #require(Progression.plan(kit: kit(.dumbbell), targetReps: 10, count: 1,
                                                  last: [N(weight: 70, reps: 10)], readiness: .backOff, choice: .lighter))
        #expect(bells.sets == [N(weight: 65, reps: 10)])

        let body = try #require(Progression.plan(kit: kit(.bodyweight, step: 0), targetReps: 10, count: 1,
                                                 last: [N(weight: 0, reps: 10)], readiness: .backOff, choice: .lighter))
        #expect(body.sets == [N(weight: 0, reps: 8)])
    }

    @Test func readyAndNoReadinessProgressTheSame() throws {
        let last = [N(weight: 100, reps: 5)]
        let ready = try #require(Progression.plan(kit: kit(.barbell), targetReps: 5, count: 1, last: last, readiness: .ready))
        let none = try #require(Progression.plan(kit: kit(.barbell), targetReps: 5, count: 1, last: last, readiness: nil))
        #expect(ready.sets == none.sets)
        #expect(ready.sets == [N(weight: 105, reps: 5)])
    }

    @Test func uncalibratedAssistAddsARepAtTheSameSetting() throws {
        let last = [N(weight: 40, reps: 8)]
        let up = try #require(Progression.plan(kit: kit(.assisted), targetReps: 8, count: 1, last: last, readiness: nil))
        #expect(up.sets == [N(weight: 40, reps: 9)])
        #expect(up.reason == "One more rep: keep assistance unchanged until you check the machine")
        let easier = try #require(Progression.plan(kit: kit(.assisted), targetReps: 8, count: 1, last: last, readiness: .backOff, choice: .lighter))
        #expect(easier.sets == [N(weight: 45, reps: 8)])
    }

    @Test func theNextKettlebellIsOneEquipmentStep() throws {
        // 26 to 35 lb (12 to 16 kg) is the next bell that exists: one step,
        // allowed past 10% (build 19). Until build 18 this added a rep.
        let last = [N(weight: 26, reps: 10)]
        let plan = try #require(Progression.plan(kit: kit(.kettlebell), targetReps: 10, count: 1, last: last, readiness: nil))
        let bell = try #require(Loading.kettlebells.first { $0 > 26 })
        #expect(plan.sets == [N(weight: bell, reps: 10)])
    }

    @Test func aTargetsChoiceOverridesTheRule() throws {
        // Not every set hit, but Progress was picked.
        let last = [N(weight: 225, reps: 6), N(weight: 225, reps: 4)]
        let plan = try #require(Progression.plan(kit: kit(.barbell), targetReps: 6, count: 2, last: last,
                                                 readiness: nil, choice: .progress))
        #expect(plan.sets.map(\.weight) == [230, 230])
        #expect(plan.sets.map(\.reps) == [6, 4])
        #expect(plan.choice == .progress)
        #expect(plan.reason == "Up 5 lb: picked in Targets")
        #expect(Progression.Choice.progress.identifier == "suggest-Beat")
    }

    @Test func summaries() {
        #expect(Progression.summary([N(weight: 230, reps: 6), N(weight: 230, reps: 6)], hasWeight: true) == "230 × 6")
        #expect(Progression.summary([N(weight: 230, reps: 6), N(weight: 230, reps: 5)], hasWeight: true) == "230 × 6, 5")
        #expect(Progression.summary([N(weight: 230, reps: 6), N(weight: 210, reps: 8)], hasWeight: true) == "From 230 × 6")
        #expect(Progression.summary([N(weight: 0, reps: 12)], hasWeight: false) == "12 reps")
    }

    @Test func automaticStepsRespectTheCapAndKit() {
        let press = N(weight: 45, reps: 8)
        // The empty bar's first step passes the cap (build 19).
        #expect(Progression.up(press, kit: kit(.barbell)) == N(weight: 50, reps: 8))
        #expect(Progression.down(press, kit: kit(.barbell)) == press)
        #expect(Progression.up(N(weight: 50, reps: 8), kit: kit(.barbell)).weight == 55)
        let machine = kit(.machine, step: 10)
        let ceiling = N(weight: 20, reps: 20)
        // One 10 lb pin from 20 is the stack's first step.
        #expect(Progression.up(ceiling, kit: machine) == N(weight: 30, reps: 20))
        // A wider step than the kit's first is still capped.
        #expect(!Progression.withinCap(from: 45, to: 55, unit: .lb, firstStep: 50))
        var limited = kit(.barbell)
        limited.plates = [45]
        #expect(Progression.up(N(weight: 135, reps: 5), kit: limited).weight == 135)
    }

    @Test func sparseBarFindsAnAchievableStepInsideTheOriginalCap() throws {
        var limited = kit(.barbell)
        limited.plates = [45, 25, 10, 5]
        let n = N(weight: 135, reps: 8)
        let plan = try #require(Progression.plan(kit: limited, targetReps: 8, count: 1, last: [n], readiness: nil))
        #if BRUUT_TEST_SPARSE
        #expect(plan.sets == [N(weight: 145, reps: 8)])
        #expect(plan.reason == "Up 10 lb: all sets hit last time")
        #else
        #expect(plan.sets == [N(weight: 135, reps: 9)])
        #endif
        #expect(Progression.down(n, kit: limited) == N(weight: 125, reps: 8))
        let small = N(weight: 95, reps: 19)
        let capped = N(weight: 95, reps: 20)
        #expect(Progression.up(small, kit: limited) == capped)
        #expect(Progression.up(capped, kit: limited) == capped)
        let held = try #require(Progression.plan(kit: limited, targetReps: 8, count: 1, last: [n],
                                                 readiness: nil, qualified: false))
        #expect(held.sets == [n])
    }

    @Test func sparseKiloBarChecksStoredAndShownLimits() {
        let limited = Progression.Kit(equipment: .barbell, step: 6, rack: .standardKg, bells: [],
                                      unit: .kg, kiloStep: 2.5, barPounds: 44, plates: [20, 10, 5, 2.5])
        let n = N(weight: Units.pounds(60, .kg), reps: 8)
        #if BRUUT_TEST_SPARSE
        #expect(Progression.up(n, kit: limited) == N(weight: Units.pounds(65, .kg), reps: 8))
        #else
        #expect(Progression.up(n, kit: limited) == N(weight: n.weight, reps: 9))
        #endif
        #expect(Progression.down(n, kit: limited) == N(weight: Units.pounds(55, .kg), reps: 8))
        let small = N(weight: Units.pounds(45, .kg), reps: 8)
        #expect(Progression.up(small, kit: limited) == N(weight: small.weight, reps: 9))
    }

    @Test func prescriptionSurvivesEditsAndArbitraryMissingPositions() throws {
        let lift = newBench()
        let rows = [entry(135, 8), entry(155, 8), entry(175, 8)]
        let request = LiftPrescription(lift: lift, rows: rows, temporary: false)
        let restored = try JSONDecoder().decode(LiftPrescription.self, from: JSONEncoder().encode(request))
        #expect(restored == request)
        #expect(!restored.qualifies([rows[0], rows[2], entry(155, 8)]))
        #expect(restored.qualifies(rows + [entry(95, 1)]))
        var missed = rows
        missed[1].reps = 1
        #expect(!restored.qualifies(missed))
        missed[1].reps = 8
        missed[1].weight = 185
        #expect(!restored.qualifies(missed))
        let report = CompletionReport.make(lifts: [lift], sets: [lift.id: [rows[0], rows[2]]],
                                           prescriptions: [lift.id: restored], kit: { self.kit($0) })
        #expect(report.rows.first?.setsText == "2 of 3 sets")
        #expect(report.next.first?.verdict == "Repeat")
        #expect(report.next.first?.text.contains("2 of 3") == true)
    }

    @Test func normalTargetsSurviveTemporaryWorkAndAShortSet() throws {
        try withLiftHistory { _ in
            let lift = newBench()
            let rows = (0..<lift.sets).map { _ in entry(135, lift.reps) }
            var saved = logged(lift.name, Date.now.addingTimeInterval(-120), 0, 135, 1)
            saved.prescription = LiftPrescription(lift: lift, rows: rows, temporary: false)
            saved.qualified = false
            var light = logged(lift.name, .now, 0, 100, lift.reps)
            light.prescription = LiftPrescription(lift: lift, rows: [entry(100, lift.reps)], temporary: true)
            LiftHistory.add([saved, light])
            let plan = try #require(WorkoutSession.planned(lift, readiness: nil).plan)
            #expect(plan.choice == .repeatLast)
            #expect(plan.sets.allSatisfy { $0.weight == 135 && $0.reps == lift.reps })
            #expect(LiftHistory.lastWorkout(for: lift.name).first?.weight == 100)
        }
    }

    @Test func routineEditKeepsTheNewSchemeEvenWithTheSameSetCount() throws {
        try withLiftHistory { _ in
            let exercise = try #require(ExerciseLibrary.named("Bench Press"))
            let original = Lift.planned(exercise, scheme: "3 × 5", weight: 135)
            var row = logged(original.name, .now, 0, 135, 5)
            row.prescription = LiftPrescription(lift: original, rows: (0..<3).map { _ in entry(135, 5) },
                                                temporary: false)
            row.qualified = true
            LiftHistory.add([row])
            var edited = original.saved
            edited.reps = 10
            let next = WorkoutSession.planned(Lift(saved: edited), readiness: nil)
            #expect(next.plan?.choice == .repeatLast)
            #expect(next.sets.count == 3)
            #expect(next.sets.allSatisfy { $0.reps == 10 && $0.weight == 135 })
            edited.today = 95
            #expect(WorkoutSession.planned(Lift(saved: edited), readiness: nil).sets.allSatisfy { $0.weight == 95 })
        }
    }

    @Test func sameNameRoutinesAndDuplicateSlotsKeepSeparateProgress() throws {
        try withLiftHistory { _ in
            let original = newBench()
            let a = SavedPlan(name: "Upper", lifts: [original.saved, original.saved])
            let b = SavedPlan(name: "Upper", lifts: [original.saved])
            let restored = try JSONDecoder().decode(SavedPlan.self, from: JSONEncoder().encode(a))
            let first = a.liftList[0]
            #expect(first.id == restored.liftList[0].id)
            #expect(first.id != a.liftList[1].id)
            #expect(first.id != b.liftList[0].id)
            var row = logged(first.name, .now, 0, 135, first.reps)
            // An earned rep at the same load must survive a round trip.
            let targets = (0..<first.sets).map { _ in entry(135, first.reps + 1) }
            row.prescription = LiftPrescription(lift: first, rows: targets, temporary: false)
            row.qualified = true
            LiftHistory.add([row])
            #expect(WorkoutSession.pastSets(for: restored.liftList[0], demoFallback: false).first?.reps == first.reps + 1)
            #expect(LiftHistory.routineBaseline(for: a.liftList[1]) == nil)
            #expect(LiftHistory.routineBaseline(for: b.liftList[0]) == nil)
            let next = WorkoutSession.planned(b.liftList[0], readiness: nil)
            #expect(next.plan?.choice == .repeatLast)
            #expect(next.sets.allSatisfy { $0.reps == original.reps && $0.weight == original.today })
        }
    }

    @Test func legacyHistoryDecodesWithoutEarningAnIncrease() throws {
        let old = #"{"lift":"Bench Press","date":800000000,"position":0,"weight":135,"reps":6,"record":false}"#
        let row = try JSONDecoder().decode(LoggedSet.self, from: Data(old.utf8))
        #expect(row.prescription == nil)
        #expect(!row.eligibleForEstimate)
    }

    // MARK: Warm-ups

    @Test func dumbbellWarmupsArePairsYouOwn() {
        // Half and three quarters of 45 are about 23 and 34: the 25s, and
        // the 35s, or the 30s when the rack has no 35s.
        let full = DumbbellRack(slots: DumbbellRack.line(5, 50, every: 5))
        let gap = DumbbellRack(slots: DumbbellRack.line(5, 50, every: 5), missing: [350])
        let withAll = SmartSets.warmups(working: 45, reps: 10, kind: .dumbbellOrMachine, rack: full)
        let withGap = SmartSets.warmups(working: 45, reps: 10, kind: .dumbbellOrMachine, rack: gap)
        #expect(withAll.map(\.weight) == [25, 35])
        #expect(withGap.map(\.weight) == [25, 30])
        // Never the working pair or heavier, never the same pair twice.
        let light = SmartSets.warmups(working: 10, reps: 12, kind: .dumbbellOrMachine, rack: full)
        #expect(light.map(\.weight) == [5])
    }

    // MARK: Carry-forward

    @Test func aChangeCarriesIntoLaterOpenSetsThatHeldTheSameNumber() {
        var list = (0..<5).map { _ in SetEntry(weight: 70, reps: 10, prevWeight: 70, prevReps: 10) }
        list[2].done = true          // logged: left alone
        list[3].edited = true        // typed into: left alone
        list[4].weight = 65          // a different number: left alone
        #expect(WorkoutSession.followers(after: 0, in: list, field: .weight) == [1])
        // Reps were all 10 apart from the logged and typed-into sets.
        #expect(WorkoutSession.followers(after: 0, in: list, field: .reps) == [1, 4])
        // Nothing before the set carries.
        #expect(WorkoutSession.followers(after: 1, in: list, field: .weight).isEmpty)
    }
}
#endif
