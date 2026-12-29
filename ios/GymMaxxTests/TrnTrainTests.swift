#if DEBUG
import Foundation
import SwiftUI
import Testing
@testable import GymMaxx

/// Training's rules from build 23 (mockups/app-v1 t-train.js): the key of
/// another day on the card, the words on rows, and the programs' kit
/// filter. Pure rules, checked without a screen.
@MainActor
@Suite("Train 23: another day's key, words, filters")
struct TrnTrainTests {
    private let monday = Date(timeIntervalSince1970: 1_796_947_200) // any fixed day

    private func day(_ i: Int, _ look: BruutWeekTile.Look, today: Int = 3, ahead: Int? = nil, record: Bool = false) -> HomeRowDay {
        HomeRowDay(index: i, date: monday.addingTimeInterval(Double(i) * 86_400), look: look, icon: "bench",
                   record: record, isToday: i == today, ahead: ahead, spoken: "day \(i)")
    }

    private func card(_ eyebrow: String, title: String, meta: String = "", key: HomeCardModel.Key = .none,
                      done: Bool = false) -> HomeCardModel {
        HomeCardModel(eyebrow: eyebrow, meta: meta, title: title, key: key, titleID: "t", done: done)
    }

    /// The key a day's card gets on Home, by its case's name.
    private func key(_ day: HomeRowDay, _ card: HomeCardModel, quiet: Bool = false, active: Bool = false) -> String {
        "\(HomeCardRules.keyed(card, day: day, quiet: quiet, active: active).key)"
    }

    // MARK: Keys

    @Test func otherDaysKeys() {
        let plan = card("Fri, Dec 11", title: "Pull", meta: "6 lifts · about 55 min")
        // The next program day once today is settled: train it now.
        #expect(key(day(4, .planned, ahead: 0), plan) == "trainNow")
        // Later days only lead to the program.
        #expect(key(day(5, .planned, ahead: 1), plan) == "program")
        // Nothing starts another day while a workout is under way or paused.
        #expect(key(day(4, .planned, ahead: 0), plan, active: true) == "none")
        #expect(key(day(4, .planned, ahead: 0), plan, quiet: true) == "none")
        // A past day trained: See workout. A past day missed: nothing to start.
        #expect(key(day(1, .done), card("Done · Tue", title: "Legs", key: .see, done: true)) == "see")
        #expect(key(day(1, .missed), card("Tue, Dec 8", title: "Not logged")) == "none")
        // Today's card keeps the key it came with.
        #expect(key(day(3, .rest), card("Rest", title: "Rest day", key: .anyway)) == "anyway")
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
