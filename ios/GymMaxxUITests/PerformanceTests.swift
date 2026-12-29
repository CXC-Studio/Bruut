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

        // Home's Library is under the card and its sections.
        reach("exerciseLibrary")
        tap("exerciseLibrary")
        XCTAssertTrue(element("librarySearch").waitForExistence(timeout: 12))
        watch("library") { fling(5) }
        // The library is a page in Home's stack, with its own back.
        tap("back")

        tab("Progress")
        watch("progress") { fling() }
        // Steps lives on the Health tab (build 23). Test Back while it is
        // visible. On a zoom destination an extra downward drag at the top
        // can dismiss the page on its own.
        tab("Health")
        let steps = element("healthSteps")
        let quietSteps = element("stepsEmpty")
        func openSteps() {
            for _ in 0..<9 {
                if steps.exists && steps.isHittable && steps.frame.midY < app.frame.maxY - 106 { break }
                if steps.exists && steps.frame.midY < app.frame.minY + 70 { app.swipeDown() }
                else { app.swipeUp() }
            }
            XCTAssertTrue(steps.isHittable, "Health must expose Steps")
            steps.tap()
            XCTAssertTrue(quietSteps.waitForExistence(timeout: 15), "Local Steps did not open")
        }
        openSteps()
        let stepsBack = app.buttons["back"].firstMatch
        XCTAssertTrue(stepsBack.waitForExistence(timeout: 10), "Steps needs a Back button")
        XCTAssertTrue(stepsBack.isHittable, "Back was unreachable upon opening Steps")
        stepsBack.tap()
        XCTAssertTrue(quietSteps.waitForNonExistence(timeout: 10))
        XCTAssertTrue(steps.waitForExistence(timeout: 10), "Back should return to Health")
        print("PERF Steps Back returned to Health")
        openSteps()
        watch("steps") {
            for _ in 0..<4 { app.swipeUp(velocity: .fast) }
            for _ in 0..<4 {
                if stepsBack.exists && stepsBack.isHittable { break }
                if steps.exists && steps.isHittable { break }
                app.swipeDown(velocity: .fast)
            }
        }
        if stepsBack.exists && stepsBack.isHittable {
            stepsBack.tap()
        } else if !steps.exists {
            // The selected tab returns to its root even from a scrolled page.
            print("PERF returning via Health tab after scrolling")
            tab("Health")
        } else {
            print("PERF Health already visible after swipe")
        }
        XCTAssertTrue(quietSteps.waitForNonExistence(timeout: 10))
        XCTAssertTrue(steps.waitForExistence(timeout: 10), "Expected Health after Steps")

        tab("Home")
        tap("todayHero")
        tap("lift-bench")
        XCTAssertTrue(element("liftPane").waitForExistence(timeout: 12))
        // Pulling down from the top of a sheet dismisses it. Scroll the
        // history upward, then close it with the pinned footer action.
        watch("lift history") {
            for _ in 0..<3 { app.swipeUp(velocity: .fast) }
        }
        let close = app.buttons.matching(NSPredicate(format: "label == %@", "Close")).allElementsBoundByIndex.last(where: { $0.isHittable })
        try XCTUnwrap(close, "Lift history close action").tap()
        XCTAssertTrue(element("liftPane").waitForNonExistence(timeout: 12))

        // The Start button is pinned. Swiping the list cannot reveal it.
        // Wait for the zoom sheet to finish dismissing and test the actual
        // button, not a background carrying the same identifier.
        let start = app.buttons.matching(identifier: "previewStart").firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 15), "Missing preview Start button")
        let deadline = Date().addingTimeInterval(12)
        while !start.isHittable && Date() < deadline { Thread.sleep(forTimeInterval: 0.3) }
        let tabs = app.buttons["tab.Home"].firstMatch
        let bounds = start.frame
        print("PERF preview Start frame " + String(describing: bounds) + " hittable " + String(start.isHittable))
        XCTAssertTrue(start.isEnabled && app.frame.contains(bounds), "Preview Start offscreen or disabled")
        if tabs.exists { XCTAssertLessThan(bounds.midY, tabs.frame.minY, "Start covered by tabs") }
        XCTAssertTrue(start.isHittable, "Preview Start inaccessible after sheet dismissal")
        start.tap()
        XCTAssertTrue(element("check-0").waitForExistence(timeout: 20), "Start did not open the first set")
        print("PERF preview Start opened the logger")
        watch("logger taps") {
            // The set pad comes up as soon as a cell is tapped (build 29:
            // no separate keypad key), and set 2's weight is tapped to
            // bring it to that row.
            tap("weight-0")
            // Enter a real set, 45 × 8. Six digits in the same weight
            // cell would trip the independent load confirmation. The key
            // on the last field logs the set (build 30), so its tick isn't
            // tapped: that would take the set back.
            for k in ["key-4", "key-5", "key-next", "key-8", "key-next"] { tap(k) }
            Thread.sleep(forTimeInterval: 0.4)
            let completed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "1 of "), object: element("loggedSetCount"))
            wait(for: [completed], timeout: 10)
            // A record only adds a banner to the dock.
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
        let home = demo.buttons["tab.Home"].firstMatch
        XCTAssertTrue(home.waitForExistence(timeout: 20))
        #endif
    }

    @MainActor
    private func launch() {
        app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-testAccess", "-onboarded", "YES", "-program", "6-Day Push Pull Legs", "-programDone", "0", "-untrainedToday", "-homeNow", "2026-12-06T07:42", "-demoAtHomeNow", "-homeWeek", "x-x-x-p", "-stepsNone", "-measure"]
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
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    @MainActor
    private func tap(_ id: String) {
        let e = element(id)
        guard e.waitForExistence(timeout: 12) else {
            print("PERF buttons " + app.buttons.allElementsBoundByIndex.prefix(20).map { $0.identifier }.joined(separator: ", "))
            XCTFail("PERF missed \(id)")
            return
        }
        let ready = Date().addingTimeInterval(3)
        while !e.isHittable && Date() < ready { Thread.sleep(forTimeInterval: 0.2) }
        for _ in 0..<5 {
            if e.isHittable { break }
            if e.frame.midY < app.frame.midY { app.swipeDown() } else { app.swipeUp() }
        }
        XCTAssertTrue(e.isHittable, "PERF inaccessible control " + id)
        e.tap()
    }

    /// Scrolls down to a control far down the page, clear of the nav.
    @MainActor
    private func reach(_ id: String) {
        let e = element(id)
        XCTAssertTrue(e.waitForExistence(timeout: 12), "PERF missed \(id)")
        for _ in 0..<10 {
            if e.isHittable, e.frame.maxY < app.frame.maxY - 110 { break }
            app.swipeUp()
        }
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
