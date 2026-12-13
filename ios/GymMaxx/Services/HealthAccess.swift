import Foundation
import HealthKit
import Observation

/// Scopes for the optional step connection. Workout export and body
/// measurements have separate controls, with separate system requests.
enum HealthAsk: String, CaseIterable {
    case steps, distance, flights
    static let read = allCases
    static let save: [HealthAsk] = []

    var objectType: HKObjectType {
        switch self {
        case .steps: HKQuantityType(.stepCount)
        case .distance: HKQuantityType(.distanceWalkingRunning)
        case .flights: HKQuantityType(.flightsClimbed)
        }
    }
}

/// V8 asked about all three scopes together. Keep this fact on upgrade.
/// The system alone determines actual authorization. A new steps request
/// cannot switch on sharing workouts or importing body measurements.
nonisolated enum HealthRequest: String, CaseIterable {
    case steps, body, workouts

    var key: String { "healthRequestV2." + rawValue }
    func requested(in defaults: UserDefaults) -> Bool {
        (defaults.object(forKey: key) as? Bool) ?? defaults.bool(forKey: "healthAsked")
    }
}

@Observable
final class HealthAccess {
    static let shared = HealthAccess()
    private(set) var asked = HealthRequest.steps.requested(in: .standard)
    private(set) var bodyAsked = HealthRequest.body.requested(in: .standard)
    private(set) var workoutsAsked = HealthRequest.workouts.requested(in: .standard)
    private(set) var workoutsAllowed = false
    private(set) var readFailed = false
    @ObservationIgnored private(set) var epoch = UUID()
    var healthAvailable: Bool { Motion.uiTesting || HKHealthStore.isHealthDataAvailable() }
    var needsAccess: Bool { !asked && healthAvailable }

    func forgetHealthRequest() {
        disconnect()
        asked = false
        bodyAsked = false
        workoutsAsked = false
        for scope in HealthRequest.allCases { UserDefaults.standard.removeObject(forKey: scope.key) }
        UserDefaults.standard.removeObject(forKey: "healthAsked")
        TrainingMode.store?.removeObject(forKey: TrainingMode.stepsRequestKey)
    }

    func disconnect() {
        epoch = UUID()
        clearCachedReadings()
    }

    func clearCachedReadings() {
        workoutsAllowed = false
        readFailed = false
    }

    func refresh() async {
        guard ExternalAccess.adultConfirmed else { clearCachedReadings(); return }
        if asked { TrainingMode.store?.set(true, forKey: TrainingMode.stepsRequestKey) }
        workoutsAllowed = canWriteWorkout
    }

    var canWriteWorkout: Bool {
        guard ExternalAccess.adultConfirmed, workoutsAsked, healthAvailable, !Motion.uiTesting else { return false }
        return HKHealthStore().authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized
    }

    func connect() async {
        guard ExternalAccess.adultConfirmed, healthAvailable else { return }
        let ticket = epoch
        do {
            if !Motion.uiTesting { try await HealthKitSteps().requestAccess() }
        } catch {
            if ticket == epoch { readFailed = true }
            return
        }
        guard ticket == epoch, ExternalAccess.adultConfirmed, !Task.isCancelled else { return }
        readFailed = false
        asked = true
        UserDefaults.standard.set(true, forKey: HealthRequest.steps.key)
        TrainingMode.store?.set(true, forKey: TrainingMode.stepsRequestKey)
        StepsWake.start()
    }

    func connectBody() async {
        guard ExternalAccess.adultConfirmed, healthAvailable, !Motion.uiTesting else { return }
        let ticket = epoch
        let read: Set<HKObjectType> = [HKQuantityType(.bodyMass), HKQuantityType(.bodyFatPercentage),
                                       HKQuantityType(.waistCircumference)]
        do { try await HKHealthStore().requestAuthorization(toShare: [], read: read) }
        catch { return }
        guard ticket == epoch, ExternalAccess.adultConfirmed, !Task.isCancelled else { return }
        bodyAsked = true
        UserDefaults.standard.set(true, forKey: HealthRequest.body.key)
    }

    func connectWorkouts() async {
        guard ExternalAccess.adultConfirmed, healthAvailable, !Motion.uiTesting else { return }
        let ticket = epoch
        do { try await HKHealthStore().requestAuthorization(toShare: [HKObjectType.workoutType()], read: []) }
        catch { return }
        guard ticket == epoch, ExternalAccess.adultConfirmed, !Task.isCancelled else { return }
        workoutsAsked = true
        UserDefaults.standard.set(true, forKey: HealthRequest.workouts.key)
        workoutsAllowed = canWriteWorkout
    }

    func disconnectWorkouts() {
        epoch = UUID()
        workoutsAllowed = false
        workoutsAsked = false
        UserDefaults.standard.set(false, forKey: HealthRequest.workouts.key)
    }
}

nonisolated struct WorkoutSyncKey: Equatable, Sendable {
    let identifier: String
    let version = 1
    init(_ id: UUID) { identifier = "bruut.workout." + id.uuidString }
}

/// One phone writer. Retrying a session uses the same HealthKit sync ID,
/// including after a process restart. A second concurrent caller awaits
/// the original result. Never use workout reads for reconciliation.
enum WorkoutSaver {
    enum Status: Equatable, Sendable { case saved, failed, waiting, localOnly }
    private static var pending: [UUID: Task<Status, Never>] = [:]

    static func save(id: UUID, start: Date, end: Date, export: WorkoutHealthExport? = nil) async -> Status {
        guard TrainingMode.adultConfirmed, !Task.isCancelled else { return .localOnly }
        if Motion.uiTesting { return ProcessInfo.processInfo.arguments.contains("-forceSyncFail") ? .failed : .saved }
        guard HealthAccess.shared.workoutsAsked else { return .localOnly }
        guard end > start, HealthAccess.shared.canWriteWorkout else { return .failed }
        if let existing = pending[id] { return await existing.value }
        let ticket = HealthAccess.shared.epoch
        let task = Task { @MainActor in
            await write(key: WorkoutSyncKey(id), start: start, end: end, export: export, ticket: ticket)
        }
        pending[id] = task
        defer { pending[id] = nil }
        return await task.value
    }

    private static func write(key: WorkoutSyncKey, start: Date, end: Date,
                              export: WorkoutHealthExport?, ticket: UUID) async -> Status {
        func current() -> Bool {
            !Task.isCancelled && HealthAccess.shared.epoch == ticket && HealthAccess.shared.canWriteWorkout
        }
        guard current() else { return .failed }
        let config = HKWorkoutConfiguration()
        config.activityType = .traditionalStrengthTraining
        config.locationType = .indoor
        let builder = HKWorkoutBuilder(healthStore: HKHealthStore(), configuration: config, device: .local())
        do {
            try await builder.beginCollection(at: start)
            guard current() else { builder.discardWorkout(); return .failed }
            try await builder.endCollection(at: end)
            guard current() else { builder.discardWorkout(); return .failed }
            var metadata: [String: Any] = [HKMetadataKeySyncIdentifier: key.identifier,
                                           HKMetadataKeySyncVersion: NSNumber(value: key.version)]
            for (name, value) in export?.metadata ?? [:] { metadata[name] = NSNumber(value: value) }
            // Do not silently retry without the mandatory deduplication metadata.
            try await builder.addMetadata(metadata)
            guard current() else { builder.discardWorkout(); return .failed }
            guard try await builder.finishWorkout() != nil, current() else { return .failed }
            return .saved
        } catch {
            builder.discardWorkout()
            return .failed
        }
    }
}
