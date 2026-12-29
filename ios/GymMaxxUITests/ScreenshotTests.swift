#if !BRUUT_LOG_ONLY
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
    private static let trained = ["-uiTesting", "-onboarded", "YES", "-firstWorkoutDone", "YES", "-waterOz", "58"]
    /// The account the first walk makes in onboarding, before its first
    /// workout. Used to start a section over when the one before it stopped.
    private static let newAccount = ["-uiTesting", "-onboarded", "YES", "-firstWorkoutDone", "NO", "-waterOz", "58"]
    /// A finished account with this much water logged today, in ounces.
    private static func withWater(_ ounces: Int) -> [String] {
        ["-uiTesting", "-onboarded", "YES", "-firstWorkoutDone", "YES", "-waterOz", "\(ounces)"]
    }
    private static let ppl = ["-program", "6-Day Push Pull Legs"]
    private static let largeText = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]

    /// A calculator opens on what the app knows. What you change there stays
    /// on the page: opened again, it is back to your own numbers. Build 27:
    /// protein is the locked lean-mass formula. Build 30: it leads with its
    /// range, and the figure for the goal (lean bulk, asked for here, is the
    /// top of the range) is the line under it.
    @MainActor
    func testProteinReferenceIsTransient() {
        app = XCUIApplication()
        relaunch(Self.ppl + ["-AppleLocale", "en_US", "-weightUnit", "lb", "-proteinGoal", "bulk"])
        openYourNumbers()
        openProteinCalculator()
        pad("60", into: "calc-height")
        pad("500", into: "calc-weight")
        pad("", into: "calc-bodyFat")
        reveal("calcSex-male")
        tap("calcSex-male")
        // The pad reads 60 as 6′0″ (as the energy test's 5,060 kcal does):
        // at 500 lb, lean mass stops at the 184.3 lb cap for that height.
        XCTAssertEqual(element("proteinRange").label, "Rough estimate: 155 to 215 grams a day")
        XCTAssertEqual(element("proteinRange").value as? String, "About 215 g, the top end: 4 meals of 54 g")
        XCTAssertTrue(waitFor("proteinBodyFat"))

        relaunch(Self.ppl + ["-AppleLocale", "en_US", "-weightUnit", "kg", "-proteinGoal", "bulk"])
        openYourNumbers()
        openProteinCalculator()
        // The demo lifter: latest weigh-in 83.7 kg at 17.8%, 180.3 cm, a man.
        let own = "Rough estimate: 125 to 175 grams a day"
        XCTAssertEqual(element("proteinRange").label, own)
        pad("180", into: "calc-height")
        pad("80", into: "calc-weight")
        XCTAssertEqual(element("proteinRange").label, "Rough estimate: 120 to 165 grams a day")
        XCTAssertEqual(element("proteinRange").value as? String, "About 165 g, the top end: 4 meals of 41 g")
        XCTAssertFalse(element("proteinBodyFat").exists)
        back()
        openProteinCalculator()
        XCTAssertEqual(element("proteinRange").label, own)
        XCTAssertEqual(element("calc-weight").value as? String, "83.7 kilograms")
    }

    @MainActor
    func testEnergyExtrapolationIsTransient() {
        app = XCUIApplication()
        relaunch(Self.ppl + ["-AppleLocale", "en_US", "-weightUnit", "lb"])
        openYourNumbers()
        tap("calcTile-maintenance")
        XCTAssertTrue(waitFor("energyResult"))
        // Age 30, 184.6 lb, 17.8% body fat, training 3–5 days.
        let own = "Rough estimate: 2,700 to 3,100 calories a day"
        XCTAssertEqual(element("energyResult").label, own)
        XCTAssertEqual((element("energyResult").value as? String)?.hasPrefix("About 2,880 in the middle"), true)
        pad("30", into: "tdeeAge")
        pad("60", into: "calc-height")
        pad("500", into: "calc-weight")
        pad("", into: "calc-bodyFat")
        reveal("calcSex-male")
        tap("calcSex-male")
        reveal("calcActivity-2")
        tap("calcActivity-2")
        XCTAssertEqual(element("energyResult").label, "Rough estimate: 4,700 to 5,400 calories a day")
        XCTAssertEqual((element("energyResult").value as? String)?.hasPrefix("About 5,060 in the middle"), true)
        back()
        tap("calcTile-maintenance")
        XCTAssertTrue(waitFor("energyResult"))
        XCTAssertEqual(element("energyResult").label, own)
    }

    @MainActor
    func testProteinPreservesEnteredPrecision() {
        app = XCUIApplication()
        relaunch(Self.ppl + ["-AppleLocale", "en_US", "-weightUnit", "kg", "-proteinGoal", "bulk"])
        openYourNumbers()
        openProteinCalculator()
        pad("180", into: "calc-height")
        pad("", into: "calc-bodyFat")
        reveal("calcSex-male")
        tap("calcSex-male")
        // Lean bulk's top is 0.98175 g a lb here: 137.5 g, the half that
        // rounds up, sits between 63.52 and 63.53 kg.
        pad("63.52", into: "calc-weight")
        XCTAssertEqual(element("calc-weight").value as? String, "63.52 kilograms")
        XCTAssertEqual(element("proteinRange").label, "Rough estimate: 100 to 135 grams a day")
        XCTAssertEqual(element("proteinRange").value as? String, "About 135 g, the top end: 4 meals of 34 g")
        pad("63.53", into: "calc-weight")
        XCTAssertEqual(element("proteinRange").label, "Rough estimate: 100 to 140 grams a day")
        XCTAssertEqual(element("proteinRange").value as? String, "About 140 g, the top end: 4 meals of 35 g")

        relaunch(Self.ppl + ["-AppleLocale", "en_US", "-weightUnit", "lb", "-proteinGoal", "bulk"])
        openYourNumbers()
        openProteinCalculator()
        pad("60", into: "calc-height")
        pad("", into: "calc-bodyFat")
        reveal("calcSex-male")
        tap("calcSex-male")
        pad("140.05", into: "calc-weight")
        XCTAssertEqual(element("calc-weight").value as? String, "140.05 pounds")
        XCTAssertEqual(element("proteinRange").label, "Rough estimate: 100 to 135 grams a day")
        XCTAssertEqual(element("proteinRange").value as? String, "About 135 g, the top end: 4 meals of 34 g")
        pad("140.06", into: "calc-weight")
        XCTAssertEqual(element("proteinRange").label, "Rough estimate: 100 to 140 grams a day")
        XCTAssertEqual(element("proteinRange").value as? String, "About 140 g, the top end: 4 meals of 35 g")
    }

    @MainActor
    func testCaptureScreens() throws {
        continueAfterFailure = true
        app = XCUIApplication()
        dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] ?? NSTemporaryDirectory()
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)

        // Capture the real tabs on a single seeded account. A label alone
        // cannot prove that a tab is selected, so check a page-specific view.
        for (title, marker) in [("Home", "homeWeek"), ("Progress", "progressHero"), ("Health", "healthSteps")] {
            section("Build 17 " + title)
            relaunch(Self.ppl + ["-untrainedToday", "-stepsToday", "7412"])
            if title != "Home" { tab(title) }
            let page = "b17-" + title.lowercased()
            snap(page + "-rest", expect: marker)
            if title == "Health" {
                XCTAssertFalse(element("healthReadiness").exists)
                XCTAssertFalse(element("healthSleep").exists)
                XCTAssertFalse(element("healthLabs").exists)
            }
            for _ in 0..<4 { app.swipeUp(velocity: .fast) }
            // A short page may already be at its end.
            snap(page + "-scroll", expect: "tab." + title, allowSame: true)
        }
        app.terminate()

        // Five questions and the payoff lead to Home without any offer.
        section("Onboarding")
        app.launchArguments = ["-uiTesting", "-onboarded", "NO", "-waterOz", "58"]
        app.launch()
        waitFor("obName", 10)
        enter("Sam", into: "obName")
        snap("01-ob-name", expect: "obName")
        tap("obContinue")
        tap("goal-0")
        snap("01b-ob-goal", expect: "goal-0")
        tap("obContinue")
        tap("exp-1")
        snap("01c-ob-experience", expect: "exp-1")
        tap("obContinue")
        tap("days-4")
        snap("01d-ob-days", expect: "days-4")
        tap("obContinue")
        tap("gym-2")
        snap("01e-ob-kit-dumbbells", expect: "bench-flat")
        tap("gym-0")
        snap("01f-ob-kit", expect: "gym-0")
        tap("obContinue")
        waitFor("obChangeProgram", 5)
        snap("01h-ob-payoff", expect: "obChangeProgram")
        tap("obHome")
        XCTAssertTrue(waitFor("tab.Home", 10))
        XCTAssertFalse(element("paywallBuy").exists)
        XCTAssertFalse(element("obConnectHealth").exists)

        // Home on day one: no workout logged yet, so the hero is the day-one
        // card and its button is Start a workout (dayOneStart), not the
        // trained hero's Start (startWorkout).
        section("Home") { launch(Self.newAccount) }
        waitFor("dayOneStart", 5)
        snap("02-home", expect: "dayOneStart")

        // The program, preview and lift details, all from Home
        // Never having picked a program means My plan; this walk is on the
        // waves, as someone who picked them would be.
        section("Programs")
        launch(Self.newAccount + ["-program", "Training Max Waves"])
        // The header's program line, which opens the program's page.
        snap("03-home-program", expect: "changeProgram")
        reveal("trainPrograms")
        tap("trainPrograms")
        snap("03b-program-picker", expect: "program-0")
        tap("program-0")
        snap("03c-program-detail", expect: "checkMaxes")
        tap("checkMaxes")
        snap("03d-program-maxes", expect: "maxesLookRight")
        back()
        back()
        back()
        top()
        tap("todayHero")
        snap("03e-program-preview", expect: "previewStart")
        back()

        // Switch to push pull legs for the rest of the walk, the way a
        // person would: picker, program page, Start program. The programs
        // list and the program page both run under the tab bar, and Start
        // program sits at the very foot of its page: tap() scrolls each one
        // clear of the bar first, so the tap can't land on a tab.
        section("Push pull legs") {
            launch(Self.newAccount)
        }
        reveal("trainPrograms")
        tap("trainPrograms")
        reveal("program-ppl")
        tap("program-ppl")
        tap("startProgram")
        // Start program pops back to Home. The card's name opens the workout
        // preview; its Start (dayOneStart) would open the logger instead.
        if waitFor("changeProgram", 8) {
            XCTAssertTrue(element("changeProgram").label.contains("Push Pull Legs"), "The program didn't change")
        }
        top()
        tap("todayHero", timeout: 8)
        snap("04-preview", expect: "previewStart")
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
            tap("todayHero", timeout: 8)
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
        // starts as usual, and the set's own row says the record (the dock's
        // banner is only for a row that's off screen). Tapping it opens the
        // whole record as a sheet.
        waitFor("recordLine", 5)
        snap("08a2-record-banner", expect: "recordLine")
        tap("recordLine")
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
            // The hero's Start opens the logger in one tap.
            tap("dayOneStart", timeout: 8)
        }
        openLive()
        tap("live-incline")
        // The set pad comes up when a cell is tapped: set 1's weight.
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
        // The equipment menu includes both kit and station filters.
        top()
        tap("libraryEquipmentMenu")
        tap("station-legPress")
        snap("10c3-library-station", expect: "exercise-m-legpress")
        tap("libraryClearEquipment")
        tap("libraryEquipmentMenu")
        tap("kit-Dumbbells")
        snap("10d-library-dumbbells", expect: "libraryClearEquipment")
        reveal("exercise-db-row")
        tap("exercise-db-row")
        waitFor("liftKit", 5)
        snap("10e-logger-single-arm", expect: "liftTitle", label: "Row")
        tap("minimiseWorkout")
        snap("11-rest-pill", expect: "restPill")

        // Home to Steps, one tap.
        section("Steps")
        relaunch(Self.ppl + ["-stepsToday", "7412"])
        tab("Health")
        reveal("healthSteps")
        tap("healthSteps")
        waitFor("stepDial", 5)
        snap("34-steps", expect: "stepDial")
        reveal("stepHours")
        snap("34b-steps-hours", expect: "stepHours")
        reveal("stepSource")
        tap("stepSource")
        snap("34c-steps-source", expect: "stepSource")
        reveal("stepGoal")
        tap("stepGoal")
        snap("34d-steps-goal", expect: "stepSick")
        closeSheet(swipeIfNoButton: true)
        top()
        back()

        section("Progress logs")
        launch(Self.newAccount + Self.ppl)
        tab("Progress")
        reveal("progressBody")
        tap("progressBody")
        snap("16-progress-body", expect: "bodyPane")
        back()
        // Supplements moved to the Health tab (build 23).
        tab("Health")
        reveal("healthSupplements")
        tap("healthSupplements")
        snap("17-progress-stack", expect: "supplementsPage")
        back()

        // Fresh profile, independent of the previous Progress scroll position.
        section("Profile")
        launch(Self.newAccount + Self.ppl)
        tap("profileButton", timeout: 15)
        snap("20-profile", expect: "profileClose")
        closeProfile()
        // Use a completed month for the recap and the seeded badges.
        relaunch(Self.ppl)
        tab("Progress")
        snap("20p-progress", expect: "progressHero")
        // The monthly recap and badges have no entry point in build 23 (the
        // owner's decision); their code and data are kept.
        XCTAssertFalse(element("monthlyRecap").exists)
        XCTAssertFalse(element("progressBadges").exists)

        section("Progress and history")
        relaunch(Self.ppl + ["-demoAtHomeNow", "-homeNow", "2026-12-10T16:00"])
        tab("Progress")
        tap("max-bench")
        snap("progress-bench", expect: "liftHero")
        reveal("liftSessions")
        snap("progress-sessions", expect: "liftSessions")
        reveal("liftHowTo")
        tap("liftHowTo")
        snap("progress-how", expect: "howToPage")
        back()
        back()
        reveal("allLifts")
        tap("allLifts")
        snap("progress-all-lifts", expect: "allLiftsSearch")
        back()
        // Records sit above Volume on Progress, and reveal only goes down.
        reveal("plateWall")
        tap("plateWall")
        snap("progress-records", expect: "plateWallHero")
        back()
        reveal("progressVolume")
        tap("progressVolume")
        snap("progress-volume", expect: "volumeWeeks")
        back()
        reveal("progressCalendar")
        tap("progressCalendar")
        snap("history-month", expect: "calendarGrid")
        reveal("calendarDayCard")
        tap("calendarDayCard")
        snap("history-workout", expect: "sharePastWorkout")
        let pastLift = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "pastLift-")).firstMatch
        if pastLift.waitForExistence(timeout: 5) {
            tap(pastLift.identifier)
            reveal("pastSet-1")
            snap("history-sets", expect: "pastSet-1")
        } else {
            XCTFail("The seeded workout needs an expandable lift")
        }
        reveal("pastWorkoutNote")
        tap("pastWorkoutNote")
        snap("history-note", expect: "noteField")
        tap("noteCancel")
        back()
        back()
        reveal("progressTime")
        tap("progressTime")
        snap("progress-time", expect: "timeWeeks")
        back()
        top()
        tap("profileButton")

        // Settings, notifications and data controls from Profile
        section("Settings") {
            launch(Self.newAccount + Self.ppl)
            tap("profileButton")
        }
        snap("21b-settings", expect: "settingsUnits")
        reveal("openSettings")
        tap("openSettings")
        waitFor("restStepper", 5)
        snap("21b2-workout", expect: "restStepper")
        back()
        reveal("privacyPolicy")
        tap("privacyPolicy")
        waitFor("privacyPolicyView", 5)
        snap("21c-privacy-policy", expect: "privacyPolicyView")
        back()
        top()
        reveal("settingsNotifications")
        tap("settingsNotifications")
        snap("21c-notifications", expect: "notify-reminder")
        back()
        reveal("settingsFeel")
        tap("settingsFeel")
        waitFor("restSound-bell", 5)
        snap("21f-sounds-haptics", expect: "restSound-bell")
        back()
        reveal("exportCSV")
        tap("exportCSV")
        // Build 29: Export is the Export workouts page, with Back, not a sheet.
        snap("21e-data-from-profile", expect: "exportShare")
        XCTAssertTrue(element("dataPage").exists)
        XCTAssertFalse(element("paywallBuy").exists)
        back()
        // Profile is a page on Home; close it to reach the workout.
        closeProfile()

        // Earlier sections may have relaunched the app with a different demo.
        section("Finish")
        relaunch(Self.ppl)
        tap("todayHero", timeout: 8)
        tap("previewStart")
        // Finishing with nothing ticked only offers Discard now, so log the
        // first set (230 × 6 is the demo bench's record) and the Done
        // screen shows that real set's numbers.
        logFirstSet()
        if !skipping, !element("finishWorkout").exists { tap("restPill") }
        tap("finishWorkout")
        confirmFinish()
        waitFor("saveWorkout", 5)
        snap("22-done", expect: "saveWorkout")
        tap("saveWorkout")

        // Day one, without step readings, offline, and a workout Health didn't take
        section("Day one")
        launch(["-uiTesting", "-onboarded", "YES", "-firstWorkoutDone", "NO", "-stepsNone",
                "-forceOffline", "YES", "-forceSyncFail", "YES", "-waterOz", "58"])
        waitFor("dayOneStart", 10)
        snap("23-day-one", expect: "dayOneStart")
        swipeUp()
        snap("23b-steps-empty")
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
        reveal("recapCard")
        snap("26-home-recap-rest-day", expect: "recapCard")
        tap("recapCard")
        waitFor("recapPage0", 5)
        snap("27-recap-week", expect: "recapPage0")
        tap("recapNext")
        snap("27b-recap-next-week", expect: "recapPage2")
        tap("recapNext")

        // The muscle map always describes logged work.
        section("Muscles") { relaunch(["-restDay", "YES"]) }
        tab("Progress")
        reveal("progressMuscles")
        tap("progressMuscles")
        waitFor("musclesView", 5)
        snap("32-muscles-sets", expect: "musclesView")
        tap("muscleWindow-28")
        snap("32b-muscles-four-weeks", expect: "musclesView")
        swipeUp()
        snap("32c-muscles-list")
        back()

        section("Comeback")
        relaunch(["-lapsed", "YES", "-program", "Training Max Waves"])
        waitFor("comebackCard", 10)
        snap("28-comeback", expect: "comebackCard")
        // The notice stands under Coming up.
        reveal("welcomeBack")
        snap("28b-program-welcome-back", expect: "welcomeBack")
        tap("welcomeBack")
        snap("28c-welcome-back-open", expect: "pickUpDay")
        tap("pickUpDay")
        snap("28d-return-day", expect: "programStart")
        XCTAssertFalse(element("asWritten").exists)

        // The retired automated deload suggestion must stay absent.
        section("Wave done")
        relaunch(["-waveDone", "YES", "-deloadSuggested", "YES", "-program", "Training Max Waves"])
        reveal("waveDone")
        XCTAssertFalse(element("deloadCard").exists)
        tap("waveDone")
        snap("30-wave-done", expect: "startWave")

        // Charts held mid-scrub: the header rewrites in place.
        section("Lift charts")
        // On a program, so Home's card has a workout to open.
        relaunch(Self.ppl + ["-chartScrub", "YES"])
        tab("Progress")
        reveal("progressVolume")
        tap("progressVolume")
        snap("33-volume-weeks", expect: "volumeWeeks")
        back()
        tab("Home")
        tap("todayHero")
        tap("lift-bench")
        waitFor("strengthChart", 5)
        snap("33b-strength-scrub", expect: "strengthChart")
        tap("close")
        back()

        section("Body charts") { relaunch(["-chartScrub", "YES"]) }
        tab("Progress")
        reveal("progressBody")
        tap("progressBody")
        reveal("bodyweightChart")
        snap("33d-bodyweight-scrub", expect: "bodyweightChart")

        // Steps on a big day: laps past 2x and turns gold for a new best.
        section("Steps best")
        relaunch(["-stepsBest", "YES"])
        tab("Health")
        reveal("healthSteps")
        tap("healthSteps")
        waitFor("stepDial", 5)
        snap("34i-steps-best", expect: "stepDial")
        back()

        // The owner explicitly enabled a lower goal for this sample day.
        section("Leg day")
        relaunch(["-stepLegOptIn", "-stepDay", "legDay"])
        tab("Health")
        reveal("healthSteps")
        tap("healthSteps")
        reveal("stepGoal")
        snap("34j-steps-leg-day", expect: "stepGoal")
        back()

        // Legacy fixture arguments cannot restore retired destinations.
        for fixture in ["hold", "back-off"] {
            section("Legacy " + fixture)
            relaunch(["-verdict", fixture])
            XCTAssertTrue(waitFor("tab.Progress"))
            XCTAssertTrue(waitFor("tab.Health"))
            for id in ["healthPlan", "readinessHero", "healthLabs", "healthSleep"] {
                XCTAssertFalse(element(id).exists)
            }
        }

        // Your numbers: the hub and each calculator.
        section("Coach voice and equipment")
        relaunch(Self.ppl)
        tap("profileButton")
        // The coach's voice is on the profile's Workout page (build 23).
        reveal("openSettings")
        tap("openSettings")
        reveal("coachVoice")
        tap("coachVoice")
        waitFor("voicePicker", 5)
        snap("38-coach-voice", expect: "voicePicker")
        tap("voice-Raw")
        snap("38b-coach-voice-raw", expect: "voicePicker")
        tap("voice-Plain")
        back()
        back()
        top()
        reveal("equipmentSettings")
        tap("equipmentSettings")
        waitFor("barPicker", 5)
        snap("38c-equipment", expect: "barPicker")
        back()

        section("Your numbers")
        relaunch(Self.ppl)
        openYourNumbers()
        snap("37-your-numbers", expect: "calcTile-maintenance", settle: 1.2)
        tap("calcTile-maintenance")
        snap("37b-maintenance", expect: "energyResult")
        XCTAssertFalse(app.buttons["useCalorieBase"].exists)
        tap("calc-weight")
        snap("37b2-maintenance-pad", expect: "calcPad")
        tap("calcPadDone")
        back()
        XCTAssertFalse(app.buttons["calcTile-target"].exists)
        openProteinCalculator()
        snap("37c-protein", expect: "proteinRange")
        back()
        tap("calcTile-macros")
        snap("37c2-macros", expect: "macroResult")
        back()
        reveal("calcTile-bmi")
        tap("calcTile-bmi")
        snap("37c3-bmi", expect: "bmiResult")
        back()
        reveal("calcTile-bodyFat")
        tap("calcTile-bodyFat")
        snap("37c4-body-fat", expect: "bodyFatResult")
        back()

        section("Body composition") {
            relaunch(Self.ppl)
            openYourNumbers()
        }
        reveal("calcTile-ffmi")
        tap("calcTile-ffmi")
        snap("37d-ffmi", expect: "ffmiResult")
        back()

        section("Max") {
            relaunch(Self.ppl)
            openYourNumbers()
        }
        top()
        reveal("calcTile-max")
        tap("calcTile-max")
        snap("37e-max", expect: "maxResult")
        for _ in 0..<7 { tap("more-reps") }
        reveal("pct-70")
        tap("pct-70")
        snap("37e2-max-high-reps", expect: "pct-70")
        back()

        section("Strength score") {
            relaunch(Self.ppl)
            openYourNumbers()
        }
        top()
        reveal("calcTile-score")
        tap("calcTile-score")
        snap("37f-strength-score", expect: "scoreGoal")
        segment("IPF GL")
        snap("37f2-strength-score-gl", expect: "scoreGoal")
        back()
        back()
        closeProfile()

        section("Measurements") { relaunch(Self.ppl) }
        tab("Health")
        reveal("healthSupplements")
        snap("37g-health-cards", expect: "healthSupplements")
        reveal("healthMeasurements")
        tap("healthMeasurements")
        snap("37g2-measurements", expect: "measurementsPage")
        tap("measureAll")
        // The photo placeholder: no picture is ever added in a walk.
        snap("37g3-measure", expect: "measurePhoto")
        tap("measureRow-weight")
        snap("37g3b-measure-pad", expect: "measurePad")
        for number in ["183.8", "33.2", "17.6", "15.7", "49.5", "42.1", "15.4", "15.5", "12.1", "12.3", "34.6", "39", "23.4", "23.5", "15.1", "15.2"] {
            keys(number)
            if number != "15.2" { tap("measureNext") }
        }
        tap("measureDone")
        snap("37g3c-measure-filled", expect: "measureRow-rightCalf")
        // Typed and not saved: Back asks first (build 30).
        back()
        press("discardChanges")
        tap("bodyPart-waist")
        snap("37g4-waist", expect: "partLatest")
        back()
        back()

        section("Percent of max") { relaunch(Self.ppl) }
        tab("Home")
        // The hero's Start opens the logger in one tap.
        tap("startWorkout")
        if !skipping {
            let weight = element("weight-0")
            if weight.waitForExistence(timeout: 5) {
                weight.press(forDuration: 0.8)
                waitFor("percentOfMax", 3)
                snap("37h-percent-of-max", expect: "percentOfMax")
            } else {
                miss("weight-0: the logger didn't open, so 37h-percent-of-max wasn't taken")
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
        snap("37j-max-ax-xl", expect: "maxResult")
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
        reveal("waterDrinks")
        let chip = element("waterDrinks").descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS[c] %@", "Delete ")).firstMatch
        if !skipping, chip.waitForExistence(timeout: 5) {
            chip.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.5)).tap()
        }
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
        waitFor("homeWeek", 10)
        snap("26a-home-trained", expect: "homeWeek")
        swipeUp()
        snap("26b-home-trained-lower")
        top()
        tap("profileButton")
        snap("20c-profile-trained", expect: "profileStats")
        reveal("openSettings")
        tap("openSettings")
        reveal("profileLessons")
        tap("profileLessons")
        snap("20d-profile-lessons", expect: "lesson-0")
        back()
        back()
        reveal("profileYourData")
        snap("20e-profile-data", expect: "profileYourData")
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

    /// The Profile route works without connecting Apple Health.
    @MainActor
    private func openYourNumbers() {
        tap("profileButton", timeout: 15)
        // Calculators is a row on the profile. A swipe can carry a row up
        // under the profile's top bar, which takes the tap while the row
        // still reads as hittable: bring it to the middle of the screen.
        centre("profileCalculators")
        tap("profileCalculators")
        XCTAssertTrue(waitFor("calcTile-maintenance", 5))
    }

    /// Moves the page up by a share of the screen's height (down when
    /// negative), holding at the end so it doesn't coast on: a swipe could
    /// carry a row under a page's fixed header, which then took the tap
    /// while the row still read as hittable. Drags start on the left, where
    /// rows have labels and no controls, and above where a keyboard sits.
    @MainActor
    private func drag(_ share: CGFloat) {
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: share > 0 ? 0.55 : 0.25))
        let to = from.withOffset(CGVector(dx: 0, dy: -share * screen.height))
        from.press(forDuration: 0.1, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.4)
    }

    /// Drags the page until the element sits near the middle of the screen.
    @MainActor
    private func centre(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        if skipping { skipStep(); return }
        let e = element(id)
        guard e.waitForExistence(timeout: 4) else { miss("centre \(id): not found", file: file, line: line); return }
        let s = screen
        for _ in 0..<6 {
            guard let f = frameOf(e) else { return }
            let offset = f.midY - s.midY
            if abs(offset) < s.height * 0.2 { return }
            drag(max(-0.35, min(0.35, offset / s.height)))
        }
        if let f = frameOf(e), abs(f.midY - s.midY) >= s.height * 0.2 {
            miss("centre \(id): still at \(Int(f.midY)) of \(Int(s.height))", file: file, line: line)
        }
    }

    @MainActor
    private func openProteinCalculator() {
        guard !skipping else { return }
        reveal("calcTile-protein")
        tap("calcTile-protein")
        XCTAssertTrue(waitFor("proteinRange"))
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
        // A field under the keyboard or its Done bar can't take the tap:
        // close the keyboard first. Focus scrolls the field back above it.
        let keys = app.keyboards.firstMatch
        if keys.exists, let f = frameOf(field), f.maxY > keys.frame.minY - 50 {
            let done = app.buttons["Done"].firstMatch
            if done.exists { done.tap() }
            _ = keys.waitForNonExistence(timeout: 2)
        }
        guard bringIntoClear(field, id) else { miss("\(id): gone after scrolling to it", file: file, line: line); return }
        field.tap()
        field.typeText(text)
    }

    /// Taps a number out on the pad that is already open.
    @MainActor
    private func keys(_ digits: String, file: StaticString = #filePath, line: UInt = #line) {
        if skipping { skipStep(); return }
        for key in digits.map(String.init) {
            let button = app.buttons["key-\(key)"].firstMatch
            guard button.waitForExistence(timeout: 2) else { miss("no \(key) on the pad", file: file, line: line); return }
            button.tap()
        }
    }

    /// Types a number on a calculator's docked pad; nothing to type clears
    /// the field. The first key replaces the number it opened on.
    @MainActor
    private func pad(_ digits: String, into id: String, file: StaticString = #filePath, line: UInt = #line) {
        if skipping { skipStep(); return }
        guard tap(id, file: file, line: line) else { return }
        guard element("calcPad").waitForExistence(timeout: 4) else { miss("\(id): the pad didn't open", file: file, line: line); return }
        for key in digits.isEmpty ? ["⌫"] : digits.map(String.init) {
            let button = app.buttons["key-\(key)"].firstMatch
            guard button.waitForExistence(timeout: 2) else { miss("\(id): no \(key) on the pad", file: file, line: line); return }
            button.tap()
        }
        app.buttons["calcPadDone"].firstMatch.tap()
        _ = element("calcPad").waitForNonExistence(timeout: 3)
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
        let recapBack = app.buttons["back"].firstMatch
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
            tab("Progress")
            tab("Progress")
            notes.append("recapBack: left the monthly recap from the Progress tab")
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
        let yes = app.buttons["confirmFinishAndSave"].firstMatch
        if yes.waitForExistence(timeout: 2) { yes.tap() }
    }

    /// Taps the element with this accessibility identifier. It's scrolled
    /// clear of the tab bar and workout bar first, and a tap that would land
    /// on something else instead (a tab in the bottom nav) is
    /// refused and fails the test.
    @MainActor
    @discardableResult
    private func tap(_ id: String, timeout: TimeInterval = 4, file: StaticString = #filePath, line: UInt = #line) -> Bool {
        if skipping { return skipStep() }
        let e = element(id)
        guard e.waitForExistence(timeout: timeout) else { return miss("tap \(id): not found", file: file, line: line) }
        // The rest pill sits in the nav row: it never needs clearing.
        // A scroll can close a sheet and take the element with it.
        if id != "restPill", !bringIntoClear(e, id) {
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
        let bar = element("restPill")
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
        let bar = bottomNav
        if bar.exists, bar.isHittable { y = min(y, bar.frame.minY) }
        let acc = element("restPill")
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
        var bars = [bottomNav, element("restPill")]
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
                drag(0.3)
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

    /// Scrolls up until the element sits in the top half of the screen, in
    /// held drags of a third of it, so it stays clear of a page's fixed header.
    /// Stops as soon as a drag changes nothing (the end of the page), so a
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
            drag(0.35)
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

    /// Detail pages use either BackHeader or the system navigation bar.
    @MainActor
    private func back(file: StaticString = #filePath, line: UInt = #line) {
        if skipping { skipStep(); return }
        // Only the top page of a stack is in the tree, but a cover or sheet
        // can leave the page under it there: the key to tap is the one on
        // screen.
        func keys() -> [XCUIElement] { app.buttons.matching(identifier: "back").allElementsBoundByIndex }
        func shownKey() -> XCUIElement? { keys().last { $0.isHittable } }
        let found = keys().count
        if found > 0 {
            if let key = shownKey() { key.tap(); return }
            top()
            if let key = shownKey() { key.tap(); return }
            // A key in a page's fixed header can read as not hittable, as
            // glass trays do (tap()): tap the centre of the one on screen
            // when nothing that takes taps sits over it. The keys of the
            // pages under this one sit at the same point, covered by it.
            let s = screen
            if let key = keys().last(where: { k in frameOf(k).map { s.contains(CGPoint(x: $0.midX, y: $0.midY)) } ?? false }),
               let f = frameOf(key), !covered(CGPoint(x: f.midX, y: f.midY), tapping: "back") {
                key.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
                return
            }
        }
        let b = app.navigationBars.buttons.element(boundBy: 0)
        guard b.waitForExistence(timeout: 3) else {
            miss("back: no back key on screen (\(found) in the tree) and no navigation bar button; "
                 + "buttons at the top: \(topButtons())", file: file, line: line)
            return
        }
        b.tap()
    }

    /// The buttons in the top 140 pt of the screen, by id and label, read
    /// from one snapshot: what a page header held when back() found no key.
    @MainActor
    private func topButtons() -> String {
        guard let root = try? app.snapshot() else { return "no snapshot" }
        let top = screen.minY
        let limit = top + 140
        var found: [String] = []
        func walk(_ s: any XCUIElementSnapshot) {
            if s.elementType == .button, s.frame.minY < limit, s.frame.maxY > top {
                found.append("id '\(s.identifier)' label '\(s.label)' at \(Int(s.frame.midX)),\(Int(s.frame.midY))")
            }
            s.children.forEach(walk)
        }
        walk(root)
        return found.isEmpty ? "none" : found.joined(separator: "; ")
    }

    /// Picks a segment in the screen's segmented control.
    @MainActor
    private func segment(_ label: String, file: StaticString = #filePath, line: UInt = #line) {
        if skipping { skipStep(); return }
        // Sheet tabs use a custom bar or a segmented control.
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
    /// The floating bottom nav (BottomNav).
    @MainActor
    private var bottomNav: XCUIElement {
        app.descendants(matching: .any).matching(identifier: "bottomNav").firstMatch
    }

    /// Taps a tab in the bottom nav by its name ("Home", "Progress",
    /// "Health"). The nav never shrinks, so one look is usually enough; a
    /// scroll up is tried in case a sheet was still closing.
    @MainActor
    @discardableResult
    private func tab(_ label: String, file: StaticString = #filePath, line: UInt = #line) -> Bool {
        if skipping { return skipStep() }
        let b = app.buttons["tab.\(label)"].firstMatch
        for i in 0..<3 {
            if i > 0 { app.swipeDown(velocity: .fast) }
            guard b.waitForExistence(timeout: i == 0 ? 2 : 1), b.isHittable else { continue }
            b.tap()
            // A tap that lands while a sheet is still closing is lost; try once more.
            Thread.sleep(forTimeInterval: 0.5)
            if b.exists, !b.isSelected { b.tap() }
            if i > 0 { notes.append("tab \(label): scrolled up to reach it") }
            return true
        }
        return miss("tab \(label): not found in the bottom nav", file: file, line: line)
    }
}

#endif
