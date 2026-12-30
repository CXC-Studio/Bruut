#if DEBUG && targetEnvironment(simulator) && !BRUUT_LOG_ONLY
import XCTest

/// Build 28: a finished workout is corrected and deleted from its own page.
/// Opens the demo lifter's latest workout from the calendar, edits a set's
/// weight and saves; Edit again shows the saved number. Then Delete workout,
/// confirmed: the workout's page closes, the calendar loses it and Undo
/// shows; Undo puts it back as it was saved. The same delete from Profile's
/// calendar, a cover over the tabs, has its Undo there too (build 32). Demo
/// data only (in memory).
final class WorkoutEditUITests: XCTestCase {
    /// `screen` is the walk's stop to open on; nil is Home.
    @MainActor private func launch(_ screen: String? = "calendar") -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-onboarded", "YES", "-firstWorkoutDone", "YES", "-weightUnit", "lb",
                               "-AppleLanguages", "(en)", "-AppleLocale", "en_US"] + (screen.map { ["-screen", $0] } ?? [])
        app.launch()
        XCTAssertTrue(app.buttons["tab.Progress"].waitForExistence(timeout: 35))
        return app
    }

    @MainActor private func find(_ id: String, _ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    /// What's on screen, for a failure: the identifiers shown.
    @MainActor private func shown(_ app: XCUIApplication) -> String {
        let ids = app.descendants(matching: .any).allElementsBoundByIndex.prefix(400)
            .map(\.identifier).filter { !$0.isEmpty }
        return Array(NSOrderedSet(array: ids)).compactMap { $0 as? String }.prefix(60).joined(separator: " ")
    }

    /// Scrolls until the control is in the upper part of the screen, clear
    /// of the nav, then taps it.
    @MainActor private func tap(_ id: String, _ app: XCUIApplication, timeout: TimeInterval = 10) {
        let item = find(id, app)
        guard item.waitForExistence(timeout: timeout) else {
            XCTFail("No \(id). On screen: \(shown(app))")
            return
        }
        for _ in 0..<10 {
            if item.exists, item.isHittable, item.frame.maxY < app.frame.maxY - 140 { break }
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.04, dy: 0.6))
            let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.04, dy: 0.35))
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        XCTAssertTrue(item.exists && item.isHittable, "Unreachable control \(id)")
        item.tap()
    }

    /// Opens the calendar's workout and its edit page.
    @MainActor private func openEditor(_ app: XCUIApplication) {
        tap("calendarDayCard", app, timeout: 15)
        tap("editWorkout", app)
        XCTAssertTrue(find("workoutEdit", app).waitForExistence(timeout: 10), "The edit page didn't open")
    }

    @MainActor private func weight(_ app: XCUIApplication) -> String {
        let field = find("editWeight-0-0", app)
        XCTAssertTrue(field.waitForExistence(timeout: 10), "No first set")
        return field.value as? String ?? ""
    }

    /// The confirmation's Delete workout key, not the page's own. The
    /// dialog's button carries its identifier on itself and on its inner
    /// element, so the query matches twice: take the first.
    @MainActor private func confirmDelete(_ app: XCUIApplication) {
        let byID = app.buttons.matching(identifier: "editConfirmDelete").firstMatch
        if byID.waitForExistence(timeout: 5) {
            byID.tap()
            return
        }
        let keys = app.buttons.matching(NSPredicate(format: "label == %@ AND identifier != %@",
                                                    "Delete workout", "editDeleteWorkout"))
        XCTAssertTrue(keys.firstMatch.waitForExistence(timeout: 5), "The delete wasn't asked to be confirmed")
        keys.firstMatch.tap()
    }

    @MainActor func testEditASetThenDeleteAndUndo() {
        let app = launch()
        openEditor(app)
        let before = weight(app)
        let typed = before == "123" ? "124" : "123"

        // Edit the first set's weight and save.
        let field = find("editWeight-0-0", app)
        // The number is centred in its box (build 31), so a tap on the
        // box's middle can put the caret before it, where Delete finds
        // nothing. So: take the keyboard with a tap, delete, and read the
        // box back. While anything is left, put the caret past the number's
        // end (inside the field itself: its last 6 pt are padding, and a tap
        // there took no focus) and delete again. Type the new number only
        // into an empty box, and once more from empty if a key was lost.
        field.tap()
        var reads = field.value as? String ?? ""
        for round in 0..<4 where reads != typed {
            if round > 0 { field.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).tap() }
            if !reads.isEmpty {
                field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: reads.count + 2))
                reads = field.value as? String ?? ""
            }
            if reads.isEmpty {
                field.typeText(typed)
                reads = field.value as? String ?? ""
            }
        }
        XCTAssertEqual(field.value as? String, typed)
        app.buttons["editSave"].firstMatch.tap()
        let page = find("workoutEdit", app)
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: page)
        if XCTWaiter.wait(for: [gone], timeout: 10) != .completed {
            let problem = find("editProblem", app)
            XCTFail("Save didn't close the edit page: \(problem.exists ? problem.label : "no problem shown")")
            return
        }
        XCTAssertTrue(find("sharePastWorkout", app).waitForExistence(timeout: 10), "Save didn't return to the workout")

        // Edit again: the saved number is there.
        tap("editWorkout", app)
        XCTAssertTrue(page.waitForExistence(timeout: 10))
        XCTAssertEqual(weight(app), typed, "The edit wasn't saved")

        // Delete it, confirmed: back on the calendar, with Undo.
        tap("editDeleteWorkout", app)
        confirmDelete(app)
        let toast = find("undoToast", app)
        XCTAssertTrue(toast.waitForExistence(timeout: 10), "No Undo after deleting")
        // Only the top page of a stack is in the tree: the calendar's grid
        // there means both pages above it closed.
        XCTAssertTrue(find("calendarGrid", app).waitForExistence(timeout: 15),
                      "Deleting should go back to the calendar. On screen: \(shown(app))")
        XCTAssertFalse(find("sharePastWorkout", app).exists, "The deleted workout's page stayed open")
        XCTAssertFalse(page.exists, "The edit page stayed open")

        // Undo puts it back, as saved.
        toast.tap()
        let undone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: toast)
        XCTAssertEqual(XCTWaiter.wait(for: [undone], timeout: 20), .completed, "Undo stayed up")
        openEditor(app)
        XCTAssertEqual(weight(app), typed, "Undo didn't bring the workout back as it was saved")
    }

    /// Build 32: Profile is a cover, so the tabs' toast was behind it and its
    /// time ran out unseen.
    @MainActor func testDeletingFromProfileShowsUndoThere() {
        let app = launch(nil)
        let avatar = app.buttons["profileButton"].firstMatch
        XCTAssertTrue(avatar.waitForExistence(timeout: 15), "No avatar on Home")
        avatar.tap()
        XCTAssertTrue(find("profileStats", app).waitForExistence(timeout: 15), "Profile didn't open")
        tap("statWorkouts", app)
        XCTAssertTrue(find("calendarGrid", app).waitForExistence(timeout: 15), "Profile's workouts didn't open the calendar")
        openEditor(app)
        let before = weight(app)

        tap("editDeleteWorkout", app)
        confirmDelete(app)
        XCTAssertTrue(find("calendarGrid", app).waitForExistence(timeout: 15),
                      "Deleting should go back to Profile's calendar. On screen: \(shown(app))")
        let toast = find("undoToast", app)
        XCTAssertTrue(toast.waitForExistence(timeout: 10), "No Undo over Profile after deleting")
        XCTAssertTrue(toast.isHittable, "Undo is behind Profile")
        XCTAssertLessThan(toast.frame.maxY, app.frame.maxY, "Undo hangs off the screen")

        // Undo puts it back, still in Profile.
        toast.tap()
        let undone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: toast)
        XCTAssertEqual(XCTWaiter.wait(for: [undone], timeout: 20), .completed, "Undo stayed up")
        openEditor(app)
        XCTAssertEqual(weight(app), before, "Undo didn't bring the workout back")
    }
}
#endif
