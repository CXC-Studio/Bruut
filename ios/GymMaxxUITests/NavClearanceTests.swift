#if DEBUG && targetEnvironment(simulator) && !BRUUT_LOG_ONLY
import XCTest

/// Build 24: nothing ends under the floating nav. Every tab, and a page
/// pushed on one, scrolls its last line clear of the pill (and of the
/// workout bar), Start sits clear of it at rest, and Train's card lists
/// the workout Home's card lists.
final class NavClearanceTests: XCTestCase {
    private static let demo = ["-uiTesting", "-testAccess", "-onboarded", "YES", "-firstWorkoutDone", "YES",
                               "-program", "6-Day Push Pull Legs", "-programDone", "1", "-untrainedToday",
                               "-homeNow", "2026-12-06T07:42", "-homeWeek", "xoxox-p", "-demoAtHomeNow",
                               "-stepsToday", "7412", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]

    @MainActor private func launch(_ args: [String] = []) -> XCUIApplication {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = Self.demo + args
        app.launch()
        XCTAssertTrue(app.buttons["tab.Home"].waitForExistence(timeout: 35))
        return app
    }

    @MainActor private func find(_ id: String, _ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    @MainActor private func tab(_ name: String, _ app: XCUIApplication) {
        app.buttons["tab.\(name)"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 0.8)
    }

    /// Where the floating chrome starts: the nav pill, or the workout bar.
    @MainActor private func chromeTop(_ app: XCUIApplication) -> CGFloat {
        let nav = find("bottomNav", app)
        XCTAssertTrue(nav.waitForExistence(timeout: 5), "No nav on this page")
        let bar = find("workoutAccessory", app)
        return bar.exists ? min(nav.frame.minY, bar.frame.minY) : nav.frame.minY
    }

    /// Scrolls to the page's end and checks its last line rests clear of
    /// the chrome, without a dead gap.
    @MainActor private func checkEnd(_ id: String, on page: String, _ app: XCUIApplication) {
        let last = find(id, app)
        guard last.waitForExistence(timeout: 10) else { return XCTFail("\(page): no \(id)") }
        let top = chromeTop(app)
        var before = CGFloat.infinity
        for _ in 0..<12 {
            app.swipeUp(velocity: .fast)
            // Past any bounce: the resting place is what counts.
            Thread.sleep(forTimeInterval: 1)
            let now = last.frame.maxY
            if abs(now - before) < 0.5 { break }
            before = now
        }
        let gap = top - last.frame.maxY
        print("NAVCLEAR \(page) \(id) gap \(gap)")
        XCTAssertGreaterThanOrEqual(gap, 12, "\(page) ends under the nav")
        XCTAssertLessThanOrEqual(gap, 60, "\(page) ends with a dead gap")
    }

    @MainActor func testEveryTabScrollsClearOfTheNav() {
        let app = launch()
        // Build 29: Home ends on This week's one row (Edit Home is gone).
        checkEnd("homeWeekRow", on: "Home", app)
        tab("Train", app)
        checkEnd("quickLog", on: "Train", app)
        tab("Progress", app)
        XCTAssertTrue(find("progressTime", app).waitForExistence(timeout: 10))
        checkEnd(find("yearInIron", app).exists ? "yearInIron" : "progressTime", on: "Progress", app)
        tab("Health", app)
        // Build 27: Health ends on its one Calculators row.
        checkEnd("healthCalculators", on: "Health", app)
    }

    @MainActor func testAPushedPageScrollsClearOfTheNav() {
        let app = launch()
        tab("Health", app)
        let water = find("healthWater", app)
        XCTAssertTrue(water.waitForExistence(timeout: 10))
        water.tap()
        // The line under the settings card: take one off, and Reset today.
        checkEnd("waterReset", on: "Water", app)
    }

    @MainActor func testTrainScrollsClearOfTheWorkoutBar() {
        // The seeded run lets the staged Start open the program's day.
        let app = launch(["-seedProgramRun", "-screen", "homeActive"])
        XCTAssertTrue(find("homeResume", app).waitForExistence(timeout: 15), "No workout under way")
        tab("Train", app)
        // Build 29: the bar steps aside while today's card and its Resume
        // key are on screen, and comes back once the key scrolls off.
        XCTAssertTrue(find("trainResume", app).waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertFalse(find("workoutAccessory", app).exists, "Two timers: the bar shows with Resume on screen")
        for _ in 0..<3 where !find("workoutAccessory", app).exists {
            app.swipeUp()
            Thread.sleep(forTimeInterval: 1)
        }
        XCTAssertTrue(find("workoutAccessory", app).waitForExistence(timeout: 10), "The bar didn't come back once Resume scrolled off")
        // Empty workout and Quick log step aside while one is under way.
        XCTAssertFalse(find("quickLog", app).exists)
        checkEnd("exerciseLibrary", on: "Train, workout under way", app)
    }

    @MainActor func testTrainListsHomesWorkoutAndStartIsClearAtRest() {
        let app = launch()
        let homeStart = find("startWorkout", app)
        XCTAssertTrue(homeStart.waitForExistence(timeout: 10))
        let homeGap = chromeTop(app) - homeStart.frame.maxY
        XCTAssertGreaterThan(homeGap, 0, "Home's Start sits under the nav at rest")
        // Build 27: Home shows the first lift big and the rest as icons,
        // each named for VoiceOver; Train lists them with their weights.
        let home = lifts(app)
        XCTAssertGreaterThan(home.count, 2)

        tab("Train", app)
        let trainStart = find("trainStart", app)
        XCTAssertTrue(trainStart.waitForExistence(timeout: 10))
        let trainGap = chromeTop(app) - trainStart.frame.maxY
        XCTAssertGreaterThan(trainGap, 0, "Train's Start sits under the nav at rest")
        print("NAVCLEAR at rest, Home \(homeGap), Train \(trainGap)")
        let train = lifts(app)
        XCTAssertGreaterThan(train.count, 2)
        for (i, row) in train.enumerated() where i < home.count {
            // Build 29: Home's lineup reads "Barbell Row, 135 lb, next";
            // the lift's name leads both.
            let name = home[i].components(separatedBy: ",").first ?? home[i]
            XCTAssertTrue(row.hasPrefix(name), "Train's card lists another workout than Home's: \(row) for \(name)")
        }
        // What the card keeps: the program, the week and the way in.
        XCTAssertTrue(find("changeProgram", app).exists)
        XCTAssertTrue(find("trainDay0", app).exists)
        find("trainPlan", app).tap()
        XCTAssertTrue(find("previewStart", app).waitForExistence(timeout: 15), "The workout's page didn't open")
    }

    /// Build 29: while a number pad is up the nav pill steps aside, and it
    /// comes back when the pad goes.
    @MainActor func testTheNavStepsAsideForANumberPad() {
        let app = launch()
        tab("Health", app)
        let calculators = find("healthCalculators", app)
        XCTAssertTrue(calculators.waitForExistence(timeout: 10))
        for _ in 0..<6 where !calculators.isHittable { app.swipeUp() }
        calculators.tap()
        let tile = find("calcTile-maintenance", app)
        XCTAssertTrue(tile.waitForExistence(timeout: 10))
        tile.tap()
        XCTAssertTrue(find("bottomNav", app).waitForExistence(timeout: 5), "No nav on the calculator")
        let weight = find("calc-weight", app)
        XCTAssertTrue(weight.waitForExistence(timeout: 10))
        for _ in 0..<4 where !weight.isHittable { app.swipeUp() }
        weight.tap()
        XCTAssertTrue(find("calcPad", app).waitForExistence(timeout: 5), "The number pad didn't open")
        Thread.sleep(forTimeInterval: 1)
        XCTAssertFalse(find("bottomNav", app).exists, "The nav pill shows over the number pad")
        find("calcPadDone", app).tap()
        XCTAssertTrue(find("bottomNav", app).waitForExistence(timeout: 5), "The nav didn't come back after the pad")
    }

    /// Build 29: at rest no line of text on a tab is cut by the nav's top
    /// edge (or the workout bar's): a line ends 4 pt above it or starts
    /// wholly below it, behind the glass.
    @MainActor func testNothingIsCutByTheNavAtRest() {
        let app = launch()
        for name in ["Home", "Train", "Health", "Progress"] {
            tab(name, app)
            Thread.sleep(forTimeInterval: 1)
            let edge = chromeTop(app)
            let cut = app.staticTexts.allElementsBoundByIndex.filter { t in
                let f = t.frame
                return !f.isEmpty && f.minY < edge && f.maxY > edge - 4
            }
            for t in cut { print("NAVCUT \(name) \(t.label) \(t.frame) edge \(edge)") }
            XCTAssertTrue(cut.isEmpty, "\(name): \(cut.map(\.label)) cut by the nav at rest")
        }
    }

    /// The labels of the lift rows on the card in view.
    @MainActor private func lifts(_ app: XCUIApplication) -> [String] {
        (0..<8).compactMap { i in
            let row = find("homeLift-\(i)", app)
            return row.exists ? row.label : nil
        }
    }
}
#endif
