#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

@MainActor
@Suite("Program loading marks and machine identity")
struct ProgramLoadV51Tests {
    private func next(_ old: Int, from source: WeightUnit?, to unit: WeightUnit, scheme: ProgramScheme) -> Prescribed? {
        let slot = ProgramSlot(lift: "Bench Press", sets: 3, scheme: scheme, rest: 120, inc: 5)
        let plan = ProgramPlan(days: [ProgramDay(name: "A", slots: [slot])])
        var run = ProgramProgress(program: "novice", perWeek: 3, started: .distantPast)
        run.foundations = true
        run.memory[slot.key(slot.lift)] = SlotMemory(weight: old, reps: [12, 12, 12], hit: true,
                                                     planned: 3, loadUnit: source, scoredAt: .now)
        var inputs = ProgramEngine.Inputs.fresh
        inputs.unit = unit
        inputs.configuredBar = unit == .kg ? 44 : 45
        return ProgramEngine.day(plan, run: run, inputs: inputs)?.open.slots.first
    }

    @Test func actualLoadingMarksDetermineTheLimit() {
        let schemes: [ProgramScheme] = [.range(low: 8, high: 12), .fixed(reps: 5), .tier(1), .week(.record)]
        for scheme in schemes {
            #expect(next(50, from: .kg, to: .lb, scheme: scheme)?.weight == 50)
            #expect(next(50, from: .lb, to: .lb, scheme: scheme)?.weight == 55)
            #expect(next(55, from: .kg, to: .kg, scheme: scheme)?.weight == 61)
            // 22.5 to 25 kg is one 2.5 kg bar step: over 10%, allowed (build 19).
            #expect(next(50, from: .kg, to: .kg, scheme: scheme)?.weight == 55)
            #expect(next(100, from: nil, to: .lb, scheme: scheme)?.reviewLoad == true)
            #expect(next(100, from: nil, to: .lb, scheme: scheme)?.weight == 100)
        }
        #expect(Progression.withinCap(from: 55, to: 61, unit: .kg))
        #expect(!Progression.withinCap(from: 55, to: 61, unit: .lb))
        #expect(!Progression.withinCap(from: 50, to: 55, unit: .kg))
        #expect(Progression.withinCap(from: 50, to: 55, unit: .kg, firstStep: 55))
        #expect(!Progression.withinCap(from: 50, to: 61, unit: .kg, firstStep: 55))
    }

    @Test func onlyAnAssignedStationOwnsItsHistory() throws {
        let slot = ProgramSlot(lift: "Cable Fly", sets: 3, scheme: .range(low: 8, high: 12), rest: 90)
        let plan = ProgramPlan(days: [ProgramDay(name: "A", slots: [slot])])
        var run = ProgramProgress(program: "novice", perWeek: 3, started: .distantPast)
        run.foundations = true
        var inputs = ProgramEngine.Inputs.fresh
        inputs.stationID = { _, _ in nil }
        let unknown = try #require(ProgramEngine.day(plan, run: run, inputs: inputs)?.open.slots.first)
        let done = unknown.reps.indices.map { DoneSet(position: $0, weight: unknown.weight, reps: 12) }
        #expect(ProgramRules.remember(unknown, done: done, before: nil) == nil)
        let a = UUID(), b = UUID()
        inputs.stationID = { _, _ in a }
        let assigned = try #require(ProgramEngine.day(plan, run: run, inputs: inputs)?.open.slots.first)
        run.memory[assigned.key] = SlotMemory(weight: 100, reps: [12, 12, 12], hit: true, planned: 3,
                                              loadUnit: .lb, stationID: a, scoredAt: inputs.now)
        #expect(ProgramEngine.day(plan, run: run, inputs: inputs)?.open.slots.first?.weight == 105)
        inputs.stationID = { _, _ in b }
        #expect(ProgramEngine.day(plan, run: run, inputs: inputs)?.open.slots.first?.weight == unknown.weight)
        inputs.stationID = { _, _ in a }
        #expect(ProgramEngine.day(plan, run: run, inputs: inputs)?.open.slots.first?.weight == 105)
    }
}
#endif
