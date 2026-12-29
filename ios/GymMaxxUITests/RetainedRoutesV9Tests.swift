#if DEBUG && targetEnvironment(simulator) && !BRUUT_LOG_ONLY
import XCTest

/// Use an isolated simulator with no fixture data outside this test.
final class RetainedRoutesV9Tests: XCTestCase {
    @MainActor private func launch(_ args: [String]) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-onboarded", "YES", "-firstWorkoutDone", "YES",
                               "-AppleLanguages", "(en)", "-AppleLocale", "en_US"] + args
        app.launch()
        XCTAssertTrue(app.buttons["tab.Home"].waitForExistence(timeout: 35))
        XCTAssertTrue(app.buttons["tab.Progress"].exists)
        XCTAssertTrue(app.buttons["tab.Health"].exists)
        // Build 32: three tabs. Training is on Home.
        XCTAssertFalse(app.buttons["tab.Train"].exists)
        return app
    }

    @MainActor private func find(_ id: String, _ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    @MainActor private func open(_ id: String, _ app: XCUIApplication) {
        let item = find(id, app)
        _ = item.waitForExistence(timeout: 5)
        for _ in 0..<8 {
            if item.exists && item.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(item.exists && item.isHittable, "Inaccessible control \(id)")
        item.tap()
    }

    /// A row with a switch takes the tap on the switch only, at its right
    /// end.
    @MainActor private func flip(_ id: String, _ app: XCUIApplication) {
        let item = find(id, app)
        _ = item.waitForExistence(timeout: 5)
        for _ in 0..<8 {
            if item.exists && item.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(item.exists && item.isHittable, "Inaccessible control \(id)")
        item.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
    }

    @MainActor func testMeasuredZeroIsVisibleAndTappableOnHome() {
        let app = launch(["-stepsToday", "0"])
        // Build 29: Home's quiet line (steps · water · supplements) opens
        // Health, where Steps has its card.
        let line = find("homeQuietLine", app)
        XCTAssertTrue(line.waitForExistence(timeout: 10))
        XCTAssertTrue(line.value.map { "\($0)" }?.contains("0 steps") ?? false, "Home's quiet line hides a measured zero")
        open("homeQuietLine", app)
        open("healthSteps", app)
        let dial = find("stepDial", app)
        XCTAssertTrue(dial.waitForExistence(timeout: 10))
        XCTAssertTrue(dial.label.contains("Today, 0 steps"))
        XCTAssertFalse(find("stepsEmpty", app).exists)
        open("stepRange-Week", app)
        XCTAssertEqual(find("stepRange-Week", app).label, "Week")
        open("stepHistoryList", app)
        XCTAssertTrue(find("dailyStepTotals", app).waitForExistence(timeout: 5))
    }

    @MainActor func testMissingReadingsAndLargeTypeFromProgress() {
        let app = launch(["-stepsNone", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"])
        // Steps moved from Progress to the Health tab (build 23).
        open("tab.Health", app)
        open("healthSteps", app)
        XCTAssertTrue(find("stepsEmpty", app).waitForExistence(timeout: 10))
        XCTAssertFalse(find("stepDial", app).exists)
        open("stepGoal", app)
        XCTAssertTrue(find("stepFloor", app).waitForExistence(timeout: 5))
        XCTAssertTrue(find("stepAdjustAfterLegs", app).exists)
        XCTAssertFalse(find("stepSave", app).exists)
    }

    @MainActor func testProfileGoalAndOptionalAdjustment() {
        let app = launch(["-stepsToday", "7412", "-stepDay", "legDay"])
        // The profile's Goals page is gone (build 23); the step goal is
        // set on Steps. Build 29: Home's quiet line opens Health, and
        // Health's Steps card opens Steps.
        open("homeQuietLine", app)
        open("healthSteps", app)
        open("stepGoal", app)
        let goal = find("stepCurrentGoal", app)
        XCTAssertTrue(goal.waitForExistence(timeout: 5))
        XCTAssertEqual(goal.label.filter(\.isNumber), "8000")
        flip("stepAdjustAfterLegs", app)
        XCTAssertEqual(goal.label.filter(\.isNumber), "5500")
        flip("stepSick", app)
        XCTAssertEqual(goal.label, "Paused")
        flip("stepAdjustAfterLegs", app)
        XCTAssertEqual(goal.label, "Paused")
        flip("stepSick", app)
        XCTAssertEqual(goal.label.filter(\.isNumber), "8000")
    }

    @MainActor func testOldDestinationAndOtherLogs() {
        let old = launch(["-screen", "health", "-stepsToday", "7412"])
        XCTAssertTrue(find("healthSteps", old).waitForExistence(timeout: 10))
        open("healthSteps", old)
        XCTAssertTrue(find("stepDial", old).waitForExistence(timeout: 10))
        open("tab.Health", old)
        XCTAssertTrue(find("healthBody", old).waitForExistence(timeout: 10))
        XCTAssertTrue(find("healthWater", old).exists)
        for retired in ["healthPlan", "healthReadiness", "healthSleep", "healthLabs"] {
            XCTAssertFalse(find(retired, old).exists)
        }
        old.terminate()
        let app = launch(["-bodyNone"])
        open("tab.Progress", app)
        open("progressBody", app)
        open("yourNumbers", app)
        XCTAssertTrue(find("calcTile-maintenance", app).waitForExistence(timeout: 5))
        XCTAssertTrue(find("calcTile-protein", app).exists)
    }
}
#endif
