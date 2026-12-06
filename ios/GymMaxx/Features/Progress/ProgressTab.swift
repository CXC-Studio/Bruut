import SwiftUI

/// Progress, a main tab (design/bruut-ahead/DESIGN.md, "Progress"): the
/// streak as the hero on the day's wash, its twelve weeks, the totals, the
/// four main lifts' estimated maxes, then the doors: Calendar; Records,
/// Badges and Muscles; the monthly recap; Year in Iron. Nothing else lives
/// on the tab. Every number is from this phone's log (the demo's under
/// -uiTesting).
struct ProgressTab: View {
    @Binding var path: NavigationPath
    @Environment(WorkoutSession.self) private var session
    /// Bumped by pull to refresh, so the log-based boards are read again.
    @State private var reloads = 0
    /// The tab stack's namespace, for the screens pushed through `Route`.
    @Environment(\.zoomNamespace) private var stackZoom

    var body: some View {
        let _ = reloads
        let logs = TrainingLog.logs
        let summary = TrainingLog.summary()
        let plates = PlateWall.current()
        let badges = LiftBadge.all
        let rest = DayKind.isRest
        ScrollViewReader { scroller in
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                DayHeader(title: "Progress")
                    .padding(.bottom, Space.g3)

                hero(summary)
                    .padding(.bottom, Space.g5)

                TwelveWeeks(weeks: Self.columns(summary), firstLabel: Self.firstLabel(summary))
                    .padding(.bottom, Space.g5)

                StatsRow(stats: stats(logs: logs, plates: plates))
                    .accessibilityIdentifier("progressStats")
                    .padding(.bottom, Space.g4)

                MaxesTile(maxes: ProgressMax.current())
                    .padding(.bottom, 10)

                doors(logs: logs, plates: plates, badges: badges)
                    .id("doors")
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, Space.g8 * 2)
        }
        .scrollIndicators(.hidden)
        .bruutRefresh {
            await Recovery.shared.refresh()
            reloads += 1
        }
        .task {
            // The screenshot walk's second stop: scrolled to the doors.
            guard Motion.uiTesting, UserDefaults.standard.string(forKey: "screen") == "progressDoors" else { return }
            try? await Task.sleep(for: .milliseconds(900))
            scroller.scrollTo("doors", anchor: .bottom)
        }
        }
        .dayWash(rest: rest)
        .bruutBackground()
        .statusFade(DayKind.top(rest: rest))
        // A badge newly earned from the log lands here once (BadgeInbox).
        .badgeMoments(badges.map(\.info))
    }

    // MARK: Hero

    /// "11 weeks / on target" (white after the green tick, on the wash),
    /// then the week's maths in one sentence.
    private func hero(_ summary: TrainingLog.Summary) -> some View {
        let streak = summary.streak
        let week = summary.current
        let done = week?.sessions ?? 0
        let target = week?.target ?? TrainingLog.target
        return VStack(alignment: .leading, spacing: Space.g3) {
            BigCount(number: "\(streak)", noun: streak == 1 ? "week" : "weeks",
                     state: streak > 0 ? "on target" : "to start", stateColor: .white, tick: streak > 0)
            MathLine(text: Self.weekLine(done: done, target: target, streak: streak))
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("progressHero")
    }

    /// "**3 of 4** this week. One more by Sunday makes it 12."
    static func weekLine(done: Int, target: Int, streak: Int) -> Text {
        let lead = Text("\(min(done, target)) of \(target)").foregroundStyle(Color.white).bold()
        if done >= target {
            return Text("\(lead) this week. This one's on target.")
        }
        let left = target - done
        let words = ["One", "Two", "Three", "Four", "Five", "Six", "Seven"]
        let more = left <= words.count ? words[left - 1] : "\(left)"
        return Text("\(lead) this week. \(more) more by Sunday makes it \(streak + 1).")
    }

    /// The last twelve weeks as columns, oldest first.
    static func columns(_ summary: TrainingLog.Summary) -> [WeekColumn] {
        let weeks = summary.weeks.suffix(12)
        var out = weeks.map { w in
            WeekColumn(id: w.start, done: min(w.sessions, max(1, w.target)), target: max(1, w.target),
                       current: w.state == .current)
        }
        // A new log still shows twelve columns: empty weeks before it.
        let cal = TrainingLog.calendar
        var start = out.first?.id ?? (cal.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now)
        while out.count < 12 {
            start = cal.date(byAdding: .day, value: -7, to: start) ?? start
            out.insert(WeekColumn(id: start, done: 0, target: TrainingLog.target, current: false), at: 0)
        }
        return out
    }

    static func firstLabel(_ summary: TrainingLog.Summary) -> String {
        guard let first = columns(summary).first else { return "" }
        return first.id.formatted(.dateTime.month(.abbreviated).day())
    }

    // MARK: Stats

    /// "44 workouts · 9 records · ▲6% stronger": records gold.
    private func stats(logs: [WorkoutLog], plates: [RecordPlate]) -> [AheadStat] {
        var out = [AheadStat(value: "\(logs.count)", word: logs.count == 1 ? "workout" : "workouts"),
                   AheadStat(value: "\(plates.count)", word: plates.count == 1 ? "record" : "records", gold: !plates.isEmpty)]
        if let stronger = ProgressMax.stronger(), stronger > 0 {
            out.append(AheadStat(value: "▲\(stronger)%", word: "stronger"))
        }
        return out
    }

    // MARK: Doors

    @ViewBuilder
    private func doors(logs: [WorkoutLog], plates: [RecordPlate], badges: [LiftBadge]) -> some View {
        let heat = WorkoutHeatmap.make(logs: logs, sets: PlateWall.currentSets(), calendar: TrainingLog.calendar, now: .now)
        let logged = MuscleActivity.loggedSets(session: session)
        let muscles = MuscleActivity.summary(of: logged)
        VStack(spacing: 10) {
            NavigationLink(value: CalendarLink()) {
                CalendarDoor(heat: heat, plan: PlanWeek.days())
            }
            .pressFeel()
            .accessibilityIdentifier("progressCalendar")

            HStack(spacing: 8) {
                NavigationLink(value: Route.records) {
                    RecordsDoor(count: plates.count)
                }
                .pressFeel()
                .accessibilityIdentifier("plateWall")

                NavigationLink(value: Route.badges) {
                    BadgesDoor(badges: badges)
                }
                .pressFeel()
                .accessibilityIdentifier("progressBadges")

                NavigationLink(value: Route.muscles) {
                    MusclesDoor(sets: muscles.hardSets,
                                lit: Set(Muscle.allCases.filter { muscles.sets($0) >= 1 }))
                        .zoomSource(ZoomID.muscles, in: stackZoom, cornerRadius: Ahead.tileRadius)
                }
                .pressFeel()
                .accessibilityIdentifier("progressMuscles")
            }

            if let month = MonthRecap.latest {
                NavigationLink(value: Route.monthlyRecap) {
                    RecapDoor(month: month)
                        .zoomSource(ZoomID.monthlyRecap, in: stackZoom, cornerRadius: Ahead.tileRadius)
                }
                .pressFeel()
                .accessibilityIdentifier("monthlyRecap")
            }

            let year = YearInIron.currentStatus()
            if case .ready(let y) = year {
                NavigationLink(value: YearInIronLink(year: y)) {
                    YearDoor(status: year)
                }
                .pressFeel()
                .accessibilityIdentifier("yearInIron")
            } else {
                YearDoor(status: year)
                    .accessibilityIdentifier("yearInIron")
            }
        }
    }
}

// MARK: - Estimated maxes

/// One main lift's max over 90 days: the estimate now, its rise, and a
/// line of the estimate as it stood each week.
struct ProgressMax: Identifiable {
    let lift: MainLift
    let value: Int?
    let gain: Int?
    let line: [Double]
    var id: String { lift.rawValue }

    /// "Bench Press", "Overhead Press".
    var name: String { lift == .press ? "Overhead Press" : lift.exercise }

    static func sets(_ lift: MainLift, now: Date) -> [LoggedSet] {
        Motion.uiTesting
            ? PlateWall.currentSets(now: now).filter { $0.lift.lowercased() == lift.exercise.lowercased() }
            : LiftHistory.sets(for: lift.exercise)
    }

    /// The tile's order: Bench Press, Back Squat, Deadlift, Overhead Press.
    static let order: [MainLift] = [.bench, .squat, .deadlift, .press]

    static func current(now: Date = .now) -> [ProgressMax] {
        let cal = TrainingLog.calendar
        return order.map { lift in
            let sets = sets(lift, now: now)
            let best = StrengthTrend.best(sets, through: now)
            var line: [Double] = []
            for back in stride(from: 91, through: 0, by: -7) {
                guard let day = cal.date(byAdding: .day, value: -back, to: now),
                      let b = StrengthTrend.best(sets, through: day) else { continue }
                line.append(Double(b.e1rm))
            }
            if let b = best, line.last != Double(b.e1rm) { line.append(Double(b.e1rm)) }
            let gain = best.flatMap { b in baseline(sets, now: now).map { b.e1rm - $0 } }
            return ProgressMax(lift: lift, value: best?.e1rm, gain: gain, line: line)
        }
    }

    /// The estimate the 90 days are measured from: the best as of 90 days
    /// ago, or, when the log is younger than that, the first workout's.
    static func baseline(_ sets: [LoggedSet], now: Date) -> Int? {
        let cal = TrainingLog.calendar
        guard let then = cal.date(byAdding: .day, value: -90, to: now) else { return nil }
        if let old = StrengthTrend.best(sets, through: then) { return old.e1rm }
        guard let first = sets.map(\.date).filter({ $0 <= now }).min() else { return nil }
        return StrengthTrend.best(sets, through: first)?.e1rm
    }

    /// How much stronger the four lifts are over 90 days, as one percent:
    /// the summed estimates now against their baselines.
    static func stronger(now: Date = .now) -> Int? {
        var before = 0, after = 0
        for lift in MainLift.allCases {
            let sets = sets(lift, now: now)
            guard let old = baseline(sets, now: now), let new = StrengthTrend.best(sets, through: now) else { continue }
            before += old
            after += new.e1rm
        }
        guard before > 0 else { return nil }
        return Int((Double(after - before) / Double(before) * 100).rounded())
    }
}

/// The four main lifts in one tile, 2 × 2, split by hairlines: the name,
/// the max with LB, the 90-day rise in green and its line. A cell opens
/// the lift; "All lifts ›" opens the library.
private struct MaxesTile: View {
    let maxes: [ProgressMax]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Caps(text: "Estimated maxes · 90 days")
                Spacer(minLength: Space.g2)
                NavigationLink(value: Route.library(dumbbells: false)) {
                    HStack(spacing: 3) {
                        Text("All lifts")
                        Image(systemName: "chevron.right").font(.caption2.weight(.heavy))
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Sprint.muted)
                    .frame(minHeight: Space.minHit)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("allLifts")
            }
            .padding(.horizontal, 16)
            TileRule()
            ForEach(Array(stride(from: 0, to: maxes.count, by: 2)), id: \.self) { i in
                if i > 0 { TileRule() }
                HStack(spacing: 0) {
                    cell(maxes[i])
                    if (i + 1) < maxes.count {
                        Rectangle().fill(Color.white.opacity(0.06)).frame(width: 1).accessibilityHidden(true)
                        cell(maxes[i + 1])
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .aheadTile()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("maxesBoard")
    }

    private func cell(_ m: ProgressMax) -> some View {
        NavigationLink(value: Route.lift(m.lift.exercise)) {
            VStack(alignment: .leading, spacing: 4) {
                Text(m.name)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Sprint.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(m.value.map { "\($0)" } ?? "–")
                        .wide(.liftLong)
                        .foregroundStyle(m.value == nil ? Sprint.faint : Color.white)
                        .lineLimit(1)
                    Text("LB")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Sprint.muted)
                }
                HStack(alignment: .bottom) {
                    gain(m)
                    Spacer(minLength: 4)
                    if m.line.count > 1 {
                        MaxSpark(values: m.line).frame(width: 50, height: 22)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(m))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("max-\(m.lift.rawValue.lowercased())")
    }

    @ViewBuilder private func gain(_ m: ProgressMax) -> some View {
        if let g = m.gain, g > 0 {
            Text("▲ \(g) lb")
                .font(.caption.weight(.bold))
                .foregroundStyle(Sprint.green)
        } else if m.value != nil {
            Text("Held").font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
        } else {
            Text("Log a set").font(.caption.weight(.semibold)).foregroundStyle(Sprint.faint)
        }
    }

    private func spoken(_ m: ProgressMax) -> String {
        guard let v = m.value else { return "\(m.name), no estimate yet" }
        let g = m.gain.map { $0 > 0 ? ", up \($0) pounds in 90 days" : ", held over 90 days" } ?? ""
        return "\(m.name), \(v) pounds estimated max\(g)"
    }
}

// MARK: - Doors

/// The calendar door, 164 tall: the last five weeks' workouts, record
/// days in gold, and those weeks as small squares on the right.
private struct CalendarDoor: View {
    let heat: WorkoutHeatmap
    /// The program's training days, Monday 0, for the planned squares.
    var plan: Set<Int> = []

    var body: some View {
        HStack(alignment: .top, spacing: Space.g3) {
            VStack(alignment: .leading, spacing: 0) {
                Caps(text: "Calendar")
                Spacer(minLength: Space.g2)
                Text("\(heat.workouts)")
                    .wide(.door)
                    .foregroundStyle(Color.white)
                Text("workouts\nin \(heat.weeks.count) weeks")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Sprint.muted)
                    .fixedSize(horizontal: false, vertical: true)
                if heat.recordDays > 0 {
                    Text("\(heat.recordDays) record \(heat.recordDays == 1 ? "day" : "days")")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Sprint.gold)
                        .padding(.top, 6)
                }
            }
            Spacer(minLength: 0)
            squares
        }
        .padding(16)
        .frame(height: 164)
        .aheadTile()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Calendar. \(heat.workouts) workouts in \(heat.weeks.count) weeks, \(heat.recordDays) record days.")
    }

    private var squares: some View {
        let letters = ["M", "T", "W", "T", "F", "S", "S"]
        return VStack(spacing: 4) {
            HStack(spacing: 4) {
                ForEach(0..<7, id: \.self) { i in
                    Text(letters[i])
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Sprint.faint)
                        .frame(width: 18)
                }
            }
            ForEach(Array(heat.weeks.enumerated()), id: \.offset) { _, week in
                HStack(spacing: 4) {
                    ForEach(week) { day in
                        square(day)
                    }
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.large)
    }

    private func square(_ day: HeatmapDay) -> some View {
        let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
        return ZStack {
            if day.hasRecord {
                shape.fill(Sprint.gold.opacity(0.95))
            } else if day.trained {
                shape.fill(Sprint.green.opacity(0.95))
            } else if PlanWeek.isPlanned(day, in: plan, calendar: TrainingLog.calendar) {
                shape.fill(Sprint.s2)
                Circle().fill(Color.white).frame(width: 3, height: 3)
            } else if day.isFuture {
                shape.fill(Color.white.opacity(0.02))
            } else {
                shape.fill(Color.white.opacity(0.045))
            }
            if day.isToday {
                shape.strokeBorder(Color.white, lineWidth: 2)
            }
        }
        .frame(width: 18, height: 18)
    }
}

/// The Records door: the gold plate and the count in gold.
private struct RecordsDoor: View {
    let count: Int

    var body: some View {
        DoorTile(title: "Records") {
            PlateMark(size: 56)
        } count: {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("\(count)").wide(.stat).foregroundStyle(count > 0 ? Sprint.gold : Color.white)
                Text(count == 1 ? "plate" : "plates").font(.caption.weight(.medium)).foregroundStyle(Sprint.muted)
            }
        }
        .accessibilityLabel("Records, \(count) plates")
    }
}

/// The Badges door: the newest medal in front at 48, two earned ones
/// fanned behind it at 32, and how many are earned.
private struct BadgesDoor: View {
    let badges: [LiftBadge]
    @State private var steps = StepsStore.shared
    @State private var history = StepHistory.shared
    @State private var inbox = BadgeInbox.shared

    var body: some View {
        let earned = badges.filter { !$0.locked }.sorted { ($0.earnedOn ?? .distantPast) > ($1.earnedOn ?? .distantPast) }
        // The count is the Badges page's: lift badges and Steps awards.
        let awards = StepAwards.all(store: steps, history: history, remembered: inbox.remembered).map(\.info)
        let won = earned.count + awards.filter { !$0.locked }.count
        let total = badges.count + awards.count
        let front = earned.first(where: { $0.metal == .platinum }) ?? earned.first
        let behind = earned.filter { $0.id != front?.id }.prefix(2)
        DoorTile(title: "Badges") {
            ZStack {
                ForEach(Array(behind.enumerated()), id: \.element.id) { i, b in
                    LiftMedal(badge: b, size: 32, showsProgress: false)
                        .offset(x: i == 0 ? -22 : 22, y: 4)
                }
                if let front {
                    LiftMedal(badge: front, size: 48, showsProgress: false)
                } else if let first = badges.first {
                    LiftMedal(badge: first, size: 48, showsProgress: false)
                }
            }
        } count: {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("\(won)").wide(.stat).foregroundStyle(Color.white)
                Text("of \(total)").font(.caption.weight(.medium)).foregroundStyle(Sprint.muted)
            }
        }
        .accessibilityLabel("Badges, \(won) of \(total) earned")
        .task(id: steps.loaded) {
            if steps.loaded { await history.load() }
        }
    }
}

/// The Muscles door: this week's dot body, chest up, and the week's sets.
private struct MusclesDoor: View {
    let sets: Int
    let lit: Set<Muscle>

    var body: some View {
        DoorTile(title: "Muscles") {
            HalftoneBody(side: .front, lit: lit, region: .upper, spacing: 2.8)
                .frame(width: 84, height: 60)
        } count: {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("\(sets)").wide(.stat).foregroundStyle(Color.white)
                Text(sets == 1 ? "set" : "sets").font(.caption.weight(.medium)).foregroundStyle(Sprint.muted)
            }
        }
        .accessibilityLabel("Muscles, \(sets) sets this week")
    }
}

/// One of the three small doors, 136 tall: the title and chevron, the
/// picture of what is behind it, the count.
private struct DoorTile<Art: View, Count: View>: View {
    let title: String
    @ViewBuilder let art: Art
    @ViewBuilder let count: Count

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DoorTitle(title: title)
            Spacer(minLength: 4)
            art.frame(maxWidth: .infinity)
            Spacer(minLength: 4)
            count.lineLimit(1).minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
        .frame(height: 136)
        .aheadTile()
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
    }
}

/// The monthly recap door: the month, its workouts against the month
/// before, and its weeks as bars, the latest white.
private struct RecapDoor: View {
    let month: MonthRecap

    var body: some View {
        HStack(alignment: .center, spacing: Space.g3) {
            VStack(alignment: .leading, spacing: 6) {
                Caps(text: "Monthly recap")
                Text(month.name).wide(.tile).foregroundStyle(Color.white).lineLimit(1).minimumScaleFactor(0.7)
                change
            }
            Spacer(minLength: Space.g2)
            bars
            Image(systemName: "chevron.right")
                .font(.caption.weight(.heavy))
                .foregroundStyle(Sprint.faint)
                .accessibilityHidden(true)
        }
        .padding(16)
        .aheadTile()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Monthly recap, \(month.name): \(month.workouts) workouts. \(month.heroLine).")
    }

    private var change: some View {
        let c = month.workoutsChange
        let lead = Text("\(month.workouts) workouts").foregroundStyle(Color.white).bold()
        return Group {
            if c > 0 {
                Text("\(lead) · \(Text("▲ \(c)").foregroundStyle(Sprint.green)) on \(month.previous)")
            } else if c < 0 {
                Text("\(lead) · \(abs(c)) fewer than \(month.previous)")
            } else {
                Text("\(lead) · same as \(month.previous)")
            }
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(Sprint.muted)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }

    private var bars: some View {
        let values = Array(month.weekBars.suffix(4))
        let peak = max(values.max() ?? 1, 1)
        return HStack(alignment: .bottom, spacing: 5) {
            ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(i == values.count - 1 ? Color.white : Color.white.opacity(0.42))
                    .frame(width: 13, height: max(8, CGFloat(v / peak) * 46))
            }
        }
        .frame(height: 46, alignment: .bottom)
        .accessibilityHidden(true)
    }
}

/// Year in Iron, a 66 tall row: the year on a small tile and when it opens.
private struct YearDoor: View {
    let status: YearInIronStatus

    var body: some View {
        let ready: Bool = { if case .ready = status { return true } else { return false } }()
        let year = Calendar.current.component(.year, from: .now)
        HStack(spacing: Space.g3) {
            Text(String(year))
                .font(.wide(.micro))
                .foregroundStyle(Sprint.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, 5)
                .frame(width: 40, height: 40)
                .background(Sprint.s2, in: .rect(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text("Year in Iron").font(.subheadline.weight(.semibold)).foregroundStyle(Color.white)
                Text(ready ? "Your year, page by page. It's ready." : "Your year, page by page. Opens Dec 26.")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Sprint.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
            if ready {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(Sprint.faint)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 66)
        .aheadTile()
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(ready ? .isButton : [])
    }
}
