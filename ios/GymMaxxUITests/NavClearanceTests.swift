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

    /// Where the floating chrome starts: the nav pill, or the round rest
    /// pill beside it while a workout is under way.
    @MainActor private func chromeTop(_ app: XCUIApplication) -> CGFloat {
        let nav = find("bottomNav", app)
        XCTAssertTrue(nav.waitForExistence(timeout: 5), "No nav on this page")
        let pill = find("restPill", app)
        return pill.exists ? min(nav.frame.minY, pill.frame.minY) : nav.frame.minY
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
        // Build 32: Home has Train's sections under its card, so it ends on
        // the Library's last row, as Train does.
        XCTAssertTrue(find("homeWeekRow", app).waitForExistence(timeout: 10), "Home lost This week")
        checkEnd("home-quickLog", on: "Home", app)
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
        // Empty workout and Quick log step aside on Home too.
        XCTAssertFalse(find("home-quickLog", app).exists)
        checkEnd("home-exerciseLibrary", on: "Home, workout under way", app)
        tab("Train", app)
        XCTAssertTrue(find("trainResume", app).waitForExistence(timeout: 10))
        // Build 29: the workout bar is gone. A round pill sits in the nav's
        // row, beside it and never over it, on every tab while the workout
        // is under way.
        XCTAssertFalse(find("workoutAccessory", app).exists, "The old workout bar is back")
        let pill = find("restPill", app)
        let nav = find("bottomNav", app)
        XCTAssertTrue(pill.waitForExistence(timeout: 10), "No rest pill beside the nav")
        XCTAssertTrue(nav.exists)
        XCTAssertEqual(pill.frame.midY, nav.frame.midY, accuracy: 1.5, "The pill isn't in the nav's row")
        XCTAssertLessThanOrEqual(pill.frame.maxX, nav.frame.minX + 0.5, "The pill overlaps the nav")
        XCTAssertGreaterThanOrEqual(pill.frame.minX, 0)
        XCTAssertLessThanOrEqual(nav.frame.maxX, app.frame.maxX)
        tab("Health", app)
        XCTAssertTrue(pill.waitForExistence(timeout: 5), "The pill left with the tab")
        tab("Train", app)
        // Empty workout and Quick log step aside while one is under way.
        XCTAssertFalse(find("quickLog", app).exists)
        checkEnd("exerciseLibrary", on: "Train, workout under way", app)
        // The pill opens the logger.
        pill.tap()
        XCTAssertTrue(find("finishWorkout", app).waitForExistence(timeout: 10), "The pill didn't open the logger")
        XCTAssertFalse(pill.exists, "The pill shows inside the logger")
    }

    @MainActor func testTrainListsHomesWorkoutAndStartIsClearAtRest() {
        let app = launch()
        let homeStart = find("startWorkout", app)
        XCTAssertTrue(homeStart.waitForExistence(timeout: 10))
        let homeGap = chromeTop(app) - homeStart.frame.maxY
        XCTAssertGreaterThan(homeGap, 0, "Home's Start sits under the nav at rest")
        // Build 32: both cards list the lifts by name. Home folds the rest
        // of a day of seven or more behind its sixth row.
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
            // Home's row reads "Barbell Row, 4 × 8, 135 lb, up 5 from 130";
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
        // The tile is there while its page still slides in, and a tap then
        // can be lost. Let the page land before the tap.
        Thread.sleep(forTimeInterval: 0.8)
        tile.tap()
        // The page itself: the nav shows on the hub too, so it can't tell.
        XCTAssertTrue(find("energyResult", app).waitForExistence(timeout: 10), "The calculator didn't open")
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
    /// wholly below it, behind the glass. Build 32: on Home that is each
    /// section's rule too, the day's numbers and This week included
    /// (`HomeRests`): read above the nav, or not shown at all.
    @MainActor func testNothingIsCutByTheNavAtRest() {
        let app = launch()
        for name in ["Home", "Train", "Health", "Progress"] {
            tab(name, app)
            Thread.sleep(forTimeInterval: 1)
            let edge = chromeTop(app)
            // Text scrolled off the side (a strip's other cards) isn't on
            // screen, so the nav can't cut it.
            let screen = app.frame
            let cut = app.staticTexts.allElementsBoundByIndex.filter { t in
                let f = t.frame
                return !f.isEmpty && f.minY < edge && f.maxY > edge - 4
                    && f.maxX > screen.minX + 1 && f.minX < screen.maxX - 1
            }
            for t in cut { print("NAVCUT \(name) \(t.label) \(t.frame) edge \(edge)") }
            let found = cut.map { "\($0.label) @ \(Int($0.frame.minX)),\(Int($0.frame.minY)) \(Int($0.frame.width))x\(Int($0.frame.height))" }
            XCTAssertTrue(cut.isEmpty, "\(name): \(found) cut by the nav at rest (edge \(Int(edge)))")
            if name == "Home" {
                // Six lifts leave room for the day's numbers and no more.
                let week = find("homeWeekRow", app)
                XCTAssertTrue(week.exists)
                XCTAssertTrue(week.frame.maxY <= edge - 4 || week.frame.minY >= edge, "This week rests half behind the nav")
            }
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
