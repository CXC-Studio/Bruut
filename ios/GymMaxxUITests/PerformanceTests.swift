import XCTest

/// Speed checks: launch time and frame hitches while scrolling and logging.
/// CI runs these on their own and prints every "PERF" line into the job
/// summary, so each change can be compared before and after. They never fail
/// the build: Simulator timings on a shared runner are for comparison, not
/// for absolute targets.
///
/// The app is launched with -measure, which starts a display-link meter and
/// shows its running totals in a label the test reads (see Perf.swift).
final class PerformanceTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = true
    }

    /// Apple's launch metric: process start until the app answers input.
    @MainActor
    func testLaunchMetric() {
        let options = XCTMeasureOptions()
        options.iterationCount = 5
        measure(metrics: [XCTApplicationLaunchMetric(waitUntilResponsive: true)], options: options) {
            let a = XCUIApplication()
            a.launchArguments = ["-uiTesting", "-onboarded", "YES", "-program", "6-Day Push Pull Legs"]
            a.launch()
        }
    }

    /// Launch to first frame, read from inside the app: the first run after
    /// install, then warm launches.
    @MainActor
    func testLaunchToFirstFrame() {
        var runs: [Double] = []
        for i in 0..<5 {
            launch()
            let ms = read()["launch"] ?? 0
            runs.append(ms)
            print("PERF launch run \(i + 1): \(Int(ms)) ms")
        }
        let warm = runs.dropFirst().sorted()
        if !warm.isEmpty { print("PERF launch first: \(Int(runs[0])) ms, warm median: \(Int(warm[warm.count / 2])) ms") }
    }

    @MainActor
    func testScrollAndLogger() {
        launch()

        watch("home") { fling() }

        tab("Train")
        tap("exerciseLibrary")
        _ = element("librarySearch").waitForExistence(timeout: 5)
        watch("library") { fling(5) }
        tap("libraryDone")

        tab("Health")
        watch("health") { fling() }
        tap("stepsCard")
        _ = app.staticTexts.firstMatch.waitForExistence(timeout: 3)
        watch("steps") { fling() }
        app.navigationBars.buttons.element(boundBy: 0).tapIfThere()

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
            // A heavy enough set is a record: its moment covers the logger.
            if element("recordNext").waitForExistence(timeout: 1) { tap("recordNext") }
            tap("weight-1")
            for k in ["key-2", "key-2", "key-5"] { tap(k) }
        }
    }

    // MARK: - Helpers

    @MainActor
    private func launch() {
        app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-onboarded", "YES", "-program", "6-Day Push Pull Legs", "-measure"]
        app.launch()
        _ = app.staticTexts["perfMeter"].waitForExistence(timeout: 15)
        Thread.sleep(forTimeInterval: 1.5)
    }

    @MainActor
    private func read() -> [String: Double] {
        let meter = app.staticTexts["perfMeter"]
        guard meter.waitForExistence(timeout: 3) else { return [:] }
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
        let rate = secs > 0 ? hitchMS / secs : 0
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
        guard e.waitForExistence(timeout: 5) else { print("PERF missed \(id)"); return }
        if !e.isHittable { app.swipeDown(velocity: .fast) }
        e.tap()
    }

    @MainActor
    private func tab(_ label: String) {
        var b = app.tabBars.buttons[label].firstMatch
        if !b.waitForExistence(timeout: 3) || !b.isHittable {
            app.swipeDown(velocity: .fast)
            b = app.tabBars.buttons[label].firstMatch
        }
        guard b.waitForExistence(timeout: 3) else { print("PERF missed tab \(label)"); return }
        b.tap()
        Thread.sleep(forTimeInterval: 0.6)
    }
}

private extension XCUIElement {
    func tapIfThere() { if waitForExistence(timeout: 2) { tap() } }
}
