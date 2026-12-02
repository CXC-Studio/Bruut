import SwiftUI

// MARK: - Skeleton

/// A placeholder block: white at 7% on black.
struct SkeletonBlock: View {
    var width: CGFloat?
    var height: CGFloat
    var radius: CGFloat = 6

    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(Color.white.opacity(0.07))
            .frame(width: width, height: height)
    }
}

/// One sheen band, angled 20 degrees, crossing in 1.2 s then resting 0.4 s,
/// masked to the placeholders under it. Reduce Motion keeps them still.
struct Shimmer: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.overlay {
            // A sheen that never stops would keep UI tests from going idle.
            if !reduceMotion && !Motion.uiTesting {
                TimelineView(.animation) { context in
                    let t = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.6)
                    let x = min(1, t / 1.2)
                    GeometryReader { geo in
                        LinearGradient(colors: [.clear, .white.opacity(0.11), .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: geo.size.width * 0.5, height: geo.size.height * 2)
                            .rotationEffect(.degrees(20))
                            .offset(x: -geo.size.width * 0.5 + x * geo.size.width * 1.5, y: -geo.size.height * 0.5)
                    }
                }
                .mask(content)
                .allowsHitTesting(false)
            }
        }
    }
}

/// Shows nothing for the first 300 ms, so a fast load never flashes a
/// skeleton, then fades the placeholder in.
struct SkeletonGate<Content: View>: View {
    @ViewBuilder var content: Content
    @State private var visible = false

    var body: some View {
        content
            .modifier(Shimmer())
            .opacity(visible ? 1 : 0)
            .task {
                try? await Task.sleep(for: .milliseconds(300))
                withAnimation(Motion.uiTesting ? nil : Motion.fade) { visible = true }
            }
            .accessibilityElement()
            .accessibilityLabel("Loading")
    }
}

// MARK: - Charts

/// The line draws left to right over 1 s when the chart first shows.
struct DrawIn: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var progress: CGFloat = Motion.uiTesting ? 1 : 0

    func body(content: Content) -> some View {
        content
            .mask(alignment: .leading) {
                GeometryReader { geo in
                    Rectangle().frame(width: geo.size.width * progress + 8)
                }
            }
            .task {
                guard progress < 1 else { return }
                if reduceMotion { progress = 1; return }
                withAnimation(Motion.reveal) { progress = 1 }
            }
    }
}

/// A number that rolls up from where the chart starts to where it ends.
struct CountUp: View {
    let value: Int
    var from: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: Int?

    var body: some View {
        Text("\(shown ?? value)")
            .monospacedDigit()
            .contentTransition(.numericText(value: Double(shown ?? value)))
            .task {
                guard !Motion.uiTesting, !reduceMotion, let from, from < value else { return }
                shown = from
                try? await Task.sleep(for: .milliseconds(60))
                withAnimation(Motion.reveal) { shown = value }
            }
    }
}
