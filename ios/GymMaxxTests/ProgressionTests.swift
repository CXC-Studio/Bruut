#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Where a lift's sets start: double progression from last time, kit-aware,
/// eased by readiness, and never flattening a program's ramp. Pure: no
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

    @Test func aShortSetRepeatsLastTime() throws {
        let last = [N(weight: 225, reps: 6), N(weight: 225, reps: 6), N(weight: 225, reps: 5), N(weight: 225, reps: 5)]
        let plan = try #require(Progression.plan(kit: kit(.barbell), targetReps: 6, count: 4, last: last, readiness: nil))
        #expect(plan.sets == last)
        #expect(plan.choice == .repeatLast)
        #expect(plan.reason == "Same as last time until every set hits 6")
    }

    @Test func eachSetMovesFromItsOwnLastValue() throws {
        // A ramp from last time stays a ramp; a fourth set copies the last one.
        let last = [N(weight: 135, reps: 8), N(weight: 155, reps: 8), N(weight: 175, reps: 8)]
        let plan = try #require(Progression.plan(kit: kit(.barbell), targetReps: 8, count: 4, last: last, readiness: nil))
        #expect(plan.sets.map(\.weight) == [140, 160, 180, 180])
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

    @Test func lightDumbbellsAddARepWhenTheNextPairIsABigJump() throws {
        // 20 to 25 is 25%: one more rep at 20 instead.
        let last = [N(weight: 20, reps: 12), N(weight: 20, reps: 12)]
        let plan = try #require(Progression.plan(kit: kit(.dumbbell), targetReps: 12, count: 2, last: last, readiness: nil))
        #expect(plan.sets == [N(weight: 20, reps: 13), N(weight: 20, reps: 13)])
        #expect(plan.reason == "One more rep: the next pair is a big jump")
    }

    @Test func dumbbellsNeverGoPastYourHeaviestPair() throws {
        let rack = fixed50
        let hit = [N(weight: 50, reps: 10)]
        let up = try #require(Progression.plan(kit: kit(.dumbbell, rack: rack), targetReps: 10, count: 2, last: hit, readiness: nil))
        #expect(up.sets == [N(weight: 50, reps: 11), N(weight: 50, reps: 11)])
        #expect(up.reason == "One more rep: that's your heaviest pair")

        // Last time on a heavier pair than the rack has now: the heaviest you own.
        let over = [N(weight: 60, reps: 8)]
        let same = try #require(Progression.plan(kit: kit(.dumbbell, rack: rack), targetReps: 10, count: 1, last: over, readiness: nil))
        #expect(same.sets == [N(weight: 50, reps: 8)])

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
        #expect(repeated.sets == [N(weight: 30, reps: 8)])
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
        #expect(plan.sets == last)
    }

    @Test func readinessHoldMatchesLastTime() throws {
        let last = [N(weight: 225, reps: 6)]
        let plan = try #require(Progression.plan(kit: kit(.barbell), targetReps: 6, count: 1, last: last, readiness: .hold))
        #expect(plan.sets == last)
        #expect(plan.choice == .repeatLast)
        #expect(plan.reason == "Same as last time: readiness is Hold")
    }

    @Test func readinessBackOffGoesLighterForTheKit() throws {
        let bar = try #require(Progression.plan(kit: kit(.barbell), targetReps: 6, count: 1,
                                                last: [N(weight: 225, reps: 6)], readiness: .backOff))
        #expect(bar.sets == [N(weight: 215, reps: 6)])
        #expect(bar.choice == .lighter)
        #expect(bar.reason == "Down 10 lb: readiness says back off")

        let bells = try #require(Progression.plan(kit: kit(.dumbbell), targetReps: 10, count: 1,
                                                  last: [N(weight: 70, reps: 10)], readiness: .backOff))
        #expect(bells.sets == [N(weight: 65, reps: 10)])

        let body = try #require(Progression.plan(kit: kit(.bodyweight, step: 0), targetReps: 10, count: 1,
                                                 last: [N(weight: 0, reps: 10)], readiness: .backOff))
        #expect(body.sets == [N(weight: 0, reps: 8)])
    }

    @Test func readyAndNoReadinessProgressTheSame() throws {
        let last = [N(weight: 100, reps: 5)]
        let ready = try #require(Progression.plan(kit: kit(.barbell), targetReps: 5, count: 1, last: last, readiness: .ready))
        let none = try #require(Progression.plan(kit: kit(.barbell), targetReps: 5, count: 1, last: last, readiness: nil))
        #expect(ready.sets == none.sets)
        #expect(ready.sets == [N(weight: 105, reps: 5)])
    }

    @Test func assistedProgressesWithLessHelp() throws {
        let last = [N(weight: 40, reps: 8)]
        let up = try #require(Progression.plan(kit: kit(.assisted), targetReps: 8, count: 1, last: last, readiness: nil))
        #expect(up.sets == [N(weight: 35, reps: 8)])
        #expect(up.reason == "5 lb less assist: all sets hit last time")
        let easier = try #require(Progression.plan(kit: kit(.assisted), targetReps: 8, count: 1, last: last, readiness: .backOff))
        #expect(easier.sets == [N(weight: 45, reps: 8)])
    }

    @Test func kettlebellsMoveToARealBell() throws {
        let last = [N(weight: 26, reps: 10)]
        let plan = try #require(Progression.plan(kit: kit(.kettlebell), targetReps: 10, count: 1, last: last, readiness: nil))
        #expect(plan.sets == [N(weight: 35, reps: 10)])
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
