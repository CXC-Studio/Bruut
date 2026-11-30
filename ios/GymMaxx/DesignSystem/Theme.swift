import SwiftUI

/// Brand palette. Bright, saturated data colours that read well on the dark
/// ambient background and give Liquid Glass something to refract.
enum Palette {
    static let cyan = Color(red: 0.33, green: 0.85, blue: 1.00)
    static let violet = Color(red: 0.66, green: 0.52, blue: 1.00)
    static let mint = Color(red: 0.36, green: 0.93, blue: 0.68)
    static let amber = Color(red: 1.00, green: 0.74, blue: 0.33)
    static let rose = Color(red: 1.00, green: 0.43, blue: 0.47)
    static let ink = Color(red: 0.020, green: 0.024, blue: 0.035)
}

enum Accent: String, CaseIterable {
    case cyan, violet, mint, amber, rose

    var color: Color {
        switch self {
        case .cyan: Palette.cyan
        case .violet: Palette.violet
        case .mint: Palette.mint
        case .amber: Palette.amber
        case .rose: Palette.rose
        }
    }
}

/// Type ramp. Numbers use SF Pro Rounded with tabular digits so values that
/// animate (`.numericText()`) do not jitter.
extension Font {
    static func metric(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }

    static let eyebrow = Font.system(size: 11, weight: .semibold)
}

extension View {
    /// Small uppercase label used above values and section content.
    func eyebrowStyle() -> some View {
        font(.eyebrow)
            .tracking(1.1)
            .textCase(.uppercase)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
    }
}

/// Spacing and radii. Radii are continuous (squircle) everywhere.
enum Layout {
    static let gutter: CGFloat = 20
    static let stack: CGFloat = 14
    static let section: CGFloat = 30
    static let cardRadius: CGFloat = 30
    static let tileRadius: CGFloat = 24
}

/// Motion presets. Springs only: they are interruptible and keep velocity.
enum Motion {
    static let snappy = Animation.spring(duration: 0.35, bounce: 0.2)
    static let smooth = Animation.spring(duration: 0.6, bounce: 0.1)
    static let reveal = Animation.spring(duration: 1.3, bounce: 0.12)
}
