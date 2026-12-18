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

/// The Progress pages' colours: the Bruut set (BruutTokens), so pages
/// built on the older names match the tabs.
enum ProgressInk {
    static var page: Color { BruutColor.page }
    static var card: Color { BruutColor.surface }
    /// Build 29: cards have no outline (L1).
    static var edge: Color { .clear }
    /// Records only.
    static var gold: Color { BruutColor.gold }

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


    /// A card: Home's tile surface. `gold` is kept for callers and no
    /// longer rings the card: gold marks the record itself, never a box.
    func progressCard(gold: Bool = false, vertical: CGFloat = 16) -> some View {
        padding(.horizontal, 16)
            .padding(.vertical, vertical)
            .frame(maxWidth: .infinity, alignment: .leading)
            .bruutSurface()
    }

    func progressCaption() -> some View {
        modifier(ProgressCaptionStyle())
    }

    func progressKey() -> some View {
        modifier(ProgressKeyStyle())
    }
}

/// A quiet line: 13 medium in grey.
private struct ProgressCaptionStyle: ViewModifier {
    @Environment(\.dynamicTypeSize) private var type

    func body(content: Content) -> some View {
        content
            .font(BruutFont.text(13, .medium, type))
            .foregroundStyle(BruutColor.grey1)
            .fixedSize(horizontal: false, vertical: true)
            .progressLine()
    }
}

/// A round key on the raised fill (the page's back and share keys).
private struct ProgressKeyStyle: ViewModifier {
    @Environment(\.dynamicTypeSize) private var type

    func body(content: Content) -> some View {
        content
            .font(BruutFont.text(15, .semibold, type))
            .foregroundStyle(BruutColor.text)
            .padding(.horizontal, 10)
            .frame(minWidth: 40, minHeight: 40)
            .background(BruutColor.raised, in: .capsule)
            .overlay { Capsule().strokeBorder(BruutColor.rim2, lineWidth: 1) }
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(.rect)
    }
}

/// A card's caps label, a quiet note on the right, and the chevron when
/// the card opens a page (Home's tile label).
struct ProgressHeading: View {
    let text: String
    var detail: String = ""
    var opens = false
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        HStack(spacing: 8) {
            BruutEyebrow(text: text)
            Spacer(minLength: 0)
            if !detail.isEmpty {
                Text(detail)
                    .font(BruutFont.text(11, .semibold, type))
                    .foregroundStyle(BruutColor.grey2)
                    .monospacedDigit()
                    .lineLimit(1)
            }
            if opens { BruutGlyphView(glyph: .chevron, size: 9, color: BruutColor.grey3).accessibilityHidden(true) }
        }
        .frame(minHeight: 16)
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
    @Environment(\.dynamicTypeSize) private var type
    @State private var rest: CGFloat?
    @State private var scrolled = false
    @State private var collapsed = false

    var body: some View {
        GeometryReader { frame in
            VStack(spacing: 0) {
                HStack {
                    PrgBackKey { dismiss() }
                    Spacer()
                    action
                }
                .overlay {
                    if collapsed {
                        Text(title).font(BruutFont.text(17, .semibold, type))
                            .foregroundStyle(BruutColor.text)
                            .lineLimit(1).padding(.horizontal, 82)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, frame.safeAreaInsets.top > 24 ? 8 : 4)
                .frame(height: frame.safeAreaInsets.top > 24 ? 61 : 53)
                .overlay(alignment: .bottom) {
                    if scrolled { BruutColor.hair.frame(height: 1) }
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        VStack(alignment: .leading, spacing: 4) {
                            if !eyebrow.isEmpty { ProgressHeading(text: eyebrow) }
                            HStack(spacing: 0) {
                                Text(title).font(BruutFont.wide(28, type)).tracking(-1.1)
                                    .foregroundStyle(BruutColor.text)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .accessibilityAddTraits(.isHeader)
                                    .onGeometryChange(for: Bool.self) { proxy in
                                        proxy.frame(in: .scrollView).maxY <= 0
                                    } action: { collapsed = $0 }
                                Spacer(minLength: 4)
                                besideTitle
                            }
                            if !facts.isEmpty {
                                Text(facts).font(BruutFont.text(15, .medium, type))
                                    .foregroundStyle(BruutColor.grey1)
                                    .monospacedDigit()
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(.top, 6 + (rest ?? 0) / 2)
                        .padding(.bottom, (rest ?? 0) / 2)
                        content()
                    }
                    .padding(.horizontal, BruutMetrics.pick(height: frame.size.height + frame.safeAreaInsets.top + frame.safeAreaInsets.bottom).gutter)
                    .clearsNav(else: 32)
                }
                .progressRest($rest, gap: 16)
                .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 0 } action: { _, b in scrolled = b }
                .scrollIndicators(.hidden)
            }
            .buttonStyle(.plain)
            .foregroundStyle(BruutColor.text)
            .background(BruutColor.page.ignoresSafeArea())
        }
        .accessibilityElement(children: .contain)
        .aheadPage()
        .background(BruutColor.page.ignoresSafeArea())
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
                            .fill(gold.contains(day) ? BruutColor.gold : log.days.contains(day) ? BruutColor.green : (day > log.today ? BruutColor.raised : BruutColor.track))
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
