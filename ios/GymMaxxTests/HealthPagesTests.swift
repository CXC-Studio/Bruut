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
        #expect(HealthPageWords.stepsLine(count: 3_000, goal: 0, locale: english).rest == "Goal paused. Sick mode is on.")
    }

    @Test func labsLeadsWithWhatsOutOfRange() {
        let head = HealthPageWords.labsHeadline(high: 2, low: 0)
        #expect(head.text == "2 high.")
        #expect(head.warning)
        let clear = HealthPageWords.labsHeadline(high: 0, low: 0)
        #expect(clear.text == "All clear.")
        #expect(!clear.warning)
        #expect(HealthPageWords.labsSentence(["CK", "Creatinine"]) == "CK and creatinine.")
        #expect(HealthPageWords.labsSentence(["Vitamin D", "HbA1c"]) == "Vitamin D and HbA1c.")
        #expect(HealthPageWords.labsSentence([]) == "Every marker in range.")
    }

    /// One neutral line where the advice was: no cause for a value, no
    /// prediction, nothing on how to prepare for the next test.
    @Test func labsSayOneNeutralLineAndNothingAboutWhatAResultMeans() {
        #expect(HealthPageWords.labsNote == "Results outside your report's range are for your doctor.")
        for word in ["creatine", "training", "raise", "draw", "48 hours", "retest", "expected", "kidney"] {
            #expect(!HealthPageWords.labsNote.lowercased().contains(word))
        }
    }

    /// The supplement guide keeps names, grades and plain notes, and shows
    /// no dose figures anywhere.
    @Test func theSupplementGuideShowsNoDoses() {
        let dose = #"\d[\d.,]*\s*(mg|g|mcg|IU|kg)\b"#
        for r in Evidence.library {
            #expect(r.note.range(of: dose, options: .regularExpression) == nil, "\(r.name) note")
            #expect(r.outcome.range(of: dose, options: .regularExpression) == nil, "\(r.name) outcome")
        }
        #expect(Evidence.reference("creatine")?.name == "Creatine")
    }

    @Test func supplementsSaysTheNextOneAndWhatsDone() {
        #expect(HealthPageWords.supplementsHeadline(taken: 3, total: 5).text == "3 of 5")
        #expect(HealthPageWords.supplementsHeadline(taken: 5, total: 5).done)
        #expect(HealthPageWords.supplementNext("caffeine", slot: .training, workout: "Pull") == "Caffeine before Pull.")
        #expect(HealthPageWords.supplementNext("caffeine", slot: .training, workout: nil) == "Caffeine before training.")
        let after = HealthPageWords.supplementsAfter([(name: "magnesium", slot: .night)],
                                                    done: ["creatine", "vitamin D3", "omega-3"])
        #expect(after == "Then magnesium tonight. Creatine, vitamin D3 and omega-3 are done for today.")
        #expect(HealthPageWords.supplementsAfter([], done: []) == nil)
    }

    @Test func bodySaysTheRateGreenOnlyTowardTheGoal() {
        let down = HealthPageWords.bodyLine(rate: -0.6, unit: "lb", towardGoal: true)
        #expect(down.lead == "Down 0.6 lb")
        #expect(down.rest == " a week.")
        #expect(down.green)
        let away = HealthPageWords.bodyLine(rate: 0.4, unit: "lb", towardGoal: false)
        #expect(away.lead == "Up 0.4 lb")
        #expect(!away.green)
        #expect(HealthPageWords.bodyLine(rate: 0.01, unit: "lb", towardGoal: true).lead == "Steady.")
    }

    // MARK: No data

    @Test func eachPageHasItsNoDataTitle() {
        #expect(HealthPageWords.sleepQuiet.title == "Aim for\n8 hours.")
        #expect(HealthPageWords.stepsQuiet.title == "Your phone\ncounts them.")
        #expect(HealthPageWords.bodyQuiet(goal: "178 lb").caps == "Body · goal 178 lb")
        #expect(HealthPageWords.bodyQuiet(goal: nil).title == "Step on\nthe scale.")
        #expect(HealthPageWords.labsQuiet.title == "Add your\nfirst panel.")
        #expect(HealthPageWords.supplementsQuiet.title == "Add what\nyou take.")
    }

    @Test func noDataLinesNeverShowANumberOrPromiseAWatch() {
        let lines = [HealthPageWords.sleepQuiet.why, HealthPageWords.stepsQuiet.why, HealthPageWords.labsQuiet.why,
                     HealthPageWords.bodyQuiet(goal: nil).why]
        for line in lines {
            #expect(!line.contains("%"))
        }
        #expect(HealthPageWords.stepsQuiet.why.contains("no watch needed"))
    }
}
#endif
