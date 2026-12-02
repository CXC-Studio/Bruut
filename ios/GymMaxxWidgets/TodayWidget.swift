import AppIntents
import SwiftUI
import WidgetKit

// Today's Workout (medium and large): the plan as hairline rows and a coral
// START band; once a workout is saved today, the green TRAINED band; a
// recommended rest day or a deload week in steel. And State (small and
// medium): one band for the most important thing true today (DayState).

struct TodayEntry: TimelineEntry {
    let date: Date
    /// Nil until the app has written one.
    let today: TodaySnapshot?
    let widget: WidgetSnapshot
}

/// Now, then at the next midnight (today's states end) and 7 AM (readiness).
struct TodayProvider: TimelineProvider {
    func placeholder(in context: Context) -> TodayEntry {
        TodayEntry(date: .now, today: .sample(now: .now), widget: .sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (TodayEntry) -> Void) {
        let now = Date.now
        if context.isPreview {
            completion(TodayEntry(date: now, today: .sample(now: now), widget: .sample))
        } else {
            completion(TodayEntry(date: now, today: TodaySnapshot.load(), widget: WidgetSnapshot.load()))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TodayEntry>) -> Void) {
        let now = Date.now
        let today = TodaySnapshot.load()
        let widget = WidgetSnapshot.load()
        let cal = Calendar.autoupdatingCurrent
        var dates = [now]
        if let midnight = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now)) {
            dates.append(midnight)
            if let seven = cal.date(bySettingHour: 7, minute: 0, second: 0, of: now), seven > now {
                dates.append(seven)
            } else if let seven = cal.date(bySettingHour: 7, minute: 0, second: 0, of: midnight) {
                dates.append(seven)
            }
        }
        let entries = dates.sorted().map { TodayEntry(date: $0, today: today, widget: widget) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

// MARK: - Today's Workout

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: TodaySnapshot.todayKind, provider: TodayProvider()) { entry in
            TodayView(entry: entry)
                .containerBackground(for: .widget) { CardBackground() }
                .widgetURL(BruutScreen.workout.url)
        }
        .configurationDisplayName("Today's workout")
        .description("Today's lifts, one tap from starting. Green once you've trained.")
        .supportedFamilies([.systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

private struct TodayView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var mode
    let entry: TodayEntry

    private var cal: Calendar { .autoupdatingCurrent }
    private var snap: TodaySnapshot? { entry.today }
    private var large: Bool { family == .systemLarge }
    private var ink: BandInk { BandInk(fullColor: mode == .fullColor) }

    private var name: String {
        let n = snap?.name ?? entry.widget.workoutName
        return n.isEmpty ? "Open Bruut" : n
    }

    private var detail: String {
        let d = snap?.detailLine ?? entry.widget.workoutDetail
        return d.isEmpty ? "Your plan shows here once the app has it." : d
    }

    var body: some View {
        if let t = snap?.trained(on: entry.date, calendar: cal) {
            trained(t)
        } else if snap?.restDay(on: entry.date, calendar: cal) == true {
            restDay
        } else if large {
            plan
        } else {
            planMedium
        }
    }

    // MARK: Plan

    private var tag: String { WidgetText.tag(name) }

    private var weekLabel: String {
        var parts: [String] = []
        if let s = snap, s.programWeek > 0 { parts.append("Week \(s.programWeek)") }
        if let s = snap, !s.lifts.isEmpty { parts.append("\(s.lifts.reduce(0) { $0 + $1.sets }) sets") }
        return parts.joined(separator: " · ")
    }

    private var deload: Bool { snap?.deload == true }

    /// 02 · medium: the plan in one line, START along the bottom.
    private var planMedium: some View {
        VStack(spacing: 0) {
            CardHeader { TagText(text: deload ? "Deload" : tag) }
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 6) {
                    DisplayText(name, size: 36, weight: .heavy)
                    Text(deload ? "Deload week · same lifts, lighter" : detail)
                        .font(WS.sub())
                        .foregroundStyle(deload ? Color.white.opacity(0.8) : WS.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                Spacer(minLength: 4)
                if deload {
                    DeloadGlyph(size: 34, color: .white.opacity(0.9))
                } else if let glyph = snap?.lifts.first?.glyph {
                    SymbolGlyph(name: glyph, size: 46, color: .white.opacity(0.9))
                }
            }
            .padding(.horizontal, WS.gutter)
            .padding(.top, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background { if deload { BandFill(color: WS.steelHi) } }
            StartBand(height: 44, title: 24, icon: 18)
        }
    }

    /// 01 · large: the plan as rows, START along the bottom.
    private var plan: some View {
        VStack(spacing: 0) {
            CardHeader { TagText(text: deload ? "Deload" : tag) }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                DisplayText(name, size: 30, weight: .heavy)
                Spacer(minLength: 6)
                LabelText(weekLabel)
            }
            .padding(.horizontal, WS.gutter)
            .padding(.top, 12)
            .padding(.bottom, 8)
            if deload {
                HStack(spacing: 8) {
                    DeloadGlyph(size: 16, color: .white)
                    LabelText("Deload week · same lifts, lighter", color: .white)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, WS.gutter)
                .frame(height: 26)
                .background { BandFill(color: WS.steelHi) }
            }
            if let lifts = snap?.lifts, !lifts.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(lifts.prefix(deload ? 5 : TodaySnapshot.maxLifts).enumerated()), id: \.offset) { i, lift in
                        PlanRow(lift: lift, first: i == 0)
                    }
                }
                .padding(.horizontal, WS.gutter)
            } else {
                Text(detail)
                    .font(WS.sub())
                    .foregroundStyle(WS.muted)
                    .padding(.horizontal, WS.gutter)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Spacer(minLength: 0)
            StartBand(height: 56, title: 30, icon: 22)
        }
    }

    // MARK: States

    /// 03 · TRAINED: replaces the plan once today's workout is saved.
    private func trained(_ t: TodaySnapshot.Trained) -> some View {
        VStack(spacing: 0) {
            CardHeader(line: false) { TagText(text: "Today") }
            ZStack(alignment: .bottomLeading) {
                BandFill(color: WS.green)
                HStack(alignment: .bottom, spacing: 8) {
                    VStack(alignment: .leading, spacing: 6) {
                        DisplayText("Trained", size: large ? 56 : 42, color: ink(WS.greenInk))
                        Text(TodaySnapshot.trainedLine(t))
                            .font(WS.sub(13, .semibold))
                            .foregroundStyle(ink(WS.greenInk).opacity(0.85))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        if large, let r = snap?.record(on: entry.date, calendar: cal) {
                            HStack(spacing: 6) {
                                PlateGlyph(size: 14, color: ink(WS.greenInk))
                                Text("Record · \(r)").font(WS.sub(13, .semibold)).foregroundStyle(ink(WS.greenInk))
                            }
                            .padding(.top, 4)
                        }
                    }
                    Spacer(minLength: 6)
                    CheckGlyph(size: 44, color: ink(WS.greenInk)).padding(.bottom, 6)
                }
                .padding(.horizontal, WS.gutter)
                .padding(.bottom, WS.bandBottom)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// Readiness recommended rest: steel, nothing to do, and that's fine.
    private var restDay: some View {
        VStack(spacing: 0) {
            CardHeader(line: false) { TagText(text: entry.date.formatted(.dateTime.weekday(.abbreviated))) }
            ZStack(alignment: .bottomLeading) {
                BandFill(color: WS.steel)
                HStack(alignment: .bottom, spacing: 8) {
                    VStack(alignment: .leading, spacing: 6) {
                        DisplayText("Rest day", size: large ? 56 : 42)
                        Text("Readiness says rest · \(name) is next")
                            .font(WS.sub(13, .semibold))
                            .foregroundStyle(.white.opacity(0.85))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    Spacer(minLength: 6)
                    SymbolGlyph(name: "moon.fill", size: 36, color: .white.opacity(0.9)).padding(.bottom, 6)
                }
                .padding(.horizontal, WS.gutter)
                .padding(.bottom, WS.bandBottom)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// One lift of the plan: pictogram, name, sets × reps, top weight.
private struct PlanRow: View {
    let lift: TodaySnapshot.PlanLift
    let first: Bool

    var body: some View {
        HStack(spacing: 0) {
            LiftTile(symbol: lift.glyph, size: 29)
            Text(lift.name)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.white)
                .lineLimit(1)
                .padding(.leading, 12)
            Spacer(minLength: 6)
            Text("\(lift.sets) × \(lift.reps)")
                .font(.system(size: 13))
                .monospacedDigit()
                .foregroundStyle(WS.muted)
                .frame(width: 56, alignment: .leading)
            DisplayText(lift.top.isEmpty ? "–" : lift.top, size: 22, weight: .heavy)
                .frame(width: 44, alignment: .trailing)
        }
        .frame(height: 35)
        .overlay(alignment: .top) {
            if !first { Color.white.opacity(0.1).frame(height: 0.5) }
        }
        .accessibilityElement(children: .combine)
    }
}

/// START: the coral band that is the button. Opens Bruut straight into
/// today's workout (StartWorkoutIntent).
private struct StartBand: View {
    @Environment(\.widgetRenderingMode) private var mode
    var height: CGFloat
    var title: CGFloat
    var icon: CGFloat

    var body: some View {
        let ink = BandInk(fullColor: mode == .fullColor)
        Button(intent: StartWorkoutIntent()) {
            HStack {
                DisplayText("Start", size: title, color: ink(WS.coralInk))
                Spacer(minLength: 8)
                Image(systemName: "play.fill")
                    .font(.system(size: icon, weight: .black))
                    .foregroundStyle(ink(WS.coralInk))
            }
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background { BandFill(color: WS.coral) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Start workout")
    }
}

// MARK: - State

struct StateBandWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: TodaySnapshot.stateKind, provider: TodayProvider()) { entry in
            StateBandView(entry: entry)
                .containerBackground(for: .widget) { CardBackground() }
        }
        .configurationDisplayName("Today's state")
        .description("One band for what matters today: a record, trained, readiness, your streak or a rest day.")
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabled()
    }
}

private struct StateBandView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var mode
    let entry: TodayEntry

    private var small: Bool { family == .systemSmall }
    private var state: DayState {
        DayState.pick(today: entry.today, widget: entry.widget, now: entry.date, calendar: .autoupdatingCurrent)
    }

    /// Everything a band look needs.
    private struct Look {
        var tag: String
        var color: Color?
        var ink: Color
        var title: String
        var sub: String
        var url: URL?
    }

    private var look: Look {
        switch state {
        case .record(let line):
            return Look(tag: "Record", color: WS.gold, ink: WS.goldInk, title: "New record",
                        sub: small ? line : "\(line) · today", url: BruutScreen.calendar.url)
        case .trained(let t):
            return Look(tag: "Today", color: WS.green, ink: WS.greenInk, title: "Trained",
                        sub: TodaySnapshot.trainedLine(t), url: BruutScreen.calendar.url)
        case .readiness(let band, let score):
            let sub: String = switch band {
            case .ready: "Train as planned"
            case .hold: "Same weights, less volume"
            case .backOff: "10% lighter, or rest"
            }
            return Look(tag: "\(score)", color: band == .ready ? WS.green : WS.amber,
                        ink: band == .ready ? WS.greenInk : WS.amberInk, title: band.word, sub: sub,
                        url: URL(string: "bruut://health"))
        case .streak:
            return Look(tag: "Streak", color: WS.green, ink: WS.greenInk, title: "", sub: "On target, in a row",
                        url: URL(string: "bruut://home"))
        case .restDay(let done, let target):
            return Look(tag: entry.date.formatted(.dateTime.weekday(.abbreviated)), color: WS.steel, ink: .white,
                        title: "Rest day", sub: target > 0 ? "\(done) of \(target) done this week" : "Readiness says rest",
                        url: URL(string: "bruut://health"))
        case .deload(let week):
            return Look(tag: week > 0 ? "Wk \(week)" : "Deload", color: WS.steelHi, ink: .white,
                        title: "Deload week", sub: "Same lifts, lighter", url: BruutScreen.workout.url)
        case .upNext(let name, let detail):
            return Look(tag: "Up next", color: nil, ink: .white, title: name.isEmpty ? "Open Bruut" : name,
                        sub: detail.isEmpty ? "Your plan shows here once the app has it." : detail,
                        url: BruutScreen.workout.url)
        }
    }

    var body: some View {
        let l = look
        let full = mode == .fullColor
        let ink = full ? l.ink : Color.white
        VStack(spacing: 0) {
            CardHeader(size: small ? .small : .medium, line: false) {
                TagText(text: l.tag, size: small ? 14 : 16)
            }
            ZStack(alignment: .bottomLeading) {
                if let color = l.color { BandFill(color: color) }
                decoration(ink: ink, full: full)
                if small {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack { Spacer(minLength: 0); icon(ink: ink, size: 34) }
                        Spacer(minLength: 0)
                        titleBlock(l, ink: ink, size: 34)
                    }
                    .padding(.horizontal, WS.gutterSmall)
                    .padding(.top, 12)
                    .padding(.bottom, WS.bandBottomSmall)
                } else {
                    HStack(alignment: .bottom, spacing: 8) {
                        titleBlock(l, ink: ink, size: 42)
                        Spacer(minLength: 6)
                        icon(ink: ink, size: 44).padding(.bottom, 6)
                    }
                    .padding(.horizontal, WS.gutter)
                    .padding(.bottom, WS.bandBottom)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
        }
        .widgetURL(l.url)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func titleBlock(_ l: Look, ink: Color, size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: small ? 5 : 6) {
            if case .streak(let weeks) = state {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    DisplayText("\(weeks)", size: small ? 72 : 80, color: ink)
                    DisplayText(weeks == 1 ? "Week" : "Weeks", size: small ? 26 : 30, color: ink)
                }
            } else if case .deload = state, small {
                VStack(alignment: .leading, spacing: 0) {
                    DisplayText("Deload", size: 30, color: ink)
                    DisplayText("Week", size: 30, color: ink)
                }
            } else {
                DisplayText(l.title, size: size, color: ink)
            }
            Text(l.sub)
                .font(WS.sub(small ? 12 : 13, .semibold))
                .foregroundStyle(l.color == nil ? WS.muted : ink.opacity(0.85))
                .lineLimit(small ? 2 : 1)
                .minimumScaleFactor(0.8)
        }
    }

    @ViewBuilder
    private func icon(ink: Color, size: CGFloat) -> some View {
        switch state {
        case .record: PlateGlyph(size: size + 2, color: ink)
        case .trained: CheckGlyph(size: size, color: ink)
        case .readiness(let band, _): GaugeGlyph(size: size, color: ink, band: band)
        case .streak: EmptyView()
        case .restDay: SymbolGlyph(name: "moon.fill", size: size * 0.9, color: ink.opacity(0.9))
        case .deload: DeloadGlyph(size: size * 0.85, color: ink.opacity(0.9))
        case .upNext:
            if let glyph = entry.today?.lifts.first?.glyph {
                SymbolGlyph(name: glyph, size: size, color: WS.muted)
            }
        }
    }

    /// Plate rings behind a record, hatching for Back off, chevrons behind
    /// a streak. Full colour only: on a tinted screen they'd be noise.
    @ViewBuilder
    private func decoration(ink: Color, full: Bool) -> some View {
        if full {
            switch state {
            case .record:
                PlateRings(diameter: small ? 180 : 250, color: Color(red: 0.24, green: 0.16, blue: 0).opacity(0.13))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .offset(x: small ? 70 : 70, y: small ? -50 : -60)
            case .readiness(.backOff, _):
                Hatching(color: WS.amberInk.opacity(0.16))
            case .streak:
                Chevrons(color: Color(red: 0, green: 0.16, blue: 0.06).opacity(0.12))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .offset(x: 20, y: -6)
            default:
                EmptyView()
            }
        }
    }
}
