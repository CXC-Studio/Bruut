import SwiftUI

// The app's toggle (design-system.md §6.5, §9.3): the system switch, and
// the drawn one the settings pages use (`BruutSwitchStyle`, at the end).
// Build 29 (polish review Pr3): "on" is a neutral grey, never the
// done green, so emerald keeps meaning done. Not white either: a white
// track would hide the white knob. RootView's window sets it once for
// every toggle in the app, sheets and covers included, so a call site
// needs no tint of its own.

/// The system toggle, a neutral grey when on. Wraps the toggle style
/// already in effect (`Toggle(configuration)`), so a toggle keeps its own
/// layout.
struct BruutToggleStyle: ToggleStyle {
    /// #909096: about 3:1 under the white knob, so its edge and side read
    /// at a glance, and still about 3:1 over the off track's dark grey.
    /// (#B3B3B8 left the knob only 2:1.)
    static let on = BruutColor.grey2

    func makeBody(configuration: Configuration) -> some View {
        Toggle(configuration)
            .tint(Self.on)
    }
}

extension ToggleStyle where Self == BruutToggleStyle {
    /// The app's toggle: the system switch, neutral when on.
    static var bruut: BruutToggleStyle { BruutToggleStyle() }
}

// MARK: - The drawn switch

/// The switch of the settings pages: white with a dark knob when it's on,
/// as the app's other picks are, and a dark track with a grey knob when
/// it's off. The words are on the left and only the switch itself takes the
/// tap, as with the system's, and it plays Tick itself, so a row's setter
/// doesn't. VoiceOver, Switch Control and UI tests get the system switch in
/// its place, activated where the drawn one is.
struct BruutSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 12) {
            configuration.label
            Spacer(minLength: 0)
            Button {
                Feel.selection()
                configuration.isOn.toggle()
            } label: { BruutSwitchFace(isOn: configuration.isOn) }
                .buttonStyle(.plain)
        }
        .accessibilityRepresentation {
            Toggle(isOn: Binding(get: { configuration.isOn }, set: { configuration.isOn = $0 })) { configuration.label }
                .toggleStyle(.switch)
        }
        .accessibilityActivationPoint(UnitPoint(x: 0.92, y: 0.5))
    }
}

extension ToggleStyle where Self == BruutSwitchStyle {
    static var bruutSwitch: BruutSwitchStyle { BruutSwitchStyle() }
}

/// 56 x 30 in a target 44 tall, the knob 3 from the edge.
private struct BruutSwitchFace: View {
    let isOn: Bool
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Capsule()
            .fill(isOn ? BruutColor.text : BruutColor.raised)
            .overlay { Capsule().strokeBorder(isOn ? BruutColor.text : BruutColor.rim2, lineWidth: 1) }
            .overlay(alignment: isOn ? .trailing : .leading) {
                Capsule()
                    .fill(isOn ? BruutColor.ink : BruutColor.grey2)
                    .frame(width: 32, height: 24)
                    .padding(3)
            }
            .frame(width: 56, height: 30)
            .opacity(isEnabled ? 1 : 0.45)
            .frame(height: 44)
            .contentShape(.rect)
            .animation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion), value: isOn)
    }
}
