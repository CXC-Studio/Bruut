#if DEBUG
import Foundation
import SwiftUI
import Testing
@testable import GymMaxx

/// Build 32, the Health tab's audit: what is saved can be corrected and put
/// back, a goal hit exactly counts, and nothing says more than was read.
@MainActor
@Suite("Build 32 audit: Health", .serialized)
struct Build32HealthFixesTests {
    private var utc: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.firstWeekday = 2
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    private func at(_ month: Int, _ day: Int, _ hour: Int = 12, year: Int = 2026) -> Date {
        utc.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private func withScratch(_ body: (UserDefaults) throws -> Void) rethrows {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        try body(scratch.defaults)
    }

    // MARK: Supplements (P3 F1, F2)

    private func stack(_ d: UserDefaults) -> (store: SupplementStore, ids: [UUID]) {
        let store = SupplementStore(defaults: d)
        for (name, dose) in [("Creatine", "5 g"), ("Vitamin D3", "2,000 IU"), ("Zinc", "15 mg")] {
            store.save(SupplementEntry(name: name, dose: dose, slot: .morning))
        }
        return (store, store.items.map(\.id))
    }

    @Test func aTickedSupplementCanBeCorrected() throws {
        try withScratch { d in
            let (store, ids) = stack(d)
            store.toggle(ids[0])
            let ticks = store.items[0].takenDays
            #expect(ticks.count == 1)
            var edit = store.items[0]
            edit.name = " Creatine monohydrate "
            edit.dose = "10 g"
            #expect(store.save(edit))
            #expect(store.items[0].name == "Creatine monohydrate")
            #expect(store.items[0].dose == "10 g")
            #expect(store.items[0].takenDays == ticks)
            // Kept, and read again.
            #expect(SupplementStore(defaults: d).items.first?.dose == "10 g")
            edit.name = "  "
            #expect(!store.save(edit))
            #expect(store.items[0].name == "Creatine monohydrate")
        }
    }

    @Test func aDeletedSupplementComesBackWithItsTicks() throws {
        try withScratch { d in
            let (store, ids) = stack(d)
            store.toggle(ids[1])
            let before = store.items
            store.delete(ids[1])
            #expect(store.items.map(\.id) == [ids[0], ids[2]])
            #expect(store.deleted?.entry.name == "Vitamin D3")
            #expect(store.undoDelete())
            #expect(store.items == before)
            #expect(SupplementStore(defaults: d).items == before)
            #expect(store.deleted == nil)
            #expect(!store.undoDelete())
            // Time is up: nothing to put back.
            store.delete(ids[0])
            store.forgetDeleted()
            #expect(!store.undoDelete())
            #expect(store.items.count == 2)
        }
    }

    // MARK: Water (P5 N1, N5, F12; P3 F4, F14, N6)

    private func water(_ d: UserDefaults, locale: String = "en_US") -> WaterStore {
        let now = at(6, 1)
        return WaterStore(defaults: d, calendar: utc, locale: Locale(identifier: locale), now: { now }, health: FakeWaterHealth())
    }

    @Test func theGoalHitExactlyCountsInAnyOrder() {
        for (goal, drinks) in [(96.0, [12.0, 12, 12, 16, 16, 12, 16]), (80, [16, 20, 16, 16, 12])] {
            withScratch { d in
                let store = water(d)
                #expect(store.setGoal(goal))
                for oz in drinks.dropLast() { #expect(store.add(oz) != nil) }
                #expect(!store.reachedGoal)
                #expect(store.add(drinks[drinks.count - 1]) != nil)
                #expect(store.reachedGoal)
                #expect(store.goalLine == "Goal met")
            }
        }
        // An ounce short is still short.
        let oz = WaterUnit.ounces
        #expect(!oz.reached(oz.inMilliliters(95), goal: oz.inMilliliters(96)))
        #expect(!oz.reached(oz.inMilliliters(95), goal: 0))
    }

    @Test func theCardSaysWhatIsLeftAsStepsDoes() {
        withScratch { d in
            let store = water(d)
            #expect(store.goalLine == "No goal set")
            store.setGoal(100)
            #expect(store.goalLine == "Goal 100 oz")
            store.add(24)
            #expect(store.goalLine == "76 oz to go of 100")
            #expect(store.addedSpoken(store.unit.inMilliliters(12)) == "Added 12 ounces. 24 ounces today.")
            store.add(88)
            #expect(store.goalLine == "Goal met, 12 oz over")
        }
    }

    @Test func millilitresAreGroupedBothSides() {
        withScratch { d in
            let store = water(d, locale: "en_GB")
            #expect(store.unit == .milliliters)
            store.setGoal(3_000)
            store.add(1_250)
            #expect(store.goalLine == "\(1_750.formatted()) ml to go of \(3_000.formatted())")
        }
    }

    @Test func theBottleFillsBeforeThereIsAGoal() {
        withScratch { d in
            let store = water(d)
            #expect(store.bottleFill == 0)
            store.addQuick()
            store.addQuick()
            #expect(abs(store.bottleFill - 0.25) < 0.001)
            // Only a drawing: there is still no goal.
            #expect(!store.hasGoal && store.progress == 0)
            store.setGoal(48)
            #expect(abs(store.bottleFill - 0.5) < 0.001)
        }
    }

    @Test func theSpokenWeekIsTheOneOnTheCard() {
        let oz = WaterUnit.ounces
        let days = [80, 100, 120].map { oz.inMilliliters($0) }
        #expect(WaterDayWords.week(met: 2, milliliters: days, goal: oz.inMilliliters(100), unit: oz)
                == "Average 100 ounces a day. 2 of 3 days at the goal of 100 ounces")
        #expect(WaterDayWords.week(met: 0, milliliters: days, goal: 0, unit: oz) == "Average 100 ounces a day")
        #expect(WaterDayWords.week(met: 0, milliliters: [], goal: 0, unit: oz) == "Your average shows tomorrow")
    }

    // MARK: Steps (P4 F1, F3, F5, N5; P3 F5, F8)

    private func values(_ from: Date, _ steps: [Int]) -> [Date: StepDayValue] {
        Dictionary(uniqueKeysWithValues: steps.enumerated().map { i, s in
            let day = utc.startOfDay(for: from.addingTimeInterval(Double(i) * 86_400))
            return (day, StepDayValue(date: day, steps: s, goal: 8_000))
        })
    }

    private func week(_ days: [Date: StepDayValue], at now: Date, holding date: Date? = nil) -> StepPeriod {
        StepBuckets.period(.week, containing: date ?? now, days: days, now: now, calendar: utc)
    }

    @Test func aMorningNeverCollapsesTheWeek() {
        // Last week 10,000 a day; Monday, Dec 14, 8 AM, 300 so far.
        let days = values(at(12, 7), Array(repeating: 10_000, count: 7) + [300])
        let monday = at(12, 14, 8)
        let this = week(days, at: monday), last = week(days, at: monday, holding: at(12, 9))
        #expect(this.averaged == 0 && this.total == 300)
        #expect(StepBuckets.change(this, from: last) == nil)
    }

    @Test func aPartWeekMeetsAsManyDaysOfTheOneBefore() throws {
        // Mon and Tue 6,000 last week, then 14,000 a day; 7,000 both days this week.
        let days = values(at(12, 7), [6_000, 6_000, 14_000, 14_000, 14_000, 14_000, 14_000, 7_000, 7_000, 500])
        let wednesday = at(12, 16, 9)
        let this = week(days, at: wednesday), last = week(days, at: wednesday, holding: at(12, 9))
        #expect(this.average == 7_000)
        let change = try #require(StepBuckets.change(this, from: last))
        #expect(change == 1_000)
        #expect(StepBuckets.changeWords(change, this) == "\(1_000.formatted()) more a day than last week by this point")
        #expect(StepBuckets.changeWords(-1_200, last) == "\(1_200.formatted()) fewer a day than the week before")
        #expect(StepBuckets.changeWords(0, last) == "same as the week before")
    }

    @Test func mostStepsNeedsFourWeeksToBeTheMostOf() {
        #expect(StepsHero.mostLine(count: 3_300, earlier: [3_200]) == nil)
        #expect(StepsHero.mostLine(count: 12_000, earlier: Array(repeating: 9_000, count: 30)) == "Most steps in 30 days")
        #expect(StepsHero.mostLine(count: 9_000, earlier: Array(repeating: 9_000, count: 30)) == nil)
    }

    @Test func aLoweredGoalSaysWhy() {
        // Finished 7 PM on Dec 15; the 36 hours end at 7 AM on Dec 17.
        let finish = at(12, 15, 19)
        let sameDay = StepGoal.legLine(goal: 5_500, finish: finish, now: at(12, 15, 21), calendar: utc)
        #expect(sameDay.hasPrefix("Legs today. Goal is \(5_500.formatted()) until "))
        let next = StepGoal.legLine(goal: 5_500, finish: finish, now: at(12, 16, 9), calendar: utc)
        #expect(next.hasPrefix("Legs yesterday."))
        #expect(next.hasSuffix(" tomorrow."))
        #expect(StepGoal.legLine(goal: 5_500, finish: nil, now: finish, calendar: utc) == "Goal is \(5_500.formatted()) after leg training.")
    }

    @Test func stepsSayWhatCameBack() {
        #expect(HealthPageWords.stepsMissing(loaded: false, any: false).isEmpty)
        #expect(HealthPageWords.stepsMissing(loaded: true, any: true) == "No reading today")
        #expect(HealthPageWords.stepsMissing(loaded: true, any: false) == "No steps came back")
    }

    @Test func theAskClearsTheTabBar() {
        #expect(HealthStepsAskPage.footRoom(navRoom: 0) == 8)
        // The nav's top edge is 62 over the safe area; 12 clear of it.
        let room = HealthStepsAskPage.footRoom(navRoom: BottomNav.floating(workout: false) + 20)
        #expect(room == BottomNav.floating(workout: false) + 12)
    }

    @Test func aRefreshSaysWhetherItReadAnything() {
        #expect(RefreshWalk.outcome(read: true) == "Updated")
        #expect(RefreshWalk.outcome(read: false) == "Nothing to update")
    }

    // MARK: Body (P6 F2, F3, F4, F6)

    private func bodyStore(_ d: UserDefaults, health: FakeBodyHealth? = nil, now: Date) -> BodyStore {
        BodyStore(defaults: d, calendar: utc, units: .imperial, now: { now }, health: health ?? FakeBodyHealth())
    }

    /// "Dec 2", in the phone's own order.
    private func short(_ date: Date) -> String { date.formatted(.dateTime.month(.abbreviated).day()) }

    @Test func theWeighInNamesItsDay() {
        let now = at(12, 16)
        #expect(HltWeighInWords.whenLabel(at(12, 16, 7), calendar: utc, now: now) == "WHEN · TODAY")
        #expect(HltWeighInWords.whenLabel(at(12, 15, 7), calendar: utc, now: now) == "WHEN · YESTERDAY")
        #expect(HltWeighInWords.whenLabel(at(12, 2, 7), calendar: utc, now: now) == "WHEN · \(short(at(12, 2)).uppercased())")
        #expect(HltWeighInWords.whenLabel(at(12, 2, 7, year: 2025), calendar: utc, now: now).contains("2025"))
    }

    @Test func aMissedDayIsComparedWithTheOneBeforeIt() {
        withScratch { d in
            let now = at(12, 16)
            let store = bodyStore(d, now: now)
            store.addWeight(kilograms: 80, at: at(12, 2))
            store.addWeight(kilograms: 84, at: at(12, 15))
            #expect(store.reading(before: now)?.value == 84)
            #expect(store.reading(before: at(12, 10))?.value == 80)
            #expect(store.reading(before: at(12, 1)) == nil)
            #expect(HltWeighInWords.before(at(12, 15), weighed: now, calendar: utc, now: now) == "yesterday")
            #expect(HltWeighInWords.before(at(12, 10), weighed: now, calendar: utc, now: now) == "last time")
            #expect(HltWeighInWords.before(at(12, 2), weighed: at(12, 10), calendar: utc, now: now) == short(at(12, 2)))
        }
    }

    @Test func stoppingTheSaveKeepsTheScalesWeighIns() async {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let health = FakeBodyHealth()
        health.samples = [HealthBodySample(id: UUID(), kind: .mass, date: at(12, 14), value: 82, source: "Scale", entryID: nil)]
        let store = bodyStore(scratch.defaults, health: health, now: at(12, 16))
        await store.enableHealthSync()
        await store.waitForHealthSync()
        #expect(store.readings.count == 1)
        store.disableHealthSync()
        #expect(!store.healthSyncEnabled)
        #expect(store.readings.count == 1)
        // Still nothing new goes to Health.
        store.addWeight(kilograms: 81, at: at(12, 15))
        await store.waitForHealthSync()
        #expect(health.saved.isEmpty)
    }

    @Test func aDeletedWeighInAndMeasurementComeBack() async throws {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let health = FakeBodyHealth()
        let store = bodyStore(scratch.defaults, health: health, now: at(12, 16))
        await store.enableHealthSync()
        let entry = try #require(store.addWeight(kilograms: 80, at: at(12, 15)))
        await store.waitForHealthSync()
        #expect(store.deleteWeight(entry.id))
        await store.waitForHealthSync()
        #expect(store.readings.isEmpty && health.saved.isEmpty)
        #expect(store.removed?.message == "Weigh-in deleted")
        #expect(store.undoRemoval())
        await store.waitForHealthSync()
        #expect(store.weight(entry.id)?.kilograms == 80)
        #expect(store.weight(entry.id)?.date == entry.date)
        // Its copy in Apple Health went with it, and is saved again once.
        #expect(health.saved.values.map(\.entry) == [entry.id])
        #expect(store.removed == nil && !store.undoRemoval())

        let waist = try #require(store.addMeasurements([.waist: 86], at: at(12, 15)).first)
        #expect(store.deleteMeasurement(waist.id))
        #expect(store.removed?.message == "Measurement deleted")
        #expect(store.undoRemoval())
        #expect(store.latest(.waist)?.value == 86)
        // On disk too, in the form the last build reads.
        let again = bodyStore(scratch.defaults, now: at(12, 16))
        #expect(again.weights.count == 1 && again.measurements.count == 1)
    }

    @Test func theWeightChartCountsBackFromToday() {
        let days = [TrendDay(day: at(6, 1, 0), mean: 84, trend: 84, count: 1), TrendDay(day: at(6, 20, 0), mean: 82, trend: 83, count: 1)]
        let now = at(12, 16)
        #expect(BodyRange.quarter.points(days, now: now, calendar: utc).isEmpty)
        #expect(BodyRange.year.points(days, now: now, calendar: utc).count == 2)
        #expect(BodyRange.all.points(days, now: now, calendar: utc).count == 2)
        #expect(HltWeight.isOld(at(12, 2), now: now, calendar: utc))
        #expect(!HltWeight.isOld(at(12, 3), now: now, calendar: utc))
    }

    @Test func aBreakHasNoPace() throws {
        try withScratch { d in
            let store = bodyStore(d, now: at(12, 16))
            for (day, kg) in [(1, 84.0), (8, 83.6), (15, 83.2), (22, 82.8)] { store.addWeight(kilograms: kg, at: at(10, day)) }
            let then = try #require(HltWeight.trendLine(store, now: at(10, 23)))
            #expect(then.hasSuffix("a week"))
            let later = try #require(HltWeight.trendLine(store, now: at(12, 16)))
            #expect(later.contains("last weighed"))
            #expect(!later.contains("a week"))
        }
    }

    // MARK: Measurements (P6 F1, N7)

    @Test func measurementsReadAsSentences() {
        #expect(MsrWords.lastMeasured(.now, calendar: .current) == "Last measured today")
        #expect(MsrWords.photosStay == "Stays on this phone. Not in your backup.")
        #expect(MsrHealthCard.keyRoom(13) >= 44)
    }
}
#endif
