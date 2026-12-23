#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Kilograms: one stored unit (whole pounds), shown and typed on the
/// half-kilo grid with no drift, kilogram plates and bars, kilogram steps
/// for programs and progression, and the words. Every check passes its unit
/// explicitly: the app's setting (`Units.current`) is pounds in the test
/// host and is never changed here, so suites running beside these see the
/// app as it always was.
@MainActor
@Suite("Weight units")
struct WeightUnitTests {
    // MARK: Converting

    @Test func poundsAreUntouched() {
        #expect(Units.value(225, .lb) == 225)
        #expect(Units.pounds(225, .lb) == 225)
        #expect(Units.number(225, .lb) == "225")
        #expect(Units.text(225, .lb) == "225 lb")
        #expect(Units.total(41_200, .lb) == 41_200.formatted())
        #expect(Units.gap(235, 230, .lb) == "5")
    }

    @Test func kilogramsAreStoredAsTheNearestWholePound() {
        #expect(Units.pounds(100, .kg) == 220)
        #expect(Units.pounds(102.5, .kg) == 226)
        #expect(Units.pounds(20, .kg) == 44)
        #expect(Units.pounds(1.25 * 2 + 20, .kg) == 50)
    }

    /// 100 kg reads back as 100, not 99.8.
    @Test func aHundredKilogramsReadsBackAsAHundred() {
        let stored = Units.pounds(100, .kg)
        #expect(Units.value(stored, .kg) == 100)
        #expect(Units.number(stored, .kg) == "100")
        #expect(Units.text(stored, .kg) == "100 kg")
    }

    /// Every half kilo from 0 to 500 survives being stored and read back,
    /// and again, and again: no drift, however many times it's saved.
    @Test func everyHalfKiloRoundTripsWithNoDrift() {
        var kilos = 0.0
        while kilos <= 500 {
            var stored = Units.pounds(kilos, .kg)
            for _ in 0..<5 {
                let shown = Units.value(stored, .kg)
                #expect(shown == kilos, "\(kilos) kg read back as \(shown)")
                stored = Units.pounds(shown, .kg)
            }
            kilos += 0.5
        }
    }

    /// A pound weight from before kilograms existed reads on the grid.
    @Test func oldPoundWeightsReadOnTheHalfKilo() {
        #expect(Units.value(225, .kg) == 102)
        #expect(Units.value(135, .kg) == 61)
        #expect(Units.value(45, .kg) == 20.5)
        #expect(Units.number(226, .kg) == "102.5")
    }

    @Test func totalsAreWholeKilograms() {
        #expect(Units.whole(100_000, .kg) == 45_359)
        #expect(Units.whole(0, .kg) == 0)
    }

    @Test func gapsAreBetweenShownNumbers() {
        // 102.5 against 100: the kilograms shown, not the pounds stored.
        #expect(Units.gap(Units.pounds(102.5, .kg), Units.pounds(100, .kg), .kg) == "2.5")
        #expect(Units.gap(Units.pounds(100, .kg), Units.pounds(105, .kg), .kg) == "5")
        #expect(Units.adding(2.5, to: Units.pounds(100, .kg), .kg) == Units.pounds(102.5, .kg))
    }

    @Test func numbersTrimTheirZeros() {
        #expect(Units.trim(100) == "100")
        #expect(Units.trim(102.5) == "102.5")
        #expect(Units.trim(1.25) == "1.25")
        #expect(Units.trim(-2.5) == "-2.5")
        #expect(Units.trim(-0.5) == "-0.5")
        #expect(Units.trim(0) == "0")
    }

    // MARK: Typing

    @Test func kilogramsTypeAPointThenZeroOrFive() {
        #expect(Units.accepts(".", after: "102", .kg))
        #expect(Units.accepts("5", after: "102.", .kg))
        #expect(Units.accepts("0", after: "102.", .kg))
        #expect(!Units.accepts("3", after: "102.", .kg))
        #expect(!Units.accepts("5", after: "102.5", .kg))
        #expect(!Units.accepts(".", after: "10.", .kg))
        #expect(!Units.accepts(".", after: "102", .lb))
        #expect(!Units.accepts("1", after: "1025", .lb))
        #expect(Units.typed("102.", .kg) == 102)
        #expect(Units.typed("102.5", .kg) == 102.5)
        #expect(Units.typed("225", .lb) == 225)
        #expect(Units.typed("", .kg) == nil)
    }

    @Test func theRegionPicksTheFirstUnit() {
        #expect(WeightUnit.forRegion(Locale(identifier: "en_US")) == .lb)
        #expect(WeightUnit.forRegion(Locale(identifier: "en_GB")) == .kg)
        #expect(WeightUnit.forRegion(Locale(identifier: "de_DE")) == .kg)
    }

    // MARK: Plates

    @Test func kilogramPlatesLoadExactly() {
        let side = Plates.perSide(102.5, bar: KiloKit.bar, plates: KiloKit.plates)
        #expect(side.left < 0.001)
        #expect(abs(side.list.reduce(0, +) * 2 + KiloKit.bar - 102.5) < 0.001)
        #expect(side.list.count == 3)
        let sixty = Plates.perSide(60, bar: KiloKit.bar, plates: KiloKit.plates)
        #expect(sixty.list == [20])
        let bar = Plates.perSide(20, bar: KiloKit.bar, plates: KiloKit.plates)
        #expect(bar.list.isEmpty)
    }

    /// 1.25s make a 2.5 kg jump; pound plates keep their 2.5 lb grain.
    @Test func thePlateGrainFollowsTheSmallestPlate() {
        #expect(SmartSets.grain(KiloKit.plates) == 1.25)
        #expect(SmartSets.grain(Loading.allPlates) == 2.5)
        #expect(SmartSets.fewestPlates(perSide: 41.25, plates: KiloKit.plates)?.reduce(0, +) == 41.25)
        #expect(SmartSets.fewestPlates(perSide: 1.25, plates: KiloKit.plates) == [1.25])
    }

    /// Warm-ups for a kilogram bar sit on its 2.5 kg grid, climb, and stay
    /// under the working weight.
    @Test func kilogramBarWarmupsAreLoadable() {
        let working = Units.pounds(140, .kg)
        let list = SmartSets.warmups(working: working, reps: 5, kind: .rackBarbell, bar: KiloKit.bar, plates: KiloKit.plates,
                                     step: 6, rack: nil, unit: .kg)
        #expect(!list.isEmpty)
        #expect(list.first?.plates == "Bar")
        #expect(Units.value(list.first?.weight ?? 0, .kg) == 20)
        var last = 0.0
        for w in list {
            let kilos = Units.value(w.weight, .kg)
            #expect(abs((kilos / 2.5).rounded() * 2.5 - kilos) < 0.001, "\(kilos) kg isn't on the 2.5 grid")
            #expect(kilos > last)
            #expect(kilos < 140)
            last = kilos
        }
    }

    // MARK: Dumbbells

    @Test func aKilogramRackKeepsItsSizes() {
        let rack = DumbbellRack.standardKg
        #expect(rack.unit == .kg)
        #expect(rack.owned.count == 20)
        for (tenths, pounds) in zip(rack.owned, rack.pounds) {
            #expect(rack.tenths(forPounds: pounds) == tenths)
        }
        #expect(rack.commonStepTenths == 25)
        #expect(rack.summary == "2.5 to 50 kg, every 2.5")
        // A half size goes on; a quarter doesn't.
        var mine = rack
        let half = mine.add(525)
        let quarter = mine.add(512)
        #expect(half)
        #expect(!quarter)
        #expect(mine.owned.contains(525))
        #expect(!mine.owned.contains(512))
        // The pound rack reads as it always did.
        #expect(DumbbellRack.standard.summary == "5 to 120 lb, every 5")
    }

    // MARK: Steps

    @Test func progressionStepsInKilograms() {
        let kit = Progression.Kit(equipment: .barbell, step: 6, rack: .standardKg, bells: [], unit: .kg, kiloStep: 2.5)
        let up = Progression.up(.init(weight: Units.pounds(100, .kg), reps: 5), kit: kit)
        #expect(Units.value(up.weight, .kg) == 102.5)
        let down = Progression.down(.init(weight: Units.pounds(100, .kg), reps: 5), kit: kit)
        #expect(Units.value(down.weight, .kg) == 95)
        #expect(Progression.changeText(from: .init(weight: Units.pounds(100, .kg), reps: 5), to: up, kit: kit) == "Up 2.5 kg")
        // An old pound weight goes up onto the grid: 225 lb (102 kg) to 102.5.
        let fromOld = Progression.up(.init(weight: 225, reps: 5), kit: kit)
        #expect(Units.value(fromOld.weight, .kg) == 102.5)
        let machine = Progression.Kit(equipment: .machine, step: 11, rack: .standardKg, bells: [], unit: .kg, kiloStep: 5)
        // One 5 kg pin from 40 is 12.5%, and the stack's first step (build 19).
        #expect(Units.value(Progression.up(.init(weight: Units.pounds(40, .kg), reps: 10), kit: machine).weight, .kg) == 45)
    }

    @Test func programsJumpInKilograms() {
        var inputs = ProgramEngine.Inputs.fresh
        inputs.unit = .kg
        // 5 lb is 2.5 kg, 10 lb is 5 kg, as whole pounds the grid then snaps.
        #expect(ProgramEngine.increment(5, inputs) == 6)
        #expect(ProgramEngine.increment(10, inputs) == 11)
        #expect(ProgramEngine.increment(5, .fresh) == 5)
        guard let bench = ExerciseLibrary.named("Bench Press"), let row = ExerciseLibrary.named("Seated Cable Row") else {
            Issue.record("library lifts missing")
            return
        }
        let start = Units.pounds(100, .kg)
        // A linear step from 100 kg lands on 102.5, never 102.3.
        let next = ProgramEngine.snap(start + ProgramEngine.increment(5, inputs), bench, inputs)
        #expect(Units.value(next, .kg) == 102.5)
        #expect(ProgramEngine.heavier(start, bench, inc: 0, inputs).map { Units.value($0, .kg) } == 102.5)
        #expect(ProgramEngine.lighterStep(start, bench, inputs).map { Units.value($0, .kg) } == 97.5)
        // Never under the 20 kg bar, and the pin is a kilogram pin.
        #expect(Units.value(ProgramEngine.snap(20, bench, inputs), .kg) == 20)
        #expect(Units.value(ProgramEngine.snap(Units.pounds(41, .kg), row, inputs), .kg) == 40)
        // Pounds are as they always were.
        #expect(ProgramEngine.snap(227, bench, .fresh) == 225)
    }

    @Test func programRoundingInKilograms() {
        #expect(ProgramMath.round(227, step: 5, unit: .lb) == 225)
        #expect(Units.value(ProgramMath.round(227, step: 5, unit: .kg), .kg) == 102.5)
        #expect(Units.value(ProgramMath.round(227, step: 10, unit: .kg), .kg) == 105)
        let wave = ProgramMath.endWave(lift: "Bench", lower: false, tm: Units.pounds(100, .kg), topReps: 5, unit: .kg)
        #expect(Units.value(wave.new, .kg) == 102.5)
        let lower = ProgramMath.endWave(lift: "Squat", lower: true, tm: Units.pounds(140, .kg), topReps: 5, unit: .kg)
        #expect(Units.value(lower.new, .kg) == 145)
        #expect(ProgramMath.endWave(lift: "Bench", lower: false, tm: 225, topReps: 5, unit: .lb).new == 230)
    }

    // MARK: Words

    @Test func liftWordsInKilograms() {
        guard let bench = ExerciseLibrary.named("Bench Press"), let press = ExerciseLibrary.named("DB Bench Press") else {
            Issue.record("library lifts missing")
            return
        }
        let bar = Lift.planned(bench, scheme: "5 × 5", weight: 225)
        let pair = Lift.planned(press, scheme: "3 × 10", weight: 50)
        #expect(bar.weightText(Units.pounds(102.5, .kg), unit: .kg) == "102.5 kg")
        #expect(pair.weightText(Units.pounds(22.5, .kg), unit: .kg) == "22.5 kg each hand")
        #expect(bar.weightHeader(.kg) == "KG")
        #expect(pair.weightHeader(.kg) == "KG EACH")
        #expect(bar.weightText(225, unit: .lb) == "225 lb")
        #expect(bar.weightHeader(.lb) == "LB")
        let line = LastTimeLine.make(field: .weight, value: Units.pounds(102.5, .kg), last: Units.pounds(100, .kg),
                                     kit: .barbell, liftIsNew: false, setNumber: 1, unit: .kg)
        #expect(line.text == "2.5 kg over last time")
        #expect(LiftHistory.shownSet("225×6", .kg) == "102×6")
        #expect(LiftHistory.shownSet("225×6", .lb) == "225×6")
        #expect(TrainingProgram.inUnit("Add 5 lb a session upper body and 10 lb lower body.", .kg)
                == "Add 2.5 kg a session upper body and 5 kg lower body.")
    }

    /// The CSV says both units in its header and every row.
    @Test func theExportCarriesKilograms() throws {
        let sets = [LoggedSet(lift: "Bench Press", date: TestDay.one, position: 0, weight: 220, reps: 5,
                              repsRight: nil, rpe: nil, record: false)]
        let csv = try #require(WorkoutExport.csv(sets: sets, logs: []))
        let lines = csv.components(separatedBy: "\n")
        #expect(lines.first == WorkoutExport.header)
        #expect(lines.first?.contains("weight_lb") == true)
        #expect(lines.first?.contains("weight_kg") == true)
        #expect(lines.count == 2)
        #expect(lines[1].hasSuffix(",\"Bench Press\",1,220,5,,,100,,"))
    }
}
#endif
