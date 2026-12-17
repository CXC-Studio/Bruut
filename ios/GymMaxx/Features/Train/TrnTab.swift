import SwiftUI

// The Train tab's pieces (mockups/app-v1 src/t-train.js, TRAIN): Home's
// header, the program card (its name, this week's days, the chosen day's
// line and its key), then Your routines and Library. The week comes from
// the same context Home builds (`HomeContext`, `HomeBuild`), so the two
// tabs never disagree about a day. Nothing here prescribes: the keys start
// what Start opens today (`WorkoutSession.today`).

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
        let thisWeek = week(now: now, plan: plan, logs: logs, trainedToday: done != nil)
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
                              firstDone: firstDone)
        let name = base.program.flatMap { $0.isEmpty ? nil : $0 }
        return TrnTabModel(ctx: ctx, row: HomeBuild.row(ctx, session: session), program: name,
                           week: name == nil ? nil : TrainKit.week(base), planned: plan?.filter { $0 != "-" }.count ?? 0,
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
    private static func week(now: Date, plan: [Character]?, logs: [WorkoutLog], trainedToday: Bool) -> HomeWeek {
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
        return HomeWeek.make(trained: days, plan: plan, today: today, target: HomeView.weekTarget(now: now))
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

    /// The next sessions the program has planned after the day Start opens,
    /// as "Coming up" lists them: when, the workout, its top lift and its
    /// length. At most `limit`.
    func comingUp(limit: Int = 3) -> [TrnComing] {
        var out: [TrnComing] = []
        for d in ctx.trainDays {
            guard out.count < limit else { break }
            guard case .planned(let k) = d.kind, let w = ctx.workout(ahead: k) else { continue }
            let date = ctx.date(d.index)
            var top = ""
            if let item = w.items.first {
                let wt = TrainBoardState.weight(item.lift, top: item.top)
                top = item.lift.name + (wt.value == "–" || wt.value == "BW" ? "" : " " + wt.value)
            }
            out.append(TrnComing(index: d.index, weekday: date.formatted(.dateTime.weekday(.abbreviated)),
                                 day: ctx.cal.component(.day, from: date), name: HomeBuild.word(w), top: top,
                                 minutes: TrainPace.estimate(w)))
        }
        return out
    }

    /// The note a few workouts back, for the week's count to roll on from.
    func doneNote(back: Int) -> String { Self.doneWords(done: done - back, planned: planned) }

    /// "3 of 6 done", "2 done"; never below zero or past the plan.
    static func doneWords(done: Int, planned: Int) -> String {
        let n = max(0, done)
        return planned > 0 ? "\(min(n, planned)) of \(planned) done" : "\(n) done"
    }

    /// The card's caps label and its note: "Program · week 14", "3 of 6 done".
    var label: (text: String, note: String) {
        if program != nil {
            let text = "Program" + (week.map { " · week \(first ? 1 : $0)" } ?? "")
            if first { return (text, "starts today") }
            return (text, planned > 0 ? "\(min(done, planned)) of \(planned) done" : "\(done) done")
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
    /// Grey View workout on a day trained.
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
            case .none, .see: return card.done ? .view : .none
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
        HStack(alignment: .center, spacing: 10) {
            BruutLogoMark(width: m.small ? 28 : 33)
                .accessibilityLabel("Bruut")
            if let program {
                Button(action: open) {
                    VStack(alignment: .leading, spacing: 1) {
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
                .buttonStyle(.plain)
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

/// This week's seven days inside the program card: the letter, the tile,
/// the date; the chosen day ringed, the ring sliding to a new day.
struct TrnDayStrip: View {
    let days: [HomeRowDay]
    let selected: Int
    let m: BruutMetrics
    /// The week complete (S7): today's tile filling from its foot, 0 to 1,
    /// over its "today" face. Nil when still.
    var fill: CGFloat? = nil
    let select: (Int) -> Void
    @Namespace private var ring
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let side = m.weekTile
        HStack(spacing: 0) {
            ForEach(days) { d in
                Button { select(d.index) } label: {
                    VStack(spacing: 6) {
                        Text(HomeWeek.letters[d.index])
                            .font(BruutFont.text(11, d.isToday ? .bold : .semibold, type))
                            .foregroundStyle(d.isToday || d.index == selected ? BruutColor.text : BruutColor.grey2)
                        tile(d, side: side)
                            .overlay {
                                if d.index == selected {
                                    RoundedRectangle(cornerRadius: BruutRadius.tile(side) + 4, style: .continuous)
                                        .stroke(BruutColor.text, lineWidth: 2)
                                        .padding(-4)
                                        .matchedGeometryEffect(id: "ring", in: ring)
                                        .allowsHitTesting(false)
                                }
                            }
                        Text("\(Calendar.current.component(.day, from: d.date))")
                            .font(BruutFont.text(13, d.isToday ? .bold : .medium, type))
                            .monospacedDigit()
                            .foregroundStyle(d.isToday ? BruutColor.redText : (d.index == selected ? BruutColor.text : BruutColor.grey2))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(d.spoken)
                .accessibilityAddTraits(d.index == selected ? [.isButton, .isSelected] : .isButton)
                .accessibilityIdentifier("trainDay\(d.index)")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("This week")
    }

    @ViewBuilder
    private func tile(_ d: HomeRowDay, side: CGFloat) -> some View {
        let face = BruutWeekTile(look: d.look, iconKey: d.icon, record: d.record, selected: false,
                                 side: side, iconSize: (side * 0.53).rounded(), medalSize: 13,
                                 behind: BruutColor.surface)
        if d.isToday, let fill {
            ZStack {
                BruutWeekTile(look: .today, iconKey: d.icon, selected: false, side: side,
                              iconSize: (side * 0.53).rounded(), medalSize: 13, behind: BruutColor.surface)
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

// MARK: - The day's lifts

/// The chosen day's workout on the card, as Home's card lists it: its name
/// and day over the same lift rows (`HomeLiftList`). The name opens what
/// the day's line opens.
struct TrnDayLifts: View {
    let line: TrnDayLine
    let card: HomeCardModel
    let keyed: Bool
    let m: BruutMetrics
    let action: (() -> Void)?
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// "2 more lifts" opened in place.
    @State private var expanded = false

    /// Build 27: five lifts, then the rest behind "N more lifts".
    static let shownRows = 5

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle()
                .fill(BruutColor.hair)
                .frame(height: 1)
                .accessibilityHidden(true)
            if let action {
                Button(action: action) { head(chevron: true) }
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens the workout")
                    .accessibilityIdentifier("trainPlan")
            } else {
                head(chevron: false)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("trainDayLine")
            }
            // Every lift with its weight: the first five, then "N more
            // lifts" opens the rest in place.
            let hidden = expanded ? 0 : max(0, card.rows.count - Self.shownRows)
            HomeLiftList(rows: card.rows, limit: card.rows.count - hidden, m: m, openMore: {})
            if hidden > 0 {
                Rectangle()
                    .fill(BruutColor.hair)
                    .frame(height: 1)
                    .padding(.leading, m.textColumn)
                    .accessibilityHidden(true)
                Button {
                    Feel.selection()
                    withAnimation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion)) { expanded = true }
                } label: {
                    HStack(spacing: 0) {
                        Color.clear.frame(width: m.textColumn, height: 1)
                        Text("\(hidden) more \(hidden == 1 ? "lift" : "lifts")")
                            .font(BruutFont.text(13, .semibold, type))
                            .foregroundStyle(BruutColor.grey1)
                        Spacer(minLength: 4)
                        BruutGlyphView(glyph: .chevron, size: 11, color: BruutColor.grey2)
                            .rotationEffect(.degrees(90))
                    }
                    .frame(minHeight: m.row)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(hidden) more \(hidden == 1 ? "lift" : "lifts")")
                .accessibilityHint("Shows them here")
                .accessibilityIdentifier("trainMoreLifts")
            }
        }
    }

    private func head(chevron: Bool) -> some View {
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
            if chevron { BruutGlyphView(glyph: .chevron, size: 11, color: BruutColor.grey3) }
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
                .buttonStyle(.plain)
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
                BruutGlyphView(glyph: .chevron, size: 11, color: BruutColor.grey3)
            }
        }
        .frame(maxWidth: .infinity, minHeight: m.small ? 48 : 52, alignment: .leading)
        .overlay(alignment: .top) {
            Rectangle().fill(BruutColor.hair).frame(height: 1).padding(.leading, 38)
        }
        .contentShape(.rect)
    }
}
