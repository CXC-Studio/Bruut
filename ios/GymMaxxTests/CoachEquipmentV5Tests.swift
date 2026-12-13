#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

@MainActor
@Suite("Equipment changes and program evidence")
struct CoachEquipmentV5Tests {
    private var stack: Progression.Kit {
        Progression.Kit(equipment: .cable, step: 10, rack: .standard, bells: [])
    }

    @Test func aGridChangeSuppressesTheOldStep() throws {
        let old = Progression.Numbers(weight: 45, reps: 8)
        let supported = Progression.Numbers(weight: 40, reps: 8)
        for hit in [false, true] {
            let plan = try #require(Progression.plan(kit: stack, targetReps: 8, count: 1,
                                                      last: [old], readiness: nil, qualified: hit))
            #expect(plan.sets == [supported])
        }
        #expect(Progression.startIfUnavailable([old], kit: stack)?.sets == [supported])
        #expect(Progression.startIfUnavailable([supported], kit: stack) == nil)
        let minimum = Progression.Numbers(weight: 10, reps: 8)
        #expect(Progression.down(minimum, kit: stack) == minimum)
        let low = Progression.Numbers(weight: 5, reps: 8)
        let held = try #require(Progression.plan(kit: stack, targetReps: 8, count: 1,
                                                 last: [low], readiness: nil, qualified: true))
        #expect(held.choice == .repeatLast)
        #expect(held.sets == [low])
    }

    @Test func oneBoundedSolutionCanReplaceAnUnavailableOne() {
        let exact = PlateStack.fewest(for: 145, bar: 45, owned: [25, 10], pairs: [25: 1, 10: 5])
        let pairs: [Double] = [10, 10, 10, 10, 10]
        #expect(exact.perSide == pairs)
        #expect(exact.total == 145)
        let below = PlateStack.fewest(for: 147, bar: 45, owned: [45, 25])
        #expect(below.total == 145)
        #expect(Plates.perSide(40, bar: 45).left > 0)
        #expect(SmartSets.fewestPlates(perSide: 2.5, plates: [0]) == nil)
    }

    @Test func warmupsUseTheSelectedBar() {
        let sets = SmartSets.warmups(working: 223, reps: 5, kind: .rackBarbell, bar: 33)
        #expect(sets.count > 1)
        for set in sets {
            #expect(set.weight >= 33)
            #expect((set.weight - 33) % 5 == 0)
        }
    }

    @Test func anEditedDayCannotReuseAShorterHit() throws {
        let slot = ProgramSlot(lift: "Back Squat", sets: 3, scheme: .fixed(reps: 5), rest: 180)
        let plan = ProgramPlan(days: [ProgramDay(name: "A", slots: [slot])])
        var run = ProgramProgress(program: "novice", perWeek: 3, started: .distantPast)
        run.memory[slot.key(slot.lift)] = SlotMemory(weight: 135, reps: [5, 5], hit: true, planned: 2)
        var inputs = ProgramEngine.Inputs.fresh
        inputs.configuredBar = 45
        let day = try #require(ProgramEngine.day(plan, run: run, inputs: inputs))
        #expect(day.items.first?.top == 135)
        #expect(day.items.first?.sets.count == 3)
    }

    @Test func malformedTargetsCannotEarnCredit() {
        let done = [DoneSet(position: 0, weight: 100, reps: 5)]
        var request = Prescribed(slot: 0, key: "x", kind: .linear,
                                 weight: 315, reps: [5], weights: [100])
        #expect(ProgramRules.remember(request, done: done, before: nil) == nil)
        request.weight = 100
        request.reps = [0]
        #expect(ProgramRules.remember(request, done: done, before: nil) == nil)
    }
}
#endif
