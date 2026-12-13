#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

@MainActor
struct TrainingEntry17Tests {
    @Test func routeMatrix() {
        let marks: [String?] = [nil, "manual", "choose", "coached", "local", "future", ""]
        for mark in marks {
            for plans in [false, true] {
                let privileges = TrainingMode.permissions(saved: mark, plans: plans)
                #expect(privileges.train == (plans && (mark == "local" || mark == "coached")))
                #expect(privileges.adult == (plans && mark == "coached"))
                for existing in [false, true] {
                    let locked = TrainingMode.launch(saved: mark, protectedData: false, plans: plans, existing: existing)
                    #expect(locked == .wait)
                    let ready = TrainingMode.launch(saved: mark, protectedData: true, plans: plans, existing: existing)
                    if !plans { #expect(ready == .journal) }
                    else if mark == "future" || mark == "" { #expect(ready == .wait) }
                    else if privileges.train { #expect(ready == .training) }
                    else if existing { #expect(ready == .reviewExisting) }
                    else { #expect(ready == .initializeLocal) }
                }
            }
        }
    }

    @Test func oldRecordsRemainUntouched() throws {
        let id = UUID().uuidString
        let db = try #require(UserDefaults(suiteName: id))
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(id)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { db.removePersistentDomain(forName: id); try? FileManager.default.removeItem(at: folder) }
        let blob = Data([0x80, 0x00, 0xff])
        for key in ["workoutLog","liftSets","liftDropSets","todayPlan","savedRoutines","programRun","programRunShelf","machineStationsV1","waveWeek"] {
            db.removePersistentDomain(forName: id)
            db.set(blob, forKey: key)
            #expect(OnboardingRecovery.hasTraining(defaults: db, folder: folder))
            OnboardingRecovery.prepareTraining(allowed: false, defaults: db, folder: folder)
            #expect(!db.bool(forKey: "onboarded"))
            for _ in 0..<2 { OnboardingRecovery.prepareTraining(allowed: true, defaults: db, folder: folder) }
            #expect(db.bool(forKey: "onboarded") == TrainingMode.plansAvailable)
            #expect(db.data(forKey: key) == blob)
            #expect(db.object(forKey: TrainingMode.key) == nil)
        }
        db.removePersistentDomain(forName: id)
        db.set(true, forKey: "isPro")
        #expect(!OnboardingRecovery.hasTraining(defaults: db, folder: folder))
        let draft = folder.appendingPathComponent("workout-in-progress.json")
        try blob.write(to: draft)
        OnboardingRecovery.prepareTraining(allowed: true, defaults: db, folder: folder)
        #expect(db.bool(forKey: "onboarded") == TrainingMode.plansAvailable)
        #expect(try Data(contentsOf: draft) == blob)
    }

    @Test func quickLogIsolation() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let journal = ManualJournal(directory: dir)
        let first = try #require(ManualEntry(exercise: "Row", reps: "10", load: "12,125", unit: "kg"))
        let saved = try journal.write([first], replacing: journal.snapshot())
        #expect(try ManualJournal(directory: dir).snapshot() == saved)
        #expect(first.load == Decimal(12125)/1000)
        #expect(throws: CocoaError.self) { try journal.write([first, first], replacing: saved) }
        #expect(try journal.snapshot() == saved)
        _ = try journal.erase()
        #expect(throws: CocoaError.self) { try journal.write([first], replacing: saved) }
        #expect(try journal.read().isEmpty)
    }

    @Test func legGoalNeedsExplicitConsent() throws {
        let id = UUID().uuidString
        let db = try #require(UserDefaults(suiteName: id))
        defer { db.removePersistentDomain(forName: id) }
        #expect(!StepAdjustment.enabled(in: db))
        for invalid in [1 as Any, "true", "1", 0, "yes"] {
            db.set(invalid, forKey: StepAdjustment.key)
            #expect(!StepAdjustment.enabled(in: db))
        }
        StepAdjustment.setEnabled(true, in: db)
        #expect(StepAdjustment.enabled(in: db))
        StepAdjustment.setEnabled(false, in: db)
        #expect(!StepAdjustment.enabled(in: db))
        let now = Date(timeIntervalSince1970: 200000)
        #expect(!StepAdjustment.active(finish: now, at: now.addingTimeInterval(-1)))
        #expect(StepAdjustment.active(finish: now, at: now.addingTimeInterval(129599)))
        #expect(!StepAdjustment.active(finish: now, at: now.addingTimeInterval(129600)))
    }
}
#endif
