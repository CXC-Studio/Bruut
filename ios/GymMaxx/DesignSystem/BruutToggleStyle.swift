import SwiftUI

// The one toggle look (design-system.md §6.5, §9.3): the system switch, on
// in the done green. "On" is a state, never the action, so never the primary, and
// never the app's white tint (a white track would hide the white knob).
// RootView's window sets it once for every toggle in the app, sheets and
// covers included, so a call site needs no tint of its own.

/// The system toggle, tinted green when on. Wraps the toggle style already
/// in effect (`Toggle(configuration)`), so a toggle keeps its own layout.
struct BruutToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Toggle(configuration)
            .tint(Sprint.done)
    }
}

extension ToggleStyle where Self == BruutToggleStyle {
    /// The app's toggle: the system switch, green when on.
    static var bruut: BruutToggleStyle { BruutToggleStyle() }
}
