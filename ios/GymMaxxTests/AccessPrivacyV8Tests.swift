#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

@MainActor
private final class DeferredWaterAccess: WaterHealthSync {
    var isAvailable: Bool { true }
    var finishRequest: (() -> Void)?
    func isAuthorized() -> Bool { true }
    func requestAuthorization() async -> Bool {
        await withCheckedContinuation { reply in
            finishRequest = { reply.resume(returning: true) }
        }
    }
    func save(milliliters: Double, at date: Date, entryID: UUID) async -> UUID? { UUID() }
    func delete(sampleID: UUID) async -> Bool { true }
}

@MainActor
struct AccessPrivacyV8Tests {
    @Test func previewAndLegacyPurchaseDoNotCompleteSetup() throws {
        let id = UUID().uuidString
        let db = try #require(UserDefaults(suiteName: id))
        defer { db.removePersistentDomain(forName: id) }
        let folder = FileManager.default.temporaryDirectory.appending(path: id)
        OnboardingRecovery.prepare(adultConfirmed: true, defaults: db, folder: folder)
        #expect(!db.bool(forKey: "onboarded"))
        db.set("Barbell Foundations", forKey: "program")
        db.set(3, forKey: "daysPerWeek")
        db.set(true, forKey: "isPro")
        OnboardingRecovery.prepare(adultConfirmed: true, defaults: db, folder: folder)
        #expect(!db.bool(forKey: "onboarded"))
    }

    @Test func restoredTrainingRemainsBehindModeAndBuildChecks() throws {
        let id = UUID().uuidString
        let db = try #require(UserDefaults(suiteName: id))
        defer { db.removePersistentDomain(forName: id) }
        let folder = FileManager.default.temporaryDirectory.appending(path: id)
        let payload = Data([0xfe, 0xf0])
        db.set(payload, forKey: LiftHistory.key)
        db.set(false, forKey: "onboarded")
        OnboardingRecovery.prepare(adultConfirmed: false, defaults: db, folder: folder)
        #expect(!db.bool(forKey: "onboarded"))
        for _ in 0..<2 { OnboardingRecovery.prepare(adultConfirmed: true, defaults: db, folder: folder) }
        #expect(db.bool(forKey: "onboarded") == TrainingMode.plansAvailable)
        #expect(db.data(forKey: LiftHistory.key) == payload)
        #expect(db.object(forKey: TrainingMode.key) == nil)
    }

    @Test func setupNeverDecodesReplacesOrRemovesDraft() throws {
        let id = UUID().uuidString
        let db = try #require(UserDefaults(suiteName: id))
        defer { db.removePersistentDomain(forName: id) }
        let folder = FileManager.default.temporaryDirectory.appending(path: id)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: folder) }
        let draft = folder.appending(path: "workout-in-progress.json")
        let payload = Data([0xff])
        try payload.write(to: draft)
        OnboardingRecovery.prepare(adultConfirmed: true, defaults: db, folder: folder)
        #expect(db.bool(forKey: "onboarded") == TrainingMode.plansAvailable)
        let after = try Data(contentsOf: draft)
        #expect(after == payload)
    }

    @Test func disabledSyncProtectsBothLinkedSamples() async throws {
        let id = UUID().uuidString
        let db = try #require(UserDefaults(suiteName: id))
        defer { db.removePersistentDomain(forName: id) }
        let scale = FakeBodyHealth()
        let hydration = FakeWaterHealth()
        let body = BodyStore(defaults: db, health: scale)
        let water = WaterStore(defaults: db, health: hydration)
        let weight = try #require(body.addWeight(kilograms: 80))
        let drink = try #require(water.add(250, unit: .milliliters))
        let sentBody = await body.enableHealthSync()
        let sentWater = await water.enableHealthSync()
        #expect(sentBody && sentWater)
        await body.waitForHealthSync()
        await water.waitForHealthSync()
        #expect(scale.saved.count == 1 && hydration.saved.count == 1)
        body.disableHealthSync()
        water.disableHealthSync()
        #expect(body.deleteWeight(weight.id))
        #expect(water.update(drink.id, amount: 300, unit: .milliliters))
        await body.waitForHealthSync()
        await water.waitForHealthSync()
        #expect(scale.deleted.isEmpty && hydration.deleted.isEmpty)
        #expect(scale.saved.count == 1 && hydration.saved.count == 1)
        #expect(body.weights.isEmpty && water.entries.first?.milliliters == 300)
    }

    @Test func queuedWaterSaveCannotStartAfterDisabling() async throws {
        let id = UUID().uuidString
        let db = try #require(UserDefaults(suiteName: id))
        defer { db.removePersistentDomain(forName: id) }
        let hydration = FakeWaterHealth()
        let water = WaterStore(defaults: db, health: hydration)
        let granted = await water.enableHealthSync()
        #expect(granted)
        _ = water.add(250, unit: .milliliters)
        water.disableHealthSync()
        await water.waitForHealthSync()
        #expect(hydration.saved.isEmpty)
        #expect(water.entries.count == 1)
    }

    @Test func eraseInvalidatesPendingWaterAuthorization() async throws {
        let id = UUID().uuidString
        let db = try #require(UserDefaults(suiteName: id))
        defer { db.removePersistentDomain(forName: id) }
        let gate = DeferredWaterAccess()
        let water = WaterStore(defaults: db, health: gate)
        let task = Task { await water.enableHealthSync() }
        let limit = ContinuousClock.now.advanced(by: .seconds(5))
        while gate.finishRequest == nil && ContinuousClock.now < limit { await Task.yield() }
        let finish = try #require(gate.finishRequest)
        water.eraseAll()
        finish()
        let granted = await task.value
        #expect(!granted && !water.healthSyncEnabled)
        #expect(db.object(forKey: WaterStore.healthSyncKey) == nil)
    }

    @Test func failedRefreshMarksOldReadingsAndForegroundClearsOnlyHealth() async throws {
        let id = UUID().uuidString
        let db = try #require(UserDefaults(suiteName: id))
        defer { db.removePersistentDomain(forName: id) }
        let scale = FakeBodyHealth()
        let body = BodyStore(defaults: db, health: scale)
        _ = body.addWeight(kilograms: 80)
        scale.samples = [HealthBodySample(id: UUID(), kind: .mass, date: .now, value: 81, source: "Scale")]
        await body.refresh()
        scale.readFails = true
        await body.refresh()
        #expect(body.healthReadFailed && body.readings.count == 2)
        body.invalidateHealthReadings()
        await body.refresh()
        #expect(body.healthReadFailed && body.healthSamples.isEmpty)
        #expect(body.weights.count == 1 && body.readings.count == 1)
        scale.readFails = false
        scale.samples = []
        await body.refresh()
        #expect(body.loaded && !body.healthReadFailed && body.readings.count == 1)
    }

    @Test func requestingStepsDoesNotEnableBodyOrWorkoutSync() throws {
        let name = UUID().uuidString
        let db = try #require(UserDefaults(suiteName: name))
        defer { db.removePersistentDomain(forName: name) }
        db.set(true, forKey: HealthRequest.steps.key)
        #expect(HealthRequest.steps.requested(in: db))
        #expect(!HealthRequest.body.requested(in: db))
        #expect(!HealthRequest.workouts.requested(in: db))
        db.set(true, forKey: "healthAsked")
        #expect(HealthRequest.workouts.requested(in: db))
        db.set(false, forKey: HealthRequest.workouts.key)
        #expect(!HealthRequest.workouts.requested(in: db))
        #expect(HealthRequest.body.requested(in: db))
    }
}
#endif
