#if DEBUG
import CoreGraphics
import Foundation
import Testing
@testable import GymMaxx

/// Build 26's plate panel: what each bar weighs, which bar a lift is on,
/// loads your plates can't make, and logged rows joining into one block.
@MainActor
@Suite("Plate panel")
struct LoadDockTests {
    /// Runs `body` with these settings in place of the app's, put back after.
    private func withKit(_ unit: WeightUnit, _ values: [String: Any?] = [:], _ body: () throws -> Void) rethrows {
        let d = UserDefaults.standard
        var all: [String: Any?] = [Units.key: unit.rawValue, LiftBars.key: nil, Loading.barKey: nil, Loading.barKgKey: nil,
                                   Loading.platesKey: nil, Loading.platesKgKey: nil]
        for (k, v) in values { all[k] = v }
        let before: [String: Any?] = Dictionary(uniqueKeysWithValues: all.keys.map { ($0, d.object(forKey: $0)) })
        func put(_ set: [String: Any?]) {
            for (k, v) in set {
                if let v { d.set(v, forKey: k) } else { d.removeObject(forKey: k) }
            }
        }
        put(all)
        defer { put(before) }
        try body()
    }

    // MARK: Bars

    @Test func everyBarHasItsWeightInBothUnits() {
        #expect(BarType.allCases.map { $0.weight(.lb) } == [45, 35, 25, 55])
        #expect(BarType.allCases.map { $0.weight(.kg) } == [20, 15, 7.5, 25])
    }

    @Test func aLiftUsesTheSettingsBarUntilYouPickOne() {
        withKit(.lb, [Loading.barKey: 35.0]) {
            #expect(LiftBars.bar(id: "bb-bench") == LiftBar(type: .short, weight: 35))
            LiftBars.choose(.of(.standard, .lb), id: "bb-bench")
            #expect(LiftBars.bar(id: "bb-bench").type == .standard)
            // Only that lift: the rest stay on the bar in Settings.
            #expect(LiftBars.bar(id: "bb-squat").type == .short)
            #expect(Loading.bar == 35)
        }
    }

    @Test func ezLiftsStayOnTheEZBar() throws {
        let curl = try #require(ExerciseLibrary.named("EZ-Bar Curl"))
        let bench = try #require(ExerciseLibrary.named("Bench Press"))
        withKit(.lb) {
            #expect(LiftBars.bar(for: Lift.fresh(curl)) == LiftBar(type: .ez, weight: 25))
            #expect(LiftBars.bar(for: Lift.fresh(bench)) == LiftBar(type: .standard, weight: 45))
        }
        withKit(.kg) {
            #expect(LiftBars.bar(for: Lift.fresh(curl)) == LiftBar(type: .ez, weight: 7.5))
            #expect(LiftBars.bar(for: Lift.fresh(bench)) == LiftBar(type: .standard, weight: 20))
        }
    }

    /// The type is what's remembered, so the bar follows a change of unit,
    /// and going back to the usual one follows Settings again.
    @Test func aPickedBarIsRememberedByType() {
        withKit(.lb) {
            LiftBars.choose(.of(.ez, .lb), id: "bb-curl")
            #expect(LiftBars.bar(id: "bb-curl").weight == 25)
            UserDefaults.standard.set(WeightUnit.kg.rawValue, forKey: Units.key)
            #expect(LiftBars.bar(id: "bb-curl").weight == 7.5)
            UserDefaults.standard.set(WeightUnit.lb.rawValue, forKey: Units.key)
            LiftBars.choose(.of(.standard, .lb), id: "bb-curl")
            let saved = UserDefaults.standard.dictionary(forKey: LiftBars.key) ?? [:]
            #expect(saved["bb-curl"] == nil)
        }
    }

    @Test func aBarOfYourOwnWeightIsOnTheList() {
        withKit(.lb, [Loading.barKey: 33.0]) {
            let mine = LiftBar(type: nil, weight: 33)
            #expect(LiftBars.choices().first == mine)
            #expect(LiftBars.choices().count == 5)
            #expect(LiftBars.bar(id: "bb-bench") == mine)
            // An EZ lift can be put on it too, and stays there.
            LiftBars.choose(mine, id: "bb-ez-curl")
            #expect(LiftBars.bar(id: "bb-ez-curl") == mine)
        }
        withKit(.lb) { #expect(LiftBars.choices().count == 4) }
        // A saved bar this version doesn't know is no choice at all.
        withKit(.lb, [LiftBars.key: ["bb-bench": "axle"]]) {
            #expect(LiftBars.bar(id: "bb-bench").type == .standard)
        }
    }

    @Test func stepsAndPlatesFollowTheLiftsBar() throws {
        let curl = Lift.fresh(try #require(ExerciseLibrary.named("EZ-Bar Curl")))
        withKit(.lb) {
            #expect(WorkoutSession.nudged(25, up: true, curl) == 30)
            // The empty EZ bar is the floor, not 45.
            #expect(WorkoutSession.nudged(30, up: false, curl) == 25)
            #expect(WorkoutSession.nudged(25, up: false, curl) == 25)
            #expect(LoggerStyle.load(curl, 25) == "Bar only")
            #expect(LoggerStyle.load(curl, 65) == "10 + 10 lb a side")
        }
        withKit(.kg) {
            let empty = Units.pounds(7.5, .kg)
            #expect(LoggerStyle.load(curl, empty) == "Bar only")
            #expect(LoggerStyle.load(curl, Units.pounds(27.5, .kg)) == "10 kg a side")
            #expect(WorkoutSession.nudged(empty, up: true, curl) == Units.pounds(10, .kg))
        }
    }

    // MARK: Loads

    @Test func aWeightThePlatesMakeIsExact() {
        let pounds = PlateLoad(target: 230, bar: 45, plates: Plates.standard)
        #expect(pounds.perSide == [45, 45, 2.5])
        #expect(pounds.line == "45 + 45 + 2.5 a side")
        #expect(pounds.exact && pounds.note == nil)
        let kilos = PlateLoad(target: 102.5, bar: 20, plates: KiloKit.plates)
        #expect(kilos.perSide == [25, 15, 1.25])
        #expect(kilos.exact && kilos.made == 102.5)
        let empty = PlateLoad(target: 45, bar: 45, plates: Plates.standard)
        #expect(empty.line == "Just the bar" && empty.exact)
    }

    @Test func platesYouDontHaveAreLeftOut() {
        let no45 = PlateLoad(target: 225, bar: 45, plates: [35, 25, 10, 5, 2.5])
        #expect(!no45.perSide.contains(45))
        #expect(no45.exact && no45.perSide == [35, 35, 10, 10])
        let no125 = PlateLoad(target: 102.5, bar: 20, plates: [25, 20, 15, 10, 5, 2.5])
        #expect(no125.made == 100 && no125.note == "Closest is 100")
    }

    @Test func anImpossibleWeightShowsTheClosestBelow() {
        let odd = PlateLoad(target: 227, bar: 45, plates: Plates.standard)
        #expect(odd.made == 225 && odd.note == "Closest is 225")
        #expect(odd.target == 227)
        // Changing the bar changes what can be made: nothing at 230 on 33 lb.
        let women = PlateLoad(target: 230, bar: 33, plates: Plates.standard)
        #expect(women.made == 228 && women.note == "Closest is 228")
        let under = PlateLoad(target: 30, bar: 45, plates: Plates.standard)
        #expect(under.perSide.isEmpty && under.note == "The bar is 45")
        // One size is enough to work with, and ten a side is the most drawn.
        let onlyBig = PlateLoad(target: 140, bar: 20, plates: [25])
        #expect(onlyBig.made == 120 && onlyBig.note == "Closest is 120")
        let full = PlateLoad(target: 2_000, bar: 45, plates: Plates.standard)
        #expect(full.perSide.count == PlateStack.maxPerSide && !full.exact)
    }

    @Test func kilogramPlatesHaveTheirOwnArt() {
        for plate in KiloKit.plates {
            #expect(BarbellLoadView.layer(for: plate, unit: .kg).weight == plate)
        }
        for plate in Plates.standard {
            #expect(BarbellLoadView.layer(for: plate, unit: .lb).weight == plate)
        }
        #expect(BarbellLoadView.layer(for: 25, unit: .kg).asset != BarbellLoadView.layer(for: 25, unit: .lb).asset)
    }

    @Test func platesStayOnAShorterSleeve() {
        let many = [Double](repeating: 45, count: 8)
        for type in BarType.allCases {
            let sleeve = BarbellLoadView.art(type).sleeve
            let stack = BarbellLoadView.stack(many, sleeve: sleeve)
            #expect(stack.end <= sleeve + 0.0001, "\(type)")
            #expect(stack.positions.count == 8)
        }
        // With room to spare nothing is squeezed, whichever bar it is.
        #expect(BarbellLoadView.stack([45], sleeve: BarbellLoadView.art(.ez).sleeve).end == BarbellLoadView.stack([45]).end)
    }

    // MARK: Joined rows

    @Test func loggedRowsInARowAreOneBlock() {
        let ids = (0..<5).map { _ in UUID() }
        let done = [true, true, false, true, false]
        let edges = DoneRun.edges(zip(ids, done).map { (id: $0, done: $1) })
        #expect(edges[ids[0]] == DoneRun.Edge(above: false, below: true))
        #expect(edges[ids[1]] == DoneRun.Edge(above: true, below: false))
        #expect(edges[ids[2]] == nil)
        #expect(edges[ids[3]] == DoneRun.Edge(above: false, below: false))
        #expect(edges[ids[4]] == nil)
        #expect(DoneRun.edges([]).isEmpty)
    }
}
#endif
