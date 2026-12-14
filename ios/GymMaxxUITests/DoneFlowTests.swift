#if !BRUUT_LOG_ONLY
import XCTest

/// Finishing a workout the way a lifter does: Train's Start opens the
/// logger in its full-screen cover, the row tick logs set 1, Finish and then
/// "Finish and save", and the Done cover comes up with its Done button.
/// Done closes it again. Every push runs this (ios.yml), on the regular
/// iPhone and on the iPhone SE, so a Done that never draws fails the build.
final class DoneFlowTests: XCTestCase {
    @MainActor
    func testFinishingAWorkoutShowsDone() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        // The walk's Sunday morning (Scripts/screens.sh, TRAIN_AM): Pull to
        // do on push pull legs, whatever day the test runs on.
        app.launchArguments = ["-uiTesting", "-onboarded", "YES", "-firstWorkoutDone", "YES", "-healthOff", "YES",
                               "-waterOz", "0", "-userName", "Sam", "-stepsToday", "312",
                               "-program", "6-Day Push Pull Legs", "-programDone", "1", "-seedProgramRun",
                               "-homeNow", "2026-12-06T07:42", "-homeWeek", "x-x-x-p", "-demoAtHomeNow", "-untrainedToday"]
        app.launch()

        let train = app.buttons["tab.Train"].firstMatch
        XCTAssertTrue(train.waitForExistence(timeout: 40), "The tabs never appeared")
        train.tap()

        // Start, or Train anyway on a day the program rests.
        let starts = ["trainStart", "waveStart", "trainAnyway"].map { app.buttons[$0].firstMatch }
        let until = Date().addingTimeInterval(15)
        var start: XCUIElement?
        while start == nil, Date() < until {
            start = starts.first { $0.exists }
            if start == nil { Thread.sleep(forTimeInterval: 0.5) }
        }
        let go = try XCTUnwrap(start, "Train has no Start")
        tapCentre(go)

        let log = app.buttons["check-0"].firstMatch
        XCTAssertTrue(log.waitForExistence(timeout: 20), "The logger never opened")
        XCTAssertFalse(app.buttons["logSet"].exists)
        // A single-set deadlift folds as soon as it is logged. Check the
        // workout total instead of following the reused check-0 identifier.
        let total = app.descendants(matching: .any).matching(identifier: "loggedSetCount").firstMatch
        XCTAssertTrue(total.waitForExistence(timeout: 10))
        XCTAssertTrue(total.label.contains("0 of "))
        tapCentre(log)
        let logged = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "1 of "), object: total)
        wait(for: [logged], timeout: 12)

        let finish = app.buttons["finishWorkout"].firstMatch
        XCTAssertTrue(finish.waitForExistence(timeout: 5), "The logger has no Finish")
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: finish)
        wait(for: [ready], timeout: 5)
        tapCentre(finish)
        let save = app.buttons["confirmFinishAndSave"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 15), "Expected confirmation. Visible buttons: " + app.buttons.allElementsBoundByIndex.prefix(15).map { $0.identifier + "/" + $0.label }.joined(separator: ", "))
        XCTAssertEqual(save.label.lowercased(), "finish and save")
        XCTAssertTrue(app.buttons["Keep going"].exists)
        XCTAssertTrue(save.isHittable)
        save.tap()

        let asked = Date()
        let done = app.buttons["saveWorkout"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 30), "Done never appeared after Finish and save")
        print("DONE-FLOW Done appeared \(String(format: "%.1f", Date().timeIntervalSince(asked))) s after Finish and save")
        XCTAssertTrue(app.descendants(matching: .any)["doneHeader"].firstMatch.exists, "Done has no header")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Done"
        shot.lifetime = .keepAlways
        add(shot)

        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 15), "Done didn't close")
        XCTAssertTrue(train.waitForExistence(timeout: 10), "The tabs didn't come back after Done")
    }

    /// Tap a button even when XCTest reports a transition in progress.
    @MainActor
    private func tapCentre(_ e: XCUIElement) {
        if e.isHittable {
            e.tap()
        } else {
            e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
    }
}

#endif
