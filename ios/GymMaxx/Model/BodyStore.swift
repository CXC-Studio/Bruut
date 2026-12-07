import Foundation
import Observation
import os

/// Saving weight, body fat and waist to Apple Health.
nonisolated enum BodyHealthStatus: String, Sendable {
    /// Not turned on.
    case off
    /// Turned on and allowed: what you log is saved to Health too.
    case on
    /// Turned on, but Health doesn't allow it. Settings > Health > Bruut.
    case denied
    /// No Health on this device (or a UI test). Everything stays in Bruut.
    case unavailable
}

/// Your body: the weigh-ins and measurements you log in Bruut, merged with
/// what Apple Health has from every other app and scale. The one source for
/// Health › Body, and through `BodyNumbers` for everything else that uses
/// body weight (calorie maths, strength scores, the body weight badges).
///
/// - Entries are kept in UserDefaults through `HistoryStore` under
///   `bodyWeightEntries` and `bodyMeasurementEntries` (versioned, with a
///   backup, never written over when unreadable). Weights are kilograms,
///   lengths centimetres, body fat percent; `units` only changes display.
/// - Health is read whole on `refresh()`. A Health sample is shown unless
///   it's one Bruut saved for an entry you still have, or it matches an
///   entry within two minutes and 0.05 kg (see `BodyMerge`).
/// - With "Save to Apple Health" on, each weigh-in, body fat and waist you
///   log, edit or delete is kept in step there. Other sites stay in Bruut.
/// - The goal weight is the one Your Numbers uses (`BodyKeys.goalWeight`,
///   in pounds), so setting it in either place sets both.
/// - Under -uiTesting the store shows sample data and writes nothing.
@MainActor
@Observable
final class BodyStore {
    static let shared: BodyStore = {
        // The walk's phone with no weigh-ins (-bodyNone) sees the empty store.
        if Motion.uiTesting {
            return BodyStore(health: OfflineBodySync(),
                             seed: ProcessInfo.processInfo.arguments.contains("-bodyNone") ? .empty : .sample)
        }
        // The unit tests run inside the app: never touch its real storage.
        if GymMaxxApp.hostsUnitTests { return BodyStore(health: OfflineBodySync(), seed: .empty) }
        let store = BodyStore()
        store.didChange = { BodyNumbers.shared.restack() }
        return store
    }()

    /// Data that's shown and never saved.
    nonisolated enum Seed: Sendable { case empty, sample }

    // Storage keys.
    static let weightsKey = "bodyWeightEntries"
    static let measurementsKey = "bodyMeasurementEntries"
    static let healthSyncKey = "bodyHealthSync"
    /// Your trend when you set the goal, in kg, for the progress bar.
    static let goalStartKey = "bodyGoalStartKg"

    /// The shape of the saved entries. Raise it when an entry changes in a
    /// way older builds can't read.
    static let version = 1

    private static let log = Logger(subsystem: "com.skyhuddle.bruut", category: "body")

    /// Weigh-ins you logged, oldest first.
    private(set) var weights: [WeightEntry] = []
    /// Measurements you logged, oldest first.
    private(set) var measurements: [MeasurementEntry] = []
    /// What Apple Health had at the last read, every app.
    private(set) var healthSamples: [HealthBodySample] = []
    /// The first Health read has come back, with or without data.
    private(set) var loaded = false
    private(set) var healthStatus: BodyHealthStatus = .off

    /// Weigh-ins, yours and Health's, each once, oldest first.
    private(set) var readings: [BodyReading] = []
    /// One per day with a weigh-in: the day's mean and the trend after it.
    private(set) var trendDays: [TrendDay] = []
    /// Each site's readings, yours and Health's, oldest first. Only sites
    /// with at least one.
    private(set) var siteReadings: [BodySite: [BodyReading]] = [:]
    /// Goes up by one with every change. Watch it to animate.
    private(set) var changeCount = 0

    let isDemo: Bool
    /// The screenshot walk's sample shows "Save to Apple Health" on, as
    /// the mockups do. Nothing is ever written to Health in a demo.
    private let demoHealthOn: Bool
    let units: BodyUnits
    let calendar: Calendar
    private let defaults: UserDefaults
    private let clock: () -> Date
    private let health: any BodyHealthSync
    private let weightHistory: HistoryStore<WeightEntry>
    private let measurementHistory: HistoryStore<MeasurementEntry>
    /// Demo goal, kept in memory.
    private var demoGoal: Double?

    /// Called after every change, so `BodyNumbers` picks it up.
    @ObservationIgnored var didChange: (@MainActor () -> Void)?
    @ObservationIgnored private var syncTasks: [UUID: Task<Void, Never>] = [:]

    init(defaults: UserDefaults = .standard,
         calendar: Calendar = .autoupdatingCurrent,
         units: BodyUnits = .app,
         now: @escaping () -> Date = { Date() },
         health: (any BodyHealthSync)? = nil,
         seed: Seed? = nil) {
        self.defaults = defaults
        self.calendar = calendar
        self.units = units
        self.clock = now
        if let health {
            self.health = health
        } else {
            self.health = HealthKitBodySync()
        }
        self.isDemo = seed != nil
        if case .sample? = seed { self.demoHealthOn = true } else { self.demoHealthOn = false }
        self.weightHistory = HistoryStore<WeightEntry>(key: Self.weightsKey, version: Self.version, defaults: defaults, log: Self.log)
        self.measurementHistory = HistoryStore<MeasurementEntry>(key: Self.measurementsKey, version: Self.version, defaults: defaults, log: Self.log)

        switch seed {
        case .sample?:
            let demo = Self.demo(now: now(), calendar: calendar)
            weights = demo.weights
            measurements = demo.measurements
            demoGoal = demo.goal
            loaded = true
        case .empty?:
            loaded = true
        case nil:
            weights = weightHistory.load()
                .filter { BodyLimits.isValidWeight($0.kilograms) }
                .sorted { $0.date < $1.date }
            measurements = measurementHistory.load()
                .filter { BodyLimits.isValid($0.value, site: $0.site) }
                .sorted { $0.date < $1.date }
        }
        healthStatus = currentHealthStatus()
        rebuild(notify: false)
    }

    // MARK: Reading

    /// Reads Apple Health again. Keeps what it had when Health can't be read.
    func refresh() async {
        defer { loaded = true }
        refreshHealthStatus()
        guard !isDemo, health.isAvailable else { return }
        guard let samples = await health.read() else { return }
        healthSamples = samples
        rebuild()
    }

    /// Reads Health once, for callers that only need it loaded.
    func refreshIfNeeded() async {
        if !loaded { await refresh() }
    }

    var hasWeights: Bool { !readings.isEmpty }
    var latest: BodyReading? { readings.last }
    /// Trend weight now, kg.
    var trend: Double? { trendDays.last?.trend }

    /// Trend change over the last `days`, kg. Nil when the history is shorter.
    func change(over days: Int) -> Double? { BodyTrend.change(over: days, in: trendDays, calendar: calendar) }

    /// Trend change a week, kg.
    var weeklyRate: Double? { BodyTrend.weeklyRate(trendDays, calendar: calendar) }

    /// The trend on the day of `date`, kg.
    func trend(on date: Date) -> Double? { BodyTrend.trend(on: date, in: trendDays, calendar: calendar) }

    /// The weigh-in before `reading`, for "change since last".
    func previous(before reading: BodyReading) -> BodyReading? {
        guard let i = readings.firstIndex(of: reading), i > 0 else { return nil }
        return readings[i - 1]
    }

    func weight(_ id: UUID) -> WeightEntry? { weights.first { $0.id == id } }
    func measurement(_ id: UUID) -> MeasurementEntry? { measurements.first { $0.id == id } }

    // MARK: Sites

    var hasMeasurements: Bool { !siteReadings.isEmpty }

    func readings(for site: BodySite) -> [BodyReading] { siteReadings[site] ?? [] }
    func latest(_ site: BodySite) -> BodyReading? { siteReadings[site]?.last }

    /// The latest value against the one before it. Nil with fewer than two.
    func lastChange(_ site: BodySite) -> Double? {
        guard let r = siteReadings[site], r.count >= 2 else { return nil }
        return r[r.count - 1].value - r[r.count - 2].value
    }

    /// Parts with at least one reading, in body order.
    var loggedParts: [BodyPart] {
        BodyPart.allCases.filter { part in part.sites.contains { siteReadings[$0] != nil } }
    }

    // MARK: Goal

    /// Your goal weight in kg, when you've set one.
    var goal: Double? {
        if isDemo { return demoGoal }
        guard defaults.object(forKey: BodyKeys.goalWeight) != nil else { return nil }
        let kg = defaults.double(forKey: BodyKeys.goalWeight) * BodyUnits.kgPerLb
        return BodyLimits.goalKilograms.contains(kg) ? kg : nil
    }

    /// Where the goal's progress bar starts: your trend when you set it.
    var goalStart: Double? {
        guard goal != nil else { return nil }
        if !isDemo, defaults.object(forKey: Self.goalStartKey) != nil {
            let kg = defaults.double(forKey: Self.goalStartKey)
            if BodyLimits.isValidWeight(kg) { return kg }
        }
        return trendDays.first?.trend
    }

    var goalDirection: BodyGoalDirection? {
        guard let goal, let trend else { return nil }
        return BodyGoalDirection.from(goal: goal, current: trend)
    }

    func tone(_ change: Double) -> BodyChangeTone { BodyChangeTone.of(change, direction: goalDirection) }

    /// Sets the goal weight (kg), or clears it with nil. False when it's
    /// out of range.
    @discardableResult
    func setGoal(_ kg: Double?) -> Bool {
        guard let kg else {
            if isDemo { demoGoal = nil } else {
                defaults.removeObject(forKey: BodyKeys.goalWeight)
                defaults.removeObject(forKey: Self.goalStartKey)
            }
            rebuild()
            return true
        }
        guard kg.isFinite, BodyLimits.goalKilograms.contains(kg) else { return false }
        if isDemo {
            demoGoal = kg
        } else {
            // Your Numbers keeps the goal in pounds.
            defaults.set(kg / BodyUnits.kgPerLb, forKey: BodyKeys.goalWeight)
            if let trend { defaults.set(trend, forKey: Self.goalStartKey) } else { defaults.removeObject(forKey: Self.goalStartKey) }
        }
        rebuild()
        return true
    }

    // MARK: Weigh-ins

    /// Logs a weigh-in. Nil when the weight or date is out of range.
    @discardableResult
    func addWeight(kilograms: Double, at date: Date? = nil) -> WeightEntry? {
        let when = date ?? clock()
        guard BodyLimits.isValidWeight(kilograms), BodyLimits.isValidDate(when, now: clock()) else { return nil }
        let entry = WeightEntry(date: when, kilograms: kilograms)
        insert(entry)
        persistWeights()
        rebuild()
        saveToHealth(.mass, entryID: entry.id, value: kilograms, date: when)
        return entry
    }

    /// Changes a weigh-in. False when it's gone or the new values are out of range.
    @discardableResult
    func updateWeight(_ id: UUID, kilograms: Double? = nil, date: Date? = nil) -> Bool {
        guard let i = weights.firstIndex(where: { $0.id == id }) else { return false }
        var e = weights[i]
        if let kilograms { e.kilograms = kilograms }
        if let date { e.date = date }
        guard BodyLimits.isValidWeight(e.kilograms), BodyLimits.isValidDate(e.date, now: clock()) else { return false }
        guard e != weights[i] else { return true }
        let oldSample = e.healthSampleID
        e.healthSampleID = nil
        weights.remove(at: i)
        insert(e)
        persistWeights()
        rebuild()
        if let oldSample { deleteFromHealth(.mass, sampleID: oldSample) }
        saveToHealth(.mass, entryID: e.id, value: e.kilograms, date: e.date)
        return true
    }

    @discardableResult
    func deleteWeight(_ id: UUID) -> Bool {
        guard let i = weights.firstIndex(where: { $0.id == id }) else { return false }
        let old = weights.remove(at: i)
        forgetHealthSamples(entryID: id, sampleID: old.healthSampleID)
        persistWeights()
        rebuild()
        if let s = old.healthSampleID { deleteFromHealth(.mass, sampleID: s) }
        return true
    }

    // MARK: Measurements

    /// Logs any subset of sites at one time. Values are stored units (cm,
    /// or % for body fat); out-of-range ones are skipped. The entries saved.
    @discardableResult
    func addMeasurements(_ values: [BodySite: Double], at date: Date? = nil) -> [MeasurementEntry] {
        let when = date ?? clock()
        guard BodyLimits.isValidDate(when, now: clock()) else { return [] }
        let made = BodySite.allCases.compactMap { site -> MeasurementEntry? in
            guard let v = values[site], BodyLimits.isValid(v, site: site) else { return nil }
            return MeasurementEntry(date: when, site: site, value: v)
        }
        guard !made.isEmpty else { return [] }
        for e in made { insert(e) }
        persistMeasurements()
        rebuild()
        for e in made { if let kind = e.site.healthKind { saveToHealth(kind, entryID: e.id, value: e.value, date: e.date) } }
        return made
    }

    @discardableResult
    func updateMeasurement(_ id: UUID, value: Double? = nil, date: Date? = nil) -> Bool {
        guard let i = measurements.firstIndex(where: { $0.id == id }) else { return false }
        var e = measurements[i]
        if let value { e.value = value }
        if let date { e.date = date }
        guard BodyLimits.isValid(e.value, site: e.site), BodyLimits.isValidDate(e.date, now: clock()) else { return false }
        guard e != measurements[i] else { return true }
        let oldSample = e.healthSampleID
        e.healthSampleID = nil
        measurements.remove(at: i)
        insert(e)
        persistMeasurements()
        rebuild()
        if let kind = e.site.healthKind {
            if let oldSample { deleteFromHealth(kind, sampleID: oldSample) }
            saveToHealth(kind, entryID: e.id, value: e.value, date: e.date)
        }
        return true
    }

    @discardableResult
    func deleteMeasurement(_ id: UUID) -> Bool {
        guard let i = measurements.firstIndex(where: { $0.id == id }) else { return false }
        let old = measurements.remove(at: i)
        forgetHealthSamples(entryID: id, sampleID: old.healthSampleID)
        persistMeasurements()
        rebuild()
        if let kind = old.site.healthKind, let s = old.healthSampleID { deleteFromHealth(kind, sampleID: s) }
        return true
    }

    // MARK: Apple Health

    var healthSyncEnabled: Bool { healthStatus == .on }
    var healthAvailable: Bool { !isDemo && health.isAvailable }

    /// Turns on "Save to Apple Health": asks for weight, body fat and waist,
    /// then saves what you logged that isn't there yet. False when Health is
    /// unavailable or the user said no; Body still works in Bruut.
    @discardableResult
    func enableHealthSync() async -> Bool {
        guard !isDemo, health.isAvailable else {
            healthStatus = .unavailable
            return false
        }
        let granted = await health.requestAuthorization()
        defaults.set(true, forKey: Self.healthSyncKey)
        healthStatus = granted ? .on : .denied
        if granted {
            for e in weights where e.healthSampleID == nil {
                saveToHealth(.mass, entryID: e.id, value: e.kilograms, date: e.date)
            }
            for e in measurements where e.healthSampleID == nil {
                if let kind = e.site.healthKind { saveToHealth(kind, entryID: e.id, value: e.value, date: e.date) }
            }
        }
        await refresh()
        return granted
    }

    /// Stops saving. What's in Health stays there.
    func disableHealthSync() {
        if !isDemo { defaults.set(false, forKey: Self.healthSyncKey) }
        healthStatus = currentHealthStatus()
    }

    /// Re-reads whether Health allows saving, after a visit to Settings.
    func refreshHealthStatus() {
        let s = currentHealthStatus()
        if s != healthStatus { healthStatus = s }
    }

    /// Waits for Health saves and deletions in flight. For tests.
    func waitForHealthSync() async {
        while let first = syncTasks.first {
            await first.value.value
            syncTasks[first.key] = nil
        }
    }

    // MARK: Erase

    /// Erase all data. What Bruut saved to Apple Health stays there.
    func eraseAll() {
        weights = []
        measurements = []
        healthSamples = []
        demoGoal = nil
        if !isDemo {
            weightHistory.remove()
            measurementHistory.remove()
            for key in [Self.healthSyncKey, Self.goalStartKey] { defaults.removeObject(forKey: key) }
        }
        healthStatus = currentHealthStatus()
        rebuild()
    }

    // MARK: - BodyNumbers

    /// Health's numbers with yours on top: trend weight, its weekly slope
    /// and the days of weigh-ins come from every weigh-in, logged or from
    /// Health; body fat is the newest of either. Unchanged with no weigh-ins.
    func overlay(_ s: BodyStats) -> BodyStats {
        var out = s
        if let t = trendDays.last {
            out.weightLb = t.trend / BodyUnits.kgPerLb
            let today = calendar.startOfDay(for: clock())
            let from = calendar.date(byAdding: .day, value: -28, to: today) ?? today
            let recent = readings.filter { $0.date >= from }
            out.trendPerWeek = BodyMath.slopePerWeek(recent.map { ($0.date, $0.value / BodyUnits.kgPerLb) })
            let weighDays = Set(recent.map { calendar.startOfDay(for: $0.date) }).count
            out.days = min(s.foodDays, weighDays >= 6 ? s.foodDays : 0)
        }
        if let fat = siteReadings[.bodyFat]?.last {
            out.bodyFat = fat.value
            out.bodyFatSource = fat.sourceName
        }
        return out
    }

    // MARK: - Private

    private func insert(_ e: WeightEntry) {
        let i = weights.firstIndex { $0.date > e.date } ?? weights.endIndex
        weights.insert(e, at: i)
    }

    private func insert(_ e: MeasurementEntry) {
        let i = measurements.firstIndex { $0.date > e.date } ?? measurements.endIndex
        measurements.insert(e, at: i)
    }

    private func rebuild(notify: Bool = true) {
        let massSamples = healthSamples.filter { $0.kind == .mass }
        readings = BodyMerge.merge(logged: weights.map { (id: $0.id, date: $0.date, value: $0.kilograms) },
                                   health: massSamples, tolerance: BodyMerge.sameKilograms)
        trendDays = BodyTrend.days(readings, calendar: calendar)
        var sites: [BodySite: [BodyReading]] = [:]
        for site in BodySite.allCases {
            let mine = measurements.filter { $0.site == site }.map { (id: $0.id, date: $0.date, value: $0.value) }
            var theirs: [HealthBodySample] = []
            var tolerance = BodyMerge.sameCentimetres
            if let kind = site.healthKind {
                theirs = healthSamples.filter { $0.kind == kind }
                tolerance = BodyMerge.tolerance(for: kind)
            }
            let merged = BodyMerge.merge(logged: mine, health: theirs, tolerance: tolerance)
            if !merged.isEmpty { sites[site] = merged }
        }
        siteReadings = sites
        changeCount += 1
        if notify { didChange?() }
    }

    @discardableResult
    private func persistWeights() -> Bool {
        guard !isDemo else { return true }
        let ok = weightHistory.save(weights)
        if !ok { Self.log.error("Weigh-ins weren't saved") }
        return ok
    }

    @discardableResult
    private func persistMeasurements() -> Bool {
        guard !isDemo else { return true }
        let ok = measurementHistory.save(measurements)
        if !ok { Self.log.error("Measurements weren't saved") }
        return ok
    }

    private func currentHealthStatus() -> BodyHealthStatus {
        if isDemo { return demoHealthOn ? .on : .unavailable }
        if !health.isAvailable { return .unavailable }
        guard defaults.bool(forKey: Self.healthSyncKey) else { return .off }
        return health.canSave(.mass) ? .on : .denied
    }

    /// A deleted entry's own sample stops counting at once, before the
    /// deletion in Health lands.
    private func forgetHealthSamples(entryID: UUID, sampleID: UUID?) {
        healthSamples.removeAll { $0.entryID == entryID || (sampleID != nil && $0.id == sampleID) }
    }

    /// Saves one sample for an entry and keeps its UUID on the entry. If the
    /// entry changed or went while saving, the sample is deleted again.
    private func saveToHealth(_ kind: BodyHealthKind, entryID: UUID, value: Double, date: Date) {
        guard healthSyncEnabled, !isDemo else { return }
        let token = UUID()
        syncTasks[token] = Task { [weak self] in
            guard let self else { return }
            if let sample = await self.health.save(kind, value: value, at: date, entryID: entryID) {
                self.attach(sample, kind: kind, entryID: entryID, value: value, date: date)
            }
            self.syncTasks[token] = nil
        }
    }

    private func attach(_ sample: UUID, kind: BodyHealthKind, entryID: UUID, value: Double, date: Date) {
        if kind == .mass, let i = weights.firstIndex(where: { $0.id == entryID }),
           weights[i].kilograms == value, weights[i].date == date {
            weights[i].healthSampleID = sample
            persistWeights()
            return
        }
        if kind != .mass, let i = measurements.firstIndex(where: { $0.id == entryID }),
           measurements[i].value == value, measurements[i].date == date {
            measurements[i].healthSampleID = sample
            persistMeasurements()
            return
        }
        deleteFromHealth(kind, sampleID: sample)
    }

    private func deleteFromHealth(_ kind: BodyHealthKind, sampleID: UUID) {
        guard !isDemo else { return }
        let token = UUID()
        syncTasks[token] = Task { [weak self] in
            guard let self else { return }
            _ = await self.health.delete(kind, sampleID: sampleID)
            self.syncTasks[token] = nil
        }
    }

    // MARK: - Demo

    /// Three months of a slow cut, for UI tests and screenshots only.
    static func demo(now: Date, calendar: Calendar) -> (weights: [WeightEntry], measurements: [MeasurementEntry], goal: Double) {
        let today = calendar.startOfDay(for: now)
        var weights: [WeightEntry] = []
        // The mockup's cut (health.html, Body): about 0.6 lb a week down a
        // straight line, scattered a pound either way, so the trend ends near
        // 184.2 with 178 still to go. Today isn't weighed yet; yesterday was
        // 184.6, so the log sheet opens on it.
        for back in stride(from: 92, through: 1, by: -1) {
            // Skips about one morning in six, like a real log.
            if back % 6 == 4 { continue }
            guard let day = calendar.date(byAdding: .day, value: -back, to: today),
                  let at = calendar.date(bySettingHour: 7, minute: 10 + (back * 7) % 40, second: 0, of: day) else { continue }
            let drift = 191.1 - Double(92 - back) * 0.085
            let wobble = sin(Double(back) * 12.9898) * 43_758.5453
            let noise = (wobble - wobble.rounded(.down) - 0.5) * 2.0
            let lb = back == 1 ? 184.6 : (drift + noise)
            weights.append(WeightEntry(date: at, kilograms: (lb * 10).rounded() / 10 * BodyUnits.kgPerLb))
        }
        var measurements: [MeasurementEntry] = []
        // Centimetres; the last two sessions are the mockup's tiles in
        // inches (waist 33.5, body fat 17.8, arms 15.3 and 15.4, chest 42.0).
        let sessions: [(Int, [BodySite: Double])] = [
            (84, [.bodyFat: 19.4, .neck: 40.6, .shoulders: 124.5, .chest: 104.9, .leftArm: 37.8, .rightArm: 38.1, .waist: 88.4, .hips: 101.6, .leftThigh: 60.2, .rightThigh: 60.5]),
            (56, [.bodyFat: 18.8, .neck: 40.4, .chest: 105.2, .leftArm: 38.1, .rightArm: 38.4, .waist: 87.6, .hips: 100.8]),
            (28, [.bodyFat: 18.2, .neck: 40.1, .shoulders: 124.8, .chest: 105.92, .leftArm: 38.35, .rightArm: 38.61, .waist: 86.36, .hips: 100.1, .leftThigh: 59.6, .rightThigh: 59.9]),
            (5, [.bodyFat: 17.8, .neck: 39.9, .shoulders: 125.2, .chest: 106.68, .leftArm: 38.86, .rightArm: 39.12, .waist: 85.09, .hips: 99.4, .leftThigh: 59.3, .rightThigh: 59.5]),
        ]
        for (back, values) in sessions {
            guard let day = calendar.date(byAdding: .day, value: -back, to: today),
                  let at = calendar.date(bySettingHour: 7, minute: 20, second: 0, of: day) else { continue }
            for site in BodySite.allCases {
                if let v = values[site] { measurements.append(MeasurementEntry(date: at, site: site, value: v)) }
            }
        }
        return (weights, measurements, 178 * BodyUnits.kgPerLb)
    }
}
