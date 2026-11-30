import SwiftUI

/// Stand-in for screens not yet rebuilt.
struct PlaceholderView: View {
    let title: String
    let symbol: String
    let accent: Accent

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Image(systemName: symbol)
                        .font(.system(size: 40, weight: .semibold))
                        .foregroundStyle(accent.color)
                        .frame(width: 96, height: 96)
                        .glassEffect(.regular.tint(accent.color.opacity(0.25)), in: .circle)
                    Text("Coming next")
                        .font(.title3.weight(.semibold))
                    Text("\(title) is being rebuilt in Liquid Glass.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 140)
            }
            .background { AmbientBackground(lead: accent) }
            .navigationTitle(title)
        }
    }
}
