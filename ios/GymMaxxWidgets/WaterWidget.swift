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

// Water as the app draws it: the open bottle with its level, and once
// today passes the goal the card itself floods from the bottom (a quarter
// of the card at 150%, all of it by 300%). Widgets are still pictures, so
// the level is a still fill with a slight surface curve. The bottle is a
// vector outline, so it reads on tinted and clear Home Screens too.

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

    /// "36 oz remaining", "Goal reached · +20 oz".
    private var status: String {
        guard let snap = entry.snap else { return "Open Bruut to set up water" }
        return reached ? "Goal reached · +\(snap.format(max(0, today - snap.goal)))"
                       : "\(snap.format(max(0, snap.goal - today))) remaining"
    }

    private var spoken: String {
        guard let snap = entry.snap else { return "Water. Open Bruut to set it up." }
        return "Water. \(snap.format(today)) of \(snap.format(snap.goal)) today. \(status)."
    }

    /// Past the goal, how much of the card is flooded.
    private var flood: Double { WaterSnapshot.flood(progress: progress) }

    var body: some View {
        switch family {
        case .accessoryCircular: circular
        case .accessoryRectangular: rectangular
        case .accessoryInline:
            Text(entry.snap.map { "\($0.number(today)) of \($0.format($0.goal))" } ?? "Water · open Bruut")
        case .systemMedium: medium
        default: small
        }
    }

    // MARK: Home Screen

    private func floodLayer() -> some View {
        GeometryReader { g in
            if flood > 0 {
                BandFill(color: WS.info)
                    .frame(height: g.size.height * flood)
                    .frame(maxHeight: .infinity, alignment: .bottom)
            }
        }
    }

    /// The small card's shorter line: "36 oz to go", "+50 oz over".
    private var shortStatus: String {
        guard let snap = entry.snap else { return "Open Bruut" }
        return reached ? "+\(snap.format(max(0, today - snap.goal))) over" : "\(snap.format(max(0, snap.goal - today))) to go"
    }

    private func hero(short: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .lastTextBaseline, spacing: 4) {
                DisplayText(number, size: WS.d44)
                // The small card leaves the goal to its line, beside the bottle.
                if !short || family != .systemSmall, let snap = entry.snap {
                    DisplayText("/ \(snap.number(snap.goal))", size: WS.d22, color: mode.grey)
                }
            }
            // Green on black; on the flood the status goes white so it reads.
            BodyText(short ? shortStatus : status, weight: .semibold,
                     color: reached ? (flood >= 0.45 ? .white : mode.color(WS.green)) : mode.grey)
                .minimumScaleFactor(0.85)
                .padding(.top, 5)
        }
    }

    /// + glass (coral, the one action) and − (neutral).
    private func buttons(_ snap: WaterSnapshot) -> some View {
        HStack(spacing: 6) {
            Button(intent: AddGlassIntent()) {
                DisplayText(snap.glassText, size: 20, weight: .black, color: mode.color(WS.coralInk))
                    .padding(.horizontal, WS.marginChip)
                    .frame(height: 32)
                    .background { BandFill(color: WS.coral, radius: 11) }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add \(snap.format(snap.glass, preset: true))")
            Button(intent: RemoveGlassIntent()) {
                Text("−")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(today > 0.5 ? Color.white : WS.muted)
                    .frame(width: 32, height: 32)
                    // On the flood a dark field, so it keeps its contrast on the blue.
                    .background(flood > 0 && mode.isFull ? Color.black.opacity(0.32) : WS.ghost,
                                in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Take off \(snap.format(snap.glass, preset: true))")
        }
    }

    /// 11 and 12 · small: the number, the status, the bottle, + and −.
    private var small: some View {
        ZStack {
            floodLayer()
            VStack(spacing: 0) {
                CardHeader(line: flood == 0) { TagText(text: reached ? "Goal" : "Water") }
                // The bottle stands on the right edge beside the number and
                // the status; the buttons run along the foot.
                HStack(alignment: .top, spacing: 8) {
                    hero(short: true)
                    Spacer(minLength: 0)
                    BottleView(level: min(1, progress), full: mode.isFull, onFlood: flood >= 0.5).frame(width: 32, height: 66)
                }
                .padding(.horizontal, WS.margin)
                .padding(.top, 6)
                Spacer(minLength: 0)
                HStack {
                    if let snap = entry.snap { buttons(snap) }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, WS.margin)
                .padding(.bottom, 14)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(spoken)
    }

    /// Medium: the small card's left half, the bottle, today by the hour
    /// and the last seven days against the goal.
    private var medium: some View {
        ZStack {
            floodLayer()
            VStack(spacing: 0) {
                CardHeader(line: flood == 0) { TagText(text: reached ? "Goal" : "Water") }
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 0) {
                        hero(short: true)
                        Spacer(minLength: 0)
                        if let snap = entry.snap { buttons(snap) }
                    }
                    BottleView(level: min(1, progress), full: mode.isFull, onFlood: flood >= 0.5).frame(width: 40, height: 84)
                    VStack(alignment: .leading, spacing: 6) {
                        LabelText("By hour", color: mode.grey)
                        WaterHours(hours: isToday ? (entry.snap?.hours ?? []) : [], now: cal.component(.hour, from: entry.date),
                                   full: mode.isFull)
                            .frame(height: 30)
                        LabelText("Last 7 days", color: mode.grey).padding(.top, 2)
                        WaterWeek(days: entry.snap?.week ?? [], goal: entry.snap?.goal ?? 0, full: mode.isFull)
                            .frame(height: 22)
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, WS.margin)
                .padding(.top, 8)
                .padding(.bottom, 12)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(spoken)
    }

    // MARK: Lock Screen

    @ViewBuilder private var circular: some View {
        let gauge = Gauge(value: min(max(progress, 0), 1)) {
            Image(systemName: "drop.fill")
        } currentValueLabel: {
            VStack(spacing: 0) {
                Image(systemName: "drop.fill").font(.system(size: 9, weight: .bold))
                DisplayText(number, size: 20)
            }
        }
        .gaugeStyle(.accessoryCircular)
        if entry.snap != nil {
            // The whole circle is the "+ glass" button.
            Button(intent: AddGlassIntent()) { gauge }
                .buttonStyle(.plain)
                .accessibilityLabel("\(spoken) Add a glass.")
        } else {
            gauge.accessibilityLabel(spoken)
        }
    }

    private var rectangular: some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    IconMarkView(height: 11)
                    LabelText(reached ? "Water · goal" : "Water", color: WS.vibrantGrey)
                }
                HStack(alignment: .lastTextBaseline, spacing: 3) {
                    DisplayText(number, size: WS.d32)
                    if let snap = entry.snap {
                        BodyText("/ \(snap.format(snap.goal))", color: WS.vibrantGrey)
                    }
                }
                Gauge(value: min(max(progress, 0), 1)) { EmptyView() }
                    .gaugeStyle(.accessoryLinearCapacity)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken)
            if let snap = entry.snap {
                Button(intent: AddGlassIntent()) {
                    Image(systemName: "plus.circle.fill").font(.title2)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add \(snap.format(snap.glass, preset: true))")
            }
        }
    }
}

/// The open bottle: neck, shoulders, body, a still water level with a slight
/// surface curve. Water blue in full colour, white elsewhere.
private struct BottleView: View {
    let level: Double
    let full: Bool
    /// Standing in the flood: its water goes white so it doesn't vanish.
    var onFlood = false

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let outline = BottleShape()
            ZStack {
                outline.fill(Color.white.opacity(0.06))
                WaterInBottle(level: level)
                    .fill(full && !onFlood ? WS.info.opacity(0.85) : Color.white.opacity(0.7))
                    .clipShape(outline)
                    .widgetAccentable()
                outline.stroke(Color.white.opacity(full ? 0.35 : 0.8), lineWidth: 1.5)
            }
            .frame(width: w, height: h)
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
        // The body starts below the neck and shoulders (26% of the height).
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
                    RoundedRectangle(cornerRadius: 1)
                        .fill(v <= 0 ? WS.track : (h == now ? Color.white : (full ? WS.info : Color.white.opacity(0.7))))
                        .frame(width: w, height: v <= 0 ? 3 : max(3, g.size.height * CGFloat(v / peak)))
                }
            }
            .frame(height: g.size.height, alignment: .bottom)
        }
        .accessibilityHidden(true)
    }
}

/// The last seven days, today last: a bar each against the goal, green
/// once the goal was met.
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
                        RoundedRectangle(cornerRadius: 2).fill(WS.track)
                        RoundedRectangle(cornerRadius: 2)
                            .fill(f >= 1 ? (full ? WS.green : Color.white) : (i == days.count - 1 ? Color.white : Color.white.opacity(0.55)))
                            .frame(height: max(2, g.size.height * CGFloat(f)))
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}
