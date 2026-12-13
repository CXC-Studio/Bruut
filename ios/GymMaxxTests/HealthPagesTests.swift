#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

private let ozMl = WaterUnit.millilitersPerOunce
private let english = Locale(identifier: "en_US")

/// A Water store on a suite of its own, in ounces, never the app's.
@MainActor
private func water(_ defaults: UserDefaults) -> WaterStore {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "America/New_York")!
    let now = cal.date(from: DateComponents(year: 2027, month: 6, day: 1, hour: 15))!
    return WaterStore(defaults: defaults, calendar: cal, locale: english, now: { now },
                      health: OfflineWaterSync())
}

/// The Health pages (DESIGN.md, "The Health pages"): each page's hero line
/// and no-data block, and Water B's grid writing through the one store.
@MainActor
@Suite("Health pages", .serialized)
struct HealthPagesTests {
    // MARK: Water B

    @Test func theGridIsYourUnitsSixSizesWithYourDrinkRinged() {
        let cells = WaterGrid.cells(unit: .ounces, drinkMilliliters: 12 * ozMl)
        #expect(cells.map(\.amount) == [8, 12, 16, 20, 24, 32])
        #expect(cells.map(\.name) == ["Cup", "Can", "Glass", "Bottle", "Big bottle", "Jug"])
        #expect(cells.filter(\.usual).map(\.amount) == [12])
    }

    @Test func aTapAddsTheSizeOnceAndLeavesYourDrink() throws {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let store = water(scratch.defaults)
        let glass = WaterGrid.cells(unit: store.unit, drinkMilliliters: store.quickAddMilliliters)[2]
        let entry = try #require(WaterGrid.add(glass.milliliters, store: store))
        #expect(abs(entry.milliliters - 16 * ozMl) < 0.01)
        #expect(abs(store.todayMilliliters - 16 * ozMl) < 0.01)
        #expect(store.quickAddText == "+12 oz")
    }

    @Test func aHoldMakesItYourDrinkEverywhereAndAddsNothing() {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let store = water(scratch.defaults)
        let bottle = WaterGrid.cells(unit: store.unit, drinkMilliliters: store.quickAddMilliliters)[3]
        #expect(WaterGrid.hold(bottle, store: store))
        #expect(store.quickAddText == "+20 oz")
        #expect(store.todayMilliliters == 0)
        // The one saved setting Home, the widgets and the App Intents read.
        let saved = scratch.defaults.double(forKey: WaterStore.quickAddKey)
        #expect(abs(saved - 20 * ozMl) < 0.01)
        let ringed = WaterGrid.cells(unit: store.unit, drinkMilliliters: store.quickAddMilliliters)
        #expect(ringed.filter(\.usual).map(\.amount) == [20])
    }

    @Test func takeOffRemovesYourDrinkFromTodaysNewest() throws {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let store = water(scratch.defaults)
        _ = try #require(WaterGrid.add(24 * ozMl, store: store))
        #expect(WaterGrid.takeOffLabel(store) == "Take off 12 oz")
        let removed = WaterGrid.takeOff(store)
        #expect(abs(removed - 12 * ozMl) < 0.01)
        #expect(abs(store.todayMilliliters - 12 * ozMl) < 0.01)
        #expect(store.undo())
        #expect(abs(store.todayMilliliters - 24 * ozMl) < 0.01)
    }

    @Test func howManyOfYourDrinkAreLeft() {
        let left = WaterGrid.toGo(remaining: 42 * ozMl, drink: 12 * ozMl, name: "Can")
        #expect(left?.count == "3½")
        #expect(left?.words == "cans to go")
        #expect(WaterGrid.toGo(remaining: 0, drink: 12 * ozMl, name: "Can") == nil)
        #expect(WaterGrid.plural("Glass", one: false) == "glasses")
        #expect(WaterGrid.plural(nil, one: false) == "drinks")
    }

    // MARK: Heroes

    @Test func stepsSaysWhatsLeftThenGoalMet() {
        let short = HealthPageWords.stepsLine(count: 7_412, goal: 10_000, locale: english)
        #expect(short.lead == nil)
        #expect(short.rest == "2,588 to go.")
        let met = HealthPageWords.stepsLine(count: 11_206, goal: 10_000, locale: english)
        #expect(met.lead == "Goal met.")
        #expect(met.rest == " 1,206 past.")
        #expect(HealthPageWords.stepsLine(count: 3_000, goal: 0, locale: english).rest == "Step goal paused.")
    }

    @Test func supplementsSummarizeOnlyTheLog() {
        #expect(HealthPageWords.supplementsHeadline(taken: 3, total: 5).text == "3 of 5")
        #expect(HealthPageWords.supplementsHeadline(taken: 5, total: 5).done)
        #expect(HealthPageWords.supplementStatus == "Personal log")
    }

    @Test func noWeeklyInferenceFromSparseWeights() {
        #expect(!HealthPageWords.bodyLine.contains("week"))
        #expect(!HealthPageWords.bodyLine.contains("Steady"))
    }

    // MARK: No data

    @Test func eachPageHasItsNoDataTitle() {
        #expect(HealthPageWords.stepsQuiet.title == "Step history")
        #expect(HealthPageWords.bodyQuiet(goal: "178 lb").caps == "Body · goal 178 lb")
        #expect(HealthPageWords.bodyQuiet(goal: nil).title == "Weight\nhistory")
        #expect(HealthPageWords.supplementsQuiet.title == "Add what\nyou take.")
    }

    @Test func noDataLinesNeverShowANumberOrPromiseAWatch() {
        let lines = [HealthPageWords.stepsQuiet.why, HealthPageWords.supplementsQuiet.why,
                     HealthPageWords.bodyQuiet(goal: nil).why]
        for line in lines {
            #expect(!line.contains("%"))
        }
        #expect(HealthPageWords.stepsQuiet.why.contains("no watch needed"))
        #expect(HealthPageWords.stepsQuiet.why.contains("walking and running distance"))
        #expect(HealthPageWords.stepsQuiet.why.contains("flights climbed"))
    }
}
#endif
