import XCTest

/// Walks every Sprint screen and saves screenshots. CI passes SCREENSHOT_DIR
/// (as TEST_RUNNER_SCREENSHOT_DIR) and uploads the folder; the same images are
/// also attached to the test result.
///
/// The app is launched with -uiTesting, which turns off animations and live
/// clocks so it goes idle between queries. Steps that can't find their
/// element are noted and skipped rather than failing the whole walk.
final class ScreenshotTests: XCTestCase {
    private var app: XCUIApplication!
    private var dir = ""
    private var missed: [String] = []

    @MainActor
    func testCaptureScreens() throws {
        continueAfterFailure = true
        app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-onboarded", "NO", "-waterOz", "58"]
        app.launch()

        dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] ?? NSTemporaryDirectory()
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)

        // Onboarding and Home
        _ = element("glowNext").waitForExistence(timeout: 10)
        snap("01-onboarding")
        tap("glowNext")
        snap("01b-onboarding-2")
        tap("glowNext")
        snap("01c-onboarding-3")
        tap("getStarted")

        // The fourteen first-run screens
        _ = element("obGetStarted").waitForExistence(timeout: 5)
        snap("01d-ob-welcome")
        tap("obGetStarted")
        let nameField = element("obName")
        if nameField.waitForExistence(timeout: 5) {
            nameField.tap()
            nameField.typeText("Skyler")
        }
        snap("01e-ob-name")
        tap("obContinue")
        snap("01f-ob-goal")
        tap("obContinue")
        snap("01g-ob-experience")
        tap("obContinue")
        tap("days-4")
        snap("01h-ob-days")
        tap("obContinue")
        snap("01i-ob-equipment")
        tap("gym-1")
        tap("home-trapbar")
        tap("home-belt")
        reveal("home-belt")
        snap("01i2-ob-home-gym")
        top()
        tap("gym-0")
        tap("obContinue")
        snap("01j-ob-lifts")
        tap("obContinue")
        snap("01k-ob-health")
        tap("obContinue")
        _ = element("obReadiness").waitForExistence(timeout: 5)
        snap("01l-ob-recovery")
        tap("obContinue")
        snap("01m-ob-building")
        tap("obContinue")
        snap("01n-ob-reveal")
        tap("obStartProgram")
        _ = element("paywallBuy").waitForExistence(timeout: 5)
        snap("01o-paywall-yearly")
        tap("plan-monthly")
        snap("01p-paywall-monthly")
        tap("paywallClose")
        snap("01q-ob-save")
        tap("obNotNow")
        snap("01r-ob-first-workout")
        tap("obAllowAlerts")
        snap("01s-ob-alerts-on")
        tap("obLater")
        _ = element("startWorkout").waitForExistence(timeout: 5)
        snap("02-home")
        tab("Start")
        snap("02a-start-tab")
        tab("Home")

        // Train, preview and lift details
        tab("Train")
        snap("03-train")
        tap("changeProgram")
        snap("03b-program-picker")
        tap("program-0")
        snap("03c-program-detail")
        tap("checkMaxes")
        snap("03d-program-maxes")
        back()
        back()
        back()
        tap("programToday")
        snap("03e-program-day")
        segment("Red")
        snap("03f-program-day-red")
        back()
        // Switch to push pull legs for the rest of the walk, the way a
        // person would: picker, program page, Start program.
        tap("changeProgram")
        reveal("program-4")
        tap("program-4")
        tap("startProgram")
        tap("trainStart")
        snap("04-preview")
        tap("trainTogether")
        snap("04b-train-together")
        tap("together-Theo")
        snap("04c-train-together-added")
        back()
        tap("lift-bench")
        snap("05-lift-history")
        segment("Records")
        snap("06-lift-records")
        segment("How to")
        snap("07-lift-how-to")
        tap("close")

        // Logger and rest
        tap("previewStart")
        _ = element("check-0").waitForExistence(timeout: 5)
        snap("08-logger")
        tap("check-0")
        // 230 × 6 beats the bench's estimated max, so the gold moment shows.
        _ = element("recordHero").waitForExistence(timeout: 5)
        snap("08b-record-moment")
        tap("recordNext")
        snap("09-logger-rest")
        press("openLive")
        snap("09b-live-workout")
        tap("backToLift")
        tap("liftTitle")
        snap("10-lift-over-logger")
        tap("close")

        // Dumbbells: weight per hand, which pair to grab, and one-arm lifts left and right
        tap("openLive")
        tap("live-incline")
        tap("key-8")
        tap("key-5")
        snap("10b-logger-dumbbell-pair")
        press("openLive")
        tap("addLift")
        snap("10c-exercise-library")
        reveal("exercise-bb-trap")
        snap("10c2-library-back-icons")
        tap("station-legPress")
        snap("10c3-library-station")
        tap("station-legPress")
        tap("kit-Dumbbells")
        snap("10d-library-dumbbells")
        tap("exercise-db-row")
        _ = element("liftKit").waitForExistence(timeout: 5)
        snap("10e-logger-single-arm")
        tap("minimiseWorkout")
        snap("11-workout-accessory")

        // Eat, add food, serving
        tab("Eat")
        snap("12-eat")
        tap("add-Dinner")
        tap("quickAdd-0")
        tap("quickAdd-1")
        snap("13-add-food-plate")
        tap("food-2")
        snap("14-serving")
        tap("addServing")
        // Wait for the serving sheet to close: a tap while it slides away is
        // lost, and the add sheet then covers the tab bar for Health.
        _ = element("addServing").waitForNonExistence(timeout: 3)
        Thread.sleep(forTimeInterval: 0.4)
        tap("logPlate")
        Thread.sleep(forTimeInterval: 1.0)
        if element("plateTray").exists { tap("logPlate"); Thread.sleep(forTimeInterval: 1.0) }
        if element("plateTray").exists { tap("close") }
        _ = element("foodSearch").waitForNonExistence(timeout: 3)

        // Health
        tab("Health")
        snap("15-health-today")
        // The readings sit in the hero now; 15b is the plan and the day below it.
        app.swipeUp(velocity: .slow)
        snap("15b-health-readings")
        reveal("sleepScore")
        snap("15c-health-sleep")
        // The sleep chart sits at the bottom with the score, so 15c shows both.

        // Steps
        top()
        reveal("stepsCard")
        tap("stepsCard")
        _ = element("stepDial").waitForExistence(timeout: 5)
        snap("34-steps")
        reveal("stepHours")
        snap("34b-steps-hours")
        reveal("stepSource")
        tap("stepSource")
        snap("34c-steps-source")
        reveal("stepGoal")
        snap("34d-steps-goal")
        reveal("stepCut")
        snap("34e-steps-cut")
        // Trends and awards sit at the bottom with the cut, so 34e shows all three.
        reveal("stepAward-steps-best")
        tap("stepAward-steps-best")
        snap("34h-steps-award")
        let closeAward = app.buttons["Close"].firstMatch
        if closeAward.waitForExistence(timeout: 3) { closeAward.tap() } else { app.swipeDown(velocity: .fast) }
        top()
        back()

        top()
        segment("Body")
        snap("16-health-body")
        segment("Stack")
        snap("17-health-stack")
        segment("Labs")
        snap("18-health-labs")
        tap("marker-ldl")
        snap("19-lab-marker")
        tap("close")

        // You
        tap("profileButton")
        snap("20-profile")
        reveal("monthlyRecap")
        tap("monthlyRecap")
        _ = element("monthlyRecapView").waitForExistence(timeout: 5)
        snap("20a-monthly-recap")
        tap("recapBack")
        if element("monthlyRecapView").waitForExistence(timeout: 1.5) {
            // Back by the edge swipe if the button's tap was lost.
            let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5))
            edge.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)))
        }
        if element("monthlyRecapView").waitForExistence(timeout: 1.5) {
            // Still there: tapping the selected tab pops its stack to the
            // root, then the avatar opens Profile again.
            let selected = app.tabBars.buttons.matching(NSPredicate(format: "isSelected == true")).firstMatch
            if selected.exists { selected.tap(); Thread.sleep(forTimeInterval: 0.8) }
            tap("profileButton")
            missed.append("recapBack")
        }
        top()
        reveal("badge-three-plates")
        snap("20b-badges")
        tap("badge-three-plates")
        snap("21-badge")
        let closeEarned = app.buttons["Close"].firstMatch
        if closeEarned.waitForExistence(timeout: 3) { closeEarned.tap() }
        tap("badge-four-plates")
        snap("21g-badge-locked")
        let close = app.buttons["Close"].firstMatch
        if close.waitForExistence(timeout: 3) { close.tap() }

        // Settings, notifications and the paywall from Profile
        app.swipeUp(velocity: .fast)
        tap("openSettings")
        _ = element("settingsNotifications").waitForExistence(timeout: 5)
        snap("21b-settings")
        reveal("privacyPolicy")
        tap("privacyPolicy")
        _ = element("privacyPolicyView").waitForExistence(timeout: 5)
        snap("21c-privacy-policy")
        back()
        reveal("aboutCredits")
        app.swipeUp(velocity: .slow)
        snap("21c2-about")
        top()
        tap("settingsNotifications")
        snap("21c-notifications")
        app.swipeUp(velocity: .slow)
        snap("21d-notification-preview")
        back()
        tap("settingsFeel")
        _ = element("restSound-bell").waitForExistence(timeout: 5)
        snap("21f-sounds-haptics")
        back()
        back()
        app.swipeDown(velocity: .fast)
        app.swipeDown(velocity: .fast)
        tap("profileTryPro")
        _ = element("paywallBuy").waitForExistence(timeout: 5)
        snap("21e-paywall-from-profile")
        tap("paywallClose")

        // Back to the workout and finish
        tap("workoutAccessory")
        tap("finishWorkout")
        confirmFinish()
        _ = element("saveWorkout").waitForExistence(timeout: 5)
        snap("22-done")
        tap("saveWorkout")

        // Day one, with Apple Health off, offline, and a workout Health didn't take
        app.terminate()
        app.launchArguments = ["-uiTesting", "-onboarded", "YES", "-firstWorkoutDone", "NO", "-healthOff", "YES",
                               "-forceOffline", "YES", "-forceSyncFail", "YES", "-waterOz", "58"]
        app.launch()
        _ = element("dayOneStart").waitForExistence(timeout: 10)
        snap("23-day-one")
        app.swipeUp(velocity: .slow)
        snap("23b-health-off")
        app.swipeDown(velocity: .fast)
        tap("dayOneStart")
        _ = element("offlineBanner").waitForExistence(timeout: 5)
        snap("24-offline-logger")
        tap("finishWorkout")
        confirmFinish()
        _ = element("notSavedCard").waitForExistence(timeout: 5)
        snap("25-didnt-save")
        tap("saveWorkout")

        // Coming back: weekly streak with a rest day, the Monday recap,
        // the comeback after a week off, and the first 12 sessions
        relaunch(["-restDay", "YES"])
        _ = element("weeklyStreak").waitForExistence(timeout: 10)
        snap("26-home-streak-rest-day")
        tap("recapCard")
        _ = element("recapPage0").waitForExistence(timeout: 5)
        snap("27-recap-week")
        tap("recapNext")
        snap("27b-recap-sleep")
        tap("recapNext")
        snap("27c-recap-next-week")
        tap("recapNext")

        // The muscle map: sets this week, then recovery
        tap("musclesCard")
        _ = element("muscleMap").waitForExistence(timeout: 5)
        snap("32-muscles-sets")
        segment("Recovery")
        snap("32b-muscles-recovery")
        app.swipeUp(velocity: .slow)
        snap("32c-muscles-list")
        back()

        relaunch(["-lapsed", "YES", "-program", "Training Max Waves"])
        _ = element("comebackCard").waitForExistence(timeout: 10)
        snap("28-comeback")
        tab("Train")
        _ = element("welcomeBack").waitForExistence(timeout: 5)
        snap("28b-program-welcome-back")

        relaunch(["-waveDone", "YES", "-deloadSuggested", "YES", "-program", "Training Max Waves"])
        tab("Train")
        _ = element("waveDone").waitForExistence(timeout: 10)
        snap("30-wave-done")
        app.swipeUp()
        snap("30b-lighter-week")

        // Charts held mid-scrub: the header rewrites in place.
        relaunch(["-chartScrub", "YES"])
        tab("Train")
        app.swipeUp(velocity: .slow)
        app.swipeUp(velocity: .slow)
        _ = element("volumeChart").waitForExistence(timeout: 5)
        snap("33-volume-scrub")
        app.swipeDown(velocity: .fast)
        app.swipeDown(velocity: .fast)
        tap("trainStart")
        tap("lift-bench")
        _ = element("strengthChart").waitForExistence(timeout: 5)
        snap("33b-strength-scrub")
        tap("close")
        back()
        tab("Health")
        reveal("sleepChart")
        snap("33c-sleep-scrub")
        top()
        segment("Body")
        reveal("bodyweightChart")
        snap("33d-bodyweight-scrub")

        // Steps on a big day: laps past 2x and turns gold for a new best.
        relaunch(["-stepsBest", "YES"])
        tab("Health")
        reveal("stepsCard")
        tap("stepsCard")
        _ = element("stepDial").waitForExistence(timeout: 5)
        snap("34i-steps-best")
        back()

        // The day after heavy legs: the goal bends.
        relaunch(["-stepDay", "legDay"])
        tab("Health")
        reveal("stepsCard")
        tap("stepsCard")
        reveal("stepGoal")
        snap("34j-steps-leg-day")
        back()

        // Today's call when readings agree something's off.
        relaunch(["-verdict", "hold", "-legsYesterday", "YES"])
        tab("Health")
        snap("35-health-hold")
        reveal("readings")
        snap("35b-health-hold-readings")
        relaunch(["-verdict", "back-off"])
        tab("Health")
        snap("35c-health-back-off")
        relaunch(["-deloadSuggested", "YES", "-program", "Training Max Waves"])
        tab("Health")
        _ = element("healthDeload").waitForExistence(timeout: 5)
        snap("36-health-deload")
        top()
        segment("Stack")
        snap("36b-health-stack-evidence")
        segment("Labs")
        reveal("marker-ck")
        tap("marker-ck")
        snap("36c-lab-ck")
        tap("close")

        // Your numbers: the hub, each calculator, then Eat's nudge and Train's percent.
        relaunch(["-program", "6-Day Push Pull Legs"])
        tap("profileButton")
        tap("coachVoice")
        _ = element("voicePicker").waitForExistence(timeout: 5)
        snap("38-coach-voice")
        tap("voice-Raw")
        snap("38b-coach-voice-raw")
        tap("voice-Plain")
        back()
        tap("equipmentSettings")
        _ = element("barPicker").waitForExistence(timeout: 5)
        snap("38c-equipment")
        back()
        tap("yourNumbers")
        _ = element("calcTile-maintenance").waitForExistence(timeout: 5)
        snap("37-your-numbers", settle: 1.2)
        tap("calcTile-maintenance")
        snap("37b-maintenance")
        segment("Formula")
        snap("37b2-maintenance-formula")
        back()
        tap("calcTile-target")
        snap("37c-targets")
        tap("rate-1")
        snap("37c2-targets-fast-cut")
        segment("Bulk")
        snap("37c3-targets-bulk")
        back()
        tap("calcTile-ffmi")
        snap("37d-bmi-ffmi")
        tap("bf-1")
        snap("37d2-bmi-ffmi-tape")
        back()
        tap("calcTile-max")
        snap("37e-max")
        for _ in 0..<7 { tap("repsUp") }
        tap("pct-70")
        snap("37e2-max-high-reps")
        back()
        reveal("calcTile-score")
        tap("calcTile-score")
        snap("37f-strength-score")
        segment("IPF GL")
        snap("37f2-strength-score-gl")
        back()
        back()
        tab("Eat")
        _ = element("maintenanceNudge").waitForExistence(timeout: 5)
        snap("37g-eat-nudge")
        tab("Train")
        tap("trainStart")
        tap("previewStart")
        let weight = element("weight-0")
        if weight.waitForExistence(timeout: 5) {
            weight.press(forDuration: 0.8)
            _ = element("percentOfMax").waitForExistence(timeout: 3)
            snap("37h-train-percent")
        } else {
            missed.append("weight-0")
        }

        // The largest text sizes: nothing clips or touches.
        relaunch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"])
        tap("profileButton")
        tap("yourNumbers")
        _ = element("calcTile-maintenance").waitForExistence(timeout: 5)
        snap("37i-your-numbers-ax-xl", settle: 1.2)
        tap("calcTile-max")
        snap("37j-max-ax-xl")
        back()
        reveal("calcTile-score")
        tap("calcTile-score")
        snap("37k-score-ax-xl")

        relaunch(["-splashHold", "YES"])
        snap("31-splash", settle: 1.5)

        relaunch(["-firstSessions", "YES"])
        _ = element("firstSessions").waitForExistence(timeout: 10)
        snap("29-first-sessions")

        // Profile after a few months of training, next to the new-account one in 20.
        relaunch([])
        // Home on a normal trained day, top and bottom
        _ = element("weeklyStreak").waitForExistence(timeout: 10)
        snap("26a-home-trained")
        app.swipeUp(velocity: .slow)
        snap("26b-home-trained-lower")
        top()
        tap("profileButton")
        _ = element("profileTryPro").waitForExistence(timeout: 5)
        snap("20c-profile-trained")

        if !missed.isEmpty {
            print("SKIPPED STEPS: " + missed.joined(separator: ", "))
            let note = XCTAttachment(string: "Skipped steps: " + missed.joined(separator: ", "))
            note.name = "skipped-steps"
            note.lifetime = .keepAlways
            add(note)
        }
    }

    // MARK: Helpers

    @MainActor
    private func relaunch(_ extra: [String]) {
        app.terminate()
        app.launchArguments = ["-uiTesting", "-onboarded", "YES", "-firstWorkoutDone", "YES", "-healthOff", "NO", "-waterOz", "58"] + extra
        app.launch()
    }

    @MainActor
    private func snap(_ name: String, settle: TimeInterval = 0.8) {
        Thread.sleep(forTimeInterval: settle)
        let shot = XCUIScreen.main.screenshot()
        try? shot.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    /// Finishing with sets left asks first; say yes when it does.
    private func confirmFinish() {
        let yes = app.buttons["Finish and save"]
        if yes.waitForExistence(timeout: 2) { yes.tap() }
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    /// Taps the element with this accessibility identifier, if it shows up.
    @MainActor
    private func tap(_ id: String, timeout: TimeInterval = 5) {
        let e = element(id)
        guard e.waitForExistence(timeout: timeout) else { missed.append(id); return }
        if !e.isHittable { app.swipeDown(velocity: .fast) }
        // The swipe can close a sheet and take the element with it.
        guard e.exists else { missed.append(id); return }
        clearOfBars(e)
        guard e.exists else { missed.append(id); return }
        // Glass trays and sheets can report a visible button as not
        // hittable; tap its centre instead of skipping it.
        if e.isHittable { e.tap() } else { e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
    }

    /// Taps in place, with no scroll first. A swipe down over the logger
    /// minimises it, so the logger's own top bar is pressed this way.
    @MainActor
    private func press(_ id: String, timeout: TimeInterval = 5) {
        let e = element(id)
        guard e.waitForExistence(timeout: timeout) else { missed.append(id); return }
        e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    /// A button at the bottom of a scroll view can sit under the workout
    /// accessory or the tab bar, where a tap lands on the bar instead. Scroll
    /// it up into the clear first. Elements that belong to the bars stay put.
    @MainActor
    private func clearOfBars(_ e: XCUIElement) {
        let acc = element("workoutAccessory")
        let accFrame = acc.exists && acc.isHittable ? acc.frame : .null
        let bar = app.tabBars.firstMatch
        let barFrame = bar.exists && bar.isHittable ? bar.frame : .null
        guard !accFrame.isNull || !barFrame.isNull else { return }
        let limit = min(accFrame.isNull ? .infinity : accFrame.minY, barFrame.isNull ? .infinity : barFrame.minY)
        for _ in 0..<4 {
            let f = e.frame
            if accFrame.contains(f) || barFrame.contains(f) { return }
            if f.maxY <= limit - 8 { return }
            app.swipeUp(velocity: .slow)
        }
    }

    /// Scrolls up until the element sits in the top half of the screen.
    @MainActor
    private func reveal(_ id: String, swipes: Int = 8) {
        let e = element(id)
        let height = app.frame.height
        for _ in 0..<swipes {
            if e.exists, e.isHittable, e.frame.minY < height * 0.55 { return }
            app.swipeUp(velocity: .slow)
        }
        if !e.exists { missed.append(id) }
    }

    /// Back to the top of the scroll view.
    @MainActor
    private func top() {
        for _ in 0..<3 { app.swipeDown(velocity: .fast) }
    }

    /// The navigation bar's back button.
    @MainActor
    private func back() {
        let b = app.navigationBars.buttons.element(boundBy: 0)
        guard b.waitForExistence(timeout: 3) else { missed.append("back"); return }
        b.tap()
    }

    /// Picks a segment in the screen's segmented control.
    @MainActor
    private func segment(_ label: String) {
        // Health's sections are a custom bar, the rest are segmented controls.
        let pane = app.buttons["pane-\(label)"].firstMatch
        if pane.exists { pane.tap(); return }
        let b = app.segmentedControls.buttons[label].firstMatch
        guard b.waitForExistence(timeout: 5) else {
            if pane.waitForExistence(timeout: 2) { pane.tap(); return }
            missed.append(label); return
        }
        b.tap()
    }

    /// Switches tab. The glass bar shrinks on scroll; scrolling up brings it back.
    @MainActor
    private func tab(_ label: String) {
        var b = app.tabBars.buttons[label].firstMatch
        if !b.waitForExistence(timeout: 3) || !b.isHittable {
            app.swipeDown(velocity: .fast)
            b = app.tabBars.buttons[label].firstMatch
        }
        if !b.waitForExistence(timeout: 3) { b = app.buttons[label].firstMatch }
        guard b.waitForExistence(timeout: 3) else { missed.append("tab \(label)"); return }
        b.tap()
        // A tap that lands while a sheet is still closing is lost; try once more.
        Thread.sleep(forTimeInterval: 0.6)
        if b.exists, !b.isSelected { b.tap() }
    }
}
