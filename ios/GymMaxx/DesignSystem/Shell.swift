import SwiftUI

// The app's shell (design/bruut-ahead/DESIGN.md, "Bottom nav" and "Look"):
// the four tabs, the floating nav with the red pill on the current one,
// the one-line day header with the avatar, and the day's wash behind
// Home, Train and Progress.

// MARK: - Tabs

/// The four tabs, in the nav's order. Profile isn't one: it opens from the
/// avatar (`ProfilePresenter`).
enum AppTab: String, Hashable, CaseIterable, Identifiable {
    case home, train, progress, health

    var id: Self { self }

    var title: String {
        switch self {
        case .home: "Home"
        case .train: "Train"
        case .progress: "Progress"
        case .health: "Health"
        }
    }

    var symbol: String {
        switch self {
        case .home: "house.fill"
        case .train: "dumbbell.fill"
        case .progress: "chart.bar.fill"
        case .health: "heart.fill"
        }
    }
}

// MARK: - Bottom nav

/// Build 29: the floating nav steps aside while a number pad is up, as it
/// does for the keyboard. Every `SetPad` counts itself in and out.
@Observable
final class PadPresence {
    static let shared = PadPresence()
    /// Number pads on screen now.
    var count = 0
    var up: Bool { count > 0 }

    func shown() { count += 1 }
    func hidden() { count = max(0, count - 1) }
}

/// Build 28 then 29: Train's today card says when its Resume key is on
/// screen, with the rest time in it. The workout bar stays away while it
/// is (polish point 5), so two timers never show at once.
@Observable
final class TrainResumeShown {
    static let shared = TrainResumeShown()
    var visible = false
}

/// The pages on screen whose own key is docked over the nav (`docksKey`).
/// They have a solid foot already, so the nav's fade steps away there
/// instead of dimming the key.
@Observable
final class DockedKeys {
    static let shared = DockedKeys()
    private var pages: Set<UUID> = []
    var up: Bool { !pages.isEmpty }

    func set(_ page: UUID, docked: Bool) {
        if docked {
            if !pages.contains(page) { pages.insert(page) }
        } else if pages.contains(page) {
            pages.remove(page)
        }
    }
}

/// Counts a page's docked foot in while the page and its tab are showing.
struct DocksKey: ViewModifier {
    @Environment(\.tabShown) private var tabShown
    @State private var id = UUID()
    @State private var here = false

    func body(content: Content) -> some View {
        content
            .onAppear {
                here = true
                DockedKeys.shared.set(id, docked: tabShown)
            }
            .onDisappear {
                here = false
                DockedKeys.shared.set(id, docked: false)
            }
            .onChange(of: tabShown) { _, shown in DockedKeys.shared.set(id, docked: here && shown) }
    }
}

extension View {
    /// On what a page docks at its foot above the nav, over the page's own
    /// solid background: the nav's fade isn't drawn over it.
    func docksKey() -> some View { modifier(DocksKey()) }
}

/// The fade under the floating nav (build 29): the page dims into the
/// black over the last few points above the pill, so a line passing under
/// the glass fades instead of being cut. Drawn under the nav, never over
/// it, and never in the way of a tap.
struct NavEdgeFade: View {
    /// How far above the pill's top the fade starts. Home's last line ends
    /// above this on every iPhone, so its numbers are never dimmed.
    static let reach: CGFloat = 18
    /// How far it runs on below the nav's foot (over the home indicator).
    static let below: CGFloat = 44
    /// Where the fade is solid, measured down from the pill's top: words
    /// resting lower than this don't show at all.
    static let solid: CGFloat = 26
    /// The whole fade, and where a depth under the pill's top is in it.
    static var height: CGFloat { BottomNav.height + BottomNav.lift + reach + below }
    static func stop(_ depth: CGFloat) -> CGFloat { (reach + depth) / height }

    var body: some View {
        // Solid before the pill's middle, so no words show on either side
        // of it.
        LinearGradient(stops: [.init(color: BruutColor.page.opacity(0), location: 0),
                               .init(color: BruutColor.page.opacity(0.80), location: Self.stop(1.5)),
                               .init(color: BruutColor.page, location: Self.stop(Self.solid)),
                               .init(color: BruutColor.page, location: 1)],
                       startPoint: .top, endPoint: .bottom)
            .frame(height: Self.height)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Keeps a section's head from resting half behind the nav when its page
/// is at the top.
nonisolated enum NavFold {
    /// The extra space over a head that would rest from `top` for `height`
    /// points, in the page's own points: nothing when all of it is above
    /// the pill (`navTop`) or so low that the nav's fade hides it, else
    /// enough to take it down to where the fade does (`solid`).
    static func extra(top: CGFloat, height: CGFloat, navTop: CGFloat, solid: CGFloat) -> CGFloat {
        guard navTop > 0, top + height > navTop, top < navTop + solid else { return 0 }
        return navTop + solid - top
    }
}

/// How many times each tab was asked to show its top (`RootView`): a tab's
/// root scroll view goes to its top when its count changes (`tabTop`).
nonisolated struct TabTops: Equatable, Sendable {
    var home = 0
    var train = 0
    var progress = 0
    var health = 0
    /// The current tab tapped again scrolls up; another tab opened is
    /// already at its top.
    var animated = true
}

extension EnvironmentValues {
    @Entry var tabTops = TabTops()
    /// Inside the tabs' stacks: the room the floating nav (and the workout
    /// bar) takes at the foot of a pushed page, plus the gap above it. The
    /// nav floats over the stacks, outside their safe area, so a page's
    /// docked key and its last line keep this much clear. 0 elsewhere (the
    /// logger, Done and sheets presented from the root).
    @Entry var navRoom: CGFloat = 0
    /// Build 29: this tab is the one showing. A tab's stack stays alive
    /// behind the others, so a page reads this to know it was left.
    @Entry var tabShown = true
}

/// The foot of everything that scrolls under the nav: the last line can be
/// scrolled clear of the pill (and the workout bar), with the gap above it
/// (`BottomNav.room`). The nav's own safe area doesn't reach the scroll
/// views inside the tabs' stacks, so every page there ends with this.
struct NavClearance: ViewModifier {
    @Environment(\.navRoom) private var navRoom
    /// The foot where no nav floats: a sheet, or the keyboard up.
    let rest: CGFloat

    func body(content: Content) -> some View {
        content.padding(.bottom, Self.foot(navRoom: navRoom, rest: rest))
    }

    nonisolated static func foot(navRoom: CGFloat, rest: CGFloat) -> CGFloat {
        navRoom > 0 ? navRoom : rest
    }
}

extension View {
    /// On a page's scroll content, or on what docks at its foot: it ends
    /// clear of the floating nav, or `rest` from the edge with no nav.
    func clearsNav(else rest: CGFloat = 24) -> some View { modifier(NavClearance(rest: rest)) }
}

/// Scrolls a tab's root to its top when the tab bar asks: the tab opened
/// from another, or tapped again at its root.
struct TabTopScroll: ViewModifier {
    let tab: AppTab
    @Environment(\.tabTops) private var tops
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    // No edge at first: a page keeps its own opening anchor.
    @State private var position = ScrollPosition(idType: Never.self)

    private var count: Int {
        switch tab {
        case .home: tops.home
        case .train: tops.train
        case .progress: tops.progress
        case .health: tops.health
        }
    }

    func body(content: Content) -> some View {
        content
            .scrollPosition($position)
            .onChange(of: count) { _, _ in
                if tops.animated {
                    withAnimation(BruutSpring.pick(BruutSpring.page, reduceMotion: reduceMotion)) {
                        position.scrollTo(edge: .top)
                    }
                } else {
                    var t = Transaction()
                    t.disablesAnimations = true
                    withTransaction(t) { position.scrollTo(edge: .top) }
                }
            }
    }
}

extension View {
    /// On a tab's root scroll view: it goes to its top when the tab bar asks.
    func tabTop(_ tab: AppTab) -> some View { modifier(TabTopScroll(tab: tab)) }
}

/// The floating Liquid Glass pill (nav-31, GLASS11): 58 tall, fully
/// rounded, the system's glass tinted dark (#1C1C20 at 46%). The current tab
/// is a solid brand red pill (112 × 44, never tinted glass) with a black icon
/// and its name; the others are icons only in white 90%, 52 × 44. The two
/// widths are fixed, so the bar is the same size on every tab. The pill
/// slides between tabs. Reduce Transparency is the glass's own.
struct BottomNav: View {
    /// The pill's height, and the space under it above the home indicator.
    static let height: CGFloat = 58
    static let lift: CGFloat = Space.g1
    /// The current tab's cell ("Progress", the longest name, with room
    /// each side) and the others'.
    static let wideCell: CGFloat = 112
    static let cell: CGFloat = 52
    /// The workout bar over the nav while a workout is under way, and the
    /// gap between them.
    static let accessory: CGFloat = 50
    static let accessoryGap: CGFloat = Space.g2
    /// The rest pill in the nav's own row, and its gap to the tabs. On a
    /// 375 wide iPhone the two together run from margin to margin.
    static func pill(small: Bool) -> CGFloat { small ? 50 : 58 }
    static func pillGap(small: Bool) -> CGFloat { small ? 5 : 10 }

    /// What floats over the bottom safe area: the nav, and the workout bar
    /// when one is under way.
    static func floating(workout: Bool) -> CGFloat {
        height + lift + (workout ? accessory + accessoryGap : 0)
    }

    /// What a page under the nav leaves free at its foot (`navRoom`): all
    /// that floats there, and the gap its last line keeps above it.
    static func room(workout: Bool) -> CGFloat { floating(workout: workout) + HomeLook.navGap }

    @Binding var selection: AppTab
    /// The current tab tapped again: its stack goes back to the root, or
    /// at the root, the page goes to its top.
    var reselect: (AppTab) -> Void = { _ in }
    /// Another tab tapped: it opens at its root and its top.
    var switched: (AppTab) -> Void = { _ in }
    @Namespace private var pill
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// White 90%: a tab that isn't current.
    static let idle = Color.white.opacity(0.9)
    /// The frosted fill the logger's and Done's own floating pills keep.
    static let fill = Color(red: 0.106, green: 0.106, blue: 0.114).opacity(0.82)
    static let glassInk = Color(red: 28 / 255, green: 28 / 255, blue: 32 / 255)
    /// The glass's tint. The mockups' 46% sits on a 12 pt CSS blur; the
    /// system glass blurs less and lifts colour from what passes under it,
    /// so the tint is denser here to keep the page behind it from glowing
    /// (green calendar, red wash) without adding any backing. The workout
    /// bar wears the same.
    static let tint = glassInk.opacity(0.82)

    var body: some View {
        HStack(spacing: 2) {
            ForEach(AppTab.allCases) { tab in
                button(tab)
            }
        }
        .padding(7)
        .frame(height: Self.height)
        .glassEffect(.regular.tint(Self.tint), in: .capsule)
        .shadow(color: .black.opacity(0.45), radius: 6, y: 2)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tabs")
        .accessibilityIdentifier("bottomNav")
    }

    private func button(_ tab: AppTab) -> some View {
        let on = tab == selection
        return Button {
            guard tab != selection else { reselect(tab); return }
            Feel.selection()
            switched(tab)
            withAnimation(BruutSpring.pick(BruutSpring.seat, reduceMotion: reduceMotion)) { selection = tab }
        } label: {
            HStack(spacing: 7) {
                NavGlyph(tab: tab, ink: on ? Sprint.onRed : Self.idle)
                if on {
                    Text(tab.title)
                        .font(.system(size: 14, weight: .bold))
                        .lineLimit(1)
                        .fixedSize()
                        .transition(.opacity)
                }
            }
            .foregroundStyle(on ? Sprint.onRed : Self.idle)
            .frame(width: on ? Self.wideCell : Self.cell, height: 44)
            .background {
                if on {
                    Capsule()
                        .fill(Sprint.red)
                        .matchedGeometryEffect(id: "pill", in: pill)
                }
            }
            .contentShape(.capsule)
        }
        .buttonStyle(BruutPressStyle(scale: 0.92))
        // The bar keeps its size at the large text sizes: a long press
        // shows the tab's name big instead.
        .accessibilityShowsLargeContentViewer { Label(tab.title, systemImage: tab.symbol) }
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("tab.\(tab.title)")
    }
}

/// The nav's four icons as drawn in the mockups (nav-glass kit.js `IC`):
/// a house, a horizontal barbell, rising bars, a heart with a pulse cut out.
struct NavGlyph: View {
    let tab: AppTab
    let ink: Color

    var body: some View {
        switch tab {
        case .home:
            Image(systemName: tab.symbol)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(ink)
                .frame(width: 22, height: 20)
        case .train:
            Canvas { c, size in
                // 22 × 14 grid: plates 4 × 8 at each end, bar 14 × 3.
                let s = min(size.width / 22, size.height / 14)
                let ox = (size.width - 22 * s) / 2, oy = (size.height - 14 * s) / 2
                func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ k: CGFloat) -> Path {
                    Path(roundedRect: CGRect(x: ox + x * s, y: oy + y * s, width: w * s, height: h * s), cornerRadius: k * s)
                }
                c.fill(r(0, 3, 4, 8, 1.5), with: .color(ink))
                c.fill(r(18, 3, 4, 8, 1.5), with: .color(ink))
                c.fill(r(4, 5.5, 14, 3, 0), with: .color(ink))
            }
            .frame(width: 25, height: 16)
        case .progress:
            Canvas { c, size in
                // 18 × 16 grid: three bars rising left to right.
                let s = min(size.width / 18, size.height / 16)
                let ox = (size.width - 18 * s) / 2, oy = (size.height - 16 * s) / 2
                for (x, y, h) in [(CGFloat(1), CGFloat(8), CGFloat(7)), (7, 4, 11), (13, 1, 14)] {
                    c.fill(Path(roundedRect: CGRect(x: ox + x * s, y: oy + y * s, width: 4 * s, height: h * s),
                                cornerRadius: 1.5 * s), with: .color(ink))
                }
            }
            .frame(width: 20, height: 18)
        case .health:
            Canvas { c, size in
                // 19 × 17 grid: the heart, then the pulse cut out of it.
                let s = min(size.width / 19, size.height / 17)
                let ox = (size.width - 19 * s) / 2, oy = (size.height - 17 * s) / 2
                func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + x * s, y: oy + y * s) }
                var heart = Path()
                heart.move(to: p(9.5, 16.2))
                heart.addCurve(to: p(1, 5.3), control1: p(9.5, 16.2), control2: p(1, 11.1))
                heart.addArc(center: p(5.3, 5.3), radius: 4.3 * s, startAngle: .degrees(180), endAngle: .degrees(-23), clockwise: false)
                heart.addArc(center: p(13.7, 5.3), radius: 4.3 * s, startAngle: .degrees(203), endAngle: .degrees(0), clockwise: false)
                heart.addCurve(to: p(9.5, 16.2), control1: p(18, 11.1), control2: p(9.5, 16.2))
                heart.closeSubpath()
                c.fill(heart, with: .color(ink))
                var pulse = Path()
                pulse.move(to: p(3.2, 8.6))
                for (x, y) in [(CGFloat(6.8), CGFloat(8.6)), (8.2, 6.2), (10.4, 10.8), (12, 8.6), (15.8, 8.6)] { pulse.addLine(to: p(x, y)) }
                c.blendMode = .destinationOut
                c.stroke(pulse, with: .color(.black), style: StrokeStyle(lineWidth: 1.5 * s, lineCap: .round, lineJoin: .round))
            }
            .frame(width: 21, height: 19)
            .compositingGroup()
        }
    }
}

// MARK: - The day header

/// A tab root's header: one line, "Fri, Dec 4 · Train", white 86%, and the
/// avatar that opens Profile on the right. No big title: the hero under it
/// says what the screen is.
struct DayHeader: View {
    let title: String
    /// The day it says: today, or the screenshot walk's moment.
    var date: Date = .now

    var body: some View {
        HStack(spacing: Space.g3) {
            Text("\(Day.header(date)) · \(title)")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.white.opacity(0.86))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("dayHeader")
            Spacer(minLength: Space.g2)
            ProfileButton(size: 36)
        }
        .frame(minHeight: 44)
    }
}

// MARK: - The small green mark

/// The small green mark beside a state word on the wash ("on target",
/// "ready"): an emerald disc with a dark tick. The word itself stays white
/// (DESIGN.md, "Look"). A mark, never a slab: keep it small.
struct GreenTick: View {
    var size: CGFloat = 16

    var body: some View {
        Image(systemName: "checkmark")
            .font(.system(size: size * 0.55, weight: .heavy))
            .foregroundStyle(BoardPalette.greenInk)
            .frame(width: size, height: size)
            .background(Sprint.green, in: .circle)
            .accessibilityHidden(true)
    }
}

// MARK: - The day's wash

/// The rest-day preview is available to the screenshot walk only.
enum DayKind {
    static var isRest: Bool {
        #if DEBUG
        return Motion.uiTesting && ProcessInfo.processInfo.arguments.contains("-restDay")
        #else
        return false
        #endif
    }

    /// The wash's top colour: brand red on a training day, violet on a rest day.
    static func top(rest: Bool) -> Color { rest ? Sprint.violet : Sprint.red }
}

/// The wash from the top of a tab root: about 580 pt of red on a training
/// day (violet on a rest day), eased smoothly to nothing, with no hard line.
struct DayWash: View {
    var rest: Bool
    var height: CGFloat = 580

    private static let red: [Gradient.Stop] = [
        .init(color: Sprint.red, location: 0),
        .init(color: Color(red: 0.839, green: 0.106, blue: 0.047), location: 0.18),   // #D61B0C
        .init(color: Color(red: 0.573, green: 0.051, blue: 0.031), location: 0.40),   // #920D08
        .init(color: Color(red: 0.251, green: 0.027, blue: 0.027), location: 0.66),   // #400707
        .init(color: Color(red: 0.251, green: 0.027, blue: 0.027).opacity(0.35), location: 0.84),
        .init(color: .clear, location: 1),
    ]

    private static let violet: [Gradient.Stop] = [
        .init(color: Sprint.violet, location: 0),
        .init(color: Color(red: 0.220, green: 0.153, blue: 0.800), location: 0.18),
        .init(color: Color(red: 0.137, green: 0.090, blue: 0.502), location: 0.40),
        .init(color: Color(red: 0.063, green: 0.043, blue: 0.220), location: 0.66),
        .init(color: Color(red: 0.063, green: 0.043, blue: 0.220).opacity(0.35), location: 0.84),
        .init(color: .clear, location: 1),
    ]

    var body: some View {
        LinearGradient(stops: rest ? Self.violet : Self.red, startPoint: .top, endPoint: .bottom)
            .frame(height: height)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

extension View {
    /// The day's wash behind a tab root. Put it before `.bruutBackground()`,
    /// so it sits over the black. It stays still while content scrolls.
    func dayWash(rest: Bool) -> some View {
        background { DayWash(rest: rest) }
    }

    /// Scroll behind solid page black right up to the status boundary.
    func statusFade(_ color: Color = HomeOpen.page) -> some View {
        overlay {
            GeometryReader { g in
                color.frame(height: g.safeAreaInsets.top)
                    .ignoresSafeArea(edges: .top)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    func statusFade(wash rest: Bool, height: CGFloat = 580) -> some View {
        statusFade(HomeOpen.page)
    }
}

struct BruutTabHeader: View {
    let title: String
    var date: Date = .now
    var home = false
    var streak = 0
    var trained = false
    @Environment(\.verticalSizeClass) private var verticalSize
    @Environment(\.dynamicTypeSize) private var type
    @State private var compact = false

    var body: some View {
        VStack(spacing: 5) {
            HStack {
                HomeBMark()
                Spacer()
                ProfileButton(size: 36).splashArrival(home ? .avatar : nil)
            }
            .frame(minHeight: 44)
            if !title.isEmpty {
                let layout = type.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                    : AnyLayout(HStackLayout(spacing: 8))
                layout {
                    Text(title)
                        .lineLimit(type.isAccessibilitySize ? nil : 1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier(home ? "homeGreeting" : "dayHeader")
                    if streak > 0 {
                        HStack(spacing: 6) {
                            if trained {
                                Image(systemName: "checkmark").font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(HomeOpen.green)
                                    .accessibilityLabel("Trained this week")
                            }
                            Text("\(streak)-week streak").foregroundStyle(trained ? Color.white : HomeOpen.grey)
                        }.fixedSize(horizontal: !type.isAccessibilitySize, vertical: false)
                    } else {
                        Text(HomeDate.line(date)).foregroundStyle(HomeOpen.grey)
                            .accessibilityIdentifier("homeDate")
                    }
                }
                .font(HomeType.font(15, .medium, type))
                .foregroundStyle(.white)
                .frame(minHeight: 20)
                .splashArrival(home ? .greeting : nil)
            }
        }
        .padding(.top, compact || verticalSize == .compact ? 4 : 12)
        .onGeometryChange(for: Bool.self) { proxy in
            proxy.size.width <= 343
        } action: { compact = $0 }
    }
}
