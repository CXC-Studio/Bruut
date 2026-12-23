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

    /// The one display name (`HomeLiftName.shown`).
    static func name(_ lift: String) -> String { HomeLiftName.shown(lift) }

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

/// A badges page: the header and the title every pushed page has
/// (`BruutPageHeader`), then its cards.
struct ProgressDetailPage<Content: View>: View {
    let title: String
    let facts: String
    @ViewBuilder var content: () -> Content
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var m = BruutMetrics.phone
    @State private var titleShown = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                BruutPageTitle(title: title, facts: facts, size: m.title)
                content()
            }
            .padding(.horizontal, m.gutter)
            .padding(.top, BruutPageLayout.contentTop)
            .clearsNav(else: 32)
        }
        .scrollIndicators(.hidden)
        .onScrollGeometryChange(for: Bool.self) { g in
            g.contentOffset.y + g.contentInsets.top > BruutPageLayout.titleGone(small: m.small)
        } action: { _, shown in
            withAnimation(BruutSpring.pick(BruutSpring.fade, reduceMotion: reduceMotion)) { titleShown = shown }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            BruutPageHeader(title: title, titleShown: titleShown, gutter: m.gutter, back: { dismiss() }) { EmptyView() }
        }
        .buttonStyle(.plain)
        .foregroundStyle(BruutColor.text)
        .background(BruutColor.page.ignoresSafeArea())
        .onGeometryChange(for: CGFloat.self) { p in
            p.size.height + p.safeAreaInsets.top + p.safeAreaInsets.bottom
        } action: { m = BruutMetrics.pick(height: $0) }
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

/// A lift's name in a one-line row: written out where the line holds it,
/// the short form where it doesn't ("Seated Overhead Press", "Seated OHP"),
/// never cut in the middle. Takes the stored name or the shown one; the
/// font, colour and line limit are the caller's.
struct LiftNameText: View {
    let name: String
    @Environment(\.dynamicTypeSize) private var type

    init(_ name: String) { self.name = HomeLiftName.shown(name) }

    var body: some View {
        let brief = HomeLiftName.brief(name)
        // At the accessibility sizes the rows give a name more lines.
        if brief == name || type.isAccessibilitySize {
            Text(name)
        } else {
            ViewThatFits(in: .horizontal) {
                Text(name)
                // VoiceOver reads the whole name either way.
                Text(brief).accessibilityLabel(name)
            }
        }
    }
}
