#if DEBUG && targetEnvironment(simulator) && !BRUUT_LOG_ONLY
import XCTest

/// Build 32: Home's day cards follow the finger, one swipe a day, and the
/// week strip follows the card. Build 33: at rest there is one card, whole,
/// with the page right under it. A swipe that starts on Start turns the day and
/// never starts the workout. Only the day in the middle is there to read or
/// press. A Thursday, whatever day the test runs on, with a day to come on its
/// right and a day trained on its left.
final class HomePagerUITests: XCTestCase {
    private static let thursday = ["-uiTesting", "-testAccess", "-onboarded", "YES", "-firstWorkoutDone", "YES",
                                   "-program", "6-Day Push Pull Legs", "-programDone", "1", "-untrainedToday",
                                   "-homeNow", "2026-12-10T07:42", "-homeWeek", "xxxppp-", "-demoAtHomeNow",
                                   "-stepsToday", "7412", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]

    /// For a test that presses Start: the program's stored place then matches
    /// the one `-programDone` shows, and without that Start opens nothing
    /// (`ProgramRun.open`), day change or none.
    private static let seeded = ["-seedProgramRun"]

    @MainActor private func launch(_ args: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = Self.thursday + args
        app.launch()
        XCTAssertTrue(app.buttons["tab.Home"].waitForExistence(timeout: 35))
        return app
    }

    @MainActor private func find(_ id: String, _ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    /// A drag across the screen at `y`, from one part of its width to
    /// another.
    @MainActor private func swipe(from x0: CGFloat, to x1: CGFloat, y: CGFloat, _ app: XCUIApplication) {
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let from = origin.withOffset(CGVector(dx: app.frame.width * x0, dy: y))
        let to = origin.withOffset(CGVector(dx: app.frame.width * x1, dy: y))
        from.press(forDuration: 0.05, thenDragTo: to)
    }

    /// The card in the middle and its tile are this day's; today's title is
    /// `todayHero`, another day's `homeDay` and its number.
    @MainActor private func check(_ day: Int, title: String, _ app: XCUIApplication, line: UInt = #line) {
        XCTAssertTrue(find(title, app).waitForExistence(timeout: 8), "The card isn't day \(day)'s", line: line)
        let tile = find("homeDayTile\(day)", app)
        let chosen = XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == true"), object: tile)
        wait(for: [chosen], timeout: 5)
        // The other days' cards are off the screen.
        for id in ["todayHero", "homeDay2", "homeDay4", "homeDay5"] where id != title {
            XCTAssertFalse(find(id, app).exists, "\(id) shows beside \(title)", line: line)
        }
        XCTAssertLessThanOrEqual(app.descendants(matching: .any).matching(identifier: "homeLift-0").count, 1,
                                 "Two cards' lifts are in the tree", line: line)
    }

    @MainActor func testASwipeTurnsTheDayAndNeverPressesStart() {
        let app = launch()
        let start = find("startWorkout", app)
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        check(3, title: "todayHero", app)
        // Left, from the middle of Start: Friday.
        swipe(from: 0.75, to: 0.2, y: start.frame.midY, app)
        check(4, title: "homeDay4", app)
        XCTAssertFalse(find("finishWorkout", app).exists, "The swipe pressed Start")
        XCTAssertFalse(find("homeResume", app).exists, "The swipe started a workout")
        XCTAssertFalse(start.exists, "Thursday's Start is still there")
        // Right, twice, over the title: Thursday again, then Wednesday.
        let y = find("homeDay4", app).frame.midY
        swipe(from: 0.25, to: 0.8, y: y, app)
        check(3, title: "todayHero", app)
        XCTAssertFalse(find("previewStart", app).exists, "The swipe pressed the title")
        swipe(from: 0.25, to: 0.8, y: y, app)
        check(2, title: "homeDay2", app)
        XCTAssertFalse(find("homeResume", app).exists)
    }

    /// The space from the foot of the card's key to the day's numbers under
    /// the card. The key is the last thing on a day that has one.
    @MainActor private func spaceUnder(_ key: String, _ app: XCUIApplication, line: UInt = #line) -> CGFloat {
        let button = find(key, app)
        let numbers = find("homeQuietLine", app)
        XCTAssertTrue(button.waitForExistence(timeout: 8), "No \(key)", line: line)
        XCTAssertTrue(numbers.waitForExistence(timeout: 8), "No numbers under \(key)", line: line)
        return numbers.frame.minY - button.frame.maxY
    }

    /// Each card is its own height, with its key at its foot, and the page
    /// comes to rest under the one that is there.
    @MainActor func testThePageRestsUnderTheNewDaysCard() {
        let app = launch()
        check(3, title: "todayHero", app)
        let before = spaceUnder("startWorkout", app)
        XCTAssertGreaterThan(before, 0, "The day's numbers stand over Start")
        let left = find("startWorkout", app).frame
        let y = find("todayHero", app).frame.midY
        swipe(from: 0.75, to: 0.2, y: y, app)
        check(4, title: "homeDay4", app)
        // The card's margin and the page's, less the numbers' larger target:
        // about 30. Thursday's card is taller by a coach's line; a page left
        // under that one is past 60.
        let friday = spaceUnder("trainViewProgram", app)
        XCTAssertGreaterThan(friday, 0, "The day's numbers stand over Friday's key")
        XCTAssertLessThan(friday, 52, "The page isn't under Friday's card")
        // The card is on the same margins.
        let key = find("trainViewProgram", app).frame
        XCTAssertEqual(key.minX, left.minX, accuracy: 1)
        XCTAssertEqual(key.maxX, left.maxX, accuracy: 1)
        swipe(from: 0.25, to: 0.8, y: y, app)
        check(3, title: "todayHero", app)
        XCTAssertEqual(spaceUnder("startWorkout", app), before, accuracy: 2, "The page isn't under Thursday's card")
    }

    @MainActor func testATileTakesTheCardsStraightToItsDay() {
        // Opened on Friday (-homeDay), at rest there.
        let app = launch(Self.seeded + ["-homeDay", "4"])
        check(4, title: "homeDay4", app)
        find("homeDayTile0", app).tap()
        check(0, title: "homeDay0", app)
        // Monday has nothing before it.
        let y = find("homeDay0", app).frame.midY
        swipe(from: 0.25, to: 0.8, y: y, app)
        check(0, title: "homeDay0", app)
        find("homeDayTile3", app).tap()
        check(3, title: "todayHero", app)
        // At rest again, Start starts.
        pressStart(app, "after -homeDay 4, tiles 0 and 3 and a swipe on Monday")
    }

    /// The two ways to another day and back, each on its own, so a Start that
    /// stops starting says which of them it was.
    @MainActor func testStartStartsAfterTheWeekStripShowedAnotherDay() {
        let app = launch(Self.seeded)
        check(3, title: "todayHero", app)
        find("homeDayTile4", app).tap()
        check(4, title: "homeDay4", app)
        find("homeDayTile3", app).tap()
        check(3, title: "todayHero", app)
        pressStart(app, "after tiles 4 and 3")
    }

    @MainActor func testStartStartsAfterASwipeAwayAndBack() {
        let app = launch(Self.seeded)
        check(3, title: "todayHero", app)
        let y = find("todayHero", app).frame.midY
        swipe(from: 0.75, to: 0.2, y: y, app)
        check(4, title: "homeDay4", app)
        swipe(from: 0.25, to: 0.8, y: y, app)
        check(3, title: "todayHero", app)
        pressStart(app, "after a swipe to Friday and back")
    }

    /// Presses Start on today's card and waits for the logger. If it doesn't
    /// open, the failure says what is there instead, where Start and the nav
    /// are, and whether a second press works.
    @MainActor private func pressStart(_ app: XCUIApplication, _ when: String, line: UInt = #line) {
        let start = find("startWorkout", app)
        XCTAssertTrue(start.waitForExistence(timeout: 8), "No Start \(when)", line: line)
        XCTAssertTrue(start.isHittable, "Start can't be pressed \(when)", line: line)
        start.tap()
        if find("finishWorkout", app).waitForExistence(timeout: 20) { return }
        let there = ["startWorkout", "homeResume", "restPill", "todayHero", "check-0", "bottomNav"].filter { find($0, app).exists }
        let key = start.exists ? "\(start.frame)" : "gone"
        let nav = find("bottomNav", app).exists ? "\(find("bottomNav", app).frame)" : "none"
        var again = "not tried"
        if start.exists {
            start.tap()
            again = find("finishWorkout", app).waitForExistence(timeout: 10) ? "opened the logger" : "did nothing"
        }
        XCTFail("Start didn't open the logger \(when). App state \(app.state.rawValue). On screen: \(there). Start at \(key), nav at \(nav). A second press \(again).",
                line: line)
    }
}
#endif
