#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// A clock a test can move.
final class WaterClock: @unchecked Sendable {
    var now: Date
    init(_ now: Date) { self.now = now }
}

/// Apple Health stand-in: records what's saved and deleted.
@MainActor
final class FakeWaterHealth: WaterHealthSync {
    var available = true
    var grants = true
    var authorized = false
    /// Sample UUID to millilitres, for what's in "Health" now.
    var saved: [UUID: Double] = [:]
    var deleted: [UUID] = []

    var isAvailable: Bool { available }
    func isAuthorized() -> Bool { available && authorized }

    func requestAuthorization() async -> Bool {
        authorized = available && grants
        return authorized
    }

    func save(milliliters: Double, at date: Date, entryID: UUID) async -> UUID? {
        guard isAuthorized() else { return nil }
        let id = UUID()
        saved[id] = milliliters
        return id
    }

    func delete(sampleID: UUID) async -> Bool {
        deleted.append(sampleID)
        saved[sampleID] = nil
        return true
    }
}

private let ozMl = WaterUnit.millilitersPerOunce

private func waterCalendar(_ zone: String) -> Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: zone)!
    return c
}

private func waterDate(_ cal: Calendar, _ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
    cal.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
}

private func near(_ a: Double?, _ b: Double, _ tolerance: Double = 0.01) -> Bool {
    guard let a else { return false }
    return abs(a - b) < tolerance
}

/// A store on a test's own suite, in New York, US English, with fake Health.
@MainActor
private func makeWater(_ defaults: UserDefaults, _ clock: WaterClock, calendar: Calendar? = nil,
                       locale: String = "en_US", health: FakeWaterHealth? = nil,
                       demoOunces: Double? = nil) -> WaterStore {
    WaterStore(defaults: defaults,
               calendar: calendar ?? waterCalendar("America/New_York"),
               locale: Locale(identifier: locale),
               now: { clock.now },
               demoOunces: demoOunces,
               health: health ?? FakeWaterHealth())
}

/// Water: entries, totals, days, units, storage and Health. Every test uses
/// a UserDefaults suite of its own and an injected clock.
@MainActor
@Suite("Water store", .serialized)
struct WaterStoreTests {
    private let ny = waterCalendar("America/New_York")

    // MARK: Logging

    @Test func aNewUserStartsAtZeroAndAnAddCountsToday() throws {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let clock = WaterClock(waterDate(ny, 2027, 6, 1, 9))
        let store = makeWater(scratch.defaults, clock)

        #expect(store.entries.isEmpty)
        #expect(store.todayMilliliters == 0)
        #expect(store.progress == 0)
        #expect(store.fillFraction == 0)
        #expect(store.unit == .ounces)
        #expect(!store.hasGoal)
        #expect(!store.reachedGoal)
        #expect(store.setGoal(100))
        #expect(near(store.goalMilliliters, 100 * ozMl))
        #expect(store.quickAddText == "+12 oz")
        #expect(store.healthStatus == .off)
        #expect(!store.canUndo)

        let drink = try #require(store.add(12))
        #expect(near(drink.milliliters, 12 * ozMl))
        #expect(drink.date == clock.now)
        #expect(drink.healthSampleID == nil)
        #expect(store.todayEntries.map(\.id) == [drink.id])
        #expect(near(store.todayMilliliters, 12 * ozMl))
        #expect(near(store.progress, 0.12, 0.0001))
        #expect(store.todayText == "12")
        #expect(store.remainingText == "88 oz")
        #expect(store.canUndo)

        #expect(store.changeCount == 1)
        let change = try #require(store.lastChange)
        #expect(change.sequence == 1)
        #expect(change.kind == .added)
        #expect(change.entryID == drink.id)
        #expect(change.isToday)
        #expect(near(change.deltaMilliliters, 12 * ozMl))
        #expect(change.fromFraction == 0)
        #expect(near(change.toFraction, 0.12, 0.0001))
    }

    @Test func repeatedAddsAreSeparateEntries() throws {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let clock = WaterClock(waterDate(ny, 2027, 6, 1, 9))
        let store = makeWater(scratch.defaults, clock)

        let a = try #require(store.addQuick())
        let b = try #require(store.addQuick())
        let c = try #require(store.addQuick())
        #expect(Set([a.id, b.id, c.id]).count == 3)
        #expect(store.todayEntries.count == 3)
        #expect(near(store.todayMilliliters, 36 * ozMl))
        #expect(store.todayText == "36")
        #expect(store.changeCount == 3)
        #expect(makeWater(scratch.defaults, clock).todayEntries.count == 3)
    }

    @Test func undoRemovesTheSavedEntry() throws {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let d = scratch.defaults
        let clock = WaterClock(waterDate(ny, 2027, 6, 1, 9))
        let store = makeWater(d, clock)

        let first = try #require(store.add(8))
        let second = try #require(store.add(12))
        let undone = try #require(store.undoLastAdd())
        #expect(undone.id == second.id)
        #expect(store.entries.map(\.id) == [first.id])
        #expect(store.lastChange?.kind == .undone)
        #expect(near(store.lastChange?.deltaMilliliters, -12 * ozMl))
        // Gone from storage, not just from the total.
        #expect(makeWater(d, clock).entries.map(\.id) == [first.id])

        #expect(store.canUndo)
        #expect(store.undoLastAdd()?.id == first.id)
        #expect(!store.canUndo)
        #expect(store.undoLastAdd() == nil)
        #expect(store.entries.isEmpty)
        #expect(makeWater(d, clock).entries.isEmpty)

        // Undo skips an add that was already deleted.
        let kept = try #require(store.add(8))
        let deleted = try #require(store.add(16))
        #expect(store.remove(deleted.id))
        #expect(store.undoLastAdd()?.id == kept.id)
        #expect(store.entries.isEmpty)
    }

    @Test func editAndDelete() throws {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let d = scratch.defaults
        let clock = WaterClock(waterDate(ny, 2027, 6, 1, 15))
        let store = makeWater(d, clock, calendar: ny)

        let drink = try #require(store.add(12))
        #expect(store.update(drink.id, amount: 16))
        #expect(store.entries.count == 1)
        #expect(store.entries.first?.id == drink.id)
        #expect(near(store.todayMilliliters, 16 * ozMl))
        #expect(store.lastChange?.kind == .edited)
        #expect(near(store.lastChange?.deltaMilliliters, 4 * ozMl))

        let earlier = waterDate(ny, 2027, 6, 1, 8)
        #expect(store.update(drink.id, date: earlier))
        #expect(store.entries.first?.date == earlier)
        #expect(store.update(drink.id, amount: 500, unit: .milliliters))
        #expect(near(store.todayMilliliters, 500))

        let reopened = makeWater(d, clock, calendar: ny)
        #expect(near(reopened.entries.first?.milliliters, 500))
        #expect(reopened.entries.first?.date == earlier)

        // Moved to yesterday: today drops, yesterday has it.
        let yesterday = waterDate(ny, 2027, 5, 31, 20)
        #expect(store.update(drink.id, date: yesterday))
        #expect(store.todayMilliliters == 0)
        #expect(near(store.total(on: yesterday), 500))
        #expect(near(store.lastChange?.deltaMilliliters, -500))

        #expect(store.remove(drink.id))
        #expect(store.entries.isEmpty)
        #expect(store.lastChange?.kind == .removed)
        #expect(store.lastChange?.isToday == false)
        #expect(store.lastChange?.deltaMilliliters == 0)
        #expect(!store.remove(drink.id))
        #expect(!store.update(drink.id, amount: 8))
        #expect(makeWater(d, clock, calendar: ny).entries.isEmpty)
    }

    // MARK: Goal

    @Test func changingTheGoalLeavesEntriesAlone() throws {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let d = scratch.defaults
        let clock = WaterClock(waterDate(ny, 2027, 6, 1, 9))
        let store = makeWater(d, clock)

        try #require(store.add(20) != nil)
        try #require(store.add(30) != nil)
        let before = store.entries
        let total = store.todayMilliliters

        #expect(store.setGoal(80))
        #expect(store.entries == before)
        #expect(store.todayMilliliters == total)
        #expect(near(store.goalMilliliters, 80 * ozMl))
        #expect(near(store.progress, 50.0 / 80.0, 0.0001))
        #expect(store.changeCount == 2)

        let reopened = makeWater(d, clock)
        #expect(near(reopened.goalMilliliters, 80 * ozMl))
        #expect(reopened.entries.map(\.id) == before.map(\.id))

        for bad in [Double.nan, Double.infinity, 0, -1] {
            #expect(!store.setGoal(bad))
        }
        #expect(near(store.goalMilliliters, 80 * ozMl))

        // Clamped to a sane range.
        #expect(store.setGoal(1_000_000, unit: .milliliters))
        #expect(store.goalMilliliters == WaterStore.goalRange.upperBound)
        #expect(store.setGoal(1, unit: .milliliters))
        #expect(store.goalMilliliters == WaterStore.goalRange.lowerBound)
        #expect(store.entries == before)
    }

    @Test func overTheGoalIsCountedNotCapped() throws {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let clock = WaterClock(waterDate(ny, 2027, 6, 1, 9))
        let store = makeWater(scratch.defaults, clock)

        #expect(store.setGoal(100))
        try #require(store.add(60) != nil)
        try #require(store.add(60) != nil)
        #expect(store.entries.count == 2)
        #expect(near(store.todayMilliliters, 120 * ozMl))
        #expect(near(store.progress, 1.2, 0.0001))
        #expect(store.fillFraction == 1)
        #expect(store.remainingMilliliters == 0)
        #expect(store.remainingText == "0 oz")
        #expect(store.reachedGoal)
        #expect(store.progressText == "120 / 100 oz")
        #expect(store.percentText == "120%")
        #expect(store.lastChange?.toFraction == 1)
    }

    // MARK: Storage

    @Test func everythingReadsBackInANewStore() throws {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let d = scratch.defaults
        let clock = WaterClock(waterDate(ny, 2027, 6, 1, 9))
        let store = makeWater(d, clock)

        let drink = try #require(store.add(12))
        store.setUnit(.milliliters)
        #expect(store.setQuickAdd(500, unit: .milliliters))
        #expect(store.setGoal(2_500, unit: .milliliters))

        let reopened = makeWater(d, clock)
        #expect(reopened.entries.map(\.id) == [drink.id])
        #expect(near(reopened.todayMilliliters, 12 * ozMl))
        #expect(reopened.entries.first?.date == drink.date)
        #expect(reopened.unit == .milliliters)
        #expect(near(reopened.quickAddMilliliters, 500))
        #expect(near(reopened.goalMilliliters, 2_500))

        // Saved with the version marker.
        let raw = try #require(d.data(forKey: WaterStore.entriesKey))
        let object = try JSONSerialization.jsonObject(with: raw)
        let json = try #require(object as? [String: Any])
        #expect(json["version"] as? Int == WaterStore.version)
        #expect((json["items"] as? [Any])?.count == 1)
    }

    @Test func aCorruptPayloadIsKeptAndNeverWrittenOver() throws {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let d = scratch.defaults
        let clock = WaterClock(waterDate(ny, 2027, 6, 1, 9))
        try #require(makeWater(d, clock).add(12) != nil)

        var bytes = try #require(d.data(forKey: WaterStore.entriesKey))
        bytes[bytes.index(before: bytes.endIndex)] = UInt8(ascii: "#")
        d.set(bytes, forKey: WaterStore.entriesKey)

        let reopened = makeWater(d, clock)
        #expect(reopened.entries.isEmpty)
        try #require(reopened.add(8) != nil)
        #expect(keptUnreadable(in: d, key: WaterStore.entriesKey) == [bytes])
        #expect(makeWater(d, clock).entries.count == 1)
        #expect(keptUnreadable(in: d, key: WaterStore.entriesKey).count == 1)
    }

    @Test func aNewerVersionIsKeptNotRead() throws {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let d = scratch.defaults
        let newer = Data(#"{"version":99,"items":[]}"#.utf8)
        d.set(newer, forKey: WaterStore.entriesKey)

        let store = makeWater(d, WaterClock(waterDate(ny, 2027, 6, 1, 9)))
        #expect(store.entries.isEmpty)
        #expect(keptUnreadable(in: d, key: WaterStore.entriesKey) == [newer])
        try #require(store.add(8) != nil)
        #expect(keptUnreadable(in: d, key: WaterStore.entriesKey) == [newer])
    }

    /// Water you logged is never dropped: an entry older than the 400 days
    /// a new entry may be dated is kept through every save (until 9 Dec
    /// 2026 it was silently deleted).
    @Test func historyPastTheRetentionIsKeptOnSave() throws {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let d = scratch.defaults
        let clock = WaterClock(waterDate(ny, 2027, 6, 1, 9))
        let old = WaterEntry(date: clock.now.addingTimeInterval(-500 * 86_400), milliliters: 300)
        let recent = WaterEntry(date: clock.now.addingTimeInterval(-10 * 86_400), milliliters: 250)
        let payload = try JSONEncoder().encode(StoredList(version: 1, items: [old, recent]))
        d.set(payload, forKey: WaterStore.entriesKey)

        let store = makeWater(d, clock, calendar: ny)
        // Reading drops nothing.
        #expect(store.entries.count == 2)
        let added = try #require(store.add(8))
        #expect(store.entries.map(\.id) == [old.id, recent.id, added.id])
        #expect(makeWater(d, clock, calendar: ny).entries.map(\.id) == [old.id, recent.id, added.id])
    }

    // MARK: Days

    @Test func theDayRollsOverAtMidnight() throws {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let lateNight = waterDate(ny, 2027, 6, 1, 23, 50)
        let clock = WaterClock(lateNight)
        let store = makeWater(scratch.defaults, clock, calendar: ny)

        let late = try #require(store.add(12))
        #expect(store.today == ny.startOfDay(for: lateNight))
        #expect(store.todayText == "12")

        // 00:10: the app comes back and today starts at zero.
        clock.now = waterDate(ny, 2027, 6, 2, 0, 10)
        store.refreshDay()
        #expect(store.today == ny.startOfDay(for: clock.now))
        #expect(store.todayEntries.isEmpty)
        #expect(store.todayMilliliters == 0)
        #expect(store.progress == 0)
        // 23:50 stays on its own day.
        #expect(store.entries(on: lateNight).map(\.id) == [late.id])
        #expect(near(store.total(on: lateNight), 12 * ozMl))
        #expect(store.entries(on: waterDate(ny, 2027, 6, 2, 12)).isEmpty)

        // An add after the next midnight rolls the day by itself.
        clock.now = waterDate(ny, 2027, 6, 3, 0, 5)
        let next = try #require(store.add(8))
        #expect(store.today == ny.startOfDay(for: clock.now))
        #expect(store.todayEntries.map(\.id) == [next.id])

        // Past days stay in history.
        #expect(store.loggedDays.map(\.day) == [ny.startOfDay(for: clock.now), ny.startOfDay(for: lateNight)])
        #expect(store.days(3).map { Int($0.milliliters.rounded()) } == [355, 0, 237])
        let reopened = makeWater(scratch.defaults, clock, calendar: ny)
        #expect(reopened.entries(on: lateNight).map(\.id) == [late.id])
    }

    @Test func daylightSavingDaysGroupByTheirOwnMidnights() throws {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }

        // Spring forward, 14 March 2027: a 23-hour day.
        let spring = waterDate(ny, 2027, 3, 14, 12)
        let springLength: TimeInterval = ny.dateInterval(of: .day, for: spring)?.duration ?? 0
        #expect(abs(springLength - 82_800.0) < 1.0)
        let clock = WaterClock(waterDate(ny, 2027, 3, 15, 9))
        let store = makeWater(scratch.defaults, clock, calendar: ny)

        let early = try #require(store.add(8, at: waterDate(ny, 2027, 3, 14, 0, 30)))
        let afterJump = try #require(store.add(10, at: waterDate(ny, 2027, 3, 14, 3, 15)))
        let late = try #require(store.add(12, at: waterDate(ny, 2027, 3, 14, 23, 30)))
        let nextDay = try #require(store.add(16, at: waterDate(ny, 2027, 3, 15, 0, 10)))
        #expect(store.entries(on: spring).map(\.id) == [early.id, afterJump.id, late.id])
        #expect(store.todayEntries.map(\.id) == [nextDay.id])

        // Fall back, 7 November 2027: a 25-hour day.
        let fall = waterDate(ny, 2027, 11, 7, 12)
        let fallLength: TimeInterval = ny.dateInterval(of: .day, for: fall)?.duration ?? 0
        #expect(abs(fallLength - 90_000.0) < 1.0)
        clock.now = waterDate(ny, 2027, 11, 8, 9)
        store.refreshDay()
        let a = try #require(store.add(8, at: waterDate(ny, 2027, 11, 7, 0, 30)))
        let b = try #require(store.add(12, at: waterDate(ny, 2027, 11, 7, 23, 30)))
        let c = try #require(store.add(16, at: waterDate(ny, 2027, 11, 8, 0, 10)))
        #expect(store.entries(on: fall).map(\.id) == [a.id, b.id])
        #expect(store.todayEntries.map(\.id) == [c.id])
        #expect(store.entries.count == 7)
    }

    @Test func aTimeZoneChangeRegroupsWithoutLosingAnything() throws {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let tokyo = waterCalendar("Asia/Tokyo")
        // 22:00 on 1 June in New York is 11:00 on 2 June in Tokyo.
        let clock = WaterClock(waterDate(ny, 2027, 6, 1, 22))
        let store = makeWater(scratch.defaults, clock, calendar: ny)

        let morning = try #require(store.add(8, at: waterDate(ny, 2027, 6, 1, 8)))   // 21:00 1 June in Tokyo
        let evening = try #require(store.add(12, at: waterDate(ny, 2027, 6, 1, 20))) // 09:00 2 June in Tokyo
        #expect(store.todayEntries.map(\.id) == [morning.id, evening.id])

        store.updateCalendar(tokyo)
        #expect(store.today == tokyo.startOfDay(for: clock.now))
        #expect(store.todayEntries.map(\.id) == [evening.id])
        #expect(store.entries(on: waterDate(tokyo, 2027, 6, 1, 12)).map(\.id) == [morning.id])
        #expect(store.entries.count == 2)
        #expect(store.entries.map(\.date) == [morning.date, evening.date])
    }

    // MARK: Units

    @Test func switchingUnitsKeepsMillilitresAndFormats() throws {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let d = scratch.defaults
        let clock = WaterClock(waterDate(ny, 2027, 6, 1, 9))
        let store = makeWater(d, clock)

        let drink = try #require(store.add(12))
        let goal = store.goalMilliliters
        store.setUnit(.milliliters)
        #expect(store.entries.first?.milliliters == drink.milliliters)
        #expect(store.goalMilliliters == goal)
        #expect(store.todayText == "355")
        #expect(store.format(drink.milliliters) == "355 ml")
        // The 12 oz preset becomes the 350 ml preset.
        #expect(store.quickAddMilliliters == 350)
        #expect(store.quickAddText == "+350 ml")
        #expect(store.presetMilliliters == [250, 350, 500, 600, 750, 1_000])
        #expect(makeWater(d, clock).unit == .milliliters)

        store.setUnit(.ounces)
        #expect(store.todayText == "12")
        #expect(store.quickAddText == "+12 oz")
        #expect(store.entries.first?.milliliters == drink.milliliters)

        // A custom quick add converts rather than snapping to a preset.
        #expect(store.setQuickAdd(10))
        store.setUnit(.milliliters)
        #expect(near(store.quickAddMilliliters, 10 * ozMl))
        #expect(store.quickAddText == "+300 ml")
    }

    // MARK: Your drink

    @Test func yourDrinkStartsAtTwelveOuncesOr350Millilitres() {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let clock = WaterClock(waterDate(ny, 2027, 6, 1, 9))
        let us = makeWater(scratch.defaults, clock)
        let usDrink = us.drinkText
        let usIndex = us.drinkPresetIndex
        #expect(near(us.quickAddMilliliters, 12 * ozMl))
        #expect(usDrink == "12 oz")
        #expect(usIndex == 1)

        let other = scratchDefaults()
        defer { other.defaults.removePersistentDomain(forName: other.name) }
        let metric = makeWater(other.defaults, clock, locale: "de_DE")
        let metricDrink = metric.drinkText
        let metricIndex = metric.drinkPresetIndex
        #expect(metric.quickAddMilliliters == 350)
        #expect(metricDrink == "350 ml")
        #expect(metricIndex == 1)
    }

    @Test func yourDrinkPresetsAndTheirLabels() {
        let ozNames = WaterUnit.ounces.presetNames
        let mlNames = WaterUnit.milliliters.presetNames
        #expect(ozNames.count == WaterUnit.ounces.presets.count)
        #expect(mlNames.count == WaterUnit.milliliters.presets.count)
        let ozLabels = WaterUnit.ounces.presetMilliliters.map { WaterUnit.ounces.drinkLabel($0) }
        let mlLabels = WaterUnit.milliliters.presetMilliliters.map { WaterUnit.milliliters.drinkLabel($0) }
        #expect(ozLabels == ["8 oz", "12 oz", "16 oz", "20 oz", "24 oz", "32 oz"])
        #expect(mlLabels == ["250 ml", "350 ml", "500 ml", "600 ml", "750 ml", "1 L"])
        let litre = "+" + WaterUnit.milliliters.drinkLabel(1_000)
        let litreAndHalf = "+" + WaterUnit.milliliters.drinkLabel(1_500)
        #expect(litre == "+1 L")
        #expect(litreAndHalf == "+1.5 L")
        #expect(WaterUnit.ounces.drinkRange == 4...64)
        #expect(WaterUnit.milliliters.drinkRange == 100...2_000)
        #expect(WaterUnit.ounces.drinkStep == 1)
        #expect(WaterUnit.milliliters.drinkStep == 10)

        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let store = makeWater(scratch.defaults, WaterClock(waterDate(ny, 2027, 6, 1, 9)))
        #expect(store.setQuickAdd(20))
        let index = store.drinkPresetIndex
        let text = store.quickAddText
        #expect(index == 3)
        #expect(text == "+20 oz")
        store.setUnit(.milliliters)
        // The 20 oz bottle becomes the 600 ml one.
        #expect(store.quickAddMilliliters == 600)
        #expect(store.setQuickAdd(1_000))
        let metricText = store.quickAddText
        #expect(metricText == "+1 L")
    }

    @Test func aCustomDrinkStaysInsideItsRange() {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let d = scratch.defaults
        let clock = WaterClock(waterDate(ny, 2027, 6, 1, 9))
        let store = makeWater(d, clock)

        #expect(store.setQuickAdd(10))
        let custom = store.drinkText
        let index = store.drinkPresetIndex
        #expect(custom == "10 oz")
        #expect(index == nil)
        #expect(near(makeWater(d, clock).quickAddMilliliters, 10 * ozMl))

        #expect(!store.setQuickAdd(3))
        #expect(!store.setQuickAdd(65))
        #expect(!store.setQuickAdd(90, unit: .milliliters))
        #expect(!store.setQuickAdd(2_010, unit: .milliliters))
        #expect(near(store.quickAddMilliliters, 10 * ozMl))
        #expect(store.setQuickAdd(4))
        #expect(store.setQuickAdd(64))
        #expect(store.setQuickAdd(2_000, unit: .milliliters))
        let big = WaterUnit.milliliters.drinkLabel(store.quickAddMilliliters)
        #expect(big == "2 L")
    }

    @Test func aOneOffAmountNeverChangesYourDrink() throws {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let d = scratch.defaults
        let clock = WaterClock(waterDate(ny, 2027, 6, 1, 9))
        let store = makeWater(d, clock)
        #expect(store.setQuickAdd(20))

        let other = try #require(store.add(16))
        #expect(near(other.milliliters, 16 * ozMl))
        #expect(near(store.quickAddMilliliters, 20 * ozMl))
        #expect(near(makeWater(d, clock).quickAddMilliliters, 20 * ozMl))

        let quick = try #require(store.addQuick())
        #expect(near(quick.milliliters, 20 * ozMl))
        #expect(near(store.todayMilliliters, 36 * ozMl))
    }

    @Test func undoTakesBackTheAddAndKeepsYourDrink() throws {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let d = scratch.defaults
        let clock = WaterClock(waterDate(ny, 2027, 6, 1, 9))
        let store = makeWater(d, clock)
        #expect(store.setQuickAdd(20))

        let first = try #require(store.addQuick())
        let second = try #require(store.addQuick())
        #expect(store.canUndo)
        #expect(store.undo())
        let ids = store.todayEntries.map(\.id)
        #expect(ids == [first.id])
        #expect(!ids.contains(second.id))
        #expect(near(store.todayMilliliters, 20 * ozMl))
        #expect(makeWater(d, clock).todayEntries.count == 1)
        #expect(near(store.quickAddMilliliters, 20 * ozMl))
        let text = store.quickAddText
        #expect(text == "+20 oz")
    }

    @Test func unitConversionAndRounding() {
        #expect(WaterUnit.ounces.inMilliliters(1) == 29.5735)
        #expect(near(WaterUnit.ounces.amount(fromMilliliters: 29.5735), 1, 0.000001))
        #expect(WaterUnit.milliliters.inMilliliters(350) == 350)
        #expect(WaterUnit.ounces.label == "oz")
        #expect(WaterUnit.milliliters.label == "ml")
        #expect(WaterUnit.ounces.presets == [8, 12, 16, 20, 24, 32])
        #expect(WaterUnit.milliliters.presets == [250, 350, 500, 600, 750, 1_000])
        #expect(WaterUnit.ounces.format(12 * ozMl) == "12 oz")
        #expect(WaterUnit.ounces.format(12.4 * ozMl) == "12 oz")
        #expect(WaterUnit.milliliters.format(12 * ozMl) == "355 ml")
        #expect(WaterUnit.milliliters.format(12 * ozMl, style: .preset) == "350 ml")
        #expect(WaterUnit.milliliters.format(333) == "333 ml")
        #expect(WaterUnit.ounces.spoken(12 * ozMl) == "12 ounces")
        #expect(WaterUnit.ounces.spoken(ozMl) == "1 ounce")
        #expect(WaterUnit.milliliters.spoken(350) == "350 milliliters")
    }

    @Test func theDefaultUnitFollowsTheRegion() {
        #expect(WaterUnit.defaultUnit(for: Locale(identifier: "en_US")) == .ounces)
        #expect(WaterUnit.defaultUnit(for: Locale(identifier: "en_GB")) == .milliliters)
        #expect(WaterUnit.defaultUnit(for: Locale(identifier: "fr_FR")) == .milliliters)

        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let store = makeWater(scratch.defaults, WaterClock(waterDate(ny, 2027, 6, 1, 9)), locale: "de_DE")
        #expect(store.unit == .milliliters)
        #expect(!store.hasGoal)
        #expect(store.setGoal(2_100))
        store.clearGoal()
        #expect(!store.hasGoal)
        #expect(store.progress == 0)
        #expect(!store.reachedGoal)
        #expect(store.quickAddMilliliters == 350)
        #expect(store.quickAddText == "+350 ml")
    }

    // MARK: Validation

    @Test func badInputIsRejected() throws {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let d = scratch.defaults
        let clock = WaterClock(waterDate(ny, 2027, 6, 1, 9))
        let store = makeWater(d, clock)

        for bad in [Double.nan, Double.infinity, -Double.infinity, 0, -8, 0.0001] {
            #expect(store.add(bad) == nil)
        }
        #expect(store.add(6_000, unit: .milliliters) == nil)
        #expect(store.add(200) == nil) // 200 oz is over 5 litres
        #expect(store.add(8, at: clock.now.addingTimeInterval(3_600)) == nil)
        #expect(store.add(8, at: clock.now.addingTimeInterval(-401 * 86_400)) == nil)
        #expect(store.entries.isEmpty)
        #expect(store.changeCount == 0)
        #expect(!store.canUndo)
        #expect(d.data(forKey: WaterStore.entriesKey) == nil)

        let drink = try #require(store.add(8))
        #expect(!store.update(drink.id, amount: .nan))
        #expect(!store.update(drink.id, amount: 0))
        #expect(!store.update(drink.id, amount: 6_000, unit: .milliliters))
        #expect(!store.update(drink.id, date: clock.now.addingTimeInterval(3_600)))
        #expect(near(store.entries.first?.milliliters, 8 * ozMl))
        #expect(store.entries.first?.date == clock.now)

        #expect(!store.setQuickAdd(.infinity))
        #expect(!store.setQuickAdd(0))
        #expect(WaterStore.isValid(12, unit: .ounces))
        #expect(!WaterStore.isValid(.nan, unit: .ounces))
        #expect(store.add(5_000, unit: .milliliters) != nil)
    }

    // MARK: The old counter

    @Test func todaysOldCounterBecomesOneEntryOnce() throws {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let d = scratch.defaults
        let clock = WaterClock(waterDate(ny, 2027, 6, 1, 15))
        // Home's format: year-month-day, unpadded.
        d.set(40, forKey: "waterOz")
        d.set("2027-6-1", forKey: "waterDay")

        let store = makeWater(d, clock, calendar: ny)
        #expect(store.entries.count == 1)
        #expect(near(store.entries.first?.milliliters, 40 * ozMl))
        #expect(store.entries.first?.date == clock.now)
        #expect(store.todayText == "40")
        #expect(d.object(forKey: "waterOz") == nil)
        #expect(d.object(forKey: "waterDay") == nil)
        #expect(d.bool(forKey: WaterStore.legacyMigratedKey))

        // An old screen writing the counter again isn't imported twice.
        d.set(48, forKey: "waterOz")
        d.set("2027-6-1", forKey: "waterDay")
        #expect(makeWater(d, clock, calendar: ny).entries.count == 1)
    }

    @Test func anOldCounterFromAnotherDayIsDropped() {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let d = scratch.defaults
        d.set(40, forKey: "waterOz")
        d.set("2027-5-31", forKey: "waterDay")

        let store = makeWater(d, WaterClock(waterDate(ny, 2027, 6, 1, 15)), calendar: ny)
        #expect(store.entries.isEmpty)
        #expect(d.object(forKey: "waterOz") == nil)
        #expect(d.object(forKey: "waterDay") == nil)
        #expect(d.bool(forKey: WaterStore.legacyMigratedKey))
    }

    // MARK: UI-test demo

    @Test func demoWaterIsShownButNeverSaved() async throws {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let d = scratch.defaults
        let clock = WaterClock(waterDate(ny, 2027, 6, 1, 9))
        let store = makeWater(d, clock, demoOunces: 58)

        #expect(store.isDemo)
        #expect(store.unit == .ounces)
        // The mockup's day: 12 + 8 + 12 + 8 + 12 + 6.
        #expect(store.todayEntries.count == 6)
        #expect(store.todayText == "58")
        #expect(store.healthStatus == .unavailable)

        try #require(store.add(12) != nil)
        #expect(store.todayText == "70")
        #expect(store.setGoal(80))
        store.setUnit(.milliliters)
        let enabled = await store.enableHealthSync()
        #expect(!enabled)
        #expect(d.data(forKey: WaterStore.entriesKey) == nil)
        #expect(d.object(forKey: WaterStore.goalKey) == nil)
        #expect(d.object(forKey: WaterStore.unitKey) == nil)
        #expect(d.object(forKey: WaterStore.healthSyncKey) == nil)

        #expect(makeWater(d, clock, demoOunces: 0).entries.isEmpty)
        // A real store on the same suite starts at zero.
        #expect(makeWater(d, clock).entries.isEmpty)

        #expect(WaterStore.launchArgumentOunces(["-uiTesting", "-waterOz", "58"]) == 58)
        #expect(WaterStore.launchArgumentOunces(["-uiTesting"]) == nil)
        #expect(WaterStore.launchArgumentOunces(["-waterOz"]) == nil)
    }

    // MARK: Apple Health

    @Test func healthGetsOneSamplePerEntryAndLosesItOnEditAndDelete() async throws {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let d = scratch.defaults
        let clock = WaterClock(waterDate(ny, 2027, 6, 1, 9))
        let health = FakeWaterHealth()
        let store = makeWater(d, clock, health: health)

        // Logged before saving to Health was on: nothing is sent.
        try #require(store.add(8) != nil)
        await store.waitForHealthSync()
        #expect(health.saved.isEmpty)
        #expect(store.healthStatus == .off)

        let enabled = await store.enableHealthSync()
        #expect(enabled)
        #expect(store.healthStatus == .on)
        #expect(store.healthSyncEnabled)
        #expect(d.bool(forKey: WaterStore.healthSyncKey))
        await store.waitForHealthSync()
        // Today's earlier entry goes once.
        #expect(health.saved.count == 1)
        let firstSample = try #require(store.entries.first?.healthSampleID)

        let added = try #require(store.add(12))
        await store.waitForHealthSync()
        #expect(health.saved.count == 2)
        let addedSample = try #require(store.entries.first(where: { $0.id == added.id })?.healthSampleID)
        #expect(near(health.saved[addedSample], 12 * ozMl))

        // An edit replaces the sample.
        #expect(store.update(added.id, amount: 16))
        await store.waitForHealthSync()
        #expect(health.deleted.contains(addedSample))
        #expect(health.saved.count == 2)
        let editedSample = try #require(store.entries.first(where: { $0.id == added.id })?.healthSampleID)
        #expect(editedSample != addedSample)
        #expect(near(health.saved[editedSample], 16 * ozMl))

        // A delete removes it.
        #expect(store.remove(added.id))
        await store.waitForHealthSync()
        #expect(health.deleted.contains(editedSample))
        #expect(health.saved.count == 1)

        // So does undo.
        let undone = try #require(store.add(24))
        await store.waitForHealthSync()
        let undoneSample = try #require(store.entries.first(where: { $0.id == undone.id })?.healthSampleID)
        #expect(store.undoLastAdd()?.id == undone.id)
        await store.waitForHealthSync()
        #expect(health.deleted.contains(undoneSample))
        #expect(health.saved.count == 1)

        // The sample's UUID is saved with the entry.
        let reopened = makeWater(d, clock, health: health)
        #expect(reopened.entries.first?.healthSampleID == firstSample)
        #expect(reopened.healthStatus == .on)
    }

    @Test func aChangeBeforeTheSaveLandsLeavesNoDuplicate() async throws {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let d = scratch.defaults
        let health = FakeWaterHealth()
        health.authorized = true
        d.set(true, forKey: WaterStore.healthSyncKey)
        let store = makeWater(d, WaterClock(waterDate(ny, 2027, 6, 1, 9)), health: health)
        #expect(store.healthStatus == .on)

        // Deleted before its save came back.
        let gone = try #require(store.add(12))
        #expect(store.remove(gone.id))
        await store.waitForHealthSync()
        #expect(health.saved.isEmpty)

        // Edited before its save came back: only the edit is in Health.
        let edited = try #require(store.add(8))
        #expect(store.update(edited.id, amount: 10))
        await store.waitForHealthSync()
        #expect(health.saved.count == 1)
        #expect(near(health.saved.values.first, 10 * ozMl))
        let sample = try #require(store.entries.first?.healthSampleID)
        #expect(health.saved[sample] != nil)
    }

    @Test func deniedOrMissingHealthKeepsWaterLocal() async throws {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let d = scratch.defaults
        let clock = WaterClock(waterDate(ny, 2027, 6, 1, 9))

        let denying = FakeWaterHealth()
        denying.grants = false
        let store = makeWater(d, clock, health: denying)
        let allowed = await store.enableHealthSync()
        #expect(!allowed)
        #expect(store.healthStatus == .denied)
        #expect(!store.healthSyncEnabled)
        try #require(store.add(8) != nil)
        await store.waitForHealthSync()
        #expect(denying.saved.isEmpty)
        #expect(store.entries.first?.healthSampleID == nil)
        #expect(store.todayText == "8")

        // Allowed later in Settings: picked up when the app comes back.
        denying.authorized = true
        store.sceneDidBecomeActive()
        #expect(store.healthStatus == .on)
        store.disableHealthSync()
        #expect(store.healthStatus == .off)

        let missing = FakeWaterHealth()
        missing.available = false
        let offline = makeWater(d, clock, health: missing)
        #expect(offline.healthStatus == .unavailable)
        let enabled = await offline.enableHealthSync()
        #expect(!enabled)
        #expect(offline.healthStatus == .unavailable)
        try #require(offline.add(12) != nil)
        #expect(offline.todayText == "20")
    }
    // MARK: Taking water off

    @Test func removingAGlassTakesTheNewestDrink() throws {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let d = scratch.defaults
        let clock = WaterClock(waterDate(ny, 2027, 6, 1, 9))
        let store = makeWater(d, clock)

        let first = try #require(store.add(8))
        clock.now = clock.now.addingTimeInterval(60)
        _ = try #require(store.add(12))
        let removed = store.removeAmount(12)
        #expect(near(removed, 12 * ozMl))
        #expect(store.entries.map(\.id) == [first.id])
        #expect(near(store.todayMilliliters, 8 * ozMl))
        #expect(store.lastChange?.kind == .removed)
        #expect(near(store.lastChange?.deltaMilliliters, -12 * ozMl))
        // Saved, not just shown.
        #expect(near(makeWater(d, clock).todayMilliliters, 8 * ozMl))
    }

    @Test func removingMoreThanTheNewestDrinkTrimsTheOneBefore() throws {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let clock = WaterClock(waterDate(ny, 2027, 6, 1, 9))
        let store = makeWater(scratch.defaults, clock)

        let first = try #require(store.add(8))
        clock.now = clock.now.addingTimeInterval(60)
        _ = try #require(store.add(12))
        let removed = store.removeAmount(16)
        #expect(near(removed, 16 * ozMl))
        // The 12 went whole; the 8 kept 4 and its time.
        #expect(store.entries.count == 1)
        #expect(store.entries.first?.id == first.id)
        #expect(store.entries.first?.date == first.date)
        #expect(near(store.entries.first?.milliliters, 4 * ozMl))
        #expect(store.todayText == "4")
    }

    @Test func removingNeverGoesBelowZero() throws {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let clock = WaterClock(waterDate(ny, 2027, 6, 1, 9))
        let store = makeWater(scratch.defaults, clock)

        // Yesterday's water is never touched.
        let yesterday = try #require(store.add(16, at: waterDate(ny, 2027, 5, 31, 20)))
        _ = try #require(store.add(8))
        #expect(store.canRemove)
        let removed = store.removeAmount(12)
        #expect(near(removed, 8 * ozMl))
        #expect(store.todayMilliliters == 0)
        #expect(!store.canRemove)
        #expect(store.entries.map(\.id) == [yesterday.id])

        // Nothing left today: nothing happens, nothing is recorded.
        let count = store.changeCount
        #expect(store.removeAmount(12) == 0)
        #expect(store.changeCount == count)
        #expect(store.removeAmount(-3) == 0)
        #expect(store.removeAmount(.nan) == 0)
    }

    @Test func undoPutsARemovalBack() throws {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let d = scratch.defaults
        let clock = WaterClock(waterDate(ny, 2027, 6, 1, 9))
        let store = makeWater(d, clock)

        let first = try #require(store.add(8))
        clock.now = clock.now.addingTimeInterval(60)
        let second = try #require(store.add(12))
        store.removeAmount(16)
        #expect(store.canUndoLast)
        #expect(store.undo())
        #expect(store.lastChange?.kind == .restored)
        #expect(near(store.lastChange?.deltaMilliliters, 16 * ozMl))
        #expect(store.entries.map(\.id) == [first.id, second.id])
        #expect(near(store.entries.first?.milliliters, 8 * ozMl))
        #expect(near(store.todayMilliliters, 20 * ozMl))
        #expect(near(makeWater(d, clock).todayMilliliters, 20 * ozMl))
        // The next undo takes back the newest add, as before.
        #expect(store.undo())
        #expect(store.entries.map(\.id) == [first.id])

        // A deleted drink comes back too.
        #expect(store.remove(first.id))
        #expect(store.undo())
        #expect(store.entries.map(\.id) == [first.id])
    }

    @Test func resetTodayClearsOnlyTodayAndCanBeUndone() throws {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let d = scratch.defaults
        let clock = WaterClock(waterDate(ny, 2027, 6, 1, 9))
        let store = makeWater(d, clock)

        let yesterday = try #require(store.add(16, at: waterDate(ny, 2027, 5, 31, 20)))
        #expect(store.setGoal(100))
        // Far too much by tapping.
        for _ in 0..<10 { store.addQuick() }
        #expect(store.reachedGoal)
        #expect(store.resetToday())
        #expect(store.todayMilliliters == 0)
        #expect(!store.reachedGoal)
        #expect(store.remainingText == "100 oz")
        #expect(store.entries.map(\.id) == [yesterday.id])
        #expect(store.lastChange?.kind == .removed)
        #expect(near(store.lastChange?.deltaMilliliters, -120 * ozMl))
        #expect(makeWater(d, clock).todayMilliliters == 0)
        #expect(!store.resetToday())

        #expect(store.undo())
        #expect(near(store.todayMilliliters, 120 * ozMl))
        #expect(store.todayEntries.count == 10)
    }

    @Test func removingKeepsHealthInStep() async throws {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let clock = WaterClock(waterDate(ny, 2027, 6, 1, 9))
        let health = FakeWaterHealth()
        let store = makeWater(scratch.defaults, clock, health: health)
        #expect(await store.enableHealthSync())

        let first = try #require(store.add(8))
        clock.now = clock.now.addingTimeInterval(60)
        let second = try #require(store.add(12))
        await store.waitForHealthSync()
        let firstSample = try #require(store.entries.first(where: { $0.id == first.id })?.healthSampleID)
        let secondSample = try #require(store.entries.first(where: { $0.id == second.id })?.healthSampleID)

        // 16 off: the 12's sample is deleted, the 8's replaced by a 4.
        store.removeAmount(16)
        await store.waitForHealthSync()
        #expect(health.deleted.contains(secondSample))
        #expect(health.deleted.contains(firstSample))
        #expect(health.saved.count == 1)
        #expect(near(health.saved.values.first, 4 * ozMl))

        // Reset deletes what is left.
        #expect(store.resetToday())
        await store.waitForHealthSync()
        #expect(health.saved.isEmpty)

        // Undo saves it again.
        #expect(store.undo())
        await store.waitForHealthSync()
        #expect(health.saved.count == 1)
        #expect(near(health.saved.values.first, 4 * ozMl))
    }
    // MARK: The day, condensed

    @Test func runsOfTheSameAmountBecomeOneRow() {
        let cal = ny
        let t = { (h: Int, m: Int) in waterDate(cal, 2027, 6, 1, h, m) }
        let entries = [
            WaterEntry(date: t(7, 5), milliliters: 8 * ozMl),
            WaterEntry(date: t(14, 10), milliliters: 12 * ozMl),
            WaterEntry(date: t(14, 20), milliliters: 12 * ozMl),
            WaterEntry(date: t(14, 40), milliliters: 12 * ozMl),
            WaterEntry(date: t(16, 0), milliliters: 16 * ozMl),
        ]
        let runs = WaterDaySummary.runs(entries.shuffled())
        #expect(runs.count == 3)
        // Newest first; the three 12s in a row are one.
        #expect(near(runs[0].milliliters, 16 * ozMl))
        #expect(runs[1].count == 3)
        #expect(runs[1].first.date == t(14, 10))
        #expect(runs[1].latest.date == t(14, 40))
        #expect(near(runs[1].total, 36 * ozMl))
        #expect(runs[2].count == 1)

        let hours = WaterDaySummary.hourly(entries, calendar: cal)
        #expect(hours.count == 24)
        #expect(near(hours[14], 36 * ozMl))
        #expect(near(hours[7], 8 * ozMl))
        #expect(hours[3] == 0)

        let totals = WaterDaySummary.totals(entries)
        #expect(totals.count == 5)
        #expect(near(totals.average, 12 * ozMl))
        #expect(totals.first == t(7, 5))
        #expect(WaterDaySummary.totals([]).count == 0)
    }

    @Test func aHundredDrinksStayAFewRows() {
        let cal = ny
        let entries = (0..<100).map { i in
            WaterEntry(date: waterDate(cal, 2027, 6, 1, 6).addingTimeInterval(Double(i) * 300),
                       milliliters: (i % 10 < 6 ? 12 : 8) * ozMl)
        }
        let runs = WaterDaySummary.runs(entries)
        // 100 drinks in runs of six 12s and four 8s: 20 rows, not 100.
        #expect(runs.count == 20)
        #expect(runs.reduce(0) { $0 + $1.count } == 100)
    }
}
#endif
