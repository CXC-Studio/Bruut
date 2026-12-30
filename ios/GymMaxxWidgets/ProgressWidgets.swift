import AppIntents
import SwiftUI
import WidgetKit

// Round 2's numbers-and-progress widgets and the Lock Screen set: the
// workout track, plate load / rest (StandBy's night pair with State), week
// at a glance, the next record, the record board, the battle against last
// time, week rings, the month, next up and the week on the Lock Screen.
// Every number is from the app's snapshots; a widget with nothing real to
// show says what to do instead of guessing.

// MARK: - Entries and providers

struct ProgressEntry: TimelineEntry {
    let date: Date
    let progress: ProgressSnapshot?
    let today: TodaySnapshot?
    let widget: WidgetSnapshot
    let session: SessionSnapshot?
}

struct ProgressProvider: TimelineProvider {
    func placeholder(in context: Context) -> ProgressEntry { TrainingMode.featuresOn ? Self.sample(.now) : Self.load(.now) }

    func getSnapshot(in context: Context, completion: @escaping (ProgressEntry) -> Void) {
        completion(context.isPreview && TrainingMode.featuresOn ? Self.sample(.now) : Self.load(.now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ProgressEntry>) -> Void) {
        let now = Date.now
        // As written: each entry works out its own day.
        let today = TodaySnapshot.stored()
        let widget = WidgetSnapshot.stored() ?? .empty
        let progress = ProgressSnapshot.stored()
        let session = liveSession(SessionSnapshot.load(), at: now)
        var dates = DayClock.marks(after: now)
        // The rest ends: the session widgets switch look without the app.
        if let end = session?.state.restEnds, end > now { dates.append(end) }
        if let session { dates.append(session.expires) }
        let entries = Set(dates).sorted().map { date in
            let value = SessionSnapshot.entry(at: date, today: today, widget: widget, session: session)
            return ProgressEntry(date: date, progress: progress?.current(on: date), today: value.plan,
                                 widget: value.summary, session: value.live)
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    static func load(_ now: Date) -> ProgressEntry {
        let value = SessionSnapshot.entry(at: now, today: TodaySnapshot.stored(),
                                          widget: WidgetSnapshot.stored() ?? .empty, session: SessionSnapshot.load())
        return ProgressEntry(date: now, progress: ProgressSnapshot.load(now: now), today: value.plan,
                             widget: value.summary, session: value.live)
    }

    /// For the widget gallery only.
    static func sample(_ now: Date) -> ProgressEntry {
        let cal = Calendar.autoupdatingCurrent
        let week = cal.dateInterval(of: .weekOfYear, for: now)?.start ?? now
        let days = (0..<7).map { i -> ProgressSnapshot.WeekDay in
            let d = cal.date(byAdding: .day, value: i, to: week) ?? week
            let code: String? = [0: "PUS", 1: "PUL", 3: "LEG"][i]
            return ProgressSnapshot.WeekDay(day: d, code: code, record: i == 1)
        }
        let p = ProgressSnapshot(
            day: now, against: "Nov",
            board: [.init(lift: "Deadlift", code: "DL", best: "405 × 3", change: 15, thisMonth: true),
                    .init(lift: "Back Squat", code: "SQT", best: "315 × 5", change: 10, thisMonth: false),
                    .init(lift: "Bench Press", code: "BEN", best: "235 × 5", change: 10, thisMonth: true),
                    .init(lift: "Barbell Row", code: "ROW", best: "205 × 8", change: 5, thisMonth: false),
                    .init(lift: "Overhead Press", code: "OHP", best: "145 × 5", change: 0, thisMonth: false)],
            battle: .init(lift: "Bench Press", code: "BEN", before: now.addingTimeInterval(-7 * 86_400), beforeWeight: 225,
                          beforeReps: 6, latest: now, latestWeight: 235, latestReps: 5),
            next: .init(lift: "Bench Press", code: "BEN", best: 243, target: 250),
            week: .init(start: week, number: cal.component(.weekOfYear, from: now), days: days, done: 3, target: 4,
                        volume: 41_200, lastVolume: 38_000, sets: 54, lastSets: 60, records: 2),
            month: .init(start: now, marks: "dddrddd", goal: 12))
        return ProgressEntry(date: now, progress: p, today: .sample(now: now), widget: .sample, session: .sample(now: now))
    }
}

/// A calm card for "nothing to show yet". Its line wraps on a small card.
private struct EmptyCard: View {
    let tag: String
    let title: String
    let line: String

    var body: some View {
        VStack(spacing: 0) {
            CardHeader { TagText(text: tag) }
            VStack(alignment: .leading, spacing: 4) {
                Spacer(minLength: 0)
                DisplayText(title, size: WS.titleSmall)
                Text(line)
                    .font(WS.text(WS.t13))
                    .foregroundStyle(WS.muted)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(WS.margin)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
    }
}

/// Every progress widget: the card, its link, and one element to VoiceOver.
@MainActor private func card<V: View>(_ view: V, url: URL? = nil) -> some View {
    view.accessibilityElement(children: .combine)
        .containerBackground(for: .widget) { CardBackground() }
        .widgetURL(url)
}

// MARK: - A · Workout track (medium)

struct WorkoutTrackWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: SessionSnapshot.widgetKind, provider: ProgressProvider()) { entry in
            card(WorkoutTrackView(entry: entry), url: entry.session == nil ? BruutScreen.home.url : URL(string: "bruut://resume"))
        }
        .configurationDisplayName("Workout track")
        .description("The workout under way as its set track, lift by lift, and how many sets are in.")
        .supportedFamilies([.systemMedium])
        .contentMarginsDisabled()
    }
}

private struct WorkoutTrackView: View {
    let entry: ProgressEntry

    var body: some View {
        if let session = entry.session, session.isLive(at: entry.date), session.state.total > 0 {
            live(session)
        } else if let today = entry.today, !today.lifts.isEmpty {
            plan(today)
        } else {
            EmptyCard(tag: "Track", title: "No workout", line: "Your sets show here while you train")
        }
    }

    private func live(_ session: SessionSnapshot) -> some View {
        let s = session.state
        let track = s.track ?? ""
        let groups = WorkoutTrack.parse(track)
        let current = groups.firstIndex { $0.contains(.current) }
        let codes = session.codes ?? groups.indices.map { "\($0 + 1)" }
        let sub = [s.resumeOnly == true ? "Resume in Bruut" : s.phase == .allIn ? "All sets in" : "Set \(s.set) of \(s.of) · \(s.labeledLoad)",
                   current.map { "lift \($0 + 1) of \(codes.count)" }].compactMap { $0 }.joined(separator: " · ")
        return VStack(spacing: 0) {
            CardHeader {
                (s.pausedElapsed.map { Text(WidgetText.duration($0)) } ?? Text(s.trainingStart ?? session.start, style: .timer))
                    .font(WS.text(WS.t13, .semibold))
                    .monospacedDigit()
                    .foregroundStyle(WS.stateLine)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 80, alignment: .trailing)
            }
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        DisplayText(s.lift, size: WS.titleMedium)
                        BodyText(sub, weight: .semibold, color: WS.stateLine)
                    }
                    Spacer(minLength: 6)
                    SlotMarkView(mark: .ring(progress: Double(s.done) / Double(max(1, s.total)), value: "\(s.done)",
                                             unit: "of \(s.total)"), diameter: WS.slotHero)
                }
                .padding(.top, 4)
                Spacer(minLength: 0)
                TrackWithCodes(track: track, codes: codes, current: current)
            }
            .padding(.horizontal, WS.margin)
            .padding(.bottom, 14)
        }
    }

    private func plan(_ today: TodaySnapshot) -> some View {
        let codes = today.lifts.map { WidgetText.code($0.name) }
        let sets = today.lifts.reduce(0) { $0 + $1.sets }
        return VStack(spacing: 0) {
            CardHeader { TagText(text: "Up next") }
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        DisplayText(today.name, size: WS.titleMedium)
                        BodyText(today.sizeLine, weight: .semibold, color: WS.stateLine)
                    }
                    Spacer(minLength: 6)
                    SlotMarkView(mark: .ring(progress: 0, value: "\(sets)", unit: "sets"), diameter: WS.slotHero)
                }
                .padding(.top, 4)
                Spacer(minLength: 0)
                TrackWithCodes(track: planTrack(today.lifts), codes: codes, current: nil)
            }
            .padding(.horizontal, WS.margin)
            .padding(.bottom, 14)
        }
    }
}

/// The set track with each lift's code under its group (the current white).
private struct TrackWithCodes: View {
    let track: String
    let codes: [String]
    let current: Int?

    var body: some View {
        let groups = WorkoutTrack.parse(track)
        let total = max(1, groups.reduce(0) { $0 + $1.count })
        VStack(alignment: .leading, spacing: 6) {
            SetTrackView(track: track)
            GeometryReader { g in
                let gaps = CGFloat(max(0, groups.count - 1)) * 6 + CGFloat(max(0, total - groups.count)) * 2
                let seg = max(1, (g.size.width - gaps) / CGFloat(total))
                HStack(spacing: 6) {
                    ForEach(groups.indices, id: \.self) { i in
                        let w = seg * CGFloat(groups[i].count) + 2 * CGFloat(max(0, groups[i].count - 1))
                        Text(codes.indices.contains(i) ? codes[i] : "")
                            .font(WS.label())
                            .foregroundStyle(i == current ? Color.white : WS.muted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .frame(width: w, alignment: .leading)
                    }
                }
            }
            .frame(height: 13)
        }
    }
}

// MARK: - D + E · Plate load and rest (small): StandBy's night partner

struct SessionSmallWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: SessionSnapshot.smallKind, provider: ProgressProvider()) { entry in
            card(SessionSmallView(entry: entry), url: entry.session == nil ? BruutScreen.home.url : URL(string: "bruut://resume"))
        }
        .configurationDisplayName("Next set")
        .description("During a workout: the plates for the next set, or the rest countdown.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
    }
}

private struct SessionSmallView: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: ProgressEntry

    var body: some View {
        let mode = InkMode(renderingMode)
        if let session = entry.session, session.isLive(at: entry.date), session.state.total > 0 {
            let s = session.state
            if s.resumeOnly == true {
                EmptyCard(tag: "Workout", title: "Resume", line: "\(s.done) of \(s.total) sets logged")
            } else if s.phase == .resting, let start = s.restStarts, let end = s.restEnds, start < end, end > entry.date {
                rest(s, range: start...end, mode: mode)
            } else if let plates = s.drawablePlates {
                load(s, plates: plates, mode: mode)
            } else {
                nextSet(s, mode: mode)
            }
        } else {
            EmptyCard(tag: "Next set", title: "No workout", line: "Plates show here while you train")
        }
    }

    /// The rest countdown; at night in StandBy, one number on black.
    private func rest(_ s: WorkoutActivityAttributes.ContentState, range: ClosedRange<Date>, mode: InkMode) -> some View {
        VStack(spacing: 0) {
            CardHeader { TagText(text: "Rest") }
            VStack(alignment: .leading, spacing: 10) {
                Spacer(minLength: 0)
                HStack(spacing: 5) {
                    Glyph("clock", size: 12, color: mode.isFull ? WS.steelInk : .white)
                    LabelText("Rest · \(WidgetText.code(s.lift)) next", color: mode.isFull ? WS.steelInk : mode.grey)
                }
                Text(timerInterval: range, countsDown: true)
                    .font(WS.numeral(WS.numberSmall))
                    .tracking(-0.04 * WS.numberSmall)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(height: WS.numberSmall * 0.8)
            }
            .padding(WS.margin)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
    }

    /// Plates a side, drawn as the icon's slanted bars.
    private func load(_ s: WorkoutActivityAttributes.ContentState, plates: [Double], mode: InkMode) -> some View {
        let weight = s.load.split(separator: " ").first.map { String($0) } ?? s.load
        return VStack(spacing: 0) {
            CardHeader { TagText(text: "Next set") }
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .bottom) {
                    PlatesView(plates: plates, scale: 0.66)
                    Spacer(minLength: 4)
                    // The drawing says which plates; words only when there are none.
                    LabelText(plates.isEmpty ? "Just the bar" : "a side", color: mode.grey)
                }
                Spacer(minLength: 0)
                HStack(alignment: .lastTextBaseline, spacing: 4) {
                    NumberText(weight, size: WS.numberSmall)
                    LabelText(s.loadUnit?.symbol ?? "", color: mode.grey)
                }
            }
            .padding(.horizontal, WS.margin)
            .padding(.top, 12)
            .padding(.bottom, 14)
        }
    }

    private func nextSet(_ s: WorkoutActivityAttributes.ContentState, mode: InkMode) -> some View {
        VStack(spacing: 0) {
            CardHeader { TagText(text: [WidgetText.code(s.lift), s.loadUnit?.symbol].compactMap { $0 }.joined(separator: " · ")).accessibilityLabel(s.lift) }
            VStack(alignment: .leading, spacing: 9) {
                Spacer(minLength: 0)
                LabelText(s.phase == .allIn ? "All sets in" : "Set \(s.set) of \(s.of)", color: mode.grey)
                if s.phase == .allIn {
                    DisplayText("Finish in Bruut", size: WS.name)
                } else {
                    NumberText(s.load, size: WS.numberLine)
                }
            }
            .padding(WS.margin)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
    }
}

// MARK: - B · Week (medium): the week's days and its ring

struct WeekGlanceWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "week", provider: ProgressProvider()) { entry in
            card(WeekGlanceView(entry: entry), url: BruutScreen.calendar.url)
        }
        .configurationDisplayName("Week")
        .description("Seven days, Monday first, the week's ring, and its volume, sets and records.")
        .supportedFamilies([.systemMedium])
        .contentMarginsDisabled()
    }
}

private struct WeekGlanceView: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: ProgressEntry

    var body: some View {
        if let week = entry.progress?.week {
            let mode = InkMode(renderingMode)
            let cal = Calendar.autoupdatingCurrent
            VStack(spacing: 0) {
                CardHeader { TagText(text: "Week \(week.number)") }
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .center) {
                        HStack(spacing: 5) {
                            ForEach(week.days.indices, id: \.self) { i in
                                let d = week.days[i]
                                let isToday = cal.isDate(d.day, inSameDayAs: entry.date)
                                VStack(spacing: 5) {
                                    LabelText(String(d.day.formatted(.dateTime.weekday(.narrow))), color: isToday ? .white : WS.muted)
                                    square(d, today: isToday, past: d.day < cal.startOfDay(for: entry.date), mode: mode)
                                }
                            }
                        }
                        Spacer(minLength: 6)
                        SlotMarkView(mark: .ring(progress: Double(week.done) / Double(max(1, week.target)), value: "\(week.done)",
                                                 unit: "of \(week.target)"), diameter: WS.slotUnit)
                    }
                    .padding(.top, 6)
                    Spacer(minLength: 0)
                    WS.hairline.frame(height: 0.5)
                    HStack(spacing: 14) {
                        HStack(alignment: .lastTextBaseline, spacing: 4) {
                            NumberText(WidgetText.short(Units.whole(week.volume)), size: WS.numberStat)
                            LabelText(Units.current.symbol)
                        }
                        HStack(alignment: .lastTextBaseline, spacing: 4) {
                            NumberText("\(week.sets)", size: WS.numberStat)
                            LabelText("sets")
                        }
                        if week.records > 0 {
                            HStack(spacing: 4) {
                                PlateGlyph(size: 13, color: mode.color(WS.gold))
                                NumberText("\(week.records)", size: WS.numberStat)
                                LabelText(week.records == 1 ? "record" : "records")
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.top, 6)
                }
                .padding(.horizontal, WS.margin)
                .padding(.bottom, 12)
            }
        } else {
            EmptyCard(tag: "Week", title: "Your week", line: "Open Bruut to fill this in")
        }
    }

    /// One day: green with a check = trained, gold with a plate = record,
    /// a white outline = today, white 6% = to come or nothing.
    @ViewBuilder
    private func square(_ d: ProgressSnapshot.WeekDay, today: Bool, past: Bool, mode: InkMode) -> some View {
        let s: CGFloat = 26
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        ZStack {
            if d.code != nil {
                shape.fill(mode.isFull ? (d.record ? WS.gold : WS.green) : Color.white.opacity(0.85)).widgetAccentable()
                if d.record {
                    PlateGlyph(size: 14, color: mode.isFull ? WS.goldInk : WS.card)
                } else {
                    CheckStroke().stroke(mode.isFull ? WS.greenInk : WS.card, style: StrokeStyle(lineWidth: 2.4, lineCap: .square))
                        .frame(width: 14, height: 14)
                }
            } else if today {
                shape.strokeBorder(Color.white, lineWidth: 1.5)
            } else {
                shape.fill(Color.white.opacity(0.06))
            }
        }
        .frame(width: s, height: s)
    }
}

// MARK: - C · Next record (small)

struct NextRecordWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "next-record", provider: ProgressProvider()) { entry in
            card(NextRecordView(entry: entry), url: BruutScreen.progress.url)
        }
        .configurationDisplayName("Milestone")
        .description("The next round number above your best on the lift you trained last.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
    }
}

private struct NextRecordView: View {
    let entry: ProgressEntry

    var body: some View {
        if let n = entry.progress?.next {
            VStack(spacing: 0) {
                CardHeader { TagText(text: n.code) }
                ZStack(alignment: .bottomLeading) {
                    SlotMarkView(mark: .ring(progress: n.fraction,
                                             value: Units.gap(n.target, n.best)), diameter: WS.slotSmall)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .padding(.top, 8)
                    VStack(alignment: .leading, spacing: 6) {
                        LabelText("Milestone")
                        HStack(alignment: .lastTextBaseline, spacing: 4) {
                            NumberText(Units.number(n.target), size: WS.numberSmall)
                            LabelText(Units.current.symbol)
                        }
                        StateLineText(text: "Best \(Units.number(n.best)) · \(Units.gap(n.target, n.best)) \(Units.current.symbol) to go")
                    }
                }
                .padding(.horizontal, WS.margin)
                .padding(.bottom, 14)
            }
        } else {
            EmptyCard(tag: "Record", title: "Milestone", line: "Log a lift to set one")
        }
    }
}

// MARK: - 13 · Record board (large, Lock Screen)

struct RecordBoardWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "records", provider: ProgressProvider()) { entry in
            card(RecordBoardView(entry: entry), url: BruutScreen.progress.url)
        }
        .configurationDisplayName("Record board")
        .description("Your heaviest lifts, their change since last month, gold when set this month.")
        .supportedFamilies([.systemLarge, .accessoryRectangular, .accessoryCircular])
        .contentMarginsDisabled()
    }
}

private struct RecordBoardView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: ProgressEntry

    var body: some View {
        let rows = entry.progress?.board ?? []
        let mode = InkMode(renderingMode)
        switch family {
        case .accessoryCircular:
            if let top = rows.first {
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 1) {
                        PlateGlyph(size: 12, color: .white)
                        NumberText(top.best.split(separator: " ").first.map { String($0) } ?? top.best, size: WS.numberAccessory)
                        LabelText(top.code, color: WS.vibrantGrey)
                    }
                }
            } else {
                ZStack { AccessoryWidgetBackground(); Glyph("plate", size: 22) }
            }
        case .accessoryRectangular:
            VStack(spacing: 2) {
                if rows.isEmpty { LabelText("Records"); BodyText("No records to show", color: .white) }
                ForEach(Array(rows.prefix(3).enumerated()), id: \.offset) { i, r in
                    HStack(spacing: 6) {
                        DisplayText(r.code, size: WS.t15).frame(width: 40, alignment: .leading)
                        NumberText(r.best, size: 13)
                        Spacer(minLength: 2)
                        if let c = r.change, c > 0 { BodyText("▲\(Units.trim(c))", size: WS.t13, weight: .semibold, color: .white) }
                    }
                    .overlay(alignment: .top) { if i > 0 { WS.vibrantDim.frame(height: 0.5) } }
                }
            }
        default:
            if rows.isEmpty {
                EmptyCard(tag: "Records", title: "Record board", line: "Log a lift to start it")
            } else {
                // One row fewer where five don't fit (the small iPhone).
                ViewThatFits(in: .vertical) {
                    board(rows, 5, mode: mode)
                    board(rows, 4, mode: mode)
                }
            }
        }
    }

    private func board(_ rows: [ProgressSnapshot.BoardRow], _ most: Int, mode: InkMode) -> some View {
        VStack(spacing: 0) {
            CardHeader { TagText(text: "Records") }
            HStack {
                BodyText("Top lifts", size: WS.t15, weight: .semibold, color: .white)
                Spacer(minLength: 8)
                Text("Best set · vs \(Text(entry.progress?.against ?? "").foregroundStyle(.white))")
                    .font(WS.text(WS.t13)).foregroundStyle(mode.grey)
            }
            .frame(height: 50)
            .padding(.horizontal, WS.margin)
            VStack(spacing: 0) {
                ForEach(Array(rows.prefix(most).enumerated()), id: \.offset) { i, r in
                    HStack(spacing: 0) {
                        BodyText("\(i + 1)", size: WS.t15, color: mode.grey).frame(width: 20, alignment: .leading)
                        DisplayText(r.lift, size: WS.t15)
                        Spacer(minLength: 8)
                        NumberText(r.best, size: WS.numberAccessory).fixedSize()
                        change(r, mode: mode).frame(width: 58, alignment: .trailing)
                        Group { if r.thisMonth { PlateGlyph(size: 16, color: mode.color(WS.gold)) } }
                            .frame(width: 24, alignment: .trailing)
                    }
                    .frame(height: WS.rowBoard)
                    .overlay(alignment: .top) { WS.hairline.frame(height: 0.5) }
                }
            }
            .padding(.horizontal, WS.margin)
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private func change(_ row: ProgressSnapshot.BoardRow, mode: InkMode) -> some View {
        let improved = (row.change ?? 0) > 0 || (row.repGain ?? 0) > 0 || row.belowGrid == true
        BodyText(row.changeText, weight: .semibold, color: improved ? mode.color(WS.green) : mode.grey)
            .lineLimit(1).minimumScaleFactor(0.75)
    }
}

// MARK: - 14 · Battle (medium, Lock Screen)

struct BattleWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "battle", provider: ProgressProvider()) { entry in
            card(BattleView(entry: entry), url: BruutScreen.progress.url)
        }
        .configurationDisplayName("Battle")
        .description("Your last top set on a lift against the time before.")
        .supportedFamilies([.systemMedium, .accessoryRectangular])
        .contentMarginsDisabled()
    }
}

private struct BattleView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: ProgressEntry

    /// "+10 lb", "+2 reps", "Same".
    static func gap(_ b: ProgressSnapshot.Battle) -> (text: String, up: Bool) {
        let dw = Units.value(b.latestWeight) - Units.value(b.beforeWeight)
        if dw != 0 { return ("\(dw > 0 ? "+" : "−")\(Units.gap(b.latestWeight, b.beforeWeight)) \(Units.current.symbol)", dw > 0) }
        let dr = b.latestReps - b.beforeReps
        if dr != 0 { return ("\(dr > 0 ? "+" : "−")\(abs(dr)) \(abs(dr) == 1 ? "rep" : "reps")", dr > 0) }
        return ("Same", false)
    }

    /// More weight for fewer reps, or the reverse, is a trade-off.
    static func verdict(_ b: ProgressSnapshot.Battle) -> (word: String, kind: WidgetStateKind) {
        let weight = Units.value(b.latestWeight) - Units.value(b.beforeWeight)
        let reps = b.latestReps - b.beforeReps
        if weight == 0 && reps == 0 { return ("Matched", .open) }
        if weight > 0 && reps < 0 || weight < 0 && reps > 0 { return ("Mixed", .open) }
        if weight > 0 || reps > 0 { return ("Beat last time", .trained) }
        return (weight < 0 ? "Lighter" : "Fewer reps", .rest)
    }

    var body: some View {
        let mode = InkMode(renderingMode)
        if let b = entry.progress?.battle {
            let g = Self.gap(b)
            let cal = Calendar.autoupdatingCurrent
            if family == .accessoryRectangular {
                VStack(alignment: .leading, spacing: 2) {
                    LabelText("\(b.code) · vs last", color: WS.vibrantGrey)
                    NumberText(g.text, size: WS.numberStat)
                    DisplayText(Self.verdict(b).word, size: WS.t13)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                VStack(spacing: 0) {
                    CardHeader { TagText(text: b.lift.split(separator: " ").first.map { String($0) } ?? b.code) }
                    HStack(alignment: .bottom, spacing: 0) {
                        side(LabelText(b.before.formatted(.dateTime.day().month(.abbreviated)), color: mode.grey),
                             b.beforeWeight, b.beforeReps, mode: mode, leading: true)
                        VStack(spacing: 6) {
                            BodyText("Top set vs last time", color: mode.grey)
                            NumberText(g.text, size: WS.numberLine)
                            StateWord(text: Self.verdict(b).word, kind: Self.verdict(b).kind, size: WS.t15)
                        }
                        .frame(maxWidth: .infinity)
                        side(LabelText(cal.isDate(b.latest, inSameDayAs: entry.date) ? "Today" : b.latest.formatted(.dateTime.day().month(.abbreviated)),
                                       color: .white),
                             b.latestWeight, b.latestReps, mode: mode, leading: false)
                    }
                    .padding(.horizontal, WS.margin)
                    .padding(.vertical, 12)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                }
            }
        } else if family == .accessoryRectangular {
            VStack(alignment: .leading) { LabelText("Battle"); BodyText("Two sessions of a lift first", color: .white) }
        } else {
            EmptyCard(tag: "Battle", title: "You vs last time", line: "Log a lift twice to compare")
        }
    }

    private func side<L: View>(_ label: L, _ w: Int, _ r: Int, mode: InkMode, leading: Bool) -> some View {
        VStack(alignment: leading ? .leading : .trailing, spacing: 0) {
            label
            NumberText(Units.number(w), size: WS.numberStat).padding(.top, 8)
            BodyText("× \(r)", color: mode.grey).padding(.top, 2)
        }
        .frame(width: 72, alignment: leading ? .leading : .trailing)
    }
}

// MARK: - 20 · Month (small, Lock Screen circular)

struct MonthWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "month", provider: ProgressProvider()) { entry in
            card(MonthView(entry: entry), url: BruutScreen.calendar.url)
        }
        .configurationDisplayName("Month")
        .description("One dot per workout of the month's goal (your weekly target × the month's weeks).")
        .supportedFamilies([.systemSmall, .accessoryCircular])
        .contentMarginsDisabled()
    }
}

private struct MonthView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: ProgressEntry

    var body: some View {
        if let m = entry.progress?.month {
            let marks = Array(m.marks)
            let done = marks.count
            if family == .accessoryCircular {
                ZStack {
                    ForEach(0..<min(m.goal, 24), id: \.self) { i in
                        let a = Double(i) / Double(max(1, min(m.goal, 24))) * 2 * .pi - .pi / 2
                        Circle().fill(i < done ? Color.white : WS.vibrantDim)
                            .frame(width: 6, height: 6)
                            .offset(x: 30 * cos(a), y: 30 * sin(a))
                    }
                    VStack(spacing: 0) {
                        NumberText("\(done)", size: WS.numberAccessory)
                        LabelText("of \(m.goal)", color: WS.vibrantGrey)
                    }
                }
            } else {
                let mode = InkMode(renderingMode)
                VStack(spacing: 0) {
                    CardHeader { TagText(text: m.start.formatted(.dateTime.month(.abbreviated))) }
                    VStack(alignment: .leading, spacing: 0) {
                        let shown = min(m.goal, 18)
                        VStack(alignment: .leading, spacing: 5) {
                            ForEach(0..<((shown + 5) / 6), id: \.self) { r in
                                HStack(spacing: 5) {
                                    ForEach((r * 6)..<min(shown, r * 6 + 6), id: \.self) { i in
                                        dot(i < done ? marks[i] : (i == done ? "n" : "o"), mode: mode)
                                    }
                                }
                            }
                        }
                        Spacer(minLength: 0)
                        if done >= m.goal {
                            StateWord(text: "Month done", kind: .trained, size: WS.name)
                            BodyText("\(done) of \(m.goal) workouts", color: mode.grey).padding(.top, 2)
                        } else {
                            // One line: "7 of 18 workouts".
                            HStack(alignment: .lastTextBaseline, spacing: 5) {
                                NumberText("\(done)", size: WS.numberLine).fixedSize()
                                BodyText("of \(m.goal) workouts", color: mode.grey).minimumScaleFactor(0.85)
                            }
                        }
                    }
                    .padding(.horizontal, WS.margin)
                    .padding(.top, 10)
                    .padding(.bottom, 12)
                }
            }
        } else if family == .accessoryCircular {
            ZStack { AccessoryWidgetBackground(); Glyph("check", size: 20) }
        } else {
            EmptyCard(tag: "Month", title: "This month", line: "Open Bruut to fill this in")
        }
    }

    @ViewBuilder
    private func dot(_ c: Character, mode: InkMode) -> some View {
        switch c {
        case "r": Circle().fill(mode.color(WS.gold)).frame(width: 11, height: 11)
        case "d": Circle().fill(mode.color(WS.green)).frame(width: 11, height: 11)
        case "n": Circle().strokeBorder(Color.white, lineWidth: 2).frame(width: 11, height: 11)
        default: Circle().fill(Color.white.opacity(0.14)).frame(width: 11, height: 11)
        }
    }
}

// MARK: - 21 · Next up (small) and Today on the Lock Screen

struct NextUpWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "next-up", provider: ProgressProvider()) { entry in
            card(NextUpView(entry: entry), url: entry.today == nil ? BruutScreen.home.url : BruutScreen.plan.url)
        }
        .configurationDisplayName("Next up")
        .description("Today's workout: its name, its size and the lift it starts with.")
        .supportedFamilies([.systemSmall, .accessoryRectangular, .accessoryInline])
        .contentMarginsDisabled()
    }
}

private struct NextUpView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ProgressEntry

    private var name: String {
        let n = entry.today?.name ?? entry.widget.workoutName
        return n.isEmpty ? "Open Bruut" : n
    }

    private var detail: String { entry.today?.detailLine ?? entry.widget.workoutDetail }
    private var sets: Int { entry.today?.lifts.reduce(0) { $0 + $1.sets } ?? 0 }

    var body: some View {
        switch family {
        case .accessoryInline:
            Label("Next up · \(name)", systemImage: "circle.circle")
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    IconMarkView(height: 10)
                    LabelText("Next up", color: WS.vibrantGrey)
                }
                HStack {
                    DisplayText(name, size: WS.name)
                    Spacer(minLength: 2)
                    ProgressRingMark(progress: 0, value: sets > 0 ? "\(sets)" : nil, diameter: WS.slotAccessoryRow)
                }
                BodyText(entry.today?.sizeLine ?? detail, weight: .semibold, color: WS.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        default:
            VStack(spacing: 0) {
                CardHeader { TagText(text: "Next up") }
                ZStack(alignment: .bottomLeading) {
                    SlotMarkView(mark: .ring(progress: 0, value: sets > 0 ? "\(sets)" : "–"), diameter: WS.slotSmall)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .padding(.top, 8)
                    VStack(alignment: .leading, spacing: 4) {
                        DisplayText(name, size: WS.titleSmall)
                        StateLineText(text: entry.today?.sizeLine ?? detail)
                    }
                }
                .padding(.horizontal, WS.margin)
                .padding(.bottom, 14)
            }
        }
    }
}

// MARK: - The week on the Lock Screen (circular, rectangular, inline)

struct WeekLockWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "week-lock", provider: ProgressProvider()) { entry in
            card(WeekLockView(entry: entry), url: URL(string: "bruut://home"))
        }
        .configurationDisplayName("This week")
        .description("Sessions this week against your target.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

private struct WeekLockView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ProgressEntry

    var body: some View {
        let week = entry.widget.week
        let done = week.filter { $0 }.count
        let target = max(week.count, 1)
        let next = entry.today.map { WidgetText.tag($0.name).capitalized }
        let closed = !week.isEmpty && done >= week.count
        switch family {
        case .accessoryInline:
            Label(week.isEmpty ? "Open Bruut to set your week" :
                    "\(done) of \(target) this week" + (next.map { " · \($0) next" } ?? ""),
                  systemImage: "checkmark")
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    IconMarkView(height: 10)
                    LabelText("Week \(Calendar.autoupdatingCurrent.component(.weekOfYear, from: entry.date))", color: WS.vibrantGrey)
                    Spacer(minLength: 2)
                    if let sets = entry.progress?.week?.sets, sets > 0 { LabelText("\(sets) sets", color: WS.vibrantGrey) }
                }
                HStack(spacing: 5) {
                    ForEach(0..<week.count, id: \.self) { i in
                        if i < done {
                            RoundedRectangle(cornerRadius: 4.5, style: .continuous).fill(Color.white).frame(width: 15, height: 15)
                        } else {
                            RoundedRectangle(cornerRadius: 4.5, style: .continuous).strokeBorder(Color.white, lineWidth: 2).frame(width: 15, height: 15)
                        }
                    }
                    Spacer(minLength: 2)
                    ProgressRingMark(progress: Double(done) / Double(target), diameter: WS.slotAccessoryRow)
                }
                BodyText(week.isEmpty ? "Open Bruut to set your week" : "\(done) of \(target)" + (next.map { " · \($0) next" } ?? ""),
                         weight: .semibold, color: WS.muted)
            }
        default:
            ZStack {
                // Nothing known yet is a dash, never "0 of 1".
                ProgressRingMark(progress: Double(done) / Double(target), value: closed ? nil : week.isEmpty ? "–" : "\(done)",
                                 unit: closed || week.isEmpty ? nil : "of \(target)", diameter: WS.slotAccessory)
                if closed { LabelText("Week", color: WS.vibrantGrey).offset(y: 20) }
            }
        }
    }
}
