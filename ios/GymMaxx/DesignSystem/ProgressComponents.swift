import SwiftUI

/// The edges no line of text may sit on at rest (shared rules §7 and the
/// home-indicator rule), in window points.
enum NavEdge {
    struct Edges {
        /// The nav's level top edge, or the solid key above it.
        let top: CGFloat
        /// The home indicator's top, on phones that have one.
        let indicator: CGFloat?
        /// Below this a line is off the screen.
        let bottom: CGFloat
    }

    static func current(nav: Bool = true, above: CGFloat = 0) -> Edges? {
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        guard let window = windows.first(where: { $0.isKeyWindow }) ?? windows.first else { return nil }
        let height = window.bounds.height
        let inset = window.safeAreaInsets.bottom
        let indicator: CGFloat? = inset > 8 ? height - 13 : nil
        guard nav else { return Edges(top: indicator ?? height, indicator: nil, bottom: indicator ?? height) }
        return Edges(top: height - inset - BottomNav.lift - BottomNav.height - above,
                     indicator: indicator, bottom: height - 8)
    }
}

enum ProgressInk {
    static let page = Color(red: 12/255, green: 12/255, blue: 13/255)
    static let card = Color(red: 16/255, green: 16/255, blue: 18/255)
    static let edge = Color(red: 46/255, green: 46/255, blue: 50/255)
    static let gold = Color(red: 201/255, green: 154/255, blue: 62/255)

    static func name(_ lift: String) -> String {
        lift == "Standing OHP" ? "Overhead Press" : lift
    }

    static func day(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }
}

extension View {
    func progressLine() -> some View {
        anchorPreference(key: HomeLineBounds.self, value: .bounds) { [$0] }
    }

    /// Inspect text anchors once, after the layout has settled (async data
    /// can still move lines in the first moments), and pick the rest within
    /// the gap's window. Lines and edges are both in window points: the nav's
    /// top (raised by `above` for a solid key over it) and the home indicator.
    /// Never move the content under a tap.
    func progressRest(_ offset: Binding<CGFloat?>, gap: CGFloat, above: CGFloat = 0) -> some View {
        overlayPreferenceValue(HomeLineBounds.self) { anchors in
            GeometryReader { proxy in
                let origin = proxy.frame(in: .global).origin
                let lines = offset.wrappedValue == nil
                    ? anchors.map { proxy[$0].offsetBy(dx: origin.x, dy: origin.y) } : []
                Color.clear.task(id: lines) {
                    guard !lines.isEmpty, offset.wrappedValue == nil else { return }
                    try? await Task.sleep(for: .milliseconds(450))
                    guard !Task.isCancelled, offset.wrappedValue == nil,
                          let edge = NavEdge.current(above: above) else { return }
                    offset.wrappedValue = HomeGlance.adjustment(lines: lines, top: edge.top,
                        indicator: edge.indicator, bottom: edge.bottom, gap: gap)
                }
            }.allowsHitTesting(false)
        }
    }


    func progressCard(gold: Bool = false, vertical: CGFloat = 16) -> some View {
        padding(.horizontal, 16)
            .padding(.vertical, vertical)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(ProgressInk.card, in: .rect(cornerRadius: 22))
            .overlay { RoundedRectangle(cornerRadius: 22).strokeBorder(gold ? ProgressInk.gold : ProgressInk.edge) }
    }

    func progressCaption() -> some View {
        font(.system(size: 12, weight: .medium)).foregroundStyle(Sprint.muted)
            .fixedSize(horizontal: false, vertical: true).progressLine()
    }

    func progressKey() -> some View {
        font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .frame(minWidth: 36, minHeight: 36)
            .background(Color.white.opacity(0.08), in: .capsule)
            .overlay { Capsule().strokeBorder(.white.opacity(0.2), lineWidth: 1) }
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(.rect)
    }
}

struct ProgressHeading: View {
    let text: String
    var detail: String = ""
    var opens = false
    var body: some View {
        HStack(spacing: 6) {
            Text(text)
            Spacer(minLength: 0)
            if !detail.isEmpty { Text(detail) }
            if opens { Image(systemName: "chevron.right").accessibilityHidden(true) }
        }
        .font(.system(size: 11, weight: .bold))
        .textCase(.uppercase)
        .tracking(0.85)
        .foregroundStyle(Sprint.muted)
        .progressLine()
        .accessibilityAddTraits(.isHeader)
    }
}

struct ProgressFigure: View {
    let lift: String
    var record = false
    var body: some View {
        LiftThumb(name: lift, glyph: ExerciseLibrary.named(lift)?.glyph ?? .barbell, size: 40)
            .overlay(alignment: .topTrailing) {
                if record {
                    Circle().fill(ProgressInk.gold).frame(width: 12, height: 12)
                        .overlay { Circle().stroke(ProgressInk.card, lineWidth: 2) }
                        .offset(x: 3, y: -3)
                }
            }
            .accessibilityHidden(true)
    }
}

/// The buttons stay put. Measure the large title itself to avoid a fixed
/// collapse threshold when it wraps or the user changes the type size.
struct ProgressDetailPage<Content: View>: View {
    let title: String
    let eyebrow: String
    let facts: String
    var action: AnyView?
    var besideTitle: AnyView?
    @ViewBuilder var content: () -> Content
    @Environment(\.dismiss) private var dismiss
    @State private var rest: CGFloat?
    @State private var scrolled = false
    @State private var collapsed = false

    var body: some View {
        GeometryReader { frame in
            VStack(spacing: 0) {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.left").progressKey()
                    }
                    .accessibilityLabel("Back").accessibilityIdentifier("back")
                    Spacer()
                    action
                }
                .overlay {
                    if collapsed {
                        Text(title).font(.system(size: 17, weight: .semibold))
                            .lineLimit(1).padding(.horizontal, 82)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, frame.safeAreaInsets.top > 24 ? 12 : 4)
                .frame(height: frame.safeAreaInsets.top > 24 ? 61 : 53)
                .overlay(alignment: .bottom) {
                    if scrolled { Rectangle().fill(.white.opacity(0.08)).frame(height: 1) }
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        VStack(alignment: .leading, spacing: 5) {
                            ProgressHeading(text: eyebrow)
                            HStack(spacing: 0) {
                                Text(title).font(TileType.number(28)).tracking(-1.2)
                                    .accessibilityAddTraits(.isHeader)
                                    .onGeometryChange(for: Bool.self) { proxy in
                                        proxy.frame(in: .scrollView).maxY <= 0
                                    } action: { collapsed = $0 }
                                Spacer(minLength: 4)
                                besideTitle
                            }
                            if !facts.isEmpty {
                                Text(facts).font(.system(size: 15, weight: .medium))
                                    .foregroundStyle(Sprint.muted)
                            }
                        }
                        .padding(.top, 6 + (rest ?? 0) / 2)
                        .padding(.bottom, (rest ?? 0) / 2)
                        content()
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 32)
                }
                .progressRest($rest, gap: 16)
                .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 0 } action: { _, b in scrolled = b }
                .scrollIndicators(.hidden)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.white)
            .background(ProgressInk.page.ignoresSafeArea())
        }
        .accessibilityElement(children: .contain)
        .aheadPage()
    }
}

struct ProgressHeatmap: View {
    let log: TrainingCalendar
    let gold: Set<Date>
    var highlight: Date?
    var body: some View {
        let starts = log.weekStarts(14)
        HStack(spacing: 3) {
            ForEach(starts, id: \.self) { monday in
                VStack(spacing: 3) {
                    ForEach(0..<7, id: \.self) { offset in
                        let day = log.add(.day, offset, to: monday)
                        let inMonth = highlight.map { log.month(day) == log.month($0) } ?? true
                        RoundedRectangle(cornerRadius: 3)
                            .fill(gold.contains(day) ? ProgressInk.gold : log.days.contains(day) ? Sprint.green : Color.white.opacity(day > log.today ? 0.035 : 0.09))
                            .aspectRatio(1, contentMode: .fit)
                            .opacity(inMonth ? 1 : 0.5)
                            .overlay {
                                if day == log.today {
                                    RoundedRectangle(cornerRadius: 3).strokeBorder(.white, lineWidth: 1.5)
                                }
                            }
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Last 14 weeks, \(log.days.filter { $0 >= (starts.first ?? log.week) }.count) days trained")
    }
}
