#if DEBUG
import Foundation
import SwiftUI
import Testing
@testable import GymMaxx

/// Build 32, the "Colored title" rework of Home, part 1: the grey page, the
/// one rule for a red title, last time's best set on every row, the coach's
/// line, and the days that aren't today.
@MainActor
@Suite("Build 32 colored title", .serialized)
struct Build32ColoredTitleTests {
    private var cal: Calendar { TrainingLog.calendar }

    // MARK: A Thursday

    /// Monday December 7 to Sunday December 13, 2026.
    private func at(_ day: Int, _ hour: Int = 12) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    private func item(_ name: String, _ weight: Int, reps: [Int] = [5, 5, 5], allOut: Bool = false) throws -> TodayWorkout.Item {
        let lift = try #require(LiftKit.lift(named: name))
        let last = reps.count - 1
        return TodayWorkout.Item(lift: lift, sets: reps.enumerated().map { i, r in
            .init(weight: weight, reps: r, allOut: allOut && i == last)
        })
    }

    private func workout(_ items: [TodayWorkout.Item], name: String = "Push", deload: Bool = false,
                         open: OpenDay? = nil) -> TodayWorkout {
        TodayWorkout(source: .plan, name: name, program: nil, week: nil, day: nil, deload: deload, items: items,
                     readiness: .green, comeback: 0, open: open)
    }

    /// Trains Monday, Tuesday, Thursday and Friday unless told otherwise;
    /// today is Thursday the 10th.
    private func context(_ w: TodayWorkout, state: HomeDay = .plan(deload: false), sets: [LoggedSet] = [],
                         plan: [Character]? = Array("AB-AB--"), trained: Set<Int> = [], logs: [WorkoutLog] = [],
                         back: [Lift] = []) -> HomeContext {
        let now = at(10, 15)
        return ownDays(HomeContext(now: now, cal: cal, weekStart: HomeGlance.weekStart(now, calendar: cal), today: 3, logs: logs,
                           sets: sets, plates: [], week: HomeWeek.make(trained: trained, plan: plan, today: 3, target: 4),
                           plan: plan, state: state, done: nil, workout: w, routine: nil, back: back,
                           trainDays: TrainDays.make(trained: trained, plan: plan, today: 3, state: TrainToday.from(state)),
                           firstDone: true))
    }

    private func card(_ index: Int, _ c: HomeContext) -> HomeCardModel {
        let s = WorkoutSession()
        // Every day's workout is the context's own (`withNoProgram`).
        return withNoProgram {
            HomeCardRules.keyed(HomeBuild.day(index, c, session: s), day: HomeBuild.row(c, session: s)[index], active: false)
        }
    }

    /// Today's one row for a lift that asks `reps` at `weight` after `before`.
    private func row(_ weight: Int, _ reps: [Int], of name: String = "Barbell Row", allOut: Bool = false,
                     before: [(weight: Int, reps: Int)]) throws -> HomeLiftLine {
        let monday = at(7, 18)
        let sets = before.enumerated().map { i, s in logged(name, monday, i, s.weight, s.reps) }
        let c = context(workout([try item(name, weight, reps: reps, allOut: allOut)]), sets: sets)
        return try #require(HomeBuild.day(3, c, session: WorkoutSession()).lifts.first)
    }

    private func line(_ change: HomeLiftChange, _ name: String = "Bench Press", id: Int = 0) -> HomeLiftLine {
        var row = HomeLiftLine(id: id, name: name, icon: "bench", detail: "3 × 5", value: "165", unit: "lb")
        row.change = change
        return row
    }

    // MARK: Colour

    private func light(_ v: UInt32) -> Double {
        func part(_ c: UInt32) -> Double {
            let x = Double(c & 0xFF) / 255
            return x <= 0.03928 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * part(v >> 16) + 0.7152 * part(v >> 8) + 0.0722 * part(v)
    }

    private func contrast(_ a: UInt32, _ b: UInt32) -> Double {
        let (x, y) = (light(a), light(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    /// The greys of the owner's board, on Home alone.
    @Test func homeIsGreyAndTheOtherPagesAreNot() {
        #expect(BruutColor.homePage == BruutColor.hex(0x151515))
        #expect(BruutColor.homeCard == BruutColor.hex(0x202023))
        #expect(BruutColor.homeTile == BruutColor.hex(0x222224))
        #expect(BottomNav.homeInk == BruutColor.hex(0x18181C))
        #expect(BruutColor.page == BruutColor.hex(0x09090A))
        #expect(BruutColor.hero == BruutColor.hex(0x1C1C1F))
        #expect(BottomNav.glassInk == Color(red: 28 / 255, green: 28 / 255, blue: 32 / 255))
        // The older kit's page is off Home, and stays black.
        #expect(HomeOpen.page == BruutColor.page)
    }

    /// What is read on the grey card and the grey page.
    @Test func everyWordOnTheGreyCanBeRead() {
        let card: UInt32 = 0x202023, page: UInt32 = 0x151515, key: UInt32 = 0x2A2A2D
        let text: UInt32 = 0xF2F2F3, grey1: UInt32 = 0xB3B3B8, grey2: UInt32 = 0x909096, held: UInt32 = 0xC8C8CC
        #expect(BruutColor.text == BruutColor.hex(text) && BruutColor.grey1 == BruutColor.hex(grey1))
        #expect(BruutColor.grey2 == BruutColor.hex(grey2) && BruutColor.held == BruutColor.hex(held))
        #expect(BruutColor.heroKey == BruutColor.hex(key))
        // Small words: 4.5 and up. grey2 is the lowest, 5.1.
        for ink in [text, grey1, grey2, held, 0xFF5843, 0x2FD67B, 0xE8B34A] as [UInt32] {
            #expect(contrast(ink, card) >= 5.1)
            #expect(contrast(ink, page) >= 5.1)
        }
        // The red title is large text, which needs 3.
        #expect(contrast(0xFF2A14, card) >= 4.3)
        // Train anyway and See workout: the words on their key.
        #expect(contrast(text, key) >= 12)
        // The chips' words on their tints over the card (13% green, 15% gold).
        #expect(contrast(0x2FD67B, 0x22382E) >= 4.5)
        #expect(contrast(0xE8B34A, 0x3E3629) >= 4.5)
    }

    /// The fade under the bar and its glass go by the page that shows.
    @Test func theShellIsGreyOnlyUnderHomesOwnPage() {
        #expect(ShellGround.of(tab: .home, atRoot: true) == .home)
        #expect(ShellGround.of(tab: .home, atRoot: false) == .other)
        #expect(ShellGround.of(tab: .progress, atRoot: true) == .other)
        #expect(ShellGround.of(tab: .health, atRoot: true) == .other)
        #expect(ShellGround.home.page == BruutColor.homePage && ShellGround.home.glass == BottomNav.homeTint)
        #expect(ShellGround.other.page == BruutColor.page && ShellGround.other.glass == BottomNav.tint)
        #expect(NavEdgeFade().color == BruutColor.page)
    }

    // MARK: The title

    @Test func theTitleIsRedOnlyOverTheKeyThatOpensIt() throws {
        let w = workout([try item("Bench Press", 165)])
        for state in [.plan(deload: false), .plan(deload: true), .dayOne] as [HomeDay] {
            #expect(HomeCardRules.titleIsRed(card(3, context(w, state: state))))
        }
        // Start Comeback starts the workout the title names.
        #expect(HomeCardRules.titleIsRed(card(3, context(w, state: .comeback, back: [try item("Bench Press", 120).lift]))))
        // Today's rest, a rest day, a day missed, one before today with no
        // workout, and a day to come, whatever its key.
        let c = context(w, state: .rest)
        #expect(!HomeCardRules.titleIsRed(card(3, c)))
        #expect(!HomeCardRules.titleIsRed(card(2, c)))
        #expect(!HomeCardRules.titleIsRed(card(0, c)))
        let friday = card(4, c)
        if case .trainNow = friday.key {} else { Issue.record("Friday's key isn't Train now") }
        #expect(!HomeCardRules.titleIsRed(friday))
        let ahead = card(4, context(w))
        if case .program = ahead.key {} else { Issue.record("A later day's key isn't View program") }
        #expect(!HomeCardRules.titleIsRed(ahead))
        // Start empty is red and doesn't start "Free day".
        #expect(!HomeCardRules.titleIsRed(HomeBuild.freeCard()))
        // Under way it opens the workout; ended and not saved, it opens the
        // sets to save.
        var live = HomeCardModel(eyebrow: "Live", title: "Push", key: .resume(rest: nil), titleID: "todayHero")
        #expect(HomeCardRules.titleIsRed(live))
        live.key = .see
        #expect(!HomeCardRules.titleIsRed(live))
    }

    @Test func aDayDoneIsWhiteWithTheGreenDisc() {
        let monday = at(7, 18)
        let c = context(workout([]), sets: [logged("Bench Press", monday, 0, 160, 5)], trained: [0],
                        logs: [WorkoutLog(date: monday, volume: 100, records: [])])
        let done = card(0, c)
        #expect(done.check && done.done)
        #expect(!HomeCardRules.titleIsRed(done))
        #expect(done.liftsDone == done.lifts.count && !done.lifts.isEmpty)
    }

    // MARK: The rows

    @Test func aWeightThatWentUp() throws {
        let r = try row(165, [5, 5, 5], before: [(160, 5), (160, 5)])
        #expect(HomeRowWords.chip(r) == .up("+" + Units.gap(165, 160)))
        #expect(HomeRowWords.second(r) == "last \(Units.number(160)) × 5")
        #expect(!r.change.held)
        #expect(HomeRowWords.spoken(r).hasSuffix("up \(Units.gap(165, 160)) from \(Units.number(160))"))
    }

    @Test func repsThatWentUpAtTheSameWeight() throws {
        let r = try row(95, [9, 9, 9], before: [(95, 8), (95, 8)])
        #expect(HomeRowWords.chip(r) == .up("+1 rep"))
        #expect(HomeRowWords.second(r) == "last \(Units.number(95)) × 8")
        #expect(!r.change.held)
        #expect(HomeRowWords.spoken(r).hasSuffix("up 1 rep from 8"))
        #expect(HomeRowWords.chip(try row(95, [10], before: [(95, 8)])) == .up("+2 reps"))
    }

    @Test func aLiftThatHeldHasNoChip() throws {
        let r = try row(45, [12, 12, 12], before: [(45, 12)])
        #expect(HomeRowWords.chip(r) == nil && r.change.held)
        #expect(HomeRowWords.second(r) == "same")
        #expect(HomeRowWords.spoken(r).hasSuffix("same as last time"))
    }

    @Test func aWeightThatCameDownIsWhiteWithNoChip() throws {
        let r = try row(90, [8, 8, 8], before: [(95, 6)])
        #expect(HomeRowWords.chip(r) == nil && !r.change.held)
        #expect(HomeRowWords.second(r) == "last \(Units.number(95)) × 6")
        #expect(HomeRowWords.spoken(r).hasSuffix("last time \(Units.number(95)) × 6"))
    }

    /// Sets tied at the top stand for their best on both days: 8, 8, 7 is 8,
    /// not the last one's 7.
    @Test func tiedSetsStandForTheirBest() throws {
        #expect(try row(95, [8, 8, 7], before: [(95, 8), (95, 8), (95, 7)]).change == .same)
        #expect(try row(95, [8, 8, 8], before: [(95, 7), (95, 8), (95, 6)]).change == .same)
        // Reps done at a lighter weight never stand for the heavier.
        let r = try row(95, [6], before: [(80, 12), (95, 5), (60, 15)])
        #expect(r.change == .reps && r.lastReps == "5")
    }

    /// Fewer reps asked than were done last time: it held.
    @Test func fewerRepsAtTheSameWeightHeld() throws {
        let r = try row(95, [8, 8], before: [(95, 10)])
        #expect(r.change == .sameWeight && r.change.held)
        #expect(HomeRowWords.chip(r) == nil)
        #expect(HomeRowWords.second(r) == "last \(Units.number(95)) × 10")
        #expect(HomeRowWords.spoken(r).hasSuffix("same weight, last time \(Units.number(95)) × 10"))
        #expect(HomeBuild.whyWords(r.change, up: r.up, known: true) == "Same weight as last time.")
    }

    /// "5+" asks for five or more: the five is all that can be claimed.
    @Test func anAllOutSetCountsTheRepsItAsksFor() throws {
        #expect(try row(185, [5, 5, 5], allOut: true, before: [(185, 9)]).change == .sameWeight)
        #expect(try row(185, [5, 5, 5], allOut: true, before: [(185, 5)]).change == .same)
        let r = try row(185, [5, 5, 5], allOut: true, before: [(185, 4)])
        #expect(r.change == .reps && r.up == "1 rep")
    }

    /// A hold's reps are seconds, so more of them is never "+1 rep".
    @Test func aHoldNeverGainsReps() throws {
        let more = HomeLiftChange.of(today: HomeTopSet(weight: 25, reps: 41), before: HomeTopSet(weight: 25, reps: 40),
                                     plain: true, timed: true)
        #expect(more == .sameWeight)
        let plank = try row(0, [45], of: "Plank", before: [(0, 40)])
        #expect(plank.change == .none)
        #expect(HomeRowWords.chip(plank) == nil && HomeRowWords.second(plank) == nil)
    }

    @Test func aOneSideLiftGoesByItsWeakerSide() {
        let last = HomeTopSet(weight: 40, reps: 10, right: 9)
        #expect(last.score == 9 && last.repsText == "10/9")
        #expect(HomeTopSet(weight: 40, reps: 10, right: 10).repsText == "10")
        #expect(HomeLiftChange.of(today: HomeTopSet(weight: 40, reps: 10), before: last, plain: true) == .reps)
    }

    /// Body weight, a band and a machine's help say nothing, first time or
    /// not.
    @Test func liftsWithNoWeightToCompareSayNothing() throws {
        for (name, weight) in [("Pull-Up", 0), ("Band Lateral Raise", 3), ("Assisted Dip", 40)] {
            for before in [[], [(weight: weight, reps: 8)]] {
                // Another lift in the log, so it isn't the first workout.
                let sets = [logged("Bench Press", at(7, 18), 9, 160, 5)]
                    + before.enumerated().map { i, s in logged(name, at(7, 18), i, s.weight, s.reps) }
                let c = context(workout([try item(name, weight, reps: [10])]), sets: sets)
                let r = try #require(HomeBuild.day(3, c, session: WorkoutSession()).lifts.first)
                #expect(r.change == .none, "\(name)")
                #expect(HomeRowWords.second(r) == nil && HomeRowWords.chip(r) == nil, "\(name)")
            }
        }
    }

    @Test func aNewLiftSaysFirstTime() throws {
        let c = context(workout([try item("Bench Press", 165), try item("Hammer Curl", 25)]),
                        sets: [logged("Bench Press", at(7, 18), 0, 160, 5)])
        let rows = HomeBuild.day(3, c, session: WorkoutSession()).lifts
        #expect(HomeRowWords.second(rows[1]) == "first time")
        #expect(HomeRowWords.chip(rows[1]) == nil && !rows[1].change.held)
        #expect(HomeRowWords.spoken(rows[1]).hasSuffix("first time"))
    }

    /// With nothing logged every lift is a first, so no row says it: day one
    /// says how to pick a weight, and neither a day to come nor the first workout
    /// once done fills up with "first time".
    @Test func theFirstWorkoutDoesntSayFirstTimeOnEveryRow() throws {
        let w = workout([try item("Bench Press", 45), try item("Barbell Row", 45)])
        for c in [context(w, state: .dayOne), context(w)] {
            for day in [3, 4] {
                let card = withNoProgram { HomeBuild.day(day, c, session: WorkoutSession()) }
                #expect(card.lifts.allSatisfy { HomeRowWords.second($0) == nil })
            }
        }
        let first = HomeBuild.day(3, context(w, state: .dayOne), session: WorkoutSession())
        #expect(first.lifts.first?.detail == HomeCoachWords.firstPick)
        let monday = at(7, 18)
        let done = HomeBuild.day(0, context(w, sets: [logged("Bench Press", monday, 0, 45, 5)], trained: [0],
                                            logs: [WorkoutLog(date: monday, volume: 1, records: [])]), session: WorkoutSession())
        #expect(done.lifts.count == 1 && HomeRowWords.second(done.lifts[0]) == nil)
    }

    /// Once today's workout is saved, a day to come stands against it.
    @Test func aDayToComeReadsTodaysWorkout() throws {
        let sets = [logged("Bench Press", at(7, 18), 0, 160, 5), logged("Bench Press", at(10, 9), 0, 165, 5)]
        let c = context(workout([try item("Bench Press", 170)]), state: .rest, sets: sets)
        #expect(HomeBuild.lastTops(c, before: c.date(3))["bench press"]?.weight == 160)
        let friday = try #require(card(4, c).lifts.first)
        #expect(friday.last == Units.number(165))
        #expect(friday.up == Units.gap(170, 165))
    }

    @Test func aDoneRowStandsAgainstTheWorkoutBefore() {
        func done(_ weight: Int, _ reps: Int, before: HomeTopSet?) -> HomeLiftLine {
            let l = TrainDoneLift(name: "Overhead Press", sets: 3, weight: weight, reps: reps, record: false, even: true,
                                  equipment: Equipment.barbell.rawValue)
            return HomeBuild.doneLine(HomeLiftLine(id: 0, name: l.name, icon: "ohp", detail: l.scheme, value: l.value), l, before: before)
        }
        let more = done(95, 9, before: HomeTopSet(weight: 95, reps: 8))
        #expect(more.done)
        #expect(HomeRowWords.chip(more) == .up("+1 rep"))
        #expect(HomeRowWords.second(more) == "last \(Units.number(95)) × 8")
        #expect(HomeRowWords.spoken(more).hasSuffix("up 1 rep from 8, done"))
        #expect(HomeRowWords.second(done(95, 8, before: nil)) == "first time")
        // A record: gold, and what it beat.
        var best = done(100, 8, before: HomeTopSet(weight: 95, reps: 8))
        best.best = true
        best.beat = "95 × 8"
        #expect(HomeRowWords.chip(best) == .best)
        #expect(HomeRowWords.second(best) == "beat 95 × 8")
    }

    @Test func whySaysHowTheLiftStands() {
        let unit = Units.current.symbol
        #expect(HomeBuild.whyWords(.up, up: "5", known: true) == "Up 5 \(unit) from last time.")
        #expect(HomeBuild.whyWords(.reps, up: "1 rep", known: true) == "Up 1 rep from last time, at the same weight.")
        #expect(HomeBuild.whyWords(.down, up: nil, known: true) == "Lighter than last time.")
        #expect(HomeBuild.whyWords(.first, up: nil, known: false) == "No earlier sets of this lift.")
        #expect(HomeBuild.whyWords(.none, up: nil, known: true) == "No weight to compare with last time.")
    }

    // MARK: The coach's line

    private func coach(_ lifts: [HomeLiftLine], warning: String? = nil, lighter: Bool = false) -> String? {
        HomeCoachWords.line(lifts, warning: warning, lighterWeek: lighter)?.words
    }

    @Test func oneLiftGoesUpByName() {
        #expect(coach([line(.up), line(.same, "Cable Fly")]) == "Bench goes up today.")
        // A rep gained is a lift that goes up.
        #expect(coach([line(.reps), line(.same, "Cable Fly")]) == "Bench goes up today.")
        #expect(coach([line(.up, "Back Squat")]) == "Back Squat goes up today.")
        // More than one of it.
        #expect(coach([line(.up, "Dips")]) == "Dips go up today.")
    }

    @Test func aNameThatDoesntFitIsCounted() {
        #expect(coach([line(.up, "Romanian Deadlift")]) == "RDL goes up today.")
        // Never "Bench Press" for another bench press on the day.
        #expect(HomeCoachWords.goesUp("Close-Grip Bench Press", among: ["Close-Grip Bench Press", "Bench Press"])
            == "1 lift goes up today.")
        #expect(HomeCoachWords.goesUp("Bench Press", among: ["Bench Press", "Close-Grip Bench Press"]) == "1 lift goes up today.")
        // OHP is written out on Home, and a volume set has no name of its own.
        for name in ["Seated OHP", "Standing OHP", "Back Squat, volume"] {
            let words = HomeCoachWords.goesUp(name, among: [name])
            #expect(!words.contains("OHP") && !words.contains("volume"), "\(words)")
        }
        // Whatever the lift, the line fits and names no weight.
        for lift in ExerciseLibrary.all {
            let words = HomeCoachWords.goesUp(lift.name, among: [lift.name])
            #expect(words.count <= HomeCoachWords.longest, "\(words)")
        }
    }

    @Test func twoOrMoreAreCounted() {
        #expect(coach([line(.up), line(.reps, "Cable Fly")]) == "2 lifts go up today.")
        // Something came down too: what goes up is still true.
        #expect(coach([line(.up), line(.down, "Cable Fly"), line(.up, "Barbell Row")]) == "2 lifts go up today.")
        #expect(coach([line(.up), line(.down, "Cable Fly")]) == "Bench goes up today.")
    }

    @Test func sameWeightsOnlyWhenEveryLiftHeld() {
        #expect(coach([line(.same), line(.same, "Cable Fly")]) == "Same weights as last time.")
        #expect(coach([line(.same), line(.sameWeight, "Cable Fly")]) == "Same weights as last time.")
        // Lifts that can't be compared don't count either way.
        #expect(coach([line(.same), line(.none, "Pull-Up")]) == "Same weights as last time.")
        #expect(coach([line(.none, "Pull-Up"), line(.none, "Plank")]) == nil)
        #expect(coach([line(.same), line(.down, "Cable Fly")]) == nil)
        #expect(coach([line(.same), line(.first, "Cable Fly")]) == nil)
        #expect(coach([]) == nil)
    }

    @Test func aLighterWeekComesBeforeWhatMoved() {
        #expect(coach([line(.down), line(.up, "Cable Fly")], lighter: true) == "Lighter week. Keep sets easy.")
        #expect(coach([line(.same)], lighter: true) == "Lighter week. Keep sets easy.")
    }

    @Test func aWarningAlwaysWins() {
        let words = "Setup changed. Check the load or skip."
        for lighter in [false, true] {
            let said = HomeCoachWords.line([line(.up), line(.same)], warning: words, lighterWeek: lighter)
            #expect(said == HomeCoachWords.Line(words: words, warns: true))
        }
        #expect(HomeCoachWords.line([line(.up)], warning: nil, lighterWeek: false)?.warns == false)
    }

    /// Two lines on the card, and no weight: the whole of it is in Why.
    @Test func aLongWarningIsCutToItsSentences() {
        #expect(HomeCoachWords.brief("You earned 190 lb last time. 15 days since this lift. Review before increasing.")
            == "15 days since this lift. Review before increasing.")
        #expect(HomeCoachWords.brief("Last setting here · 22.5 kg. Check this station before changing the load.")
            == "Check this station before changing the load.")
        #expect(HomeCoachWords.brief("2 of 3 sets logged on Dec 8, 2026. Review the target from Dec 1, 2026 before retrying. Adjust or skip as needed.")
            == "2 of 3 sets logged on Dec 8, 2026.")
        #expect(HomeCoachWords.brief("Last miss · set 3 was 4 of 5. Adjust or retry.") == "Last miss · set 3 was 4 of 5. Adjust or retry.")
        #expect(HomeCoachWords.brief("Last of 2 misses · set 1 was 4 of 5, set 2 was 4 of 5, set 3 was 3 of 5. Adjust or retry.")
            == "Last of 2 misses. Adjust or retry.")
        #expect(HomeCoachWords.brief("Keep 185 lb.") == "Check today’s load before you start.")
        for whole in ["Setup changed. Check the load or skip.",
                      "Temporary targets. No progression today.", "Repeat before increasing. Adjust or skip as needed.",
                      "Try an easy set. Go lighter or skip if needed."] {
            #expect(HomeCoachWords.brief(whole) == whole)
        }
    }

    private func asked(_ change: (inout Prescribed) -> Void) -> Prescribed {
        var p = Prescribed(slot: 0, key: "k", kind: .range, weight: 165, reps: [5, 5, 5])
        change(&p)
        return p
    }

    @Test func theEngineTellsACautionFromAReason() {
        // Reasons: the line's own four sentences speak instead.
        #expect(ProgramEngine.warning(asked { _ in }) == nil)
        #expect(ProgramEngine.warning(asked { $0.progressReason = "All targets met · 160 lb → 165 lb." }) == nil)
        #expect(ProgramEngine.warning(asked { $0.replaces = "Dips" }) == nil)
        // Cautions, as the logger words them.
        let cautions = [asked { $0.reviewLoad = true }, asked { $0.eased = true }, asked { $0.recheck = true },
                        asked { $0.contextReview = "Check this station." }, asked { $0.previousMiss = "Last miss." },
                        asked { $0.provisional = true }]
        for p in cautions { #expect(ProgramEngine.warning(p) == ProgramEngine.coachingLine(p)) }
        // The step down beside a miss names the weights, so it stays in Why.
        let missed = asked {
            $0.previousMiss = "Last miss. Adjust or retry."
            $0.progressReason = "After 2 misses, try 165 lb → 155 lb."
        }
        #expect(ProgramEngine.warning(missed) == "Last miss. Adjust or retry.")
        // A workout left part way asks for a look, though it's a reason too.
        let left = "2 of 3 sets logged on Dec 8, 2026. Review the target from Dec 1, 2026 before retrying. Adjust or skip as needed."
        #expect(ProgramEngine.warning(asked { $0.progressReason = left }) == left)
        // A machine not assigned yet would hold on any day with a cable: it
        // stays in Why, and the lift's other cautions still count.
        let loose = asked { $0.stationKit = "Cable" }
        #expect(ProgramEngine.warning(loose) == nil)
        #expect(ProgramEngine.coachingLine(loose) == "Unassigned machine. Log only.")
        #expect(ProgramEngine.warning(asked { $0.stationKit = "Cable"; $0.reviewLoad = true }) == "Setup changed. Check the load or skip.")
        // A lighter week eases every lift: that isn't a caution of its own.
        #expect(ProgramEngine.warning(asked { $0.eased = true }, lighterWeek: true) == nil)
        #expect(ProgramEngine.warning(asked { $0.eased = true; $0.reviewLoad = true }, lighterWeek: true)
            == "Setup changed. Check the load or skip.")
    }

    @Test func theCardSaysTheLineForItsDay() throws {
        let monday = at(7, 18)
        let sets = [logged("Bench Press", monday, 0, 160, 5), logged("Barbell Row", monday, 0, 150, 8)]
        let up = card(3, context(workout([try item("Bench Press", 160, reps: [6, 6]), try item("Barbell Row", 150, reps: [8])]), sets: sets))
        #expect(up.coachLead == "Bench goes up today.")
        #expect(HomeCardRules.showsCoach(up, small: false) && !HomeCardRules.showsCoach(up, small: true))
        #expect(up.why.map(\.reason) == ["Up 1 rep from last time, at the same weight.", "Same weight as last time."])
        // None where the quiet line went under the title, nor at the
        // accessibility sizes.
        #expect(!HomeCardRules.showsCoach(up, small: false, under: true))
        #expect(!HomeCardRules.showsCoach(up, small: false, large: true))
        #expect(HomeCardRules.overLifts(up, .tall, coached: true, large: false) == HomeGrid.tall.list)
        #expect(HomeCardRules.overLifts(up, .tall, coached: false, large: false) == HomeGrid.tall.lead)
        // Start stands between them there, with the rows' own space.
        #expect(HomeCardRules.overLifts(up, .tall, coached: false, large: true) == 0)
        // One line, more in larger type.
        #expect(HomeCardRules.coachLines(up, .large) == 1)
        #expect(HomeCardRules.coachLines(up, .xxLarge) == 2)
        // The other days have no line.
        #expect(!HomeCardRules.showsCoach(card(4, context(workout([try item("Bench Press", 165)]), sets: sets)), small: false))
        #expect(!HomeCardRules.showsCoach(card(3, context(workout([try item("Bench Press", 165)]), state: .rest, sets: sets)), small: false))
    }

    /// The comeback's caution keeps its place, and its rows say what the
    /// lifts were.
    @Test func aComebackKeepsItsCaution() throws {
        let bench = try #require(LiftKit.lift(named: "Bench Press"))
        let back = bench.programmed(id: bench.id, name: bench.name, sets: 2, reps: 5, today: 120, rest: 120)
        let c = context(workout([]), state: .comeback, sets: [logged("Bench Press", at(7, 18), 0, 160, 5)], back: [back])
        let m = card(3, c)
        #expect(m.coachLead == "Temporary targets. No progression today." && m.coachWarns)
        #expect(HomeCardRules.coachLines(m, .large) == 2)
        #expect(m.lifts.map { HomeRowWords.second($0) } == ["last \(Units.number(160)) × 5"])
    }

    // MARK: The quiet line

    /// Each fact once: a lighter week is in the coach's line, or beside the
    /// title where that line isn't.
    @Test func aLighterWeekIsSaidOnce() throws {
        let c = context(workout([try item("Bench Press", 140)], deload: true), state: .plan(deload: true),
                        sets: [logged("Bench Press", at(7, 18), 0, 160, 5)])
        let m = card(3, c)
        #expect(m.coachLead == HomeCoachWords.lighterWeek)
        #expect(HomeCardRules.quiet(m, small: false).hasPrefix("1 lift"))
        #expect(HomeCardRules.quiet(m, small: true).hasPrefix("Lighter week · 1 lift"))
        // Under the title, or at the largest text, there is no coach's line.
        #expect(HomeCardRules.quiet(m, small: false, under: true).hasPrefix("Lighter week · 1 lift"))
        #expect(HomeCardRules.quiet(m, small: false, under: true, large: true).hasPrefix("Lighter week · 1 lift"))
        var warned = m
        warned.coachLead = "Setup changed. Check the load or skip."
        #expect(HomeCardRules.quiet(warned, small: false).hasPrefix("Lighter week · 1 lift"))
    }

    @Test func aDayToComeHasNoDate() throws {
        let c = context(workout([try item("Bench Press", 165), try item("Barbell Row", 150)]))
        let friday = card(4, c)
        #expect(friday.homeMeta == HomeLineupWords.planMeta(lifts: 2, minutes: TrainPace.estimate(c.workout)))
        #expect(HomeCardRules.quiet(friday, small: false).hasPrefix("2 lifts"))
        #expect(!HomeCardRules.quiet(friday, small: false).contains(c.dayText(4)))
    }

    // MARK: A rest day that isn't today

    @Test func aRestDayAheadShowsWhatComesAfterIt() throws {
        let w = workout([try item("Bench Press", 165), try item("Lat Pulldown", 95), try item("Barbell Row", 150),
                         try item("Hammer Curl", 25)])
        let c = context(w, sets: [logged("Bench Press", at(7, 18), 0, 160, 5)])
        // Sunday: next Monday's, not Friday's.
        #expect(HomeBuild.next(after: 6, c)?.index == 7)
        let sunday = card(6, c)
        #expect(sunday.homeTitle == "Rest")
        let monday = c.date(7).formatted(.dateTime.weekday(.wide))
        #expect(HomeCardRules.quiet(sunday, small: false).hasPrefix("Push \(monday)"))
        #expect(sunday.lifts.map(\.name) == ["Bench Press", "Lat Pulldown", "Barbell Row"])
        #expect(sunday.lifts.allSatisfy { $0.quiet && !$0.done })
        // Nothing to press, and nothing for the title to open.
        if case .none = sunday.key {} else { Issue.record("A rest day ahead has a key") }
        #expect(sunday.opens == .nothing)
        #expect(!HomeCardRules.titleIsRed(sunday))
        // Today's rest day keeps Train anyway.
        if case .anyway = card(3, context(w, state: .rest)).key {} else { Issue.record("Today's rest day lost its key") }
    }

    /// A rest day behind you points at today's workout while it is to do,
    /// then at the program's next.
    @Test func aRestDayBehindShowsWhatIsStillToDo() throws {
        let w = workout([try item("Bench Press", 165)])
        let c = context(w)
        #expect(HomeBuild.next(after: 2, c)?.index == 3)
        #expect(HomeCardRules.quiet(card(2, c), small: false).hasPrefix("Push today"))
        let done = context(w, state: .trained(record: false), trained: [3])
        #expect(HomeBuild.next(after: 2, done)?.index == 4)
        #expect(HomeCardRules.quiet(card(2, done), small: false).hasPrefix("Push tomorrow"))
    }

    /// With no program an empty day is what it was, and before a program's
    /// first day nothing was a rest.
    @Test func daysWithNoProgramAreNotRest() {
        let c = context(workout([]), plan: nil)
        #expect(card(2, c).title == "No workout" && card(2, c).homeTitle == nil)
        #expect(card(5, c).title == "Nothing planned" && card(5, c).lifts.isEmpty)
    }

    // MARK: A missed day

    /// The app's own words with no date beside them, no rows and no key; the
    /// title opens the calendar.
    @Test func aMissedDaySaysOnlyThat() throws {
        let c = context(workout([try item("Bench Press", 165)]))
        let monday = card(0, c)
        #expect(monday.title == "Not logged" && monday.coachLead == "No workout saved this day.")
        #expect(HomeCardRules.quiet(monday, small: false).isEmpty)
        #expect(monday.lifts.isEmpty && monday.why.isEmpty && monday.opens == .calendar)
        if case .none = monday.key {} else { Issue.record("A missed day has a key") }
        #expect(!HomeCardRules.titleIsRed(monday))
        // The board's 112: the title's line, 12, the coach's line and the
        // padding.
        #expect(2 * HomeGrid.medium.pad + HomeInk.title * 40 + 12 + 20 == 112)
    }

    /// Its tile keeps its dashes when it is chosen, in white.
    @Test func aMissedDaysTileKeepsItsDashes() throws {
        let row = HomeBuild.row(context(workout([try item("Bench Press", 165)])), session: WorkoutSession())
        #expect(row[0].look == .missed)
        #expect(TrnDayStrip.edge(row[0], selected: 0) == .dashed)
        #expect(TrnDayStrip.edge(row[0], selected: 1) == .none)
        #expect(TrnDayStrip.edge(row[4], selected: 4) == .solid)
        // Today is marked by its own tile.
        #expect(TrnDayStrip.edge(row[3], selected: 3) == .none)
    }

    // MARK: The layout

    /// The week strip, a unit and a chip stop where Unbounded does.
    @Test func smallWordsStopGrowingAt16Times() {
        #expect(BruutFont.cappedSize(13, .large) == 13)
        #expect(abs(BruutFont.cappedSize(13, .xxxLarge) - 13 * 23 / 17) < 0.01)
        #expect(abs(BruutFont.cappedSize(13, .accessibility5) - 20.8) < 0.01)
    }

    @Test func theRowsStandOnTheBoardsColumns() {
        #expect(HomeGrid.names == 36)
        #expect(HomeGrid.names - HomeGrid.icon == 10)
        #expect(HomeRowChip.height == 18)
        // 393 x 852: the board's card.
        let g = HomeGrid.pick(height: 852)
        #expect([g.pad, g.lead, g.list, g.row, g.foot, g.section] == [24, 12, 8, 48, 14, 16])
        // 375 x 667.
        #expect([HomeGrid.small.pad, HomeGrid.small.row, HomeGrid.small.foot, HomeGrid.small.section] == [16, 44, 12, 12])
    }

    /// At the largest sizes a day's lifts run far past the screen, so Start
    /// stands over them; the figure is level with the name's first line.
    @Test func startStandsOverTheLiftsAtTheLargestText() throws {
        let c = context(workout([try item("Bench Press", 165)]))
        #expect(HomeCardRules.startsFirst(card(3, c), large: true))
        #expect(!HomeCardRules.startsFirst(card(3, c), large: false))
        #expect(!HomeCardRules.startsFirst(card(4, c), large: true))
        #expect(!HomeCardRules.startsFirst(HomeBuild.freeCard(), large: true))
        #expect(HomeLiftFace.iconDrop(factor: 1) == 0)
        #expect(abs(HomeLiftFace.iconDrop(factor: 53.0 / 17) - 15) < 0.2)
        #expect(HomeGrid.largeKey >= BruutButton.primaryHeight)
    }
}
#endif
