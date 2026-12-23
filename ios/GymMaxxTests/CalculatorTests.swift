#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

private func near(_ a: Double?, _ b: Double, _ tolerance: Double = 0.001) -> Bool {
    guard let a else { return false }
    return abs(a - b) <= tolerance
}

/// The formulas behind Macros, Body fat, FFMI and One-rep max, against
/// values worked out by hand.
@MainActor
@Suite("Calculator formulas")
struct CalcMathTests {
    @Test func macrosSplitTheDay() throws {
        // 2,500 kcal for an 80 kg, 180 cm man maintaining: protein is the
        // calculator's big number, 155 g; a quarter of the energy as fat
        // (69 g, so 70), and the rest as carbs (1,250 kcal, 312.5 g, so 315).
        let protein = try #require(ProteinEstimate(weightKg: 80, heightCm: 180, sex: .male, goal: .maintain))
        let split = try #require(MacroSplit(kcal: 2500, protein: protein))
        #expect(split.protein == 155)
        #expect(split.fat == 70)
        #expect(split.carbs == 315)
        #expect(near(split.shares.reduce(0, +), 1, 0.000_001))
        #expect(MacroSplit(kcal: 0, protein: protein) == nil)
    }

    @Test func proteinNeverPushesCarbsUnderZero() throws {
        let protein = try #require(ProteinEstimate(weightKg: 200, heightCm: 200, sex: .male, goal: .cut))
        let split = try #require(MacroSplit(kcal: 1000, protein: protein))
        #expect(split.protein == 100)
        #expect(split.fat == 30)
        #expect(split.carbs == 85)
    }

    @Test func tapeBodyFatMatchesTheNavyMethod() {
        #expect(NavyBodyFat.percent(sex: .male, heightCm: 178, neckCm: 39, waistCm: 85, hipsCm: nil) == 15.7)
        #expect(NavyBodyFat.percent(sex: .female, heightCm: 165, neckCm: 33, waistCm: 74, hipsCm: 98) == 27.9)
        // Sex left out: the middle of 15.39 and 29.09.
        #expect(NavyBodyFat.percent(sex: nil, heightCm: 170, neckCm: 36, waistCm: 80, hipsCm: 100) == 22.2)
    }

    @Test func tapeBodyFatNeedsSizesThatFit() {
        #expect(NavyBodyFat.percent(sex: .male, heightCm: 178, neckCm: 39, waistCm: nil, hipsCm: nil) == nil)
        #expect(NavyBodyFat.percent(sex: .male, heightCm: nil, neckCm: 39, waistCm: 85, hipsCm: nil) == nil)
        // A waist no bigger than the neck is a typo.
        #expect(NavyBodyFat.percent(sex: .male, heightCm: 178, neckCm: 39, waistCm: 39, hipsCm: nil) == nil)
        // Women, and the middle, need hips.
        #expect(NavyBodyFat.percent(sex: .female, heightCm: 165, neckCm: 33, waistCm: 74, hipsCm: nil) == nil)
        #expect(NavyBodyFat.percent(sex: nil, heightCm: 165, neckCm: 33, waistCm: 74, hipsCm: nil) == nil)
        // Never under what a body-fat entry can hold.
        #expect(NavyBodyFat.percent(sex: .male, heightCm: 200, neckCm: 45, waistCm: 60, hipsCm: nil) == 2)
    }

    @Test func leanIndexAdjustsToOneHeight() throws {
        // 81 kg at 15%: 68.85 kg lean. At 1.8 m the two are the same.
        let tall = try #require(LeanIndex(weightKg: 81, heightCm: 180, bodyFat: 15))
        #expect(near(tall.leanKg, 68.85))
        #expect(near(tall.raw, 21.25))
        #expect(near(tall.adjusted, 21.25))
        let short = try #require(LeanIndex(weightKg: 81, heightCm: 170, bodyFat: 15))
        #expect(near(short.raw, 23.8235))
        #expect(near(short.adjusted, 24.4335))
        #expect(LeanIndex(weightKg: 81, heightCm: 180, bodyFat: nil) == nil)
        #expect(LeanIndex(weightKg: nil, heightCm: 180, bodyFat: 15) == nil)
    }

    @Test func oneRepMaxByBothFormulas() throws {
        // 225 for 5: Epley 262.5, Brzycki 253.125.
        let set = try #require(OneRepMax(weight: 225, reps: 5))
        #expect(near(set.epley, 262.5))
        #expect(near(set.brzycki, 253.125))
        #expect(near(set.load(80, step: 5), 210))
        // A single is its own max either way.
        let single = try #require(OneRepMax(weight: 100, reps: 1))
        #expect(near(single.epley, 100))
        #expect(near(single.brzycki, 100))
        #expect(OneRepMax(weight: 100, reps: 0) == nil)
        #expect(OneRepMax(weight: 100, reps: 16) == nil)
        #expect(OneRepMax(weight: nil, reps: 5) == nil)
    }
}

/// What the calculators open on, and what typing does.
@MainActor
@Suite("Calculator inputs")
struct CalcInputTests {
    private func input(_ units: BodyUnits = .imperial) -> CalcInput {
        var i = CalcInput(units: units)
        i.values[.height] = units == .imperial ? 71 : 180
        i.values[.weight] = units == .imperial ? 184.6 : 80
        i.sex = .male
        return i
    }

    private func store(_ defaults: UserDefaults, _ units: BodyUnits) -> BodyStore {
        BodyStore(defaults: defaults, units: units, health: FakeBodyHealth())
    }

    @Test func resultsFollowWhatIsOnScreen() {
        #expect(input().energy?.kcal(.maintain) == 2820)
        // 80 kg, 180 cm man: 155 g to maintain, the top of 125–175 to lean bulk.
        #expect(input(.metric).protein(.maintain)?.grams == 155)
        #expect(input(.metric).protein(.leanBulk)?.grams == 175)
        #expect(input(.metric).protein(.leanBulk)?.range == 125...175)
        // Macros counts the big number for its own goal.
        #expect(input(.metric).macros(.gain)?.protein == 175)
        // 80 ÷ 1.8².
        #expect(near(input(.metric).bmi, 24.691))
        var lean = input(.metric)
        lean.values[.bodyFat] = 20
        #expect(lean.energy?.formula == .katch)
        #expect(lean.energy?.kcal(.maintain) == 2720)
    }

    @Test func missingInputsAreNamed() {
        var i = CalcInput(units: .imperial)
        #expect(i.energy == nil && i.bmi == nil && i.protein(.maintain) == nil && i.macros(.maintain) == nil)
        #expect(i.missing([.weight, .height]) == "Add your weight")
        i.values[.weight] = 180
        #expect(i.missing([.weight, .height]) == "Add your height")
        // Protein needs a height now (build 27): its lean-mass cap is by height.
        #expect(i.protein(.maintain) == nil)
        // Energy needs a height too.
        #expect(i.energy == nil)
        i.values[.height] = 70
        #expect(i.protein(.maintain) != nil)
    }

    @Test func stepsStayOnTheGridAndInRange() {
        var i = input()
        i.move(.weight, up: true)
        #expect(i.values[.weight] == 185)
        i.move(.weight, up: true)
        #expect(i.values[.weight] == 186)
        i.move(.height, up: true)
        #expect(i.text(.height) == "6′0″")
        i.values[.age] = 100
        #expect(!i.canStep(.age, up: true))
        i.move(.age, up: true)
        #expect(i.values[.age] == 100)
        // Nothing to step from.
        #expect(!i.canStep(.waist, up: true))
        var metric = input(.metric)
        metric.move(.weight, up: false)
        #expect(metric.values[.weight] == 79.5)
        #expect(metric.unit(.height) == "cm")
    }

    @Test func heightIsTypedAsItsDigits() {
        var d = CalcDraft(71, field: .height, units: .imperial)
        #expect(d.display == "5′11″")
        // The first digit starts over.
        for key in ["6", "2"] { d.press(key) }
        #expect(d.display == "6′2″")
        #expect(d.value == 74)
        var ten = CalcDraft(nil, field: .height, units: .imperial)
        for key in ["5", "1", "0"] { ten.press(key) }
        #expect(ten.value == 70)
        // There is no 5′13″.
        var bad = CalcDraft(nil, field: .height, units: .imperial)
        for key in ["5", "1", "3"] { bad.press(key) }
        #expect(bad.value == nil)
        var cm = CalcDraft(180, field: .height, units: .metric)
        for key in ["1", "7", "5", ".", "5"] { cm.press(key) }
        #expect(cm.value == 175.5)
    }

    @Test func weightKeepsTwoDecimals() {
        var d = CalcDraft(184.6, field: .weight, units: .imperial)
        #expect(d.display == "184.6")
        for key in ["1", "3", "7", ".", "7", "8"] { d.press(key) }
        #expect(d.value == 137.78)
        let third = d.press("9")
        #expect(!third)
        d.press("⌫")
        #expect(d.value == 137.7)
        var age = CalcDraft(30, field: .age, units: .imperial)
        let point = age.press(".")
        #expect(!point)
        age.press("⌫")
        #expect(age.value == nil)
        #expect(age.display == "–")
    }

    @Test func opensOnTheLatestWeighInNotTheTrend() throws {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let body = store(scratch.defaults, .imperial)
        for (back, lb) in [(9, 190.0), (5, 188.0), (2, 186.0), (1, 181.3)] {
            try #require(body.addWeight(kilograms: lb * BodyUnits.kgPerLb, at: Date.now.addingTimeInterval(Double(-back) * 86_400)) != nil)
        }
        let known = CalcInput.known(store: body, stats: BodyStats(weightLb: 187, heightCm: 180.3, male: true), sample: false,
                                    details: nil, liftUnit: .lb)
        #expect(known.values[.weight] == 181.3)
        #expect(known.text(.height) == "5′11″")
        #expect(known.sex == .male)
        #expect(known.values[.age] == 30)
        // The trend is somewhere else, so this says something.
        let trend = try #require(body.trend)
        #expect(BodyFormat.one(body.units.mass(trend)) != "181.3")
    }

    @Test func tapeNumbersAndDetailsFillTheRest() throws {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let body = store(scratch.defaults, .metric)
        #expect(body.addMeasurements([.neck: 39, .waist: 85, .bodyFat: 17.8]).count == 3)
        let details = CalcDetails.Saved(age: 41, heightCm: 178, sex: .female, activity: TDEE.Activity.light.rawValue)
        let known = CalcInput.known(store: body, stats: BodyStats(male: true), sample: false, details: details, liftUnit: .kg)
        #expect(known.values[.neck] == 39)
        #expect(known.values[.waist] == 85)
        #expect(known.values[.hips] == nil)
        #expect(known.values[.bodyFat] == 17.8)
        #expect(known.values[.height] == 178)
        // What you asked to be remembered beats Apple Health.
        #expect(known.sex == .female)
        #expect(known.age == 41)
        #expect(known.activity == .light)
    }

    @Test func aLateReadingOnlyFillsWhatIsEmpty() {
        var page = input()
        page.values[.height] = nil
        page.sexPicked = true
        page.sex = .female
        var late = input()
        late.values[.weight] = 200
        page.fill(from: late)
        #expect(page.values[.height] == 71)
        #expect(page.values[.weight] == 184.6)
        #expect(page.sex == .female)
        // Another unit's numbers never land on this page.
        var empty = CalcInput(units: .metric)
        empty.fill(from: late)
        #expect(empty.values[.weight] == nil)
    }

    @Test func detailsAreSavedOnlyWhenAsked() {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let details = CalcDetails(defaults: scratch.defaults)
        #expect(details.saved == nil)
        var i = input()
        i.values[.age] = 44
        // Changing an input writes nothing.
        #expect(CalcDetails(defaults: scratch.defaults).saved == nil)
        details.save(i.details)
        let again = CalcDetails(defaults: scratch.defaults)
        #expect(again.saved == i.details)
        #expect(again.saved?.age == 44)
        scratch.defaults.removeObject(forKey: CalcDetails.key)
        again.reload()
        #expect(again.saved == nil)
    }

    @Test func tilesShowYourNumberOrWhatIsMissing() {
        let none = CalcFacts(input: CalcInput(units: .imperial), lifts: [])
        #expect(none[.maintenance].value == nil)
        #expect(none[.maintenance].caption == "Add your weight")
        #expect(none[.protein].value == nil)
        #expect(!none.kinds.contains(.ffmi))
        var i = input()
        i.values[.bodyFat] = 17.8
        let known = CalcFacts(input: i, lifts: [])
        #expect(known[.maintenance].value != nil)
        #expect(known[.bodyFat].value == "17.8%")
        #expect(known[.bodyFat].spoken == "17.8 percent")
        #expect(known.kinds == CalcKind.allCases)
    }
}

/// Body weight's words and the measurement pages' numbers.
@MainActor
@Suite("Health's body cards")
struct BodyCardTests {
    private func store(_ defaults: UserDefaults, _ units: BodyUnits = .imperial) -> BodyStore {
        BodyStore(defaults: defaults, units: units, health: FakeBodyHealth())
    }

    private func ago(_ days: Int) -> Date { Date.now.addingTimeInterval(Double(-days) * 86_400) }

    @Test func oneWeighInHasNoTrend() throws {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let body = store(scratch.defaults)
        #expect(HltWeight.trendLine(body) == nil)
        try #require(body.addWeight(kilograms: 182.4 * BodyUnits.kgPerLb, at: ago(1)) != nil)
        #expect(HltWeight.trendLine(body) == nil)
        #expect(HltWeight.pace(body) == nil)
        try #require(body.addWeight(kilograms: 180 * BodyUnits.kgPerLb, at: ago(0)) != nil)
        // The headline is the weigh-in as typed; the trend is its own line.
        #expect(body.latest.map { BodyFormat.one(body.units.mass($0.value)) } == "180.0")
        #expect(HltWeight.trendLine(body)?.hasPrefix("Trend ") == true)
    }

    @Test func aWeightReadsBackAsTyped() throws {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        for units in BodyUnits.allCases {
            let body = store(scratch.defaults, units)
            for typed in ["80.1", "137.8", "184.6", "200.5"] {
                let shown = try #require(Double(typed))
                let entry = try #require(body.addWeight(kilograms: units.kilograms(shown), at: ago(0)))
                let saved = try #require(body.weight(entry.id))
                #expect(BodyFormat.one(units.mass(saved.kilograms)) == typed)
            }
        }
    }

    @Test func theCardShowsWhatMovedMost() throws {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let body = store(scratch.defaults, .metric)
        #expect(MsrFacts.newest(body) == nil)
        #expect(body.addMeasurements([.waist: 86, .chest: 105], at: ago(20)).count == 2)
        #expect(body.addMeasurements([.waist: 84, .chest: 105.5], at: ago(2)).count == 2)
        let fact = try #require(MsrFacts.newest(body))
        #expect(fact.site == .waist)
        #expect(fact.text == "84.0 cm")
        #expect(near(fact.change, -2))
        // A newer part takes the card, even with nothing to compare.
        #expect(body.addMeasurements([.leftArm: 38], at: ago(0)).count == 1)
        let arm = try #require(MsrFacts.newest(body))
        #expect(arm.title == "Left bicep")
        #expect(arm.change == nil)
        #expect(arm.changeText() == "Today")
    }

    @Test func changeMatchesTheNumbersOnScreen() throws {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let body = store(scratch.defaults, .imperial)
        // 33.96 and 33.54 in read 34.0 and 33.5: a change of 0.5, not 0.4.
        #expect(body.addMeasurements([.waist: 33.96 * 2.54], at: ago(9)).count == 1)
        #expect(body.addMeasurements([.waist: 33.54 * 2.54], at: ago(1)).count == 1)
        let fact = try #require(MsrFacts.fact(.waist, body))
        #expect(fact.number == "33.5")
        #expect(near(fact.change, -0.5))
        #expect(fact.changeText().hasPrefix("\u{2212}0.5 since "))
    }

    @Test func everySiteHasOnePlaceInTheOrder() {
        #expect(MsrWords.sites.count == BodySite.allCases.count)
        #expect(Set(MsrWords.sites) == Set(BodySite.allCases))
        #expect(MsrWords.title(BodyPart.arm) == "Biceps")
        #expect(MsrWords.title(BodySite.rightThigh) == "Right thigh")
        #expect(MsrWords.tip(.waist) == "At your navel, relaxed, after a normal breath out")
    }
}
#endif
