#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

private func utcCalendar() -> Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
}

/// Noon UTC on day `n` after the fixed start, so day boundaries never wobble.
private func bodyDay(_ n: Int, hour: Int = 12) -> Date {
    Date(timeIntervalSince1970: 1_790_035_200 + 43_200 + Double(n) * 86_400 + Double(hour - 12) * 3_600)
}

private func close(_ a: Double?, _ b: Double, _ tolerance: Double = 0.000_1) -> Bool {
    guard let a else { return false }
    return abs(a - b) <= tolerance
}

private func logged(_ values: [(Int, Double)]) -> [BodyReading] {
    values.map { BodyReading(origin: .logged(UUID()), date: bodyDay($0.0), value: $0.1) }
}

private func sample(_ day: Int, _ value: Double, minute: Double = 0, source: String = "Scale", kind: BodyHealthKind = .mass, entry: UUID? = nil) -> HealthBodySample {
    HealthBodySample(id: UUID(), kind: kind, date: bodyDay(day).addingTimeInterval(minute * 60), value: value, source: source, entryID: entry)
}

@Suite("Body: units and words")
struct BodyUnitTests {
    @Test func poundsAndKilogramsRoundTrip() {
        let lb = BodyUnits.imperial
        #expect(close(lb.mass(100), 220.462_262, 0.000_01))
        #expect(close(lb.kilograms(lb.mass(84.2)), 84.2))
        #expect(close(BodyUnits.metric.mass(84.2), 84.2))
        #expect(lb.massSymbol == "lb")
        #expect(BodyUnits.metric.massSymbol == "kg")
    }

    @Test func inchesAndCentimetres() {
        let u = BodyUnits.imperial
        #expect(close(u.length(2.54), 1))
        #expect(close(u.centimetres(15), 38.1))
        #expect(u.lengthSymbol == "in")
        #expect(BodyUnits.metric.lengthSymbol == "cm")
    }

    @Test func bodyFatIsNeverConverted() {
        let u = BodyUnits.imperial
        #expect(close(u.shown(18.5, site: .bodyFat), 18.5))
        #expect(close(u.stored(18.5, site: .bodyFat), 18.5))
        #expect(u.symbol(for: .bodyFat) == "%")
        #expect(close(u.shown(100, site: .waist), 39.370_078, 0.000_01))
    }

    @Test func theAppFollowsTheLoadUnit() {
        #expect(BodyUnits.app == (LoadUnit.barbell == .kg ? BodyUnits.metric : BodyUnits.imperial))
    }

    @Test func formatting() {
        #expect(BodyFormat.one(185.25) == "185.3")
        #expect(BodyFormat.one(185) == "185.0")
        #expect(BodyFormat.one(-0.04) == "0.0")
        #expect(BodyFormat.signed(1.24) == "+1.2")
        #expect(BodyFormat.signed(-0.36) == "\u{2212}0.4")
        #expect(BodyFormat.signed(0.04) == "0.0")
        #expect(BodyFormat.spoken(-1.2, unit: "pounds") == "down 1.2 pounds")
        #expect(BodyFormat.spoken(0.01, unit: "pounds") == "no change")
    }

    @Test func parsing() {
        #expect(BodyParse.number("38.5") == 38.5)
        #expect(BodyParse.number(" 38,5 ") == 38.5)
        #expect(BodyParse.number("3.4.5") == nil)
        #expect(BodyParse.number(".") == nil)
        #expect(BodyParse.number("") == nil)
        #expect(BodyParse.number("12a") == nil)
        #expect(BodyParse.number("-4") == nil)
    }
}

@Suite("Body: sites")
struct BodySiteTests {
    @Test func everySiteBelongsToItsPart() {
        for part in BodyPart.allCases {
            for site in part.sites { #expect(site.part == part) }
        }
        #expect(Set(BodyPart.allCases.flatMap(\.sites)) == Set(BodySite.allCases))
    }

    @Test func pairsHaveALeftAndARight() {
        for part in BodyPart.allCases where part.isPair {
            #expect(part.sites.first?.side == .left)
            #expect(part.sites.last?.side == .right)
        }
        #expect(BodySite.leftArm.title == "Left upper arm")
        #expect(BodySite.waist.title == "Waist")
    }

    @Test func onlyWaistAndBodyFatGoToHealth() {
        let kinds = BodySite.allCases.compactMap(\.healthKind)
        #expect(kinds.count == 2)
        #expect(BodySite.waist.healthKind == .waist)
        #expect(BodySite.bodyFat.healthKind == .bodyFat)
        #expect(BodySite.neck.healthKind == nil)
    }

    @Test func everyPartHasAMarkOrIsBodyFat() {
        for part in BodyPart.allCases {
            let marks = BodyFigureMarks.marks(part)
            if part == .bodyFat { #expect(marks.isEmpty) } else { #expect(marks.count == part.sites.count) }
            for m in marks {
                #expect(m.x0 < m.x1)
                #expect((m.y > 0) && (m.y < 1))
                #expect(m.x1 <= MuscleArt.aspect)
            }
        }
    }

    @Test func eachSideGetsItsOwnMark() {
        let left = BodyFigureMarks.marks(.leftArm)
        let right = BodyFigureMarks.marks(.rightArm)
        #expect(left.count == 1)
        #expect(right.count == 1)
        #expect((left.first?.x1 ?? 1) < (right.first?.x0 ?? 0))
    }
}

@Suite("Body: limits")
struct BodyLimitTests {
    @Test func weights() {
        #expect(BodyLimits.isValidWeight(80))
        #expect(BodyLimits.isValidWeight(20))
        #expect(!BodyLimits.isValidWeight(19.9))
        #expect(!BodyLimits.isValidWeight(400.1))
        #expect(!BodyLimits.isValidWeight(.nan))
        #expect(!BodyLimits.isValidWeight(.infinity))
        #expect(BodyLimits.weightRangeText(.imperial) == "45–881 lb")
        #expect(BodyLimits.weightRangeText(.metric) == "20–400 kg")
    }

    @Test func dates() {
        let now = bodyDay(0)
        #expect(BodyLimits.isValidDate(now, now: now))
        #expect(BodyLimits.isValidDate(now.addingTimeInterval(240), now: now))
        #expect(!BodyLimits.isValidDate(now.addingTimeInterval(600), now: now))
        #expect(!BodyLimits.isValidDate(Date(timeIntervalSince1970: 0), now: now))
        #expect(BodyLimits.isValidDate(bodyDay(-400), now: now))
    }

    @Test func sites() {
        #expect(BodyLimits.isValid(85, site: .waist))
        #expect(!BodyLimits.isValid(8.5, site: .waist))
        #expect(BodyLimits.isValid(18, site: .bodyFat))
        #expect(!BodyLimits.isValid(80, site: .bodyFat))
        #expect(!BodyLimits.isValid(.nan, site: .neck))
    }
}

@Suite("Body: trend")
struct BodyTrendTests {
    let cal = utcCalendar()

    @Test func aSteadyWeightIsItsOwnTrend() {
        let days = BodyTrend.days(logged((0..<20).map { ($0, 80.0) }), calendar: cal)
        #expect(days.count == 20)
        #expect(days.allSatisfy { close($0.trend, 80) })
    }

    @Test func weighInsOnOneDayCountAsTheirMean() {
        let r = logged([(0, 80), (0, 82), (1, 81)])
        let days = BodyTrend.days(r, calendar: cal)
        #expect(days.count == 2)
        #expect(close(days.first?.mean, 81))
        #expect(days.first?.count == 2)
        #expect(close(days.first?.trend, 81))
    }

    @Test func theFirstDaysAverageEverythingSoFar() {
        let days = BodyTrend.days(logged([(0, 180), (1, 182), (2, 184)]), calendar: cal)
        #expect(close(days[1].trend, 181))
        #expect(close(days[2].trend, 182))
    }

    @Test func oneHeavyDayMovesTheTrendATenth() {
        let steady = (0..<30).map { ($0, 80.0) }
        let days = BodyTrend.days(logged(steady + [(30, 90)]), calendar: cal)
        #expect(close(days.last?.trend, 81))
        #expect(close(days.last?.mean, 90))
    }

    @Test func aGapCountsForTheDaysMissed() {
        let steady = (0..<30).map { ($0, 80.0) }
        let days = BodyTrend.days(logged(steady + [(36, 90)]), calendar: cal)
        let step = 1 - pow(0.9, 7.0)
        #expect(close(days.last?.trend, 80 + 10 * step))
    }

    @Test func trendOnADayUsesTheLastDayBefore() {
        let days = BodyTrend.days(logged([(0, 80), (5, 82)]), calendar: cal)
        #expect(close(BodyTrend.trend(on: bodyDay(3), in: days, calendar: cal), 80))
        #expect(close(BodyTrend.trend(on: bodyDay(5), in: days, calendar: cal), days[1].trend))
        #expect(BodyTrend.trend(on: bodyDay(-1), in: days, calendar: cal) == nil)
    }

    @Test func changeOverAPeriodFollowsARealSlope() {
        // 0.1 kg a day down for 100 days: the trend's 30-day change settles at 3.
        let days = BodyTrend.days(logged((0...100).map { ($0, 100 - 0.1 * Double($0)) }), calendar: cal)
        #expect(close(BodyTrend.change(over: 30, in: days, calendar: cal), -3, 0.01))
        #expect(close(BodyTrend.change(over: 7, in: days, calendar: cal), -0.7, 0.01))
        #expect(close(BodyTrend.weeklyRate(days, calendar: cal), -0.7, 0.01))
    }

    @Test func noChangeWithoutTheHistory() {
        let days = BodyTrend.days(logged((0..<20).map { ($0, 80.0) }), calendar: cal)
        #expect(BodyTrend.change(over: 30, in: days, calendar: cal) == nil)
        #expect(BodyTrend.change(over: 7, in: days, calendar: cal) != nil)
        let short = BodyTrend.days(logged((0..<10).map { ($0, 80.0) }), calendar: cal)
        #expect(BodyTrend.weeklyRate(short, calendar: cal) == nil)
        #expect(BodyTrend.weeklyRate([], calendar: cal) == nil)
    }
}

@Suite("Body: merging with Apple Health")
struct BodyMergeTests {
    @Test func aScaleWeighInTypedInTooCountsOnce() {
        let id = UUID()
        let mine = [(id: id, date: bodyDay(0), value: 80.0)]
        let out = BodyMerge.merge(logged: mine, health: [sample(0, 80.02, minute: 1)], tolerance: BodyMerge.sameKilograms)
        #expect(out.count == 1)
        #expect(out.first?.entryID == id)
    }

    @Test func bruutsOwnSampleIsTheEntry() {
        let id = UUID()
        let mine = [(id: id, date: bodyDay(0), value: 80.0)]
        // Saved for the entry, even if the entry moved since.
        let out = BodyMerge.merge(logged: mine, health: [sample(3, 81, entry: id)], tolerance: BodyMerge.sameKilograms)
        #expect(out.count == 1)
    }

    @Test func anOrphanedBruutSampleStays() {
        let out = BodyMerge.merge(logged: [], health: [sample(0, 80, entry: UUID())], tolerance: BodyMerge.sameKilograms)
        #expect(out.count == 1)
        #expect(out.first?.isLogged == false)
    }

    @Test func oneScaleThroughTwoAppsCountsOnce() {
        let out = BodyMerge.merge(logged: [], health: [sample(0, 80, source: "Withings"), sample(0, 80.01, minute: 0.5, source: "Health")],
                                  tolerance: BodyMerge.sameKilograms)
        #expect(out.count == 1)
        #expect(out.first?.sourceName == "Withings")
    }

    @Test func differentWeighInsStay() {
        let id = UUID()
        let mine = [(id: id, date: bodyDay(0), value: 80.0)]
        let out = BodyMerge.merge(logged: mine,
                                  health: [sample(0, 80, minute: 10), sample(0, 81, minute: 1), sample(1, 80)],
                                  tolerance: BodyMerge.sameKilograms)
        #expect(out.count == 4)
        #expect(out.map(\.date) == out.map(\.date).sorted())
    }

    @Test func syncIdentifierRoundTrips() {
        let id = UUID()
        #expect(BodyMerge.entryID(fromSyncIdentifier: BodyMerge.syncIdentifier(id)) == id)
        #expect(BodyMerge.entryID(fromSyncIdentifier: "bruut.water." + id.uuidString) == nil)
        #expect(BodyMerge.entryID(fromSyncIdentifier: nil) == nil)
        #expect(BodyMerge.entryID(fromSyncIdentifier: "bruut.body.nope") == nil)
    }

    @Test func lowerBound() {
        let ds = [bodyDay(0), bodyDay(2), bodyDay(4)]
        #expect(BodyMerge.lowerBound(ds, bodyDay(-1)) == 0)
        #expect(BodyMerge.lowerBound(ds, bodyDay(2)) == 1)
        #expect(BodyMerge.lowerBound(ds, bodyDay(3)) == 2)
        #expect(BodyMerge.lowerBound(ds, bodyDay(5)) == 3)
    }
}

@Suite("Body: ranges")
struct BodyRangeTests {
    let cal = utcCalendar()

    @Test func aMonthKeepsTheLastMonth() {
        let days = BodyTrend.days(logged((0...100).map { ($0, 80.0) }), calendar: cal)
        let month = BodyRange.month.points(days, now: bodyDay(100), calendar: cal)
        #expect((29...32).contains(month.count))
        #expect(month.last?.day == days.last?.day)
        #expect(BodyRange.all.points(days, now: bodyDay(100), calendar: cal).count == days.count)
    }

    @Test func allTimeGoesWeeklyPastFourteenMonths() {
        let days = BodyTrend.days(logged((0...500).map { ($0, 80.0 + Double($0 % 3)) }), calendar: cal)
        let all = BodyRange.all.points(days, now: bodyDay(500), calendar: cal)
        #expect(all.count < 80)
        #expect(all.count > 70)
        #expect(all.last?.day == days.last?.day)
        #expect(all.reduce(0) { $0 + $1.count } == 501)
        #expect(close(all.last?.trend, days.last?.trend ?? 0))
    }

    @Test func shortRangesStayDaily() {
        let days = BodyTrend.days(logged((0...500).map { ($0, 80.0) }), calendar: cal)
        let year = BodyRange.year.points(days, now: bodyDay(500), calendar: cal)
        #expect((364...367).contains(year.count))
    }
}

@Suite("Body: goal")
struct BodyGoalTests {
    @Test func direction() {
        #expect(BodyGoalDirection.from(goal: 75, current: 80) == .lose)
        #expect(BodyGoalDirection.from(goal: 85, current: 80) == .gain)
        #expect(BodyGoalDirection.from(goal: 80.1, current: 80) == .hold)
    }

    @Test func tone() {
        #expect(BodyChangeTone.of(-0.5, direction: .lose) == .toward)
        #expect(BodyChangeTone.of(0.5, direction: .lose) == .away)
        #expect(BodyChangeTone.of(0.5, direction: .gain) == .toward)
        #expect(BodyChangeTone.of(-0.5, direction: .gain) == .away)
        #expect(BodyChangeTone.of(-0.5, direction: nil) == .neutral)
        #expect(BodyChangeTone.of(-0.5, direction: .hold) == .neutral)
        #expect(BodyChangeTone.of(-0.01, direction: .lose) == .neutral)
    }

    @Test func progress() {
        #expect(close(BodyGoalMath.progress(start: 90, current: 85, goal: 80), 0.5))
        #expect(close(BodyGoalMath.progress(start: 90, current: 92, goal: 80), 0))
        #expect(close(BodyGoalMath.progress(start: 90, current: 78, goal: 80), 1))
        #expect(close(BodyGoalMath.progress(start: 70, current: 75, goal: 80), 0.5))
        #expect(close(BodyGoalMath.progress(start: 80, current: 80, goal: 80), 1))
        #expect(close(BodyGoalMath.remaining(current: 85, goal: 80, start: 90), 5))
        #expect(close(BodyGoalMath.remaining(current: 75, goal: 80, start: 70), 5))
        #expect(close(BodyGoalMath.remaining(current: 79, goal: 80, start: 90), 0))
        #expect(BodyGoalMath.reached(current: 80.1, goal: 80, start: 90))
        #expect(!BodyGoalMath.reached(current: 81, goal: 80, start: 90))
        #expect(BodyGoalMath.reached(current: 80, goal: 80, start: 70))
    }
}

@Suite("Body: keypad")
struct BodyDraftTests {
    @Test func opensOnTheLastValue() {
        let d = BodyDraft(185.2)
        #expect(d.text == "185.2")
        #expect(d.fresh)
        #expect(d.value == 185.2)
        #expect(BodyDraft(185).text == "185")
        #expect(BodyDraft(nil).display == "0")
        #expect(BodyDraft(nil).value == nil)
    }

    @Test func theFirstDigitReplaces() {
        var d = BodyDraft(185.2)
        d.press("1"); d.press("8"); d.press("4")
        #expect(d.text == "184")
        #expect(!d.fresh)
        let point = d.press(".")
        #expect(point)
        let five = d.press("5")
        #expect(five)
        #expect(d.text == "184.5")
        let six = d.press("6")
        #expect(!six)
        let secondPoint = d.press(".")
        #expect(!secondPoint)
        #expect(d.text == "184.5")
    }

    @Test func limitsWholeDigits() {
        var d = BodyDraft(nil)
        d.press("1"); d.press("8"); d.press("4")
        let fourth = d.press("4")
        #expect(!fourth)
        #expect(d.text == "184")
    }

    @Test func backspace() {
        var d = BodyDraft(185.2)
        d.press("⌫")
        #expect(d.text == "")
        let again = d.press("⌫")
        #expect(!again)
        d.press("7"); d.press("⌫")
        #expect(d.text == "")
    }

    @Test func leadingZeroAndPoint() {
        var d = BodyDraft(nil)
        d.press("0"); d.press("5")
        #expect(d.text == "5")
        var e = BodyDraft(nil)
        e.press(".")
        #expect(e.text == "0.")
        #expect(e.value == 0.0)
        let letter = e.press("x")
        #expect(!letter)
    }

    @Test func nudges() {
        var d = BodyDraft(185.2)
        d.nudge(0.1)
        #expect(d.text == "185.3")
        #expect(!d.fresh)
        d.nudge(-1)
        #expect(d.text == "184.3")
        d.nudge(0.7)
        #expect(d.text == "185")
        var e = BodyDraft(nil)
        e.nudge(-1)
        #expect(e.text == "0.1")
    }
}
#endif
