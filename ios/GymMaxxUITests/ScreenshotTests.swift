import XCTest

/// Walks the app and saves screenshots. CI passes SCREENSHOT_DIR (as
/// TEST_RUNNER_SCREENSHOT_DIR) and uploads the folder; the same images are
/// also attached to the test result.
final class ScreenshotTests: XCTestCase {
    @MainActor
    func testCaptureScreens() throws {
        let app = XCUIApplication()
        app.launch()

        let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] ?? NSTemporaryDirectory()
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)

        func snap(_ name: String, settle: TimeInterval = 1.2) {
            Thread.sleep(forTimeInterval: settle)
            let shot = XCUIScreen.main.screenshot()
            try? shot.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
            let attachment = XCTAttachment(screenshot: shot)
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }

        /// Switches tab and waits for that screen's navigation title.
        func tab(_ label: String, title: String? = nil) {
            func find() -> XCUIElement {
                let inBar = app.tabBars.buttons[label]
                return inBar.exists ? inBar : app.buttons[label].firstMatch
            }
            var button = find()
            if !button.waitForExistence(timeout: 2) || !button.isHittable {
                // The tab bar minimizes on scroll; scrolling back up expands it.
                app.swipeDown(velocity: .fast)
                button = find()
            }
            if button.waitForExistence(timeout: 5) { button.tap() }
            if let title { _ = app.navigationBars[title].waitForExistence(timeout: 5) }
        }

        func tapIfPresent(_ label: String) {
            let element = app.buttons[label].firstMatch
            if element.waitForExistence(timeout: 3) { element.tap() }
        }

        snap("01-home-top", settle: 2.5)

        tab("Train", title: "Train")
        snap("02-train")
        tapIfPresent("Barbell Bench Press")
        app.swipeUp(velocity: .slow)
        snap("03-train-logging")

        tab("Eat", title: "Eat")
        snap("04-eat")

        tab("Health", title: "Health")
        snap("05-health")
        tapIfPresent("Supps")
        snap("06-health-supps")
        tapIfPresent("Labs")
        snap("07-health-labs")

        tab("Profile", title: "Profile")
        snap("08-profile")

        tab("Home")
        app.swipeUp(velocity: .slow)
        snap("09-home-scroll-1")
        app.swipeUp(velocity: .slow)
        snap("10-home-scroll-2")

        tab("Train", title: "Train")
        app.swipeDown(velocity: .fast)
        tapIfPresent("Resume Workout")
        snap("11-session")
        tapIfPresent("Log set 3")
        snap("12-session-rest")
        tapIfPresent("Finish")
    }
}
