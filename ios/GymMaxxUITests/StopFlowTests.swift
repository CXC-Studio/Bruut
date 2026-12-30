#if !BRUUT_LOG_ONLY
import XCTest

final class StopFlowTests: XCTestCase {
    @MainActor
    func testStopDuringRestAndSaveOnce() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-onboarded", "YES", "-firstWorkoutDone", "YES",
                               "-healthOff", "YES", "-stepsToday", "312",
                               "-program", "6-Day Push Pull Legs", "-programDone", "1", "-seedProgramRun",
                               "-homeNow", "2026-12-06T07:42", "-homeWeek", "x-x-x-p",
                               "-demoAtHomeNow", "-untrainedToday"]
        app.launch()
        let home = app.buttons["tab.Home"].firstMatch
        XCTAssertTrue(home.waitForExistence(timeout: 40))
        // Home's Start, or its Train anyway on a day the program rests.
        let start = app.buttons["startWorkout"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 15))
        start.tap()
        let log = app.buttons["check-0"].firstMatch
        XCTAssertTrue(log.waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["logSet"].exists)
        let first = log.label
        log.tap()
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label != %@", first), object: log)
        wait(for: [changed], timeout: 10)
        // Build 29: End and Discard live only in the workout's "···" menu;
        // the header has no End button any more.
        XCTAssertFalse(app.buttons["stopExercise"].exists, "An End button is back in the logger header")
        let menu = app.buttons["workoutMenu"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        menu.tap()
        XCTAssertTrue(app.buttons["Discard workout"].firstMatch.waitForExistence(timeout: 5))
        let stopSession = app.buttons["End workout"].firstMatch
        XCTAssertTrue(stopSession.waitForExistence(timeout: 5))
        stopSession.tap()
        let save = app.buttons["saveStoppedWorkout"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertFalse(log.exists)
        XCTAssertFalse(app.buttons["recordBanner"].firstMatch.exists)
        XCTAssertFalse(app.buttons["Other exercises"].firstMatch.exists)
        XCTAssertFalse(app.buttons["liveWhy"].firstMatch.exists)
        save.tap()
        let done = app.buttons["saveWorkout"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 30))
        XCTAssertFalse(save.exists)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Stopped workout receipt"
        shot.lifetime = .keepAlways
        add(shot)
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 15))
        XCTAssertTrue(home.waitForExistence(timeout: 10))
        // Build 32: Home goes on as after any workout. The walk's day reads
        // as not trained, so its card has a way to start again.
        XCTAssertTrue(app.buttons["startWorkout"].firstMatch.waitForExistence(timeout: 15),
                      "Home has no Start after End workout")
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "homeStoppedWorkout").firstMatch.exists)
    }
}
#endif
