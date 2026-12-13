import XCTest

/// Run on a fresh disposable simulator. Debug resets only the test choice.
/// Release launches without overrides and uses the visible mode switch.
final class TrainingAccessTests: XCTestCase {
    @MainActor
    func testManualEntrySurvivesRelaunchWithoutCoaching() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("Use only a disposable simulator.")
        #else
        continueAfterFailure = false
        let app = XCUIApplication()
        #if DEBUG
        app.launchArguments = ["-uiTesting", "-testAccess", "-chooseMode", "-healthOff", "YES"]
        #endif
        app.launch()
        #if !DEBUG
        // An earlier Debug run can leave this same simulator in manual mode.
        // Never issue an erase command or enter adult onboarding.
        if app.textFields["manualExercise"].waitForExistence(timeout: 5) {
            let change = app.buttons["Change training mode"]
            for _ in 0..<8 where !change.isHittable { app.swipeUp() }
            XCTAssertTrue(change.isHittable)
            change.tap()
        }
        #endif
        let manual = app.buttons["manualAccess"]
        XCTAssertTrue(manual.waitForExistence(timeout: 30))
        #if BRUUT_LOG_ONLY
        app.swipeUp()
        XCTAssertFalse(app.buttons["adultAccess"].exists)
        app.swipeDown()
        #else
        let plans = app.buttons["adultAccess"]
        XCTAssertTrue(plans.exists)
        XCTAssertEqual(plans.label, "I’m 18 or older · Open training plans")
        #endif
        if !manual.isHittable { app.swipeUp() }
        manual.tap()
        let name = app.textFields["manualExercise"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        let label = "Cable row " + String(UUID().uuidString.prefix(6))
        name.tap()
        name.typeText(label)
        for (field, value) in [("manualReps", "10"), ("manualLoad", "12.5")] {
            let input = app.textFields[field]
            XCTAssertTrue(input.waitForExistence(timeout: 5))
            if !input.isHittable { app.swipeUp() }
            input.tap()
            input.typeText(value)
        }
        let done = app.buttons["manualDone"]
        if done.exists && done.isHittable { done.tap() }
        let save = app.buttons["saveManualSet"]
        if !save.isHittable { app.swipeUp() }
        XCTAssertTrue(save.isEnabled)
        save.tap()
        let row = app.staticTexts[label].firstMatch
        if !row.exists { app.swipeUp() }
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        app.terminate()
        #if DEBUG
        app.launchArguments = ["-uiTesting", "-testAccess", "-healthOff", "YES"]
        #endif
        app.launch()
        XCTAssertTrue(name.waitForExistence(timeout: 15))
        if !row.exists { app.swipeUp() }
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["tab.Train"].exists)
        XCTAssertFalse(app.buttons["trainStart"].exists)
        XCTAssertFalse(app.textFields["tdeeAge"].exists)
        #endif
    }
}
