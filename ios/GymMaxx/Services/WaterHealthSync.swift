import Foundation
import HealthKit
import os

/// Where water entries go in Apple Health. Write only: Bruut saves your own
/// entries as dietary water and never reads other apps' water, so nothing
/// is counted twice. Reading Health's water is a possible later step.
///
/// The store calls this only after you turn on "Save water to Apple Health".
/// Unit tests pass a fake; UI tests pass `OfflineWaterSync`.
@MainActor
protocol WaterHealthSync {
    /// Health exists on this device.
    var isAvailable: Bool { get }
    /// Bruut may save dietary water. Apple does say this for writing.
    func isAuthorized() -> Bool
    /// Asks for dietary water, write only, and nothing else. True when allowed.
    func requestAuthorization() async -> Bool
    /// Saves one sample for one entry. Its UUID, or nil when nothing was saved.
    func save(milliliters: Double, at date: Date, entryID: UUID) async -> UUID?
    /// Deletes the sample Bruut saved. True when it's gone (or was already).
    func delete(sampleID: UUID) async -> Bool
}

/// Apple Health on the phone: one dietary-water sample per entry.
struct HealthKitWaterSync: WaterHealthSync {
    private let store = HKHealthStore()
    private let water = HKQuantityType(.dietaryWater)
    private static let log = Logger(subsystem: "com.skyhuddle.bruut", category: "water")

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    func isAuthorized() -> Bool {
        guard ExternalAccess.adultConfirmed, isAvailable else { return false }
        return store.authorizationStatus(for: water) == .sharingAuthorized
    }

    func requestAuthorization() async -> Bool {
        guard ExternalAccess.adultConfirmed, isAvailable else { return false }
        let share: Set<HKSampleType> = [water]
        do {
            try await store.requestAuthorization(toShare: share, read: [])
        } catch {
            Self.log.error("Water authorization failed.")
            return false
        }
        return isAuthorized()
    }

    func save(milliliters: Double, at date: Date, entryID: UUID) async -> UUID? {
        guard isAuthorized() else { return nil }
        let quantity = HKQuantity(unit: .literUnit(with: .milli), doubleValue: milliliters)
        // The sync identifier ties the sample to the entry: a later save for
        // the same entry with a higher version replaces it in Health, so an
        // edit can never leave two.
        let version = Int(Date().timeIntervalSince1970 * 1000)
        let metadata: [String: Any] = [
            HKMetadataKeySyncIdentifier: "bruut.water." + entryID.uuidString,
            HKMetadataKeySyncVersion: version,
        ]
        let sample = HKQuantitySample(type: water, quantity: quantity, start: date, end: date, metadata: metadata)
        let sampleID = sample.uuid
        do {
            try await store.save(sample)
            return sampleID
        } catch {
            Self.log.error("Couldn't save water to Health.")
            return nil
        }
    }

    func delete(sampleID: UUID) async -> Bool {
        guard isAuthorized() else { return false }
        let match = HKQuery.predicateForObject(with: sampleID)
        let query = HKSampleQueryDescriptor(predicates: [.quantitySample(type: water, predicate: match)],
                                            sortDescriptors: [SortDescriptor(\.startDate)])
        do {
            let found = try await query.result(for: store)
            if found.isEmpty { return true }
            guard ExternalAccess.adultConfirmed, !Task.isCancelled else { return false }
            try await store.delete(found)
            return true
        } catch {
            Self.log.error("Couldn't delete water from Health.")
            return false
        }
    }
}

/// No Health: UI tests, and the unit-test host. Everything stays local.
struct OfflineWaterSync: WaterHealthSync {
    var isAvailable: Bool { false }
    func isAuthorized() -> Bool { false }
    func requestAuthorization() async -> Bool { false }
    func save(milliliters: Double, at date: Date, entryID: UUID) async -> UUID? { nil }
    func delete(sampleID: UUID) async -> Bool { false }
}
