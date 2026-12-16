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

    @MainActor func testProteinCalculatorAsksNoAge() {
        let app = openProfile()
        // Your numbers sits on the profile's Body page (build 23).
        tap("profileBody", in: app)
        tap("yourNumbers", in: app)
        tap("calcTile-protein", in: app)
        XCTAssertTrue(find("proteinHeight", in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(find("proteinEligibility", in: app).exists)
        for words in ["18 or older", "I’m an adult"] {
            XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", words)).firstMatch.exists)
        }
    }

    @MainActor func testSettingsHaveNoAdultGateOrMedicalNotice() {
        let app = openProfile()
        // Units, export and erase are on the profile itself (build 23).
        XCTAssertTrue(find("settingsUnits", in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(find("optionalAccess", in: app).exists)
        XCTAssertFalse(find("localTrainingOnly", in: app).exists)
        XCTAssertFalse(find("fitnessNotice", in: app).exists)
        XCTAssertTrue(find("exportCSV", in: app).exists)
        XCTAssertTrue(find("deleteAccount", in: app).exists)
        for words in ["medical advice", "qualified professional", "Adult features"] {
            XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", words)).firstMatch.exists)
        }
    }
}
#endif
