#if DEBUG && targetEnvironment(simulator) && !BRUUT_LOG_ONLY
import XCTest

/// Build 25: your weight is the weigh-in you typed, supplements tick from
/// Health, measurements go part to part, and every calculator opens on a
/// result. Demo data only; nothing is saved.
final class HealthB25UITests: XCTestCase {
    @MainActor private func launch(_ args: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-onboarded", "YES", "-firstWorkoutDone", "YES", "-weightUnit", "lb",
                               "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-screen", "health"] + args
        app.launch()
        XCTAssertTrue(app.buttons["tab.Health"].waitForExistence(timeout: 35))
        XCTAssertTrue(find("healthSteps", app).waitForExistence(timeout: 10))
        return app
    }

    @MainActor private func find(_ id: String, _ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    /// Scrolls until the control is in the upper part of the screen, clear
    /// of the nav, then taps it.
    @MainActor private func tap(_ id: String, _ app: XCUIApplication) {
        let item = find(id, app)
        _ = item.waitForExistence(timeout: 5)
        for _ in 0..<10 {
            if item.exists, item.isHittable, item.frame.maxY < app.frame.maxY - 120 { break }
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.04, dy: 0.6))
            let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.04, dy: 0.35))
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        XCTAssertTrue(item.exists && item.isHittable, "Unreachable control \(id)")
        item.tap()
    }

    /// Controls on a docked pad or a sheet: no scrolling.
    @MainActor private func press(_ id: String, _ app: XCUIApplication) {
        let item = app.buttons[id].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), "No \(id)")
        item.tap()
    }

    @MainActor func testTheWeightShownIsTheWeightTyped() {
        let app = launch()
        tap("healthAddWeight", app)
        for key in ["1", "8", "3", ".", "8"] { press("key-\(key)", app) }
        press("saveWeight", app)
        let card = find("healthBody", app)
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        let shown = NSPredicate(format: "value BEGINSWITH %@", "183.8 pounds")
        expectation(for: shown, evaluatedWith: card)
        waitForExpectations(timeout: 5)
        tap("healthBody", app)
        XCTAssertTrue(find("bodyLatest", app).waitForExistence(timeout: 5))
        XCTAssertEqual(find("bodyLatest", app).value as? String, "183.8 pounds")
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label ==[c] %@", "avg")).firstMatch.exists)
    }

    @MainActor func testSupplementsTickOnHealth() {
        let app = launch()
        tap("healthTake-Caffeine", app)
        XCTAssertTrue(find("healthTake-Caffeine", app).isSelected)
        XCTAssertEqual(find("healthSupplements", app).value as? String, "4 of 5 taken")
        find("healthTake-Caffeine", app).tap()
        XCTAssertEqual(find("healthSupplements", app).value as? String, "3 of 5 taken")
    }

    @MainActor func testMeasuringGoesPartToPart() {
        let app = launch()
        tap("healthMeasure", app)
        let value = find("measureValue", app)
        XCTAssertTrue(value.waitForExistence(timeout: 5))
        // The neck opens on its last number; half an inch more.
        XCTAssertEqual(value.value as? String, "15.7 inches")
        press("measureNudge+0.5", app)
        XCTAssertEqual(value.value as? String, "16.2 inches")
        press("measureNext", app)
        XCTAssertEqual(value.label, "Shoulders value")
        XCTAssertTrue(app.buttons["measureSite-neck"].firstMatch.label.contains("saved"))
        for key in ["5", "0"] { press("key-\(key)", app) }
        XCTAssertEqual(value.value as? String, "50 inches")
        press("measureSave", app)
        // Back on Health, then the page has both.
        XCTAssertTrue(find("healthTab", app).waitForExistence(timeout: 5))
        tap("healthMeasurements", app)
        XCTAssertTrue(find("bodyPart-neck", app).waitForExistence(timeout: 5))
        XCTAssertTrue((find("bodyPart-neck", app).value as? String ?? "").hasPrefix("16.2 inches"))
        XCTAssertTrue((find("bodyPart-shoulders", app).value as? String ?? "").hasPrefix("50.0 inches"))
        tap("partHistory-neck", app)
        XCTAssertTrue(find("partLatest", app).waitForExistence(timeout: 5))
        XCTAssertTrue((find("partLatest", app).value as? String ?? "").hasPrefix("16.2 inches"))
    }

    @MainActor func testEveryCalculatorOpensOnAResult() {
        let app = launch()
        tap("healthCalculators", app)
        let pages = [("maintenance", "energyResult"), ("protein", "proteinRange"), ("macros", "macroResult"), ("bmi", "bmiResult"),
                     ("bodyFat", "bodyFatResult"), ("ffmi", "ffmiResult"), ("max", "maxResult"), ("score", "scoreResult")]
        for (kind, result) in pages {
            tap("calcTile-\(kind)", app)
            let shown = find(result, app)
            XCTAssertTrue(shown.waitForExistence(timeout: 5), "\(kind) didn't open")
            XCTAssertTrue(shown.label.contains(":"), "\(kind) opened with nothing worked out: \(shown.label)")
            press("back", app)
            XCTAssertTrue(find("yourNumbersPage", app).waitForExistence(timeout: 5))
        }
    }

    @MainActor func testTheProfileLeadsToBoth() {
        let app = launch()
        press("profileButton", app)
        tap("profileMeasurements", app)
        XCTAssertTrue(find("measurementsPage", app).waitForExistence(timeout: 5))
        press("back", app)
        tap("profileCalculators", app)
        XCTAssertTrue(find("calcTile-maintenance", app).waitForExistence(timeout: 5))
    }
}
#endif
