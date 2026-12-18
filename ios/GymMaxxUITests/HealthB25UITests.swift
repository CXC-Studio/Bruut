#if DEBUG && targetEnvironment(simulator) && !BRUUT_LOG_ONLY
import XCTest

/// Build 25: your weight is the weigh-in you typed, supplements tick from
/// Health, measurements are one list, and every calculator opens on a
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

    /// Every tab that has been opened carries a profile button in the same
    /// corner, and the query can settle on one behind. Taps the one on top,
    /// or the spot itself; either way the profile has to open.
    @MainActor private func openProfile(_ app: XCUIApplication) {
        let all = app.buttons.matching(identifier: "profileButton")
        XCTAssertTrue(all.firstMatch.waitForExistence(timeout: 5), "No profileButton")
        if let top = all.allElementsBoundByIndex.first(where: { $0.exists && $0.isHittable }) {
            top.tap()
        } else {
            all.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        XCTAssertTrue(find("profileClose", app).waitForExistence(timeout: 10), "The profile didn't open")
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

    /// Build 27: by time of day. Morning is all taken, so it is folded to
    /// "Done"; ticking Caffeine finishes Before training, which says Done
    /// and folds; tapping its header opens it again to untick.
    @MainActor func testSupplementsTickOnHealth() {
        let app = launch()
        XCTAssertEqual(find("healthSlot-morning", app).value as? String, "Done")
        XCTAssertFalse(find("healthTake-Creatine", app).exists)
        tap("healthTake-Caffeine", app)
        XCTAssertEqual(find("healthSupplements", app).value as? String, "4 of 5 taken")
        let training = find("healthSlot-training", app)
        expectation(for: NSPredicate(format: "value == %@", "Done"), evaluatedWith: training)
        waitForExpectations(timeout: 5)
        let caffeine = find("healthTake-Caffeine", app)
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: caffeine)
        waitForExpectations(timeout: 5)
        tap("healthSlot-training", app)
        XCTAssertTrue(caffeine.waitForExistence(timeout: 5))
        XCTAssertTrue(caffeine.isSelected)
        caffeine.tap()
        XCTAssertEqual(find("healthSupplements", app).value as? String, "3 of 5 taken")
        XCTAssertEqual(training.value as? String, "0 of 1 taken")
        // Unticking never folds.
        XCTAssertTrue(caffeine.exists)
    }

    @MainActor func testMeasuringFillsOneList() {
        let app = launch()
        tap("healthMeasure", app)
        XCTAssertTrue(find("measurePhoto", app).waitForExistence(timeout: 5))
        XCTAssertEqual(find("measurePhoto", app).label, "Add photo")
        // Nothing typed, nothing to save; the last number is only a hint.
        XCTAssertFalse(app.buttons["measureSave"].firstMatch.isEnabled)
        XCTAssertEqual(find("measureRow-neck", app).value as? String, "Empty, last 15.7 inches")
        tap("measureRow-weight", app)
        for key in ["1", "8", "3", ".", "8"] { press("key-\(key)", app) }
        XCTAssertEqual(find("measureRow-weight", app).value as? String, "183.8 pounds")
        press("measureNext", app)
        for key in ["3", "3", ".", "2"] { press("key-\(key)", app) }
        XCTAssertEqual(find("measureRow-waist", app).value as? String, "33.2 inches")
        // Past body fat, left empty, to the neck.
        press("measureNext", app)
        press("measureNext", app)
        for key in ["1", "6", ".", "2"] { press("key-\(key)", app) }
        press("measureDone", app)
        press("measureSave", app)

        // The weigh-in is the headline, as typed.
        let card = find("healthBody", app)
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        let typed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value BEGINSWITH %@", "183.8 pounds"), object: card)
        XCTAssertEqual(XCTWaiter().wait(for: [typed], timeout: 5), .completed,
                       "healthBody reads \(String(describing: card.value))")
        tap("healthMeasurements", app)
        XCTAssertTrue(find("bodyPart-waist", app).waitForExistence(timeout: 5))
        XCTAssertTrue((find("bodyPart-waist", app).value as? String ?? "").hasPrefix("33.2 inches"))
        // The row left empty kept its own last number.
        XCTAssertTrue((find("bodyPart-bodyFat", app).value as? String ?? "").hasPrefix("17.8 percent"))
        tap("bodyPart-neck", app)
        XCTAssertTrue(find("partLatest", app).waitForExistence(timeout: 5))
        XCTAssertTrue((find("partLatest", app).value as? String ?? "").hasPrefix("16.2 inches"))
        press("back", app)
        // A part with nothing yet opens the list on its row.
        tap("bodyPart-abdomen", app)
        XCTAssertTrue(find("measurePad", app).waitForExistence(timeout: 5))
        XCTAssertEqual(find("measureLast", app).label, "First time")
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
        openProfile(app)
        tap("profileMeasurements", app)
        XCTAssertTrue(find("measurementsPage", app).waitForExistence(timeout: 5))
        press("back", app)
        XCTAssertTrue(find("profileClose", app).waitForExistence(timeout: 5))
        tap("profileCalculators", app)
        XCTAssertTrue(find("calcTile-maintenance", app).waitForExistence(timeout: 5))
    }
}
#endif
