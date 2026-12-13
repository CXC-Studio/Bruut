import Foundation
import HealthKit
import os

/// Apple Health for Progress › Body: reads every app's weigh-ins, body fat
/// and waist, and saves the ones you log in Bruut when you turn on "Save to
/// Apple Health". Other sites (neck, arms and the rest) have no Health
/// type and stay in Bruut.
///
/// Unit tests pass a fake; UI tests and the unit-test host pass
/// `OfflineBodySync`.
@MainActor
protocol BodyHealthSync {
    /// Health exists on this device.
    var isAvailable: Bool { get }
    /// Bruut may save this type. Apple does say this for writing.
    func canSave(_ kind: BodyHealthKind) -> Bool
    /// Asks to read and save weight, body fat and waist. True when saving
    /// weight is allowed.
    func requestAuthorization() async -> Bool
    /// Saves one sample for one entry. Its UUID, or nil when nothing was saved.
    func save(_ kind: BodyHealthKind, value: Double, at date: Date, entryID: UUID) async -> UUID?
    /// Deletes a sample Bruut saved. True when it's gone (or was already).
    func delete(_ kind: BodyHealthKind, sampleID: UUID) async -> Bool
    /// Every sample of the three types, any app. Nil when Health couldn't
    /// be read; empty when there's nothing (or reading wasn't allowed:
    /// Apple doesn't say which).
    func read() async -> [HealthBodySample]?
}

/// Apple Health on the phone.
struct HealthKitBodySync: BodyHealthSync {
    private let store = HKHealthStore()
    private static let log = Logger(subsystem: "com.skyhuddle.bruut", category: "body")

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    private static func type(_ kind: BodyHealthKind) -> HKQuantityType {
        switch kind {
        case .mass: HKQuantityType(.bodyMass)
        case .bodyFat: HKQuantityType(.bodyFatPercentage)
        case .waist: HKQuantityType(.waistCircumference)
        }
    }

    private static func unit(_ kind: BodyHealthKind) -> HKUnit {
        switch kind {
        case .mass: .gramUnit(with: .kilo)
        case .bodyFat: .percent()
        case .waist: .meterUnit(with: .centi)
        }
    }

    /// Health keeps body fat as 0 to 1; Bruut as 0 to 100.
    private static func toHealth(_ value: Double, _ kind: BodyHealthKind) -> Double {
        kind == .bodyFat ? value / 100 : value
    }

    private static func fromHealth(_ value: Double, _ kind: BodyHealthKind) -> Double {
        kind == .bodyFat ? value * 100 : value
    }

    func canSave(_ kind: BodyHealthKind) -> Bool {
        guard ExternalAccess.adultConfirmed, isAvailable else { return false }
        return store.authorizationStatus(for: Self.type(kind)) == .sharingAuthorized
    }

    func requestAuthorization() async -> Bool {
        guard ExternalAccess.adultConfirmed, isAvailable else { return false }
        let types: Set<HKQuantityType> = Set(BodyHealthKind.allCases.map(Self.type))
        let share: Set<HKSampleType> = Set(types.map { $0 as HKSampleType })
        let read: Set<HKObjectType> = Set(types.map { $0 as HKObjectType })
        do {
            try await store.requestAuthorization(toShare: share, read: read)
        } catch {
            Self.log.error("Body authorization failed.")
            return false
        }
        return canSave(.mass)
    }

    func save(_ kind: BodyHealthKind, value: Double, at date: Date, entryID: UUID) async -> UUID? {
        guard canSave(kind) else { return nil }
        let quantity = HKQuantity(unit: Self.unit(kind), doubleValue: Self.toHealth(value, kind))
        // The sync identifier ties the sample to the entry: a later save
        // for the same entry with a higher version replaces it in Health,
        // so an edit never leaves two. Reading it back says which entry a
        // sample belongs to, so it isn't counted twice.
        let metadata: [String: Any] = [
            HKMetadataKeySyncIdentifier: BodyMerge.syncIdentifier(entryID),
            HKMetadataKeySyncVersion: Int(Date().timeIntervalSince1970 * 1000),
            HKMetadataKeyWasUserEntered: true,
        ]
        let sample = HKQuantitySample(type: Self.type(kind), quantity: quantity, start: date, end: date, metadata: metadata)
        let sampleID = sample.uuid
        do {
            try await store.save(sample)
            return sampleID
        } catch {
            Self.log.error("Couldn’t save an Apple Health measurement.")
            return nil
        }
    }

    func delete(_ kind: BodyHealthKind, sampleID: UUID) async -> Bool {
        guard canSave(kind) else { return false }
        let match = HKQuery.predicateForObject(with: sampleID)
        let query = HKSampleQueryDescriptor(predicates: [.quantitySample(type: Self.type(kind), predicate: match)],
                                            sortDescriptors: [SortDescriptor(\.startDate)])
        do {
            let found = try await query.result(for: store)
            if found.isEmpty { return true }
            guard ExternalAccess.adultConfirmed, !Task.isCancelled else { return false }
            try await store.delete(found)
            return true
        } catch {
            Self.log.error("Couldn’t delete an Apple Health measurement.")
            return false
        }
    }

    func read() async -> [HealthBodySample]? {
        guard isAvailable else { return [] }
        var out: [HealthBodySample] = []
        for kind in BodyHealthKind.allCases {
            guard ExternalAccess.adultConfirmed, !Task.isCancelled, HealthAccess.shared.bodyAsked
                    || UserDefaults.standard.bool(forKey: BodyStore.healthSyncKey) else { return nil }
            let query = HKSampleQueryDescriptor(predicates: [.quantitySample(type: Self.type(kind), predicate: nil)],
                                                sortDescriptors: [SortDescriptor(\.startDate)])
            do {
                let samples = try await query.result(for: store)
                let unit = Self.unit(kind)
                for s in samples {
                    let v = Self.fromHealth(s.quantity.doubleValue(for: unit), kind)
                    guard v.isFinite, v > 0 else { continue }
                    out.append(HealthBodySample(id: s.uuid, kind: kind, date: s.startDate, value: v,
                                                source: s.sourceRevision.source.name,
                                                entryID: BodyMerge.entryID(fromSyncIdentifier: s.metadata?[HKMetadataKeySyncIdentifier] as? String)))
                }
            } catch {
                Self.log.error("Couldn’t read an Apple Health measurement.")
                return nil
            }
        }
        return out
    }
}

/// No Health: UI tests and the unit-test host. Everything stays local.
struct OfflineBodySync: BodyHealthSync {
    var isAvailable: Bool { false }
    func canSave(_ kind: BodyHealthKind) -> Bool { false }
    func requestAuthorization() async -> Bool { false }
    func save(_ kind: BodyHealthKind, value: Double, at date: Date, entryID: UUID) async -> UUID? { nil }
    func delete(_ kind: BodyHealthKind, sampleID: UUID) async -> Bool { false }
    func read() async -> [HealthBodySample]? { [] }
}
