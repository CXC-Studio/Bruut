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
                // The ticks count back from the end, so the digits change on
                // the same instant as every other rest timer and its haptics.
                TimelineView(RestFaces.ticks(end)) { context in
                    let left = RestFaces.seconds(end: end, at: context.date)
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
