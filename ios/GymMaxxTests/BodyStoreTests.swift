#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Apple Health stand-in for Body: what's "in Health", what was saved and deleted.
@MainActor
final class FakeBodyHealth: BodyHealthSync {
    var available = true
    var grants = true
    var authorized = false
    var samples: [HealthBodySample] = []
    var saved: [UUID: (kind: BodyHealthKind, value: Double, entry: UUID)] = [:]
    var deleted: [UUID] = []
    var readFails = false

    var isAvailable: Bool { available }
    func canSave(_ kind: BodyHealthKind) -> Bool { available && authorized }

    func requestAuthorization() async -> Bool {
        authorized = available && grants
        return authorized
    }

    func save(_ kind: BodyHealthKind, value: Double, at date: Date, entryID: UUID) async -> UUID? {
        guard canSave(kind) else { return nil }
        let id = UUID()
        saved[id] = (kind, value, entryID)
        samples.append(HealthBodySample(id: id, kind: kind, date: date, value: value, source: "Bruut", entryID: entryID))
        return id
    }

    func delete(_ kind: BodyHealthKind, sampleID: UUID) async -> Bool {
        deleted.append(sampleID)
        saved[sampleID] = nil
        samples.removeAll { $0.id == sampleID }
        return true
    }

    func read() async -> [HealthBodySample]? { readFails ? nil : samples }
}

private func storeCalendar() -> Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
}

/// Noon UTC, `n` days after a fixed day.
private func storeDay(_ n: Int) -> Date {
    Date(timeIntervalSince1970: 1_790_035_200 + 43_200 + Double(n) * 86_400)
}

private func near(_ a: Double?, _ b: Double, _ tolerance: Double = 0.000_1) -> Bool {
    guard let a else { return false }
    return abs(a - b) <= tolerance
}

@MainActor
private func makeStore(_ defaults: UserDefaults, health: FakeBodyHealth? = nil, now: Date = storeDay(100)) -> BodyStore {
    BodyStore(defaults: defaults, calendar: storeCalendar(), units: .imperial, now: { now }, health: health ?? FakeBodyHealth())
}

@MainActor
@Suite("Body: the store")
struct BodyStoreTests {
    @Test func staleWriterCannotPublishRefusedChanges() throws {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let health = FakeBodyHealth()
        let stale = makeStore(scratch.defaults, health: health)
        let mass = try #require(stale.addWeight(kilograms: 80, at: storeDay(90)))
        let waist = try #require(stale.addMeasurements([.waist: 84], at: storeDay(90)).first)
        let winner = makeStore(scratch.defaults)
        try #require(winner.updateWeight(mass.id, kilograms: 81))
        try #require(winner.updateMeasurement(waist.id, value: 85))
        #expect(stale.addWeight(kilograms: 82, at: storeDay(91)) == nil)
        #expect(stale.addMeasurements([.waist: 86], at: storeDay(91)).isEmpty)
        #expect(!stale.updateWeight(mass.id, kilograms: 83))
        #expect(!stale.updateMeasurement(waist.id, value: 87))
        #expect(!stale.deleteWeight(mass.id))
        #expect(!stale.deleteMeasurement(waist.id))
        #expect(stale.weights == [mass])
        #expect(stale.measurements == [waist])
        let reopened = makeStore(scratch.defaults)
        #expect(reopened.weights == winner.weights)
        #expect(reopened.measurements == winner.measurements)
        #expect(health.saved.isEmpty && health.deleted.isEmpty)
    }

    @Test func weighInsPersistAndReload() {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let store = makeStore(scratch.defaults)
        let a = store.addWeight(kilograms: 84, at: storeDay(98))
        let b = store.addWeight(kilograms: 83.5, at: storeDay(99))
        #expect(a != nil)
        #expect(b != nil)
        #expect(store.readings.count == 2)
        #expect(store.latest?.entryID == b?.id)

        let again = makeStore(scratch.defaults)
        #expect(again.weights.map(\.kilograms) == [84, 83.5])
        #expect(again.readings.count == 2)
    }

    @Test func outOfRangeIsRefused() {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let store = makeStore(scratch.defaults)
        #expect(store.addWeight(kilograms: 5, at: storeDay(99)) == nil)
        #expect(store.addWeight(kilograms: 80, at: storeDay(101)) == nil)
        #expect(store.weights.isEmpty)
    }

    @Test func editAndDelete() {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let store = makeStore(scratch.defaults)
        guard let e = store.addWeight(kilograms: 84, at: storeDay(99)) else { Issue.record("not added"); return }
        #expect(store.updateWeight(e.id, kilograms: 83, date: storeDay(97)))
        #expect(near(store.weight(e.id)?.kilograms, 83))
        #expect(store.weight(e.id)?.date == storeDay(97))
        #expect(!store.updateWeight(e.id, kilograms: 900))
        #expect(near(store.weight(e.id)?.kilograms, 83))
        #expect(store.deleteWeight(e.id))
        #expect(store.weights.isEmpty)
        #expect(!store.deleteWeight(e.id))
        #expect(makeStore(scratch.defaults).weights.isEmpty)
    }

    @Test func unreadableDataIsKeptAside() {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let junk = Data("not json".utf8)
        scratch.defaults.set(junk, forKey: BodyStore.weightsKey)
        let store = makeStore(scratch.defaults)
        #expect(store.weights.isEmpty)
        let kept = scratch.defaults.stringArray(forKey: BodyStore.weightsKey + "-unreadable") ?? []
        #expect(kept.count == 1)
        #expect(kept.first.flatMap { scratch.defaults.data(forKey: $0) } == junk)
        store.addWeight(kilograms: 80, at: storeDay(99))
        #expect(makeStore(scratch.defaults).weights.count == 1)
        #expect(kept.first.flatMap { scratch.defaults.data(forKey: $0) } == junk)
    }

    @Test func healthWeighInsMergeWithYours() async {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let health = FakeBodyHealth()
        health.samples = [
            HealthBodySample(id: UUID(), kind: .mass, date: storeDay(97), value: 84.4, source: "Withings"),
            HealthBodySample(id: UUID(), kind: .mass, date: storeDay(99).addingTimeInterval(60), value: 84.01, source: "Withings"),
            HealthBodySample(id: UUID(), kind: .waist, date: storeDay(98), value: 88, source: "Withings"),
        ]
        let store = makeStore(scratch.defaults, health: health)
        store.addWeight(kilograms: 84, at: storeDay(99))
        await store.refresh()
        #expect(store.loaded)
        // The day-99 scale reading is the one you typed in.
        #expect(store.readings.count == 2)
        #expect(store.readings.filter(\.isLogged).count == 1)
        #expect(near(store.latest(.waist)?.value, 88))
        #expect(store.loggedParts == [.waist])
    }

    @Test func aFailedReadKeepsWhatItHad() async {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let health = FakeBodyHealth()
        health.samples = [HealthBodySample(id: UUID(), kind: .mass, date: storeDay(97), value: 84.4, source: "Scale")]
        let store = makeStore(scratch.defaults, health: health)
        await store.refresh()
        #expect(store.readings.count == 1)
        health.readFails = true
        await store.refresh()
        #expect(store.readings.count == 1)
    }

    @Test func savingToHealthFollowsYourChoice() async {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let health = FakeBodyHealth()
        let store = makeStore(scratch.defaults, health: health)
        #expect(store.healthStatus == .off)
        let early = store.addWeight(kilograms: 85, at: storeDay(90))
        await store.waitForHealthSync()
        #expect(health.saved.isEmpty)

        #expect(await store.enableHealthSync())
        #expect(store.healthStatus == .on)
        await store.waitForHealthSync()
        // What you logged before turning it on goes too.
        #expect(health.saved.values.contains { $0.entry == early?.id })

        guard let e = store.addWeight(kilograms: 84, at: storeDay(99)) else { Issue.record("not added"); return }
        await store.waitForHealthSync()
        let sample = store.weight(e.id)?.healthSampleID
        #expect(sample != nil)
        #expect(health.saved.values.contains { $0.entry == e.id && abs($0.value - 84) < 0.0001 })

        // Bruut's own sample isn't counted a second time.
        await store.refresh()
        #expect(store.readings.count == 2)

        #expect(store.deleteWeight(e.id))
        await store.waitForHealthSync()
        #expect(sample.map { health.deleted.contains($0) } == true)
        #expect(store.readings.count == 1)

        store.disableHealthSync()
        #expect(store.healthStatus == .off)
        store.addWeight(kilograms: 83, at: storeDay(100))
        await store.waitForHealthSync()
        #expect(health.saved.count == 1)
    }

    @Test func aRefusedHealthPromptStillLogs() async {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let health = FakeBodyHealth()
        health.grants = false
        let store = makeStore(scratch.defaults, health: health)
        #expect(!(await store.enableHealthSync()))
        #expect(store.healthStatus == .denied)
        #expect(store.addWeight(kilograms: 80, at: storeDay(99)) != nil)
        await store.waitForHealthSync()
        #expect(health.saved.isEmpty)
    }

    @Test func measurementsLogTogether() async {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let health = FakeBodyHealth()
        let store = makeStore(scratch.defaults, health: health)
        await store.enableHealthSync()
        let made = store.addMeasurements([.waist: 86, .neck: 40, .leftArm: 38.5, .rightArm: 38.9, .chest: 9], at: storeDay(99))
        #expect(made.count == 4)
        #expect(store.latest(.chest) == nil)
        #expect(store.loggedParts == [.neck, .arm, .waist])
        await store.waitForHealthSync()
        // Only waist has a Health type here.
        #expect(health.saved.count == 1)
        #expect(health.saved.values.first?.kind == .waist)

        let later = store.addMeasurements([.waist: 85.2], at: storeDay(100))
        #expect(near(store.lastChange(.waist), -0.8))
        guard let id = later.first?.id else { Issue.record("not added"); return }
        #expect(store.updateMeasurement(id, value: 85.6))
        #expect(near(store.latest(.waist)?.value, 85.6))
        #expect(!store.updateMeasurement(id, value: 2))
        #expect(store.deleteMeasurement(id))
        #expect(near(store.latest(.waist)?.value, 86))
        await store.waitForHealthSync()

        let again = makeStore(scratch.defaults, health: health)
        #expect(again.measurements.count == 4)
    }

    @Test func theGoalIsYourNumbersGoal() {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let store = makeStore(scratch.defaults)
        #expect(store.goal == nil)
        store.addWeight(kilograms: 90, at: storeDay(99))
        #expect(store.setGoal(80))
        #expect(near(store.goal, 80))
        // Kept in pounds, where Your Numbers reads it.
        #expect(near(scratch.defaults.double(forKey: BodyKeys.goalWeight), 80 / BodyUnits.kgPerLb))
        #expect(near(store.goalStart, 90))
        #expect(store.goalDirection == .lose)
        #expect(store.tone(-1) == .toward)
        #expect(store.tone(1) == .away)
        #expect(!store.setGoal(2))
        store.setGoal(nil)
        #expect(store.goal == nil)
        #expect(store.tone(-1) == .neutral)
    }

    @Test func numbersElsewhereUseYourWeighIns() {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let store = makeStore(scratch.defaults)
        var health = BodyStats()
        health.weightLb = 200
        health.bodyFat = 22
        #expect(store.overlay(health) == health)

        for d in 80...99 { store.addWeight(kilograms: 80, at: storeDay(d)) }
        store.addMeasurements([.bodyFat: 18], at: storeDay(99))
        let out = store.overlay(health)
        #expect(near(out.weightLb, 80 / BodyUnits.kgPerLb, 0.001))
        #expect(near(out.trendPerWeek, 0, 0.001))
        #expect(near(out.bodyFat, 18))
        #expect(out.bodyFatSource == "Logged in Bruut")
    }

    @Test func eraseAllEmptiesIt() {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let store = makeStore(scratch.defaults)
        store.addWeight(kilograms: 80, at: storeDay(99))
        store.addMeasurements([.waist: 86], at: storeDay(99))
        store.eraseAll()
        #expect(store.weights.isEmpty)
        #expect(store.measurements.isEmpty)
        #expect(!store.hasWeights)
        #expect(makeStore(scratch.defaults).weights.isEmpty)
    }

    @Test func theDemoIsAQuarterOfASlowCut() {
        let cal = storeCalendar()
        let demo = BodyStore.demo(now: storeDay(100), calendar: cal)
        #expect(demo.weights.count > 70)
        #expect(demo.weights.allSatisfy { BodyLimits.isValidWeight($0.kilograms) })
        #expect(demo.measurements.allSatisfy { BodyLimits.isValid($0.value, site: $0.site) })
        let days = BodyTrend.days(demo.weights.map { BodyReading(origin: .logged($0.id), date: $0.date, value: $0.kilograms) }, calendar: cal)
        #expect((BodyTrend.change(over: 30, in: days, calendar: cal) ?? 0) < 0)
    }
}
#endif
