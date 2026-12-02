#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// The saved sets survive a reload, a bad byte, an older shape and a
/// double finish. Every test uses a UserDefaults suite of its own.
@MainActor
@Suite("Lift history storage", .serialized)
struct LiftHistoryStorageTests {
    @Test func savedSetsReadBackAfterAReload() throws {
        try withLiftHistory { d in
            LiftHistory.add([logged("Bench Press", TestDay.one, 0, 225, 5), logged("Bench Press", TestDay.one, 1, 225, 4)])
            // Setting the store again drops the cache: what follows is read from the saved bytes.
            LiftHistory.defaults = d
            let sets = LiftHistory.sets(for: "bench press")
            #expect(sets.count == 2)
            #expect(sets.map(\.weight) == [225, 225])
            #expect(sets.map(\.reps) == [5, 4])

            // Saved with the version marker.
            let raw = try #require(d.data(forKey: LiftHistory.key))
            let object = try JSONSerialization.jsonObject(with: raw)
            let json = try #require(object as? [String: Any])
            #expect(json["version"] as? Int == LiftHistory.version)
            #expect((json["items"] as? [Any])?.count == 2)
        }
    }

    @Test func aCorruptByteIsKeptAndNeverWrittenOver() throws {
        try withLiftHistory { d in
            LiftHistory.add([logged("Bench Press", TestDay.one, 0, 225, 5)])
            var bytes = try #require(d.data(forKey: LiftHistory.key))
            // The closing brace becomes a stray character: no longer JSON.
            bytes[bytes.index(before: bytes.endIndex)] = UInt8(ascii: "#")
            d.set(bytes, forKey: LiftHistory.key)
            LiftHistory.defaults = d

            // Reads as no history, without a crash.
            #expect(LiftHistory.all.isEmpty)

            // The next workout is saved, and the unreadable bytes are kept first.
            LiftHistory.add([logged("Back Squat", TestDay.two, 0, 275, 3)])
            #expect(keptUnreadable(in: d, key: LiftHistory.key) == [bytes])
            #expect(d.data(forKey: LiftHistory.key + "-backup") == nil)
            LiftHistory.defaults = d
            #expect(LiftHistory.all.map(\.lift) == ["Back Squat"])

            // Later saves keep no second copy, and back up the good list.
            LiftHistory.add([logged("Back Squat", TestDay.three, 0, 280, 3)])
            #expect(keptUnreadable(in: d, key: LiftHistory.key).count == 1)
            #expect(d.data(forKey: LiftHistory.key + "-backup") != nil)
            #expect(d.data(forKey: LiftHistory.key + "-backup") != bytes)
            LiftHistory.defaults = d
            #expect(LiftHistory.all.count == 2)
        }
    }

    @Test func aBareListFromBeforeTheVersionMarkerStillReads() throws {
        try withLiftHistory { d in
            let old = try JSONEncoder().encode([logged("Bench Press", TestDay.one, 0, 225, 5)])
            d.set(old, forKey: LiftHistory.key)
            LiftHistory.defaults = d
            #expect(LiftHistory.sets(for: "Bench Press").map(\.weight) == [225])

            LiftHistory.add([logged("Bench Press", TestDay.two, 0, 230, 5)])
            // The old payload is the previous good copy; nothing was unreadable.
            #expect(d.data(forKey: LiftHistory.key + "-backup") == old)
            #expect(keptUnreadable(in: d, key: LiftHistory.key).isEmpty)
            LiftHistory.defaults = d
            #expect(LiftHistory.sets(for: "Bench Press").map(\.weight) == [225, 230])
        }
    }

    @Test func aNewerVersionIsKeptNotRead() {
        withLiftHistory { d in
            let newer = Data(#"{"version":99,"items":[]}"#.utf8)
            d.set(newer, forKey: LiftHistory.key)
            LiftHistory.defaults = d
            #expect(LiftHistory.all.isEmpty)
            #expect(keptUnreadable(in: d, key: LiftHistory.key) == [newer])
        }
    }

    @Test func theSameWorkoutTwiceIsSavedOnce() {
        withLiftHistory { _ in
            let workout = [logged("Bench Press", TestDay.one, 0, 225, 5), logged("Bench Press", TestDay.one, 1, 225, 5)]
            LiftHistory.add(workout)
            LiftHistory.add(workout)
            #expect(LiftHistory.all.count == 2)
        }
    }

    @Test func eraseEmptiesHistoryButKeepsTheBackup() {
        withLiftHistory { d in
            LiftHistory.add([logged("Bench Press", TestDay.one, 0, 225, 5)])
            let saved = d.data(forKey: LiftHistory.key)
            LiftHistory.erase()
            #expect(LiftHistory.all.isEmpty)
            #expect(d.data(forKey: LiftHistory.key + "-backup") == saved)
        }
    }
}

/// The workout log: no demo for real accounts, dated by the start, added
/// once, and never wiped by a bad read.
@MainActor
@Suite("Workout log storage", .serialized)
struct TrainingLogStorageTests {
    @Test func aNewAccountHasNoDemoHistory() {
        withTrainingLog { _ in
            #expect(TrainingLog.logs.isEmpty)
            #expect(TrainingLog.sessionCount == 0)
        }
    }

    @Test func aWorkoutPastMidnightCountsOnTheDayItStartedAndIsAddedOnce() throws {
        try withTrainingLog { _ in
            let cal = TrainingLog.calendar
            let monday = try #require(cal.dateInterval(of: .weekOfYear, for: TestDay.one)?.start)
            let sunday = try #require(cal.date(byAdding: .day, value: 6, to: monday))
            let start = try #require(cal.date(bySettingHour: 23, minute: 30, second: 0, of: sunday))
            let end = start.addingTimeInterval(70 * 60)   // 00:40 the next Monday

            TrainingLog.add(WorkoutLog(date: start, volume: 5_000, records: [], finished: end))
            // A second finish of the same workout adds nothing.
            TrainingLog.add(WorkoutLog(date: start, volume: 5_000, records: [], finished: end.addingTimeInterval(2)))

            let logs = TrainingLog.logs
            #expect(logs.count == 1)
            #expect(logs.first?.date == start)
            #expect(logs.first?.finished == end)
            // It counts in the week it started, not the week it finished in.
            let summary = TrainingLog.summary(logs: logs, restDays: [], target: 1, now: end, weeksBack: 4)
            #expect(summary.weeks.map(\.sessions) == [1, 0])
        }
    }

    @Test func yesterdaysLogStillReads() {
        withTrainingLog { d in
            let old = #"[{"date":800000000,"volume":12000,"records":["Bench Press"],"sleep":7.5}]"#
            d.set(Data(old.utf8), forKey: TrainingLog.logKey)
            TrainingLog.defaults = d
            let logs = TrainingLog.logs
            #expect(logs.count == 1)
            #expect(logs.first?.records == ["Bench Press"])
            #expect(logs.first?.finished == nil)
        }
    }

    @Test func aCorruptLogIsKeptAndNeverWrittenOver() {
        withTrainingLog { d in
            let bad = Data(#"[{"date":"#.utf8)
            d.set(bad, forKey: TrainingLog.logKey)
            TrainingLog.defaults = d
            #expect(TrainingLog.logs.isEmpty)

            TrainingLog.add(WorkoutLog(date: TestDay.one, volume: 1_000, records: []))
            #expect(keptUnreadable(in: d, key: TrainingLog.logKey) == [bad])
            #expect(TrainingLog.logs.count == 1)
        }
    }
}
#endif
