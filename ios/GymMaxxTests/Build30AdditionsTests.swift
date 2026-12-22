#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Build 30: the screen stays on in the logger, only while a workout is
/// open there.
@MainActor
@Suite("Build 30: the screen stays on")
struct Build30ScreenAwakeTests {
    @Test func aLiveWorkoutInTheLoggerKeepsTheScreenOn() {
        #expect(ScreenAwake.holds(setting: true, live: true, shown: true, background: false))
    }

    @Test func theSwitchTurnsItOff() {
        #expect(!ScreenAwake.holds(setting: false, live: true, shown: true, background: false))
    }

    @Test func itEndsWithTheWorkoutTheLoggerOrTheApp() {
        // Finished or discarded.
        #expect(!ScreenAwake.holds(setting: true, live: false, shown: true, background: false))
        // Minimised.
        #expect(!ScreenAwake.holds(setting: true, live: true, shown: false, background: false))
        // Another app is in front.
        #expect(!ScreenAwake.holds(setting: true, live: true, shown: true, background: true))
    }
}

/// Build 30: a tap on the tick straight after the pad logged that row.
@MainActor
@Suite("Build 30: the pad's log and the tick")
struct Build30PadLogGuardTests {
    @Test func aTapStraightAfterIsIgnored() {
        let log = PadLog(row: "row-bench-0", at: 100)
        #expect(log.ignoresUntick(of: "row-bench-0", now: 100))
        #expect(log.ignoresUntick(of: "row-bench-0", now: 100.4))
        #expect(log.ignoresUntick(of: "row-bench-0", now: 100.75))
    }

    @Test func aLaterTapUnticks() {
        let log = PadLog(row: "row-bench-0", at: 100)
        #expect(!log.ignoresUntick(of: "row-bench-0", now: 100.85))
        #expect(!log.ignoresUntick(of: "row-bench-0", now: 160))
    }

    @Test func otherRowsAreNotHeld() {
        let log = PadLog(row: "row-bench-1", at: 100)
        #expect(!log.ignoresUntick(of: "row-bench-0", now: 100.1))
        #expect(!log.ignoresUntick(of: "row-fly-1", now: 100.1))
        #expect(!log.ignoresUntick(of: "warmrow-bench-1", now: 100.1))
    }

    @Test func aTimeBeforeTheLogHoldsNothing() {
        let log = PadLog(row: "row-bench-0", at: 100)
        #expect(!log.ignoresUntick(of: "row-bench-0", now: 99))
    }
}

/// Build 30: what Swap offers first.
@MainActor
@Suite("Build 30: swap suggestions")
struct Build30SwapTests {
    private func names(_ lift: String, kit: ProgramKit = .gym, without taken: [String] = []) -> [String] {
        ExerciseLibrary.alternatives(to: lift, kit: kit, without: taken).map(\.name)
    }

    @Test func aBenchPressIsOfferedOneOfEachKit() {
        #expect(names("Bench Press") == ["DB Bench Press", "Machine Chest Press", "Weighted Push-Up", "Push-Up"])
    }

    @Test func aTakenMachineIsOfferedOtherKit() {
        #expect(names("Leg Press") == ["Goblet Squat", "KB Goblet Squat", "Back Squat", "Bodyweight Squat"])
        #expect(names("Lat Pulldown").first == "Weighted Pull-Up")
    }

    @Test func everySuggestionIsTheSameMovementOnOtherKit() {
        for e in ExerciseLibrary.all {
            let list = ExerciseLibrary.alternatives(to: e.name)
            #expect(list.count <= 4)
            #expect(Set(list.map(\.id)).count == list.count)
            for other in list {
                #expect(other.pattern == e.pattern, "\(other.name) for \(e.name)")
                #expect(other.equipment != e.equipment, "\(other.name) for \(e.name)")
            }
        }
    }

    @Test func aForearmCurlIsNotSwappedForABicepsOne() {
        #expect(names("DB Wrist Curl").isEmpty)
        for name in names("Barbell Curl") { #expect(ExerciseLibrary.named(name)?.muscle == "Biceps") }
    }

    @Test func liftsAlreadyInTheWorkoutAreLeftOut() {
        let list = names("Bench Press", without: ["Bench Press", "db bench press"])
        #expect(list.count == 4)
        #expect(!list.contains("DB Bench Press"))
    }

    @Test func onlyKitTheLifterHasIsOffered() {
        // Dumbbells and a bench: no machine, no bar.
        let home = ProgramKit.dumbbellsAndBench
        let list = ExerciseLibrary.alternatives(to: "Machine Chest Press", kit: home)
        #expect(list.first?.name == "DB Bench Press")
        for e in list { #expect(home.allows(e), "\(e.name)") }
        // No bench either: the bench lifts go.
        #expect(!names("Machine Chest Press", kit: .dumbbellsOnly).contains("DB Bench Press"))
    }

    @Test func aLiftNobodyKnowsHasNone() {
        #expect(names("Moon Walk").isEmpty)
    }
}

/// Build 30: search by the names lifters use.
@MainActor
@Suite("Build 30: exercise search")
struct Build30SearchTests {
    private func found(_ query: String) -> [String] {
        ExerciseSearch.results(query, in: ExerciseLibrary.all).map(\.name)
    }

    @Test func anEmptySearchIsTheWholeListInOrder() {
        let all = ExerciseLibrary.all.map(\.name)
        #expect(found("") == all)
        #expect(found("   ") == all)
        #expect(found(" - ") == all)
    }

    @Test func everyLiftIsFirstForItsOwnName() {
        for e in ExerciseLibrary.all {
            #expect(found(e.name).first == e.name, "\(e.name)")
            #expect(found(e.name.uppercased()).first == e.name, "\(e.name)")
            // No punctuation, then no spaces at all.
            let words = e.name.replacingOccurrences(of: "'", with: "").replacingOccurrences(of: "-", with: " ")
            #expect(found(words).first == e.name, "\(words)")
            #expect(found(words.replacingOccurrences(of: " ", with: "")).contains(e.name), "\(words)")
        }
    }

    @Test func everyLiftIsFoundWithItsWordsBackwards() {
        for e in ExerciseLibrary.all {
            let words = e.name.split { $0 == " " || $0 == "-" }.reversed().joined(separator: " ")
            #expect(found(words).contains(e.name), "\(words)")
        }
    }

    @Test func everyLiftStaysFoundWhileItsNameIsTyped() {
        for e in ExerciseLibrary.all {
            for n in 1...e.name.count {
                let typed = String(e.name.prefix(n))
                #expect(found(typed).contains(e.name), "\(typed)")
            }
        }
    }

    @Test func shortWordsWorkBothWays() {
        #expect(found("dumbbell curl").first == "DB Curl")
        #expect(found("db curl").first == "DB Curl")
        #expect(found("bb row").first == "Barbell Row")
        #expect(found("kb swing").first == "Kettlebell Swing")
        #expect(found("kettlebell row").first == "KB Row")
        #expect(found("BW squat").first == "Bodyweight Squat")
        #expect(found("body weight squat").contains("Bodyweight Squat"))
        #expect(found("dumbbell rdl").first == "DB Romanian Deadlift")
        #expect(found("single leg romanian deadlift").first == "Single-Leg DB RDL")
        #expect(found("one arm db row").first == "Single-Arm DB Row")
        #expect(found("BSS").first == "Bulgarian Split Squat")
        #expect(found("tgu").first == "Turkish Get-Up")
        #expect(found("cgbp").first == "Close-Grip Bench")
    }

    @Test func rdlFindsEveryRomanianDeadlift() {
        #expect(found("RDL") == ["Romanian Deadlift", "DB Romanian Deadlift", "Single-Leg DB RDL"])
        #expect(found("romanian deadlift") == found("rdl"))
    }

    @Test func overheadPressFindsTheOHPs() {
        for query in ["overhead press", "OHP", "press overhead"] {
            let list = found(query)
            #expect(list.contains("Standing OHP"), "\(query)")
            #expect(list.contains("Seated OHP"), "\(query)")
            #expect(list.contains("KB Overhead Press"), "\(query)")
            #expect(!list.contains("Overhead Cable Extension"), "\(query)")
        }
    }

    @Test func otherNamesFindTheLift() {
        let names = ["skullcrusher": "EZ-Bar Skull Crusher", "skull crushers": "EZ-Bar Skull Crusher",
                     "lying triceps extension": "EZ-Bar Skull Crusher", "military press": "Standing OHP",
                     "hex bar deadlift": "Trap Bar Deadlift", "hamstring curl": "Seated Leg Curl",
                     "bent over barbell row": "Barbell Row", "farmers walk": "Farmer's Carry",
                     "press ups": "Push-Up", "cable crossover": "Cable Fly", "side raises": "Lateral Raise",
                     "reverse flyes": "Rear Delt Fly", "air squat": "Bodyweight Squat", "pec flies": "Pec Deck",
                     "barbell squat": "Back Squat", "barbell bench press": "Bench Press",
                     "shoulder press": "Seated DB Press", "pulldown": "Lat Pulldown", "pull downs": "Lat Pulldown",
                     "tricep push down": "Tricep Pushdown", "calves raise": "Calf Raise",
                     "romanian dead lift": "Romanian Deadlift", "dbcurl": "DB Curl", "pull d": "Lat Pulldown"]
        for (query, name) in names { #expect(found(query).contains(name), "\(query)") }
    }

    @Test func aChinUpIsNotAPullUp() {
        #expect(found("chin up") == ["Chin-Up"])
        #expect(!found("pull up").contains("Chin-Up"))
        #expect(found("pullups").first == "Pull-Up")
    }

    @Test func otherNamesAreRealAndTheLiftsExist() {
        let ids = Set(ExerciseLibrary.all.map(\.id))
        for (id, others) in ExerciseNames.others {
            #expect(ids.contains(id), "\(id)")
            guard let e = ExerciseLibrary.all.first(where: { $0.id == id }) else { continue }
            for other in others { #expect(found(other).contains(e.name), "\(other)") }
        }
    }

    @Test func theLiftsOwnNameComesBeforeAnotherName() throws {
        // "Machine Shoulder Press" has both words; Standing OHP is only
        // called that; the pike push-up is a push for the shoulders.
        let list = found("shoulder press")
        #expect(list.first == "Machine Shoulder Press")
        let standing = try #require(list.firstIndex(of: "Standing OHP"))
        let arnold = try #require(list.firstIndex(of: "Arnold Press"))
        #expect(standing < arnold)
        // Exact, then what starts with it, then the rest.
        #expect(found("bench press").prefix(3) == ["Bench Press", "Incline Bench Press", "DB Bench Press"])
        #expect(found("deadlift").first == "Deadlift")
        let lat = found("lat")
        #expect(lat.first == "Lat Pulldown")
        #expect(lat.contains("Lateral Raise"))
    }

    @Test func aMuscleStillFindsItsLifts() {
        for muscle in ["chest", "glutes", "quads", "triceps", "grip"] {
            let want = Set(ExerciseLibrary.all.filter { $0.muscle.lowercased() == muscle }.map(\.name))
            #expect(want.isSubset(of: Set(found(muscle))), "\(muscle)")
        }
        #expect(found("abs").contains("Plank"))
    }

    @Test func whatTheOldSearchFoundIsStillFound() {
        for query in ["own", "ress", "bar", "ell", "up", "-up", "ps", "b", "ez-", "farmer's"] {
            let old = ExerciseLibrary.all.filter {
                $0.name.lowercased().contains(query) || $0.muscle.lowercased().contains(query)
            }.map(\.name)
            #expect(Set(old).isSubset(of: Set(found(query))), "\(query)")
        }
    }

    @Test func nonsenseFindsNothing() {
        #expect(found("zercher quux").isEmpty)
        #expect(found("curl zz").isEmpty)
        #expect(found("leg lift").isEmpty)
    }

    @Test func yourOwnLiftsAreSearchedTheSameWay() {
        let mine = CustomExercise(id: "custom-1", name: "DB Pr\u{E9}acher Curls", kit: Equipment.dumbbell.rawValue,
                                  primary: [Muscle.biceps.rawValue]).exercise
        let list = ExerciseLibrary.all + [mine]
        for query in ["dumbbell preacher curl", "PREACHER", "curl preacher db", "db pr\u{E9}acher curls"] {
            #expect(ExerciseSearch.results(query, in: list).contains { $0.id == mine.id }, "\(query)")
        }
        #expect(ExerciseSearch.results("dumbbell preacher curl", in: list).first?.id == mine.id)
        #expect(ExerciseSearch.results("", in: list).last?.id == mine.id)
    }
}
#endif
