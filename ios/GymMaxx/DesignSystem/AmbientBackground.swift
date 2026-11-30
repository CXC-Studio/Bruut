import SwiftUI

/// The backdrop every screen sits on: near-black with a faint, static tint of
/// the screen's accent at the very top. No motion and no glow, so data reads
/// cleanly, as in the category's top apps.
struct AmbientBackground: View {
    /// Which colour tints the top edge. Screens pass the accent of their domain.
    var lead: Accent = .cyan

    var body: some View {
        Palette.ink
            .overlay(alignment: .top) {
                LinearGradient(
                    colors: [lead.color.opacity(0.07), .clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 320)
            }
            .ignoresSafeArea()
    }
}

#Preview {
    AmbientBackground()
}
