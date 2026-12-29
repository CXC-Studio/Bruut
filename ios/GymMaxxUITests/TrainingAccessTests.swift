import XCTest

/// Use a fresh disposable simulator. Release exercises the real entry path.
final class TrainingAccessTests: XCTestCase {
    @MainActor
    func testManualEntrySurvivesRelaunchWithoutCoaching() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("Use only a disposable simulator.")
        #else
        continueAfterFailure = false
        let app = XCUIApplication()
        #if DEBUG
        app.launchArguments = ["-uiTesting", "-testAccess", "-chooseMode", "-onboarded", "NO", "-healthOff", "YES"]
        #endif
        app.launch()
        func openQuickLog() {
            #if !BRUUT_LOG_ONLY
            XCTAssertTrue(app.textFields["obName"].waitForExistence(timeout: 30))
            let quick = app.buttons["quickLog"]
            XCTAssertTrue(quick.waitForExistence(timeout: 5))
            XCTAssertFalse(app.buttons["adultAccess"].exists)
            XCTAssertFalse(app.buttons["manualAccess"].exists)
            XCTAssertFalse(app.buttons["obConnectHealth"].exists)
            XCTAssertFalse(app.buttons["optionalAccess"].exists)
            XCTAssertFalse(app.textFields["tdeeAge"].exists)
            for words in ["injured", "pain or discomfort", "13 or older", "18 or older"] {
                let match = NSPredicate(format: "label CONTAINS[c] %@", words)
                XCTAssertFalse(app.descendants(matching: .any).matching(match).firstMatch.exists)
            }
            quick.tap()
            #else
            XCTAssertFalse(app.buttons["adultAccess"].exists)
            #endif
        }
        openQuickLog()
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
        app.launchArguments = ["-uiTesting", "-testAccess", "-onboarded", "NO", "-healthOff", "YES"]
        #endif
        app.launch()
        openQuickLog()
        XCTAssertTrue(name.waitForExistence(timeout: 15))
        if !row.exists { app.swipeUp() }
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["tab.Home"].exists)
        XCTAssertFalse(app.buttons["startWorkout"].exists)
        XCTAssertFalse(app.buttons["dayOneStart"].exists)
        XCTAssertFalse(app.textFields["tdeeAge"].exists)
        #endif
    }
}
