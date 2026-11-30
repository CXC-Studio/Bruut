import SwiftUI

/// Content-layer surface ("frost"). Apple reserves Liquid Glass for the
/// navigation layer (bars, floating controls), so cards use a frosted
/// material with a lit hairline edge instead of glass.
struct Surface: ViewModifier {
    var radius: CGFloat = Layout.cardRadius
    var tint: Color?

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background {
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    shape.fill(Palette.ink.opacity(0.28))
                    if let tint {
                        shape.fill(
                            LinearGradient(
                                colors: [tint.opacity(0.16), tint.opacity(0.02)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    }
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [.white.opacity(0.20), .white.opacity(0.04), .white.opacity(0.08)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.75
                    )
                }
            }
            .clipShape(shape)
    }
}

extension View {
    func surface(radius: CGFloat = Layout.cardRadius, tint: Color? = nil) -> some View {
        modifier(Surface(radius: radius, tint: tint))
    }

    /// Subtle depth as cards scroll in and out of view.
    func scrollDepth() -> some View {
        scrollTransition(.interactive, axis: .vertical) { content, phase in
            content
                .opacity(phase.isIdentity ? 1 : 0.55)
                .scaleEffect(phase.isIdentity ? 1 : 0.965)
                .blur(radius: phase.isIdentity ? 0 : 1.5)
        }
    }
}

/// Small capsule label.
struct Chip: View {
    let text: String
    var tint: Color?

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(tint ?? .primary.opacity(0.85))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background((tint ?? .white).opacity(tint == nil ? 0.08 : 0.14), in: .capsule)
    }
}

/// Icon in a tinted rounded square.
struct IconBadge: View {
    let systemName: String
    let tint: Color
    var size: CGFloat = 36

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(tint.opacity(0.16), in: .rect(cornerRadius: size * 0.34, style: .continuous))
    }
}

struct SectionHeader: View {
    let title: String
    var action: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.title3.weight(.semibold))
            Spacer()
            if let action {
                Button(action) {}
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
            }
        }
    }
}
