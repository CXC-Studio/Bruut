import AppIntents
import SwiftUI
import WidgetKit

// Today's water on the Home Screen and the Lock Screen, with a "+ glass"
// button that logs the usual glass without opening the app
// (AddGlassIntent). The total is the app's WaterStore as it last wrote it,
// plus any glasses tapped here since.

private let coral = Color(red: 1.0, green: 0.42, blue: 0.29)
private let coralInk = Color(red: 0.12, green: 0.027, blue: 0.0)
private let muted = Color(white: 0.6)

private func display(_ size: CGFloat) -> Font {
    .system(size: size, weight: .heavy).width(.condensed).italic()
}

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
        .description("Today's water against your goal, and a glass in one tap.")
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular])
        .contentMarginsDisabled()
    }
}

private struct WaterWidgetView: View {
    @Environment(\.widgetFamily) private var family
    /// Tinted and clear Home Screens draw everything but accented parts in
    /// one colour, so the coral button's ink would vanish into its fill.
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: WaterWidgetEntry

    private var cal: Calendar { .autoupdatingCurrent }
    private var today: Double { entry.snap?.total(on: entry.date, calendar: cal) ?? 0 }
    private var progress: Double { entry.snap?.progress(on: entry.date, calendar: cal) ?? 0 }
    private var reached: Bool { entry.snap != nil && progress >= 1 }
    private var number: String { entry.snap?.number(today) ?? "–" }

    private var spoken: String {
        guard let snap = entry.snap else { return "Water. Open Bruut to set it up." }
        return "Water. \(snap.format(today)) of \(snap.format(snap.goal)) today."
    }

    var body: some View {
        switch family {
        case .accessoryCircular: circular
        case .accessoryRectangular: rectangular
        default: small
        }
    }

    // MARK: Home Screen

    /// 11 and 12: the band rises with the water, blue, then green once the
    /// goal is met, when the + glass button goes. The number sits on the
    /// band once it's tall enough, else on the card.
    private var small: some View {
        VStack(spacing: 0) {
            CardHeader(size: .small, line: false) {
                TagText(text: reached ? "Goal" : "Water", size: 14)
            }
            GeometryReader { g in
                let level = reached ? 1 : min(max(progress, 0), 1)
                let band = g.size.height * level
                let fullColor = renderingMode == .fullColor
                let onBand = band >= 74
                let ink: Color = onBand && fullColor ? (reached ? WidgetStyle.greenInk : WidgetStyle.infoInk) : .white
                ZStack(alignment: .bottomLeading) {
                    BandFill(color: reached ? WidgetStyle.green : WidgetStyle.info)
                        .frame(height: band)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    VStack(alignment: .leading, spacing: 3) {
                        DisplayText(number, size: 50, color: ink)
                        Text(goalLine)
                            .font(WidgetStyle.sub(12, .semibold))
                            .foregroundStyle(onBand ? ink : muted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .padding(.leading, WidgetStyle.gutterSmall)
                    .padding(.bottom, WidgetStyle.bandBottomSmall)
                    .padding(.trailing, 44)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(spoken)
                    Group {
                        if reached {
                            CheckGlyph(size: 26, color: ink)
                        } else {
                            SymbolGlyph(name: "drop.fill", size: 22, color: onBand ? ink : WidgetStyle.info)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(.trailing, 14)
                    .padding(.bottom, 16)
                    if let snap = entry.snap, !reached {
                        glassButton(snap)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                            .padding(.trailing, 12)
                            .padding(.top, 8)
                    }
                }
            }
        }
    }

    /// "of 100 oz", "of 100 oz · done", or what to do first.
    private var goalLine: String {
        guard let snap = entry.snap else { return "Open Bruut to set up" }
        return "of \(snap.format(snap.goal))" + (reached ? " · done" : "")
    }

    /// + glass: the one action, coral.
    private func glassButton(_ snap: WaterSnapshot) -> some View {
        Button(intent: AddGlassIntent()) {
            Text(snap.glassText.uppercased())
                .font(WidgetStyle.display(17, .heavy))
                .foregroundStyle(renderingMode == .fullColor ? coralInk : Color.white)
                .padding(.horizontal, 10)
                .frame(height: 30)
                .background {
                    if renderingMode == .fullColor {
                        RoundedRectangle(cornerRadius: 12, style: .continuous).fill(coral)
                    } else {
                        // An outline, so the text keeps a contrast.
                        RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.16))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white, lineWidth: 1.5))
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Add \(snap.format(snap.glass, preset: true))")
    }

    // MARK: Lock Screen

    @ViewBuilder private var circular: some View {
        let gauge = Gauge(value: min(max(progress, 0), 1)) {
            Image(systemName: "drop.fill")
        } currentValueLabel: {
            VStack(spacing: 0) {
                if entry.snap != nil { Image(systemName: "plus").font(.system(size: 9, weight: .bold)) }
                Text(number).monospacedDigit().minimumScaleFactor(0.5)
            }
        }
        .gaugeStyle(.accessoryCircularCapacity)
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
                Text(reached ? "Water · goal hit" : "Water").font(.caption.weight(.semibold))
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(number).font(display(22)).monospacedDigit()
                    if let snap = entry.snap {
                        Text("/ \(snap.format(snap.goal))").font(.caption2.weight(.semibold))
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
