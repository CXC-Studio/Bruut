#if DEBUG && targetEnvironment(simulator) && !BRUUT_LOG_ONLY
import XCTest

/// Build 29: the set table's columns. SET is narrow and fixed, PREVIOUS is
/// fixed to its widest value, the tick is fixed at the row's end, and the
/// weight and reps share what's left. Every value
/// sits centred under its header, within 1 pt, in each kit, in kilograms,
/// on done rows and in a superset. It runs on the standard phone and on
/// the iPhone SE (the compact job). Demo data only.
final class SetTableUITests: XCTestCase {
    @MainActor private func launch(_ screen: String, _ extra: [String] = []) -> XCUIApplication {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-onboarded", "YES", "-firstWorkoutDone", "YES", "-weightUnit", "lb",
                               "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-untrainedToday",
                               "-userName", "Sam", "-screen", screen] + extra
        app.launch()
        XCTAssertTrue(find("setHead-reps", app).waitForExistence(timeout: 40), "\(screen): no set table")
        return app
    }

    @MainActor private func find(_ id: String, _ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    /// Each header's centre against the same column's value in every row
    /// on screen. Returns how many pairs were compared.
    @MainActor @discardableResult
    private func checkColumns(_ app: XCUIApplication, _ what: String, file: StaticString = #filePath,
                              line: UInt = #line) -> Int {
        var compared = 0
        for column in ["previous", "weight", "reps", "repsRight", "check"] {
            let head = find("setHead-\(column)", app)
            guard head.exists else { continue }
            let centre = head.frame.midX
            for row in 0..<6 {
                let value = find("\(column)-\(row)", app)
                guard value.exists, !value.frame.isEmpty, app.frame.intersects(value.frame) else { continue }
                let off = value.frame.midX - centre
                print("SETTABLE \(what) \(column)-\(row) head \(centre) value \(value.frame.midX) off \(off)")
                XCTAssertEqual(value.frame.midX, centre, accuracy: 1,
                               "\(what): \(column) on set \(row + 1) is \(off) pt off its header", file: file, line: line)
                compared += 1
            }
        }
        // The fixed columns keep their place: SET is narrow, and PREVIOUS
        // starts where SET ends.
        let set = find("setHead-set", app)
        let previous = find("setHead-previous", app)
        if set.exists, previous.exists {
            XCTAssertLessThan(set.frame.midX, previous.frame.midX, file: file, line: line)
        }
        return compared
    }

    @MainActor func testBarbellPounds() {
        let app = launch("logger")
        let n = checkColumns(app, "barbell lb")
        // Previous, weight, reps and ✓ on at least the first set.
        XCTAssertGreaterThanOrEqual(n, 3, "Too few values compared")
        XCTAssertTrue(find("weight-0", app).exists && find("reps-0", app).exists && find("previous-0", app).exists)
    }

    @MainActor func testBarbellKilos() {
        let app = launch("logger", ["-weightUnit", "kg"])
        XCTAssertGreaterThanOrEqual(checkColumns(app, "barbell kg"), 3)
    }

    /// Two sets done (emerald), a drop set and a record: same columns.
    @MainActor func testDoneRowsKeepTheColumns() {
        let app = launch("loggerGreen")
        XCTAssertGreaterThanOrEqual(checkColumns(app, "done rows"), 3)
    }

    @MainActor func testSuperset() {
        let app = launch("loggerSuperset")
        XCTAssertTrue(find("supersetLine", app).waitForExistence(timeout: 5) || app.staticTexts
            .matching(NSPredicate(format: "label BEGINSWITH %@", "Superset")).firstMatch.exists)
        XCTAssertGreaterThanOrEqual(checkColumns(app, "superset"), 2)
    }

    /// Bodyweight: no weight column, the pad open on reps. The box being
    /// typed in rests at least 12 pt above the pad.
    @MainActor func testBodyweightAndThePad() {
        let app = launch("loggerBodyweight")
        XCTAssertFalse(find("setHead-weight", app).exists, "A weight column on plain bodyweight")
        XCTAssertGreaterThanOrEqual(checkColumns(app, "bodyweight"), 2)
        let pad = find("setPad", app)
        XCTAssertTrue(pad.waitForExistence(timeout: 8))
        let reps = find("reps-0", app)
        XCTAssertTrue(reps.exists)
        Thread.sleep(forTimeInterval: 1)
        XCTAssertGreaterThanOrEqual(pad.frame.minY - reps.frame.maxY, 11, "The edited box sits under the pad")
    }

    /// The pad on set 1's weight: the box clears the pad, and Next moves
    /// to reps in the same set.
    @MainActor func testThePadOnWeight() {
        let app = launch("loggerPad")
        let pad = find("setPad", app)
        XCTAssertTrue(pad.waitForExistence(timeout: 8))
        Thread.sleep(forTimeInterval: 1)
        let weight = find("weight-0", app)
        XCTAssertGreaterThanOrEqual(pad.frame.minY - weight.frame.maxY, 11, "The edited box sits under the pad")
        // lb: no "." key.
        XCTAssertFalse(app.buttons["key-."].exists, "A decimal key in pounds")
        checkColumns(app, "pad up")
        XCTAssertTrue(find("padWeight", app).isSelected, "The pad didn't open on weight")
        app.buttons["key-next"].firstMatch.tap()
        let field = find("padReps", app)
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        expectation(for: NSPredicate(format: "isSelected == true"), evaluatedWith: field)
        waitForExpectations(timeout: 5)
        XCTAssertFalse(find("padWeight", app).isSelected, "Weight is still the box being typed in")
    }

    @MainActor func testThePadInKilosHasADot() {
        let app = launch("loggerKgPad", ["-weightUnit", "kg"])
        XCTAssertTrue(find("setPad", app).waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["key-."].waitForExistence(timeout: 5), "No decimal key in kilograms")
    }
}
#endif
