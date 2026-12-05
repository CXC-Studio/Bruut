import AppIntents
import SwiftUI
import WidgetKit

// Today's water on the Home Screen and the Lock Screen, with a "+ glass"
// and a "−" that log or take off the usual glass without opening the app
// (AddGlassIntent, RemoveGlassIntent). The total is the app's WaterStore as it last wrote it,
// plus any glasses tapped here since.


struct WaterWidgetEntry: TimelineEntry {
    let date: Date
    /// Nil until the app has written one.
    let snap: WaterSnapshot?
}

/// The saved total now, and an empty day at midnight.
struct WaterProvider: TimelineProvider {
    func placeholder(in context: Context) -> WaterWidgetEntry {
        WaterWidgetEntry(date: .now, snap: WaterSnapshot.sample(now: .now))
    }

    func getSnapshot(in context: Context, completion: @escaping (WaterWidgetEntry) -> Void) {
        let now = Date.now
        completion(WaterWidgetEntry(date: now, snap: context.isPreview ? WaterSnapshot.sample(now: now) : WaterSnapshot.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WaterWidgetEntry>) -> Void) {
        let snap = WaterSnapshot.load()
        let now = Date.now
        let cal = Calendar.autoupdatingCurrent
        var entries = [WaterWidgetEntry(date: now, snap: snap)]
        if let next = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now)) {
            entries.append(WaterWidgetEntry(date: cal.startOfDay(for: next), snap: snap))
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

struct WaterWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WaterSnapshot.widgetKind, provider: WaterProvider()) { entry in
            WaterWidgetView(entry: entry)
                .containerBackground(for: .widget) { CardBackground() }
                .widgetURL(BruutScreen.water.url)
        }
        .configurationDisplayName("Water")
        .description("Today's water in the bottle, a glass on or off in one tap, by the hour and over the week.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
        .contentMarginsDisabled()
    }
}

// Water in the state language: the bottle is the level, a ring only once
// the goal is reached (closed). Past the goal the card floods from the
// bottom like the app's card, capped at 30% so the green GOAL REACHED and
// the ring stay on black. + glass is the inset primary button; − is a quiet
// key. Widgets are still pictures: a still level with a slight surface curve.

private struct WaterWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: WaterWidgetEntry

    private var cal: Calendar { .autoupdatingCurrent }
    private var today: Double { entry.snap?.total(on: entry.date, calendar: cal) ?? 0 }
    private var progress: Double { entry.snap?.progress(on: entry.date, calendar: cal) ?? 0 }
    private var reached: Bool { entry.snap != nil && progress >= 1 }
    private var number: String { entry.snap?.number(today) ?? "–" }
    private var mode: InkMode { InkMode(renderingMode) }
    private var isToday: Bool { entry.snap.map { cal.isDate($0.day, inSameDayAs: entry.date) } ?? false }
    private var flood: Double { WaterSnapshot.flood(progress: progress) }

    /// "36 oz to go", "+50 oz over".
    private var line: String {
        guard let snap = entry.snap else { return "Open Bruut to set up water" }
        return reached ? "+\(snap.format(max(0, today - snap.goal))) over" : "\(snap.format(max(0, snap.goal - today))) to go"
    }

    private var spoken: String {
        guard let snap = entry.snap else { return "Water. Open Bruut to set it up." }
        return "Water. \(snap.format(today)) of \(snap.format(snap.goal)) today. \(line)."
    }

    var body: some View {
        switch family {
        case .accessoryCircular: circular
        case .accessoryRectangular: rectangular
        case .accessoryInline:
            Label(entry.snap.map { "\($0.number(today)) of \($0.format($0.goal)) · \(reached ? "goal reached" : line)" } ?? "Water · open Bruut",
                  systemImage: "drop.fill")
        case .systemMedium: medium
        default: small
        }
    }

    // MARK: Home Screen

    /// The flood: plain water (not a state), capped at 30% of the card.
    private var floodLayer: some View {
        GeometryReader { g in
            if flood > 0 {
                Rectangle()
                    .fill(mode.isFull ? WS.info : Color.white.opacity(0.18))
                    .frame(height: g.size.height * flood)
                    .frame(maxHeight: .infinity, alignment: .bottom)
            }
        }
    }

    /// The number over the goal; at the goal GOAL REACHED in green (small:
    /// under the number; medium: an 18 pt ring beside it on the line).
    private func hero(showLine: Bool, inline: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .lastTextBaseline, spacing: 3) {
                NumberText(number, size: WS.d44)
                if let snap = entry.snap {
                    NumberText("/ \(snap.number(snap.goal))", size: WS.d22, color: WS.muted)
                }
            }
            if reached && inline {
                HStack(spacing: 6) {
                    ProgressRingMark(progress: 1, diameter: WS.slotInline)
                    StateWord(text: "Goal reached", kind: .trained, size: WS.t15)
                }
            } else if reached {
                StateWord(text: "Goal reached", kind: .trained, size: 17)
            }
            if showLine {
                BodyText(line, weight: .semibold, color: mode == .vibrant ? WS.muted : WS.stateLine)
            }
        }
    }

    /// + glass (the one primary action) and − (a quiet key).
    private func buttons(_ snap: WaterSnapshot) -> some View {
        HStack(spacing: 6) {
            Button(intent: AddGlassIntent()) {
                ActionButtonFace(title: snap.glassText, trailing: .none, size: .small)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add \(snap.format(snap.glass, preset: true))")
            Button(intent: RemoveGlassIntent()) {
                // On the flood: water ink at 22%, so it keeps its contrast on blue.
                QuietKey(text: "−", height: WS.buttonSmall, minWidth: 44,
                         fill: flood > 0 && mode.isFull ? WS.infoInk.opacity(0.22) : WS.key,
                         color: flood > 0 && mode.isFull ? WS.infoInk : (today > 0.5 ? .white : WS.muted))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Take off \(snap.format(snap.glass, preset: true))")
        }
    }

    /// The slot: the bottle while filling, the closed ring at the goal.
    @ViewBuilder
    private func slot(_ size: CGFloat) -> some View {
        if reached {
            ProgressRingMark(progress: 1, diameter: size)
        } else {
            BottleView(level: min(1, progress), full: mode.isFull).frame(width: size * 0.62, height: size * 1.25)
        }
    }

    /// Small: the number over the goal, the line, the bottle (or the ring),
    /// + glass and −.
    private var small: some View {
        ZStack {
            floodLayer
            VStack(spacing: 0) {
                CardHeader { TagText(text: reached ? "Goal" : "Water") }
                HStack(alignment: .top, spacing: 6) {
                    hero(showLine: !reached)
                    Spacer(minLength: 0)
                    slot(WS.slotSmall)
                }
                .padding(.horizontal, WS.margin)
                .padding(.top, 6)
                Spacer(minLength: 0)
                if let snap = entry.snap {
                    buttons(snap).padding([.horizontal, .bottom], WS.buttonInset)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(spoken)
    }

    /// Medium: the small card's left side, the bottle (or an inline ring),
    /// today by the hour and the last seven days against the goal.
    private var medium: some View {
        ZStack {
            floodLayer
            VStack(spacing: 0) {
                CardHeader { TagText(text: reached ? "Goal" : "Water") }
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 0) {
                        hero(showLine: !reached, inline: true)
                        Spacer(minLength: 0)
                        if let snap = entry.snap { buttons(snap).frame(width: 150) }
                    }
                    if !reached {
                        BottleView(level: min(1, progress), full: mode.isFull).frame(width: 36, height: 72)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        LabelText("By hour", color: mode.grey)
                        WaterHours(hours: isToday ? (entry.snap?.hours ?? []) : [], now: cal.component(.hour, from: entry.date),
                                   full: mode.isFull)
                            .frame(height: 26)
                        LabelText("Last 7 days", color: mode.grey)
                        WaterWeek(days: entry.snap?.week ?? [], goal: entry.snap?.goal ?? 0, full: mode.isFull)
                            .frame(height: 18)
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, WS.margin)
                .padding(.top, 6)
                .padding(.bottom, WS.buttonInset)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(spoken)
    }

    // MARK: Lock Screen

    @ViewBuilder private var circular: some View {
        if reached {
            ZStack {
                ProgressRingMark(progress: 1, diameter: WS.slotAccessory)
                LabelText("Water", color: WS.vibrantGrey).offset(y: 20)
            }
            .accessibilityLabel(spoken)
        } else {
            let face = ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 2) {
                    BottleView(level: min(1, progress), full: false).frame(width: 14, height: 22)
                    NumberText(number, size: 20)
                }
            }
            if entry.snap != nil {
                // The whole circle is the "+ glass" button.
                Button(intent: AddGlassIntent()) { face }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(spoken) Add a glass.")
            } else {
                face.accessibilityLabel(spoken)
            }
        }
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                IconMarkView(height: 10)
                LabelText("Water", color: WS.vibrantGrey)
            }
            HStack(alignment: .lastTextBaseline, spacing: 3) {
                NumberText(number, size: WS.d32)
                if let snap = entry.snap, !reached {
                    BodyText("/ \(snap.format(snap.goal))", color: WS.muted)
                }
                Spacer(minLength: 2)
                if reached { ProgressRingMark(progress: 1, diameter: WS.slotAccessoryRow) }
            }
            if reached {
                DisplayText("Goal reached", size: WS.t15)
            } else {
                // A square-ended level bar (the system's linear gauge is round).
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Rectangle().fill(WS.vibrantDim)
                        Rectangle().fill(Color.white).frame(width: g.size.width * min(1, max(0, progress)))
                    }
                }
                .frame(height: 5)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }
}

/// The open bottle: neck, shoulders, body, a still water level with a slight
/// surface curve. Water blue in full colour, white elsewhere.
private struct BottleView: View {
    let level: Double
    let full: Bool

    var body: some View {
        let outline = BottleShape()
        ZStack {
            outline.fill(Color.white.opacity(0.06))
            WaterInBottle(level: level)
                .fill(full ? WS.info.opacity(0.85) : Color.white.opacity(0.85))
                .clipShape(outline)
                .widgetAccentable()
            outline.stroke(Color.white.opacity(full ? 0.35 : 0.8), lineWidth: 1.5)
        }
        .accessibilityHidden(true)
    }
}

/// A bottle outline in its frame: a short neck, round shoulders, a tall body.
nonisolated struct BottleShape: Shape {
    func path(in r: CGRect) -> Path {
        let w = r.width, h = r.height
        let neckW = w * 0.46, neckH = h * 0.14, shoulder = h * 0.12, radius = w * 0.18
        let nx = r.minX + (w - neckW) / 2
        var p = Path()
        p.move(to: CGPoint(x: nx, y: r.minY))
        p.addLine(to: CGPoint(x: nx + neckW, y: r.minY))
        p.addLine(to: CGPoint(x: nx + neckW, y: r.minY + neckH))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY + neckH + shoulder), control: CGPoint(x: r.maxX, y: r.minY + neckH))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - radius))
        p.addQuadCurve(to: CGPoint(x: r.maxX - radius, y: r.maxY), control: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + radius, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: r.maxY - radius), control: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + neckH + shoulder))
        p.addQuadCurve(to: CGPoint(x: nx, y: r.minY + neckH), control: CGPoint(x: r.minX, y: r.minY + neckH))
        p.closeSubpath()
        return p
    }
}

/// The water in the bottle: everything below the level, the surface a
/// shallow curve.
nonisolated struct WaterInBottle: Shape {
    let level: Double

    func path(in r: CGRect) -> Path {
        let l = min(1, max(0, level))
        guard l > 0 else { return Path() }
        let top = r.maxY - (r.height * 0.74) * CGFloat(l)
        let dip = min(3, r.height * 0.03)
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: top))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: top), control: CGPoint(x: r.midX, y: top + dip * 2))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

/// Today by hour: blue where water was drunk, the current hour white.
/// Square ends.
private struct WaterHours: View {
    let hours: [Double]
    let now: Int
    let full: Bool

    var body: some View {
        let peak = max(1, hours.max() ?? 1)
        GeometryReader { g in
            let w = (g.size.width - 23 * 1.5) / 24
            HStack(alignment: .bottom, spacing: 1.5) {
                ForEach(0..<24, id: \.self) { h in
                    let v = hours.indices.contains(h) ? hours[h] : 0
                    Rectangle()
                        .fill(v <= 0 ? WS.segTodo : (h == now ? Color.white : (full ? WS.info : Color.white.opacity(0.7))))
                        .frame(width: w, height: v <= 0 ? 3 : max(3, g.size.height * CGFloat(v / peak)))
                }
            }
            .frame(height: g.size.height, alignment: .bottom)
        }
        .accessibilityHidden(true)
    }
}

/// The last seven days, today last: a bar each against the goal, green
/// once the goal was met. Square ends.
private struct WaterWeek: View {
    let days: [Double]
    let goal: Double
    let full: Bool

    var body: some View {
        GeometryReader { g in
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(days.indices, id: \.self) { i in
                    let f = goal > 0 ? min(1, days[i] / goal) : 0
                    ZStack(alignment: .bottom) {
                        Rectangle().fill(WS.segTodo)
                        Rectangle()
                            .fill(f >= 1 ? (full ? WS.green : Color.white) : (i == days.count - 1 ? Color.white : Color.white.opacity(0.55)))
                            .frame(height: max(2, g.size.height * CGFloat(f)))
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}
