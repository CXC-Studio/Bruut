#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Build 19: the first equipment step always passes the 10% cap, and one
/// progression setup (range, reps to add, weight to add) replaces the six
/// rep styles for personal routines. Older styles and plans decode and run
/// as before.
@MainActor
@Suite("Progression setup and first-step cap", .serialized)
struct ProgressionSetupTests {
    typealias N = Progression.Numbers

    private let bar = Progression.Kit(equipment: .barbell, step: 5, rack: .standard, bells: [],
                                      plates: [45, 35, 25, 10, 5, 2.5])
    private let kiloBar = Progression.Kit(equipment: .barbell, step: 6, rack: .standardKg, bells: [],
                                          unit: .kg, kiloStep: 2.5, barPounds: 44,
                                          plates: [25, 20, 15, 10, 5, 2.5, 1.25])
    private let pairs = Progression.Kit(equipment: .dumbbell, step: 5, rack: .standard, bells: [])
    private let kiloPairs = Progression.Kit(equipment: .dumbbell, step: 6, rack: .standardKg, bells: [],
                                            unit: .kg, kiloStep: 2.5)
    private let range = ProgressionSetup(low: 10, high: 12)

    private func sets(_ reps: [Int], _ weight: Int) -> [N] { reps.map { N(weight: weight, reps: $0) } }

    /// Pounds, the default plates and bar, a commercial gym: what the
    /// routine helpers read from Settings. Put back afterwards.
    private func withPlainSettings(_ body: () throws -> Void) rethrows {
        let d = UserDefaults.standard
        let keys = [Units.key, Loading.platesKey, Loading.barKey, HomeKit.gymKey]
        let before = keys.map { d.object(forKey: $0) }
        d.set(WeightUnit.lb.rawValue, forKey: Units.key)
        d.removeObject(forKey: Loading.platesKey)
        d.removeObject(forKey: Loading.barKey)
        d.set(0, forKey: HomeKit.gymKey)
        defer {
            for (key, value) in zip(keys, before) {
                if let value { d.set(value, forKey: key) } else { d.removeObject(forKey: key) }
            }
        }
        try body()
    }

    // MARK: The owner's example

    @Test func threeSetsTenToTwelveAtOneHundredPounds() throws {
        let style = range.style
        #expect(style.isSetup && style.isValid(count: 3))
        var asked = sets([10, 10, 10], 100)
        let lines = [
            (sets([11, 11, 11], 100), "Bench Press 100 lb × 11: you hit 10 on all three sets"),
            (sets([12, 12, 12], 100), "Bench Press 100 lb × 12: you hit 11 on all three sets"),
            (sets([10, 10, 10], 105), "Bench Press 105 lb × 10: you hit 12 on all three sets"),
        ]
        for (expected, reason) in lines {
            let plan = try #require(Progression.styled(style, kit: bar, requested: asked, actual: asked, name: "Bench Press"))
            #expect(plan.sets == expected)
            #expect(plan.reason == reason)
            #expect(plan.choice == .progress)
            asked = plan.sets
        }
        // One set short: the same targets again, and which set.
        let miss = try #require(Progression.styled(style, kit: bar, requested: sets([11, 11, 11], 100),
                                                   actual: sets([11, 11, 10], 100), name: "Bench Press"))
        #expect(miss.sets == sets([11, 11, 11], 100))
        #expect(miss.choice == .repeatLast)
        #expect(miss.reason == "Bench Press 100 lb × 11 again: set 3 got 10 of 11")
        // Twelve on every set at the first visit: one weight step, back to 10.
        let early = try #require(Progression.styled(style, kit: bar, requested: sets([10, 10, 10], 100),
                                                    actual: sets([12, 12, 12], 100)))
        #expect(early.sets == sets([10, 10, 10], 105))
    }

    @Test func safeguardsStillRepeat() throws {
        let style = range.style
        let asked = sets([10, 10, 10], 100)
        // A short, lighter or otherwise unscored visit never moves up.
        let review = try #require(Progression.styled(style, kit: bar, requested: asked, actual: asked, eligible: false))
        #expect(review.sets == asked && review.choice == .repeatLast)
        let held = try #require(Progression.styled(style, kit: bar, requested: asked, actual: asked, hold: true))
        #expect(held.sets == asked)
        var paused = style
        paused.paused = true
        #expect(Progression.styled(paused, kit: bar, requested: asked, actual: asked)?.sets == asked)
        // A missing set repeats too.
        let short = try #require(Progression.styled(style, kit: bar, requested: asked, actual: sets([10, 10], 100),
                                                    name: "Bench Press"))
        #expect(short.sets == asked)
        #expect(short.reason == "Bench Press 100 lb × 10 again: you logged 2 of 3 sets")
    }

    @Test func addRepsAndAddWeightAreTheSetupsOwn() throws {
        var setup = ProgressionSetup(low: 8, high: 12, addReps: 2)
        let up = try #require(Progression.styled(setup.style, kit: bar, requested: sets([8, 8, 8], 135),
                                                 actual: sets([8, 8, 8], 135)))
        #expect(up.sets == sets([10, 10, 10], 135))
        let capped = try #require(Progression.styled(setup.style, kit: bar, requested: sets([11, 11, 11], 135),
                                                     actual: sets([11, 11, 11], 135)))
        #expect(capped.sets == sets([12, 12, 12], 135))
        // +10 lb at the top, within 10% of 135.
        setup.addWeight = 10
        setup.unit = .lb
        let heavier = try #require(Progression.styled(setup.style, kit: bar, requested: sets([12, 12, 12], 135),
                                                      actual: sets([12, 12, 12], 135)))
        #expect(heavier.sets == sets([8, 8, 8], 145))
        // +10 lb on the empty bar is more than one step past 10%: one step.
        let empty = try #require(Progression.styled(setup.style, kit: bar, requested: sets([12, 12, 12], 45),
                                                    actual: sets([12, 12, 12], 45)))
        #expect(empty.sets == sets([8, 8, 8], 50))
        // One target (fewest = most) only ever adds weight.
        let fixed = ProgressionSetup(low: 5, high: 5)
        #expect(fixed.style.kind == .fixed && fixed.style.isValid(count: 3))
        let five = try #require(Progression.styled(fixed.style, kit: bar, requested: sets([5, 5, 5], 185),
                                                   actual: sets([5, 5, 5], 185)))
        #expect(five.sets == sets([5, 5, 5], 190))
    }

    // MARK: The cap

    @Test func lightDumbbellsAtTheTopTakeTheNextPair() throws {
        let top = sets([12, 12, 12], 25)
        let plan = try #require(Progression.styled(range.style, kit: pairs, requested: top, actual: top))
        #expect(plan.sets == sets([10, 10, 10], 30))
        // Without a setup the plain routine takes the pair too.
        let plain = try #require(Progression.plan(kit: pairs, targetReps: 12, count: 3, last: top, readiness: nil))
        #expect(plain.sets == sets([12, 12, 12], 30))
        // A missing size is a gap, not one step: the cap still holds it.
        var gap = pairs
        gap.rack = DumbbellRack(slots: DumbbellRack.line(5, 50, every: 5), missing: [300])
        let held = try #require(Progression.styled(range.style, kit: gap, requested: top, actual: top))
        #expect(held.sets == top)
        #expect(held.choice == .repeatLast)
        #expect(Progression.firstStep(from: 25, kit: gap) == nil)
    }

    @Test func theEmptyBarAndTheStarterPlanAddWeight() throws {
        #expect(Progression.up(N(weight: 45, reps: 5), kit: bar) == N(weight: 50, reps: 5))
        // The starter plan, 2 × 5 on the empty bar: weight each time, not reps to 20.
        var last = sets([5, 5], 45)
        for expected in [50, 55, 60, 65] {
            let plan = try #require(Progression.plan(kit: bar, targetReps: 5, count: 2, last: last, readiness: nil))
            #expect(plan.sets == sets([5, 5], expected))
            #expect(plan.reason == "Up 5 lb: all sets hit last time")
            last = plan.sets
        }
        let setup = try #require(Progression.styled(range.style, kit: bar, requested: sets([12, 12], 45),
                                                    actual: sets([12, 12], 45)))
        #expect(setup.sets == sets([10, 10], 50))
        // The step past the first one keeps the cap.
        #expect(Progression.withinCap(from: 45, to: 50, unit: .lb, firstStep: 50))
        #expect(!Progression.withinCap(from: 45, to: 55, unit: .lb, firstStep: 50))
        #expect(!Progression.withinCap(from: 45, to: 50, unit: .lb, firstStep: nil))
        #expect(LiftHistory.firstStepAllowed(from: 45, to: 50, kit: bar))
        #expect(!LiftHistory.firstStepAllowed(from: 45, to: 55, kit: bar))
        #expect(LiftHistory.reviewLoad(50, unit: .lb, last: EnteredLoad("45", unit: .lb)))
    }

    @Test func kilogramBarAndPairsTakeTheFirstStep() throws {
        // 20 kg bar to 22.5, then 25: each one 2.5 kg step.
        let twenty = N(weight: Units.pounds(20, .kg), reps: 5)
        let first = Progression.up(twenty, kit: kiloBar)
        #expect(Units.value(first.weight, .kg) == 22.5 && first.reps == 5)
        let second = Progression.up(first, kit: kiloBar)
        #expect(Units.value(second.weight, .kg) == 25)
        let setup = try #require(Progression.styled(range.style, kit: kiloBar, requested: [twenty, twenty].map {
            N(weight: $0.weight, reps: 12)
        }, actual: [twenty, twenty].map { N(weight: $0.weight, reps: 12) }))
        #expect(setup.sets.map { Units.value($0.weight, .kg) } == [22.5, 22.5])
        #expect(setup.sets.map(\.reps) == [10, 10])
        // A 2.5 kg setup amount on 60 kg; 5 kg goes to 65 (8%).
        var kilo = ProgressionSetup(low: 8, high: 12, addWeight: 2.5, unit: .kg)
        let sixty = Units.pounds(60, .kg)
        #expect(Units.value(Progression.setupUp(N(weight: sixty, reps: 12), style: kilo.style, kit: kiloBar).weight, .kg) == 62.5)
        kilo.addWeight = 5
        #expect(Units.value(Progression.setupUp(N(weight: sixty, reps: 12), style: kilo.style, kit: kiloBar).weight, .kg) == 65)
        // 10 kg pairs to 12.5 kg: the rack's usual 2.5 kg gap.
        let ten = DumbbellRack.pounds(kiloTenths: 100)
        let pair = try #require(Progression.styled(range.style, kit: kiloPairs, requested: sets([12, 12, 12], ten),
                                                   actual: sets([12, 12, 12], ten)))
        #expect(pair.sets == sets([10, 10, 10], DumbbellRack.pounds(kiloTenths: 125)))
        // A larger kilogram jump than one step keeps the cap.
        #expect(!Progression.withinCap(from: Units.pounds(20, .kg), to: Units.pounds(25, .kg), unit: .kg,
                                       firstStep: Units.pounds(22.5, .kg)))
    }

    // MARK: Older styles

    /// Each older style exactly as earlier builds saved it (no setup keys).
    private static let fixtures: [(String, String)] = [
        ("standard", #"{"kind":"paced","low":10,"high":12,"step":1,"pace":"standard"}"#),
        ("accelerated", #"{"kind":"paced","low":8,"high":12,"step":1,"pace":"accelerated"}"#),
        ("gradual", #"{"kind":"paced","low":8,"high":12,"step":1,"pace":"gradual","initialReps":[10,9,8]}"#),
        ("pacedMaintain", #"{"kind":"paced","low":8,"high":12,"step":1,"pace":"maintain"}"#),
        ("together", #"{"kind":"together","low":8,"high":12,"step":2}"#),
        ("fixed", #"{"kind":"fixed","low":5,"high":5,"step":1}"#),
        ("flexible", #"{"kind":"flexible","low":8,"high":12,"step":1}"#),
        ("total", #"{"kind":"total","low":8,"high":12,"step":1,"goal":30}"#),
        ("maintain", #"{"kind":"maintain","low":10,"high":10,"step":1,"paused":true}"#),
    ]

    @Test func olderStylesDecodeUnchangedAndMap() throws {
        var mapped: [String: (setup: ProgressionSetup, exact: Bool, paused: Bool)] = [:]
        for (name, json) in Self.fixtures {
            let style = try JSONDecoder().decode(RepStyle.self, from: Data(json.utf8))
            #expect(!style.isSetup, "\(name)")
            #expect(style.addWeight == nil && style.addWeightUnit == nil, "\(name)")
            #expect(style.isValid(count: 3), "\(name)")
            // Encoding an older style adds no setup keys.
            let text = try String(decoding: JSONEncoder().encode(style), as: UTF8.self)
            #expect(!text.contains("addReps") && !text.contains("addWeight"), "\(name)")
            mapped[name] = ProgressionSetup.migrated(style)
        }
        #expect(mapped["standard"]?.setup == ProgressionSetup(low: 10, high: 12, addReps: 1))
        #expect(mapped["standard"]?.exact == true)
        #expect(mapped["accelerated"]?.setup == ProgressionSetup(low: 8, high: 12, addReps: 2))
        #expect(mapped["accelerated"]?.exact == true)
        #expect(mapped["gradual"]?.setup == ProgressionSetup(low: 8, high: 12))
        #expect(mapped["gradual"]?.exact == false)
        #expect(mapped["pacedMaintain"]?.paused == true && mapped["pacedMaintain"]?.exact == false)
        #expect(mapped["together"]?.setup == ProgressionSetup(low: 8, high: 12, addReps: 2))
        #expect(mapped["together"]?.exact == true)
        #expect(mapped["fixed"]?.setup == ProgressionSetup(low: 5, high: 5))
        #expect(mapped["fixed"]?.exact == true)
        #expect(mapped["flexible"]?.exact == false && mapped["total"]?.exact == false)
        #expect(mapped["maintain"]?.setup == ProgressionSetup(low: 10, high: 10) && mapped["maintain"]?.paused == true)
        // Older paces keep their 20-rep ceiling; a setup range may go higher.
        #expect(!RepStyle(kind: .paced, low: 15, high: 25, pace: .standard).isValid(count: 3))
        #expect(ProgressionSetup(low: 15, high: 25).style.isValid(count: 3))
        // A setup field on another kind is refused.
        #expect(!RepStyle(kind: .flexible, low: 8, high: 12, addReps: 1).isValid(count: 3))
    }

    @Test func exactMappingsGiveTheSameNextWorkouts() throws {
        let cases: [(RepStyle, [Int], Int)] = [
            (RepStyle(kind: .paced, low: 10, high: 12, pace: .standard), [10, 10, 10], 100),
            (RepStyle(kind: .paced, low: 8, high: 12, pace: .accelerated), [8, 8, 8], 135),
            (RepStyle(kind: .together, low: 8, high: 12, step: 2), [8, 8, 8], 185),
            (RepStyle(kind: .together, low: 8, high: 11, step: 2), [8, 8, 8], 185),
            (RepStyle(kind: .fixed, low: 5, high: 5), [5, 5, 5], 185),
        ]
        for (old, start, weight) in cases {
            let mapped = ProgressionSetup.migrated(old)
            #expect(mapped.exact)
            var a = sets(start, weight)
            var b = a
            for _ in 0..<6 {
                let before = try #require(Progression.styled(old, kit: bar, requested: a, actual: a))
                let after = try #require(Progression.styled(mapped.setup.style, kit: bar, requested: b, actual: b))
                #expect(before.sets == after.sets, "\(old.summary)")
                a = before.sets
                b = after.sets
            }
            // And a miss repeats under both.
            var short = sets(start, weight)
            short[2].reps -= 1
            let oldMiss = Progression.styled(old, kit: bar, requested: sets(start, weight), actual: short)
            let newMiss = Progression.styled(mapped.setup.style, kit: bar, requested: sets(start, weight), actual: short)
            #expect(oldMiss?.sets == newMiss?.sets)
        }
    }

    @Test func olderPlansAndLiftsDecodeAndKeepTheirRule() throws {
        let exercise = try #require(ExerciseLibrary.named("Bench Press"))
        var lift = Lift.planned(exercise, scheme: "3 × 8", weight: 135)
        lift.repStyle = RepStyle(kind: .together, low: 8, high: 12, step: 2)
        let plan = SavedPlan(name: "Upper", lifts: [lift.saved])
        let data = try JSONEncoder().encode(plan)
        let text = String(decoding: data, as: UTF8.self)
        // The old shape: no routine setup, no setup keys on the lift.
        #expect(!text.contains("progression") && !text.contains("addReps"))
        let back = try JSONDecoder().decode(SavedPlan.self, from: data)
        #expect(back.progression == nil)
        #expect(back.liftList.first?.repStyle == lift.repStyle)
        // A routine with a setup round-trips.
        var withSetup = plan
        withSetup.progression = ProgressionSetup(low: 10, high: 12, addWeight: 5, unit: .lb)
        let again = try JSONDecoder().decode(SavedPlan.self, from: JSONEncoder().encode(withSetup))
        #expect(again.progression == withSetup.progression)
        // An older style shown in the sheet stays as it is when only rest changes.
        var draft = ProgressionDraft(lift, routineDefault: nil)
        #expect(draft.legacy == lift.repStyle && draft.legacyExact)
        draft.rest = 150
        draft.restOrigin = .plan
        #expect(draft.result?.repStyle == lift.repStyle)
        #expect(draft.result?.restSeconds == 150)
    }

    @Test func theRoutineSetupFollowsUnlessALiftHasItsOwn() throws {
        try withPlainSettings {
            let exercise = try #require(ExerciseLibrary.named("Bench Press"))
            let plain = Lift.planned(exercise, scheme: "3 × 8", weight: 100)
            var own = Lift.planned(exercise, scheme: "3 × 8", weight: 100)
            own.repStyle = RepStyle(kind: .together, low: 8, high: 12, step: 2)
            let first = ProgressionSetup(low: 10, high: 12)
            let followed = plain.following(first, previous: nil)
            #expect(followed.follows(first))
            #expect(followed.reps == 10)
            #expect(own.following(first, previous: nil).repStyle == own.repStyle)
            // Changing the routine's setup moves the lifts that followed it.
            let second = ProgressionSetup(low: 8, high: 12, addReps: 2, addWeight: 5, unit: .lb)
            let moved = followed.following(second, previous: first)
            #expect(moved.follows(second))
            #expect(moved.reps == 8)
            // A lift with its own setup stays.
            let custom = try #require(plain.choosingStyle(ProgressionSetup(low: 5, high: 5).style, weight: 100, unit: .lb))
            #expect(!custom.follows(first))
            #expect(custom.following(second, previous: first).repStyle == custom.repStyle)
            // The sheet's preview plays the rule forward from today's weight.
            #expect(first.preview(for: plain, weight: 100) == ["100 lb × 10 → 11 → 12", "Then 105 lb × 10"])
        }
    }

    // MARK: Build 20: the suggested setup

    @Test func suggestionsFollowTheLiftAndTheRepsWritten() {
        // 5 × 5 on a heavy barbell lift: one target, weight each time.
        let five = SetupSuggestion.suggest(kind: .heavyBarbell, sets: 5, reps: 5, jump: 3.7)
        #expect(five.setup == ProgressionSetup(low: 5, high: 5))
        #expect(five.reason == "Written as 5 × 5: keep 5 reps and add weight each time every set hits.")
        // The empty bar's own 5 lb step (11%) is not a coarse one.
        #expect(SetupSuggestion.suggest(kind: .heavyBarbell, sets: 3, reps: 5, jump: 100.0 * 5 / 45).setup.isFixed)
        // 3 × 10 on a compound lift: 8 to 12.
        let ten = SetupSuggestion.suggest(kind: .compound, sets: 3, reps: 10, jump: 5)
        #expect(ten.setup == ProgressionSetup(low: 8, high: 12))
        #expect(ten.reason == "A compound lift: build 8 to 12 reps, then add weight.")
        // An accessory at 12: 12 to 15.
        #expect(SetupSuggestion.suggest(kind: .accessory, sets: 3, reps: 12, jump: 8).setup == ProgressionSetup(low: 12, high: 15))
        // The same accessory on 10 lb dumbbells, where the next pair is 50% heavier: 12 to 20.
        let light = SetupSuggestion.suggest(kind: .accessory, sets: 3, reps: 12, jump: 50)
        #expect(light.setup == ProgressionSetup(low: 12, high: 20))
        #expect(light.reason == "An accessory lift: build 12 to 20 reps, then add weight. The next weight up is 50% heavier, so the range runs to 20.")
        // A coarse step never gets one fixed target.
        let coarse = SetupSuggestion.suggest(kind: .compound, sets: 3, reps: 5, jump: 25)
        #expect(coarse.setup == ProgressionSetup(low: 5, high: 13))
        #expect(SetupSuggestion.repsToBridge(low: 12, jump: 50) == 33)
        #expect(SetupSuggestion.repsToBridge(low: 8, jump: 10) == 12)
        // Body weight and assisted lifts: reps first.
        let body = SetupSuggestion.suggest(kind: .bodyweight, sets: 3, reps: 8, jump: nil)
        #expect(body.setup == ProgressionSetup(low: 8, high: 12))
        #expect(body.reason.hasPrefix("No weight to add: build 8 to 12 reps"))
        #expect(SetupSuggestion.suggest(kind: .assisted, sets: 3, reps: 5, jump: nil).setup == ProgressionSetup(low: 5, high: 8))
        // For any reps and any step: a valid setup whose range holds the reps written.
        let jumps: [Double?] = [nil, 4, 12.5, 20, 100, 900]
        for kind in SetupSuggestion.Kind.allCases {
            for reps in [1, 5, 6, 7, 8, 12, 13, 15, 16, 20, 21, 60, 100] {
                for jump in jumps {
                    let made = SetupSuggestion.suggest(kind: kind, sets: 3, reps: reps, jump: jump)
                    #expect(made.setup.isValid && made.setup.style.isValid(count: 3), "\(kind) \(reps)")
                    #expect(made.setup.low <= reps && reps <= made.setup.high, "\(kind) \(reps)")
                    #expect(!made.reason.isEmpty)
                }
            }
        }
    }

    @Test func suggestionKindsComeFromTheLibrary() throws {
        let expected: [(String, SetupSuggestion.Kind)] = [
            ("Back Squat", .heavyBarbell), ("Deadlift", .heavyBarbell), ("Barbell Row", .heavyBarbell),
            ("Barbell Curl", .accessory), ("Hip Thrust", .accessory), ("DB Bench Press", .compound),
            ("Lat Pulldown", .compound), ("Leg Press", .compound), ("DB Walking Lunge", .compound),
            ("Lateral Raise", .accessory), ("Leg Extension", .accessory), ("Suitcase Carry", .accessory),
            ("Push-Up", .bodyweight), ("Assisted Pull-Up", .assisted), ("Weighted Dip", .compound),
        ]
        for (name, kind) in expected {
            let e = try #require(ExerciseLibrary.named(name))
            #expect(SetupSuggestion.kind(pattern: e.pattern, equipment: e.equipment) == kind, "\(name)")
        }
        // A lift the library does not know goes by its equipment.
        #expect(SetupSuggestion.kind(pattern: nil, equipment: .barbell) == .heavyBarbell)
        #expect(SetupSuggestion.kind(pattern: nil, equipment: .machine) == .compound)
        #expect(SetupSuggestion.kind(pattern: nil, equipment: .bodyweight) == .bodyweight)
        // Every library lift gets a valid suggestion at its own default reps.
        for e in ExerciseLibrary.all {
            let kind = SetupSuggestion.kind(pattern: e.pattern, equipment: e.equipment)
            let made = SetupSuggestion.suggest(kind: kind, sets: e.defaultSets, reps: e.defaultReps, jump: nil)
            #expect(made.setup.isValid, "\(e.name)")
        }
    }

    @Test func theSheetOffersTheSuggestionAndOnlyWritesItWhenTaken() throws {
        try withPlainSettings {
            let bench = try #require(ExerciseLibrary.named("Bench Press"))
            let lift = Lift.planned(bench, scheme: "3 × 10", weight: 100)
            var draft = ProgressionDraft(lift, routineDefault: nil)
            #expect(draft.suggestion.setup == ProgressionSetup(low: 8, high: 12))
            // Opening the sheet and saving without taking it writes no rule.
            let untouched = try #require(draft.result)
            #expect(untouched.repStyle == nil)
            #expect(untouched.reps == 10)
            draft.useSuggestion()
            let taken = try #require(draft.result)
            #expect(taken.follows(ProgressionSetup(low: 8, high: 12)))
            #expect(taken.reps == 8)
            #expect(taken.today == 100)
            // 5 × 5 opens on one target at 5, which is also its suggestion:
            // still nothing is written until the suggestion is taken.
            let five = Lift.planned(bench, scheme: "5 × 5", weight: 135)
            var fixed = ProgressionDraft(five, routineDefault: nil)
            #expect(fixed.setup == fixed.suggestion.setup)
            let plain = try #require(fixed.result)
            #expect(plain.repStyle == nil)
            fixed.useSuggestion()
            #expect(fixed.result?.follows(ProgressionSetup(low: 5, high: 5)) == true)
            // The routine sheet's one tap: only a lift with no rule takes its suggestion.
            var own = lift
            own.repStyle = RepStyle(kind: .together, low: 8, high: 12, step: 2)
            #expect(own.takingSuggestion().repStyle == own.repStyle)
            #expect(lift.takingSuggestion().follows(ProgressionSetup(low: 8, high: 12)))
            #expect(five.takingSuggestion().follows(ProgressionSetup(low: 5, high: 5)))
        }
    }

    @Test func setupSummariesAndSharing() throws {
        #expect(ProgressionSetup(low: 10, high: 12).summary == "10–12 reps · +1 rep · next step")
        #expect(ProgressionSetup(low: 8, high: 12, addReps: 2, addWeight: 5, unit: .lb).summary == "8–12 reps · +2 reps · +5 lb")
        #expect(ProgressionSetup(low: 5, high: 5, addWeight: 2.5, unit: .kg).summary == "5 reps · +2.5 kg")
        #expect(Progression.setsPhrase(3) == "on all three sets")
        #expect(Progression.setsPhrase(2) == "on both sets")
        // A setup is shareable; a personal pace is not.
        let setup = ProgressionSetup(low: 10, high: 12).style
        let item = SharedRoutine.Item(id: "a", name: "Bench Press", sets: 3, reps: 10, rest: 120, weight: nil, repStyle: setup.shared)
        let url = try #require(SharedRoutine(name: "Upper", from: "Sam", items: [item]).url)
        #expect(SharedRoutine(url: url)?.items.first?.repStyle == setup.shared)
    }
}
#endif
