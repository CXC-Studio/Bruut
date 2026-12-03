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
/// screen it's named for, fails the test where it happens. A screenshot is
/// only written to SCREENSHOT_DIR once it checks out: its `expect` element is
/// on screen, and it isn't pixel for pixel the same as an earlier one (which
/// means the steps between them did nothing). A wrong one is still attached
/// to the test result, named "(wrong screen)".
///
/// The walk is cut into sections. The first miss in a section stops it: the
/// rest of its steps are skipped at once, without waits or swipes, and each
/// screenshot it skips fails the test and isn't saved. The next section then
/// starts over from a known state, usually a relaunch, so one wrong turn
/// can't cascade through the walk or burn minutes on steps that can't work.
final class ScreenshotTests: XCTestCase {
    private var app: XCUIApplication!
    private var dir = ""
    /// Steps that didn't happen. Each one has also failed the test.
    private var missed: [String] = []
    /// Things worth knowing that didn't fail the test.
    private var notes: [String] = []
    /// Sections that stopped, and why.
    private var stoppedSections: [String] = []
    /// Every screenshot so far by its hash, to catch a step that changed nothing.
    private var shotNames: [Data: String] = [:]

    /// The section the walk is in, why it stopped if it did, and how many
    /// of its steps were skipped since.
    private var current = ""
    private var stopped: String?
    private var skippedSteps = 0
    private var skipping: Bool { stopped != nil }

    private var screenCache: CGRect?

    /// A finished account: what most of the walk relaunches into.
    private static let trained = ["-uiTesting", "-onboarded", "YES", "-firstWorkoutDone", "YES", "-healthOff", "NO", "-waterOz", "58"]
    /// The account the first walk makes in onboarding, before its first
    /// workout. Used to start a section over when the one before it stopped.
    private static let newAccount = ["-uiTesting", "-onboarded", "YES", "-firstWorkoutDone", "NO", "-waterOz", "58"]
    /// A finished account with this much water logged today, in ounces.
    private static func withWater(_ ounces: Int) -> [String] {
        ["-uiTesting", "-onboarded", "YES", "-firstWorkoutDone", "YES", "-healthOff", "NO", "-waterOz", "\(ounces)"]
    }
    private static let ppl = ["-program", "6-Day Push Pull Legs"]
    private static let largeText = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]

    @MainActor
    func testCaptureScreens() throws {
        continueAfterFailure = true
        app = XCUIApplication()
        dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] ?? NSTemporaryDirectory()
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)

        // Onboarding and Home
        section("Story")
        app.launchArguments = ["-uiTesting", "-onboarded", "NO", "-waterOz", "58"]
        app.launch()
        waitFor("glowNext", 10)
        snap("01-onboarding", expect: "glowNext")
        tap("glowNext")
        snap("01b-onboarding-2")
        tap("glowNext")
        snap("01c-onboarding-3")
        tap("getStarted")

        // The thirteen first-run screens
        section("First run") {
            launch(["-uiTesting", "-onboarded", "NO", "-waterOz", "58"])
            waitFor("glowNext", 10)
            tap("glowNext")
            tap("glowNext")
            tap("getStarted")
        }
        waitFor("obGetStarted", 5)
        snap("01d-ob-welcome", expect: "obGetStarted")
        tap("obGetStarted")
        enter("Sam", into: "obName")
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
        waitFor("obReadiness", 5)
        snap("01l-ob-recovery", expect: "obReadiness")
        tap("obContinue")
        snap("01m-ob-building")
        tap("obContinue")
        snap("01n-ob-reveal", expect: "obStartProgram")
        tap("obStartProgram")
        waitFor("paywallBuy", 5)
        snap("01o-paywall-yearly", expect: "paywallBuy")
        tap("plan-monthly")
        snap("01p-paywall-monthly", expect: "paywallBuy")
        tap("paywallClose")
        snap("01r-ob-first-workout", expect: "obAllowAlerts")
        tap("obAllowAlerts")
        snap("01s-ob-alerts-on")
        tap("obLater")

        // Home on day one: no workout logged yet, so the hero is the day-one
        // card and its button is Start a workout (dayOneStart), not the
        // trained hero's Start (startWorkout).
        section("Home") { launch(Self.newAccount) }
        waitFor("dayOneStart", 5)
        snap("02-home", expect: "dayOneStart")
        tab("Start")
        snap("02a-start-tab", expect: "previewStart")
        tab("Home")

        // Train, preview and lift details
        // Never having picked a program means My plan; this walk is on the
        // waves, as someone who picked them would be.
        section("Programs") { launch(Self.newAccount + ["-program", "Training Max Waves"]) }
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
        section("Push pull legs") {
            launch(Self.newAccount)
            tab("Train")
        }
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
        section("Logger") {
            // Warm-ups are off unless asked for: this walk turns the
            // suggestion on to show the folded warm-up row.
            launch(Self.newAccount + Self.ppl + ["-suggestWarmups", "YES"])
            tab("Train")
            tap("trainPlan", timeout: 8)
        }
        tap("previewStart")
        waitFor("check-0", 5)
        snap("08-logger", expect: "check-0")
        // Warm-ups sit in one collapsed row above set 1; open it for a look,
        // then close it again so set 1 is where it was.
        tap("warmupToggle")
        snap("08a-logger-warmups", expect: "warmup-0")
        tap("warmupToggle")
        tap("check-0")
        // 230 × 6 beats the bench's estimated max: the set logs and rest
        // starts as usual, and the gold banner lands in the dock above rest.
        // Tapping it opens the whole record as a sheet.
        waitFor("recordBanner", 5)
        snap("08a2-record-banner", expect: "recordBanner")
        tap("recordBanner")
        waitFor("recordHero", 5)
        snap("08b-record-moment", expect: "recordHero")
        tap("recordNext")
        waitGone("recordHero")
        snap("09-logger-rest", expect: "skipRest")
        openLive()
        snap("09b-live-workout", expect: "backToLift")
        tap("backToLift")
        tap("liftTitle")
        snap("10-lift-over-logger", expect: "liftPane")
        tap("close")
        waitGone("liftPane")

        // Dumbbells: weight per hand, which pair to grab, and one-arm lifts left and right
        section("Dumbbells") {
            launch(Self.newAccount + Self.ppl)
            tab("Train")
            // The hero's Start opens the logger in one tap.
            tap("trainStart", timeout: 8)
        }
        openLive()
        tap("live-incline")
        // The pad stays down until a cell is tapped: open it on set 1's weight.
        waitGone("backToLift")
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
        waitFor("liftKit", 5)
        snap("10e-logger-single-arm", expect: "liftTitle", label: "Row")
        tap("minimiseWorkout")
        snap("11-workout-accessory", expect: "workoutAccessory")

        // Eat, add food, serving
        section("Eat") { launch(Self.newAccount + Self.ppl) }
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
        waitGone("addServing")
        pause(0.4)
        tap("logPlate")
        pause(1.0)
        if !skipping, element("plateTray").exists { tap("logPlate"); pause(1.0) }
        if !skipping, element("plateTray").exists { tap("close") }
        waitGone("foodSearch")

        // Health. Eat was scrolled down to Dinner, so the tab bar has shrunk
        // to Eat and the workout bar: tab() scrolls up to bring Health back.
        section("Health") { launch(Self.newAccount + Self.ppl) }
        tab("Health")
        snap("15-health-today", expect: "readings")
        // The readings sit in the hero now; 15b is the plan and the day below it.
        swipeUp()
        snap("15b-health-readings")
        reveal("sleepScore")
        // One swipe can already bring the sleep score up, and then 15c is 15b.
        snap("15c-health-sleep", expect: "sleepScore", allowSame: true)
        // The sleep chart sits at the bottom with the score, so 15c shows both.

        // Steps
        top()
        reveal("stepsCard")
        tap("stepsCard")
        waitFor("stepDial", 5)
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
        closeSheet(swipeIfNoButton: true)
        top()
        back()

        section("Health panes") {
            launch(Self.newAccount + Self.ppl)
            tab("Health")
        }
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
        section("Profile") { launch(Self.newAccount + Self.ppl) }
        tap("profileButton")
        snap("20-profile", expect: "monthlyRecap")
        reveal("monthlyRecap")
        tap("monthlyRecap")
        waitFor("monthlyRecapView", 5)
        snap("20a-monthly-recap", expect: "monthlyRecapView")
        leaveMonthlyRecap()
        top()
        reveal("badge-three-plates")
        snap("20b-badges", expect: "badge-three-plates")
        tap("badge-three-plates")
        snap("21-badge")
        closeSheet(swipeIfNoButton: false)
        tap("badge-four-plates")
        snap("21g-badge-locked")
        closeSheet(swipeIfNoButton: false)

        // Settings, notifications and the paywall from Profile
        section("Settings") {
            launch(Self.newAccount + Self.ppl)
            tap("profileButton")
        }
        swipeUp(.fast)
        tap("openSettings")
        waitFor("settingsNotifications", 5)
        snap("21b-settings", expect: "settingsNotifications")
        reveal("privacyPolicy")
        tap("privacyPolicy")
        waitFor("privacyPolicyView", 5)
        snap("21c-privacy-policy", expect: "privacyPolicyView")
        back()
        top()
        tap("settingsNotifications")
        snap("21c-notifications")
        swipeUp()
        snap("21d-notification-preview")
        back()
        tap("settingsFeel")
        waitFor("restSound-bell", 5)
        snap("21f-sounds-haptics", expect: "restSound-bell")
        back()
        back()
        top()
        tap("profileTryPro")
        waitFor("paywallBuy", 5)
        snap("21e-paywall-from-profile", expect: "paywallBuy")
        tap("paywallClose")
        // Profile is one screen over the tabs; close it to reach the workout.
        closeProfile()

        // Back to the workout and finish. Started over, there's no workout
        // running: start one from the Start tab, which opens the logger.
        section("Finish") {
            launch(Self.newAccount + Self.ppl)
            tab("Start")
            tap("previewStart")
        }
        // Finishing with nothing ticked only offers Discard now, so log the
        // first set (230 × 6 is the demo bench's record) and the Done
        // screen shows that real set's numbers.
        logFirstSet()
        if !skipping, !element("finishWorkout").exists { tap("workoutAccessory") }
        tap("finishWorkout")
        confirmFinish()
        waitFor("saveWorkout", 5)
        snap("22-done", expect: "saveWorkout")
        tap("saveWorkout")

        // Day one, with Apple Health off, offline, and a workout Health didn't take
        section("Day one")
        launch(["-uiTesting", "-onboarded", "YES", "-firstWorkoutDone", "NO", "-healthOff", "YES",
                "-forceOffline", "YES", "-forceSyncFail", "YES", "-waterOz", "58"])
        waitFor("dayOneStart", 10)
        snap("23-day-one", expect: "dayOneStart")
        swipeUp()
        snap("23b-health-off")
        swipeDown()
        tap("dayOneStart")
        waitFor("offlineBanner", 5)
        snap("24-offline-logger", expect: "offlineBanner")
        logFirstSet()
        tap("finishWorkout")
        confirmFinish()
        waitFor("notSavedCard", 5)
        snap("25-didnt-save", expect: "notSavedCard")
        tap("saveWorkout")

        // Coming back: weekly streak with a rest day, the Monday recap,
        // the comeback after a week off, and the first 12 sessions
        section("Streak and recap")
        relaunch(["-restDay", "YES"])
        waitFor("weeklyStreak", 10)
        snap("26-home-streak-rest-day", expect: "weeklyStreak")
        tap("recapCard")
        waitFor("recapPage0", 5)
        snap("27-recap-week", expect: "recapPage0")
        tap("recapNext")
        snap("27b-recap-sleep")
        tap("recapNext")
        snap("27c-recap-next-week")
        tap("recapNext")

        // The muscle map: sets this week, then recovery
        section("Muscles") { relaunch(["-restDay", "YES"]) }
        tap("musclesCard")
        waitFor("muscleMap", 5)
        snap("32-muscles-sets", expect: "muscleMap")
        segment("Recovery")
        snap("32b-muscles-recovery", expect: "muscleMap")
        swipeUp()
        snap("32c-muscles-list")
        back()

        section("Comeback")
        relaunch(["-lapsed", "YES", "-program", "Training Max Waves"])
        waitFor("comebackCard", 10)
        snap("28-comeback", expect: "comebackCard")
        tab("Train")
        // Train shows one card at a time above the hero, folded to a row
        // (banner-...) that opens in place.
        waitFor("welcomeBack", 5)
        snap("28b-program-welcome-back", expect: "welcomeBack")
        tap("banner-welcomeBack")
        snap("28c-welcome-back-open", expect: "pickUpDay")

        // With both waiting, the lighter week comes first (it changes this
        // week's weights); Not yet brings the finished wave up next.
        section("Wave done")
        relaunch(["-waveDone", "YES", "-deloadSuggested", "YES", "-program", "Training Max Waves"])
        tab("Train")
        waitFor("deloadCard", 10)
        tap("banner-deloadCard")
        snap("30b-lighter-week", expect: "takeDeload")
        tap("deloadNotYet")
        tap("banner-waveDone")
        snap("30-wave-done", expect: "startWave")

        // The day page on a red day: 10% lighter, no all-out set, and As
        // written to overrule it. The page has no readiness picker, so the
        // launch sets it (-dayReadiness only works under -uiTesting).
        section("Red day")
        relaunch(["-program", "Training Max Waves", "-dayReadiness", "Red"])
        tab("Train")
        tap("programToday")
        snap("03f-program-day-red", expect: "asWritten")

        // Charts held mid-scrub: the header rewrites in place.
        section("Train charts")
        relaunch(["-chartScrub", "YES"])
        tab("Train")
        swipeUp()
        swipeUp()
        waitFor("volumeChart", 5)
        snap("33-volume-scrub", expect: "volumeChart")
        top()
        tap("trainPlan")
        tap("lift-bench")
        waitFor("strengthChart", 5)
        snap("33b-strength-scrub", expect: "strengthChart")
        tap("close")
        back()

        section("Health charts") { relaunch(["-chartScrub", "YES"]) }
        tab("Health")
        reveal("sleepChart")
        snap("33c-sleep-scrub", expect: "sleepChart")
        top()
        segment("Body")
        reveal("bodyweightChart")
        snap("33d-bodyweight-scrub", expect: "bodyweightChart")

        // Steps on a big day: laps past 2x and turns gold for a new best.
        section("Steps best")
        relaunch(["-stepsBest", "YES"])
        tab("Health")
        reveal("stepsCard")
        tap("stepsCard")
        waitFor("stepDial", 5)
        snap("34i-steps-best", expect: "stepDial")
        back()

        // The day after heavy legs: the goal bends.
        section("Leg day")
        relaunch(["-stepDay", "legDay"])
        tab("Health")
        reveal("stepsCard")
        tap("stepsCard")
        reveal("stepGoal")
        snap("34j-steps-leg-day", expect: "stepGoal")
        back()

        // Today's call when readings agree something's off.
        section("Hold")
        relaunch(["-verdict", "hold", "-legsYesterday", "YES"])
        tab("Health")
        snap("35-health-hold", expect: "readings")
        reveal("readings")
        snap("35b-health-hold-readings", expect: "readings")

        section("Back off")
        relaunch(["-verdict", "back-off"])
        tab("Health")
        snap("35c-health-back-off", expect: "readings")

        section("Health deload")
        relaunch(["-deloadSuggested", "YES", "-program", "Training Max Waves"])
        tab("Health")
        waitFor("healthDeload", 5)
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
        section("Coach voice and equipment")
        relaunch(Self.ppl)
        tap("profileButton")
        tap("coachVoice")
        waitFor("voicePicker", 5)
        snap("38-coach-voice", expect: "voicePicker")
        tap("voice-Raw")
        snap("38b-coach-voice-raw", expect: "voicePicker")
        tap("voice-Plain")
        back()
        tap("equipmentSettings")
        waitFor("barPicker", 5)
        snap("38c-equipment", expect: "barPicker")
        back()

        section("Your numbers") {
            relaunch(Self.ppl)
            tap("profileButton")
        }
        tap("yourNumbers")
        waitFor("calcTile-maintenance", 5)
        snap("37-your-numbers", expect: "calcTile-maintenance", settle: 1.2)
        tap("calcTile-maintenance")
        snap("37b-maintenance", expect: "useCalorieBase")
        segment("Formula")
        snap("37b2-maintenance-formula", expect: "useCalorieBase")
        back()
        tap("calcTile-target")
        snap("37c-targets", expect: "setGoals")
        tap("rate-1")
        snap("37c2-targets-fast-cut", expect: "rate-1")
        segment("Bulk")
        snap("37c3-targets-bulk", expect: "setGoals")
        back()

        // The tiles sit in lazy grids: one below the screen isn't built
        // (so it can't be found) until it's scrolled to. reveal() first.
        section("Body composition") {
            relaunch(Self.ppl)
            openYourNumbers()
        }
        reveal("calcTile-ffmi")
        tap("calcTile-ffmi")
        snap("37d-bmi-ffmi", expect: "bf-1")
        tap("bf-1")
        snap("37d2-bmi-ffmi-tape", expect: "bf-1")
        back()

        section("Max") {
            relaunch(Self.ppl)
            openYourNumbers()
        }
        top()
        reveal("calcTile-max")
        tap("calcTile-max")
        snap("37e-max", expect: "repsUp")
        for _ in 0..<7 { tap("repsUp") }
        tap("pct-70")
        snap("37e2-max-high-reps", expect: "pct-70")
        back()

        section("Strength score") {
            relaunch(Self.ppl)
            openYourNumbers()
        }
        reveal("calcTile-score")
        tap("calcTile-score")
        snap("37f-strength-score", expect: "scoreGoal")
        segment("IPF GL")
        snap("37f2-strength-score-gl", expect: "scoreGoal")
        back()
        back()
        closeProfile()

        section("Eat nudge") { relaunch(Self.ppl) }
        tab("Eat")
        waitFor("maintenanceNudge", 5)
        snap("37g-eat-nudge", expect: "maintenanceNudge")

        section("Percent of max") { relaunch(Self.ppl) }
        tab("Train")
        // The hero's Start opens the logger in one tap.
        tap("trainStart")
        if !skipping {
            let weight = element("weight-0")
            if weight.waitForExistence(timeout: 5) {
                weight.press(forDuration: 0.8)
                waitFor("percentOfMax", 3)
                snap("37h-train-percent", expect: "percentOfMax")
            } else {
                miss("weight-0: the logger didn't open, so 37h-train-percent wasn't taken")
            }
        }

        // The largest text sizes: nothing clips or touches. One column, so
        // even the max tile starts below the screen.
        section("Large text")
        relaunch(Self.largeText)
        openYourNumbers()
        snap("37i-your-numbers-ax-xl", expect: "calcTile-maintenance", settle: 1.2)
        reveal("calcTile-max")
        tap("calcTile-max")
        snap("37j-max-ax-xl", expect: "repsUp")
        back()

        section("Large text score") {
            relaunch(Self.largeText)
            openYourNumbers()
        }
        reveal("calcTile-score")
        tap("calcTile-score")
        snap("37k-score-ax-xl", expect: "scoreGoal")

        // Water: the Home card, then the tracker empty, part way and past
        // the goal, with the custom amount and edit sheets. Each state is
        // its own launch, since -waterOz sets today's demo total.
        section("Water empty")
        launch(Self.withWater(0))
        reveal("waterCard")
        snap("40-water-card-empty", expect: "waterCard")
        tap("openWater")
        waitFor("waterTracker", 5)
        snap("40b-water-empty", expect: "waterEmpty")

        section("Water mid")
        relaunch([])
        reveal("waterCard")
        tap("addWater")
        snap("40c-water-card-added", expect: "undoWater")
        tap("openWater")
        waitFor("waterTracker", 5)
        snap("40d-water-mid", expect: "waterTracker")
        tap("waterCustom")
        waitFor("waterAmountField", 5)
        snap("40e-water-custom", expect: "waterAmountField")
        tap("waterCancel")
        reveal("waterEntry-0")
        tap("waterEntry-0")
        waitFor("waterDelete", 5)
        snap("40f-water-edit", expect: "waterDelete")
        tap("waterCancel")

        section("Water full")
        launch(Self.withWater(120))
        reveal("waterCard")
        tap("openWater")
        waitFor("waterTracker", 5)
        snap("40g-water-over-goal", expect: "waterTracker")

        section("Splash")
        relaunch(["-splashHold", "YES"])
        snap("31-splash", settle: 1.5)

        section("First sessions")
        relaunch(["-firstSessions", "YES"])
        waitFor("firstSessions", 10)
        snap("29-first-sessions", expect: "firstSessions")

        // Profile after a few months of training, next to the new-account one in 20.
        section("Trained")
        relaunch([])
        // Home on a normal trained day, top and bottom
        waitFor("weeklyStreak", 10)
        snap("26a-home-trained", expect: "weeklyStreak")
        swipeUp()
        snap("26b-home-trained-lower")
        top()
        tap("profileButton")
        waitFor("profileTryPro", 5)
        snap("20c-profile-trained", expect: "profileTryPro")
        endSection()

        var summary: [String] = []
        if !stoppedSections.isEmpty { summary.append("Sections that stopped: " + stoppedSections.joined(separator: "; ")) }
        if !missed.isEmpty { summary.append("Missed (each failed the test): " + missed.joined(separator: "; ")) }
        if !notes.isEmpty { summary.append("Notes: " + notes.joined(separator: "; ")) }
        if !summary.isEmpty {
            print("SCREENSHOT WALK\n" + summary.joined(separator: "\n"))
            let note = XCTAttachment(string: summary.joined(separator: "\n"))
            note.name = "walk-summary"
            note.lifetime = .keepAlways
            add(note)
        }
    }

    /// A short walk of the main screens, for design review. CI runs only
    /// this test in the Screens workflow (about 10 minutes, not the full walk).
    @MainActor
    func testCaptureCore() throws {
        continueAfterFailure = true
        app = XCUIApplication()
        dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] ?? NSTemporaryDirectory()
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)

        section("Home")
        launch(Self.trained)
        waitFor("weeklyStreak", 10)
        snap("c01-home", expect: "weeklyStreak")
        swipeUp()
        snap("c02-home-lower")

        section("Home day one")
        launch(Self.newAccount)
        waitFor("dayOneStart", 10)
        snap("c03-home-day-one", expect: "dayOneStart")

        section("Train")
        launch(Self.newAccount + Self.ppl)
        tab("Train")
        waitFor("trainStart", 8)
        snap("c04-train", expect: "trainStart")
        tap("trainPlan", timeout: 8)
        snap("c05-preview", expect: "previewStart")
        tap("lift-bench")
        snap("c06-lift", expect: "liftPane")
        tap("close")
        waitGone("liftPane")
        tap("previewStart")
        waitFor("check-0", 5)
        snap("c07-logger", expect: "check-0")
        tap("check-0")
        pause(1.0)
        snap("c08-logger-rest")
        openLive()
        snap("c09-live-workout", expect: "backToLift")
        tap("addLift")
        snap("c10-library", expect: "librarySearch")

        section("Finish")
        launch(Self.newAccount + Self.ppl)
        tab("Start")
        tap("previewStart")
        logFirstSet()
        if !skipping, !element("finishWorkout").exists { tap("workoutAccessory") }
        tap("finishWorkout")
        confirmFinish()
        waitFor("saveWorkout", 5)
        snap("c11-done", expect: "saveWorkout")

        section("Health")
        launch(Self.trained)
        tab("Health")
        snap("c13-health", expect: "readings")
        swipeUp()
        snap("c14-health-lower")

        section("Profile")
        launch(Self.trained)
        tap("profileButton")
        waitFor("profileTryPro", 5)
        snap("c15-profile", expect: "profileTryPro")
        // Eat last: on 3 Dec its accessibility tree timed out the query
        // for add-Dinner, which ends the whole test. Snap without a query.
        section("Eat")
        launch(Self.newAccount + Self.ppl)
        tab("Eat")
        pause(3)
        snap("c12-eat")
        endSection()

        if !missed.isEmpty { print("SCREENSHOT WALK\nMissed: " + missed.joined(separator: "; ")) }
    }

    // MARK: Sections

    /// Starts a section. When the section before it stopped, `recover` runs
    /// first to put the app where this section begins; a section whose
    /// first step is a relaunch needs none.
    @MainActor
    private func section(_ name: String, recover: () -> Void = {}) {
        let startOver = skipping
        endSection()
        current = name
        guard startOver else { return }
        notes.append("\(name): started over, as the section before it stopped")
        recover()
    }

    private func endSection() {
        if let why = stopped {
            stoppedSections.append("\(current) at \"\(why)\"" + (skippedSteps > 0 ? ", \(skippedSteps) steps skipped" : ""))
        }
        stopped = nil
        skippedSteps = 0
    }

    /// Counts a step skipped because its section stopped. Returns false, for taps.
    @discardableResult
    private func skipStep() -> Bool {
        skippedSteps += 1
        return false
    }

    // MARK: Launching

    @MainActor
    private func launch(_ args: [String]) {
        app.terminate()
        app.launchArguments = args
        app.launch()
    }

    @MainActor
    private func relaunch(_ extra: [String]) {
        launch(Self.trained + extra)
    }

    /// Profile, then Your numbers, from a tab's root.
    @MainActor
    private func openYourNumbers() {
        tap("profileButton")
        tap("yourNumbers")
        waitFor("calcTile-maintenance", 5)
    }

    // MARK: Checks

    /// Records a step that didn't happen: the test fails at the walk's line
    /// for it. Unless `stops` is false, the section stops here and its other
    /// steps are skipped. Returns false, for `guard`s.
    @discardableResult
    private func miss(_ what: String, stops: Bool = true, file: StaticString = #filePath, line: UInt = #line) -> Bool {
        missed.append(what)
        XCTFail("Screenshot walk: \(what)", file: file, line: line)
        if stops, stopped == nil { stopped = what }
        return false
    }

    /// Takes a screenshot and saves it, once it's of the right screen.
    ///
    /// - expect: an element that only this screen has. If it doesn't show up,
    ///   the shot fails the test and isn't saved, so a wrong screen never
    ///   replaces a preview, and the section stops.
    /// - label: text the expected element's label must contain, ignoring
    ///   case, for screens that share an element (the logger on different lifts).
    /// - allowSame: this shot may legitimately match the one before it.
    ///
    /// A shot that's pixel for pixel an earlier one also fails: the steps
    /// between them changed nothing. It's saved only if `expect` vouched for it.
    /// In a section that has stopped, the shot isn't taken: it fails at once.
    @MainActor
    private func snap(_ name: String, expect id: String? = nil, label: String? = nil, allowSame: Bool = false,
                      settle: TimeInterval = 0.6, file: StaticString = #filePath, line: UInt = #line) {
        if let why = stopped {
            skippedSteps += 1
            missed.append("\(name): skipped")
            XCTFail("Screenshot walk: \(name): skipped, as \(current) stopped at \"\(why)\"; not saved", file: file, line: line)
            return
        }
        Thread.sleep(forTimeInterval: settle)
        var problem: String?
        var stopsSection = false
        if let id {
            let e = element(id)
            if !e.waitForExistence(timeout: 4) {
                problem = "expected \(id) on screen and it isn't there"
                stopsSection = true
            } else if let label, !e.label.localizedCaseInsensitiveContains(label) {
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

        if let problem { miss("\(name): \(problem)\(save ? "" : "; not saved")", stops: stopsSection, file: file, line: line) }
        guard save else { return }
        do {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        } catch {
            XCTFail("Couldn't write \(name).png: \(error)", file: file, line: line)
        }
    }

    // MARK: Steps

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    /// The element's frame in one query, or nil when it isn't there.
    /// Reading `frame` on a missing element would fail the test instead.
    @MainActor
    private func frameOf(_ e: XCUIElement) -> CGRect? {
        (try? e.snapshot())?.frame
    }

    /// The app's frame, read once: every query costs a snapshot of the app.
    @MainActor
    private var screen: CGRect {
        if let s = screenCache { return s }
        let s = app.frame
        screenCache = s
        return s
    }

    /// Waits for an element that a step brings up. Not a check: a snap's
    /// `expect` is. Skipped in a stopped section.
    @MainActor
    @discardableResult
    private func waitFor(_ id: String, _ timeout: TimeInterval = 4) -> Bool {
        if skipping { return skipStep() }
        return element(id).waitForExistence(timeout: timeout)
    }

    @MainActor
    private func waitGone(_ id: String, _ timeout: TimeInterval = 3) {
        if skipping { skipStep(); return }
        _ = element(id).waitForNonExistence(timeout: timeout)
    }

    private func pause(_ seconds: TimeInterval) {
        if skipping { return }
        Thread.sleep(forTimeInterval: seconds)
    }

    @MainActor
    private func swipeUp(_ velocity: XCUIGestureVelocity = .slow) {
        if skipping { skipStep(); return }
        app.swipeUp(velocity: velocity)
    }

    @MainActor
    private func swipeDown() {
        if skipping { skipStep(); return }
        app.swipeDown(velocity: .fast)
    }

    @MainActor
    private func enter(_ text: String, into id: String, file: StaticString = #filePath, line: UInt = #line) {
        if skipping { skipStep(); return }
        let field = element(id)
        guard field.waitForExistence(timeout: 5) else { miss("\(id): the field never showed", file: file, line: line); return }
        field.tap()
        field.typeText(text)
    }

    /// Closes a sheet by its Close button, or swipes it down when it has none.
    @MainActor
    private func closeSheet(swipeIfNoButton: Bool) {
        if skipping { skipStep(); return }
        let close = app.buttons["Close"].firstMatch
        if close.waitForExistence(timeout: 2) {
            close.tap()
        } else if swipeIfNoButton {
            app.swipeDown(velocity: .fast)
        }
    }

    /// Closes Profile, which sits over every tab, back to the tab under it.
    @MainActor
    private func closeProfile() {
        if skipping { skipStep(); return }
        let close = element("profileClose")
        if close.waitForExistence(timeout: 3) {
            close.tap()
        } else {
            miss("profileClose: Profile's close button wasn't there", stops: false)
        }
    }

    /// Back from the monthly recap to Profile: its back button, else the
    /// edge swipe, else Profile's close and the avatar again (Profile opens
    /// at its top). None of these stop the section.
    @MainActor
    private func leaveMonthlyRecap() {
        if skipping { skipStep(); return }
        let recapBack = element("recapBack")
        if recapBack.waitForExistence(timeout: 3) {
            recapBack.tap()
        } else {
            notes.append("recapBack: not found, left the monthly recap another way")
        }
        if element("monthlyRecapView").exists {
            let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5))
            edge.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)))
        }
        if element("monthlyRecapView").exists {
            let close = element("profileClose")
            if close.exists { close.tap(); Thread.sleep(forTimeInterval: 0.8) }
            tap("profileButton")
            notes.append("recapBack: left the monthly recap by closing and reopening Profile")
        }
    }

    /// Ticks the logger's first set. A record only shows a banner in the
    /// dock, which covers nothing, so there's nothing to dismiss.
    @MainActor
    private func logFirstSet() {
        if skipping { skipStep(); return }
        tap("check-0")
    }

    /// Finishing with sets left asks first; say yes when it does.
    @MainActor
    private func confirmFinish() {
        if skipping { skipStep(); return }
        let yes = app.buttons["Finish and save"]
        if yes.waitForExistence(timeout: 2) { yes.tap() }
    }

    /// Taps the element with this accessibility identifier. It's scrolled
    /// clear of the tab bar and workout bar first, and a tap that would land
    /// on something else instead (a tab, most often Eat in the middle) is
    /// refused and fails the test.
    @MainActor
    @discardableResult
    private func tap(_ id: String, timeout: TimeInterval = 4, file: StaticString = #filePath, line: UInt = #line) -> Bool {
        if skipping { return skipStep() }
        let e = element(id)
        guard e.waitForExistence(timeout: timeout) else { return miss("tap \(id): not found", file: file, line: line) }
        // The workout bar is itself a bar: it never needs clearing.
        // A scroll can close a sheet and take the element with it.
        if id != "workoutAccessory", !bringIntoClear(e, id) {
            return miss("tap \(id): gone after scrolling to it", file: file, line: line)
        }
        if e.isHittable { e.tap(); return true }
        // Glass trays and sheets can report a visible button as not
        // hittable; tap its centre instead, but only when nothing that
        // takes taps sits over that point.
        guard let f = frameOf(e) else { return miss("tap \(id): gone before the tap", file: file, line: line) }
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
    private func press(_ id: String, timeout: TimeInterval = 4, file: StaticString = #filePath, line: UInt = #line) -> Bool {
        if skipping { return skipStep() }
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
        if skipping { skipStep(); return }
        for attempt in 1...2 {
            guard loggerShowing(file: file, line: line) else { return }
            guard press("openLive", file: file, line: line) else { return }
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
        var y = screen.maxY
        let bar = app.tabBars.firstMatch
        if bar.exists, bar.isHittable { y = min(y, bar.frame.minY) }
        let acc = element("workoutAccessory")
        if acc.exists, acc.isHittable { y = min(y, acc.frame.minY) }
        return y
    }

    /// Where content stops hiding under the status bar or a navigation bar.
    @MainActor
    private func clearTop() -> CGFloat {
        var y = screen.minY + 60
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
        guard screen.contains(p) else { return true }
        var bars = [app.tabBars.firstMatch, element("workoutAccessory")]
        if !inNavigationBar(id) { bars += app.navigationBars.allElementsBoundByIndex }
        return bars.contains { $0.exists && $0.isHittable && $0.frame.contains(p) }
    }

    /// Scrolls until the element sits fully on screen and clear of the bars:
    /// up when it runs under the tab bar or off the bottom, down when it's
    /// scrolled away under the top, and along a row of chips when it's off
    /// the side. Stops early when a swipe doesn't move it (it doesn't scroll).
    /// The bars are only looked up for an element near the top or bottom
    /// edge: each lookup is a query, and most taps are nowhere near them.
    /// Returns false when the element is gone.
    @MainActor
    private func bringIntoClear(_ e: XCUIElement, _ id: String) -> Bool {
        let s = screen
        var sideways = 0
        for _ in 0..<5 {
            guard let f = frameOf(e) else { return false }
            if f.maxY > s.maxY - 200, f.maxY > clearBottom() - 8 {
                app.swipeUp(velocity: .slow)
            } else if f.midY < s.minY + 150, !e.isHittable, f.midY < clearTop(), !inNavigationBar(id) {
                app.swipeDown(velocity: .fast)
            } else if f.maxX > s.maxX + 1 || f.minX < s.minX - 1, sideways < 3 {
                sideways += 1
                let y = min(max(f.midY, s.minY + 1), s.maxY - 1) / s.height
                let left = f.maxX > s.maxX + 1
                let from = app.coordinate(withNormalizedOffset: CGVector(dx: left ? 0.85 : 0.15, dy: y))
                let to = app.coordinate(withNormalizedOffset: CGVector(dx: left ? 0.35 : 0.65, dy: y))
                from.press(forDuration: 0.05, thenDragTo: to)
            } else {
                return true
            }
            guard let after = frameOf(e) else { return false }
            if after == f { return true }
        }
        return true
    }

    /// The screen as it is now, to tell whether a swipe moved anything.
    @MainActor
    private func pixels() -> Data {
        XCUIScreen.main.screenshot().pngRepresentation
    }

    /// Scrolls up until the element sits in the top half of the screen.
    /// Stops as soon as a swipe changes nothing (the end of the page), so a
    /// missing element costs a swipe or two, not eight.
    @MainActor
    private func reveal(_ id: String, swipes: Int = 8, file: StaticString = #filePath, line: UInt = #line) {
        if skipping { skipStep(); return }
        let e = element(id)
        let s = screen
        let limit = s.minY + s.height * 0.55
        var before: Data?
        for _ in 0..<swipes {
            if let f = frameOf(e), f.minY < limit, f.maxY > s.minY, e.isHittable { return }
            let start = before ?? pixels()
            app.swipeUp(velocity: .slow)
            let after = pixels()
            if after == start { break }
            before = after
        }
        if !e.exists { miss("reveal \(id): not found by the end of the page", file: file, line: line) }
    }

    /// Back to the top of the scroll view: up to three swipes, stopping
    /// once one changes nothing.
    @MainActor
    private func top() {
        if skipping { skipStep(); return }
        var before = pixels()
        for _ in 0..<3 {
            app.swipeDown(velocity: .fast)
            let after = pixels()
            if after == before { return }
            before = after
        }
    }

    /// The navigation bar's back button.
    @MainActor
    private func back(file: StaticString = #filePath, line: UInt = #line) {
        if skipping { skipStep(); return }
        let b = app.navigationBars.buttons.element(boundBy: 0)
        guard b.waitForExistence(timeout: 3) else { miss("back: no navigation bar button", file: file, line: line); return }
        b.tap()
    }

    /// Picks a segment in the screen's segmented control.
    @MainActor
    private func segment(_ label: String, file: StaticString = #filePath, line: UInt = #line) {
        if skipping { skipStep(); return }
        // Health's sections are a custom bar, the rest are segmented controls.
        let pane = app.buttons["pane-\(label)"].firstMatch
        if pane.exists { pane.tap(); return }
        let b = app.segmentedControls.buttons[label].firstMatch
        guard b.waitForExistence(timeout: 3) else {
            if pane.waitForExistence(timeout: 1) { pane.tap(); return }
            miss("segment \(label): not found", file: file, line: line); return
        }
        b.tap()
    }

    /// Switches tab. The glass bar shrinks to the open tab (and the workout
    /// bar) while a screen scrolls down, and the other tabs leave it: they
    /// can't be found, let alone tapped. Scrolling back up brings them back,
    /// and so does tapping the shrunken bar; each is tried in turn.
    @MainActor
    @discardableResult
    private func tab(_ label: String, file: StaticString = #filePath, line: UInt = #line) -> Bool {
        if skipping { return skipStep() }
        let inBar = app.tabBars.buttons[label].firstMatch
        let anywhere = app.buttons[label].firstMatch
        let ways: [(note: String, act: () -> Void)] = [
            ("", {}),
            ("scrolled up", { self.app.swipeDown(velocity: .fast) }),
            ("tapped the shrunken tab bar", { self.expandTabBar() }),
            ("scrolled up twice more", { self.app.swipeDown(velocity: .fast); self.app.swipeDown(velocity: .fast) }),
        ]
        for (i, way) in ways.enumerated() {
            way.act()
            let found = inBar.waitForExistence(timeout: i == 0 ? 2 : 1)
            let b = found ? inBar : anywhere
            guard b.exists, b.isHittable else { continue }
            b.tap()
            if i > 1 { notes.append("tab \(label): \(way.note) to bring it back") }
            // A tap that lands while a sheet is still closing is lost; try once more.
            Thread.sleep(forTimeInterval: 0.5)
            if found, inBar.exists, !inBar.isSelected { inBar.tap() }
            return true
        }
        return miss("tab \(label): not found, even after scrolling up and tapping the tab bar", file: file, line: line)
    }

    /// Taps the shrunken tab bar (the open tab), which opens it out again.
    @MainActor
    private func expandTabBar() {
        let shown = app.tabBars.buttons.firstMatch
        if shown.exists, shown.isHittable { shown.tap() }
    }
}
