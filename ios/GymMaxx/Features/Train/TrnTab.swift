import SwiftUI

// The Train tab's pieces (mockups/app-v1 src/t-train.js, TRAIN): Home's
// header, the program card (its name, this week's days, the chosen day's
// line and its key), then Your routines and Library. The week comes from
// the same context Home builds (`HomeContext`, `HomeBuild`), so the two
// tabs never disagree about a day. Nothing here prescribes: the keys start
// what Start opens today (`WorkoutSession.today`).

// MARK: - The fold

/// Where a section starts after the day's card, at rest, on Train and on
/// Home (`HomeRests`): with its head and first row in the clear above the
/// nav, or all of it under the nav's fade.
/// Never a head with a row under it that can't be read. Heights in points
/// at the standard type size.
nonisolated enum TrnFold {
    /// A section's head.
    static let head: CGFloat = 22
    /// The space between the head and its rows.
    static let rowsTop: CGFloat = 4
    /// A row.
    static let row: CGFloat = 52
    /// The first row ends this far above the nav, where its fade begins to
    /// take the words.
    static let clear: CGFloat = 8

    /// The extra space over a head that would start at `top`, with the type
    /// `factor` times its standard size and the nav's top edge at `navTop`,
    /// both in the page's own points.
    static func extra(top: CGFloat, factor: CGFloat, navTop: CGFloat, solid: CGFloat) -> CGFloat {
        guard navTop > clear else { return 0 }
        let rest = rest(lead: 0, factor: factor)
        return NavFold.extra(top: top, height: rest.height, navTop: navTop - rest.clear, solid: solid + rest.clear)
    }

    /// The same, for the page's column (`NavFoldStack`), with `lead` over
    /// the head.
    static func rest(lead: CGFloat, factor: CGFloat) -> NavFoldRest {
        NavFoldRest(lead: lead, height: rowsTop + (head + row) * factor, clear: clear)
    }
}

// MARK: - The model

/// Everything the tab reads once a pass, built the way Home builds its own.
struct TrnTabModel {
    let ctx: HomeContext
    let row: [HomeRowDay]
    /// The program's name, nil with none.
    let program: String?
    /// The program's week, from 1.
    let week: Int?
    /// Days the program trains this week; 0 with no program.
    let planned: Int
    let done: Int
    /// No workout saved yet.
    let first: Bool
    let state: HomeDay
    let workout: TodayWorkout
    let routine: SavedPlan?
    let back: [Lift]

    @MainActor
    static func make(session: WorkoutSession, program: String, firstDone: Bool, quiet: Bool) -> TrnTabModel {
        let now = HomeDemo.now
        let cal = TrainingLog.calendar
        let sets = PlateWall.currentSets(now: now)
        let logs = TrainingLog.verifiedVisits(TrainingLog.logs, now: now)
        let done = trained(now: now, sets: sets, logs: logs, session: session)
        let base = session.today
        let routine: SavedPlan? = !base.isProgramDay && !session.isActive && firstDone
            ? TrainKit.suggestedRoutine(now: now, logs: logs) : nil
        let workout = routine.map { plan in
            TodayWorkout(source: .plan, name: plan.name, program: nil, week: nil, day: nil, deload: false,
                         items: TrainKit.routineItems(plan), readiness: base.readiness, comeback: base.comeback)
        } ?? base
        var plan: [Character]? = ProgramRun.activeWeek(program)
        if let demo = HomeDemo.week, plan != nil { plan = demo.plan }
        let thisWeek = week(now: now, plan: plan, program: program, logs: logs, trainedToday: done != nil)
        let back = TrainingLog.isLapsed ? Lift.comeback : []
        let state = HomeDay.resolve(firstDone: firstDone, active: session.isActive, trainedToday: done != nil,
                                    recordToday: !(done?.records.isEmpty ?? true), lapsed: !back.isEmpty,
                                    restRecommended: DayKind.isRest, deload: workout.deload,
                                    restPlanned: thisWeek.restsToday)
        let trainedSet = Set(thisWeek.days.filter { $0.kind == .trained }.map(\.index))
        let ctx = HomeContext(now: now, cal: cal, weekStart: HomeGlance.weekStart(now, calendar: cal), today: thisWeek.today,
                              logs: logs, sets: sets, plates: PlateWall.current(now: now), week: thisWeek, plan: plan,
                              state: state, quiet: quiet, done: done, workout: workout, routine: routine, back: back,
                              trainDays: TrainDays.make(trained: trainedSet, plan: plan, today: thisWeek.today,
                                                        state: TrainToday.from(state)),
                              firstDone: firstDone,
                              // As Home has it: the walk's own week is drawn as given.
                              planStart: HomeDemo.week == nil ? ProgramRun.activeSince(program) : nil)
        let name = base.program.flatMap { $0.isEmpty ? nil : $0 }
        return TrnTabModel(ctx: ctx, row: HomeBuild.row(ctx, session: session), program: name,
                           // Build 29: the program's real training days, not
                           // a week the walk drew (a six-day program is "of 6").
                           week: name == nil ? nil : TrainKit.week(base),
                           planned: ProgramRun.trainingDays(program) ?? plan.map { ProgramRun.trainingDays(in: $0) } ?? 0,
                           done: thisWeek.done, first: !firstDone || logs.isEmpty, state: state, workout: workout,
                           routine: routine, back: back)
    }

    /// Today's saved workout, as Home reads it (the walk can say either way).
    @MainActor
    private static func trained(now: Date, sets: [LoggedSet], logs: [WorkoutLog], session: WorkoutSession) -> HomeTrained? {
        if Motion.uiTesting {
            let args = ProcessInfo.processInfo.arguments
            if args.contains("-untrainedToday") { return nil }
            if args.contains("-trainedToday") { return HomeDemo.trained(name: session.today.name, now: now) }
        }
        return HomeTrained.today(logs: logs, sets: sets, now: now, calendar: TrainingLog.calendar)
    }

    /// This week, as Home reads it: the days trained, the program's plan,
    /// today and the week's target.
    @MainActor
    private static func week(now: Date, plan: [Character]?, program: String, logs: [WorkoutLog], trainedToday: Bool) -> HomeWeek {
        let cal = TrainingLog.calendar
        let start = cal.dateInterval(of: .weekOfYear, for: now)?.start ?? cal.startOfDay(for: now)
        let today = HomeWeek.dayIndex(now, calendar: cal)
        var days: Set<Int>
        if let demo = HomeDemo.week {
            days = demo.trained
        } else {
            days = Set(logs.filter { $0.date >= start }
                .compactMap { cal.dateComponents([.day], from: start, to: cal.startOfDay(for: $0.date)).day })
            if Motion.uiTesting, ProcessInfo.processInfo.arguments.contains("-untrainedToday") { days.remove(today) }
        }
        if trainedToday { days.insert(today) }
        return HomeWeek.make(trained: days, plan: plan, today: today, target: HomeView.weekTarget(now: now, program: program))
    }

    /// "Push Pull Legs · week 14", or the date's own line with no program.
    var headerLine: String {
        guard let program else { return "" }
        return program + (week.map { " · week \($0)" } ?? "")
    }

    /// The header's line under the program's name: "Week 3 · 2 of 4 done".
    var weekLine: String {
        let week = self.week.map { "Week \(first ? 1 : $0)" }
        let note = first ? "starts today" : label.note
        return [week, note.isEmpty ? nil : note].compactMap { $0 }.joined(separator: " · ")
    }

    /// What "Coming up" lists on this tab.
    func comingUp() -> [TrnComing] { ctx.comingUp() }

    /// "3 of 6 done", "2 done"; never below zero or past the plan.
    static func doneWords(done: Int, planned: Int) -> String {
        let n = max(0, done)
        return planned > 0 ? "\(min(n, planned)) of \(planned) done" : "\(n) done"
    }

    /// The card's caps label and its note: "Program · week 14", "3 of 6 done".
    var label: (text: String, note: String) {
        if program != nil {
            let text = "Program" + (week.map { " · week \(first ? 1 : $0)" } ?? "")
            return (text, first ? "starts today" : Self.doneWords(done: done, planned: planned))
        }
        return ("No program", done > 0 ? "\(done) this week" : "")
    }
}

/// One session in "Coming up".
struct TrnComing: Identifiable, Equatable {
    /// Days from this week's Monday (7 and on is next week).
    let index: Int
    let weekday: String
    let day: Int
    let name: String
    /// "Front Squat 185".
    let top: String
    let minutes: Int?
    var id: Int { index }
}

extension HomeContext {
    /// The next sessions the program has planned after the day Start opens,
    /// as "Coming up" lists them: when, the workout, its top lift and its
    /// length. At most `limit`, after the first `skipping` (Home's rest day,
    /// whose card already shows the next one).
    func comingUp(skipping: Int = 0, limit: Int = 3) -> [TrnComing] {
        var out: [TrnComing] = []
        for d in trainDays.filter(\.isPlanned).dropFirst(skipping) {
            guard out.count < limit else { break }
            guard let k = d.ahead, let w = workout(ahead: k) else { continue }
            let date = self.date(d.index)
            var top = ""
            if let item = w.items.first {
                let wt = TrainBoardState.weight(item.lift, top: item.top)
                top = HomeLiftName.shown(item.lift.name) + (wt.value == "–" || wt.value == "BW" ? "" : " " + wt.value)
            }
            out.append(TrnComing(index: d.index, weekday: date.formatted(.dateTime.weekday(.abbreviated)),
                                 day: cal.component(.day, from: date), name: HomeBuild.word(w), top: top,
                                 minutes: TrainPace.estimate(w)))
        }
        return out
    }
}

// MARK: - The chosen day's line and key

/// The chosen day's line on the card (DAYLINE): its figure, name and second
/// line, and what a tap on it opens.
struct TrnDayLine: Equatable {
    enum Opens: Equatable {
        case nothing
        /// Today's workout as Start opens it (Route.workout), or the
        /// suggested routine's page.
        case preview
        case logger
        case calendar
        case visit(Date)
        /// Another day in the strip (the rest day's next workout).
        case day(Int)
    }

    var icon: String
    var name: String
    /// On the right of the name: "6 lifts · 55 min".
    var right = ""
    var second: String
    /// A green check before the second line: the day was trained.
    var check = false
    /// The gold medal and "record" on the right.
    var record = false
    var opens: Opens = .nothing
}

/// The key under the day's line.
enum TrnDayKey: Equatable {
    case none
    /// The red START: today's workout (or day one, or the comeback).
    case start(id: String)
    /// The red RESUME, a workout under way.
    case resume
    /// Grey TRAIN ANYWAY on a rest day.
    case anyway
    /// Grey TRAIN NOW on the next program day once today is settled.
    case trainNow
    /// Grey See workout on a day trained.
    case view
    /// Grey View program on a later program day.
    case program
    /// Grey Review log or History while training is paused.
    case review(active: Bool)
}

enum TrnTabRules {
    /// What heads the chosen day's lifts, beside its name: "Today",
    /// "Tomorrow", "Fri, Dec 11", "Done yesterday", "Live", or a lighter
    /// week's own words.
    static func when(_ line: TrnDayLine) -> String {
        let parts = line.second.components(separatedBy: " · ")
        if let lighter = parts.first(where: { $0 == "Lighter week" }) { return lighter }
        return parts.first ?? ""
    }

    /// "6 lifts · about 55 min" → "6 lifts · 55 min".
    static func short(_ meta: String) -> String {
        meta.replacingOccurrences(of: "about ", with: "")
    }

    static func line(day: HomeRowDay, card: HomeCardModel, today: Int, quiet: Bool, hasRoutine: Bool) -> TrnDayLine {
        if day.isToday && quiet {
            return TrnDayLine(icon: day.icon, name: card.title, second: card.coachLead ?? "",
                              opens: card.opens == .logger ? .logger : .calendar)
        }
        if card.done {
            let when = card.eyebrow.hasPrefix("Done · ") ? String(card.eyebrow.dropFirst(7)) : ""
            let second = ["Done" + (when.isEmpty ? "" : " " + when), card.meta].filter { !$0.isEmpty }.joined(separator: " · ")
            var opens = TrnDayLine.Opens.nothing
            if case .visit(let date) = card.opens { opens = .visit(date) }
            return TrnDayLine(icon: day.icon, name: card.title, second: second, check: true,
                              record: card.record != nil || day.record, opens: opens)
        }
        if let next = card.next {
            let date = next.eyebrow.hasPrefix("Next · ") ? String(next.eyebrow.dropFirst(7)) : next.eyebrow
            return TrnDayLine(icon: "rest", name: card.title, second: "Next: \(next.name) · \(date)",
                              opens: next.index.map { .day($0) } ?? .nothing)
        }
        if case .resume = card.key {
            return TrnDayLine(icon: day.icon, name: card.title, right: card.meta, second: card.eyebrow, opens: .logger)
        }
        if day.look == .missed {
            return TrnDayLine(icon: day.icon, name: card.title, second: "Missed · " + card.eyebrow, opens: .calendar)
        }
        if day.isToday {
            let opens: TrnDayLine.Opens = card.opens == .workout ? .preview : .nothing
            return TrnDayLine(icon: day.look == .rest ? "rest" : day.icon, name: card.title, right: short(card.meta),
                              second: card.eyebrow, opens: opens)
        }
        if let k = day.ahead {
            var second = card.eyebrow
            if day.index == today + 1 {
                let parts = second.components(separatedBy: " · ")
                second = (["Tomorrow"] + parts.dropFirst()).joined(separator: " · ")
            }
            return TrnDayLine(icon: day.icon, name: card.title, right: short(card.meta), second: second,
                              opens: k == 0 && !hasRoutine ? .preview : .nothing)
        }
        return TrnDayLine(icon: "rest", name: card.title, second: card.eyebrow)
    }

    static func key(day: HomeRowDay, card: HomeCardModel, quiet: Bool, active: Bool, waves: Bool) -> TrnDayKey {
        if day.isToday {
            if quiet { return .review(active: active) }
            switch card.key {
            case .start: return .start(id: waves ? "waveStart" : "trainStart")
            case .resume: return .resume
            case .anyway: return .anyway
            // The last two are only ever on another day's card, on Home.
            case .none, .see, .trainNow, .program: return card.done ? .view : .none
            case .empty: return .start(id: "trainStart")
            }
        }
        if card.done { return .view }
        if quiet || active { return .none }
        if let k = day.ahead { return k == 0 ? .trainNow : .program }
        return .none
    }
}

// MARK: - The header

/// Home's header on Train: the red mark, the date, the program's week and
/// the avatar.
struct TrnTabHeader: View {
    let date: Date
    let sub: String
    let m: BruutMetrics
    /// Build 27 ("Today and plan"): the program's name heads the tab, with
    /// its week under it, and opens the program.
    var program: String? = nil
    var open: () -> Void = {}
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let large = type.isAccessibilitySize
        HStack(alignment: .center, spacing: 12) {
            BruutLogoMark(width: m.small ? 28 : 33)
                .accessibilityLabel("Bruut")
            if let program {
                Button(action: open) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(program)
                                .font(BruutFont.text(m.small ? 17 : 19, .semibold, type))
                                .foregroundStyle(BruutColor.text)
                                .lineLimit(large ? 2 : 1)
                                .minimumScaleFactor(0.8)
                            BruutGlyphView(glyph: .chevron, size: 11, color: BruutColor.grey2)
                        }
                        if !sub.isEmpty {
                            Text(sub)
                                .font(BruutFont.text(15, .medium, type))
                                .foregroundStyle(BruutColor.grey2)
                                .lineLimit(large ? 2 : 1)
                                .minimumScaleFactor(0.8)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(BruutPressStyle())
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                .accessibilityHint("Open your program")
                .accessibilityIdentifier("changeProgram")
            } else {
                dated(large: large)
            }
            Spacer(minLength: 8)
            ProfileButton(size: m.avatar)
        }
        .frame(minHeight: m.header + 8)
    }

    private func dated(large: Bool) -> some View {
            VStack(alignment: .leading, spacing: 1) {
                Text(date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                    .font(BruutFont.text(m.small ? 17 : 19, .semibold, type))
                    .foregroundStyle(BruutColor.text)
                    .lineLimit(large ? 2 : 1)
                    .minimumScaleFactor(0.8)
                    .accessibilityAddTraits(.isHeader)
                if !sub.isEmpty {
                    Text(sub)
                        .font(BruutFont.text(15, .medium, type))
                        .foregroundStyle(BruutColor.grey2)
                        .lineLimit(large ? 2 : 1)
                        .minimumScaleFactor(0.8)
                }
            }
    }
}

// MARK: - The day strip

/// This week's seven days, on Home, Train and the finish receipt: the letter, the tile with
/// the workout's lift, the date. Done is emerald and today is the one solid
/// white tile (emerald once it's done, its date still red), with no ring
/// round it. Another day chosen has a white edge on its own tile, which
/// slides to the next. The first and the last tile stand on the page's
/// margins (`HomeWeekColumns`).
struct TrnDayStrip: View {
    let days: [HomeRowDay]
    let selected: Int
    let m: BruutMetrics
    /// Home's week complete (S7): today's tile filling from its foot, 0 to
    /// 1, over its "today" face. Nil when still.
    var fill: CGFloat? = nil
    /// Each day's identifier: its index after this.
    var dayID = "trainDay"
    /// The strip's own identifier, if the page names it.
    var stripID: String? = nil
    /// What the tiles sit on, for the record medal's ring.
    var behind: Color = BruutColor.surface
    /// Home: the splash lands on the days.
    var splash = false
    /// Nil on the finish receipt, where the week is only to look at.
    let select: ((Int) -> Void)?
    @Namespace private var ring
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let side = m.weekTile
        HomeWeekColumns(side: side) {
            ForEach(days) { d in
                if let select {
                    Button { select(d.index) } label: { face(d, side: side) }
                        .buttonStyle(BruutPressStyle())
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(d.spoken)
                        .accessibilityAddTraits(d.index == selected ? [.isButton, .isSelected] : .isButton)
                        .accessibilityIdentifier("\(dayID)\(d.index)")
                } else {
                    face(d, side: side)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(d.spoken)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("This week")
        .accessibilityIdentifier(stripID ?? "")
    }

    /// The letter, the tile and the date.
    private func face(_ d: HomeRowDay, side: CGFloat) -> some View {
        VStack(spacing: m.small ? HomeGrid.small.day : HomeGrid.tall.day) {
            Text(HomeWeek.letters[d.index])
                .font(BruutFont.text(13, d.isToday ? .semibold : .medium, type))
                .foregroundStyle(d.isToday || d.index == selected ? BruutColor.text : BruutColor.grey2)
                .frame(minHeight: 16)
            tile(d, side: side)
                .overlay {
                    if d.index == selected, !d.isToday {
                        RoundedRectangle(cornerRadius: BruutRadius.tile(side), style: .continuous)
                            .strokeBorder(BruutColor.text, lineWidth: 2)
                            .matchedGeometryEffect(id: "ring", in: ring)
                            .allowsHitTesting(false)
                    }
                }
                // Over the edge, so a record day chosen keeps
                // its medal whole. While today fills (S7) it waits.
                .modifier(TrnDayMedal(on: d.record && !(d.isToday && fill != nil), behind: behind))
                .modifier(TrnDaySplash(index: d.index, on: splash))
            Text("\(Calendar.current.component(.day, from: d.date))")
                .font(BruutFont.text(13, d.isToday ? .semibold : .medium, type))
                .monospacedDigit()
                .foregroundStyle(d.isToday ? BruutColor.redText : (d.index == selected ? BruutColor.text : BruutColor.grey2))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(minHeight: 16)
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .contentShape(.rect)
    }

    /// Today is white until it's done, a rest day too: the strip's one mark
    /// for where you are.
    static func look(_ d: HomeRowDay) -> BruutWeekTile.Look {
        d.isToday && d.look != .done ? .today : d.look
    }

    @ViewBuilder
    private func tile(_ d: HomeRowDay, side: CGFloat) -> some View {
        let icon = (side * 0.5).rounded()
        let face = BruutWeekTile(look: Self.look(d), iconKey: d.icon, record: false, selected: false,
                                 side: side, iconSize: icon, medalSize: 13,
                                 behind: behind)
        if d.isToday, let fill {
            ZStack {
                BruutWeekTile(look: .today, iconKey: d.icon, selected: false, side: side,
                              iconSize: icon, medalSize: 13, behind: behind)
                // Reduce Motion: the trained face fades in, nothing travels.
                face
                    .mask(alignment: .bottom) {
                        Rectangle().frame(height: reduceMotion ? side : side * fill)
                    }
                    .opacity(reduceMotion ? fill : 1)
            }
        } else {
            face
        }
    }
}

/// A record day's medal on the corner of its tile.
private struct TrnDayMedal: ViewModifier {
    let on: Bool
    let behind: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        // Laid over the tile, so the tile and its ring stay one view as the
        // medal comes.
        content
            .overlay {
                if on {
                    Color.clear.bruutMedalPin(size: 13, ring: behind)
                        .transition(.opacity)
                        .allowsHitTesting(false)
                }
            }
            .animation(BruutSpring.pick(BruutSpring.fade, reduceMotion: reduceMotion), value: on)
    }
}

/// Home's splash lands on the week's days (`SplashStage.noteDay`).
private struct TrnDaySplash: ViewModifier {
    let index: Int
    let on: Bool

    func body(content: Content) -> some View {
        if on {
            content
                .splashTarget { frame in SplashStage.shared.noteDay(index, frame) }
                .splashArrival(.day(index))
        } else {
            content
        }
    }
}

// MARK: - The day's lifts

/// The chosen day's workout on the card: its name and day over a row for
/// each lift (`HomeLiftList`). The name opens what the day's line opens.
struct TrnDayLifts: View {
    let line: TrnDayLine
    let card: HomeCardModel
    let keyed: Bool
    let m: BruutMetrics
    let action: (() -> Void)?
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// "N more lifts" opened in place.
    @State private var expanded = false

    /// Build 28: five lifts, then the rest behind one "N more lifts" row,
    /// but only when more than six would hide: six or fewer are simply
    /// listed. No row of the list itself says "+N" (build 27 showed both).
    static let shownRows = 5
    static let foldOver = 6

    /// How many lifts are listed and how many sit behind the row.
    static func fold(count: Int, expanded: Bool) -> (listed: Int, hidden: Int) {
        let over = count - shownRows
        guard over > foldOver, !expanded else { return (count, 0) }
        return (shownRows, over)
    }

    /// Whether the list folds at all (and so, open, offers to fold again).
    static func folds(count: Int) -> Bool { count - shownRows > foldOver }

    /// Build 29: today's card is Train's hero, so its name is the title.
    var hero = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !hero {
                Rectangle()
                    .fill(BruutColor.hair)
                    .frame(height: 1)
                    .accessibilityHidden(true)
            }
            if let action {
                Button(action: action) { head(chevron: true) }
                    .buttonStyle(BruutPressStyle())
                    .accessibilityHint("Opens the workout")
                    .accessibilityIdentifier("trainPlan")
            } else {
                head(chevron: false)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("trainDayLine")
            }
            // Every lift with its weight. Only the lifts listed go to the
            // list, so it never adds its own "+N" row.
            let fold = Self.fold(count: card.rows.count, expanded: expanded)
            HomeLiftList(rows: Array(card.rows.prefix(fold.listed)), limit: fold.listed, m: m, openMore: {})
            if fold.hidden > 0 {
                foldRow("\(fold.hidden) more lifts", open: false, hint: "Shows them here", id: "trainMoreLifts")
            } else if expanded, Self.folds(count: card.rows.count) {
                foldRow("Fewer lifts", open: true, hint: "Folds the list", id: "trainFewerLifts")
            }
        }
    }

    /// The one row that opens the rest in place, or folds them again.
    private func foldRow(_ words: String, open: Bool, hint: String, id: String) -> some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(BruutColor.hair)
                .frame(height: 1)
                .padding(.leading, m.textColumn)
                .accessibilityHidden(true)
            Button {
                Feel.selection()
                withAnimation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion)) { expanded = !open }
            } label: {
                HStack(spacing: 0) {
                    Color.clear.frame(width: m.textColumn, height: 1)
                    Text(words)
                        .font(BruutFont.text(13, .semibold, type))
                        .foregroundStyle(BruutColor.grey1)
                    Spacer(minLength: 4)
                    BruutGlyphView(glyph: .chevron, size: 11, color: BruutColor.grey2)
                        .rotationEffect(.degrees(open ? -90 : 90))
                }
                .frame(minHeight: m.row)
                .contentShape(.rect)
            }
            .buttonStyle(BruutPressStyle())
            .accessibilityLabel(words)
            .accessibilityHint(hint)
            .accessibilityIdentifier(id)
        }
    }

    /// The hero's title block: "Today", the name in Unbounded 40 and
    /// "5 lifts · about 29 min" under it, clear of the plate at the right.
    private func heroHead(chevron: Bool) -> some View {
        let size: CGFloat = m.small ? 34 : 40
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                if line.check { BruutGlyphView(glyph: .check, size: 11, color: BruutColor.green) }
                Text(TrnTabRules.when(line))
                    .font(BruutFont.text(15, .medium, type))
                    .foregroundStyle(line.check ? BruutColor.green : BruutColor.grey2)
                    .lineLimit(1)
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text.tight(line.name, -0.04 * size)
                    .font(BruutFont.wide(size, type))
                    .foregroundStyle(BruutColor.text)
                    .lineLimit(type.isAccessibilitySize ? 3 : 1)
                    .minimumScaleFactor(0.6)
                if chevron { BruutGlyphView(glyph: .chevron, size: 12, color: BruutColor.grey3) }
            }
            .padding(.top, 2)
            if line.record {
                HStack(spacing: 4) {
                    BruutMedal(size: 13)
                    Text("New record")
                }
                .font(BruutFont.text(15, .semibold, type))
                .foregroundStyle(BruutColor.gold)
                .padding(.top, 4)
            } else if !card.meta.isEmpty {
                Text(card.meta)
                    .font(BruutFont.text(15, .medium, type))
                    .foregroundStyle(BruutColor.grey1)
                    .monospacedDigit()
                    .lineLimit(2)
                    .padding(.top, 4)
            }
        }
        .padding(.trailing, type.isAccessibilitySize ? 0 : TrnHeroArt.clear)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 6)
        .contentShape(.rect)
    }

    @ViewBuilder
    private func head(chevron: Bool) -> some View {
        if hero { heroHead(chevron: chevron) } else { plainHead(chevron: chevron) }
    }

    private func plainHead(chevron: Bool) -> some View {
        let large = type.isAccessibilitySize
        let layout = large
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
        return HStack(spacing: 8) {
            layout {
                Text(line.name)
                    .font(BruutFont.text(17, .semibold, type))
                    .foregroundStyle(BruutColor.text)
                    .lineLimit(large ? 2 : 1)
                    .layoutPriority(1)
                HStack(spacing: 4) {
                    if line.check { BruutGlyphView(glyph: .check, size: 11, color: BruutColor.green) }
                    Text(TrnTabRules.when(line))
                        .font(BruutFont.text(13, .medium, type))
                        .foregroundStyle(card.eyebrowColor)
                        .lineLimit(1)
                }
                if !large { Spacer(minLength: 4) }
                if line.record {
                    HStack(spacing: 4) {
                        BruutMedal(size: 13)
                        Text("record")
                    }
                    .font(BruutFont.text(13, .semibold, type))
                    .foregroundStyle(BruutColor.gold)
                    .fixedSize()
                } else if !card.meta.isEmpty {
                    Text(TrnTabRules.short(card.meta))
                        .font(BruutFont.text(13, .medium, type))
                        .foregroundStyle(BruutColor.grey2)
                        .monospacedDigit()
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            if large { Spacer(minLength: 4) }
            if chevron { BruutEndChevron(size: 11, color: BruutColor.grey3) }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(.rect)
    }
}

// MARK: - The day's line

/// A day with no lifts to list: a rest day, a day missed, a pause.
struct TrnDayLineView: View {
    let line: TrnDayLine
    let m: BruutMetrics
    let action: (() -> Void)?
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        if let action {
            Button(action: action) { face(chevron: true) }
                .buttonStyle(BruutPressStyle())
                .accessibilityIdentifier("trainPlan")
        } else {
            face(chevron: false)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("trainDayLine")
        }
    }

    private func face(chevron: Bool) -> some View {
        let large = type.isAccessibilitySize
        return HStack(spacing: 12) {
            BruutLiftIcon(key: line.icon, size: 22, color: BruutColor.grey1, centred: true)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 1) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(line.name)
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                        .lineLimit(large ? 2 : 1)
                    Spacer(minLength: 4)
                    if line.record {
                        HStack(spacing: 4) {
                            BruutMedal(size: 13)
                            Text("record")
                        }
                        .font(BruutFont.text(13, .semibold, type))
                        .foregroundStyle(BruutColor.gold)
                        .fixedSize()
                    } else if !line.right.isEmpty {
                        Text(line.right)
                            .font(BruutFont.text(13, .medium, type))
                            .foregroundStyle(BruutColor.grey2)
                            .monospacedDigit()
                            .lineLimit(1)
                            .fixedSize()
                    }
                }
                HStack(spacing: 4) {
                    if line.check {
                        BruutGlyphView(glyph: .check, size: 11, color: BruutColor.green)
                    }
                    Text(line.second)
                        .font(BruutFont.text(13, .medium, type))
                        .foregroundStyle(BruutColor.grey2)
                        .monospacedDigit()
                        .lineLimit(large ? 2 : 1)
                        .truncationMode(.tail)
                }
            }
            if chevron {
                BruutEndChevron(size: 11, color: BruutColor.grey3)
            }
        }
        .frame(maxWidth: .infinity, minHeight: m.small ? 48 : 52, alignment: .leading)
        .overlay(alignment: .top) {
            Rectangle().fill(BruutColor.hair).frame(height: 1).padding(.leading, 38)
        }
        .contentShape(.rect)
    }
}

// MARK: - The hero's plate

/// Build 29: Train's today card carries the side-on 45 lb plate bleeding
/// off its top-right corner, kept clear of the title and the lift rows.
struct TrnHeroArt: View {
    /// The plate's size and how far it bleeds past the card's corner.
    static let size: CGFloat = 150
    static let bleed = CGSize(width: 44, height: 44)
    /// What the title leaves free at its right.
    static var clear: CGFloat { size - bleed.width - 6 }

    var body: some View {
        Image("TodayHeroBar")
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: Self.size, height: Self.size)
            .offset(x: Self.bleed.width, y: -Self.bleed.height)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            .clipShape(RoundedRectangle(cornerRadius: BruutRadius.hero, style: .continuous))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
