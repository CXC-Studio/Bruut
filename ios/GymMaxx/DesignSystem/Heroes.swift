import SwiftUI

// Hero surfaces shared by Home and Train: the caps label, the glowing card
// background with a faint equipment ghost, the half-width tile and the
// stats tray inside a hero.

/// The small caps label section 38 uses on every card.
struct Caps: View {
    let text: String
    var color: Color = Sprint.muted

    var body: some View {
        Text(text)
            .font(.caption2.weight(.bold))
            .tracking(0.6)
            .textCase(.uppercase)
            .foregroundStyle(color)
            .lineLimit(1)
    }
}

/// The hero's surface: the flat card, and the day's gear drawn big and faint
/// behind the name.
struct HeroBackground: View {
    /// Not drawn: hero cards stay flat, with no glow. Kept so callers can say
    /// which tint the card belongs to.
    let glow: Color
    let ghost: EquipmentGlyph.Kind

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Sprint.s1
            EquipmentIcon(kind: ghost, size: 150, weight: .light)
                .foregroundStyle(Color.white)
                .opacity(0.05)
                .rotationEffect(.degrees(-11))
                .offset(x: 34, y: 46)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A stat card's surface without its number layout, for Home's two
/// half-width tiles.
struct HalfTile<Content: View>: View {
    let ghost: StatIcon
    @ViewBuilder var content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        VStack(alignment: .leading, spacing: Space.g1) { content }
            .padding(.vertical, Space.g3)
            .padding(.leading, 11)
            .padding(.trailing, 10)
            .frame(maxWidth: .infinity, minHeight: 132, maxHeight: .infinity, alignment: .topLeading)
            .background(alignment: .bottomTrailing) {
                ZStack(alignment: .bottomTrailing) {
                    shape.fill(Sprint.s1)
                    CardGhost(icon: ghost)
                }
            }
            .clipShape(shape)
            .overlay { shape.strokeBorder(Color.white.opacity(0.05), lineWidth: 1) }
    }
}

/// The tray of two to four numbers inside a hero, split by hairlines.
struct HeroStatTray: View {
    let stats: [(value: String, label: String)]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(stats.indices, id: \.self) { i in
                if i > 0 { Rectangle().fill(Sprint.line).frame(width: 1, height: 30) }
                VStack(spacing: 2) {
                    Text(stats[i].value).font(.display(24, .heavy)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Caps(text: stats[i].label)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                // A dash means no number yet; say that, not "en dash".
                .accessibilityLabel("\(stats[i].label), \(stats[i].value == "–" ? "not set" : stats[i].value)")
            }
        }
        .padding(.vertical, Space.g3)
        .background(Color.white.opacity(0.04), in: .rect(cornerRadius: 14, style: .continuous))
    }
}

/// A list's rows on the raised surface, like an iOS inset group. Rows keep
/// their own dividers; the card only pads the sides.
struct ListCard<Content: View>: View {
    var vertical: CGFloat = 0
    @ViewBuilder var content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.panel, style: .continuous)
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(.horizontal, Space.g4)
            .padding(.vertical, vertical)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Sprint.s1, in: shape)
            .overlay { shape.strokeBorder(Color.white.opacity(0.05), lineWidth: 1) }
    }
}
