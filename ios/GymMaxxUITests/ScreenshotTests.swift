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

        func snap(_ name: String, settle: TimeInterval = 1.5) {
            Thread.sleep(forTimeInterval: settle)
            let shot = XCUIScreen.main.screenshot()
            try? shot.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
            let attachment = XCTAttachment(screenshot: shot)
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }

        func tab(_ label: String) {
            let inBar = app.tabBars.buttons[label]
            let button = inBar.exists ? inBar : app.buttons[label].firstMatch
            if button.waitForExistence(timeout: 5) { button.tap() }
        }

        snap("01-home-top", settle: 2.5)

        for (index, name) in ["Train", "Eat", "Health", "Profile"].enumerated() {
            tab(name)
            snap("0\(index + 2)-\(name.lowercased())")
        }

        tab("Home")
        app.swipeUp(velocity: .slow)
        snap("06-home-scroll-1")
        app.swipeUp(velocity: .slow)
        snap("07-home-scroll-2")
        app.swipeUp(velocity: .slow)
        snap("08-home-scroll-3")
    }
}
