import SwiftUI

/// Close button used in sheets and full-screen views.
struct CloseButton: View {
    var label = "Close"
    let action: () -> Void
    var body: some View {
        IconButton(systemName: "xmark", label: label, action: action)
            .accessibilityIdentifier("close")
    }
}

/// Small rounded tag, like "Record" or "Above".
struct Tag: View {
    let text: String
    var tint: Color = Sprint.gold
    var body: some View {
        Text(text)
            .font(.caption.weight(.bold))
            .padding(.horizontal, Space.g2)
            .padding(.vertical, 3)
            .foregroundStyle(tint)
            .background(tint.opacity(0.16) as Color, in: .capsule)
    }
}

// MARK: - Shared building blocks (P2.1)
// Flat only: no shadow, glow, blur, gradient or looping animation. Nothing
// uses these yet; screens adopt them one at a time.

/// Flat progress bar: a 6 pt capsule track and a fill. Replaces `Bar`,
/// the old glow bar, the lift-strip underline, the WeekTile segments,
/// `LiftSegments` and the badge progress. Pass primary only when the bar is
/// the screen's primary action; otherwise a role colour like `Sprint.positive`.
struct ProgressBar: View {
    var value: Double
    var tint: Color
    var height: CGFloat = 6
    /// Turns the fill gold once the bar is full, for a goal met or a record.
    var goldAtComplete = false

    private var clamped: Double { value.isFinite ? max(0, min(1, value)) : 0 }
    private var fillColor: Color { goldAtComplete && clamped >= 1 ? Sprint.gold : tint }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Sprint.track)
                Capsule().fill(fillColor).frame(width: geo.size.width * clamped)
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// Shared number pad: the logger's dock, the serving sheet and the weight
/// entry. Digits are upright numerals (26) on the control grey; function
/// keys sit on white 6% (a picked one, like the serving's unit, is white);
/// the go key is the one primary key, its word in `.displaySection` caps
/// ("NEXT", "LOG ✓"). 4 × 4 in the logger, 6 apart.
struct NumberPad: View {
    struct Key: Identifiable {
        let id: String
        var label: String? = nil
        var role: Role = .digit
        /// An SF Symbol drawn on the key, before the label when it has one.
        var symbol: String? = nil
        /// What VoiceOver reads, when the label alone doesn't say what the key does.
        var spoken: String? = nil
        /// Draws the symbol after the label ("Log ✓") instead of before it.
        var symbolAfter = false
        enum Role { case digit, fn, go }
    }
    let keys: [Key]
    var columns = 4
    var height: CGFloat = 44
    var pressed: Set<String> = []
    let tap: (String) -> Void

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: columns), spacing: 6) {
            ForEach(keys) { key in
                Button { tap(key.id) } label: {
                    face(key)
                        .font(keyFont(key))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, minHeight: height)
                        .foregroundStyle(ink(key))
                        .background(background(key), in: .rect(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(PadPress())
                .accessibilityLabel(accessibility(key))
                .accessibilityIdentifier("key-\(key.id)")
            }
        }
        // The keys keep their height, so the text stops growing before it clips.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        // Build 29: the floating nav steps aside while a pad is up.
        .onAppear { PadPresence.shared.shown() }
        .onDisappear { PadPresence.shared.hidden() }
    }

    @ViewBuilder
    private func face(_ key: Key) -> some View {
        if let symbol = key.symbol {
            if let label = key.label {
                HStack(spacing: 5) {
                    if key.symbolAfter {
                        Text(label)
                        Image(systemName: symbol)
                    } else {
                        Image(systemName: symbol)
                        Text(label)
                    }
                }
            } else {
                Image(systemName: symbol)
            }
        } else {
            Text(key.label ?? key.id)
        }
    }

    private func keyFont(_ k: Key) -> Font {
        switch k.role {
        case .digit: .wide(.stat)
        case .fn: .subheadline.weight(.semibold)
        case .go: .body.weight(.semibold)
        }
    }

    private func ink(_ k: Key) -> Color {
        switch k.role {
        case .go: Sprint.onPrimary
        case .fn: pressed.contains(k.id) ? Color.black : Color.white
        case .digit: Color.white
        }
    }

    private func background(_ k: Key) -> Color {
        switch k.role {
        case .go: Sprint.primary
        case .fn: pressed.contains(k.id) ? Color.white : Ahead.fnKey
        case .digit: Ahead.key
        }
    }

    private func accessibility(_ k: Key) -> String {
        if let spoken = k.spoken { return spoken }
        switch k.id {
        case "⌫": return "Delete"
        case "last": return "Copy previous"
        default: return k.label ?? k.id
        }
    }
}

private struct PadPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .brightness(configuration.isPressed ? 0.08 : 0)
            .animation(Motion.snap, value: configuration.isPressed)
    }
}

extension Int {
    /// 1,842
    var grouped: String { formatted(.number.grouping(.automatic)) }
}

extension TimeInterval {
    /// 32:14 or 1:02:05
    var clock: String {
        let s = Int(self), h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
    }
}

/// Live clocks are drawn by the system, but UI tests get a still frame so
/// the app goes idle between queries. Fixed-width digits, so a ticking
/// clock never shifts what sits beside it.
struct Elapsed: View {
    let since: Date
    var body: some View {
        Group {
            if Motion.uiTesting { Text("32:14") } else { Text(since, style: .timer) }
        }
        .monospacedDigit()
    }
}

struct Countdown: View {
    let start: Date
    let end: Date
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        Group {
            if Motion.uiTesting {
                Text(max(0, end.timeIntervalSinceNow).clock)
            } else {
                // Build 29: once a second, only the digits that change roll
                // down (numericText, countsDown); no haptic, it isn't a tap.
                TimelineView(.periodic(from: start, by: 1)) { context in
                    let left = max(0, Int(end.timeIntervalSince(context.date).rounded(.up)))
                    Text(TimeInterval(left).clock)
                        .contentTransition(.numericText(countsDown: true))
                        .animation(reduceMotion ? nil : BruutSpring.rollFast, value: left)
                }
            }
        }
        .monospacedDigit()
    }
}

/// The workout clock: runs from the session's start, holds still while paused.
struct WorkoutClock: View {
    @Environment(WorkoutSession.self) private var session
    var body: some View {
        Group {
            if session.isPaused || Motion.uiTesting {
                Text(Motion.uiTesting && !session.isPaused ? "32:14" : session.elapsed().clock)
            } else if let start = session.clockStart {
                Text(start, style: .timer)
            }
        }
        .monospacedDigit()
    }
}
