#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Bruut's sentences (`Voice`) and the workout's time estimate
/// (`WorkoutEstimate`): one, many and none for each, and never an
/// exclamation mark.
@MainActor
@Suite("Voice: sentences and the time estimate")
struct VoiceTests {

    // MARK: Numbers

    @Test func countsSayOneAndMany() {
        let one: String = Voice.count(1, "set", "sets")
        let many: String = Voice.count(19, "set", "sets")
        let none: String = Voice.count(0, "set", "sets")
        #expect(one == "1 set")
        #expect(many == "19 sets")
        #expect(none == "0 sets")
    }

    @Test func smallNumbersAreSpelledAtTheStart() {
        let words: [String] = [0, 1, 2, 10, 11].map { Voice.spelled($0) }
        #expect(words == ["No", "One", "Two", "Ten", "11"])
    }

    @Test func groupingIsTheSameOnEveryPhone() {
        let values: [String] = [0, 999, 1_000, 41_250, 1_234_567, -1_500].map { Voice.grouped($0) }
        #expect(values == ["0", "999", "1,000", "41,250", "1,234,567", "−1,500"])
    }

    @Test func aboutOnlyWithAnEstimate() {
        let none: String? = Voice.about(nil)
        let zero: String? = Voice.about(0)
        let some: String? = Voice.about(48)
        #expect(none == nil)
        #expect(zero == nil)
        #expect(some == "About 48 min")
    }

    // MARK: The week

    @Test func trainsHeroLineDoesTheMaths() {
        let half: String = Voice.week(done: 2, target: 4)
        let one: String = Voice.week(done: 3, target: 4)
        let none: String = Voice.week(done: 0, target: 4)
        let done: String = Voice.week(done: 4, target: 4)
        let over: String = Voice.week(done: 5, target: 4)
        let nothing: String = Voice.week(done: 0, target: 0)
        #expect(half == "2 done this week. 2 to go.")
        #expect(one == "3 done this week. 1 to go.")
        #expect(none == "None done this week. 4 to go.")
        #expect(done == "Week done.")
        #expect(over == "Week done.")
        #expect(nothing == "Nothing planned this week.")
    }

    @Test func verdictsAreTwoWords() {
        let twoShort: String = Voice.weekVerdict(done: 2, target: 4, records: 0)
        let oneShort: String = Voice.weekVerdict(done: 3, target: 4, records: 0)
        let shortWithRecords: String = Voice.weekVerdict(done: 2, target: 4, records: 3)
        let done: String = Voice.weekVerdict(done: 4, target: 4, records: 0)
        let record: String = Voice.weekVerdict(done: 4, target: 4, records: 2)
        let nothing: String = Voice.weekVerdict(done: 0, target: 0, records: 0)
        #expect(twoShort == "Two short.")
        #expect(oneShort == "One short.")
        #expect(shortWithRecords == "Two short.")
        #expect(done == "Week done.")
        #expect(record == "Record week.")
        #expect(nothing == "Nothing planned.")
        let word: String = Voice.weekWord(done: 2, target: 4, records: 0)
        #expect(word == "Two short")
    }

    @Test func whatsLeftBySunday() {
        let lines: [String] = [0, 1, 3].map { Voice.bySunday(left: $0) }
        #expect(lines == ["Week done.", "One more by Sunday.", "Three more by Sunday."])
    }

    @Test func streakSaysNoneOneAndMany() {
        let lines: [String] = [0, 1, 6].map { Voice.streak($0) }
        #expect(lines == ["No streak yet", "1-week streak", "6-week streak"])
    }

    @Test func volumeUpDownAndLevel() {
        let lines: [String] = [12, -5, 0].map { Voice.volume(change: $0) }
        #expect(lines == ["Volume up 12% on last week.", "Volume down 5% on last week.", "Volume level with last week."])
    }

    // MARK: Today

    @Test func thePlanInOneSentence() {
        let full: String = Voice.plan(lifts: 6, sets: 19, first: "Bench Press")
        let single: String = Voice.plan(lifts: 1, sets: 1, first: nil)
        let unnamed: String = Voice.plan(lifts: 2, sets: 6, first: "")
        let empty: String = Voice.plan(lifts: 0, sets: 0, first: nil)
        #expect(full == "6 lifts, 19 sets. Bench Press first.")
        #expect(single == "1 lift, 1 set.")
        #expect(unnamed == "2 lifts, 6 sets.")
        #expect(empty == "Empty workout. Add lifts as you go.")
    }

    @Test func underWaySaysWhereYouAre() {
        let middle: String = Voice.underWay(done: 8, total: 19, now: "Incline DB Press")
        let start: String = Voice.underWay(done: 0, total: 19, now: "Bench Press")
        let quiet: String = Voice.underWay(done: 1, total: 4, now: nil)
        let all: String = Voice.underWay(done: 19, total: 19, now: "Bench Press")
        let one: String = Voice.underWay(done: 1, total: 1, now: nil)
        let empty: String = Voice.underWay(done: 0, total: 0, now: nil)
        #expect(middle == "8 of 19 sets done. Incline DB Press now.")
        #expect(start == "Nothing logged yet. Bench Press now.")
        #expect(quiet == "1 of 4 sets done.")
        #expect(all == "All 19 sets done. Finish when you're ready.")
        #expect(one == "Set done. Finish when you're ready.")
        #expect(empty == "Empty workout. Add lifts as you go.")
    }

    @Test func aSavedDayListsOnlyTheNumbersThereAre() {
        let full: String = Voice.trained(name: "Push Day", minutes: 62, sets: 18, volume: 41_250)
        let bare: String = Voice.trained(name: "", minutes: nil, sets: 0, volume: 0)
        let one: String = Voice.trained(name: "Legs", minutes: 0, sets: 1, volume: 0)
        #expect(full == "Push Day saved. 62 min, 18 sets, 41,250 lb.")
        #expect(bare == "Workout saved.")
        #expect(one == "Legs saved. 1 set.")
    }

    @Test func recordsNameTheFirstAndCountTheRest() {
        let none: String = Voice.records([])
        let one: String = Voice.records(["Bench Press"])
        let three: String = Voice.records(["Bench Press", "Back Squat", "Row"])
        #expect(none == "No records today.")
        #expect(one == "Bench Press beat its best.")
        #expect(three == "Bench Press and 2 more beat their best.")
    }

    @Test func restSaysWhyInWholeOrTenthHours() {
        let tenths: String = Voice.rest(readiness: 41, sleep: 5.2)
        let whole: String = Voice.rest(readiness: 38, sleep: 6.04)
        #expect(tenths == "Readiness 41 after 5.2 h of sleep. Rest, and the streak is safe.")
        #expect(whole == "Readiness 38 after 6 h of sleep. Rest, and the streak is safe.")
    }

    // MARK: Scope

    @Test func confirmationsSayWhatTheyTouch() {
        let named: String = Voice.justToday(plan: "Push Day")
        let unnamed: String = Voice.justToday(plan: " ")
        #expect(named == "Just for today. Push Day stays as it is.")
        #expect(unnamed == "Just for today. Your plan stays as it is.")
    }

    @Test func theComebackCountsItsLifts() {
        let three: String = Voice.comeback(lifts: 3, plan: "Push Day")
        let one: String = Voice.comeback(lifts: 1, plan: "Push Day")
        let none: String = Voice.comeback(lifts: 0, plan: "")
        #expect(three == "Three lifts at 90% of last time. Just for today. Push Day stays as it is.")
        #expect(one == "One lift at 90% of last time. Just for today. Push Day stays as it is.")
        #expect(none == "Start light and get the rhythm back. Just for today. Your plan stays as it is.")
    }

    @Test func programsSayWhenTheyStartAndWhatStays() {
        let fresh: String = Voice.programStart(current: "")
        let swap: String = Voice.programStart(current: "5/3/1")
        let leave: String = Voice.programLeave(current: "Training Max Waves")
        let leaveNone: String = Voice.programLeave(current: "")
        #expect(fresh == "From your next workout. Your log stays as it is.")
        #expect(swap == "Replaces 5/3/1 from your next workout. Your log stays as it is.")
        #expect(leave == "Your own plan from the next workout. Training Max Waves keeps its maxes.")
        #expect(leaveNone == "Your own plan from the next workout. The program keeps its maxes.")
    }

    @Test func aShortSessionIsJustSaved() {
        let two: String = Voice.short(sets: 2, minutes: "6")
        let one: String = Voice.short(sets: 1, minutes: "<1")
        #expect(two == "2 sets, 6 min. Saved to your log.")
        #expect(one == "1 set, <1 min. Saved to your log.")
    }

    /// Dry means no exclamation marks, anywhere, in any case.
    @Test func noSentenceShouts() {
        var lines: [String] = []
        for (done, target) in [(0, 0), (0, 4), (2, 4), (4, 4), (5, 4)] {
            lines.append(Voice.week(done: done, target: target))
            lines.append(Voice.weekVerdict(done: done, target: target, records: 0))
            lines.append(Voice.weekVerdict(done: done, target: target, records: 1))
        }
        for n in [0, 1, 2, 12] {
            lines.append(Voice.bySunday(left: n))
            lines.append(Voice.plan(lifts: n, sets: n * 3, first: "Bench Press"))
            lines.append(Voice.underWay(done: n, total: 4, now: "Row"))
            lines.append(Voice.comeback(lifts: n, plan: "Legs"))
            lines.append(Voice.volume(change: n - 1))
            lines.append(Voice.short(sets: n, minutes: "\(n)"))
        }
        lines.append(Voice.trained(name: "Push Day", minutes: 1, sets: 1, volume: 1))
        lines.append(Voice.records(["A", "B"]))
        lines.append(Voice.rest(readiness: 30, sleep: 4))
        lines.append(Voice.programStart(current: "X"))
        lines.append(Voice.programResume(status: nil, current: ""))
        lines.append(Voice.programResume(status: "Wave 2 · week 3 of 4", current: "X"))
        lines.append(Voice.programRestart)
        let shouting: [String] = lines.filter { $0.contains("!") }
        #expect(shouting.isEmpty)
        let unfinished: [String] = lines.filter { !$0.hasSuffix(".") }
        #expect(unfinished.isEmpty)
    }

    // MARK: Estimate

    @Test func noSetsNoEstimate() {
        let empty: Int? = WorkoutEstimate.minutes([], minutesPerSet: 2.5)
        let zero: Int? = WorkoutEstimate.minutes([WorkoutEstimate.Block(sets: 0, rest: 90)], minutesPerSet: nil)
        #expect(empty == nil)
        #expect(zero == nil)
    }

    /// Your measured pace wins: 19 sets at 2.5 min is 47.5, about 48.
    @Test func yourPaceWins() {
        let blocks: [WorkoutEstimate.Block] = [WorkoutEstimate.Block(sets: 10, rest: 150),
                                               WorkoutEstimate.Block(sets: 9, rest: 60)]
        let minutes: Int? = WorkoutEstimate.minutes(blocks, minutesPerSet: 2.5)
        #expect(minutes == 48)
    }

    /// Without history: 40 s of work plus the lift's rest per set, and no
    /// rest after the last set. 3 × 160 + 3 × 130 − 90 = 780 s = 13 min.
    @Test func withoutHistoryItsWorkPlusRest() {
        let blocks: [WorkoutEstimate.Block] = [WorkoutEstimate.Block(sets: 3, rest: 120),
                                               WorkoutEstimate.Block(sets: 3, rest: 90)]
        let minutes: Int? = WorkoutEstimate.minutes(blocks, minutesPerSet: nil)
        #expect(minutes == 13)
        // A pace of zero isn't a pace.
        let zeroPace: Int? = WorkoutEstimate.minutes(blocks, minutesPerSet: 0)
        #expect(zeroPace == 13)
    }

    /// A typical push day: 4 × 150 s, 3 × 120, 2 lifts of 3 × 90, 2 of 3 × 60:
    /// 760 + 480 + 780 + 600 − 60 = 2,560 s, about 43 min.
    @Test func aPushDayFromItsRests() {
        let blocks: [WorkoutEstimate.Block] = [
            WorkoutEstimate.Block(sets: 4, rest: 150), WorkoutEstimate.Block(sets: 3, rest: 120),
            WorkoutEstimate.Block(sets: 3, rest: 90), WorkoutEstimate.Block(sets: 3, rest: 90),
            WorkoutEstimate.Block(sets: 3, rest: 60), WorkoutEstimate.Block(sets: 3, rest: 60),
        ]
        let minutes: Int? = WorkoutEstimate.minutes(blocks, minutesPerSet: nil)
        #expect(minutes == 43)
    }

    @Test func oneSetIsAtLeastAMinute() {
        let minutes: Int? = WorkoutEstimate.minutes([WorkoutEstimate.Block(sets: 1, rest: 150)], minutesPerSet: nil)
        #expect(minutes == 1)
    }
}

/// The state wash is the one wash in the app: faint, and only behind
/// Home's Today hero. The 58 pt state word is Home's alone too.
@MainActor
@Suite("Home's state wash and state word stay where they belong")
struct StateWashTests {
    @Test func theWashNeverPassesTwelvePercent() {
        let kinds: [StateKind] = [.open, .trained, .record, .rest, .deload, .neutral, .caution]
        let strengths: [Double] = kinds.map { StateWash.strength($0) }
        let over: [Double] = strengths.filter { ($0 <= 0) || ($0 > 0.12) }
        #expect(over.isEmpty)
    }

    /// The app's sources that use a name, outside the design system.
    private static func files(using name: String) -> [String] {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("GymMaxx")
        var out: [String] = []
        for folder in ["Features", "Components", "App"] {
            let dir = root.appendingPathComponent(folder)
            guard let walker = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: nil) else { continue }
            for case let url as URL in walker where url.pathExtension == "swift" {
                guard let text = try? String(contentsOf: url, encoding: .utf8) else { continue }
                let code = text.components(separatedBy: "\n").filter {
                    !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//")
                }
                if code.contains(where: { $0.contains(name) }) { out.append(url.lastPathComponent) }
            }
        }
        return out.sorted()
    }

    @Test func onlyTheTodayHeroUsesTheWashAndTheStateWord() {
        let wash: [String] = Self.files(using: "StateWash(")
        let word: [String] = Self.files(using: ".displayState")
        #expect(wash == ["HomeBoards.swift"])
        #expect(word == ["HomeBoards.swift"])
    }
}
#endif
