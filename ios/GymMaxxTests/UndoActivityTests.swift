#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

@MainActor
@Suite("Undo and the workout Live Activity", .serialized)
struct UndoActivityTests {
    @Test func undoWithdrawsOnlyTheLoggedRecord() throws {
        try withLiftHistory { _ in
            let prior = WorkoutSession.persists
            let priorHandler = WorkoutControl.handler
            WorkoutSession.persists = false
            defer {
                WorkoutSession.persists = prior
                WorkoutControl.handler = priorHandler
            }

            // A real prior result keeps the first two sets below the record.
            LiftHistory.add([logged("Deadlift", Date(timeIntervalSince1970: 1_700_000_000), 0, 405, 5)])
            let deadlift = LiftHistory.apply(Lift.planned(
                try #require(ExerciseLibrary.named("Deadlift")), scheme: "4 × 5",
                weight: 365, occurrenceID: "deadlift"))
            try #require(deadlift.best == 405)
            let bench = Lift.planned(try #require(ExerciseLibrary.named("Bench Press")),
                                     scheme: "1 × 5", weight: 185, occurrenceID: "bench")
            let session = WorkoutSession()
            session.lifts = [deadlift, bench]
            session.reset()
            session.isActive = true
            session.showsLogger = false
            func row(_ weight: Int, _ reps: Int) -> SetEntry {
                SetEntry(weight: weight, reps: reps, prevWeight: 0, prevReps: 0)
            }
            // Leave the following row unedited so it cannot mask a stale record.
            let rows = [row(365, 5), row(405, 2), row(425, 1), row(365, 5)]
            session.sets = [deadlift.id: rows, bench.id: [row(185, 5)]]
            for i in 0...2 { _ = session.log(i) }
            let before = session.debugActivityState
            try #require(session.currentSets[2].isRecord)
            try #require(session.undoable?.set == 2)
            #expect(before.record == WorkoutSession.setLine(rows[2], lift: deadlift))
            #expect(before.recordLift == deadlift.name)
            #expect(LiveLook.pick(before, isStale: false) == .record)
            #expect(session.recordsWaiting.contains { $0.setID == rows[2].id })

            session.undoLast()
            let reopened = try #require(session.currentSets.first { $0.id == rows[2].id })
            #expect(!reopened.done && !reopened.isRecord)
            #expect(reopened.weight == 425 && reopened.reps == 1)
            #expect(session.currentSets.filter(\.done).map(\.id) == Array(rows.prefix(2)).map(\.id))
            #expect(!session.recordsWaiting.contains { $0.setID == reopened.id })
            #expect(session.restEndsAt == nil && !session.restPending)

            let after = session.debugActivityState
            session.select(1)
            let switched = session.debugActivityState
            #expect(switched.lift == bench.name)
            #expect(session.currentSets.allSatisfy { !$0.done && !$0.isRecord })
            for state in [after, switched] {
                #expect(state.done == 2)
                #expect(state.record == nil)
                #expect(state.recordLift == nil)
                #expect(LiveLook.pick(state, isStale: false) != .record)
                let track = WorkoutTrack.parse(try #require(state.track))
                try #require(track.first?.count == 4)
                #expect(track[0][2] != .record)
            }
        }
    }

    private func withUndoSession(_ check: (WorkoutSession) throws -> Void) throws {
        try withLiftHistory { _ in
            try withTrainingLog { _ in
                let prior = WorkoutSession.persists
                let handler = WorkoutControl.handler
                WorkoutSession.persists = false
                defer {
                    WorkoutSession.persists = prior
                    WorkoutControl.handler = handler
                }
                LiftHistory.add([logged("Deadlift", Date(timeIntervalSince1970: 1_700_000_000), 0, 335, 4)])
                let dead = LiftHistory.apply(Lift.planned(
                    try #require(ExerciseLibrary.named("Deadlift")), scheme: "3 × 4",
                    weight: 315, occurrenceID: "dead"))
                let bench = Lift.planned(try #require(ExerciseLibrary.named("Bench Press")),
                                         scheme: "2 × 6", weight: 155, occurrenceID: "bench")
                let session = WorkoutSession()
                session.lifts = [dead, bench]
                session.reset()
                session.isActive = true
                session.showsLogger = false
                session.sets[dead.id] = [315, 355, 315].enumerated().map { i, weight in
                    SetEntry(weight: weight, reps: i == 1 ? 2 : 4, prevWeight: 0, prevReps: 0)
                }
                try check(session)
            }
        }
    }

    @Test func skippedRestStaysInterruptedAfterLayoutUndo() throws {
        try withUndoSession { session in
            _ = session.log(0)
            if session.restEndsAt == nil { session.startRest(label: "set 2", seconds: 90) }
            let row = try #require(session.currentSets.first)
            try #require(row.timing?.deadline != nil)
            session.moveLift("dead", to: 1)
            let offer = try #require(session.undoOffer)
            session.skipRest()
            try #require(session.currentSets.first?.timing?.interrupted == true)
            try #require(session.undoChange(offerID: offer.id))
            #expect(session.currentSets.first?.id == row.id)
            #expect(session.currentSets.first?.done == true)
            #expect(session.restEndsAt == nil && !session.restPending)
            #expect(session.currentSets.first?.timing?.interrupted == true)
        }
    }

    @Test func layoutUndoKeepsLiveRestBoundToItsRow() throws {
        try withUndoSession { session in
            _ = session.log(1)
            if session.restEndsAt == nil { session.startRest(label: "next", seconds: 90) }
            let end = try #require(session.restEndsAt)
            let owner = session.currentSets[1].id
            try #require(session.removeSet(0, from: "dead"))
            try #require(session.currentSets.first?.id == owner)
            try #require(session.undoChange())
            #expect(session.restEndsAt == end)
            #expect(session.currentSets[1].id == owner)
            #expect(session.currentSets[1].timing?.interrupted == false)
            session.skipRest()
            #expect(session.currentSets[1].timing?.interrupted == true)
            #expect(session.currentSets[0].timing == nil)
            #expect(session.restEndsAt == nil)
        }
    }

    @Test func restoringRemovedTimerOwnerKeepsCancellation() throws {
        try withUndoSession { session in
            _ = session.log(0)
            if session.restEndsAt == nil { session.startRest(label: "next", seconds: 90) }
            let owner = session.currentSets[0].id
            try #require(session.restEndsAt != nil)
            try #require(session.removeSet(0, from: "dead"))
            try #require(session.restEndsAt == nil)
            try #require(session.undoChange())
            #expect(session.currentSets[0].id == owner)
            #expect(session.currentSets[0].timing?.interrupted == true)
            #expect(!session.restPending && session.restEndsAt == nil)
        }
    }

    @Test func adjustedRestStaysInterruptedAfterLayoutUndo() throws {
        try withUndoSession { session in
            _ = session.log(0)
            if session.restEndsAt == nil { session.startRest(label: "next", seconds: 90) }
            let end = try #require(session.restEndsAt)
            session.moveLift("dead", to: 1)
            session.adjustRest(15)
            try #require(session.undoChange())
            #expect(session.restEndsAt == end.addingTimeInterval(15))
            #expect(session.currentSets[0].timing?.interrupted == true)
            session.skipRest()
        }
    }

    @Test func layoutUndoCannotRestoreRevokedSet() throws {
        for edit in ["move", "remove", "drop"] {
            try withUndoSession { session in
                _ = session.log(0)
                let target = try #require(session.undoable)
                switch edit {
                case "move": session.moveLift("dead", to: 1)
                case "remove": try #require(session.removeSet(2, from: "dead"))
                default: try #require(session.makeDrop(1, of: "dead"))
                }
                let offer = try #require(session.undoOffer)
                session.undoLast(targetID: target.id)
                #expect(session.undoOffer == nil)
                #expect(session.layoutUndoNotice != nil)
                #expect(!session.undoChange(offerID: offer.id))
                #expect(!session.hasLoggedWork)
                #expect(session.lift.id == "dead")
                #expect(session.currentSets.first?.id == target.row)
                #expect(session.currentSets.first?.done == false)
                #expect(session.volume == 0)
                #expect(session.recordsWaiting.isEmpty)
                if edit == "move" { #expect(session.lifts.first?.id == "bench") }
                if edit == "remove" { #expect(session.currentSets.count == 2) }
                if edit == "drop" { #expect(session.drops["dead"]?.count == 1) }
            }
        }
    }

    @Test func layoutUndoAfterSetUndoRemainsAvailable() throws {
        try withUndoSession { session in
            _ = session.log(0)
            session.undoLast()
            session.moveLift("dead", to: 1)
            let valid = try #require(session.undoOffer)
            #expect(session.lifts.first?.id == "bench")
            #expect(session.undoChange(offerID: valid.id))
            #expect(session.lifts.first?.id == "dead")
            #expect(!session.hasLoggedWork)
            #expect(session.volume == 0)
        }
    }

    @Test func layoutUndoCannotRestoreRevokedRecord() throws {
        try withUndoSession { session in
            _ = session.log(0)
            _ = session.log(1)
            let source = try #require(session.currentSets.last(where: { $0.isRecord }))
            session.moveLift("dead", to: 1)
            let stale = try #require(session.undoOffer)
            session.undoLast()
            #expect(!session.undoChange(offerID: stale.id))
            #expect(session.volume == 1260)
            #expect(session.currentSets.filter(\.done).count == 1)
            #expect(!session.currentSets.contains(where: { $0.isRecord }))
            #expect(!session.recordsWaiting.contains { $0.setID == source.id })
            #expect(session.debugActivityState.record == nil)
        }
    }

    @Test func oldControlsCannotConsumeNewerUndoOffers() throws {
        try withUndoSession { session in
            _ = session.log(0)
            let first = try #require(session.undoable)
            session.moveLift("dead", to: 1)
            let previous = try #require(session.undoOffer)
            session.undoLast(targetID: first.id)
            _ = session.log(0)
            let current = try #require(session.undoable)
            session.moveLift("dead", to: 0)
            let valid = try #require(session.undoOffer)
            session.undoLast(targetID: first.id)
            #expect(session.undoable?.id == current.id)
            #expect(!session.undoChange(offerID: previous.id))
            #expect(session.undoOffer?.id == valid.id)
            #expect(session.undoChange(offerID: valid.id))
            #expect(session.volume == 1260)
        }
    }

    @Test func layoutUndoKeepsLatestNoteAndTechnique() throws {
        try withUndoSession { s in
            _ = s.log(0)
            let row = try #require(s.currentSets.first?.id)
            s.moveLift("dead", to: 1)
            let offer = try #require(s.undoOffer)
            #expect(s.setNote("first", lift: "dead", row: row))
            s.reportTechnique(.betterControl, for: "dead")
            #expect(s.setNote(" final ", lift: "dead", row: row))
            s.reportTechnique(.changedTechnique, for: "dead")
            #expect(s.undoOffer?.id == offer.id)
            #expect(s.undoOffer?.deadline == offer.deadline)
            #expect(s.undoChange(offerID: offer.id))
            #expect(s.lifts.first?.id == "dead")
            #expect(s.currentSets.first?.note == "final")
            #expect(s.prescriptions["dead"]?.technique == .changedTechnique)
            #expect(s.volume == 1260)
        }
    }

    @Test func layoutUndoRespectsExplicitFeedbackClears() throws {
        try withUndoSession { s in
            _ = s.log(0)
            #expect(s.setNote("before", lift: "dead", set: 0))
            s.reportTechnique(.betterControl, for: "dead")
            #expect(s.prescriptions["dead"]?.technique == .betterControl)
            s.moveLift("dead", to: 1)
            #expect(s.setNote("   ", lift: "dead", set: 0))
            s.reportTechnique(nil, for: "dead")
            #expect(s.undoChange())
            #expect(s.currentSets.first?.note == nil)
            #expect(s.prescriptions["dead"]?.technique == nil)
        }
    }

    @Test func openNoteFollowsRowThroughMiddleRemoval() throws {
        try withUndoSession { s in
            let gone = s.currentSets[1].id
            let last = s.currentSets[2].id
            #expect(s.removeSet(1, from: "dead"))
            #expect(!s.setNote("stale", lift: "dead", row: gone))
            #expect(s.setNote("keep", lift: "dead", row: last))
            #expect(s.currentSets[1].note == "keep")
            #expect(s.undoChange())
            #expect(s.currentSets[1].note == nil)
            #expect(s.currentSets[2].id == last)
            #expect(s.currentSets[2].note == "keep")
            #expect(!s.hasLoggedWork)
        }
    }

    @Test func noteOnReplacementProtectsThatLift() throws {
        try withUndoSession { s in
            let squat = try #require(ExerciseLibrary.named("Back Squat"))
            #expect(s.swapLift("bench", for: squat))
            let old = try #require(s.undoOffer)
            let id = s.lifts[1].id
            let row = try #require(s.sets[id]?.first?.id)
            #expect(s.setNote("new lift", lift: id, row: row))
            #expect(s.undoOffer == nil)
            #expect(s.layoutUndoNotice == "Note kept. The layout change stayed.")
            #expect(!s.undoChange(offerID: old.id))
            #expect(s.sets[id]?.first?.note == "new lift")
            #expect(!s.hasLoggedWork)
        }
    }

    @Test func annotatedSetUndoStillRetiresOlderLayout() throws {
        try withUndoSession { s in
            _ = s.log(0)
            s.moveLift("dead", to: 1)
            let old = try #require(s.undoOffer)
            #expect(s.setNote("recheck", lift: "dead", set: 0))
            s.undoLast()
            #expect(!s.undoChange(offerID: old.id))
            #expect(s.currentSets[0].note == "recheck")
            #expect(!s.hasLoggedWork)
            #expect(s.volume == 0)
        }
    }

    @Test func swapRefusesCheckedDropEvenWhenParentIsOpen() throws {
        for checkedParent in [false, true] {
            try withUndoSession { s in
                let squat = try #require(ExerciseLibrary.named("Back Squat"))
                if checkedParent { _ = s.log(0) }
                s.sets["dead"]?[1].weight = 315
                s.sets["dead"]?[1].reps = 4
                try #require(s.makeDrop(1, of: "dead"))
                let child = try #require(s.drops["dead"]?.first)
                s.toggleDrop(child.id, lift: "dead")
                s.select(1)
                _ = s.log(0)
                let rows = s.sets
                let drops = s.drops
                #expect(!s.canSwap("dead"))
                #expect(!s.swapLift("dead", for: squat))
                #expect(s.sets == rows)
                #expect(s.drops == drops)
                #expect(s.volume == (checkedParent ? 3450 : 2190))
                #expect(s.dropsDone == 1)
            }
        }
    }

    @Test func convertedNoteStaysWithChildAndOnlyCheckedRowsReachHistory() throws {
        try withUndoSession { s in
            let row = s.currentSets[1].id
            #expect(s.setNote("child", lift: "dead", row: row))
            try #require(s.makeDrop(1, of: "dead"))
            #expect(s.hasDraftSetNotes)
            #expect(!s.canSwap("dead"))
            let children = try #require(s.drops["dead"])
            let decoded = try JSONDecoder().decode([DropEntry].self, from: JSONEncoder().encode(children))
            #expect(decoded.first?.note == "child")
            #expect(DropSets.logged(lift: "Deadlift", date: TestDay.one, sets: s.currentSets, drops: decoded).isEmpty)
            #expect(s.undoChange())
            #expect(s.currentSets[1].note == "child")
            _ = s.log(1)
            try #require(s.makeDrop(1, of: "dead"))
            let logged = DropSets.logged(lift: "Deadlift", date: TestDay.one, sets: s.currentSets, drops: s.drops["dead"] ?? [])
            #expect(logged.map(\.rowID) == [row])
            #expect(logged.map(\.note) == ["child"])
            #expect(!s.hasDraftSetNotes)
            #expect(s.setNote(nil, lift: "dead", row: row))
            #expect(s.drops["dead"]?.first?.note == nil)
            #expect(!s.undoChange())
        }
    }

    @Test func stoppedOpenNoteIsDraftOnlyEvenWithNoSetsLeft() throws {
        for whole in [false, true] {
            try withUndoSession { s in
                _ = s.log(0)
                let row = s.currentSets[1].id
                s.skipLift("bench")
                s.stopExercise("dead", wholeWorkout: whole)
                #expect(s.setNote("draft", lift: "dead", row: row))
                #expect(s.setsOpen == 0)
                #expect(s.finishNeedsConfirm)
                #expect(s.finishMessage.contains("draft only"))
                #expect(s.currentSets[1].note == "draft")
                #expect(s.volume == 1260)
                #expect(s.setNote(" ", lift: "dead", row: row))
                #expect(s.draftNoteWarning == nil)
            }
        }
    }

    @Test func finishCannotPrecedeWorkingOrConvertedTick() throws {
        for converted in [false, true] {
            try withUndoSession { s in
                s.startedAt = Date(timeIntervalSince1970: 1_700_300_000)
                _ = s.log(1)
                s.sets["dead"]?[1].timing = LiveCoach.Timing(loggedAt: .distantFuture, prescribed: 90)
                if converted { try #require(s.makeDrop(1, of: "dead")) }
                s.finish()
                #expect(s.finishedAt == nil)
                #expect(s.finishPending)
                #expect(s.saveWarning?.contains("earlier") == true)
                #expect(TrainingLog.logs.isEmpty)
            }
        }
    }

    @Test func improvementCueIsOwnedByItsSourceAndClearedByEitherStop() throws {
        for action in ["undo", "other", "exercise", "workout"] {
            try withUndoSession { s in
                LiftHistory.add([logged("Deadlift", Date(timeIntervalSince1970: 1_700_200_000), 0, 305, 3)])
                s.reset()
                s.isActive = true
                s.sets["dead"]?[0].reps = 4
                _ = s.log(0)
                let cue = try #require(s.upNote)
                #expect(cue.rowID == s.currentSets[0].id)
                switch action {
                case "other":
                    s.select(1)
                    _ = s.log(0)
                    s.undoLast()
                    #expect(s.upNote?.id == cue.id)
                case "undo":
                    s.undoLast()
                    #expect(s.upNote == nil)
                default:
                    s.stopExercise("dead", wholeWorkout: action == "workout")
                    #expect(s.upNote == nil)
                    #expect(s.recordsWaiting.isEmpty)
                }
            }
        }
    }
}
#endif
