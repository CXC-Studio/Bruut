#if DEBUG && targetEnvironment(simulator) && !BRUUT_LOG_ONLY
import XCTest

/// Build 26: the plate panel opens from the lift's Plates row and from the
/// pad, changes the bar and plates in place, and sets the weight. Demo data.
final class LoadDockUITests: XCTestCase {
    @MainActor private func launch(_ screen: String) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-onboarded", "YES", "-firstWorkoutDone", "YES", "-weightUnit", "lb",
                               "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-untrainedToday", "-screen", screen]
        app.launch()
        XCTAssertTrue(app.buttons["weight-0"].firstMatch.waitForExistence(timeout: 40))
        return app
    }

    @MainActor private func press(_ id: String, _ app: XCUIApplication) {
        let item = app.buttons[id].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 8), "No \(id)")
        item.tap()
    }

    @MainActor private func readout(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "dockReadout").firstMatch
    }

    /// Bench Press opens at 230 lb on the standard bar.
    @MainActor func testPlatesFromTheLiftAndFromThePad() {
        let app = launch("logger")
        press("liftLoad", app)
        let shown = readout(app)
        XCTAssertTrue(shown.waitForExistence(timeout: 8))
        XCTAssertEqual(shown.label, "230 pounds, 45 + 45 + 2.5 a side")
        // The sets stay in sight above the panel.
        expectation(for: NSPredicate(format: "isHittable == true"), evaluatedWith: app.buttons["weight-0"].firstMatch)
        waitForExpectations(timeout: 8)

        press("dockBar-ez", app)
        XCTAssertEqual(shown.label, "230 pounds, 45 + 45 + 10 + 2.5 a side")
        press("dockBar-standard", app)
        // The plates you have wait behind their own key, so a tap by the
        // bar can't change your equipment.
        XCTAssertFalse(app.buttons["dockPlate-2.5"].exists, "The plates you have show before they're asked for")
        press("dockEditPlates", app)
        press("dockPlate-2.5", app)
        XCTAssertEqual(shown.label, "230 pounds, 45 + 45 a side. Closest is 225")
        XCTAssertEqual(app.buttons["dockUse"].firstMatch.label, "Use 225 lb")
        press("dockPlate-2.5", app)
        press("dockEditPlates", app)
        press("dockPlus", app)
        press("dockUse", app)
        XCTAssertTrue(app.buttons["dockUse"].firstMatch.waitForNonExistence(timeout: 8))
        XCTAssertEqual(app.buttons["weight-0"].firstMatch.label, "235 lb")

        // From the pad: Use goes back to it, still on this set.
        // Build 29: the set pad opens straight away, with the plates line on it.
        press("weight-0", app)
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "setPad").firstMatch.waitForExistence(timeout: 8))
        press("platesKey", app)
        press("dockMinus", app)
        press("dockUse", app)
        XCTAssertTrue(app.buttons["key-next"].firstMatch.waitForExistence(timeout: 8))
        XCTAssertEqual(app.buttons["weight-0"].firstMatch.label, "230 lb")
    }

    @MainActor func testDumbbellSizes() {
        let app = launch("loggerDumbbells")
        let shown = readout(app)
        XCTAssertTrue(shown.waitForExistence(timeout: 8))
        XCTAssertEqual(shown.label, "55 pounds each hand")
        press("dockSize-60", app)
        XCTAssertEqual(shown.label, "60 pounds each hand")
        press("dockUse", app)
        XCTAssertTrue(app.buttons["dockUse"].firstMatch.waitForNonExistence(timeout: 8))
        XCTAssertEqual(app.buttons["weight-0"].firstMatch.label, "60 lb each hand")
    }
}
#endif
