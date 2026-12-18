import SwiftUI

// The one toggle look (design-system.md §6.5, §9.3): the system switch.
// Build 29 (polish review Pr3): "on" is a neutral light grey, never the
// done green, so emerald keeps meaning done. Not white either: a white
// track would hide the white knob. RootView's window sets it once for
// every toggle in the app, sheets and covers included, so a call site
// needs no tint of its own.

/// The system toggle, a light neutral grey when on. Wraps the toggle style
/// already in effect (`Toggle(configuration)`), so a toggle keeps its own
/// layout.
struct BruutToggleStyle: ToggleStyle {
    /// #B3B3B8: the white knob still reads on it, and it stands clear of
    /// the off track's dark grey.
    static let on = BruutColor.grey1

    func makeBody(configuration: Configuration) -> some View {
        Toggle(configuration)
            .tint(Self.on)
    }
}

extension ToggleStyle where Self == BruutToggleStyle {
    /// The app's toggle: the system switch, neutral when on.
    static var bruut: BruutToggleStyle { BruutToggleStyle() }
}
