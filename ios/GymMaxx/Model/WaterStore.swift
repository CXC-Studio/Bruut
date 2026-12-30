import Foundation
import Observation
import UIKit
import os

// MARK: - Entries and units

/// One drink. Stored in millilitres whatever the display unit, so the unit
/// can change freely without touching history.
nonisolated struct WaterEntry: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var date: Date
    var milliliters: Double
    /// The sample saved to Apple Health for this entry, when there is one.
    var healthSampleID: UUID?

    init(id: UUID = UUID(), date: Date, milliliters: Double, healthSampleID: UUID? = nil) {
        self.id = id
        self.date = date
        self.milliliters = milliliters
        self.healthSampleID = healthSampleID
    }
}

/// How an amount is rounded for display.
nonisolated enum WaterRounding: Sendable {
    /// Totals, entries, goals: whole oz, or whole ml.
    case exact
    /// Preset and quick-add labels: whole oz, or ml to the nearest 10.
    case preset
}

/// The unit amounts are shown and typed in. Storage is always millilitres.
nonisolated enum WaterUnit: String, Codable, CaseIterable, Identifiable, Sendable {
    case ounces
    case milliliters

    /// One US fluid ounce.
    static let millilitersPerOunce = 29.5735

    var id: String { rawValue }

    /// "oz" or "ml".
    var label: String {
        switch self {
        case .ounces: "oz"
        case .milliliters: "ml"
        }
    }

    /// Your drink's presets in this unit (DESIGN.md, "Quick-add size"):
    /// cup, can, glass, bottle, big bottle, jug.
    var presets: [Double] {
        switch self {
        case .ounces: [8, 12, 16, 20, 24, 32]
        case .milliliters: [250, 350, 500, 600, 750, 1_000]
        }
    }

    /// What each preset is, in the same order as `presets`.
    var presetNames: [String] {
        switch self {
        case .ounces: ["Cup", "Can", "Glass", "Bottle", "Big bottle", "Jug"]
        case .milliliters: ["Cup", "Can", "Bottle", "Tall bottle", "Big bottle", "Liter"]
        }
    }

    /// Your drink's limits in this unit: 4 to 64 oz, 100 to 2,000 ml.
    var drinkRange: ClosedRange<Double> {
        switch self {
        case .ounces: 4...64
        case .milliliters: 100...2_000
        }
    }

    /// The custom stepper's step: 1 oz or 10 ml.
    var drinkStep: Double {
        switch self {
        case .ounces: 1
        case .milliliters: 10
        }
    }

    /// A drink as its label says it: whole ounces or millilitres, and a
    /// litre or more in litres ("12 oz", "350 ml", "1 L", "1.5 L").
    func drinkLabel(_ ml: Double) -> String {
        let value = rounded(ml, style: .preset)
        if self == .milliliters, value >= 1_000 {
            return WaterUnit.litres(value) + " L"
        }
        return format(ml, style: .preset)
    }

    /// Millilitres as litres, up to two decimals: "1", "1.5", "1.25".
    static func litres(_ ml: Double) -> String {
        let l = (ml / 10).rounded() / 100
        return l.formatted(.number.precision(.fractionLength(0...2)).grouping(.never))
    }

    /// The presets in millilitres, in the same order as `presets`.
    var presetMilliliters: [Double] { presets.map { inMilliliters($0) } }

    /// 12 oz or 350 ml.
    var defaultQuickAdd: Double { presets[1] }

    /// 100 oz, or its round metric equivalent, 3000 ml.
    var defaultGoal: Double {
        switch self {
        case .ounces: 100
        case .milliliters: 3000
        }
    }

    /// Ounces in the US, millilitres everywhere else.
    static func defaultUnit(for locale: Locale) -> WaterUnit {
        locale.measurementSystem == .us ? .ounces : .milliliters
    }

    /// An amount in this unit, in millilitres.
    func inMilliliters(_ amount: Double) -> Double {
        switch self {
        case .ounces: amount * Self.millilitersPerOunce
        case .milliliters: amount
        }
    }

    /// Millilitres in this unit, unrounded.
    func amount(fromMilliliters ml: Double) -> Double {
        switch self {
        case .ounces: ml / Self.millilitersPerOunce
        case .milliliters: ml
        }
    }

    /// Millilitres in this unit, rounded the way they're shown.
    func rounded(_ ml: Double, style: WaterRounding = .exact) -> Double {
        let value = amount(fromMilliliters: ml)
        switch (self, style) {
        case (.ounces, _): return value.rounded()
        case (.milliliters, .exact): return value.rounded()
        case (.milliliters, .preset): return (value / 10).rounded() * 10
        }
    }

    /// Whether an amount meets a goal, both as they are shown. Ounces are
    /// kept as millilitres with decimals, and the same drinks added in
    /// another order can come out a hair under their own sum.
    func reached(_ ml: Double, goal: Double) -> Bool { goal > 0 && rounded(ml) >= rounded(goal) }

    /// The number alone, like "58" or "1,050".
    func number(_ ml: Double, style: WaterRounding = .exact) -> String {
        let value = rounded(ml, style: style)
        guard value.isFinite, abs(value) < 1_000_000_000 else { return "0" }
        return Int(value).formatted()
    }

    /// The number and the unit, like "58 oz" or "350 ml".
    func format(_ ml: Double, style: WaterRounding = .exact) -> String {
        number(ml, style: style) + " " + label
    }

    /// For VoiceOver, like "12 ounces" or "350 milliliters".
    func spoken(_ ml: Double, style: WaterRounding = .exact) -> String {
        let value = rounded(ml, style: style)
        let one = value == 1
        let name: String
        switch self {
        case .ounces: name = one ? "ounce" : "ounces"
        case .milliliters: name = one ? "milliliter" : "milliliters"
        }
        return number(ml, style: style) + " " + name
    }
}

/// What the last change did, for the bottle's splash. `sequence` equals the
/// store's `changeCount` when it was made.
nonisolated struct WaterChange: Equatable, Sendable {
    nonisolated enum Kind: String, Sendable {
        /// `restored`: a removal (or a reset) undone, the water put back.
        case added, edited, removed, undone, restored
    }

    let sequence: Int
    let kind: Kind
    let entryID: UUID
    /// How much today's total moved: positive for water in, negative out.
    /// Zero when the entry belongs to another day.
    let deltaMilliliters: Double
    /// The entry belongs (or belonged) to today.
    let isToday: Bool
    /// Today's fill, 0...1, before and after.
    let fromFraction: Double
    let toFraction: Double
    /// Today's progress after, uncapped.
    let progress: Double
}

/// One day of history.
nonisolated struct WaterDay: Identifiable, Hashable, Sendable {
    /// The start of the day in the calendar it was grouped with.
    let day: Date
    /// Oldest first.
    let entries: [WaterEntry]
    var id: Date { day }
    var milliliters: Double { entries.reduce(0) { $0 + $1.milliliters } }
}

/// Saving water to Apple Health.
nonisolated enum WaterHealthStatus: String, Sendable {
    /// Not turned on.
    case off
    /// Turned on and allowed: entries are saved to Health.
    case on
    /// Turned on, but Health doesn't allow it. Settings > Health > Bruut.
    case denied
    /// No Health on this device (or a UI test). Everything stays local.
    case unavailable
}

// MARK: - The store

/// Water you drank: every entry, today's total against your goal, and the
/// settings that go with it. The one source for Home, Health and the tracker.
///
/// - Entries are kept in UserDefaults through `HistoryStore` under
///   `waterEntries` (versioned, with a backup, never written over when
///   unreadable). Every entry is kept: nothing you logged is dropped on
///   save. (Until 9 Dec 2026, entries older than `retentionDays` were.)
///   `retentionDays` only bounds how far back a new entry may be dated.
/// - Days are grouped by the calendar's start of day, so DST days and a
///   time-zone change group correctly. Call `sceneDidBecomeActive()` when
///   the app comes back; the shared store also follows midnight and
///   time-zone changes while open.
/// - Under -uiTesting the store shows the `-waterOz` launch argument as
///   demo entries and writes nothing.
@MainActor
@Observable
final class WaterStore {
    static let shared: WaterStore = {
        if Motion.uiTesting {
            let ounces = WaterStore.launchArgumentOunces(ProcessInfo.processInfo.arguments) ?? 0
            return WaterStore(demoOunces: ounces, health: OfflineWaterSync())
        }
        // The unit tests run inside the app: never touch its real storage.
        if GymMaxxApp.hostsUnitTests {
            return WaterStore(demoOunces: 0, health: OfflineWaterSync())
        }
        let store = WaterStore()
        store.observeSystemClock()
        return store
    }()

    // Storage keys.
    static let entriesKey = "waterEntries"
    static let goalKey = "waterGoalMl"
    static let unitKey = "waterUnit"
    static let quickAddKey = "waterQuickAddMl"
    static let healthSyncKey = "waterHealthSync"
    static let legacyMigratedKey = "waterLegacyMigrated"
    /// The old Home and Health counter, in whole ounces, and its day.
    static let legacyCountKey = "waterOz"
    static let legacyDayKey = "waterDay"

    /// The shape of the saved entries. Raise it when `WaterEntry` changes
    /// in a way older builds can't read.
    static let version = 1

    // Limits.
    /// How far back, from the start of today, a new entry may be dated.
    /// Older entries already logged are kept.
    static let retentionDays = 400
    /// One entry: at least 1 ml, at most 5 litres (about 169 oz).
    static let entryRange: ClosedRange<Double> = 1...5_000
    /// The goal: 0.5 to 10 litres (about 17 to 338 oz). Clamped.
    static let goalRange: ClosedRange<Double> = 500...10_000
    /// An entry may be dated this far after now, for clock skew.
    static let futureTolerance: TimeInterval = 5 * 60
    /// Adds that undo can reach, newest last.
    static let undoDepth = 50

    private static let log = Logger(subsystem: "com.skyhuddle.bruut", category: "water")

    /// Every entry kept, oldest first.
    private(set) var entries: [WaterEntry] = []
    /// The start of today. Moves on with `refreshDay()`.
    private(set) var today: Date
    /// The calendar days are grouped by. The app uses the phone's,
    /// which follows time-zone changes.
    private(set) var calendar: Calendar
    private(set) var goalMilliliters: Double
    private(set) var unit: WaterUnit
    /// The preferred quick add, in millilitres.
    private(set) var quickAddMilliliters: Double
    private(set) var healthStatus: WaterHealthStatus = .off
    /// Goes up by one with every add, edit, removal and undo. Watch it to
    /// play the splash; `lastChange` says what happened.
    private(set) var changeCount = 0
    private(set) var lastChange: WaterChange?
    /// Entries added this session that undo can take back, newest last.
    private var undoStack: [UUID] = []
    /// The entries the last removal deleted or trimmed, as they were, so
    /// Undo can put them back.
    private var removalUndo: [WaterEntry]?
    /// The last undoable change was a removal (not an add).
    private var undoesRemoval = false

    /// Demo data from -uiTesting: shown, never saved.
    let isDemo: Bool
    private let defaults: UserDefaults
    private let clock: () -> Date
    private let health: any WaterHealthSync
    private let history: HistoryStore<WaterEntry>

    @ObservationIgnored private var syncGeneration: [UUID: Int] = [:]
    @ObservationIgnored private var healthEpoch = UUID()
    @ObservationIgnored private var syncTasks: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var clockObservers: [any NSObjectProtocol] = []

    /// - Parameters:
    ///   - defaults: where entries and settings are kept.
    ///   - calendar: groups entries into days.
    ///   - locale: picks the default unit on first run.
    ///   - now: the clock.
    ///   - demoOunces: set for UI tests: today shows this much, nothing is saved.
    ///   - health: Apple Health; nil means the real one.
    init(defaults: UserDefaults = .standard,
         calendar: Calendar = .autoupdatingCurrent,
         locale: Locale = .autoupdatingCurrent,
         now: @escaping () -> Date = { Date() },
         demoOunces: Double? = nil,
         health: (any WaterHealthSync)? = nil) {
        let store = HistoryStore<WaterEntry>(key: WaterStore.entriesKey, version: WaterStore.version, defaults: defaults, log: WaterStore.log)
        let current = now()
        self.defaults = defaults
        self.calendar = calendar
        self.clock = now
        if let health {
            self.health = health
        } else {
            self.health = HealthKitWaterSync()
        }
        self.history = store
        self.isDemo = demoOunces != nil
        self.today = calendar.startOfDay(for: current)

        if let demoOunces {
            let demoUnit = WaterUnit.ounces
            self.unit = demoUnit
            self.goalMilliliters = demoUnit.inMilliliters(demoUnit.defaultGoal)
            self.quickAddMilliliters = demoUnit.inMilliliters(demoUnit.defaultQuickAdd)
            self.entries = WaterStore.demoEntries(ounces: demoOunces, now: current, calendar: calendar)
        } else {
            let savedUnit = WaterUnit(rawValue: defaults.string(forKey: WaterStore.unitKey) ?? "")
            let startUnit = savedUnit ?? WaterUnit.defaultUnit(for: locale)
            self.unit = startUnit
            self.goalMilliliters = WaterStore.storedAmount(defaults, key: WaterStore.goalKey, range: WaterStore.goalRange)
                ?? 0
            self.quickAddMilliliters = WaterStore.storedAmount(defaults, key: WaterStore.quickAddKey, range: WaterStore.entryRange)
                ?? startUnit.inMilliliters(startUnit.defaultQuickAdd)
            self.entries = store.load()
                .filter { $0.milliliters.isFinite && $0.milliliters > 0 }
                .sorted { $0.date < $1.date }
        }

        healthStatus = currentHealthStatus()
        migrateLegacyCounter()
    }

    // MARK: Today

    var todayEntries: [WaterEntry] { entries(on: today) }
    var todayMilliliters: Double { total(on: today) }

    /// Today against the goal, uncapped: 1.2 at 120%.
    var hasGoal: Bool { goalMilliliters > 0 }
    var progress: Double { hasGoal ? todayMilliliters / goalMilliliters : 0 }
    /// What the bottle on Health is filled to: the goal, or with none set
    /// eight of your drink, as the glasses on the Water page count. Only a
    /// drawing: nothing calls the eight a goal.
    var bottleFill: Double {
        guard !hasGoal else { return progress }
        return quickAddMilliliters > 0 ? todayMilliliters / (quickAddMilliliters * 8) : 0
    }
    /// For the splash and its haptics: 0...1. Over the goal stays full.
    var fillFraction: Double { min(max(progress, 0), 1) }
    /// Never negative.
    var remainingMilliliters: Double { max(0, goalMilliliters - todayMilliliters) }
    /// On the numbers the screens print: "96" of "96 oz" is the goal.
    var reachedGoal: Bool { unit.reached(todayMilliliters, goal: goalMilliliters) }

    /// Undo has an add from this session to take back.
    var canUndo: Bool { !undoStack.isEmpty }
    /// The last removal can be put back.
    var canUndoRemoval: Bool { removalUndo != nil }
    /// `undo()` has something to do: the last removal, or an add.
    var canUndoLast: Bool { (undoesRemoval && removalUndo != nil) || canUndo }
    /// Today has water that can be taken off.
    var canRemove: Bool { todayMilliliters > 0.5 }

    // MARK: Days

    /// The entries on the day holding `day`, oldest first.
    func entries(on day: Date) -> [WaterEntry] {
        let start = calendar.startOfDay(for: day)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return [] }
        return entries.filter { $0.date >= start && $0.date < end }
    }

    /// Millilitres drunk on the day holding `day`.
    func total(on day: Date) -> Double {
        entries(on: day).reduce(0) { $0 + $1.milliliters }
    }

    /// The last `count` days, today last, with empty days included. For charts.
    func days(_ count: Int) -> [WaterDay] {
        guard count > 0 else { return [] }
        return (0..<count).reversed().compactMap { back -> WaterDay? in
            guard let day = calendar.date(byAdding: .day, value: -back, to: today) else { return nil }
            let start = calendar.startOfDay(for: day)
            return WaterDay(day: start, entries: entries(on: start))
        }
    }

    /// Every day with an entry, newest first. For the history list.
    var loggedDays: [WaterDay] {
        // Grouping keeps each day's entries in their (date) order.
        let grouped = Dictionary(grouping: entries) { calendar.startOfDay(for: $0.date) }
        return grouped
            .map { WaterDay(day: $0.key, entries: $0.value) }
            .sorted { $0.day > $1.day }
    }

    func isToday(_ date: Date) -> Bool { calendar.startOfDay(for: date) == today }

    /// Moves "today" on when the date has changed. Call it when the app
    /// becomes active; adds, edits and removals call it first too.
    func refreshDay() {
        let start = calendar.startOfDay(for: clock())
        if start != today { today = start }
    }

    /// For the app's scenePhase `.active`: the day may have changed, and
    /// Health access may have changed in Settings.
    func sceneDidBecomeActive() {
        refreshDay()
        refreshHealthStatus()
    }

    /// Groups days by another calendar, like after a time-zone change. The
    /// app's own calendar follows the phone and needn't call this.
    func updateCalendar(_ calendar: Calendar) {
        self.calendar = calendar
        refreshDay()
    }

    /// Follows midnight and time-zone changes while the app is open. The
    /// shared store does this; others don't need to.
    func observeSystemClock() {
        guard clockObservers.isEmpty else { return }
        let center = NotificationCenter.default
        let names: [Notification.Name] = [.NSCalendarDayChanged, .NSSystemTimeZoneDidChange,
                                          UIApplication.significantTimeChangeNotification]
        for name in names {
            let token = center.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated {
                    WaterStore.shared.refreshDay()
                }
            }
            clockObservers.append(token)
        }
    }

    // MARK: Logging

    /// Validates an amount typed or tapped in `unit`: finite, at least 1 ml,
    /// at most 5 litres.
    static func isValid(_ amount: Double, unit: WaterUnit) -> Bool {
        guard amount.isFinite, amount > 0 else { return false }
        return entryRange.contains(unit.inMilliliters(amount))
    }

    /// Adds a drink. `unit` defaults to the display unit and `date` to now.
    /// Each call is its own entry. Nil, and nothing saved, when the amount
    /// isn't valid or the date is in the future or past the kept history.
    @discardableResult
    func add(_ amount: Double, unit: WaterUnit? = nil, at date: Date? = nil) -> WaterEntry? {
        refreshDay()
        let inUnit = unit ?? self.unit
        guard Self.isValid(amount, unit: inUnit) else { return nil }
        let when = date ?? clock()
        guard isAllowed(when) else { return nil }

        let before = fillFraction
        let entry = WaterEntry(date: when, milliliters: inUnit.inMilliliters(amount))
        insert(entry)
        undoesRemoval = false
        undoStack.append(entry.id)
        if undoStack.count > Self.undoDepth { undoStack.removeFirst(undoStack.count - Self.undoDepth) }
        persist()
        record(.added, entry: entry, delta: isToday(entry.date) ? entry.milliliters : 0, before: before)
        saveToHealth(entry)
        return entry
    }

    /// Adds the preferred quick add.
    @discardableResult
    func addQuick() -> WaterEntry? {
        add(quickAddMilliliters, unit: .milliliters)
    }

    /// Changes an entry's amount (in `unit`, or the display unit) and/or
    /// date. False, and nothing changed, when the entry is gone or the new
    /// values aren't valid. Its Health sample is replaced.
    @discardableResult
    func update(_ id: UUID, amount: Double? = nil, unit: WaterUnit? = nil, date: Date? = nil) -> Bool {
        refreshDay()
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return false }
        let old = entries[index]
        var new = old
        if let amount {
            let inUnit = unit ?? self.unit
            guard Self.isValid(amount, unit: inUnit) else { return false }
            new.milliliters = inUnit.inMilliliters(amount)
        }
        if let date {
            guard isAllowed(date) else { return false }
            new.date = date
        }
        guard new.milliliters != old.milliliters || new.date != old.date else { return true }

        let before = fillFraction
        let oldToday = isToday(old.date) ? old.milliliters : 0
        // An edit after a removal: putting the removal back could clash.
        removalUndo = nil
        undoesRemoval = false
        new.healthSampleID = nil
        entries.remove(at: index)
        insert(new)
        persist()
        let newToday = isToday(new.date) ? new.milliliters : 0
        record(.edited, entry: new, delta: newToday - oldToday, before: before)
        replaceInHealth(oldSample: old.healthSampleID, entry: new)
        return true
    }

    /// Deletes an entry and its Health sample. False when it was already gone.
    /// Undo (`undo()`) can put it back.
    @discardableResult
    func remove(_ id: UUID) -> Bool {
        guard let old = removeEntry(id, kind: .removed) else { return false }
        removalUndo = [old]
        undoesRemoval = true
        return true
    }

    /// Takes `amount` (in `unit`, or the display unit) off today: the newest
    /// of today's drinks first, whole, then a trim of the next one, never
    /// below zero. Deleted drinks lose their Health samples; a trimmed one
    /// gets its sample replaced, as an edit does. Returns the millilitres
    /// taken off: less than asked when today had less, 0 (and nothing
    /// recorded) when today is empty or the amount isn't valid. `undo()`
    /// puts it back.
    @discardableResult
    func removeAmount(_ amount: Double, unit: WaterUnit? = nil) -> Double {
        refreshDay()
        let inUnit = unit ?? self.unit
        guard amount.isFinite, amount > 0 else { return 0 }
        let asked = inUnit.inMilliliters(amount)
        let before = fillFraction
        let totalBefore = todayMilliliters
        var left = asked
        var originals: [WaterEntry] = []
        var trims: [(old: UUID?, entry: WaterEntry)] = []
        var touched: WaterEntry?
        for entry in todayEntries.reversed() {
            guard left > 0.0001 else { break }
            guard let index = entries.firstIndex(where: { $0.id == entry.id }) else { continue }
            originals.append(entry)
            // A remainder under the smallest entry goes with it.
            if entry.milliliters - left < Self.entryRange.lowerBound {
                entries.remove(at: index)
                undoStack.removeAll { $0 == entry.id }
                syncGeneration[entry.id] = nil
                if let sample = entry.healthSampleID { deleteFromHealth(sample) }
                left -= entry.milliliters
                touched = entry
            } else {
                var trimmed = entry
                trimmed.milliliters = entry.milliliters - left
                trimmed.healthSampleID = nil
                entries[index] = trimmed
                trims.append((old: entry.healthSampleID, entry: trimmed))
                left = 0
                touched = trimmed
            }
        }
        guard let last = touched else { return 0 }
        let removed = totalBefore - todayMilliliters
        persist()
        for trim in trims { replaceInHealth(oldSample: trim.old, entry: trim.entry) }
        removalUndo = originals
        undoesRemoval = true
        record(.removed, entry: last, delta: -removed, before: before)
        return removed
    }

    /// Takes the usual glass off today.
    @discardableResult
    func removeQuick() -> Double {
        removeAmount(quickAddMilliliters, unit: .milliliters)
    }

    /// Clears today: every drink logged today goes, with its Health sample.
    /// Other days are untouched. False when today was already empty.
    /// `undo()` puts it all back.
    @discardableResult
    func resetToday() -> Bool {
        refreshDay()
        let todays = todayEntries
        guard let last = todays.last else { return false }
        let before = fillFraction
        let total = todayMilliliters
        let ids = Set(todays.map(\.id))
        entries.removeAll { ids.contains($0.id) }
        undoStack.removeAll { ids.contains($0) }
        for entry in todays {
            syncGeneration[entry.id] = nil
            if let sample = entry.healthSampleID { deleteFromHealth(sample) }
        }
        persist()
        removalUndo = todays
        undoesRemoval = true
        record(.removed, entry: last, delta: -total, before: before)
        return true
    }

    /// Puts back what the last removal, delete or reset took: deleted
    /// drinks come back as they were (saved to Health again when that's
    /// on), trimmed ones get their amount back. False when there is
    /// nothing to put back.
    @discardableResult
    func undoLastRemoval() -> Bool {
        refreshDay()
        guard let originals = removalUndo, !originals.isEmpty else { return false }
        removalUndo = nil
        undoesRemoval = false
        let before = fillFraction
        var delta = 0.0
        var restored: [(old: UUID?, entry: WaterEntry)] = []
        var fresh: [WaterEntry] = []
        for original in originals {
            var back = original
            back.healthSampleID = nil
            if let index = entries.firstIndex(where: { $0.id == original.id }) {
                let old = entries[index]
                if isToday(original.date) { delta += original.milliliters - old.milliliters }
                entries[index] = back
                restored.append((old: old.healthSampleID, entry: back))
            } else {
                if isToday(original.date) { delta += original.milliliters }
                insert(back)
                fresh.append(back)
            }
        }
        // Drinks that came back can be undone again, oldest first.
        for entry in fresh.sorted(by: { $0.date < $1.date }) where !undoStack.contains(entry.id) {
            undoStack.append(entry.id)
        }
        persist()
        for item in restored { replaceInHealth(oldSample: item.old, entry: item.entry) }
        for entry in fresh { saveToHealth(entry) }
        if let last = originals.first {
            record(.restored, entry: last, delta: delta, before: before)
        }
        return true
    }

    /// Takes back the last change that can be: the last removal if that came
    /// last, else the newest add of this session. False when there is
    /// nothing to undo.
    @discardableResult
    func undo() -> Bool {
        if undoesRemoval, removalUndo != nil { return undoLastRemoval() }
        return undoLastAdd() != nil
    }

    /// Takes back the newest add of this session that's still there: the
    /// saved entry and its Health sample, not just the total.
    @discardableResult
    func undoLastAdd() -> WaterEntry? {
        while let id = undoStack.popLast() {
            if let removed = removeEntry(id, kind: .undone) { return removed }
        }
        return nil
    }

    // MARK: Settings

    /// Sets the daily goal, in `unit` or the display unit. Clamped to
    /// `goalRange`; false for a non-finite or non-positive amount. Entries
    /// are untouched.
    @discardableResult
    func setGoal(_ amount: Double, unit: WaterUnit? = nil) -> Bool {
        guard amount.isFinite, amount > 0 else { return false }
        let ml = (unit ?? self.unit).inMilliliters(amount)
        let clamped = min(max(ml, Self.goalRange.lowerBound), Self.goalRange.upperBound)
        goalMilliliters = clamped
        if !isDemo { defaults.set(clamped, forKey: Self.goalKey) }
        return true
    }

    /// Clear only the optional comparison. Never change recorded drinks.
    func clearGoal() {
        goalMilliliters = 0
        if !isDemo { defaults.removeObject(forKey: Self.goalKey) }
    }

    /// Changes the display unit. Entries and the goal keep their millilitres;
    /// a preset quick add moves to the same preset in the new unit.
    func setUnit(_ newUnit: WaterUnit) {
        guard newUnit != unit else { return }
        if let i = unit.presetMilliliters.firstIndex(where: { abs($0 - quickAddMilliliters) < 0.5 }) {
            quickAddMilliliters = newUnit.presetMilliliters[i]
            if !isDemo { defaults.set(quickAddMilliliters, forKey: Self.quickAddKey) }
        }
        unit = newUnit
        if !isDemo { defaults.set(newUnit.rawValue, forKey: Self.unitKey) }
    }

    /// Sets your drink (the one-tap add everywhere), in `unit` or the
    /// display unit. False, and nothing changed, when the amount isn't
    /// valid or is outside `WaterUnit.drinkRange` (4 to 64 oz, 100 to
    /// 2,000 ml). The widgets and controls follow through `HomeWidgets`.
    @discardableResult
    func setQuickAdd(_ amount: Double, unit: WaterUnit? = nil) -> Bool {
        let inUnit = unit ?? self.unit
        guard Self.isValid(amount, unit: inUnit), inUnit.drinkRange.contains(amount) else { return false }
        quickAddMilliliters = inUnit.inMilliliters(amount)
        if !isDemo { defaults.set(quickAddMilliliters, forKey: Self.quickAddKey) }
        return true
    }

    // MARK: Display, in the current unit

    /// "58 oz".
    func format(_ ml: Double) -> String { unit.format(ml) }
    /// "58".
    func number(_ ml: Double) -> String { unit.number(ml) }
    /// "+12 oz" or "+350 ml".
    func presetText(_ ml: Double) -> String { "+" + unit.drinkLabel(ml) }
    /// The presets for the current unit, in millilitres.
    var presetMilliliters: [Double] { unit.presetMilliliters }

    /// "58".
    var todayText: String { number(todayMilliliters) }
    /// "100 oz".
    var goalText: String { hasGoal ? format(goalMilliliters) : "Off" }
    /// "42 oz".
    var remainingText: String { format(remainingMilliliters) }
    /// The Health card's line, in the Steps card's words: "76 oz to go of
    /// 100", "Goal 100 oz" before the first drink, "Goal met", "Goal met,
    /// 12 oz over".
    var goalLine: String {
        guard hasGoal else { return "No goal set" }
        guard !reachedGoal else {
            let over = todayMilliliters - goalMilliliters
            return unit.rounded(over) > 0 ? "Goal met, \(format(over)) over" : "Goal met"
        }
        guard unit.rounded(todayMilliliters) > 0 else { return "Goal " + goalText }
        return "\(remainingText) to go of \(number(goalMilliliters))"
    }
    /// "120 / 100 oz".
    var progressText: String { hasGoal ? number(todayMilliliters) + " / " + format(goalMilliliters) : format(todayMilliliters) }
    /// "120%".
    var percentText: String { "\(percent)%" }
    var percent: Int {
        let value = (progress * 100).rounded()
        return value.isFinite ? Int(min(value, 100_000)) : 0
    }
    /// "+12 oz".
    var quickAddText: String { presetText(quickAddMilliliters) }
    /// "12 oz": your drink without the plus.
    var drinkText: String { unit.drinkLabel(quickAddMilliliters) }
    /// The preset your drink is, or nil for a custom size.
    var drinkPresetIndex: Int? {
        presetMilliliters.firstIndex { abs($0 - quickAddMilliliters) < 0.5 }
    }
    /// "58 of 100 ounces, 58 percent of your goal".
    var accessibilitySummary: String {
        guard hasGoal else { return unit.spoken(todayMilliliters) + " logged today" }
        return "\(number(todayMilliliters)) of \(unit.spoken(goalMilliliters)), \(percent) percent of your goal"
    }

    /// "Added 12 ounces. 36 ounces today."
    func addedSpoken(_ ml: Double) -> String {
        "Added \(unit.spoken(ml, style: .preset)). \(unit.spoken(todayMilliliters)) today."
    }

    // MARK: Apple Health

    // Unit tests drive isolated stores with a fake Health adapter.
    private var mayAccessHealth: Bool {
        !(health is HealthKitWaterSync) || ExternalAccess.featuresOn
    }

    /// Cancel local work. An operation already accepted by Health can remain.
    func disconnectHealth() {
        healthEpoch = UUID()
        for task in syncTasks.values { task.cancel() }
        // Keep tasks tracked until their cleanup runs.
        syncGeneration = [:]
    }

    /// Entries are eligible for saving to Apple Health.
    var healthSyncEnabled: Bool { healthStatus == .on }

    /// Turns on "Save water to Apple Health": asks for dietary water, write
    /// only, then saves today's entries that aren't there yet. False when
    /// Health is unavailable or the user said no; water still works locally.
    @discardableResult
    func enableHealthSync() async -> Bool {
        guard !isDemo, health.isAvailable else {
            healthStatus = .unavailable
            return false
        }
        guard mayAccessHealth else { return false }
        let ticket = healthEpoch
        let granted = await health.requestAuthorization()
        guard ticket == healthEpoch, mayAccessHealth, !Task.isCancelled else { return false }
        defaults.set(true, forKey: Self.healthSyncKey)
        healthStatus = granted ? .on : .denied
        if granted {
            for entry in todayEntries where entry.healthSampleID == nil { saveToHealth(entry) }
        }
        return granted
    }

    /// Stops saving new entries. What's in Health stays there.
    func disableHealthSync() {
        disconnectHealth()
        if !isDemo { defaults.set(false, forKey: Self.healthSyncKey) }
        healthStatus = currentHealthStatus()
    }

    /// Re-reads whether Health allows saving, after a visit to Settings.
    func refreshHealthStatus() {
        let status = currentHealthStatus()
        if status != healthStatus { healthStatus = status }
    }

    /// Waits for Health saves and deletions in flight. For tests.
    func waitForHealthSync() async {
        while let first = syncTasks.first {
            await first.value.value
            syncTasks[first.key] = nil
        }
    }

    // MARK: Erase

    /// Erase all data: no entries, default settings. What was saved stays
    /// in the backup key until the defaults domain is cleared.
    func eraseAll() {
        disconnectHealth()
        entries = []
        undoStack = []
        removalUndo = nil
        undoesRemoval = false
        lastChange = nil
        if !isDemo {
            history.remove()
            for key in [Self.goalKey, Self.unitKey, Self.quickAddKey, Self.healthSyncKey] {
                defaults.removeObject(forKey: key)
            }
        }
        let startUnit = isDemo ? WaterUnit.ounces : WaterUnit.defaultUnit(for: .autoupdatingCurrent)
        unit = startUnit
        goalMilliliters = 0
        quickAddMilliliters = startUnit.inMilliliters(startUnit.defaultQuickAdd)
        healthStatus = currentHealthStatus()
        refreshDay()
    }

    // MARK: UI tests

    /// The -waterOz launch argument, in ounces.
    nonisolated static func launchArgumentOunces(_ arguments: [String]) -> Double? {
        guard let i = arguments.firstIndex(of: "-waterOz"), i + 1 < arguments.count,
              let value = Double(arguments[i + 1]), value.isFinite, value >= 0 else { return nil }
        return value
    }

    /// `ounces` as the mockup's day of drinks (water-steps.html): 58 is
    /// 12 + 8 + 12 + 8 + 12 + 6, spaced as 7:20 AM to 5:40 PM are, with the
    /// last an hour before now. Early in the day they squeeze in after
    /// midnight.
    static func demoEntries(ounces: Double, now: Date, calendar: Calendar) -> [WaterEntry] {
        guard ounces > 0 else { return [] }
        let pattern: [Double] = [12, 8, 12, 8, 12, 6]
        var amounts: [Double] = []
        var left = min(ounces, 400)
        var i = 0
        while left > 0.0001 {
            let next = min(pattern[i % pattern.count], left)
            amounts.append(next)
            left -= next
            i += 1
        }
        let start = calendar.startOfDay(for: now)
        // Minutes before now for the mockup's six: 7:20, 9:05, 10:40,
        // 12:30, 2:15 and 5:40 seen from 6:42 PM.
        let back: [Double] = [682, 577, 482, 372, 267, 62]
        let latest = now.addingTimeInterval(-62 * 60)
        let earliest = max(start.addingTimeInterval(20 * 60), now.addingTimeInterval(-682 * 60))
        var result: [WaterEntry] = []
        for (n, oz) in amounts.enumerated() {
            let at: Date
            if latest > earliest {
                // Where this drink falls in the mockup's day, 0 to 1.
                let share: Double = amounts.count == back.count
                    ? (682 - back[n]) / 620
                    : (amounts.count > 1 ? Double(n) / Double(amounts.count - 1) : 1)
                at = earliest.addingTimeInterval(latest.timeIntervalSince(earliest) * share)
            } else {
                let span = max(0, now.timeIntervalSince(start))
                at = start.addingTimeInterval(span * Double(n + 1) / Double(amounts.count + 1))
            }
            result.append(WaterEntry(date: at, milliliters: WaterUnit.ounces.inMilliliters(oz)))
        }
        return result
    }

    // MARK: - Private

    private var retentionCutoff: Date {
        calendar.date(byAdding: .day, value: -Self.retentionDays, to: today) ?? .distantPast
    }

    /// Not in the future (beyond a little skew) and within kept history.
    private func isAllowed(_ date: Date) -> Bool {
        date.timeIntervalSince(clock()) <= Self.futureTolerance && date >= retentionCutoff
    }

    /// Inserts in date order, after entries with the same date.
    private func insert(_ entry: WaterEntry) {
        let index = entries.firstIndex { $0.date > entry.date } ?? entries.endIndex
        entries.insert(entry, at: index)
    }

    @discardableResult
    private func removeEntry(_ id: UUID, kind: WaterChange.Kind) -> WaterEntry? {
        refreshDay()
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return nil }
        let before = fillFraction
        let old = entries.remove(at: index)
        undoStack.removeAll { $0 == id }
        persist()
        record(kind, entry: old, delta: isToday(old.date) ? -old.milliliters : 0, before: before)
        // A save still in flight for it finds no generation, and deletes
        // its own sample when it lands.
        syncGeneration[id] = nil
        if let sample = old.healthSampleID { deleteFromHealth(sample) }
        return old
    }

    private func record(_ kind: WaterChange.Kind, entry: WaterEntry, delta: Double, before: Double) {
        changeCount += 1
        lastChange = WaterChange(sequence: changeCount, kind: kind, entryID: entry.id,
                                 deltaMilliliters: delta, isToday: isToday(entry.date),
                                 fromFraction: before, toFraction: fillFraction, progress: progress)
    }

    /// Saves every entry. Demo data is never saved.
    @discardableResult
    private func persist() -> Bool {
        guard !isDemo else { return true }
        let saved = history.save(entries)
        if !saved { Self.log.error("Water entries weren't saved") }
        return saved
    }

    private static func storedAmount(_ defaults: UserDefaults, key: String, range: ClosedRange<Double>) -> Double? {
        guard defaults.object(forKey: key) != nil else { return nil }
        let value = defaults.double(forKey: key)
        guard value.isFinite, range.contains(value) else { return nil }
        return value
    }

    // MARK: Legacy counter

    /// The old counter's day key: year-month-day, unpadded, in `calendar`.
    static func legacyDayStamp(_ date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }

    /// Once: today's count from the old `waterOz` counter becomes one entry
    /// dated now, then the old keys are removed.
    private func migrateLegacyCounter() {
        guard !isDemo, !defaults.bool(forKey: Self.legacyMigratedKey) else { return }
        let current = clock()
        if defaults.object(forKey: Self.legacyCountKey) != nil,
           defaults.string(forKey: Self.legacyDayKey) == Self.legacyDayStamp(current, calendar: calendar) {
            // The old buttons stopped at 160 oz.
            let ounces = min(Double(defaults.integer(forKey: Self.legacyCountKey)), 160)
            if Self.isValid(ounces, unit: .ounces) {
                insert(WaterEntry(date: current, milliliters: WaterUnit.ounces.inMilliliters(ounces)))
                // Try again next launch rather than lose the count.
                guard persist() else { return }
                Self.log.info("Moved today's water counter into an entry")
            }
        }
        defaults.removeObject(forKey: Self.legacyCountKey)
        defaults.removeObject(forKey: Self.legacyDayKey)
        defaults.set(true, forKey: Self.legacyMigratedKey)
    }

    // MARK: Health sync

    private func currentHealthStatus() -> WaterHealthStatus {
        if isDemo || !mayAccessHealth || !health.isAvailable { return .unavailable }
        guard defaults.bool(forKey: Self.healthSyncKey) else { return .off }
        return health.isAuthorized() ? .on : .denied
    }

    @discardableResult
    private func bumpGeneration(_ id: UUID) -> Int {
        let next = (syncGeneration[id] ?? 0) + 1
        syncGeneration[id] = next
        return next
    }

    /// Saves one sample for the entry and keeps its UUID on the entry. If
    /// the entry changed or went while saving, the sample is deleted again.
    private func saveToHealth(_ entry: WaterEntry) {
        guard mayAccessHealth, healthSyncEnabled, !isDemo else { return }
        let generation = bumpGeneration(entry.id)
        let id = entry.id
        let ml = entry.milliliters
        let date = entry.date
        let token = UUID()
        syncTasks[token] = Task { [weak self] in
            await self?.finishSave(entryID: id, milliliters: ml, date: date, generation: generation)
            self?.syncTasks[token] = nil
        }
    }

    private func finishSave(entryID: UUID, milliliters: Double, date: Date, generation: Int) async {
        guard mayAccessHealth, healthSyncEnabled, !Task.isCancelled,
              let sampleID = await health.save(milliliters: milliliters, at: date, entryID: entryID),
              mayAccessHealth, healthSyncEnabled, !Task.isCancelled else { return }
        guard syncGeneration[entryID] == generation,
              let index = entries.firstIndex(where: { $0.id == entryID }) else {
            _ = await health.delete(sampleID: sampleID)
            return
        }
        entries[index].healthSampleID = sampleID
        persist()
    }

    private func deleteFromHealth(_ sampleID: UUID) {
        guard mayAccessHealth, healthSyncEnabled, !isDemo else { return }
        let token = UUID()
        syncTasks[token] = Task { [weak self] in
            guard let self else { return }
            defer { self.syncTasks[token] = nil }
            guard self.mayAccessHealth, self.healthSyncEnabled, !Task.isCancelled else { return }
            _ = await self.health.delete(sampleID: sampleID)
        }
    }

    /// An edit: the old sample goes, and a new one is saved when sync is on.
    private func replaceInHealth(oldSample: UUID?, entry: WaterEntry) {
        if let oldSample { deleteFromHealth(oldSample) }
        if healthSyncEnabled {
            saveToHealth(entry)
        } else {
            bumpGeneration(entry.id)
        }
    }
}
