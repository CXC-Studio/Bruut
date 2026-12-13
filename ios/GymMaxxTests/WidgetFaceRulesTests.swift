#if DEBUG
import Foundation
import SwiftUI
import Testing
@testable import GymMaxx

/// The Steps and Water widgets' faces from the App Group snapshots
/// (Shared/WidgetFaceRules.swift): the numbers, the words, the large
/// widget's week and insights, the lit segments, your drink, and the
/// snapshot fields phase 6 added. A fixed calendar: Monday first, UTC,
/// English, and the mockups' Friday, 4 December 2026, at 6:42 PM.
@Suite("Widget face rules")
struct WidgetFaceRulesTests {
    private let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        c.firstWeekday = 2
        c.locale = Locale(identifier: "en_US_POSIX")
        return c
    }()

    private func date(_ day: Int, _ month: Int = 12, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        cal.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute)) ?? .distantPast
    }

    /// The mockup's day by the hour: 7,412 by 6:42 PM.
    private let hours = [0, 0, 0, 0, 0, 0, 60, 720, 880, 310, 260, 640, 1_280, 420, 350, 290, 910, 1_204, 88, 0, 0, 0, 0, 0]

    /// Friday's snapshot: Monday to Thursday 9,400, 11,200, 6,800, 10,400.
    private func snapshot(steps: Int = 7_412, hours: [Int]? = nil, miles: Double? = 3.4, usual: [Int]? = nil) -> StepsSnapshot {
        let past = [(30, 11, 9_400), (1, 12, 11_200), (2, 12, 6_800), (3, 12, 10_400)]
        var week = past.map { StepsSnapshot.Day(day: date($0.0, $0.1), steps: $0.2, goal: 10_000) }
        week.append(StepsSnapshot.Day(day: date(4), steps: steps, goal: 10_000))
        return StepsSnapshot(asOf: date(4, 12, 18, 40), day: date(4), steps: steps, goal: 10_000,
                             hours: hours ?? self.hours, week: week, miles: miles, usual: usual)
    }

    // MARK: Steps

    @Test func stepsFaceReadsTodaysSnapshot() {
        let usual = Array(repeating: 400, count: 24)
        let face = StepsFace.make(snapshot(usual: usual), now: date(4, 12, 18, 42), calendar: cal)
        #expect(face.loaded)
        #expect(face.steps == 7_412)
        #expect(face.goal == 10_000)
        #expect(face.miles == 3.4)
        #expect(face.hourNow == 18)
        #expect(face.usual == usual)
        #expect(face.metAt == nil)
        #expect(!face.met)
        #expect(abs(face.progress - 0.7412) < 0.000_1)
    }

    @Test func aSnapshotFromYesterdayIsUnavailable() {
        let face = StepsFace.make(snapshot(), now: date(5, 12, 8), calendar: cal)
        #expect(!face.loaded)
        #expect(face.steps == 0)
        #expect(face.miles == nil)
        #expect(face.hours.reduce(0, +) == 0)
    }

    @Test func noSnapshotIsNotLoaded() {
        let face = StepsFace.make(nil, now: date(4, 12, 18), calendar: cal)
        #expect(!face.loaded)
        #expect(!face.met)
        #expect(face.goal == 10_000)
        #expect(face.week.count == 7)
    }

    @Test func noReadingAndMeasuredZeroUseDifferentWidgetWords() {
        let now = date(4, 12, 18)
        let unavailable = StepsFace.make(nil, now: now, calendar: cal)
        #expect(unavailable.mediumDetail == nil)
        #expect(unavailable.mediumWords.string == "Open Bruut")
        #expect(!StepsWidgetSpeech.line(unavailable).contains("0 steps"))
        let zero = StepsFace.make(snapshot(steps: 0, hours: Array(repeating: 0, count: 24)), now: now, calendar: cal)
        #expect(zero.mediumDetail?.contains("0%") == true)
    }

    @Test func savedAndPausedDaysKeepTheCountWithoutAShortfall() {
        var snap = snapshot()
        let now = date(4, 12, 18)
        snap.week[4].excused = true
        let saved = StepsFace.make(snap, now: now, calendar: cal)
        #expect(saved.saved)
        #expect(saved.steps == 7412)
        #expect(saved.mediumDetail?.contains("%") == false)
        #expect(saved.mediumWords.string == "Day saved")
        #expect(saved.largeWords.string == "Day saved")
        #expect(StepsWidgetSpeech.line(saved).contains("Day saved"))
        snap.goal = 0
        let paused = StepsFace.make(snap, now: now, calendar: cal)
        #expect(!paused.saved)
        #expect(paused.mediumWords.string == "Goal paused")
        #expect(StepsWidgetSpeech.line(paused).contains("Goal paused"))
    }

    @Test func hourlyTotalsCannotEstablishTheMinuteAGoalWasMet() {
        var day = Array(repeating: 0, count: 24)
        day[11] = 7800
        day[12] = 200
        var snap = snapshot(steps: 8000, hours: day)
        snap.goal = 8000
        snap.asOf = date(4, 12, 12, 3)
        let face = StepsFace.make(snap, now: snap.asOf, calendar: cal)
        #expect(face.mediumWords.string == "Goal met")
    }

    @Test func theGoalIsMetInsideTheHourItWasCrossed() {
        var day = hours
        day[18] = 1_450
        day[19] = 1_620
        day[20] = 610
        day[21] = 202
        let face = StepsFace.make(snapshot(steps: 11_206, hours: day), now: date(4, 12, 21, 12), calendar: cal)
        #expect(face.met)
        let at = face.metAt ?? .distantPast
        #expect(cal.component(.hour, from: at) == 19)
        #expect(cal.component(.minute, from: at) == 45)
    }

    @Test func theWeekRunsMondayToSundayWithTodayOutlined() {
        let face = StepsFace.make(snapshot(), now: date(4, 12, 18, 42), calendar: cal)
        let states = face.week.map(\.state)
        let expected: [StepsWeekColumn.State] = [.short, .met, .short, .met, .today, .future, .future]
        #expect(states == expected)
        #expect(face.week.map(\.letter) == ["M", "T", "W", "T", "F", "S", "S"])
        #expect(face.week.first?.name == "Mon")
        #expect(face.week[4].steps == 7_412)
    }

    @Test func todayAtTheGoalIsGreenNotOutlined() {
        let face = StepsFace.make(snapshot(steps: 10_140), now: date(4, 12, 20), calendar: cal)
        #expect(face.week[4].state == .met)
    }

    @Test func theLargeWidgetsInsights() {
        let face = StepsFace.make(snapshot(), now: date(4, 12, 18, 42), calendar: cal)
        #expect(face.bestHour?.steps == 1_280)
        #expect(face.bestHour?.label == "12 PM")
        // Monday's 9,400 is short of 10,000: Tuesday and Thursday met it.
        #expect(face.daysAtGoal.met == 2)
        #expect(face.daysAtGoal.of == 5)
        #expect(face.bestDay?.steps == 11_200)
        #expect(face.bestDay?.name == "Tue")
    }

    @Test func noBestHourBeforeAStep() {
        let face = StepsFace.make(snapshot(steps: 0, hours: Array(repeating: 0, count: 24)), now: date(4, 12, 6), calendar: cal)
        #expect(face.bestHour == nil)
    }

    @Test func hourLabels() {
        #expect(StepsFace.hourLabel(0) == "12 AM")
        #expect(StepsFace.hourLabel(7) == "7 AM")
        #expect(StepsFace.hourLabel(12) == "12 PM")
        #expect(StepsFace.hourLabel(19) == "7 PM")
    }

    @Test func theMediumAndLargeWords() {
        #expect(StepsWidgetWords.medium(steps: 7_412, goal: 10_000, metAt: nil).string == "2,588 to go")
        #expect(StepsWidgetWords.medium(steps: 11_206, goal: 10_000, metAt: "7:44 PM").string == "Goal met at 7:44 PM")
        #expect(StepsWidgetWords.medium(steps: 11_206, goal: 10_000, metAt: "7:44 PM").runs.first?.weight == .met)
        #expect(StepsWidgetWords.mediumLine(miles: "3.4 mi", steps: 7_412, goal: 10_000) == "3.4 mi · 74%")
        #expect(StepsWidgetWords.large(steps: 7_412, goal: 10_000).string == "2,588 short of 10,000.")
        #expect(StepsWidgetWords.large(steps: 12_410, goal: 10_000).string == "Goal met. 2,410 over.")
    }

    @Test func thePercentNeverReadsTheGoalEarly() {
        #expect(StepsWidgetWords.percent(steps: 7_412, goal: 10_000) == 74)
        #expect(StepsWidgetWords.percent(steps: 9_999, goal: 10_000) == 99)
        #expect(StepsWidgetWords.percent(steps: 12_410, goal: 10_000) == 124)
        #expect(StepsWidgetWords.percent(steps: 500, goal: 0) == 0)
    }

    @Test func segmentsLightToTheNearestButAllOnlyAtTheGoal() {
        #expect(WidgetSegments.lit(0.7412) == 15)
        #expect(WidgetSegments.lit(0.58) == 12)
        #expect(WidgetSegments.lit(0.99) == 19)
        #expect(WidgetSegments.lit(0.999) == 19)
        #expect(WidgetSegments.lit(1) == 20)
        #expect(WidgetSegments.lit(2.5) == 20)
        #expect(WidgetSegments.lit(0) == 0)
        #expect(WidgetSegments.lit(.nan) == 0)
    }

    // MARK: The snapshot's new fields

    @Test func milesAndTheUsualDayRoundTrip() throws {
        let snap = snapshot(usual: Array(repeating: 250, count: 24))
        let data = try JSONEncoder().encode(snap)
        let back = try JSONDecoder().decode(StepsSnapshot.self, from: data)
        #expect(back == snap)
        #expect(back.miles == 3.4)
        #expect(back.usual?.count == 24)
    }

    @Test func anOlderSnapshotWithoutThemStillReads() throws {
        let old = snapshot(miles: nil, usual: nil)
        let data = try JSONEncoder().encode(old)
        let text = String(decoding: data, as: UTF8.self)
        #expect(!text.contains("miles"))
        let back = try JSONDecoder().decode(StepsSnapshot.self, from: data)
        #expect(back.miles == nil)
        #expect(back.usual == nil)
        let face = StepsFace.make(back, now: date(4, 12, 18, 42), calendar: cal)
        #expect(face.miles == nil)
        #expect(face.usual == nil)
    }

    @Test func everyWidgetKindIsReloaded() {
        #expect(StepsSnapshot.widgetKinds.contains(StepsSnapshot.widgetKind))
        #expect(StepsSnapshot.widgetKinds.contains("steps-more"))
        #expect(WaterSnapshot.widgetKinds.contains(WaterSnapshot.widgetKind))
        #expect(WaterSnapshot.widgetKinds.contains("water-more"))
    }

    // MARK: Water

    private let ounce = WaterSnapshot.millilitersPerOunce

    @Test func waterFaceInOunces() {
        let snap = WaterSnapshot(day: date(4), milliliters: 58 * ounce, goal: 100 * ounce, glass: 12 * ounce, ounces: true)
        let face = WaterFace.make(snap, now: date(4, 12, 15), calendar: cal)
        #expect(face.loaded)
        #expect(face.amount == 58)
        #expect(face.goal == 100)
        #expect(face.drink == 12)
        #expect(face.unit == "oz")
        #expect(face.addText == "+12 oz")
        #expect(face.drinkText == "12 oz")
        #expect(!face.met)
        #expect(abs(face.progress - 0.58) < 0.000_1)
    }

    @Test func waterFaceInMillilitres() {
        let snap = WaterSnapshot(day: date(4), milliliters: 1_890, goal: 3_000, glass: 345, ounces: false)
        let face = WaterFace.make(snap, now: date(4, 12, 15), calendar: cal)
        #expect(face.amount == 1_890)
        #expect(face.goal == 3_000)
        #expect(face.drink == 350)
        #expect(face.addText == "+350 ml")
    }

    @Test func aLitreDrinkReadsInLitres() {
        let snap = WaterSnapshot(day: date(4), milliliters: 0, goal: 3_000, glass: 1_000, ounces: false)
        let face = WaterFace.make(snap, now: date(4, 12, 15), calendar: cal)
        #expect(face.drinkText == "1 L")
        #expect(face.addText == "+1 L")
    }

    @Test func waterFromYesterdayStartsAgain() {
        let snap = WaterSnapshot(day: date(3), milliliters: 58 * ounce, goal: 100 * ounce, glass: 12 * ounce, ounces: true)
        let face = WaterFace.make(snap, now: date(4, 12, 9), calendar: cal)
        #expect(face.amount == 0)
        #expect(face.progress == 0)
    }

    @Test func noWaterSnapshotIsNotLoaded() {
        let face = WaterFace.make(nil, now: date(4), calendar: cal)
        #expect(!face.loaded)
        #expect(!face.met)
    }

    @Test func theGoalIsMetAtTheGoal() {
        let snap = WaterSnapshot(day: date(4), milliliters: 100 * ounce, goal: 100 * ounce, glass: 12 * ounce, ounces: true)
        #expect(WaterFace.make(snap, now: date(4, 12, 20), calendar: cal).met)
    }

    @Test func theMediumWidgetsWords() {
        #expect(WaterFace.mediumWords(amount: 58, goal: 100, unit: "oz").string == "42 oz to go.")
        #expect(WaterFace.mediumWords(amount: 100, goal: 100, unit: "oz").string == "Goal met.")
        #expect(WaterFace.mediumWords(amount: 104, goal: 100, unit: "oz").string == "4 oz over.")
        #expect(WaterFace.mediumWords(amount: 162, goal: 100, unit: "oz").string == "62 oz over.")
    }

    // MARK: The Live Activity's lift icon

    @Test func theIconPathsParse() {
        let line = LiftIcon.parse("M1.5 12L22.5 12").boundingRect
        #expect(abs(line.width - 21) < 0.001)
        let curve = LiftIcon.parse("M0 0C0 10 10 10 10 0Z").boundingRect
        #expect(curve.height > 0)
        let negative = LiftIcon.parse("M-2 -3L4 5").boundingRect
        #expect(abs(negative.minX + 2) < 0.001)
        #expect(abs(negative.minY + 3) < 0.001)
    }

    @Test func everyKitHasAnIcon() {
        let box = CGRect(x: 0, y: 0, width: 24, height: 24)
        for key in [LiftGlyph.barbell, LiftGlyph.dumbbell, LiftGlyph.stack, LiftGlyph.body] {
            let r = LiftIcon(name: key).path(in: box).boundingRect
            #expect(r.width > 10)
        }
    }

    @Test func displayAmountsRoundAsTheAppShowsThem() {
        let oz = WaterSnapshot(day: date(4), milliliters: 0, goal: 0, glass: 0, ounces: true)
        let ml = WaterSnapshot(day: date(4), milliliters: 0, goal: 0, glass: 0, ounces: false)
        #expect(oz.display(58 * ounce) == 58)
        #expect(ml.display(1_234.4) == 1_234)
        #expect(ml.display(345, preset: true) == 350)
    }

    // MARK: Lock Screen, rectangular

    @Test func theRectangularFaceSpacesItsRowsEvenly() {
        // About 60 on a phone (measured from a Lock Screen photo), 72 in
        // the gallery: the space over the digits is the space under them.
        for height: CGFloat in [60, 66, 72] {
            let top = LockRows.numberTop(height: height)
            let over = top + LockRows.digitsTop - LockRows.capsBottom
            let under = LockRows.barTop(height: height) - (top + LockRows.digitsBottom)
            #expect(abs(over - under) < 0.001)
            #expect(under > 0)
        }
        // On a phone the number gets more room over the bar than the old
        // fixed top (20) gave it.
        let old = LockRows.barTop(height: 60) - (20 + LockRows.digitsBottom)
        let now = LockRows.barTop(height: 60) - (LockRows.numberTop(height: 60) + LockRows.digitsBottom)
        #expect(now > old + 1.5)
    }
}
#endif
