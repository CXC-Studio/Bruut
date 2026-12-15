#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// The program engine: every program's first workout is real, the weeks
/// count and wrap, switching programs never touches the log, the dumbbell
/// programs keep to dumbbells, body weight and a bench, and the
/// progression rules do their sums.
@MainActor
@Suite("Program engine", .serialized)
struct ProgramEngineTests {
    private let kits: [ProgramKit] = [.gym, .dumbbellsOnly, .dumbbellsAndBench]
    private let dumbbellIDs: [String] = ["dbFull", "dbUL", "dbPPL"]

    /// Pairs 10 to 60 every 5, then 70 and 80: a gap at the top, like a real rack.
    private let rack = DumbbellRack(slots: [100, 150, 200, 250, 300, 350, 400, 450, 500, 550, 600, 700, 800])

    private func program(_ id: String) throws -> TrainingProgram {
        try #require(TrainingProgram.all.first { $0.id == id })
    }

    private func plan(_ id: String) throws -> ProgramPlan {
        try #require(ProgramCatalog.plan(id))
    }

    private func inputs(_ kit: ProgramKit, readiness: ProgramMath.Readiness = .green) -> ProgramEngine.Inputs {
        ProgramEngine.Inputs(kit: kit, readiness: readiness, estimate: { _ in nil }, rack: rack,
                             stack: { $0 == .machine ? 10 : 5 })
    }

    private func fresh(_ p: TrainingProgram, perWeek: Int? = nil, done: Int = 0) -> ProgramProgress {
        var run = ProgramProgress(program: p.id, perWeek: perWeek ?? p.days.lowerBound, started: TestDay.one)
        run.done = done
        return run
    }

    @discardableResult
    private func finishDay(_ program: TrainingProgram) -> Bool {
        ProgramRun.defaults.set(program.name, forKey: ProgramRun.selectionKey)
        guard let plan = ProgramCatalog.plan(program.id),
              let day = ProgramEngine.day(plan, run: ProgramRun.run(for: program), inputs: .fresh),
              ProgramRun.open(program, day: day.open) != nil else { return false }
        return ProgramRun.finish(program, done: [:])
    }

    @Test func duplicateAndStaleFinishesDoNotAdvance() throws {
        try withProgramRun { _ in
            let p = try program("meso")
            ProgramRun.start(p)
            finishDay(p)
            ProgramRun.finish(p, done: [:])
            #expect(ProgramRun.saved?.done == 1)
            ProgramRun.open(p, day: OpenDay(session: 0, slots: []))
            ProgramRun.finish(p, done: [:])
            #expect(ProgramRun.saved?.done == 1)
        }
    }

    @Test func newFoundationsUsesTwoSetsAndKeepsLegacyPlans() throws {
        let p = try program("novice")
        #expect(TrainingProgram.named("Novice 5×5")?.id == p.id)
        let plan = try plan(p.id)
        let run = fresh(p)
        #expect(ProgramEngine.slots(plan, run: run)?.day.slots.map(\.sets) == [2, 2, 2])
        let old = #"{"program":"novice","done":1,"perWeek":3,"started":800000000,"memory":{},"edits":{}}"#
        let legacy = try JSONDecoder().decode(ProgramProgress.self, from: Data(old.utf8))
        #expect(ProgramEngine.slots(plan, run: legacy)?.day.slots.map(\.sets) == [5, 5, 1])
    }

    @Test func legacyHitWithAllHighSetsHoldsUntilComparableWork() throws {
        let text = #"{"weight":50,"reps":[12,12,12],"hit":true,"planned":3,"misses":0,"stage":0}"#
        let old = try JSONDecoder().decode(SlotMemory.self, from: Data(text.utf8))
        #expect(old.scoreVersion == nil)
        #expect(ProgramRules.linear(old, inc: 5, limit: 3) == 50)
        let p = try program("dbFull")
        let plan = try plan(p.id)
        var run = fresh(p)
        run.memory["range 8-12|Goblet Squat"] = old
        let kit = inputs(.dumbbellsOnly)
        let day = try #require(ProgramEngine.day(plan, run: run, inputs: kit))
        let asked = try #require(day.open.slots.first)
        #expect(asked.weight == 50)
        #expect(asked.reps == [8, 8, 8])
        let full = (0..<3).map { DoneSet(position: $0, weight: 50, reps: 12) }
        run.memory[asked.key] = ProgramRules.remember(asked, done: full, before: old)
        #expect(ProgramEngine.day(plan, run: run, inputs: kit)?.open.slots.first?.weight == 55)
    }

    @Test func temporaryUnitChangeNeedsAnExplicitFreshBaseline() throws {
        try withDefaults([HomeKit.gymKey: 0, Units.key: WeightUnit.kg.rawValue,
                          Loading.barKgKey: 20, Loading.platesKgKey: nil]) {
            try withTrainingLog { _ in
                try withProgramRun { defaults in
                    let p = try program("novice")
                    defaults.set(p.name, forKey: ProgramRun.selectionKey)
                    let slot = ProgramSlot(lift: "Bench Press", sets: 2, scheme: .fixed(reps: 5), rest: 120)
                    let key = slot.key(slot.lift)
                    var run = fresh(p, perWeek: 2)
                    run.edits["0"] = ProgramDay(name: "A", slots: [slot])
                    run.memory[key] = SlotMemory(weight: 100, reps: [], hit: false, planned: 2, loadUnit: .lb)
                    ProgramRun.save(run)
                    let kit = ProgramEngine.Inputs.live(readiness: .green, comeback: 0)
                    let choice = try #require(ProgramEngine.weightChoices(p, run: run, inputs: kit).first)
                    let lower = Units.pounds(45, .kg)
                    #expect(choice.prescription.eased && choice.options == [lower])
                    #expect(ProgramRun.saved == run)
                    var returning = kit
                    returning.comeback = 100
                    #expect(!ProgramRun.setWorkingWeight(lower, for: choice, program: p, inputs: returning))
                    #expect(ProgramRun.setWorkingWeight(lower, for: choice, program: p, inputs: kit))
                    let score = try #require(ProgramRun.saved?.memory[key])
                    #expect(score.weight == lower && score.loadUnit == .kg)
                    #expect(!score.hit && score.reps.isEmpty && score.misses == 0)
                    #expect(!ProgramRun.setWorkingWeight(lower, for: choice, program: p, inputs: kit))
                }
            }
        }
    }

    @Test func manualCalibrationRequiresAConfirmedCurrentKitOption() throws {
        try withProgramRun { defaults in
            let p = try program("novice")
            defaults.set(p.name, forKey: ProgramRun.selectionKey)
            ProgramRun.start(p, perWeek: 2)
            let kit = inputs(.gym)
            let initial = ProgramRun.run(for: p)
            let choices = ProgramEngine.weightChoices(p, run: initial, inputs: kit)
            let squat = try #require(choices.first)
            #expect(squat.current == 45)
            #expect(squat.options == [50])
            // Build 21 takes a typed weight the kit makes (135 now passes:
            // LogicV21Tests). One the kit can't make, or a typo, still fails.
            let arbitrary = ProgramRun.setWorkingWeight(137, for: squat, program: p, inputs: kit)
            #expect(!arbitrary)
            #expect(!ProgramRun.setWorkingWeight(1005, for: squat, program: p, inputs: kit))
            var changed = kit
            changed.barCanLoad = { $0 != 50 }
            let invalid = ProgramRun.setWorkingWeight(50, for: squat, program: p, inputs: changed)
            #expect(!invalid)
            changed = kit
            changed.comeback = 100
            #expect(ProgramEngine.weightChoices(p, run: initial, inputs: changed).isEmpty)
            let temporary = ProgramRun.setWorkingWeight(50, for: squat, program: p, inputs: changed)
            #expect(!temporary)
            #expect(ProgramRun.saved == initial)
            let saved = ProgramRun.setWorkingWeight(50, for: squat, program: p, inputs: kit)
            #expect(saved)
            let stale = ProgramRun.setWorkingWeight(50, for: squat, program: p, inputs: kit)
            #expect(!stale)
            let run = try #require(ProgramRun.saved)
            #expect(run.memory.count == 1)
            #expect(run.memory[squat.prescription.key]?.hit == false)
            #expect(run.done == 0)
            let plan = try plan(p.id)
            let day = try #require(ProgramEngine.day(plan, run: run, inputs: kit))
            #expect(day.open.slots.map(\.weight) == [50, 45, 45])
            ProgramRun.open(p, day: day.open)
            #expect(ProgramEngine.weightChoices(p, run: ProgramRun.run(for: p), inputs: kit).isEmpty)
            ProgramRun.cancelOpen(p)
            #expect(ProgramRun.saved == run)
            ProgramRun.open(p, day: day.open)
            let done = (0..<2).map { DoneSet(position: $0, weight: 50, reps: 5) }
            ProgramRun.finish(p, done: [0: done])
            let next = ProgramEngine.day(plan, run: ProgramRun.run(for: p), inputs: kit)
            #expect(next?.open.slots.first?.weight == 55)
        }
    }

    // MARK: Foundations split

    @Test func foundationsRedistributesEveryLiftAcrossTwoOrThreeDays() throws {
        let p = try program("novice")
        for n in 2...3 {
            for start in 0..<(n * 3) {
                var run = fresh(p, perWeek: n, done: start)
                let week = ProgramWeekPlan(program: p, run: run, inputs: .fresh)
                #expect(week.total == 12)
                #expect(week.days.map(\.sets) == Array(repeating: 12 / n, count: n))
                var sets: [String: Int] = [:]
                for _ in 0..<n {
                    let day = try #require(ProgramEngine.day(ProgramCatalog.novice, run: run, inputs: .fresh))
                    #expect(day.cursor.dayCount == n)
                    for item in day.items {
                        sets[item.lift.name, default: 0] += item.sets.count
                        #expect(item.sets.allSatisfy { $0.reps == 5 })
                    }
                    run.done += 1
                }
                #expect(sets == ["Back Squat": 4, "Bench Press": 2, "Barbell Row": 2, "Standing OHP": 2, "Deadlift": 2])
            }
        }
    }

    @Test func foundationsDoesNotReshapeSavedTwoSetPlans() throws {
        try withProgramRun { defaults in
            let p = try program("novice")
            let old = #"{"program":"novice","done":1,"perWeek":3,"started":800000000,"memory":{},"edits":{},"foundations":true}"#
            defaults.set(Data(old.utf8), forKey: ProgramRun.key)
            let run = try #require(ProgramRun.saved)
            #expect(run.foundationVolume == nil)
            #expect(ProgramRun.week(for: p) == Array("A-B-A--"))
            let week = ProgramWeekPlan(program: p, run: run, inputs: .fresh)
            #expect(week.total == 18)
            #expect(week.days.map(\.name) == ["Workout B · press", "Workout A · bench", "Workout B · press"])
            #expect(!ProgramRun.changeFoundationSets(run, adding: true))
            ProgramRun.start(try program("dbFull"))
            ProgramRun.choose(p, perWeek: 2)
            #expect(ProgramRun.saved == run)
            ProgramRun.restart(p)
            #expect(ProgramRun.week(for: p) == Array("A-B-C--"))
        }
    }

    private func foundationKit(_ now: Date) -> ProgramEngine.Inputs {
        var kit = ProgramEngine.Inputs.fresh
        kit.now = now
        kit.unit = Units.current
        kit.configuredBar = Loading.barPounds
        kit.barPlates = Loading.plates
        kit.estimate = { _ in 150 }
        return kit
    }

    private func foundationVisit(_ p: TrainingProgram, at date: Date, short: Bool = false) throws {
        let run = try #require(ProgramRun.saved)
        let day = try #require(ProgramEngine.day(ProgramCatalog.novice, run: run, inputs: foundationKit(date)))
        let open = try #require(ProgramRun.open(p, day: day.open, now: date))
        let pending = try #require(ProgramRun.saved)
        #expect(!ProgramRun.changeFoundationSets(pending, adding: true, now: date))
        #expect(!ProgramRun.changeFoundationSets(pending, adding: false, now: date))
        var rows: [Int: [DoneSet]] = [:]
        for slot in open.slots {
            let count = short ? 1 : slot.reps.count
            rows[slot.slot] = (0..<count).map { DoneSet(position: $0, weight: slot.weight, reps: 5) }
        }
        #expect(ProgramRun.finish(p, done: rows))
        #expect(ProgramRun.saved?.done == run.done + 1)
        #expect(ProgramRun.saved?.foundationVolume == run.foundationVolume)
    }

    @Test func foundationsSetChangesNeedNewWorkAndNeverStackLoad() throws {
        try withProgramRun { defaults in
            let p = try program("novice")
            defaults.set(p.name, forKey: ProgramRun.selectionKey)
            for n in 2...3 {
                var now = TestDay.one
                ProgramRun.start(p, perWeek: n, now: now)
                for (index, lift) in ["Bench Press", "Barbell Row", "Standing OHP"].enumerated() {
                    let start = try #require(ProgramRun.saved)
                    let since = start.foundationVolume?.changedAt ?? start.started
                    let earliest = try #require(TrainingLog.calendar.date(byAdding: .day, value: 7, to: since))
                    for _ in 0..<n {
                        try foundationVisit(p, at: now)
                    }
                    let before = try #require(ProgramRun.saved)
                    #expect(!ProgramRun.changeFoundationSets(before, adding: true, now: earliest.addingTimeInterval(-1)))
                    now = earliest
                    #expect(ProgramRun.changeFoundationSets(before, adding: true, now: now))
                    #expect(!ProgramRun.changeFoundationSets(before, adding: true, now: now))
                    let updated = try #require(ProgramRun.saved)
                    #expect(!ProgramRun.changeFoundationSets(updated, adding: true, now: now))
                    #expect(updated.memory == before.memory)
                    #expect(updated.done == before.done)
                    let week = ProgramWeekPlan(program: p, run: updated, inputs: foundationKit(now))
                    #expect(week.total == 13 + index)
                    var cursor = updated
                    var matches = 0
                    for _ in 0..<n {
                        let day = try #require(ProgramEngine.day(ProgramCatalog.novice, run: cursor, inputs: foundationKit(now)))
                        for item in day.items where item.lift.name == lift {
                            matches += 1
                            #expect(item.sets.count == 3)
                            #expect(item.top == before.memory["fixed 5|" + lift]?.weight)
                        }
                        cursor.done += 1
                    }
                    #expect(matches == 1)
                    now = now.addingTimeInterval(86_400)
                }
                for _ in 0..<n {
                    try foundationVisit(p, at: now)
                    now = now.addingTimeInterval(86_400)
                }
                now = now.addingTimeInterval(7 * 86_400)
                let full = try #require(ProgramRun.saved)
                #expect(!ProgramRun.changeFoundationSets(full, adding: true, now: now))
                for _ in 0..<3 {
                    let prior = try #require(ProgramRun.saved)
                    #expect(ProgramRun.changeFoundationSets(prior, adding: false, now: now))
                }
                let base = try #require(ProgramRun.saved)
                #expect(!ProgramRun.changeFoundationSets(base, adding: false, now: now))
                #expect(!ProgramRun.changeFoundationSets(base, adding: true, now: now))
                #expect(ProgramWeekPlan(program: p, run: base, inputs: .fresh).total == 12)
            }
        }
    }

    @Test func foundationsShortWorkoutsDoNotScoreAndEditsStayInCharge() throws {
        try withProgramRun { defaults in
            let p = try program("novice")
            defaults.set(p.name, forKey: ProgramRun.selectionKey)
            ProgramRun.start(p, perWeek: 2, now: TestDay.one)
            try foundationVisit(p, at: TestDay.one, short: true)
            try foundationVisit(p, at: TestDay.two, short: true)
            let short = try #require(ProgramRun.saved)
            #expect(short.memory.values.allSatisfy { !$0.hit && $0.misses == 0 })
            #expect(!ProgramRun.changeFoundationSets(short, adding: true, now: TestDay.two))
            try foundationVisit(p, at: TestDay.two)
            try foundationVisit(p, at: TestDay.three)
            var earned = try #require(ProgramRun.saved)
            let week = TestDay.one.addingTimeInterval(8 * 86_400)
            #expect(ProgramRun.canAddFoundationSet(earned, now: week))
            for value in [Int.min, -1, 4, Int.max] {
                var damaged = earned
                damaged.foundationVolume?.extraSets = value
                let bytes = try JSONEncoder().encode(damaged)
                let restored = try JSONDecoder().decode(ProgramProgress.self, from: bytes)
                #expect(restored.memory == earned.memory)
                #expect(restored.foundationVolume?.validatedExtras == nil)
                #expect(ProgramWeekPlan(program: p, run: restored, inputs: .fresh).total == 12)
                #expect(!ProgramRun.canAddFoundationSet(restored, now: week))
            }
            var future = earned
            future.memory["fixed 5|Bench Press"]?.scoredAt = week.addingTimeInterval(1)
            #expect(!ProgramRun.canAddFoundationSet(future, now: week))
            #expect(!ProgramRun.canAddFoundationSet(earned, now: TestDay.three.addingTimeInterval(15 * 86_400)))
            var changed = earned
            changed.memory["fixed 5|Bench Press"]?.bar = nil
            #expect(!ProgramRun.canAddFoundationSet(changed, now: week))
            earned.edits["0"] = ProgramDay(name: "Short", slots: [ProgramCatalog.novice.days[0].slots[1]])
            ProgramRun.save(earned)
            #expect(!ProgramRun.changeFoundationSets(earned, adding: true, now: week))
            #expect(ProgramEngine.slots(ProgramCatalog.novice, run: earned)?.day == earned.edits["0"])
        }
    }

    // MARK: Program confirmation and evidence

    @Test func programUnreadableStorageAndCounterBoundaries() throws {
        try withProgramRun { defaults in
            let p = try program("novice")
            defaults.set(p.name, forKey: ProgramRun.selectionKey)
            let damaged = Data("{".utf8)
            for key in [ProgramRun.key, ProgramRun.shelfKey] {
                defaults.set(damaged, forKey: key)
                ProgramRun.start(p, perWeek: 2)
                #expect(defaults.data(forKey: key) == damaged)
                #expect(ProgramRun.saved == nil)
                defaults.removeObject(forKey: key)
            }
            let run = fresh(p, done: Int.max)
            ProgramRun.save(run)
            #expect(ProgramRun.saved == run)
            #expect(ProgramEngine.ahead(p, by: 1) == nil)
            #expect(ProgramWeekPlan(program: p, run: run, inputs: .fresh).days.isEmpty)
        }
    }

    @Test func finishingOpenDayPreservesAnUnreadableShelf() throws {
        try withProgramRun { defaults in
            let p = try program("novice")
            defaults.set(p.name, forKey: ProgramRun.selectionKey)
            ProgramRun.start(p, perWeek: 2, now: TestDay.one)
            let run = try #require(ProgramRun.saved)
            let day = try #require(ProgramEngine.day(ProgramCatalog.novice, run: run, inputs: .fresh))
            _ = try #require(ProgramRun.open(p, day: day.open))
            let damaged = Data("{".utf8)
            defaults.set(damaged, forKey: ProgramRun.shelfKey)
            #expect(ProgramRun.finish(p, done: [:]))
            #expect(ProgramRun.saved?.done == 1)
            #expect(ProgramRun.saved?.open == nil)
            #expect(defaults.data(forKey: ProgramRun.shelfKey) == damaged)
            defaults.removeObject(forKey: ProgramRun.shelfKey)
            ProgramRun.finish(p, done: [:])
            #expect(ProgramRun.saved?.done == 1)
        }
    }

    @Test func programStartRechecksTargetsAndAges() throws {
        try withProgramRun { defaults in
            let p = try program("novice")
            defaults.set(p.name, forKey: ProgramRun.selectionKey)
            ProgramRun.start(p, perWeek: 2, now: TestDay.one)
            try foundationVisit(p, at: TestDay.one)
            try foundationVisit(p, at: TestDay.two)
            let run = try #require(ProgramRun.saved)
            let issued = try #require(ProgramEngine.day(ProgramCatalog.novice, run: run, inputs: foundationKit(TestDay.three))?.open)
            var changed = issued
            changed.slots[0].weight += 5
            #expect(ProgramRun.open(p, day: changed, now: TestDay.three) == nil)
            #expect(ProgramRun.open(p, day: OpenDay(session: run.done, slots: [])) == nil)
            let aged = TestDay.three.addingTimeInterval(14 * 86_400)
            #expect(ProgramRun.open(p, day: issued, now: aged) == nil)
            #expect(ProgramRun.saved == run)
            #expect(ProgramRun.open(p, day: issued, now: TestDay.three) != nil)
        }
    }

    @Test func programSelectionAndRestartInvalidatePendingChanges() throws {
        try withProgramRun { defaults in
            let p = try program("novice")
            let other = try program("dbFull")
            defaults.set(p.name, forKey: ProgramRun.selectionKey)
            let now = TestDay.one.addingTimeInterval(8 * 86_400)
            ProgramRun.start(p, perWeek: 2, now: TestDay.one)
            try foundationVisit(p, at: TestDay.one)
            try foundationVisit(p, at: TestDay.two)
            let earned = try #require(ProgramRun.saved)
            let kit = foundationKit(now)
            let open = try #require(ProgramEngine.day(ProgramCatalog.novice, run: earned, inputs: kit)?.open)
            let choice = try #require(ProgramEngine.weightChoices(p, run: earned, inputs: kit).first)
            let step = try #require(choice.options.first)
            for selection in ["", other.name] {
                defaults.set(selection, forKey: ProgramRun.selectionKey)
                #expect(!ProgramRun.changeFoundationSets(earned, adding: true, now: now))
                #expect(!ProgramRun.setWorkingWeight(step, for: choice, program: p, inputs: kit))
                #expect(ProgramRun.saved == earned)
            }
            defaults.set(p.name, forKey: ProgramRun.selectionKey)
            #expect(ProgramRun.changeFoundationSets(earned, adding: true, now: now))
            #expect(ProgramRun.open(p, day: open, now: now) == nil)
            #expect(!ProgramRun.setWorkingWeight(step, for: choice, program: p, inputs: kit))
            ProgramRun.restart(p, now: now)
            let first = try #require(ProgramRun.saved)
            let initial = try #require(ProgramEngine.weightChoices(p, run: first, inputs: kit).first)
            let weight = try #require(initial.options.first)
            ProgramRun.restart(p, now: now.addingTimeInterval(1))
            #expect(!ProgramRun.setWorkingWeight(weight, for: initial, program: p, inputs: kit))
            let latest = try #require(ProgramRun.saved)
            let valid = try #require(ProgramEngine.weightChoices(p, run: latest, inputs: kit).first)
            #expect(ProgramRun.setWorkingWeight(weight, for: valid, program: p, inputs: kit))
        }
    }

    @Test func programRestoredSlotCannotCreditTwoLifts() throws {
        try withProgramRun { _ in
            let p = try program("novice")
            var run = fresh(p, perWeek: 2)
            let day = try #require(ProgramEngine.day(ProgramCatalog.novice, run: run, inputs: foundationKit(TestDay.one)))
            var open = day.open
            open.startID = UUID()
            open.startedAt = TestDay.one
            open.slots[1].slot = open.slots[0].slot
            run.open = open
            let data = try JSONEncoder().encode(run)
            ProgramRun.save(try JSONDecoder().decode(ProgramProgress.self, from: data))
            var rows: [Int: [DoneSet]] = [:]
            for i in [0, 2] {
                let asked = open.slots[i]
                rows[i] = asked.reps.indices.map { DoneSet(position: $0, weight: asked.weight, reps: 5) }
            }
            #expect(ProgramRun.finish(p, done: rows))
            let result = try #require(ProgramRun.saved)
            #expect(result.done == 1)
            #expect(result.memory[open.slots[0].key] == nil)
            #expect(result.memory[open.slots[1].key] == nil)
            #expect(result.memory[open.slots[2].key]?.hit == true)
        }
    }

    @Test func programHighRepHistoryCanLimitAStarterWithoutSupplyingAMax() throws {
        let bench = try #require(ExerciseLibrary.named("Bench Press"))
        var kit = ProgramEngine.Inputs.fresh
        kit.configuredBar = 45
        kit.returnCeiling = { _ in 35 }
        #expect(ProgramEngine.start(bench, reps: 9, kit) == 0)
        let run = ProgramProgress(program: "novice", perWeek: 3, started: TestDay.one)
        let first = try #require(ProgramEngine.day(ProgramCatalog.novice, run: run, inputs: kit))
        #expect(first.items.isEmpty)
        #expect(first.note?.contains("Bench Press") == true)
        kit.returnCeiling = { _ in 45 }
        #expect(ProgramEngine.start(bench, reps: 9, kit) == 45)
        kit.returnCeiling = { _ in nil }
        #expect(ProgramEngine.start(bench, reps: 9, kit) == 45)
    }

    // MARK: Every program

    @Test func everyProgramButTheWavesHasDays() {
        for p in TrainingProgram.all {
            if p.kind == .waves {
                #expect(ProgramCatalog.plan(p.id) == nil)
            } else {
                #expect(ProgramCatalog.plan(p.id) != nil, "\(p.name) has no days")
            }
        }
    }

    @Test func everyDayHasARealNameAndLibraryLifts() throws {
        for (id, plan) in ProgramCatalog.plans {
            let names: [String] = plan.days.map(\.name)
            #expect(Set(names).count == names.count, "\(id) repeats a day name")
            for day in plan.days {
                #expect(!day.name.trimmingCharacters(in: .whitespaces).isEmpty)
                #expect(!day.slots.isEmpty)
                for slot in day.slots {
                    #expect(ExerciseLibrary.named(slot.lift) != nil, "\(slot.lift) isn't in the library")
                    if let alt = slot.alt { #expect(ExerciseLibrary.named(alt) != nil, "\(alt) isn't in the library") }
                    if case .ladder(let of, _) = slot.scheme { #expect(ExerciseLibrary.named(of) != nil) }
                    #expect(slot.sets > 0)
                    #expect(slot.rest > 0)
                    if case .range(let low, let high) = slot.scheme { #expect((low > 0) && (low <= high)) }
                }
            }
        }
    }

    /// Every program's first workout, and each of its days, on every kit
    /// it fits: library lifts the kit allows, sets with reps, weights the
    /// kit can make.
    @Test func everyProgramResolvesAValidFirstWorkout() throws {
        for p in TrainingProgram.all where p.kind != .waves {
            let plan = try self.plan(p.id)
            for kit in kits where kit.fits(p) {
                for perWeek in [p.days.lowerBound, p.days.upperBound] {
                    let count = plan.rotation(perWeek: perWeek).count
                    for done in 0..<count {
                        let day = try #require(ProgramEngine.day(plan, run: fresh(p, perWeek: perWeek, done: done),
                                                                 inputs: inputs(kit)))
                        #expect(!day.name.isEmpty)
                        #expect(day.cursor.day == done)
                        if p.kind == .novice && perWeek == 3 {
                            #expect(day.items.count == 2)
                        } else {
                            #expect(day.items.count >= 3, "\(p.name) · \(day.name) has \(day.items.count) lifts")
                        }
                        #expect(day.open.slots.count == day.items.count)
                        #expect(Set(day.items.map(\.lift.id)).count == day.items.count)
                        for item in day.items {
                            let e = try #require(ExerciseLibrary.named(item.lift.name))
                            #expect(kit.allows(e), "\(e.name) on \(p.name)")
                            #expect(!item.sets.isEmpty)
                            #expect(item.sets.allSatisfy { $0.reps > 0 })
                            switch e.equipment {
                            case .bodyweight:
                                #expect(item.sets.allSatisfy { $0.weight == 0 })
                            case .dumbbell:
                                #expect(item.sets.allSatisfy { rack.owns($0.weight) }, "\(e.name) off the rack")
                            default:
                                #expect(item.sets.allSatisfy { $0.weight > 0 }, "\(e.name) has no weight")
                            }
                        }
                    }
                }
            }
        }
    }

    @Test func theWavesStillResolveTheirOwnWay() throws {
        let waves = try program("waves")
        let wave = TodayWorkout.Wave(week: 0, day: 0, trainingMax: 300, readiness: .green, comeback: 0)
        let t = TodayWorkout.resolve(program: waves, kitFits: true, wave: wave, base: { TodayWorkout.baseLift($0) },
                                     planName: "Push Day", plan: [])
        #expect(t.isWaves)
        #expect(!t.ownDays)
        #expect(t.name == "Squat day")
        #expect(t.weekText == "Week 1 of 4")
        #expect(t.open == nil)
    }

    @Test func aProgramDayCarriesItsDayNameAndSupersets() throws {
        let p = try program("dbFull")
        let t = TodayWorkout.resolve(program: p, kitFits: true,
                                     wave: TodayWorkout.Wave(week: 0, day: 0, trainingMax: 0, readiness: .green, comeback: 0),
                                     base: { TodayWorkout.baseLift($0) }, planName: "Push Day", plan: [],
                                     days: { ProgramEngine.day(ProgramCatalog.plan($0.id)!, run: fresh($0),
                                                               inputs: inputs(.dumbbellsOnly)) })
        #expect(t.ownDays)
        #expect(t.editable)
        #expect(t.name == "Full body · A")
        #expect(t.program == "Dumbbell Full Body")
        #expect(t.weekText == "Week 1")
        #expect(t.weeks == nil)
        // Lateral raise and curl, back to back.
        let ids: [String] = t.items.map(\.lift.id)
        let lateral = try #require(ids.first { $0.hasPrefix("db-lateral") })
        let curl = try #require(ids.first { $0.hasPrefix("db-curl") })
        #expect(t.pairs[lateral] == curl)
        #expect(t.pairRest[lateral] == 60)
    }

    // MARK: Weeks

    @Test func aBlockWrapsIntoTheNextBlock() {
        let last = ProgramCursor(done: 19, perWeek: 4, dayCount: 4, weeks: 5)
        #expect(last.day == 3)
        #expect(last.week == 4)
        #expect(last.cycle == 1)
        #expect(last.weekText == "Week 5 of 5")
        let next = ProgramCursor(done: 20, perWeek: 4, dayCount: 4, weeks: 5)
        #expect(next.day == 0)
        #expect(next.week == 0)
        #expect(next.cycle == 2)
        #expect(next.totalWeek == 5)
        #expect(next.weekText == "Week 1 of 5")
    }

    @Test func aProgramWithNoLengthJustCountsWeeks() {
        let c = ProgramCursor(done: 7, perWeek: 3, dayCount: 3, weeks: nil)
        #expect(c.day == 1)
        #expect(c.week == 2)
        #expect(c.weeks == nil)
        #expect(c.cycle == 1)
        #expect(c.weekText == "Week 3")
        // Six days a week of a six-day rotation: a new week each time round.
        let ppl = ProgramCursor(done: 6, perWeek: 6, dayCount: 6, weeks: nil)
        #expect(ppl.day == 0)
        #expect(ppl.week == 1)
    }

    @Test func aShorterWeekTrimsTheRotation() throws {
        let meso = try plan("meso")
        #expect(meso.rotation(perWeek: 4).map(\.name) == ["Upper · A", "Lower · A", "Upper · B", "Lower · B"])
        #expect(meso.rotation(perWeek: 5).count == 5)
        let ppl = try plan("ppl")
        #expect(ppl.rotation(perWeek: 3).count == 6)
    }

    @Test func theBlockClimbsThenGoesLight() throws {
        let p = try program("meso")
        let plan = try self.plan(p.id)
        let first = try #require(ProgramEngine.day(plan, run: fresh(p, perWeek: 4, done: 0), inputs: inputs(.gym)))
        #expect(first.items.first?.sets.count == 2)
        #expect(first.note?.contains("Choose a manageable effort.") == true)
        #expect(!first.deload)
        let hard = try #require(ProgramEngine.day(plan, run: fresh(p, perWeek: 4, done: 12), inputs: inputs(.gym)))
        #expect(hard.cursor.week == 3)
        #expect(hard.items.first?.sets.count == 4)
        #expect(hard.note?.contains("Choose a manageable effort.") == true)
        let light = try #require(ProgramEngine.day(plan, run: fresh(p, perWeek: 4, done: 16), inputs: inputs(.gym)))
        #expect(light.deload)
        #expect(light.items.first?.sets.count == 2)
        #expect(light.note?.contains("Lighter week. Keep sets easy.") == true)
        let allEased: Bool = light.open.slots.allSatisfy { $0.eased }
        #expect(allEased)
        #expect(ProgramEngine.blockSets(5, week: 2, deload: false) == 8)
    }

    @Test func finishingMovesTheRunAndTheStatusSaysWhere() throws {
        try withProgramRun { _ in
            let meso = try program("meso")
            ProgramRun.start(meso, perWeek: 4, now: TestDay.one)
            #expect(ProgramRun.status(meso) == "Week 1 of 5 · next: Upper · A")
            let moved = finishDay(meso)
            #expect(moved)
            #expect(ProgramRun.status(meso) == "Week 1 of 5 · next: Lower · A")
            for _ in 0..<19 { finishDay(meso) }
            let run = try #require(ProgramRun.saved)
            #expect(run.done == 20)
            #expect(ProgramRun.status(meso) == "Block 2 · week 1 of 5 · next: Upper · A")

            let ppl = try program("ppl")
            ProgramRun.start(ppl)
            #expect(ProgramRun.status(ppl) == "Week 1, no fixed length · next: Push · bench")

            let waves = try program("waves")
            let wavesMoved = ProgramRun.finish(waves, done: [:])
            let noneMoved = ProgramRun.finish(nil, done: [:])
            #expect(!wavesMoved)
            #expect(!noneMoved)
            // The waves never touched the run.
            #expect(ProgramRun.saved?.program == "ppl")
            #expect(ProgramRun.saved?.done == 0)
        }
    }

    // MARK: Switching

    @Test func switchingProgramsLeavesTheLogAlone() throws {
        try withLiftHistory { _ in
            try withTrainingLog { _ in
                try withProgramRun { _ in
                    LiftHistory.add([logged("Goblet Squat", TestDay.one, 0, 40, 10),
                                     logged("Goblet Squat", TestDay.one, 1, 40, 9)])
                    TrainingLog.add(WorkoutLog(date: TestDay.one, volume: 780, records: [], sleep: nil, topSet: nil))
                    let sets: [LoggedSet] = LiftHistory.all
                    let logs: [WorkoutLog] = TrainingLog.logs
                    let plan: Data? = UserDefaults.standard.data(forKey: TodayPlan.key)
                    #expect(sets.count == 2)
                    #expect(logs.count == 1)

                    let full = try program("dbFull")
                    ProgramRun.start(full)
                    let fullPlan = try self.plan(full.id)
                    let day = try #require(ProgramEngine.day(fullPlan, run: ProgramRun.run(for: full),
                                                             inputs: inputs(.dumbbellsOnly)))
                    ProgramRun.defaults.set(full.name, forKey: ProgramRun.selectionKey)
                    ProgramRun.open(full, day: day.open)
                    let done: [DoneSet] = [DoneSet(position: 0, weight: day.open.slots[0].weight, reps: 12), DoneSet(position: 1, weight: day.open.slots[0].weight, reps: 12),
                                           DoneSet(position: 2, weight: day.open.slots[0].weight, reps: 12)]
                    ProgramRun.finish(full, done: [0: done])
                    let before = try #require(ProgramRun.saved)
                    #expect(before.done == 1)
                    #expect(!before.memory.isEmpty)

                    let upper = try program("dbUL")
                    ProgramRun.start(upper)
                    let after = try #require(ProgramRun.saved)
                    #expect(after.program == "dbUL")
                    #expect(after.done == 0)
                    #expect(after.memory.isEmpty)
                    #expect(after.edits.isEmpty)
                    #expect(after.open == nil)

                    let setsAfter: [LoggedSet] = LiftHistory.all
                    let logsAfter: [WorkoutLog] = TrainingLog.logs
                    let planAfter: Data? = UserDefaults.standard.data(forKey: TodayPlan.key)
                    #expect(setsAfter == sets)
                    #expect(logsAfter == logs)
                    #expect(planAfter == plan)
                }
            }
        }
    }

    // MARK: Resume and restart

    @Test func choosingAProgramAgainResumesWhereYouLeftOff() throws {
        try withProgramRun { _ in
            let meso = try program("meso")
            let ppl = try program("ppl")
            let never = try program("dbFull")

            ProgramRun.choose(meso, perWeek: 4, now: TestDay.one)
            let first = try #require(ProgramRun.saved)
            #expect(first.program == "meso")
            #expect(first.done == 0)
            let movedBefore: Bool = ProgramRun.hasProgress(meso)
            #expect(!movedBefore)

            for _ in 0..<3 { finishDay(meso) }
            let mesoStatus = ProgramRun.status(meso)
            let moved: Bool = ProgramRun.hasProgress(meso)
            #expect(moved)

            // Switching away shelves the run; a new program starts at day 1.
            ProgramRun.choose(ppl)
            let onPPL = try #require(ProgramRun.saved)
            #expect(onPPL.program == "ppl")
            #expect(onPPL.done == 0)
            let shelvedMeso: Int? = ProgramRun.shelf["meso"]?.done
            #expect(shelvedMeso == 3)
            // The shelved program still says where it was.
            let shelvedStatus = ProgramRun.status(meso)
            #expect(shelvedStatus == mesoStatus)
            finishDay(ppl)

            // Choosing it again picks up where it left off.
            ProgramRun.choose(meso)
            let back = try #require(ProgramRun.saved)
            #expect(back.program == "meso")
            #expect(back.done == 3)
            #expect(back.perWeek == 4)
            #expect(back.started == TestDay.one)
            let backStatus = ProgramRun.status(meso)
            #expect(backStatus == mesoStatus)
            let shelf: [String: ProgramProgress] = ProgramRun.shelf
            #expect(shelf["meso"] == nil)
            #expect(shelf["ppl"]?.done == 1)

            // Choosing the program you're on changes nothing.
            ProgramRun.choose(meso)
            let same: Int? = ProgramRun.saved?.done
            #expect(same == 3)

            let neverMoved: Bool = ProgramRun.hasProgress(never)
            #expect(!neverMoved)
            let resume = Voice.programResume(status: "Week 1 of 5 · next: Upper · B", current: "PPL")
            #expect(resume == "Picks up where you left off: week 1 of 5 · next: Upper · B. Replaces PPL from your next workout. Your log stays as it is.")
        }
    }

    @Test func restartFromDayOneResetsTheRunAndLeavesTheLogAlone() throws {
        try withLiftHistory { _ in
            try withTrainingLog { _ in
                try withProgramRun { _ in
                    LiftHistory.add([logged("Goblet Squat", TestDay.one, 0, 40, 10)])
                    TrainingLog.add(WorkoutLog(date: TestDay.one, volume: 400, records: [], sleep: nil, topSet: nil))
                    let sets: [LoggedSet] = LiftHistory.all
                    let logs: [WorkoutLog] = TrainingLog.logs

                    let full = try program("dbFull")
                    ProgramRun.choose(full, perWeek: 3, now: TestDay.one)
                    let fullPlan = try plan(full.id)
                    let day = try #require(ProgramEngine.day(fullPlan, run: ProgramRun.run(for: full),
                                                             inputs: inputs(.dumbbellsOnly)))
                    ProgramRun.defaults.set(full.name, forKey: ProgramRun.selectionKey)
                    ProgramRun.open(full, day: day.open)
                    let done: [DoneSet] = [DoneSet(position: 0, weight: day.open.slots[0].weight, reps: 12), DoneSet(position: 1, weight: day.open.slots[0].weight, reps: 12),
                                           DoneSet(position: 2, weight: day.open.slots[0].weight, reps: 12)]
                    ProgramRun.finish(full, done: [0: done])
                    finishDay(full)
                    let before = try #require(ProgramRun.saved)
                    #expect(before.done == 2)
                    #expect(!before.memory.isEmpty)

                    // The program you're on: back to day 1, still yours.
                    ProgramRun.restart(full, now: TestDay.one)
                    let after = try #require(ProgramRun.saved)
                    #expect(after.program == "dbFull")
                    #expect(after.done == 0)
                    #expect(after.perWeek == 3)
                    #expect(after.memory.isEmpty)
                    #expect(after.edits.isEmpty)
                    #expect(after.open == nil)
                    let movedAfter: Bool = ProgramRun.hasProgress(full)
                    #expect(!movedAfter)

                    // A shelved program: restarting it drops its run and
                    // leaves the one you're on alone.
                    finishDay(full)
                    let upper = try program("dbUL")
                    ProgramRun.choose(upper)
                    finishDay(upper)
                    let shelvedBefore: Int? = ProgramRun.shelf["dbFull"]?.done
                    #expect(shelvedBefore == 1)
                    ProgramRun.restart(full)
                    let shelvedAfter: ProgramProgress? = ProgramRun.shelf["dbFull"]
                    #expect(shelvedAfter == nil)
                    let current = try #require(ProgramRun.saved)
                    #expect(current.program == "dbUL")
                    #expect(current.done == 1)
                    ProgramRun.choose(full)
                    let restarted: Int? = ProgramRun.saved?.done
                    #expect(restarted == 0)

                    let setsAfter: [LoggedSet] = LiftHistory.all
                    let logsAfter: [WorkoutLog] = TrainingLog.logs
                    #expect(setsAfter == sets)
                    #expect(logsAfter == logs)
                }
            }
        }
    }

    @Test func theWavesKeepTheirPlaceUntilRestarted() {
        withProgramState { _ in
            let fresh: Bool = ProgramState.hasProgress
            #expect(!fresh)
            for _ in 0..<5 { ProgramState.advance() }
            let day = ProgramState.day
            let week = ProgramState.week
            #expect(day == 1)
            #expect(week == 1)
            let moved: Bool = ProgramState.hasProgress
            #expect(moved)

            ProgramState.restart()
            let dayAfter = ProgramState.day
            let weekAfter = ProgramState.week
            let waveAfter = ProgramState.wave
            #expect(dayAfter == 0)
            #expect(weekAfter == 0)
            #expect(waveAfter == 1)
            let movedAfter: Bool = ProgramState.hasProgress
            #expect(!movedAfter)
        }
    }

    // MARK: The waves' heavy week: one rule

    @Test func theHeavyWeekAsksForThreeOrMore() {
        let top = ProgramMath.waveWeek(2).last
        #expect(top?.percent == 95)
        #expect(top?.reps == 3)
        #expect(top?.allOut == true)
        // A single miss holds the training max.
        #expect(ProgramMath.endWave(lift: "Bench", lower: false, tm: 200, topReps: 3).reset == false)
        #expect(ProgramMath.endWave(lift: "Bench", lower: false, tm: 200, topReps: 2).new == 200)
    }

    @Test func onlyTheHeavyDaysSetAsWrittenCounts() {
        // 95% of 300 is 285.
        let asWritten: [(weight: Int, reps: Int)] = [(weight: 225, reps: 5), (weight: 255, reps: 3), (weight: 285, reps: 4)]
        #expect(ProgramMath.waveTest(sets: asWritten, tm: 300, eased: false) == 4)
        // Missing earlier sets, even at the expected top weight, cannot qualify.
        #expect(ProgramMath.waveTest(sets: [(weight: 280, reps: 2)], tm: 300, eased: false) == nil)
        #expect(ProgramMath.waveTest(sets: [(weight: 275, reps: 6)], tm: 300, eased: false) == nil)
        // A day readiness or Welcome back lightened never counts, either way.
        #expect(ProgramMath.waveTest(sets: [(weight: 285, reps: 1)], tm: 300, eased: true) == nil)
        #expect(ProgramMath.waveTest(sets: [], tm: 300, eased: false) == nil)
    }

    /// The wave's end reads only the tests kept on its heavy days; a lift
    /// with none (not trained that day, lightened, or another wave's) keeps
    /// its max instead of going up unearned.
    @Test func aWaveEndsOnTheTestsItKept() {
        withProgramState { _ in
            ProgramState.recordTest(.squat, reps: 5, wave: 2, testedMax: MainLift.squat.trainingMax)
            ProgramState.recordTest(.press, reps: 2, wave: 2, testedMax: MainLift.press.trainingMax)
            #expect(ProgramState.test(.squat, wave: 2) == 5)
            #expect(ProgramState.test(.squat, wave: 1) == nil)
            #expect(ProgramState.test(.bench, wave: 2) == nil)
            let results = WaveDoneCard.counted(wave: 2)
            #expect(results.map(\.lift) == ["Squat", "Press"])
            #expect(results.first { $0.lift == "Squat" }?.reset == false)
            #expect(results.first { $0.lift == "Press" }?.change == "Hold")
            #expect(WaveDoneCard.counted(wave: 3).isEmpty)
            // Restarting the waves drops the old run's tests.
            ProgramState.restart()
            #expect(ProgramState.test(.squat, wave: 2) == nil)
        }
    }

    @Test func oldAndStaleWaveEvidenceCannotRaiseTrainingMax() {
        withProgramState { d in
            withDefaults(["tm.bench": 200]) {
                d.set(["Bench": [2, 6]], forKey: ProgramState.testsKey)
                #expect(WaveDoneCard.counted(wave: 2).isEmpty)
                ProgramState.recordTest(.bench, reps: 6, wave: 2, testedMax: 200)
                #expect(WaveDoneCard.counted(wave: 2).first?.old == 200)
                MainLift.bench.setTrainingMax(225)
                #expect(WaveDoneCard.counted(wave: 2).isEmpty)
            }
        }
    }

    @Test func finishingTheHeavyDayKeepsItsTestOnlyWhenItRanAsWritten() {
        withDefaults(["tm.bench": 45, HomeKit.gymKey: 0, Units.key: WeightUnit.lb.rawValue,
                      Loading.barKey: 45, Loading.platesKey: nil]) {
            withProgramState { d in
                // Wave 1, the heavy week, bench day.
                d.set(2, forKey: "waveWeek")
                d.set(1, forKey: "waveDay")
                d.set(1, forKey: "waveNumber")
                // Empty-bar practice cannot earn a test or a max change.
                ProgramState.beginDay()
                ProgramState.finishDay(sets: [(45, 5), (45, 3), (45, 4)])
                #expect(ProgramState.test(.bench, wave: 1) == nil)
                MainLift.bench.setTrainingMax(200)
                let target = ProgramMath.day(ProgramMath.waveWeek(2), tm: MainLift.bench.trainingMax,
                                             readiness: .green, bar: Loading.barPounds, plates: Loading.plates)
                let top = target[2].weight
                ProgramState.beginDay()
                ProgramState.finishDay(sets: [(target[0].weight, 5), (target[1].weight, 3), (top, 4)])
                #expect(ProgramState.test(.bench, wave: 1) == 4)
                // The same day lightened by readiness: nothing new is kept,
                // and the flag is used up.
                d.set(true, forKey: ProgramState.easedKey)
                ProgramState.finishDay(sets: [(weight: top, reps: 1)])
                #expect(ProgramState.test(.bench, wave: 1) == 4)
                #expect(d.object(forKey: ProgramState.easedKey) == nil)
                // Another week of the wave is never a test.
                d.set(0, forKey: "waveWeek")
                ProgramState.finishDay(sets: [(weight: top, reps: 1)])
                #expect(ProgramState.test(.bench, wave: 1) == 4)
            }
        }
    }

    @Test func capsApplyToRoundedWaveLoads() {
        // 100 to 110 would move the 95% set from 95 to 105: two bar steps,
        // over 10%. The lower lift takes 5 lb instead (build 20; before, a
        // passed test left this max at 100).
        #expect(!ProgramMath.allowsMaxStep(from: 100, to: 110, percentages: [95], unit: .lb))
        #expect(ProgramMath.endWave(lift: "Squat", lower: true, tm: 100, topReps: 4, unit: .lb).new == 105)
        #expect(ProgramMath.endWave(lift: "Squat", lower: true, tm: 300, topReps: 4, unit: .lb).new == 310)
        // One bar step on a set (45 to 50) is the first equipment step,
        // which the cap has allowed everywhere else since build 19.
        #expect(ProgramMath.allowsMaxStep(from: 50, to: 55, percentages: [90], unit: .lb))
        #expect(ProgramMath.allowsMaxStep(from: 50, to: 55, percentages: [90], unit: .kg))
    }

    /// Build 20. Before it a passed test could never move a max across the
    /// point where one of the wave's sets left the empty bar (a press max
    /// of 115 held for good), and a lower lift under 100 lb never moved.
    @Test func aPassedTestMovesALightTrainingMax() {
        let plates = Loading.allPlates
        #expect(ProgramMath.endWave(lift: "Press", lower: false, tm: 115, topReps: 5, unit: .lb, bar: 45, plates: plates).new == 120)
        #expect(ProgramMath.endWave(lift: "Press", lower: false, tm: 90, topReps: 3, unit: .lb, bar: 45, plates: plates).new == 95)
        #expect(ProgramMath.endWave(lift: "Squat", lower: true, tm: 95, topReps: 5, unit: .lb).new == 100)
        // Under three reps still holds.
        #expect(ProgramMath.endWave(lift: "Squat", lower: true, tm: 95, topReps: 2, unit: .lb).new == 95)
        let forty = Units.pounds(40, .kg)
        let kilo = ProgramMath.endWave(lift: "Squat", lower: true, tm: forty, topReps: 5, unit: .kg)
        #expect(Units.value(kilo.new, .kg) == 42.5)
        // Every max from the bar up moves on a passed test, by 10 lb at most.
        for tm in stride(from: 45, through: 300, by: 5) {
            for lower in [false, true] {
                let next = ProgramMath.endWave(lift: "Lift", lower: lower, tm: tm, topReps: 5, unit: .lb, bar: 45, plates: plates).new
                #expect(next > tm && next - tm <= 10, "\(tm) \(lower)")
            }
        }
    }

    /// Build 20. More reps on the test never earn less: a 10 lb step over
    /// the limit used to hold the max where three reps earned 5 lb.
    @Test func moreTestRepsNeverEarnASmallerStep() {
        withDefaults([Units.key: WeightUnit.lb.rawValue, Loading.barKey: 45, Loading.platesKey: nil]) {
            let bench = "tm|Bench Press", squat = "tm|Back Squat"
            #expect(self.maxAfterTest(120, [90, 100, 115], reps: 1, lower: false, key: bench) == 120)
            #expect(self.maxAfterTest(120, [90, 100, 115], reps: 3, lower: false, key: bench) == 125)
            #expect(self.maxAfterTest(120, [90, 100, 115], reps: 8, lower: false, key: bench) == 125)
            #expect(self.maxAfterTest(140, [105, 120, 135], reps: 3, lower: true, key: squat) == 145)
            #expect(self.maxAfterTest(140, [105, 120, 135], reps: 5, lower: true, key: squat) == 145)
            #expect(self.maxAfterTest(140, [105, 120, 135], reps: 8, lower: true, key: squat) == 145)
            // A max with room keeps its full step.
            #expect(self.maxAfterTest(200, [150, 170, 190], reps: 8, lower: false, key: bench) == 210)
            #expect(self.maxAfterTest(200, [150, 170, 190], reps: 5, lower: false, key: bench) == 205)
        }
    }

    /// The training max a High-Volume TM heavy day leaves: sets one and two
    /// as written, `reps` on the test set.
    private func maxAfterTest(_ tm: Int, _ weights: [Int], reps: Int, lower: Bool, key: String) -> Int? {
        let asked = Prescribed(slot: 0, key: key, kind: .trainingMax, weight: weights[2], reps: [5, 3, 1],
                               lower: lower, trainingMax: tm, testSet: 2, weights: weights)
        let done: [DoneSet] = [DoneSet(position: 0, weight: weights[0], reps: 5),
                               DoneSet(position: 1, weight: weights[1], reps: 3),
                               DoneSet(position: 2, weight: weights[2], reps: reps)]
        return ProgramRules.remember(asked, done: done, before: nil)?.weight
    }

    @Test func implicitMaxDoesNotChangeAfterTheFirstWaveDay() {
        withProgramState { _ in
            withDefaults(["tm.squat": nil, "start-squat": nil]) {
                ProgramState.restart()
                let original = MainLift.squat.trainingMax
                ProgramState.beginDay()
                #expect(UserDefaults.standard.integer(forKey: "tm.squat") == original)
            }
        }
    }

    @Test func nonstandardBarAndSparsePlateReturn() throws {
        let p = try program("novice")
        var kit = inputs(.gym)
        kit.configuredBar = 33
        kit.barCanLoad = { $0 >= 33 && ($0 - 33) % 20 == 0 }
        var run = fresh(p)
        let plan = try plan(p.id)
        let a = try #require(ProgramEngine.day(plan, run: run, inputs: kit)?.open.slots.first)
        #expect(a.weight == 33)
        run.memory[a.key] = SlotMemory(weight: 113, reps: [5, 5], hit: true)
        kit.comeback = 90
        let b = try #require(ProgramEngine.day(plan, run: run, inputs: kit)?.open.slots.first)
        #expect(b.weight == 93)
        #expect(b.eased)
    }

    // MARK: Dumbbell programs

    @Test func dumbbellProgramsUseOnlyDumbbellsBodyWeightAndABench() throws {
        for id in dumbbellIDs {
            let p = try program(id)
            #expect(p.needs == .dumbbells)
            for day in try plan(id).days {
                for slot in day.slots {
                    for name in [slot.lift] + (slot.alt.map { [$0] } ?? []) {
                        let e = try #require(ExerciseLibrary.named(name), "\(name) isn't in the library")
                        #expect([Equipment.dumbbell, .bodyweight].contains(e.equipment), "\(name) on \(p.name)")
                        #expect(e.stations.allSatisfy { [Station.bench, .incline].contains($0) }, "\(name) needs a station")
                        if e.equipment == .bodyweight { #expect(e.stations.isEmpty) }
                    }
                    // Every slot runs with a bench as written or by its stand-in.
                    let lift = try #require(ExerciseLibrary.named(slot.lift))
                    let flat = lift.stations.allSatisfy { $0 == .bench }
                    #expect(flat || slot.alt != nil, "\(slot.lift) has no stand-in without an incline")
                }
            }
        }
    }

    @Test func withoutABenchEveryDumbbellDayStillRuns() throws {
        for id in dumbbellIDs {
            let p = try program(id)
            let plan = try self.plan(id)
            for kit in [ProgramKit.dumbbellsOnly, .dumbbellsAndBench] {
                for done in 0..<plan.days.count {
                    let day = try #require(ProgramEngine.day(plan, run: fresh(p, done: done), inputs: inputs(kit)))
                    #expect(day.items.count >= 4, "\(day.name) has \(day.items.count) lifts")
                    let names: [String] = day.items.map(\.lift.name)
                    #expect(Set(names).count == names.count, "\(day.name) repeats a lift")
                    for name in names {
                        let e = try #require(ExerciseLibrary.named(name))
                        if kit.stations.isEmpty {
                            #expect(e.stations.isEmpty, "\(name) needs a station")
                        } else {
                            #expect(e.stations.allSatisfy { $0 == .bench }, "\(name) needs more than a bench")
                        }
                    }
                }
            }
        }
    }

    @Test func benchLiftsSwapForFloorOnesWithoutABench() throws {
        let slot = ProgramSlot(lift: "DB Bench Press", sets: 3, scheme: .range(low: 8, high: 12), rest: 120, alt: "DB Floor Press")
        #expect(ProgramEngine.exercise(for: slot, kit: .dumbbellsOnly)?.name == "DB Floor Press")
        #expect(ProgramEngine.exercise(for: slot, kit: .dumbbellsAndBench)?.name == "DB Bench Press")
        let pullover = ProgramSlot(lift: "DB Pullover", sets: 2, scheme: .range(low: 10, high: 15), rest: 75)
        #expect(ProgramEngine.exercise(for: pullover, kit: .dumbbellsOnly) == nil)
    }

    /// Roughly 6 to 24 direct sets a week for each big muscle, counting a
    /// week's days with a bench. Compound lifts add more for the small ones.
    @Test func dumbbellVolumeIsSensible() throws {
        for id in dumbbellIDs {
            let p = try program(id)
            let plan = try self.plan(id)
            var sets: [String: Int] = [:]
            for done in 0..<plan.rotation(perWeek: p.days.lowerBound).count {
                let day = try #require(ProgramEngine.day(plan, run: fresh(p, done: done), inputs: inputs(.dumbbellsAndBench)))
                for item in day.items {
                    let muscle = ExerciseLibrary.named(item.lift.name)?.muscle ?? ""
                    sets[muscle, default: 0] += item.sets.count
                }
            }
            for muscle in ["Chest", "Back", "Quads", "Hamstrings", "Shoulders"] {
                let n = sets[muscle] ?? 0
                #expect((6...24).contains(n), "\(p.name): \(n) sets for \(muscle)")
            }
        }
    }

    // MARK: Equipment

    @Test func theKitDecidesWhichProgramsFit() throws {
        let barbell = try program("novice")
        let dumbbell = try program("dbPPL")
        #expect(!ProgramKit.dumbbellsOnly.fits(barbell))
        #expect(!ProgramKit.dumbbellsAndBench.fits(barbell))
        #expect(ProgramKit.dumbbellsOnly.fits(dumbbell))
        #expect(ProgramKit.gym.fits(barbell))
        #expect(ProgramKit.gym.fits(dumbbell))
        let ordered: [String] = ProgramKit.dumbbellsOnly.ordered(TrainingProgram.all).map(\.id)
        #expect(Array(ordered.prefix(3)) == dumbbellIDs)
        #expect(ordered.count == TrainingProgram.all.count)
        // Everything fits a gym, in the list's own order.
        #expect(ProgramKit.gym.ordered(TrainingProgram.all).map(\.id) == TrainingProgram.all.map(\.id))
    }

    @Test func theKitDecidesWhichLiftsFit() throws {
        let bench = try #require(ExerciseLibrary.named("Bench Press"))
        let dbBench = try #require(ExerciseLibrary.named("DB Bench Press"))
        let floor = try #require(ExerciseLibrary.named("DB Floor Press"))
        let pushUp = try #require(ExerciseLibrary.named("Push-Up"))
        let incline = try #require(ExerciseLibrary.named("Incline DB Press"))
        let pulldown = try #require(ExerciseLibrary.named("Lat Pulldown"))
        #expect(!ProgramKit.dumbbellsOnly.allows(bench))
        #expect(!ProgramKit.dumbbellsOnly.allows(dbBench))
        #expect(ProgramKit.dumbbellsOnly.allows(floor))
        #expect(ProgramKit.dumbbellsOnly.allows(pushUp))
        #expect(ProgramKit.dumbbellsAndBench.allows(dbBench))
        #expect(!ProgramKit.dumbbellsAndBench.allows(incline))
        #expect(!ProgramKit.dumbbellsAndBench.allows(pulldown))
        #expect(ProgramKit.gym.allows(pulldown))
        #expect(ProgramKit.gym.allows(bench))
    }

    @Test func bandsOnlyDoesNotSupplyDumbbells() throws {
        try withLiftHistory { _ in
            let d = UserDefaults.standard
            let before = d.object(forKey: HomeKit.gymKey)
            d.set(2, forKey: HomeKit.gymKey)
            defer { if let before { d.set(before, forKey: HomeKit.gymKey) } else { d.removeObject(forKey: HomeKit.gymKey) } }
            let kit = KitFit.kit
            let barbell = try program("powerUL")
            let dumbbell = try program("dbFull")
            #expect(!kit.barbell)
            #expect(!kit.dumbbells)
            #expect(kit.stations.isEmpty)
            #expect(!KitFit.fits(barbell))
            #expect(!KitFit.fits(dumbbell))
            #expect(KitFit.needs(dumbbell) == "Dumbbells")
            #expect(KitFit.needs(barbell) == "Barbell, rack and bench")
        }
    }

    // MARK: Double progression

    @Test func topOfTheRangeOnEverySetMovesUpAPair() {
        let r = ProgramRules.doubleProgression(weight: 50, reps: [12, 12, 12], planned: 3, sets: 3, low: 8, high: 12,
                                               heavier: 55, lighter: 45)
        #expect(r.weight == 55)
        #expect(r.reps == [8, 8, 8])
    }

    @Test func insideTheRangeAddsARepASet() {
        let r = ProgramRules.doubleProgression(weight: 30, reps: [12, 10, 9], planned: 3, sets: 3, low: 8, high: 12,
                                               heavier: 35, lighter: 25)
        #expect(r.weight == 30)
        #expect(r.reps == [12, 11, 10])
    }

    @Test func aSkippedSetDoesNotEarnThePair() {
        let r = ProgramRules.doubleProgression(weight: 30, reps: [12, 12], planned: 3, sets: 3, low: 8, high: 12,
                                               heavier: 35, lighter: 25)
        #expect(r.weight == 30)
        #expect(r.reps == [12, 12, 12])
    }

    @Test func underTheRangeRequiresRepeatedMisses() {
        let r = ProgramRules.doubleProgression(weight: 30, reps: [7, 6, 6], planned: 3, sets: 3, low: 8, high: 12,
                                               heavier: 35, lighter: 25)
        #expect(r.weight == 30)
        let repeated = ProgramRules.doubleProgression(weight: 30, reps: [7, 6, 6], planned: 3, sets: 3, low: 8,
                                                      high: 12, heavier: 35, lighter: 25, misses: 3)
        #expect(repeated.weight == 25)
        #expect(r.reps == [8, 8, 8])
    }

    @Test func theTopOfTheRackHoldsAtTheTopOfTheRange() {
        let r = ProgramRules.doubleProgression(weight: 80, reps: [12, 12, 12], planned: 3, sets: 4, low: 8, high: 12,
                                               heavier: nil, lighter: 70)
        #expect(r.weight == 80)
        #expect(r.reps == [12, 12, 12, 12])
    }

    @Test func anOversizedRackGapHoldsTheWeight() throws {
        let p = try program("dbPPL")
        var run = fresh(p, done: 2)
        run.memory["range 8-12|Goblet Squat"] = SlotMemory(weight: 60, reps: [12, 12, 12, 12], hit: true, planned: 4, scoredAt: .now)
        let ppl = try plan(p.id)
        let day = try #require(ProgramEngine.day(ppl, run: run, inputs: inputs(.dumbbellsOnly)))
        #expect(day.name == "Legs · squat")
        let goblet = try #require(day.items.first)
        #expect(goblet.lift.name == "Goblet Squat")
        // The next pair on this rack exceeds the total increase limit.
        #expect(goblet.sets.map(\.weight) == [60, 60, 60, 60])
        #expect(goblet.sets.map(\.reps) == [12, 12, 12, 12])
        let e = try #require(ExerciseLibrary.named("Goblet Squat"))
        #expect(ProgramEngine.heavier(60, e, inc: 0, inputs(.dumbbellsOnly)) == nil)
    }

    @Test func aFinishedWorkoutIsRememberedAndAnEasedOneIsNot() throws {
        try withProgramRun { _ in
            let p = try program("dbFull")
            let plan = try self.plan(p.id)
            ProgramRun.start(p)
            let day = try #require(ProgramEngine.day(plan, run: ProgramRun.run(for: p), inputs: inputs(.dumbbellsOnly)))
            let goblet = try #require(day.items.first)
            let w = goblet.top
            ProgramRun.defaults.set(p.name, forKey: ProgramRun.selectionKey)
            ProgramRun.open(p, day: day.open)
            let all12: [DoneSet] = (0..<3).map { DoneSet(position: $0, weight: w, reps: 12) }
            ProgramRun.finish(p, done: [0: all12])
            var run = try #require(ProgramRun.saved)
            #expect(run.done == 1)
            #expect(run.open == nil)
            #expect(run.memory["range 8-12|Goblet Squat"]?.reps == [12, 12, 12])

            // Day A again: the next pair is the rack's usual 5 lb gap. Over
            // 10%, but the first equipment step is always allowed (build 19).
            run.done = 3
            let again = try #require(ProgramEngine.day(plan, run: run, inputs: inputs(.dumbbellsOnly)))
            #expect(again.name == "Full body · A")
            let pair = try #require(rack.next(after: w))
            #expect(again.items.first?.sets.map(\.weight) == Array(repeating: pair, count: 3))
            #expect(again.items.first?.sets.map(\.reps) == [8, 8, 8])

            // An amber day: a third of the sets off, and it never counts.
            let amber = try #require(ProgramEngine.day(plan, run: ProgramRun.run(for: p), inputs: inputs(.dumbbellsOnly, readiness: .amber)))
            #expect(amber.items.first?.sets.count == 2)
            ProgramRun.open(p, day: amber.open)
            let memory = ProgramRun.saved?.memory
            ProgramRun.finish(p, done: [0: [DoneSet(position: 0, weight: 10, reps: 3)]])
            #expect(ProgramRun.saved?.memory == memory)
            #expect(ProgramRun.saved?.done == 2)
        }
    }

    // MARK: First weights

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

    /// Nothing logged: the lightest the kit makes, never a guess. The
    /// empty bar, the lightest pair you own, two pins on a stack.
    @Test func aLiftWithNoHistoryStartsAtTheLightestTheKitMakes() throws {
        let kit = inputs(.gym)
        let lightest = try #require(rack.pounds.first)
        for name in ["Back Squat", "Deadlift", "Bench Press", "Standing OHP", "Barbell Row"] {
            let e = try #require(ExerciseLibrary.named(name))
            #expect(ProgramEngine.start(e, reps: 9, kit) == 45, "\(name)")
        }
        for name in ["Goblet Squat", "DB Bench Press", "Single-Arm DB Row"] {
            let e = try #require(ExerciseLibrary.named(name))
            #expect(ProgramEngine.start(e, reps: 10, kit) == lightest, "\(name)")
        }
        let pulldown = try #require(ExerciseLibrary.named("Lat Pulldown"))
        let legPress = try #require(ExerciseLibrary.named("Leg Press"))
        #expect(ProgramEngine.start(pulldown, reps: 10, kit) == 10)
        #expect(ProgramEngine.start(legPress, reps: 10, kit) == 20)
    }

    @Test func stackDefaultsDoNotExceedEitherPriorStartingRoute() throws {
        let cable = try #require(ExerciseLibrary.named("Lat Pulldown"))
        let machine = try #require(ExerciseLibrary.named("Leg Press"))
        var kit = inputs(.gym)
        kit.stack = { _ in 10 }
        #expect(ProgramEngine.start(cable, reps: 10, kit) == 10)
        kit.stack = { _ in 5 }
        #expect(ProgramEngine.start(machine, reps: 10, kit) == 10)
        kit.unit = .kg
        kit.kiloStack = { _ in 10 }
        #expect(Units.value(ProgramEngine.start(cable, reps: 10, kit), .kg) == 10)
    }

    @Test func inKilogramsANewLiftStartsOnTheTwentyKiloBar() throws {
        var kilos = inputs(.gym)
        kilos.unit = .kg
        kilos.rack = .standardKg
        let squat = try #require(ExerciseLibrary.named("Back Squat"))
        let bench = try #require(ExerciseLibrary.named("Bench Press"))
        let pulldown = try #require(ExerciseLibrary.named("Lat Pulldown"))
        let legPress = try #require(ExerciseLibrary.named("Leg Press"))
        let goblet = try #require(ExerciseLibrary.named("Goblet Squat"))
        #expect(Units.value(ProgramEngine.start(squat, reps: 9, kilos), .kg) == 20)
        #expect(Units.value(ProgramEngine.start(bench, reps: 9, kilos), .kg) == 20)
        // Two pins: 2.5 kg cable pins, 5 kg machine pins.
        #expect(Units.value(ProgramEngine.start(pulldown, reps: 10, kilos), .kg) == 5)
        #expect(Units.value(ProgramEngine.start(legPress, reps: 10, kilos), .kg) == 10)
        // A pair from the kilogram rack, a light one.
        let pair = ProgramEngine.start(goblet, reps: 10, kilos)
        #expect(DumbbellRack.standardKg.owns(pair))
        #expect(Units.value(pair, .kg) <= 2.5)
    }

    /// Every program's first days with nothing logged, at a gym: every
    /// barbell set on the empty bar, every pair the lightest, no stack past
    /// two pins. Before, a beginner's first squat was 240 lb.
    @Test func everyProgramsFirstDaysStartLightWithNothingLogged() throws {
        let lightest = try #require(rack.pounds.first)
        for p in TrainingProgram.all where p.kind != .waves {
            let plan = try self.plan(p.id)
            for done in 0..<plan.rotation(perWeek: p.days.lowerBound).count {
                let day = try #require(ProgramEngine.day(plan, run: fresh(p, done: done), inputs: inputs(.gym)))
                for item in day.items {
                    let e = try #require(ExerciseLibrary.named(item.lift.name))
                    let weights: [Int] = item.sets.map(\.weight)
                    switch e.equipment {
                    case .barbell: #expect(weights.allSatisfy { $0 == 45 }, "\(p.name) · \(e.name): \(weights)")
                    case .dumbbell: #expect(weights.allSatisfy { $0 == lightest }, "\(p.name) · \(e.name): \(weights)")
                    case .cable: #expect(weights.allSatisfy { $0 <= 10 }, "\(p.name) · \(e.name): \(weights)")
                    case .machine: #expect(weights.allSatisfy { $0 <= 20 }, "\(p.name) · \(e.name): \(weights)")
                    default: break
                    }
                }
            }
        }
    }

    /// The waves with nothing logged and no max set: the empty bar, never a
    /// made-up 265 lb squat. A logged set is where the estimate comes from.
    @Test func theWavesHaveNoEstimateWithoutYourOwnNumbers() throws {
        try withLiftHistory { _ in
            try withDefaults(["start-squat": nil, "start-bench": nil, "start-deadlift": nil,
                              "tm.squat": nil, "tm.bench": nil, "tm.press": nil]) {
                let known: Int? = MainLift.squat.known.map { $0.value }
                #expect(known == nil)
                #expect(MainLift.squat.estimated == nil)
                #expect(MainLift.press.estimated == nil)
                #expect(ProgramEngine.estimate("Back Squat") == nil)
                #expect(MainLift.squat.trainingMax == Loading.barPounds)
                #expect(MainLift.press.trainingMax == Loading.barPounds)
                LiftHistory.add([logged("Bench Press", TestDay.one, 0, 135, 5)])
                // A legacy row without a verified prescription cannot seed a program.
                #expect(ProgramEngine.estimate("Bench Press") == nil)
                #expect(MainLift.press.estimated == nil)
            }
        }
    }

    @Test func aWavesSetNeverGoesUnderTheBar() throws {
        let waves = try program("waves")
        for week in 0...3 {
            let wave = TodayWorkout.Wave(week: week, day: 3, trainingMax: 45, readiness: .green, comeback: 0, bar: 45)
            let t = TodayWorkout.resolve(program: waves, kitFits: true, wave: wave, base: { TodayWorkout.baseLift($0) },
                                         planName: "", plan: [])
            #expect(t.items.count == 2)
            #expect(t.items.allSatisfy { $0.sets.allSatisfy { $0.weight == 45 } })
        }
        let red = ProgramMath.day(ProgramMath.waveWeek(0), tm: 50, readiness: .red, bar: 45)
        #expect(red.allSatisfy { $0.weight == 45 })
        #expect(ProgramMath.bigVolume(tm: 50, readiness: .red, bar: 45).weight == 45)
    }

    @Test func onlyOriginalSetsAtTheirPrescribedLoadsCanScore() throws {
        let asked = Prescribed(slot: 0, key: "fixed 5|Back Squat", kind: .linear, weight: 100, reps: [5, 5, 5])
        let full = (0..<3).map { DoneSet(position: $0, weight: 100, reps: 5) }
        let extra = DoneSet(position: 3, weight: 300, reps: 8)
        #expect(ProgramRules.remember(asked, done: full + [extra], before: nil)?.weight == 100)
        for done in [[full[0], full[2], extra], [full[0], full[0], full[2]]] {
            #expect(ProgramRules.remember(asked, done: done, before: nil) == nil)
        }
        for w in [50, 300] {
            var mixed = full
            mixed[1].weight = w
            #expect(ProgramRules.remember(asked, done: mixed, before: nil) == nil)
        }
    }

    @Test func temporaryDaysSkipEarnedIncreasesAndKeepMemory() throws {
        var run = fresh(try program("novice"))
        let key = "fixed 5|Back Squat"
        run.memory[key] = SlotMemory(weight: 100, reps: [5, 5], hit: true, planned: 2, scoredAt: .now)
        let plan = try plan("novice")
        for band in [ProgramMath.Readiness.amber, .red, .green] {
            var kit = inputs(.gym, readiness: band)
            kit.comeback = 90
            let day = try #require(ProgramEngine.day(plan, run: run, inputs: kit))
            let asked = try #require(day.open.slots.first)
            #expect(asked.weight == 90)
            #expect(asked.eased)
            let done = asked.reps.indices.map { DoneSet(position: $0, weight: 90, reps: 5) }
            #expect(ProgramRules.remember(asked, done: done, before: run.memory[key]) == nil)
        }
        var gap = inputs(.gym)
        gap.comeback = 100
        gap.returnCeiling = { _ in 85 }
        let held = try #require(ProgramEngine.day(plan, run: run, inputs: gap))
        #expect(held.items.first?.top == 85)
        #expect(held.open.slots.first?.weight == 85)
        #expect(held.open.slots.first?.eased == true)
        #expect(ProgramRules.linear(SlotMemory(weight: 45, reps: [5], hit: true), inc: 5, limit: 3) == 45)
        // With the kit's first step the empty bar moves; a wider jump does not.
        #expect(ProgramRules.linear(SlotMemory(weight: 45, reps: [5], hit: true), inc: 5, limit: 3, firstStep: 50) == 50)
        #expect(ProgramRules.linear(SlotMemory(weight: 45, reps: [5], hit: true), inc: 10, limit: 3, firstStep: 50) == 45)
        let machine = try #require(ExerciseLibrary.named("Leg Press"))
        // One 10 lb pin from 20 is the stack's first step (build 19).
        #expect(ProgramEngine.heavier(20, machine, inc: 0, inputs(.gym)) == 30)
    }

    @Test func aNewLiftFromTheLibraryStartsLight() throws {
        let squat = try #require(ExerciseLibrary.named("Back Squat"))
        let curl = try #require(ExerciseLibrary.named("DB Curl"))
        #expect(Lift.fresh(squat).today == Loading.barPounds)
        #expect(Lift.fresh(curl).today == Loading.dumbbellRack.nearest(5))
        for e in ExerciseLibrary.all where e.equipment == .barbell {
            #expect(e.startWeight == 45, "\(e.name)")
        }
    }

    // MARK: The other rules

    @Test func linearAddsOnASuccessAndBacksOffAfterThreeMisses() {
        #expect(ProgramRules.linear(SlotMemory(weight: 135, reps: [5, 5, 5], hit: true), inc: 5, limit: 3) == 140)
        #expect(ProgramRules.linear(SlotMemory(weight: 135, reps: [5, 5, 4], hit: false, misses: 1), inc: 5, limit: 3) == 135)
        #expect(ProgramRules.linear(SlotMemory(weight: 135, reps: [5, 4, 4], hit: false, misses: 3), inc: 5, limit: 3) == 120)
        let asked = Prescribed(slot: 0, key: "fixed 5|Back Squat", kind: .linear, weight: 135, reps: [5, 5, 5])
        let short: [DoneSet] = [DoneSet(position: 0, weight: 135, reps: 5), DoneSet(position: 1, weight: 135, reps: 5),
                                DoneSet(position: 2, weight: 135, reps: 4)]
        let miss = ProgramRules.remember(asked, done: short, before: SlotMemory(weight: 135, reps: [], hit: false, misses: 2))
        #expect(miss?.misses == 3)
        #expect(miss?.hit == false)
        let full: [DoneSet] = (0..<3).map { DoneSet(position: $0, weight: 135, reps: 5) }
        #expect(ProgramRules.remember(asked, done: full, before: nil)?.hit == true)
    }

    @Test func tiersMoveStageOnAMissAndResetAfterTheLast() {
        let first = ProgramRules.tier(SlotMemory(weight: 200, reps: [], hit: false, misses: 3, stage: 0), count: 3, inc: 10)
        let isolated = ProgramRules.tier(SlotMemory(weight: 200, reps: [], hit: false, misses: 1), count: 3, inc: 10)
        #expect(isolated.stage == 0)
        #expect(first.stage == 1)
        #expect(first.weight == 200)
        let hit = ProgramRules.tier(SlotMemory(weight: 200, reps: [], hit: true, stage: 1), count: 3, inc: 10)
        #expect(hit.stage == 1)
        #expect(hit.weight == 210)
        let reset = ProgramRules.tier(SlotMemory(weight: 200, reps: [], hit: false, misses: 3, stage: 2), count: 3, inc: 10)
        #expect(reset.stage == 0)
        #expect(reset.weight == 170)
    }

    @Test func theAllOutSetMovesTheTrainingMax() {
        #expect(ProgramRules.trainingMaxBump(reps: 1, lower: false) == 0)
        #expect(ProgramRules.trainingMaxBump(reps: 3, lower: true) == 5)
        #expect(ProgramRules.trainingMaxBump(reps: 5, lower: false) == 5)
        #expect(ProgramRules.trainingMaxBump(reps: 5, lower: true) == 10)
        #expect(ProgramRules.trainingMaxBump(reps: 8, lower: false) == 10)
        #expect(ProgramRules.trainingMaxBump(reps: 8, lower: true) == 15)
        let asked = Prescribed(slot: 0, key: "tm|Bench Press", kind: .trainingMax, weight: 190, reps: [5, 3, 1],
                               trainingMax: 200, testSet: 2, weights: [150, 170, 190])
        let done: [DoneSet] = [DoneSet(position: 0, weight: 150, reps: 5), DoneSet(position: 1, weight: 170, reps: 3),
                               DoneSet(position: 2, weight: 190, reps: 5)]
        #expect(ProgramRules.remember(asked, done: done, before: nil)?.weight == 205)
        #expect(ProgramRules.remember(asked, done: [done[2]], before: nil) == nil)
        var under = done
        under[1].weight = 120
        #expect(ProgramRules.remember(asked, done: under, before: nil) == nil)
    }

    // MARK: Edits

    @Test func anEditedDayKeepsEachTimeItComesRound() throws {
        try withProgramRun { _ in
            let p = try program("dbFull")
            let plan = try self.plan(p.id)
            ProgramRun.start(p)
            let day = try #require(ProgramEngine.day(plan, run: ProgramRun.run(for: p), inputs: inputs(.dumbbellsOnly)))
            var lifts: [Lift] = day.items.map(\.shown)
            lifts.removeLast()
            // The row swapped for a renegade row, in the same place.
            let renegade = try #require(ExerciseLibrary.named("Renegade Row"))
            let old = lifts[2]
            lifts[2] = Lift.fresh(renegade).programmed(id: old.id, name: renegade.name, sets: old.sets, reps: old.reps,
                                                       today: 20, rest: old.restSeconds)
            ProgramRun.edit(p, lifts: lifts, name: "My A", kit: .dumbbellsOnly)
            let saved = try #require(ProgramRun.saved?.edits["0"])
            #expect(saved.name == "My A")
            #expect(saved.slots.count == 5)
            // The floor press was the bench press's stand-in, not a swap.
            #expect(saved.slots[1].lift == "DB Bench Press")
            #expect(saved.slots[2].lift == "Renegade Row")
            #expect(saved.slots[2].scheme == .range(low: 8, high: 12))
            #expect(saved.slots[2].rest == 90)

            var run = try #require(ProgramRun.saved)
            run.done = 3
            let again = try #require(ProgramEngine.day(plan, run: run, inputs: inputs(.dumbbellsOnly)))
            #expect(again.name == "My A")
            #expect(again.items.map(\.lift.name) == ["Goblet Squat", "DB Floor Press", "Renegade Row", "DB Romanian Deadlift",
                                                     "Lateral Raise"])
            // Day B is the program's own.
            run.done = 1
            let b = try #require(ProgramEngine.day(plan, run: run, inputs: inputs(.dumbbellsOnly)))
            #expect(b.name == "Full body · B")
        }
    }
}
#endif
