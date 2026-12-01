import CryptoKit
import XCTest

/// Walks every Sprint screen and saves screenshots. CI passes SCREENSHOT_DIR
/// (as TEST_RUNNER_SCREENSHOT_DIR) and uploads the folder; the same images are
/// also attached to the test result.
///
/// The app is launched with -uiTesting, which turns off animations and live
/// clocks so it goes idle between queries.
///
/// A step that can't find its element, or a screenshot that isn't of the
/// screen it's named for, fails the test where it happens, but the walk
/// carries on (continueAfterFailure) so every other screenshot is still
/// taken. A screenshot is only written to SCREENSHOT_DIR once it checks out:
/// its `expect` element is on screen, and it isn't pixel for pixel the same
/// as an earlier one (which means the steps between them did nothing). A
/// wrong one is still attached to the test result, named "(wrong screen)".
final class ScreenshotTests: XCTestCase {
    private var app: XCUIApplication!
    private var dir = ""
    /// Steps that didn't happen. Each one has also failed the test.
    private var missed: [String] = []
    /// Steps that needed a second go but got there. They don't fail the test.
    private var notes: [String] = []
    /// Every screenshot so far by its hash, to catch a step that changed nothing.
    private var shotNames: [Data: String] = [:]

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
        snap("01-onboarding", expect: "glowNext")
        tap("glowNext")
        snap("01b-onboarding-2")
        tap("glowNext")
        snap("01c-onboarding-3")
        tap("getStarted")

        // The thirteen first-run screens
        _ = element("obGetStarted").waitForExistence(timeout: 5)
        snap("01d-ob-welcome", expect: "obGetStarted")
        tap("obGetStarted")
        let nameField = element("obName")
        if nameField.waitForExistence(timeout: 5) {
            nameField.tap()
            nameField.typeText("Skyler")
        } else {
            miss("obName: the name field never showed")
        }
        snap("01e-ob-name", expect: "obName")
        tap("obContinue")
        snap("01f-ob-goal")
        tap("obContinue")
        snap("01g-ob-experience")
        tap("obContinue")
        tap("days-4")
        snap("01h-ob-days", expect: "days-4")
        tap("obContinue")
        snap("01i-ob-equipment", expect: "gym-1")
        tap("gym-1")
        tap("home-trapbar")
        tap("home-belt")
        reveal("home-belt")
        snap("01i2-ob-home-gym", expect: "home-belt")
        top()
        tap("gym-0")
        tap("obContinue")
        snap("01j-ob-lifts")
        tap("obContinue")
        snap("01k-ob-health")
        tap("obContinue")
        _ = element("obReadiness").waitForExistence(timeout: 5)
        snap("01l-ob-recovery", expect: "obReadiness")
        tap("obContinue")
        snap("01m-ob-building")
        tap("obContinue")
        snap("01n-ob-reveal", expect: "obStartProgram")
        tap("obStartProgram")
        _ = element("paywallBuy").waitForExistence(timeout: 5)
        snap("01o-paywall-yearly", expect: "paywallBuy")
        tap("plan-monthly")
        snap("01p-paywall-monthly", expect: "paywallBuy")
        tap("paywallClose")
        snap("01r-ob-first-workout", expect: "obAllowAlerts")
        tap("obAllowAlerts")
        snap("01s-ob-alerts-on")
        tap("obLater")
        _ = element("startWorkout").waitForExistence(timeout: 5)
        snap("02-home", expect: "startWorkout")
        tab("Start")
        snap("02a-start-tab", expect: "previewStart")
        tab("Home")

        // Train, preview and lift details
        tab("Train")
        snap("03-train", expect: "changeProgram")
        tap("changeProgram")
        snap("03b-program-picker", expect: "program-0")
        tap("program-0")
        snap("03c-program-detail", expect: "checkMaxes")
        tap("checkMaxes")
        snap("03d-program-maxes", expect: "maxesLookRight")
        back()
        back()
        back()
        // The hero's Start opens the logger straight away; Plan, top right
        // of the hero (programToday), shows the day first. The red day,
        // 03f, is taken further down from a launch with -dayReadiness Red.
        tap("programToday")
        snap("03e-program-day", expect: "programStart")
        back()
        // Switch to push pull legs for the rest of the walk, the way a
        // person would: picker, program page, Start program. The programs
        // list and the program page both run under the tab bar, and Start
        // program sits at the very foot of its page: tap() scrolls each one
        // clear of the bar first, so the tap can't land on the Eat tab.
        tap("changeProgram")
        reveal("program-4")
        tap("program-4")
        tap("startProgram")
        // Start program pops back to Train. Only a split like push pull legs
        // has Plan to the workout preview (trainPlan), so finding it proves
        // the switch. Its Start (trainStart) would open the logger instead.
        tap("trainPlan", timeout: 8)
        snap("04-preview", expect: "previewStart")
        tap("trainTogether")
        snap("04b-train-together", expect: "together-Theo")
        tap("together-Theo")
        snap("04c-train-together-added", expect: "together-Theo", label: "Remove")
        back()
        tap("lift-bench")
        snap("05-lift-history", expect: "liftPane")
        segment("Records")
        snap("06-lift-records", expect: "liftPane")
        segment("How to")
        snap("07-lift-how-to", expect: "liftPane")
        tap("close")

        // Logger and rest
        tap("previewStart")
        _ = element("check-0").waitForExistence(timeout: 5)
        snap("08-logger", expect: "check-0")
        tap("check-0")
        // 230 × 6 beats the bench's estimated max, so the gold moment shows.
        _ = element("recordHero").waitForExistence(timeout: 5)
        snap("08b-record-moment", expect: "recordHero")
        tap("recordNext")
        _ = element("recordHero").waitForNonExistence(timeout: 3)
        snap("09-logger-rest", expect: "skipRest")
        openLive()
        snap("09b-live-workout", expect: "backToLift")
        tap("backToLift")
        tap("liftTitle")
        snap("10-lift-over-logger", expect: "liftPane")
        tap("close")
        _ = element("liftPane").waitForNonExistence(timeout: 3)

        // Dumbbells: weight per hand, which pair to grab, and one-arm lifts left and right
        openLive()
        tap("live-incline")
        // The pad stays down until a cell is tapped: open it on set 1's weight.
        _ = element("backToLift").waitForNonExistence(timeout: 3)
        tap("weight-0")
        tap("key-8")
        tap("key-5")
        snap("10b-logger-dumbbell-pair", expect: "liftTitle", label: "Incline")
        openLive()
        tap("addLift")
        snap("10c-exercise-library", expect: "librarySearch")
        reveal("exercise-bb-trap")
        snap("10c2-library-back-icons", expect: "exercise-bb-trap")
        // The station chips are back at the top, and Leg press is the last
        // one along: tap() scrolls up to them and along the row first.
        tap("station-legPress")
        snap("10c3-library-station", expect: "station-legPress")
        tap("station-legPress")
        tap("kit-Dumbbells")
        snap("10d-library-dumbbells", expect: "kit-Dumbbells")
        reveal("exercise-db-row")
        tap("exercise-db-row")
        _ = element("liftKit").waitForExistence(timeout: 5)
        snap("10e-logger-single-arm", expect: "liftTitle", label: "Row")
        tap("minimiseWorkout")
        snap("11-workout-accessory", expect: "workoutAccessory")

        // Eat, add food, serving
        tab("Eat")
        snap("12-eat", expect: "add-Dinner")
        tap("add-Dinner")
        tap("quickAdd-0")
        tap("quickAdd-1")
        snap("13-add-food-plate", expect: "logPlate")
        tap("food-2")
        snap("14-serving", expect: "addServing")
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
        snap("15-health-today", expect: "readings")
        // The readings sit in the hero now; 15b is the plan and the day below it.
        app.swipeUp(velocity: .slow)
        snap("15b-health-readings")
        reveal("sleepScore")
        // One swipe can already bring the sleep score up, and then 15c is 15b.
        snap("15c-health-sleep", expect: "sleepScore", allowSame: true)
        // The sleep chart sits at the bottom with the score, so 15c shows both.

        // Steps
        top()
        reveal("stepsCard")
        tap("stepsCard")
        _ = element("stepDial").waitForExistence(timeout: 5)
        snap("34-steps", expect: "stepDial")
        reveal("stepHours")
        snap("34b-steps-hours", expect: "stepHours")
        reveal("stepSource")
        tap("stepSource")
        snap("34c-steps-source", expect: "stepSource")
        reveal("stepGoal")
        snap("34d-steps-goal", expect: "stepGoal")
        reveal("stepCut")
        snap("34e-steps-cut", expect: "stepCut")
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
        snap("16-health-body", expect: "pane-Body")
        segment("Stack")
        snap("17-health-stack", expect: "pane-Stack")
        segment("Labs")
        snap("18-health-labs", expect: "marker-ldl")
        tap("marker-ldl")
        snap("19-lab-marker")
        tap("close")

        // You
        tap("profileButton")
        snap("20-profile", expect: "monthlyRecap")
        reveal("monthlyRecap")
        tap("monthlyRecap")
        _ = element("monthlyRecapView").waitForExistence(timeout: 5)
        snap("20a-monthly-recap", expect: "monthlyRecapView")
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
            notes.append("recapBack: left the monthly recap by the tab bar instead")
        }
        top()
        reveal("badge-three-plates")
        snap("20b-badges", expect: "badge-three-plates")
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
        snap("21b-settings", expect: "settingsNotifications")
        reveal("privacyPolicy")
        tap("privacyPolicy")
        _ = element("privacyPolicyView").waitForExistence(timeout: 5)
        snap("21c-privacy-policy", expect: "privacyPolicyView")
        back()
        reveal("aboutCredits")
        app.swipeUp(velocity: .slow)
        snap("21c2-about", expect: "aboutCredits")
        top()
        tap("settingsNotifications")
        snap("21c-notifications")
        app.swipeUp(velocity: .slow)
        snap("21d-notification-preview")
        back()
        tap("settingsFeel")
        _ = element("restSound-bell").waitForExistence(timeout: 5)
        snap("21f-sounds-haptics", expect: "restSound-bell")
        back()
        back()
        app.swipeDown(velocity: .fast)
        app.swipeDown(velocity: .fast)
        tap("profileTryPro")
        _ = element("paywallBuy").waitForExistence(timeout: 5)
        snap("21e-paywall-from-profile", expect: "paywallBuy")
        tap("paywallClose")

        // Back to the workout and finish
        tap("workoutAccessory")
        tap("finishWorkout")
        confirmFinish()
        _ = element("saveWorkout").waitForExistence(timeout: 5)
        snap("22-done", expect: "saveWorkout")
        tap("saveWorkout")

        // Day one, with Apple Health off, offline, and a workout Health didn't take
        app.terminate()
        app.launchArguments = ["-uiTesting", "-onboarded", "YES", "-firstWorkoutDone", "NO", "-healthOff", "YES",
                               "-forceOffline", "YES", "-forceSyncFail", "YES", "-waterOz", "58"]
        app.launch()
        _ = element("dayOneStart").waitForExistence(timeout: 10)
        snap("23-day-one", expect: "dayOneStart")
        app.swipeUp(velocity: .slow)
        snap("23b-health-off")
        app.swipeDown(velocity: .fast)
        tap("dayOneStart")
        _ = element("offlineBanner").waitForExistence(timeout: 5)
        snap("24-offline-logger", expect: "offlineBanner")
        tap("finishWorkout")
        confirmFinish()
        _ = element("notSavedCard").waitForExistence(timeout: 5)
        snap("25-didnt-save", expect: "notSavedCard")
        tap("saveWorkout")

        // Coming back: weekly streak with a rest day, the Monday recap,
        // the comeback after a week off, and the first 12 sessions
        relaunch(["-restDay", "YES"])
        _ = element("weeklyStreak").waitForExistence(timeout: 10)
        snap("26-home-streak-rest-day", expect: "weeklyStreak")
        tap("recapCard")
        _ = element("recapPage0").waitForExistence(timeout: 5)
        snap("27-recap-week", expect: "recapPage0")
        tap("recapNext")
        snap("27b-recap-sleep")
        tap("recapNext")
        snap("27c-recap-next-week")
        tap("recapNext")

        // The muscle map: sets this week, then recovery
        tap("musclesCard")
        _ = element("muscleMap").waitForExistence(timeout: 5)
        snap("32-muscles-sets", expect: "muscleMap")
        segment("Recovery")
        snap("32b-muscles-recovery", expect: "muscleMap")
        app.swipeUp(velocity: .slow)
        snap("32c-muscles-list")
        back()

        relaunch(["-lapsed", "YES", "-program", "Training Max Waves"])
        _ = element("comebackCard").waitForExistence(timeout: 10)
        snap("28-comeback", expect: "comebackCard")
        tab("Train")
        // Train shows one card at a time above the hero, folded to a row
        // (banner-...) that opens in place.
        _ = element("welcomeBack").waitForExistence(timeout: 5)
        snap("28b-program-welcome-back", expect: "welcomeBack")
        tap("banner-welcomeBack")
        snap("28c-welcome-back-open", expect: "pickUpDay")

        // With both waiting, the lighter week comes first (it changes this
        // week's weights); Not yet brings the finished wave up next.
        relaunch(["-waveDone", "YES", "-deloadSuggested", "YES", "-program", "Training Max Waves"])
        tab("Train")
        _ = element("deloadCard").waitForExistence(timeout: 10)
        tap("banner-deloadCard")
        snap("30b-lighter-week", expect: "takeDeload")
        tap("deloadNotYet")
        tap("banner-waveDone")
        snap("30-wave-done", expect: "startWave")

        // The day page on a red day: 10% lighter, no all-out set, and As
        // written to overrule it. The page has no readiness picker, so the
        // launch sets it (-dayReadiness only works under -uiTesting).
        relaunch(["-program", "Training Max Waves", "-dayReadiness", "Red"])
        tab("Train")
        tap("programToday")
        snap("03f-program-day-red", expect: "asWritten")

        // Charts held mid-scrub: the header rewrites in place.
        relaunch(["-chartScrub", "YES"])
        tab("Train")
        app.swipeUp(velocity: .slow)
        app.swipeUp(velocity: .slow)
        _ = element("volumeChart").waitForExistence(timeout: 5)
        snap("33-volume-scrub", expect: "volumeChart")
        app.swipeDown(velocity: .fast)
        app.swipeDown(velocity: .fast)
        tap("trainPlan")
        tap("lift-bench")
        _ = element("strengthChart").waitForExistence(timeout: 5)
        snap("33b-strength-scrub", expect: "strengthChart")
        tap("close")
        back()
        tab("Health")
        reveal("sleepChart")
        snap("33c-sleep-scrub", expect: "sleepChart")
        top()
        segment("Body")
        reveal("bodyweightChart")
        snap("33d-bodyweight-scrub", expect: "bodyweightChart")

        // Steps on a big day: laps past 2x and turns gold for a new best.
        relaunch(["-stepsBest", "YES"])
        tab("Health")
        reveal("stepsCard")
        tap("stepsCard")
        _ = element("stepDial").waitForExistence(timeout: 5)
        snap("34i-steps-best", expect: "stepDial")
        back()

        // The day after heavy legs: the goal bends.
        relaunch(["-stepDay", "legDay"])
        tab("Health")
        reveal("stepsCard")
        tap("stepsCard")
        reveal("stepGoal")
        snap("34j-steps-leg-day", expect: "stepGoal")
        back()

        // Today's call when readings agree something's off.
        relaunch(["-verdict", "hold", "-legsYesterday", "YES"])
        tab("Health")
        snap("35-health-hold", expect: "readings")
        reveal("readings")
        snap("35b-health-hold-readings", expect: "readings")
        relaunch(["-verdict", "back-off"])
        tab("Health")
        snap("35c-health-back-off", expect: "readings")
        relaunch(["-deloadSuggested", "YES", "-program", "Training Max Waves"])
        tab("Health")
        _ = element("healthDeload").waitForExistence(timeout: 5)
        snap("36-health-deload", expect: "healthDeload")
        top()
        segment("Stack")
        snap("36b-health-stack-evidence", expect: "pane-Stack")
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
        snap("38-coach-voice", expect: "voicePicker")
        tap("voice-Raw")
        snap("38b-coach-voice-raw", expect: "voicePicker")
        tap("voice-Plain")
        back()
        tap("equipmentSettings")
        _ = element("barPicker").waitForExistence(timeout: 5)
        snap("38c-equipment", expect: "barPicker")
        back()
        tap("yourNumbers")
        _ = element("calcTile-maintenance").waitForExistence(timeout: 5)
        snap("37-your-numbers", expect: "calcTile-maintenance", settle: 1.2)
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
        snap("37g-eat-nudge", expect: "maintenanceNudge")
        tab("Train")
        // The hero's Start opens the logger in one tap.
        tap("trainStart")
        let weight = element("weight-0")
        if weight.waitForExistence(timeout: 5) {
            weight.press(forDuration: 0.8)
            _ = element("percentOfMax").waitForExistence(timeout: 3)
            snap("37h-train-percent", expect: "percentOfMax")
        } else {
            miss("weight-0: the logger didn't open, so 37h-train-percent wasn't taken")
        }

        // The largest text sizes: nothing clips or touches.
        relaunch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"])
        tap("profileButton")
        tap("yourNumbers")
        _ = element("calcTile-maintenance").waitForExistence(timeout: 5)
        snap("37i-your-numbers-ax-xl", expect: "calcTile-maintenance", settle: 1.2)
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
        snap("29-first-sessions", expect: "firstSessions")

        // Profile after a few months of training, next to the new-account one in 20.
        relaunch([])
        // Home on a normal trained day, top and bottom
        _ = element("weeklyStreak").waitForExistence(timeout: 10)
        snap("26a-home-trained", expect: "weeklyStreak")
        app.swipeUp(velocity: .slow)
        snap("26b-home-trained-lower")
        top()
        tap("profileButton")
        _ = element("profileTryPro").waitForExistence(timeout: 5)
        snap("20c-profile-trained", expect: "profileTryPro")

        var summary: [String] = []
        if !missed.isEmpty { summary.append("Missed (each failed the test): " + missed.joined(separator: "; ")) }
        if !notes.isEmpty { summary.append("Needed a second go: " + notes.joined(separator: "; ")) }
        if !summary.isEmpty {
            print("SCREENSHOT WALK\n" + summary.joined(separator: "\n"))
            let note = XCTAttachment(string: summary.joined(separator: "\n"))
            note.name = "walk-summary"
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

    /// Records a step that didn't happen: the test fails at the walk's line
    /// for it, and the walk carries on. Returns false, for `guard`s.
    @discardableResult
    private func miss(_ what: String, file: StaticString = #filePath, line: UInt = #line) -> Bool {
        missed.append(what)
        XCTFail("Screenshot walk: \(what)", file: file, line: line)
        return false
    }

    /// Takes a screenshot and saves it, once it's of the right screen.
    ///
    /// - expect: an element that only this screen has. If it doesn't show up,
    ///   the shot fails the test and isn't saved, so a wrong screen never
    ///   replaces a preview.
    /// - label: text the expected element's label must contain, for screens
    ///   that share an element (the logger on different lifts).
    /// - allowSame: this shot may legitimately match the one before it.
    ///
    /// A shot that's pixel for pixel an earlier one also fails: the steps
    /// between them changed nothing. It's saved only if `expect` vouched for it.
    @MainActor
    private func snap(_ name: String, expect id: String? = nil, label: String? = nil, allowSame: Bool = false,
                      settle: TimeInterval = 0.8, file: StaticString = #filePath, line: UInt = #line) {
        Thread.sleep(forTimeInterval: settle)
        var problem: String?
        if let id {
            let e = element(id)
            if !e.waitForExistence(timeout: 5) {
                problem = "expected \(id) on screen and it isn't there"
            } else if let label, !e.label.contains(label) {
                problem = "expected \(id) to read \"\(label)\", it reads \"\(e.label)\""
            }
        }
        let shot = XCUIScreen.main.screenshot()
        let png = shot.pngRepresentation
        let digest = Data(SHA256.hash(data: png))
        var save = problem == nil
        if problem == nil, !allowSame, let earlier = shotNames[digest] {
            problem = "pixel for pixel the same as \(earlier), so the steps between them changed nothing"
            save = id != nil
        }
        if shotNames[digest] == nil { shotNames[digest] = name }

        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = problem == nil ? name : "\(name) (wrong screen)"
        attachment.lifetime = .keepAlways
        add(attachment)

        if let problem { miss("\(name): \(problem)\(save ? "" : "; not saved")", file: file, line: line) }
        guard save else { return }
        do {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        } catch {
            XCTFail("Couldn't write \(name).png: \(error)", file: file, line: line)
        }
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

    /// Taps the element with this accessibility identifier. It's scrolled
    /// clear of the tab bar and workout bar first, and a tap that would land
    /// on something else instead (a tab, most often Eat in the middle) is
    /// refused and fails the test.
    @MainActor
    @discardableResult
    private func tap(_ id: String, timeout: TimeInterval = 5, file: StaticString = #filePath, line: UInt = #line) -> Bool {
        let e = element(id)
        guard e.waitForExistence(timeout: timeout) else { return miss("tap \(id): not found", file: file, line: line) }
        // The workout bar is itself a bar: it never needs clearing.
        if id != "workoutAccessory" { bringIntoClear(e, id) }
        // A scroll can close a sheet and take the element with it.
        guard e.exists else { return miss("tap \(id): gone after scrolling to it", file: file, line: line) }
        if e.isHittable { e.tap(); return true }
        // Glass trays and sheets can report a visible button as not
        // hittable; tap its centre instead, but only when nothing that
        // takes taps sits over that point.
        let f = e.frame
        let centre = CGPoint(x: f.midX, y: f.midY)
        guard !covered(centre, tapping: id) else {
            return miss("tap \(id): covered or off screen at \(String(describing: f))", file: file, line: line)
        }
        e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        return true
    }

    /// Taps in place, with no scroll first. A swipe down over the logger
    /// minimises it, so the logger's own top bar is pressed this way.
    @MainActor
    @discardableResult
    private func press(_ id: String, timeout: TimeInterval = 5, file: StaticString = #filePath, line: UInt = #line) -> Bool {
        let e = element(id)
        guard e.waitForExistence(timeout: timeout) else { return miss("press \(id): not found", file: file, line: line) }
        if e.isHittable { e.tap() } else { e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
        return true
    }

    /// Opens the whole workout from the logger's top bar. If the sheet
    /// doesn't come up (the press was lost, or the logger closed instead),
    /// the logger is opened again from the workout bar and pressed once more.
    @MainActor
    private func openLive(file: StaticString = #filePath, line: UInt = #line) {
        for attempt in 1...2 {
            guard loggerShowing(file: file, line: line) else { return }
            press("openLive", file: file, line: line)
            if element("backToLift").waitForExistence(timeout: 4) {
                if attempt > 1 { notes.append("openLive needed a second press") }
                return
            }
            if !element("minimiseWorkout").exists {
                notes.append("openLive: pressing the workout title closed the logger")
            }
        }
        miss("openLive: the whole-workout sheet didn't open", file: file, line: line)
    }

    /// True once the logger is up, opening it from the workout bar under
    /// the tabs if it was closed.
    @MainActor
    private func loggerShowing(file: StaticString, line: UInt) -> Bool {
        if element("minimiseWorkout").waitForExistence(timeout: 2) { return true }
        let bar = element("workoutAccessory")
        if bar.waitForExistence(timeout: 2) {
            bar.tap()
        } else if element("previewStart").exists {
            element("previewStart").tap()
        }
        if element("minimiseWorkout").waitForExistence(timeout: 5) { return true }
        return miss("the logger closed and the workout bar didn't open it again", file: file, line: line)
    }

    /// Where the tab bar or the workout bar above it starts, or the bottom
    /// of the screen when neither is up (a sheet or the logger covers them).
    @MainActor
    private func clearBottom() -> CGFloat {
        var y = app.frame.maxY
        let bar = app.tabBars.firstMatch
        if bar.exists, bar.isHittable { y = min(y, bar.frame.minY) }
        let acc = element("workoutAccessory")
        if acc.exists, acc.isHittable { y = min(y, acc.frame.minY) }
        return y
    }

    /// Where content stops hiding under the status bar or a navigation bar.
    @MainActor
    private func clearTop() -> CGFloat {
        var y = app.frame.minY + 60
        for nav in app.navigationBars.allElementsBoundByIndex where nav.isHittable {
            y = max(y, nav.frame.maxY)
        }
        return y
    }

    /// True when the element is a button in a navigation bar, like a
    /// toolbar item, so the bar is where it belongs rather than over it.
    @MainActor
    private func inNavigationBar(_ id: String) -> Bool {
        app.navigationBars.descendants(matching: .any).matching(identifier: id).firstMatch.exists
    }

    /// True when a tap at this point would miss the element: off screen, or
    /// on the tab bar, the workout bar or a navigation bar it isn't part of.
    @MainActor
    private func covered(_ p: CGPoint, tapping id: String) -> Bool {
        guard app.frame.contains(p) else { return true }
        var bars = [app.tabBars.firstMatch, element("workoutAccessory")]
        if !inNavigationBar(id) { bars += app.navigationBars.allElementsBoundByIndex }
        return bars.contains { $0.exists && $0.isHittable && $0.frame.contains(p) }
    }

    /// Scrolls until the element sits fully on screen and clear of the bars:
    /// up when it runs under the tab bar or off the bottom, down when it's
    /// scrolled away under the top, and along a row of chips when it's off
    /// the side. Stops early when a swipe doesn't move it (it doesn't scroll).
    @MainActor
    private func bringIntoClear(_ e: XCUIElement, _ id: String) {
        let screen = app.frame
        var sideways = 0
        for _ in 0..<5 {
            guard e.exists else { return }
            let f = e.frame
            if f.maxY > clearBottom() - 8 {
                app.swipeUp(velocity: .slow)
            } else if !e.isHittable, f.midY < clearTop(), !inNavigationBar(id) {
                app.swipeDown(velocity: .fast)
            } else if f.maxX > screen.maxX + 1 || f.minX < screen.minX - 1, sideways < 3 {
                sideways += 1
                let y = min(max(f.midY, screen.minY + 1), screen.maxY - 1) / screen.height
                let left = f.maxX > screen.maxX + 1
                let from = app.coordinate(withNormalizedOffset: CGVector(dx: left ? 0.85 : 0.15, dy: y))
                let to = app.coordinate(withNormalizedOffset: CGVector(dx: left ? 0.35 : 0.65, dy: y))
                from.press(forDuration: 0.05, thenDragTo: to)
            } else {
                return
            }
            guard e.exists else { return }
            if e.frame == f { return }
        }
    }

    /// Scrolls up until the element sits in the top half of the screen.
    @MainActor
    private func reveal(_ id: String, swipes: Int = 8, file: StaticString = #filePath, line: UInt = #line) {
        let e = element(id)
        let height = app.frame.height
        for _ in 0..<swipes {
            if e.exists, e.isHittable, e.frame.minY < height * 0.55 { return }
            app.swipeUp(velocity: .slow)
        }
        if !e.exists { miss("reveal \(id): not found after \(swipes) swipes", file: file, line: line) }
    }

    /// Back to the top of the scroll view.
    @MainActor
    private func top() {
        for _ in 0..<3 { app.swipeDown(velocity: .fast) }
    }

    /// The navigation bar's back button.
    @MainActor
    private func back(file: StaticString = #filePath, line: UInt = #line) {
        let b = app.navigationBars.buttons.element(boundBy: 0)
        guard b.waitForExistence(timeout: 3) else { miss("back: no navigation bar button", file: file, line: line); return }
        b.tap()
    }

    /// Picks a segment in the screen's segmented control.
    @MainActor
    private func segment(_ label: String, file: StaticString = #filePath, line: UInt = #line) {
        // Health's sections are a custom bar, the rest are segmented controls.
        let pane = app.buttons["pane-\(label)"].firstMatch
        if pane.exists { pane.tap(); return }
        let b = app.segmentedControls.buttons[label].firstMatch
        guard b.waitForExistence(timeout: 5) else {
            if pane.waitForExistence(timeout: 2) { pane.tap(); return }
            miss("segment \(label): not found", file: file, line: line); return
        }
        b.tap()
    }

    /// Switches tab. The glass bar shrinks on scroll; scrolling up brings it back.
    @MainActor
    private func tab(_ label: String, file: StaticString = #filePath, line: UInt = #line) {
        var b = app.tabBars.buttons[label].firstMatch
        if !b.waitForExistence(timeout: 3) || !b.isHittable {
            app.swipeDown(velocity: .fast)
            b = app.tabBars.buttons[label].firstMatch
        }
        if !b.waitForExistence(timeout: 3) { b = app.buttons[label].firstMatch }
        guard b.waitForExistence(timeout: 3) else { miss("tab \(label): not found", file: file, line: line); return }
        b.tap()
        // A tap that lands while a sheet is still closing is lost; try once more.
        Thread.sleep(forTimeInterval: 0.6)
        if b.exists, !b.isSelected { b.tap() }
    }
}
