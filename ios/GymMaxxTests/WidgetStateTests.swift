#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// The Today's Workout and State widgets' data and rules, and the widgets'
/// text rules: what the app writes, which state wins, and how a tag or a
/// time reads. Pure: nothing is read from or saved to the phone.
@MainActor
@Suite("Today and State widgets")
struct WidgetStateTests {
    private var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.firstWeekday = 2
        c.timeZone = TimeZone(identifier: "America/New_York")!
        return c
    }

    private var now: Date { cal.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 15))! }
    private var tomorrow: Date { cal.date(byAdding: .day, value: 1, to: now)! }

    private let trained = TodaySnapshot.Trained(name: "Push Day", seconds: 3_720, sets: 18, volume: 41_250, records: 1)

    private func today(trained: TodaySnapshot.Trained? = nil, record: String? = nil, restDay: Bool = false,
                       deload: Bool = false) -> TodaySnapshot {
        TodaySnapshot(day: cal.startOfDay(for: now), name: "Push Day", programWeek: deload ? 4 : 0, deload: deload,
                      lifts: [.init(name: "Bench Press", sets: 4, reps: 6, top: "230", glyph: LiftGlyph.barbell),
                              .init(name: "Dip", sets: 3, reps: 10, top: "BW", glyph: LiftGlyph.barbell)],
                      trained: trained, record: record, restDay: restDay)
    }

    private func widget(readiness: Int? = nil, streak: Int = 0, week: [Bool] = []) -> WidgetSnapshot {
        let snapshot = WidgetSnapshot(day: cal.startOfDay(for: now), streak: streak, week: week,
                                      workoutName: "Push Day", workoutDetail: "Bench 230 × 6", programWeek: 0)
        guard let readiness else { return snapshot }
        let bytes = try! JSONEncoder().encode(snapshot)
        var prior = try! JSONSerialization.jsonObject(with: bytes) as! [String: Any]
        prior["readiness"] = readiness
        prior["verdict"] = "Retired"
        let result = try! JSONDecoder().decode(WidgetSnapshot.self, from: JSONSerialization.data(withJSONObject: prior))
        #expect(result == snapshot)
        return result
    }

    // MARK: Snapshot

    @Test func theSnapshotRoundTripsAndIsSmall() throws {
        let snap = today(trained: trained, record: "Bench Press · 235 × 5")
        let data = try JSONEncoder().encode(snap)
        #expect(data.count < 2_000)
        #expect(try JSONDecoder().decode(TodaySnapshot.self, from: data) == snap)
    }

    @Test func todaysStatesEndAtMidnight() {
        let snap = today(trained: trained, record: "Bench Press · 235 × 5", restDay: true)
        #expect(snap.todaysTrained(on: now, calendar: cal) == trained)
        #expect(snap.todaysRecord(on: now, calendar: cal) == "Bench Press · 235 × 5")
        #expect(snap.isRestDay(on: now, calendar: cal))
        #expect(snap.todaysTrained(on: tomorrow, calendar: cal) == nil)
        #expect(snap.todaysRecord(on: tomorrow, calendar: cal) == nil)
        #expect(!snap.isRestDay(on: tomorrow, calendar: cal))
    }

    @Test func thePlanReadsInOneLine() {
        let snap = today()
        #expect(snap.sizeLine == "2 lifts · 7 sets")
        #expect(snap.detailLine == "Bench 230 × 6 · 2 lifts · 7 sets")
        #expect(TodaySnapshot.trainedLine(trained) == "Push · 62 min · 18 sets · \(WidgetText.number(41_250)) lb")
    }

    // MARK: Which state wins

    @Test func aRecordBeatsEverything() {
        let s = DayState.pick(today: today(trained: trained, record: "Bench Press · 235 × 5"),
                              widget: widget(readiness: 84, streak: 3, week: [true, true]), now: now, calendar: cal)
        #expect(s == .record("Bench Press · 235 × 5"))
    }

    @Test func trainedBeatsReadiness() {
        let s = DayState.pick(today: today(trained: trained), widget: widget(readiness: 40), now: now, calendar: cal)
        #expect(s == .trained(trained))
    }

    @Test(arguments: [94, 86, 31, 84, 96])
    func cachedScoresNeverGiveTrainingAdvice(_ score: Int) {
        let state = DayState.pick(today: today(), widget: widget(readiness: score), now: now, calendar: cal)
        #expect(state == .upNext(name: "Push Day", detail: today().detailLine))
    }

    @Test func oldPlansNeedRefreshing() throws {
        func missingVersion<T: Codable>(_ snapshot: T) throws -> Bool {
            let data = try JSONEncoder().encode(snapshot)
            var legacy = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
            legacy.removeValue(forKey: "planVersion")
            let oldData = try JSONSerialization.data(withJSONObject: legacy)
            return (try? JSONDecoder().decode(T.self, from: oldData)) == nil
        }
        #expect(try missingVersion(today()))
        #expect(try missingVersion(widget(readiness: 50)))
    }

    @Test func aStreakShowsOnlyOnceTheWeekIsOnTarget() {
        let on = DayState.pick(today: today(), widget: widget(streak: 6, week: [true, true, true]), now: now, calendar: cal)
        #expect(on == .streak(weeks: 6))
        let notYet = DayState.pick(today: today(), widget: widget(streak: 6, week: [true, false, false]), now: now, calendar: cal)
        #expect(notYet == .upNext(name: "Push Day", detail: today().detailLine))
    }

    @Test func ignoreLegacyRestButRespectDeload() {
        let rest = DayState.pick(today: today(restDay: true), widget: widget(week: [true, false]), now: now, calendar: cal)
        #expect(rest == .upNext(name: "Push Day", detail: today().detailLine))
        let deload = DayState.pick(today: today(deload: true), widget: widget(), now: now, calendar: cal)
        #expect(deload == .deload(week: 4))
        // Yesterday's record ends with its day. The plan is still the next
        // workout: nothing has been logged since (build 32).
        let stale = DayState.pick(today: today(trained: trained, record: "Bench Press · 235 × 5"), widget: widget(),
                                  now: tomorrow, calendar: cal)
        #expect(stale == .upNext(name: "Push Day", detail: today().detailLine))
        // Nothing written yet: the main snapshot's plan.
        #expect(DayState.pick(today: nil, widget: widget(), now: now, calendar: cal) == .upNext(name: "Push Day", detail: "Bench 230 × 6"))
    }

    // MARK: Text rules

    @Test func tagsAreShortCaps() {
        #expect(WidgetText.tag("Push Day") == "PUSH")
        #expect(WidgetText.tag("Upper B") == "UPPER B")
        #expect(WidgetText.tag("Your workout") == "WORKOUT")
        #expect(WidgetText.tag("Bench & Overhead Press") == "BENCH")
        #expect(WidgetText.tag("  ") == "WORKOUT")
        #expect(WidgetText.tag("Day") == "DAY")
    }

    @Test func durationsReadLikeTheTimer() {
        #expect(WidgetText.duration(0) == "0:00")
        #expect(WidgetText.duration(2_885) == "48:05")
        #expect(WidgetText.duration(3_730) == "62:10")
        #expect(WidgetText.minutes(30) == "<1 min")
        #expect(WidgetText.minutes(3_720) == "62 min")
    }

    @Test func todaysRowsMatchHomesBoard() {
        let lift = Mock.lifts[0]
        let item = TodayWorkout.Item(lift: lift, sets: [.init(weight: 225, reps: 6), .init(weight: 230, reps: 6),
                                                        .init(weight: 230, reps: 5)])
        let row = HomeWidgets.planLifts([item])[0]
        #expect(row.name == item.shown.name)
        #expect(row.scheme == "3 sets")
        #expect(row.top == "Varies")
        let repeated = TodayWorkout.Item(lift: lift, sets: Array(repeating: .init(weight: 185, reps: 10), count: 3))
        let full = HomeWidgets.planLifts([repeated])[0]
        #expect(full.scheme == "3 × 10")
        #expect(full.top == Units.text(185))
        let visible = HomeWidgets.compactPlan([repeated])[0]
        #expect(visible.top == "Check" && visible.reviewInApp == true && visible.scheme == "3 sets")
        let mixed = TodayWorkout.Item(lift: lift, sets: [185, 155, 155].map { .init(weight: $0, reps: 10) })
        #expect(HomeWidgets.planLifts([mixed])[0].top == "Varies")
        let entry = SetEntry(weight: 185, reps: 10, prevWeight: 0, prevReps: 0, repsRight: 9)
        #expect(HomeWidgets.activeLift(lift, entries: [entry]).top == "Varies")
        let typed = SetEntry(weight: 435, reps: 1, prevWeight: 0, prevReps: 0)
        let preview = HomeWidgets.activeLift(lift, entries: [typed])
        #expect(preview.top == "Entry" && preview.scheme == "1 set")
        var inProgress = today()
        inProgress.activeStart = now
        inProgress.lifts = [preview]
        #expect(inProgress.detailLine == inProgress.sizeLine)
    }

    @Test func expiredSessionsDoNotBecomeTomorrowsPlan() {
        var live = SessionSnapshot.sample(now: now)
        var detail = today()
        var short = widget()
        var unknown = live
        unknown.previewVersion = 8
        #expect(!unknown.isLive(at: now))
        if let data = try? JSONEncoder().encode(live),
           var stored = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            stored.removeValue(forKey: "previewVersion")
            let old = try? JSONSerialization.data(withJSONObject: stored)
            #expect(old.flatMap { try? JSONDecoder().decode(SessionSnapshot.self, from: $0) } == nil)
        } else {
            Issue.record("Unable to create previous widget snapshot")
        }
        detail.activeStart = live.start
        short.activeStart = live.start
        let current = SessionSnapshot.entry(at: now, today: detail, widget: short, session: live, calendar: cal)
        #expect(current.live != nil && current.plan != nil)
        #expect(live.isLive(at: live.expires.addingTimeInterval(-1)))
        let old = SessionSnapshot.entry(at: live.expires, today: detail, widget: short, session: live, calendar: cal)
        #expect(old.live == nil && old.plan == nil && old.summary.workoutName.isEmpty)
        // The session's own lifts never become tomorrow's plan. A plan does.
        #expect(SessionSnapshot.entry(at: tomorrow, today: detail, widget: short, session: live, calendar: cal).plan == nil)
        let next = SessionSnapshot.entry(at: tomorrow, today: today(trained: trained), widget: widget(), session: nil, calendar: cal)
        #expect(next.plan?.name == "Push Day" && next.plan?.trained == nil)
        live.updated = now.addingTimeInterval(1)
        #expect(!live.isLive(at: now))
        var legacy = today()
        legacy.planVersion = 2
        #expect(!legacy.isToday(now, calendar: cal))
    }

    @Test func liveActionRefersToTheExactDisplayedSet() {
        let lift = Mock.lifts[0]
        let row = SetEntry(weight: 100, reps: 6, prevWeight: 0, prevReps: 0,
                           enteredLoad: EnteredLoad("100,25", unit: .lb))
        let state = WorkoutSession.activityState(lift: lift, sets: [row], activeSet: 0, restEndsAt: nil,
                                                  restTotal: 90, record: nil, done: 0, total: 1, finished: false,
                                                  now: now, bar: 45, plates: [25, 2.5])
        #expect(state.labeledLoad == "100,25 lb × 6")
        #expect(state.drawablePlates == nil)
        let reference = WorkoutControl.Request(sessionID: UUID(), startedAt: now, liftID: lift.id, rowID: row.id, state: state)
        #expect(reference.allows(.log, at: now))
        #expect(!reference.allows(.skipRest, at: now))
        #expect(!reference.allows(.finish, at: now))
        var changed = reference
        changed.rowID = UUID()
        #expect(changed != reference)
        changed = reference
        changed.state.load = "100 × 8"
        #expect(changed != reference)
        changed.rowID = nil
        #expect(!changed.allows(.log, at: now))
        changed.state.phase = .allIn
        #expect(!changed.allows(.finish, at: now))
        changed.state.done = 1
        #expect(changed.allows(.finish, at: now))
    }

    @Test func liftsGetAGlyphFromTheirKit() {
        #expect(LiftGlyph.key(kit: "Barbell", name: "Bench Press") == LiftGlyph.barbell)
        #expect(LiftGlyph.key(kit: "Dumbbells", name: "Incline Press") == LiftGlyph.dumbbell)
        #expect(LiftGlyph.key(kit: "Cable", name: "Tricep Pushdown") == LiftGlyph.stack)
        #expect(LiftGlyph.key(kit: "Machine", name: "Leg Press") == LiftGlyph.stack)
        #expect(LiftGlyph.key(kit: "Bodyweight", name: "Dip") == LiftGlyph.body)
        #expect(LiftGlyph.key(kit: "Weighted", name: "Pull-up") == LiftGlyph.body)
        // No kit: from the name.
        #expect(LiftGlyph.key(kit: nil, name: "Incline DB Press") == LiftGlyph.dumbbell)
        #expect(LiftGlyph.key(kit: "", name: "Lat Pulldown") == LiftGlyph.stack)
        #expect(LiftGlyph.key(kit: nil, name: "Chin-up") == LiftGlyph.body)
        #expect(LiftGlyph.key(kit: nil, name: "Back Squat") == LiftGlyph.barbell)
    }

    @Test func cachedScoresCannotOverrideThePlanOrStreak() {
        let rest = DayState.pick(today: today(restDay: true), widget: widget(readiness: 38), now: now, calendar: cal)
        #expect(rest == .upNext(name: "Push Day", detail: today().detailLine))
        let deload = DayState.pick(today: today(deload: true), widget: widget(readiness: 84), now: now, calendar: cal)
        #expect(deload == .deload(week: 4))
        // Only the streak applies.
        let ready = DayState.pick(today: today(), widget: widget(readiness: 84, streak: 3, week: [true, true]), now: now, calendar: cal)
        #expect(ready == .streak(weeks: 3))
    }

    @Test func liftsGetThreeLetterCodes() {
        #expect(WidgetText.code("Deadlift") == "DL")
        #expect(WidgetText.code("Romanian Deadlift") == "RDL")
        #expect(WidgetText.code("Back Squat") == "SQT")
        #expect(WidgetText.code("Bench Press") == "BEN")
        #expect(WidgetText.code("Incline DB Press") == "INC")
        #expect(WidgetText.code("Barbell Row") == "ROW")
        #expect(WidgetText.code("Overhead Press") == "OHP")
        #expect(WidgetText.code("Zercher Carry") == "ZER")
    }

    @Test func numbersFitTheirHeroes() {
        #expect(WidgetText.short(980) == "980")
        #expect(WidgetText.short(41_200) == "41.2K")
        #expect(WidgetText.short(125_000) == "125K")
        #expect(WidgetText.plates([45, 45, 10, 2.5]) == "45 · 45 · 10 · 2.5")
        #expect(WidgetText.plates([]) == "Just the bar")
    }

    // MARK: Workout track

    @Test func theTrackGroupsSetsByLiftAndMarksTheOneToLog() {
        let t = WorkoutTrack.encode([[(done: true, record: false), (done: true, record: true), (done: false, record: false)],
                                     [(done: false, record: false), (done: false, record: false)]],
                                    current: (lift: 0, set: 2))
        #expect(t == "drc|oo")
        let groups = WorkoutTrack.parse(t)
        #expect(groups.count == 2)
        #expect(groups[0] == [.done, .record, .current])
        #expect(WorkoutTrack.position(t)?.lift == 0)
        #expect(WorkoutTrack.position(t)?.of == 2)
        // A lift with no sets leaves no empty group.
        #expect(WorkoutTrack.encode([[], [(done: false, record: false)]], current: nil) == "o")
    }

    // MARK: Next record

    @Test func theNextRecordIsTheNextRoundNumber() {
        #expect(Milestone.next(above: 243) == 250)
        #expect(Milestone.next(above: 240) == 250)
        #expect(Milestone.next(above: 95) == 100)
        #expect(Milestone.next(above: 405) == 425)
        #expect(Milestone.next(above: 0) == nil)
        #expect(Milestone.progress(best: 245, target: 250) == 0.5)
    }

    // MARK: Progress rules

    private func top(_ lift: String, _ day: Int, _ w: Int, _ r: Int) -> ProgressSnapshot.LoggedTop {
        ProgressSnapshot.LoggedTop(lift: lift, date: cal.date(from: DateComponents(year: 2026, month: 11, day: day, hour: 18))!,
                                   weight: w, reps: r)
    }

    @Test func theBoardRanksHeaviestBestsWithTheirChange() {
        let monthStart = cal.date(from: DateComponents(year: 2026, month: 11, day: 20))!
        let sets = [top("Deadlift", 2, 390, 3), top("Deadlift", 25, 405, 3), top("Bench Press", 3, 235, 5),
                    top("Bench Press", 24, 230, 5), top("Pull-up", 24, 0, 12)]
        let board = ProgressSnapshot.board(sets, monthStart: monthStart, unit: .lb)
        #expect(board.map(\.code) == ["DL", "BEN"])
        #expect(board[0].best == "405 × 3")
        #expect(board[0].change == 15)
        let fractional = [top("Row", 1, 218, 5), top("Row", 25, 219, 5)]
        let metric = ProgressSnapshot.board(fractional, monthStart: monthStart, unit: .kg)
        #expect(metric.first?.change == 0.5)
        let next = ProgressSnapshot.nextRecord(fractional, lift: "Row", unit: .kg)
        #expect(next?.target == Units.pounds(100, .kg))
        #expect(board[0].thisMonth)
        #expect(board[1].change == 0)
        #expect(!board[1].thisMonth)
    }

    @Test func theBattleIsTheLatestLiftsLastTwoSessions() {
        let sets = [top("Bench Press", 18, 225, 6), top("Bench Press", 25, 235, 5), top("Bench Press", 25, 225, 8),
                    top("Squat", 24, 315, 5), top("Squat", 10, 305, 5), top("Row", 26, 205, 8)]
        let b = ProgressSnapshot.battle(sets)
        #expect(b?.lift == "Bench Press")
        #expect(b?.beforeWeight == 225)
        #expect(b?.latestWeight == 235)
        #expect(b?.latestReps == 5)
        #expect(ProgressSnapshot.nextRecord(sets, lift: b?.lift, unit: .lb)?.target == 240)
        #expect(ProgressSnapshot.battle([top("Row", 26, 205, 8)]) == nil)
    }

    @Test func theMonthsGoalIsTheWeeklyTargetTimesItsWeeks() {
        #expect(ProgressSnapshot.monthGoal(target: 4, daysInMonth: 31) == 18)
        #expect(ProgressSnapshot.monthGoal(target: 3, daysInMonth: 28) == 12)
    }

    // MARK: Steps

    @Test func stepsSayWhatsLeftOrWhatsOver() {
        #expect(StepsSnapshot.status(steps: 8_421, goal: 10_000) == "\(1_579.formatted()) to go")
        #expect(StepsSnapshot.status(steps: 12_410, goal: 10_000) == "Goal reached · +\(2_410.formatted())")
        let day = { (s: Int) in StepsSnapshot.Day(day: self.now, steps: s, goal: 10_000) }
        // Today still under way doesn't break the streak.
        #expect(StepsSnapshot.streak([day(4_000), day(11_000), day(10_500), day(3_000)]) == 2)
        #expect(StepsSnapshot.streak([day(11_000), day(12_000)]) == 2)
        #expect(StepsSnapshot.streak([]) == 0)
        let snap = StepsSnapshot(asOf: now, day: cal.startOfDay(for: now), steps: 1, goal: 1, hours: [], week: [])
        #expect(snap.isFresh(at: now.addingTimeInterval(29 * 60)))
        #expect(!snap.isFresh(at: now.addingTimeInterval(31 * 60)))
    }

    // MARK: Water

    @Test func waterFloodsPastTheGoal() {
        #expect(WaterSnapshot.flood(progress: 0.8) == 0)
        #expect(WaterSnapshot.flood(progress: 1.05) == 0)
        #expect(abs(WaterSnapshot.flood(progress: 1.5) - 0.15) < 0.0001)
        // Capped at 30% of the card, so GOAL REACHED stays on black.
        #expect(WaterSnapshot.flood(progress: 4) == 0.30)
    }

    @Test func aGlassTakenOffNeverGoesBelowZero() {
        var hours = Array(repeating: 0.0, count: 24)
        hours[9] = 300
        hours[15] = 100
        let snap = WaterSnapshot(day: cal.startOfDay(for: now), milliliters: 400, goal: 2_000, glass: 350, ounces: false,
                                 hours: hours, week: [1_000, 400])
        let less = snap.adding(-350, at: now, calendar: cal)
        #expect(less.milliliters == 50)
        // The latest hours go first: 15:00 is now, then 9:00.
        #expect(less.hours?[15] == 0)
        #expect(less.hours?[9] == 50)
        #expect(less.week?.last == 50)
        #expect(snap.adding(-5_000, at: now, calendar: cal).milliliters == 0)
    }
}

#endif
