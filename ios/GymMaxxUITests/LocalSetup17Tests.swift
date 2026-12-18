#if DEBUG && targetEnvironment(simulator) && !BRUUT_LOG_ONLY
import XCTest

/// Exercise local entry without the default connected screenshot override.
final class LocalSetup17Tests: XCTestCase {
    @MainActor func testLocalSetupReachesWorkoutWithoutScreening() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-testAccess", "-chooseMode", "-onboarded", "NO",
                               "-healthOff", "YES", "-obTomorrow", "NO", "-firstWorkoutDone", "NO",
                               "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        func item(_ id: String) -> XCUIElement {
            app.descendants(matching: .any).matching(identifier: id).firstMatch
        }
        func checkEntry(_ id: String) {
            XCTAssertTrue(item(id).waitForExistence(timeout: 20), id)
            for retired in ["adultAccess", "manualAccess", "tdeeAge", "optionalAccess", "obConnectHealth", "paywallBuy"] {
                XCTAssertFalse(item(retired).exists, retired)
            }
            for token in ["injur", "pain", "hurt", "soreness", "date of birth", "how old", "18 or older", "13 or older"] {
                XCTAssertFalse(app.descendants(matching: .any)
                    .matching(NSPredicate(format: "label CONTAINS[c] %@", token)).firstMatch.exists, token)
            }
        }
        func tap(_ id: String) {
            let button = item(id)
            XCTAssertTrue(button.waitForExistence(timeout: 10), id)
            if !button.isHittable { app.swipeUp() }
            XCTAssertTrue(button.isHittable, id)
            button.tap()
        }
        checkEntry("obName")
        // Build 29: Quick log left the name screen (it stays on Train and in
        // Settings); Skip is the one other way out.
        XCTAssertFalse(item("quickLog").exists)
        let skip = app.buttons["Skip"].firstMatch
        XCTAssertTrue(skip.waitForExistence(timeout: 5))
        skip.tap()
        for option in ["goal-0", "exp-1", "days-4", "gym-0"] {
            checkEntry(option)
            tap(option)
            tap("obContinue")
        }
        checkEntry("obStart")
        tap("obStart")
        checkEntry("check-0")
        XCTAssertFalse(item("logSet").exists)
        tap("check-0")
        XCTAssertFalse(item("stopExercise").exists)
        checkEntry("workoutMenu")
        tap("workoutMenu")
        XCTAssertTrue(app.buttons["End workout"].firstMatch.waitForExistence(timeout: 5))
        let retired = NSPredicate(format: "label CONTAINS[c] %@ OR label CONTAINS[c] %@ OR label CONTAINS[c] %@", "pain", "injur", "emergency")
        XCTAssertFalse(app.descendants(matching: .any).matching(retired).firstMatch.exists)
    }
}
#endif
