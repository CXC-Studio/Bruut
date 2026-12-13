#if DEBUG && targetEnvironment(simulator) && !BRUUT_LOG_ONLY
import XCTest

/// Only run on a disposable simulator. The launch resets its access preference.
final class ProfileB17UITests: XCTestCase {
    @MainActor private func find(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    @MainActor private func tap(_ id: String, in app: XCUIApplication) {
        let item = find(id, in: app)
        for _ in 0..<9 {
            if item.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(item.isHittable, "Unreachable control \(id)")
        item.tap()
    }

    @MainActor private func openProfile() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-testAccess", "-chooseMode", "-onboarded", "YES", "-firstWorkoutDone", "YES", "-AppleLocale", "en_US"]
        app.launch()
        XCTAssertTrue(find("profileButton", in: app).waitForExistence(timeout: 30))
        tap("profileButton", in: app)
        XCTAssertTrue(find("profileClose", in: app).waitForExistence(timeout: 10))
        return app
    }

    @MainActor func testProteinEligibilityEndsOnLeavingCalculator() {
        let app = openProfile()
        tap("yourNumbers", in: app)
        tap("calcTile-protein", in: app)
        XCTAssertTrue(find("proteinEligibility", in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(find("proteinHeight", in: app).exists)
        tap("proteinEligibility", in: app)
        XCTAssertTrue(find("proteinHeight", in: app).waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        tap("calcTile-protein", in: app)
        XCTAssertTrue(find("proteinEligibility", in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(find("proteinHeight", in: app).exists)
    }

    @MainActor func testLocalSettingsWithoutConnectedAccess() {
        let app = openProfile()
        tap("openSettings", in: app)
        XCTAssertTrue(find("settingsUnits", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(find("localRestAlerts", in: app).exists)
        XCTAssertFalse(find("changeTrainingMode", in: app).exists)
        XCTAssertFalse(find("workoutHealthSync", in: app).exists)
        XCTAssertFalse(find("archiveHealthExport", in: app).exists)
        XCTAssertTrue(find("fitnessNotice", in: app).exists)
        XCTAssertTrue(find("exportCSV", in: app).exists)
        XCTAssertTrue(find("deleteAccount", in: app).exists)
    }
}
#endif
