import SwiftUI
import UIKit

/// Sprint design tokens. Content sits on solid black; Liquid Glass is only used
/// on the navigation layer (tab bar, workout accessory, food tray, sheets).
enum Sprint {
    static let bg = Color.black
    static let s1 = Color(red: 0.078, green: 0.078, blue: 0.078)   // #141414 panel
    static let s2 = Color(red: 0.118, green: 0.118, blue: 0.118)   // #1e1e1e control
    static let s3 = Color(red: 0.165, green: 0.165, blue: 0.165)   // #2a2a2a
    static let line = Color(red: 0.149, green: 0.149, blue: 0.149) // #262626 hairline
    static let muted = Color(red: 0.604, green: 0.604, blue: 0.604)
    /// Lowest-emphasis text. #858585 keeps 4.5:1 on black, s1 and s2.
    static let faint = Color(red: 0.522, green: 0.522, blue: 0.522)

    /// The one action colour: tap here, or done.
    static let coral = Color(red: 1.0, green: 0.42, blue: 0.29)
    static let coralInk = Color(red: 0.12, green: 0.027, blue: 0.0)
    static let coralSoft: Color = coral.opacity(0.16)
    /// Records only.
    static let gold = Color(red: 1.0, green: 0.79, blue: 0.30)
    static let goldSoft: Color = gold.opacity(0.16)
    /// Health judgements only.
    static let green = Color(red: 0.37, green: 0.83, blue: 0.54)
    static let amber = Color(red: 1.0, green: 0.70, blue: 0.25)
}

/// 4 pt spacing grid.
enum Space {
    static let g1: CGFloat = 4
    static let g2: CGFloat = 8
    static let g3: CGFloat = 12
    static let g4: CGFloat = 16
    static let g5: CGFloat = 20
    static let g6: CGFloat = 24
    static let g8: CGFloat = 32
    /// Side margin on every screen.
    static let gutter: CGFloat = 16
}

/// Concentric radii: panel 20, control 14, small 10.
enum Radius {
    static let panel: CGFloat = 20
    static let control: CGFloat = 14
    static let small: CGFloat = 10
}

/// Springs: no bounce by default, a little for quick actions, more only for a record.
enum Motion {
    static let calm = Animation.spring(duration: 0.45, bounce: 0)
    static let brisk = Animation.spring(duration: 0.35, bounce: 0.15)
    static let celebrate = Animation.spring(duration: 0.6, bounce: 0.3)

    /// UI tests pass -uiTesting so nothing animates while queries run.
    static let uiTesting = ProcessInfo.processInfo.arguments.contains("-uiTesting")
}

// MARK: - Type

extension Font {
    /// Condensed italic display face used for titles and big numbers. It
    /// follows Dynamic Type like the system styles do, capped so a 120 pt
    /// record number still fits on one line at the largest sizes.
    static func display(_ size: CGFloat, _ weight: Font.Weight = .black) -> Font {
        let scaled = UIFontMetrics(forTextStyle: size >= 34 ? .largeTitle : .title2).scaledValue(for: size)
        let cap: CGFloat = size >= 60 ? 1.15 : 1.35
        return Font.system(size: min(scaled, size * cap), weight: weight).width(.condensed).italic()
    }
}

/// Today's date the way every header shows it, like "Mon, Nov 30".
enum Day {
    static var today: String { header(.now) }
    static func header(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }
}

extension View {
    /// Screen title, 44.
    func tXL() -> some View { font(.display(44)).textCase(.uppercase) }
    /// Heading, 34.
    func tL() -> some View { font(.display(34, .heavy)).textCase(.uppercase) }
    /// Section heading, 24.
    func tM() -> some View { font(.display(24, .heavy)).textCase(.uppercase) }
    /// Big number, 64.
    func nXL() -> some View { font(.display(64, .heavy)).monospacedDigit() }
    /// Number, 40.
    func nL() -> some View { font(.display(40, .heavy)).monospacedDigit() }
    /// Small number, 24.
    func nM() -> some View { font(.display(24, .heavy)).monospacedDigit() }
    /// Row title, 15.
    func tTitle() -> some View { font(.subheadline.weight(.semibold)) }
    /// Detail line, 13.
    func tSub() -> some View { font(.footnote.weight(.medium)).foregroundStyle(Sprint.muted) }
    /// Caption, 12.
    func tCap() -> some View { font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted) }
}

/// Unit after a number, like "lb".
struct UnitText: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
    }
}

// MARK: - Containers

extension View {
    /// The one panel style: leads a screen. Never nested.
    func panel() -> some View {
        padding(Space.g4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Sprint.s1, in: .rect(cornerRadius: Radius.panel, style: .continuous))
    }

    /// Screen background and side margins for scrolling content.
    func sprintScreen() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Space.gutter)
    }
}

/// Flat list row with a hairline under it. 56 tall.
struct Row<Leading: View, Trailing: View>: View {
    var divider = true
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: Space.g3) {
            leading
            Spacer(minLength: Space.g2)
            trailing
        }
        .frame(minHeight: 56)
        .padding(.vertical, Space.g1)
        .overlay(alignment: .bottom) {
            if divider { Rectangle().fill(Sprint.line).frame(height: 1) }
        }
        .contentShape(.rect)
    }
}

/// Title over a detail line.
struct TitleSub: View {
    let title: String
    var sub: String?
    var body: some View {
        VStack(alignment: .leading, spacing: Space.g1) {
            Text(title).tTitle()
            if let sub { Text(sub).tSub() }
        }
    }
}

/// Section heading with an optional link.
struct SectionHead: View {
    let title: String
    var link: String?
    var action: () -> Void = {}
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).tM()
            Spacer()
            if let link {
                Button(link, action: action)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Sprint.coral)
            }
        }
    }
}

// MARK: - Buttons

/// Three heights (52, 44, 32), one shape family, one coral fill per screen.
struct SprintButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary, tint }
    enum Size { case large, medium, small }

    var kind: Kind = .primary
    var size: Size = .large

    func makeBody(configuration: Configuration) -> some View {
        let height: CGFloat = size == .large ? 52 : size == .medium ? 44 : 32
        configuration.label
            .font(size == .large ? .display(22) : .subheadline.weight(.semibold))
            .textCase(size == .large ? .uppercase : nil)
            .lineLimit(1)
            .padding(.horizontal, size == .small ? Space.g3 : Space.g4)
            .frame(minHeight: height)
            .frame(maxWidth: size == .large ? .infinity : nil)
            .foregroundStyle(foreground)
            .background(background, in: .rect(cornerRadius: size == .small ? Radius.small : Radius.control, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(Motion.brisk, value: configuration.isPressed)
            .contentShape(.rect)
    }

    private var foreground: Color {
        switch kind {
        case .primary: Sprint.coralInk
        case .secondary: .white
        case .tint: Sprint.coral
        }
    }

    private var background: Color {
        switch kind {
        case .primary: Sprint.coral
        case .secondary: Sprint.s2
        case .tint: Sprint.coralSoft
        }
    }
}

extension ButtonStyle where Self == SprintButtonStyle {
    static func sprint(_ kind: SprintButtonStyle.Kind = .primary, _ size: SprintButtonStyle.Size = .large) -> SprintButtonStyle {
        SprintButtonStyle(kind: kind, size: size)
    }
}

/// Round grey icon button, 40.
struct IconButton: View {
    let systemName: String
    let label: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 15, weight: .bold))
                .frame(width: 40, height: 40)
                .background(Sprint.s2, in: .circle)
                // 40 to see, 44 to hit.
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

// MARK: - Bars

/// Thin progress bar.
struct Bar: View {
    var value: Double
    var tint: Color = Sprint.coral
    var height: CGFloat = 6
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Sprint.s2)
                Capsule().fill(tint).frame(width: geo.size.width * max(0, min(1, value)))
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// Lab range bar: green zone, a dot where you sit.
struct RangeBar: View {
    let lower: Double
    let upper: Double
    let okLow: Double
    let okHigh: Double
    let value: Double
    var inRange: Bool { value >= okLow && value <= okHigh }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let span = max(upper - lower, 0.0001)
            let x: (Double) -> CGFloat = { v in w * CGFloat((v - lower) / span) }
            ZStack(alignment: .leading) {
                Capsule().fill(Sprint.s2).frame(height: 6)
                Capsule().fill(Sprint.green.opacity(0.55))
                    .frame(width: max(0, x(okHigh) - x(okLow)), height: 6)
                    .offset(x: x(okLow))
                Circle().fill(inRange ? Color.white : Sprint.amber)
                    .frame(width: 14, height: 14)
                    .overlay(Circle().stroke(Color.black, lineWidth: 2))
                    .offset(x: min(max(0, x(value) - 7), w - 14))
            }
            .frame(height: 14)
        }
        .frame(height: 14)
        .accessibilityHidden(true)
    }
}

// MARK: - Avatar

struct Avatar: View {
    var size: CGFloat = 40
    @AppStorage("userName") private var name = ""
    var body: some View {
        Text(name.first.map { String($0).uppercased() } ?? "S")
            .font(.system(size: size * 0.38, weight: .bold))
            .foregroundStyle(.black)
            .frame(width: size, height: size)
            .background(Color.white, in: .circle)
    }
}

/// Screen header: small line, big title, avatar that opens You.
struct ScreenHeader: View {
    let small: String
    let title: String
    var showsAvatar = true

    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(small).tCap()
                Text(title).tXL()
            }
            Spacer()
            if showsAvatar {
                NavigationLink(value: Route.profile) { Avatar() }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Your profile")
                    .accessibilityIdentifier("profileButton")
            }
        }
    }
}

// MARK: - Motion helpers

/// Staggered rise used on launch: blocks fade up in order, about half a second in all.
struct Rise: ViewModifier {
    let index: Int
    @Binding var shown: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 16)
            .animation(animation, value: shown)
    }

    private var animation: Animation? {
        if Motion.uiTesting { return nil }
        if reduceMotion { return .easeOut(duration: 0.2) }
        return .spring(duration: 0.5, bounce: 0.15).delay(Double(index) * 0.055)
    }
}

extension View {
    func rise(_ index: Int, _ shown: Binding<Bool>) -> some View { modifier(Rise(index: index, shown: shown)) }
}

/// Navigation targets shared by the tabs.
enum Route: Hashable {
    case profile
    case workout
    case programs
    case programDay
    case muscles
    case together
    case steps
    case monthlyRecap
}
