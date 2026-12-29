#if DEBUG && targetEnvironment(simulator) && !BRUUT_LOG_ONLY
import XCTest

/// Build 28: pull to refresh follows the finger. On a phone, build 27's
/// pull glitched and snapped back before the threshold could be reached,
/// because the page itself was moved under the finger. These drag the
/// real scroll view (no staged frames) and read what it reported through
/// `-refreshTrace` (`RefreshTrace`): the pull may never go backwards while
/// the finger is down, it arms once, and letting go past 100 pt holds the
/// gap and refreshes.
final class RefreshUITests: XCTestCase {
    @MainActor private func launch() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-onboarded", "YES", "-firstWorkoutDone", "YES", "-weightUnit", "lb",
                               "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-refreshTrace"]
        app.launch()
        XCTAssertTrue(app.buttons["tab.Home"].waitForExistence(timeout: 35))
        XCTAssertTrue(probe(app).waitForExistence(timeout: 10))
        return app
    }

    @MainActor private func probe(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "refreshTrace").firstMatch
    }

    /// The trace's numbers: peak, back, samples, armed, started, finished, held.
    @MainActor private func trace(_ app: XCUIApplication) -> [String: Double] {
        let words = probe(app).label.split(separator: " ").map(String.init)
        var out: [String: Double] = [:]
        var i = 0
        while i + 1 < words.count {
            if let v = Double(words[i + 1]) { out[words[i]] = v }
            i += 2
        }
        return out
    }

    /// Waits until the refresh the drag started has finished.
    @MainActor private func waitForRefresh(_ app: XCUIApplication) -> [String: Double] {
        let until = Date.now.addingTimeInterval(12)
        var t = trace(app)
        while (t["finished"] ?? 0) < 1, Date.now < until {
            Thread.sleep(forTimeInterval: 0.25)
            t = trace(app)
        }
        return t
    }

    /// The finger lands in the page's upper part and drags straight down.
    @MainActor private func drag(_ app: XCUIApplication, from top: CGFloat = 0.28, to bottom: CGFloat,
                                 velocity: XCUIGestureVelocity, hold: TimeInterval) {
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: top))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: bottom))
        from.press(forDuration: 0.1, thenDragTo: to, withVelocity: velocity, thenHoldForDuration: hold)
    }

    @MainActor private func checkSlowPull(_ app: XCUIApplication, page: String) {
        // About 490 pt of finger at 110 pt/s: XCTest moves the touch in
        // small steps, about 2 pt a frame, well past the 206 pt the
        // threshold takes through the rubber band; then the finger holds
        // still for 1.2 s before it lets go.
        drag(app, to: 0.84, velocity: XCUIGestureVelocity(110), hold: 1.2)
        let t = waitForRefresh(app)
        let line = probe(app).label
        XCTAssertGreaterThanOrEqual(t["samples"] ?? 0, 40, "\(page): too few readings of the drag: \(line)")
        XCTAssertGreaterThanOrEqual(t["peak"] ?? 0, 140, "\(page): the pull never got well past 100 pt: \(line)")
        XCTAssertLessThanOrEqual(t["back"] ?? .infinity, 0.5, "\(page): the pull went backwards under the finger: \(line)")
        XCTAssertEqual(t["armed"], 1, "\(page): it should arm exactly once: \(line)")
        XCTAssertEqual(t["started"], 1, "\(page): letting go past 100 pt should refresh: \(line)")
        XCTAssertEqual(t["finished"], 1, "\(page): the refresh never finished: \(line)")
        XCTAssertEqual(t["held"] ?? 0, 76, accuracy: 3, "\(page): the gap should hold at 76 pt while loading: \(line)")
    }

    @MainActor func testSlowPullFollowsTheFingerOnHome() {
        let app = launch()
        checkSlowPull(app, page: "Home")
    }

    @MainActor func testSlowPullFollowsTheFingerOnHealth() {
        let app = launch()
        app.buttons["tab.Health"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(probe(app).waitForExistence(timeout: 10))
        checkSlowPull(app, page: "Health")
    }

    /// A quick fling past the threshold, let go at once: it never runs
    /// backwards, arms, and refreshes with the gap held. About 585 pt of
    /// finger at 700 pt/s (six times the slow pull), released without a
    /// pause. On the CI simulator a fling's last moves and the lift reach
    /// the app in the same frame, after only 6 or 7 readings under the
    /// finger (peak about 40 pt with XCTest's `.fast` and at 700 pt/s), so
    /// where it let go is read just after the lift (`late`): the app
    /// refreshes on that reading too.
    @MainActor func testFastFlingPastTheThresholdRefreshes() {
        let app = launch()
        drag(app, to: 0.95, velocity: XCUIGestureVelocity(700), hold: 0)
        let t = waitForRefresh(app)
        let line = probe(app).label
        let reached = max(t["peak"] ?? 0, t["late"] ?? 0)
        XCTAssertGreaterThanOrEqual(reached, 100, "The fling never reached the threshold: \(line)")
        XCTAssertLessThanOrEqual(t["back"] ?? .infinity, 0.5, "The pull went backwards under the finger: \(line)")
        XCTAssertGreaterThanOrEqual(t["armed"] ?? 0, 1, "The fling never armed: \(line)")
        XCTAssertEqual(t["started"], 1, "Letting go past 100 pt should refresh: \(line)")
        XCTAssertEqual(t["finished"], 1, "The refresh never finished: \(line)")
        XCTAssertEqual(t["held"] ?? 0, 76, accuracy: 3, "The gap should hold at 76 pt while loading: \(line)")
    }
}
#endif
