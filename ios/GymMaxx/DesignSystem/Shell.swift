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

    /// One filled symbol family, the same optical weight. Health draws its
    /// own heart with the pulse cut out (`HeartPulseIcon`).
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

/// The floating Liquid Glass pill (nav-30, GLASS11): 58 tall, fully
/// rounded, the system's glass tinted dark (#1C1C20 at 46%). The current tab
/// is a solid brand red pill (44 tall, never tinted glass) with a black icon
/// and its name; the others are icons only in white 90%, 50 × 44. The pill
/// slides between tabs. Reduce Transparency is the glass's own.
struct BottomNav: View {
    /// The pill's height, and the space under it above the home indicator.
    static let height: CGFloat = 58
    static let lift: CGFloat = Space.g1
    /// The workout bar over the nav while a workout is under way, and the
    /// gap between them.
    static let accessory: CGFloat = 50
    static let accessoryGap: CGFloat = Space.g2

    /// What floats over the bottom safe area: the nav, and the workout bar
    /// when one is under way.
    static func floating(workout: Bool) -> CGFloat {
        height + lift + (workout ? accessory + accessoryGap : 0)
    }

    @Binding var selection: AppTab
    /// The current tab tapped again: its stack goes back to the root.
    var reselect: (AppTab) -> Void = { _ in }
    @Namespace private var pill
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// White 90%: a tab that isn't current.
    static let idle = Color.white.opacity(0.9)
    /// The frosted fill the logger's and Done's own floating pills keep.
    static let fill = Color(red: 0.106, green: 0.106, blue: 0.114).opacity(0.82)
    /// #1C1C20: the glass's tint, solid. Health's idle heart cuts its pulse
    /// in it.
    static let glassInk = Color(red: 28 / 255, green: 28 / 255, blue: 32 / 255)
    /// The glass's tint: #1C1C20 at 46%. The workout bar wears the same.
    static let tint = glassInk.opacity(0.46)

    var body: some View {
        HStack(spacing: 2) {
            ForEach(AppTab.allCases) { tab in
                button(tab)
            }
        }
        .padding(7)
        .frame(height: Self.height)
        .glassEffect(.regular.tint(Self.tint), in: .capsule)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tabs")
        .accessibilityIdentifier("bottomNav")
    }

    private func button(_ tab: AppTab) -> some View {
        let on = tab == selection
        return Button {
            guard tab != selection else { reselect(tab); return }
            Feel.selection()
            Motion.perform(Motion.snap, reduceMotion: reduceMotion) { selection = tab }
        } label: {
            HStack(spacing: 7) {
                icon(tab, on: on)
                if on {
                    Text(tab.title)
                        .font(.system(size: 14, weight: .bold))
                        .lineLimit(1)
                        .fixedSize()
                        .transition(.opacity)
                }
            }
            .foregroundStyle(on ? Sprint.onRed : Self.idle)
            .padding(.horizontal, on ? 16 : 0)
            .frame(minWidth: 50, minHeight: 44)
            .background {
                if on {
                    Capsule()
                        .fill(Sprint.red)
                        .matchedGeometryEffect(id: "pill", in: pill)
                }
            }
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("tab.\(tab.title)")
    }

    @ViewBuilder private func icon(_ tab: AppTab, on: Bool) -> some View {
        if tab == .health {
            HeartPulseIcon(cut: on ? Sprint.red : Self.glassInk)
                .frame(width: 20, height: 18)
        } else {
            Image(systemName: tab.symbol)
                .font(.system(size: 17, weight: .bold))
                .frame(height: 20)
        }
    }
}

/// The Health tab's heart with a pulse line cut through it. The line is
/// drawn in `cut`, the colour behind the heart, so it reads as a cut-out:
/// the pill's red when current.
struct HeartPulseIcon: View {
    var cut: Color

    var body: some View {
        Image(systemName: "heart.fill")
            .resizable()
            .scaledToFit()
            .overlay {
                PulseLine()
                    .stroke(cut, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .padding(.horizontal, 1)
            }
            .accessibilityHidden(true)
    }
}

/// A short heartbeat across the middle of a box.
nonisolated struct PulseLine: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let y = rect.midY - rect.height * 0.04
        p.move(to: CGPoint(x: rect.minX, y: y))
        p.addLine(to: CGPoint(x: rect.minX + rect.width * 0.30, y: y))
        p.addLine(to: CGPoint(x: rect.minX + rect.width * 0.40, y: y - rect.height * 0.24))
        p.addLine(to: CGPoint(x: rect.minX + rect.width * 0.52, y: y + rect.height * 0.22))
        p.addLine(to: CGPoint(x: rect.minX + rect.width * 0.62, y: y))
        p.addLine(to: CGPoint(x: rect.maxX, y: y))
        return p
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

/// What today is for the wash: a rest day when readiness says Back off
/// (or the screenshot walk asks for one), a training day otherwise.
enum DayKind {
    static var isRest: Bool {
        if Motion.uiTesting, ProcessInfo.processInfo.arguments.contains("-restDay") { return true }
        return Recovery.shared.today?.band == .backOff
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

    /// Fades content out under the status bar into black: for a page with
    /// no wash.
    func statusFade(_ color: Color = Sprint.bg) -> some View {
        overlay { StatusFade { color } }
    }

    /// Fades content out under the status bar into the day's wash: for a
    /// washed page (`dayWash`). It draws the wash itself, the same colours
    /// at the same place, so content goes into exactly what's behind it.
    func statusFade(wash rest: Bool, height: CGFloat = 580) -> some View {
        overlay { StatusFade { DayWash(rest: rest, height: height) } }
    }
}

/// What goes over content under the status bar: the page's own background,
/// solid over the top of the status bar and gone by its bottom edge, so
/// content scrolls up into it and nothing below the status bar is tinted.
///
/// It used to be one flat colour (the wash's top red) reaching 10 pt below
/// the status bar and still 85% strong half way down. The wash under it
/// darkens from that red, so the band read as a red smear over the cards
/// and their words just under the status bar (owner, 9 Dec 2026).
private struct StatusFade<Fill: View>: View {
    @ViewBuilder var fill: Fill

    var body: some View {
        GeometryReader { g in
            fill
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .mask(alignment: .top) {
                    LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.6),
                                           .init(color: .black.opacity(0), location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: max(1, g.safeAreaInsets.top))
                }
                .ignoresSafeArea()
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
