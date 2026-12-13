import XCTest

/// Speed checks: launch time and frame hitches while scrolling and logging.
/// CI runs these on their own and prints every "PERF" line into the job
/// summary. A missing screen or meter invalidates a measurement.
/// The test applies no absolute timing threshold on a shared runner.
///
/// The app is launched with -measure, which starts a display-link meter and
/// shows its running totals in a label the test reads (see Perf.swift).
final class PerformanceTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
    }

    /// Apple's launch metric: process start until the app answers input.
    @MainActor
    func testLaunchMetric() throws {
        try prepareSimulator()
        let options = XCTMeasureOptions()
        options.iterationCount = 5
        measure(metrics: [XCTApplicationLaunchMetric(waitUntilResponsive: true)], options: options) {
            let a = XCUIApplication()
            a.launchArguments = ["-uiTesting", "-testAccess", "-onboarded", "YES", "-program", "6-Day Push Pull Legs"]
            a.launch()
        }
    }

    /// Launch to first frame after the one-time access setup.
    @MainActor
    func testLaunchToFirstFrame() throws {
        try prepareSimulator()
        var runs: [Double] = []
        for i in 0..<5 {
            launch()
            let ms = try XCTUnwrap(read()["launch"])
            XCTAssertGreaterThan(ms, 0)
            runs.append(ms)
            print("PERF launch run \(i + 1): \(Int(ms)) ms")
        }
        let warm = runs.dropFirst().sorted()
        if !warm.isEmpty { print("PERF launch first: \(Int(runs[0])) ms, warm median: \(Int(warm[warm.count / 2])) ms") }
    }

    @MainActor
    func testScrollAndLogger() throws {
        try prepareSimulator()
        launch()

        watch("home") { fling() }

        tab("Train")
        tap("exerciseLibrary")
        _ = element("librarySearch").waitForExistence(timeout: 5)
        watch("library") { fling(5) }
        // The library is a page in Train's stack now, with its own back.
        tap("back")

        tab("Progress")
        watch("progress") { fling() }
        for _ in 0..<5 {
            if element("progressSteps").isHittable { break }
            app.swipeUp()
        }
        tap("progressSteps")
        _ = app.staticTexts.firstMatch.waitForExistence(timeout: 3)
        watch("steps") { fling() }
        app.swipeDown(velocity: .fast)
        tap("back")

        tab("Train")
        tap("trainPlan")
        tap("lift-bench")
        watch("lift history") { fling(3) }
        tap("close")

        tap("previewStart")
        _ = element("check-0").waitForExistence(timeout: 5)
        watch("logger taps") {
            // The pad comes up when a cell is tapped and goes away once a
            // set is logged, from its row or the pad, so set 2's weight is
            // tapped to bring it back.
            tap("weight-0")
            for k in ["key-1", "key-8", "key-5", "key-2", "key-3", "key-0"] { tap(k) }
            tap("check-0")
            Thread.sleep(forTimeInterval: 0.4)
            // A record only adds a banner to the dock; nothing to dismiss.
            tap("weight-1")
            for k in ["key-2", "key-2", "key-5"] { tap(k) }
        }
    }

    // MARK: - Helpers

    /// Prepare the demo account before timing launches. Release builds
    /// require the same on-screen choice as a normal install.
    @MainActor
    private func prepareSimulator() throws {
        #if BRUUT_LOG_ONLY || !targetEnvironment(simulator)
        throw XCTSkip("Use a disposable simulator and a build with training plans.")
        #else
        let demo = XCUIApplication()
        demo.launchArguments = ["-uiTesting", "-testAccess", "-onboarded", "YES", "-program", "6-Day Push Pull Legs"]
        demo.launch()
        defer { demo.terminate() }
        let train = demo.buttons["tab.Train"].firstMatch
        if train.waitForExistence(timeout: 4) { return }
        if demo.textFields["manualExercise"].exists {
            demo.swipeUp()
            demo.buttons["Change training mode"].tap()
        }
        let adult = demo.buttons["adultAccess"]
        XCTAssertTrue(adult.waitForExistence(timeout: 10))
        if !adult.isHittable { demo.swipeUp() }
        adult.tap()
        XCTAssertTrue(train.waitForExistence(timeout: 20))
        #endif
    }

    @MainActor
    private func launch() {
        app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-testAccess", "-onboarded", "YES", "-program", "6-Day Push Pull Legs", "-measure"]
        app.launch()
        XCTAssertTrue(app.staticTexts["perfMeter"].waitForExistence(timeout: 15))
        Thread.sleep(forTimeInterval: 1.5)
    }

    @MainActor
    private func read() -> [String: Double] {
        let meter = app.staticTexts["perfMeter"]
        guard meter.waitForExistence(timeout: 3) else {
            XCTFail("Missing performance meter")
            return [:]
        }
        var out: [String: Double] = [:]
        for pair in meter.label.split(separator: " ") {
            let kv = pair.split(separator: "=")
            if kv.count == 2, let v = Double(kv[1]) { out[String(kv[0])] = v }
        }
        return out
    }

    /// Runs the block and prints the hitch rate over it.
    @MainActor
    private func watch(_ name: String, _ body: () -> Void) {
        let a = read()
        body()
        Thread.sleep(forTimeInterval: 0.8)
        let b = read()
        let secs = (b["secs"] ?? 0) - (a["secs"] ?? 0)
        let hitchMS = (b["hitchms"] ?? 0) - (a["hitchms"] ?? 0)
        let hitches = Int((b["hitches"] ?? 0) - (a["hitches"] ?? 0))
        let frames = Int((b["frames"] ?? 0) - (a["frames"] ?? 0))
        guard secs > 0, frames > 0 else { XCTFail("No frames recorded for \(name)"); return }
        let rate = hitchMS / secs
        print(String(format: "PERF %@: hitch rate %.1f ms/s, %d hitches in %d frames, longest so far %.0f ms",
                     name, rate, hitches, frames, b["longest"] ?? 0))
    }

    @MainActor
    private func fling(_ times: Int = 4) {
        for _ in 0..<times { app.swipeUp(velocity: .fast) }
        for _ in 0..<times { app.swipeDown(velocity: .fast) }
    }

    @MainActor
    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    @MainActor
    private func tap(_ id: String) {
        let e = element(id)
        guard e.waitForExistence(timeout: 5) else { XCTFail("PERF missed \(id)"); return }
        if !e.isHittable { app.swipeDown(velocity: .fast) }
        e.tap()
    }

    @MainActor
    private func tab(_ label: String) {
        let b = app.buttons["tab.\(label)"].firstMatch
        if !b.waitForExistence(timeout: 3) || !b.isHittable {
            app.swipeDown(velocity: .fast)
        }
        guard b.waitForExistence(timeout: 3) else { XCTFail("PERF missed tab \(label)"); return }
        b.tap()
        Thread.sleep(forTimeInterval: 0.6)
    }
}
