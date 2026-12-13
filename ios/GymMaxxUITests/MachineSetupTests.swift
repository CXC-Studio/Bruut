#if !BRUUT_LOG_ONLY && DEBUG && targetEnvironment(simulator)
import XCTest

/// Disposable adult simulator only. The fixture starts on the real Equipment route.
final class MachineSetupTests: XCTestCase {
    @MainActor
    func testMachineSelectionCanBeCleared() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-onboarded", "YES", "-firstWorkoutDone", "YES",
                               "-healthOff", "YES", "-screen", "equipment"]
        app.launch()
        let all = app.descendants(matching: .any)
        func reveal(_ id: String) -> XCUIElement {
            let element = all[id].firstMatch
            for _ in 0..<8 {
                if element.waitForExistence(timeout: 1), element.isHittable { break }
                app.swipeUp()
            }
            XCTAssertTrue(element.isHittable, "Missing or covered " + id)
            return element
        }
        XCTAssertTrue(all["barPicker"].firstMatch.waitForExistence(timeout: 25))
        reveal("machineStations").tap()
        reveal("stationList-c-fly").tap()
        let field = reveal("newStationName")
        let label = "Fixture " + String(UUID().uuidString.prefix(8))
        field.tap()
        field.typeText(label)
        reveal("saveStation").tap()
        let choice = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "stationChoice-", label)).firstMatch
        if !choice.exists { app.swipeDown() }
        XCTAssertTrue(choice.waitForExistence(timeout: 5))
        XCTAssertTrue(choice.isSelected)
        let clear = all["stationUnassigned"].firstMatch
        for _ in 0..<8 where !clear.isHittable { app.swipeDown() }
        XCTAssertTrue(clear.isHittable)
        clear.tap()
        XCTAssertTrue(clear.isSelected)
        XCTAssertFalse(choice.isSelected)
    }
}
#endif
