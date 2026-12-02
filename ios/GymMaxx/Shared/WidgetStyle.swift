import SwiftUI

// The widgets' and Live Activity's few design tokens and text rules, from
// Sprint.swift's values and the widget mockups (lib.cjs). Compiled into the
// app and the widget extension: the extension can't see Sprint, and the
// app's tests check the pure text rules here. Every isolation is written
// out, so nothing leans on the app's main-actor default.

nonisolated enum WidgetStyle {
    // MARK: Colour is state

    /// The card: near black, #0E0E0E.
    static let card = Color(red: 0.055, green: 0.055, blue: 0.055)
    /// The one primary action (START, LOG SET, GO, + glass). #FF6B4A
    static let coral = Color(red: 1.0, green: 0.42, blue: 0.29)
    static let coralInk = Color(red: 0.122, green: 0.027, blue: 0.0)
    /// Records, nothing else. #FFC94D
    static let gold = Color(red: 1.0, green: 0.788, blue: 0.302)
    static let goldInk = Color(red: 0.165, green: 0.110, blue: 0.0)
    /// Done: trained, goal met, streak, workout complete, Ready. #5ED48A
    static let green = Color(red: 0.369, green: 0.831, blue: 0.541)
    static let greenInk = Color(red: 0.016, green: 0.133, blue: 0.059)
    /// Caution: Hold, and Back off hatched. #FFB340
    static let amber = Color(red: 1.0, green: 0.702, blue: 0.251)
    static let amberInk = Color(red: 0.169, green: 0.090, blue: 0.0)
    /// Water only. #66B8FF
    static let info = Color(red: 0.4, green: 0.722, blue: 1.0)
    static let infoInk = Color(red: 0.0, green: 0.102, blue: 0.2)
    /// Resting, rest day, deload. #2E3238 and #3A3F47
    static let steel = Color(red: 0.180, green: 0.196, blue: 0.220)
    static let steelHi = Color(red: 0.227, green: 0.247, blue: 0.278)
    static let muted = Color(red: 0.604, green: 0.604, blue: 0.604)
    static let faint = Color(red: 0.561, green: 0.561, blue: 0.561)
    static let hairline = Color.white.opacity(0.12)
    /// An empty dot or square.
    static let track = Color.white.opacity(0.16)
    /// −15, +15, Skip and the other quiet buttons.
    static let ghost = Color.white.opacity(0.16)

    // MARK: Type

    /// Titles and big numbers: heavy, condensed, slanted.
    static func display(_ size: CGFloat, _ weight: Font.Weight = .black) -> Font {
        .system(size: size, weight: weight).width(.condensed).italic()
    }

    /// The one quiet line under a title.
    static func sub(_ size: CGFloat = 13, _ weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight)
    }

    /// Tiny spaced capitals: "SET 2 OF 4", "REST".
    static func label(_ size: CGFloat = 10.5) -> Font {
        .system(size: size, weight: .semibold)
    }

    /// The labels' letter spacing, 0.07 em.
    static func labelTracking(_ size: CGFloat = 10.5) -> CGFloat { size * 0.07 }

    // MARK: Layout, in points

    /// Side margin of a medium or large widget and the Lock Screen banner.
    static let gutter: CGFloat = 16
    /// Side margin of a small widget.
    static let gutterSmall: CGFloat = 14
    /// Header heights: medium and large, small, Live Activity banner.
    static let header: CGFloat = 46
    static let headerSmall: CGFloat = 40
    static let headerLive: CGFloat = 36
    /// The BRUUT mark's height in each header.
    static let mark: CGFloat = 14
    static let markSmall: CGFloat = 11
    static let markLive: CGFloat = 12
    /// Space under a band's title block.
    static let bandBottom: CGFloat = 15
    static let bandBottomSmall: CGFloat = 13
    /// The Lock Screen banner's height: the most iOS shows.
    static let liveHeight: CGFloat = 160
}

// MARK: - Text rules

nonisolated enum WidgetText {
    /// The header's short tag for a workout: "Push Day" → "PUSH",
    /// "Upper B" → "UPPER B", "Your workout" → "WORKOUT", a long name →
    /// its first word. Nothing → "WORKOUT".
    static func tag(_ name: String) -> String {
        var t = name.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if t.hasSuffix(" DAY"), t.count > 4 { t = String(t.dropLast(4)) }
        if t.hasPrefix("YOUR "), t.count > 5 { t = String(t.dropFirst(5)) }
        if t.count > 10, let first = t.split(separator: " ").first { t = String(first) }
        t = String(t.prefix(12))
        return t.isEmpty ? "WORKOUT" : t
    }

    /// "48:05", "1:02:10": time trained, the way the system timer shows it.
    static func duration(_ seconds: Int) -> String {
        let s = max(0, seconds)
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
    }

    /// "41,250", "980": a volume, grouped.
    static func number(_ value: Int) -> String {
        value.formatted()
    }

    /// "62 min", "<1 min".
    static func minutes(_ seconds: Int) -> String {
        seconds < 60 ? "<1 min" : "\(Int((Double(seconds) / 60).rounded())) min"
    }
}

// MARK: - Lift pictograms

/// One bold SF Symbol per kind of lift, so a lift reads at a glance. Only
/// symbols from iOS 16 or earlier, which every supported iOS has.
nonisolated enum LiftGlyph {
    static let barbell = "figure.strengthtraining.traditional"
    static let legs = "figure.strengthtraining.functional"
    static let pull = "figure.rower"
    static let core = "figure.core.training"
    static let dumbbell = "dumbbell.fill"

    static func symbol(for name: String) -> String {
        let n = name.lowercased()
        func has(_ words: [String]) -> Bool { words.contains { n.contains($0) } }
        if has(["plank", "crunch", "sit-up", "sit up", "ab ", "abs", "leg raise", "core", "rollout"]) { return core }
        if has(["squat", "lunge", "leg press", "leg ext", "leg curl", "calf", "split", "step-up", "step up", "hip thrust", "glute"]) { return legs }
        if has(["row", "pull", "chin", "lat ", "pulldown", "deadlift", "rdl", "shrug"]) { return pull }
        if has(["curl", "raise", "fly", "flye", "kickback", "dumbbell", " db", "db ", "pushdown", "extension"]) { return dumbbell }
        if has(["bench", "press", "dip", "push"]) { return barbell }
        return dumbbell
    }
}
