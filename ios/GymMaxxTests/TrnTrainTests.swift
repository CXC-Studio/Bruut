#if DEBUG
import Foundation
import SwiftUI
import Testing
@testable import GymMaxx

/// Build 23's Train tab (mockups/app-v1 t-train.js): the chosen day's line
/// and key, the short words on rows, and the programs' kit filter. Pure
/// rules, checked without a screen.
@MainActor
@Suite("Train 23: the tab's day line and key, words, filters")
struct TrnTrainTests {
    private let monday = Date(timeIntervalSince1970: 1_796_947_200) // any fixed day

    private func day(_ i: Int, _ look: BruutWeekTile.Look, today: Int = 3, ahead: Int? = nil, record: Bool = false) -> HomeRowDay {
        HomeRowDay(index: i, date: monday.addingTimeInterval(Double(i) * 86_400), look: look, icon: "bench",
                   record: record, isToday: i == today, ahead: ahead, spoken: "day \(i)")
    }

    private func card(_ eyebrow: String, title: String, meta: String = "", key: HomeCardModel.Key = .none,
                      opens: HomeCardOpen = .nothing, done: Bool = false, next: HomeCardNext? = nil) -> HomeCardModel {
        HomeCardModel(eyebrow: eyebrow, meta: meta, title: title, next: next, key: key, titleID: "t", opens: opens, done: done)
    }

    // MARK: Keys

    @Test func todaysStartIsRedAndKeepsTheWalksIdentifiers() {
        let c = card("Today · Workout 82", title: "Push", key: .start(label: "Start Push", id: "startWorkout"))
        #expect(TrnTabRules.key(day: day(3, .today), card: c, quiet: false, active: false, waves: false) == .start(id: "trainStart"))
        #expect(TrnTabRules.key(day: day(3, .today), card: c, quiet: false, active: false, waves: true) == .start(id: "waveStart"))
    }

    @Test func todaysOtherKeys() {
        #expect(TrnTabRules.key(day: day(3, .today), card: card("Live", title: "Push", key: .resume(rest: nil)),
                                quiet: false, active: true, waves: false) == .resume)
        #expect(TrnTabRules.key(day: day(3, .rest), card: card("Rest", title: "Rest day", key: .anyway),
                                quiet: false, active: false, waves: false) == .anyway)
        #expect(TrnTabRules.key(day: day(3, .done), card: card("Done · today", title: "Push", done: true),
                                quiet: false, active: false, waves: false) == .view)
        #expect(TrnTabRules.key(day: day(3, .today), card: card("Today", title: "Review"),
                                quiet: true, active: true, waves: false) == .review(active: true))
    }

    @Test func otherDaysKeys() {
        let plan = card("Fri, Dec 11", title: "Pull", meta: "6 lifts · about 55 min")
        // The next program day once today is settled: train it now.
        #expect(TrnTabRules.key(day: day(4, .planned, ahead: 0), card: plan, quiet: false, active: false, waves: false) == .trainNow)
        // Later days only lead to the program.
        #expect(TrnTabRules.key(day: day(5, .planned, ahead: 1), card: plan, quiet: false, active: false, waves: false) == .program)
        // Nothing starts another day while a workout is under way or paused.
        #expect(TrnTabRules.key(day: day(4, .planned, ahead: 0), card: plan, quiet: false, active: true, waves: false) == .none)
        #expect(TrnTabRules.key(day: day(4, .planned, ahead: 0), card: plan, quiet: true, active: false, waves: false) == .none)
        // A past day trained: View workout. A past day missed: nothing to start.
        #expect(TrnTabRules.key(day: day(1, .done), card: card("Done · Tue", title: "Legs", done: true),
                                quiet: false, active: false, waves: false) == .view)
        #expect(TrnTabRules.key(day: day(1, .missed), card: card("Tue, Dec 8", title: "Not logged"),
                                quiet: false, active: false, waves: false) == .none)
    }

    // MARK: Lines

    @Test func aDoneDaysLine() {
        let date = monday.addingTimeInterval(2 * 86_400)
        let c = card("Done · yesterday", title: "Pull", meta: "48 min · 16 sets", opens: .visit(date), done: true)
        let line = TrnTabRules.line(day: day(2, .done, record: true), card: c, today: 3, quiet: false, hasRoutine: false)
        #expect(line.second == "Done yesterday · 48 min · 16 sets")
        #expect(line.check)
        #expect(line.record)
        #expect(line.opens == .visit(date))
    }

    @Test func aRestDayPointsAtTheNextWorkout() {
        let next = HomeCardNext(eyebrow: "Next · Fri, Dec 11", name: "Pull", detail: "", icon: "pull", index: 4)
        let c = card("Thu, Dec 10 · Rest", title: "Rest day", key: .anyway, next: next)
        let line = TrnTabRules.line(day: day(3, .rest), card: c, today: 3, quiet: false, hasRoutine: false)
        #expect(line.name == "Rest day")
        #expect(line.second == "Next: Pull · Fri, Dec 11")
        #expect(line.icon == "rest")
        #expect(line.opens == .day(4))
    }

    @Test func todayAndTomorrow() {
        let today = card("Today · Workout 82", title: "Push", meta: "6 lifts · about 55 min", opens: .workout)
        let t = TrnTabRules.line(day: day(3, .today), card: today, today: 3, quiet: false, hasRoutine: false)
        #expect(t.right == "6 lifts · 55 min")
        #expect(t.opens == .preview)
        let tomorrow = card("Fri, Dec 11 · Lighter week", title: "Pull", meta: "5 lifts")
        let n = TrnTabRules.line(day: day(4, .planned, ahead: 0), card: tomorrow, today: 3, quiet: false, hasRoutine: false)
        #expect(n.second == "Tomorrow · Lighter week")
        #expect(n.opens == .preview)
        // The preview shows today's routine, not a program day: no link then.
        let r = TrnTabRules.line(day: day(4, .planned, ahead: 0), card: tomorrow, today: 3, quiet: false, hasRoutine: true)
        #expect(r.opens == .nothing)
        let later = TrnTabRules.line(day: day(6, .planned, ahead: 2), card: tomorrow, today: 3, quiet: false, hasRoutine: false)
        #expect(later.second == "Fri, Dec 11 · Lighter week")
        #expect(later.opens == .nothing)
    }

    @Test func aMissedDay() {
        let c = card("Tue, Dec 8", title: "Not logged", opens: .calendar)
        let line = TrnTabRules.line(day: day(1, .missed), card: c, today: 3, quiet: false, hasRoutine: false)
        #expect(line.second == "Missed · Tue, Dec 8")
        #expect(line.opens == .calendar)
    }

    // MARK: The lifts, as on Home

    @Test func theListsHeadSaysWhichDay() {
        let today = card("Today · Workout 82", title: "Push", meta: "6 lifts · about 55 min", opens: .workout)
        #expect(TrnTabRules.when(TrnTabRules.line(day: day(3, .today), card: today, today: 3, quiet: false, hasRoutine: false)) == "Today")
        let plan = card("Fri, Dec 11", title: "Pull", meta: "5 lifts")
        #expect(TrnTabRules.when(TrnTabRules.line(day: day(4, .planned, ahead: 0), card: plan, today: 3, quiet: false, hasRoutine: false)) == "Tomorrow")
        #expect(TrnTabRules.when(TrnTabRules.line(day: day(5, .planned, ahead: 1), card: plan, today: 3, quiet: false, hasRoutine: false)) == "Fri, Dec 11")
        // A lighter week is worth more than the date the strip already shows.
        let lighter = card("Fri, Dec 11 · Lighter week", title: "Pull", meta: "5 lifts")
        #expect(TrnTabRules.when(TrnTabRules.line(day: day(5, .planned, ahead: 1), card: lighter, today: 3, quiet: false, hasRoutine: false)) == "Lighter week")
        let done = card("Done · yesterday", title: "Pull", meta: "48 min · 16 sets", opens: .visit(monday), done: true)
        #expect(TrnTabRules.when(TrnTabRules.line(day: day(2, .done), card: done, today: 3, quiet: false, hasRoutine: false)) == "Done yesterday")
        let live = card("Live · started 7:40 AM", title: "Push", meta: "6 lifts · 4 min in", key: .resume(rest: nil), opens: .logger)
        #expect(TrnTabRules.when(TrnTabRules.line(day: day(3, .today), card: live, today: 3, quiet: false, hasRoutine: false)) == "Live")
    }

    @Test func bothCardsListSixLiftsAndThreeOnTheSmallPhone() {
        #expect(HomeLiftList.limit(small: false, keyed: true) == 6)
        #expect(HomeLiftList.limit(small: false, keyed: false) == 6)
        #expect(HomeLiftList.limit(small: true, keyed: true) == 3)
        #expect(HomeLiftList.limit(small: true, keyed: false) == 6)
    }

    // MARK: The foot of a page

    @Test func pagesEndClearOfTheNavOnlyWhereItFloats() {
        // The pill, its lift and the gap; with the workout bar on top of them.
        #expect(BottomNav.room(workout: false) == BottomNav.height + BottomNav.lift + HomeLook.navGap)
        #expect(BottomNav.room(workout: true) == BottomNav.room(workout: false) + BottomNav.accessory + BottomNav.accessoryGap)
        #expect(HomeLook.navGap >= 16 && HomeLook.navGap <= 24)
        #expect(NavClearance.foot(navRoom: BottomNav.room(workout: false), rest: 40) == BottomNav.room(workout: false))
        // No nav (the profile, the logger, a sheet): the page's own foot, no dead gap.
        #expect(NavClearance.foot(navRoom: 0, rest: 24) == 24)
    }

    // MARK: Words

    @Test func rowWords() {
        #expect(TrnWords.lifts(1) == "1 lift")
        #expect(TrnWords.lifts(6) == "6 lifts")
        #expect(TrnTabRules.short("6 lifts · about 55 min") == "6 lifts · 55 min")
    }

    @Test func ruleWords() {
        #expect(TrnWords.rule(ProgressionSetup(low: 8, high: 12)) == "build to 12, then next step")
        #expect(TrnWords.rule(ProgressionSetup(low: 8, high: 12, addWeight: 5, unit: .lb)) == "build to 12, then +5 lb")
        #expect(TrnWords.rule(ProgressionSetup(low: 5, high: 5, addWeight: 2.5, unit: .kg)) == "+2.5 kg when all sets land")
        #expect(TrnWords.rule(ProgressionSetup(low: 8, high: 12), paused: true) == "held")
        #expect(TrnWords.rule(nil as RepStyle?) == nil)
    }

    // MARK: Programs and the library

    @Test func programsKitFilter() {
        for p in TrainingProgram.all {
            #expect(ProgramsView.fitsKit(p, 0))
            if p.needs == .anyKit { #expect(ProgramsView.fitsKit(p, 1) && ProgramsView.fitsKit(p, 2) && ProgramsView.fitsKit(p, 3)) }
            if p.needs == .barbell { #expect(ProgramsView.fitsKit(p, 1) && !ProgramsView.fitsKit(p, 2) && !ProgramsView.fitsKit(p, 3)) }
            if p.needs == .dumbbells { #expect(!ProgramsView.fitsKit(p, 1) && ProgramsView.fitsKit(p, 2) && !ProgramsView.fitsKit(p, 3)) }
            #expect(ProgramsView.icon(p) != "generic", "\(p.id) has no figure")
        }
    }

    @Test func programDaysWords() {
        for p in TrainingProgram.all {
            let words = ProgramDetailView.daysWords(p)
            #expect(words.hasSuffix("days"))
            #expect(words.contains("\(p.days.lowerBound)"))
        }
    }

    // MARK: Moments

    @Test func theWeekFillPlaysOncePerCompletedWeek() {
        let week = monday
        let stamp = week.timeIntervalSince1970
        #expect(TrnWeekFill.due(planned: 4, done: 4, todayDone: true, weekStart: week, played: 0))
        #expect(!TrnWeekFill.due(planned: 4, done: 4, todayDone: true, weekStart: week, played: stamp))
        #expect(!TrnWeekFill.due(planned: 4, done: 3, todayDone: true, weekStart: week, played: 0))
        #expect(!TrnWeekFill.due(planned: 4, done: 4, todayDone: false, weekStart: week, played: 0))
        #expect(!TrnWeekFill.due(planned: 0, done: 2, todayDone: true, weekStart: week, played: 0))
    }

    @Test func theCountRollsOnFromOneBack() {
        // The tab's note before the roll: one workout fewer, never below zero.
        #expect(TrnTabModel.doneWords(done: 4 - 1, planned: 4) == "3 of 4 done")
        #expect(TrnTabModel.doneWords(done: 0 - 1, planned: 4) == "0 of 4 done")
        #expect(TrnTabModel.doneWords(done: 7, planned: 4) == "4 of 4 done")
        #expect(TrnTabModel.doneWords(done: 2, planned: 0) == "2 done")
    }

    @Test func thePenOnlyMarksALoadedLiftThatChanged() {
        #expect(TrnPenChange.change(new: 190, last: 185, equipment: .barbell) == 5)
        #expect(TrnPenChange.change(new: 180, last: 185, equipment: .barbell) == -5)
        #expect(TrnPenChange.change(new: 185, last: 185, equipment: .barbell) == nil)
        #expect(TrnPenChange.change(new: 185, last: nil, equipment: .barbell) == nil)
        #expect(TrnPenChange.change(new: 25, last: 20, equipment: .bodyweight) == nil)
        #expect(TrnPenChange.words(5).hasPrefix("+"))
        #expect(TrnPenChange.words(-5).hasPrefix("\u{2212}"))
        #expect(TrnPenChange.words(5).hasSuffix(Units.current.symbol))
    }

    @Test func thePenSignatureChangesWithTheWeights() {
        let a = [0: TrnPenChange(old: 185, new: 190, order: 0)]
        let b = [0: TrnPenChange(old: 190, new: 195, order: 0)]
        #expect(TrnPenChange.signature(a) != TrnPenChange.signature(b))
        #expect(TrnPenChange.signature([:]).isEmpty)
        // Nothing changed: the pen never takes a turn.
        #expect(!TrnPenChange.takeTurn(routine: "test-routine", signature: ""))
    }

    // MARK: Icons

    @Test func everyLibraryLiftHasItsOwnDrawing() {
        for e in ExerciseLibrary.all {
            if let named = BruutIconData.names[e.name] {
                #expect(BruutIconData.drawings[named] != nil, "\(e.name) names \(named), which is not drawn")
            }
            #expect(BruutIconData.drawings[BruutIcons.key(lift: e.name)] != nil, "\(e.name)")
        }
    }

    @Test func theThirteenNewIconsAreUsed() {
        let used = Set(ExerciseLibrary.all.map { BruutIcons.key(lift: $0.name) })
        for key in ["bw_squat", "bw_bridge", "bw_1leg_bridge", "bw_plank", "bw_incline_pushup", "bw_decline_pushup",
                    "bw_pike_pushup", "band_row", "band_pulldown", "band_press", "band_curl", "band_lateral",
                    "band_pull_apart"] {
            #expect(used.contains(key), "\(key) has no lift")
        }
        // A body-weight lift never draws the barbell hip thrust.
        #expect(BruutIcons.key(lift: "Couch Hip Thrust") == "bw_bridge")
    }

    @Test func everyLibraryMuscleHasAChip() {
        let chipped = ExerciseLibraryView.chips.reduce(into: Set<String>()) { $0.formUnion($1.muscles) }
        for e in ExerciseLibrary.all where !e.muscle.isEmpty {
            #expect(chipped.contains(e.muscle), "\(e.name): \(e.muscle) has no chip")
        }
    }
}
#endif
