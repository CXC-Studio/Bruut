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

// MARK: - Pull to refresh: load the bar

/// A short bar with two plates a side. Pulling slides the plates on; while
/// syncing they pulse.
struct PlateLoader: View {
    /// 0 to 1: first plate on at 0.5, second at 1.
    var progress: CGFloat
    var spinning: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    var body: some View {
        let first = min(1, progress * 2)
        let second = max(0, min(1, progress * 2 - 1))
        HStack(spacing: 2) {
            plates(first, second, flip: true)
            Capsule().fill(Sprint.muted).frame(width: 34, height: 4)
            plates(first, second, flip: false)
        }
        .scaleEffect(spinning && pulse && !reduceMotion ? 0.86 : 1)
        .opacity(spinning && pulse && reduceMotion ? 0.5 : 1)
        .onChange(of: spinning) { _, on in
            if on {
                withAnimation(Motion.uiTesting ? nil : Motion.pulse) { pulse = true }
            } else {
                withAnimation(Motion.fade) { pulse = false }
            }
        }
        .accessibilityHidden(true)
    }

    private func plates(_ a: CGFloat, _ b: CGFloat, flip: Bool) -> some View {
        let dir: CGFloat = flip ? -1 : 1
        let big = RoundedRectangle(cornerRadius: 2).fill(Sprint.coral).frame(width: 6, height: 26)
            .offset(x: dir * (1 - a) * 18).opacity(a)
        let small = RoundedRectangle(cornerRadius: 2).fill(Color.white).frame(width: 5, height: 18)
            .offset(x: dir * (1 - b) * 18).opacity(b)
        return HStack(spacing: 2) {
            if flip { small; big } else { big; small }
        }
    }
}

/// Custom pull to refresh, since the system spinner can't be styled. Locks
/// at 76 pt with one firm haptic, holds the bar while syncing for at least
/// 600 ms, then lets go. Pulling back 8 pt un-arms it.
struct PlateRefresh: ViewModifier {
    let action: @Sendable () async -> Void
    @State private var pull: CGFloat = 0
    @State private var armed = false
    @State private var refreshing = false
    @State private var dragging = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let lock: CGFloat = 76

    func body(content: Content) -> some View {
        content
            .contentMargins(.top, refreshing ? 56 : 0, for: .scrollContent)
            .onScrollGeometryChange(for: CGFloat.self) { geo in
                -(geo.contentOffset.y + geo.contentInsets.top)
            } action: { _, value in
                pull = max(0, value)
                guard dragging, !refreshing else { return }
                if !armed, pull >= lock {
                    armed = true
                    Feel.refreshLock()
                } else if armed, pull < lock - 8 {
                    armed = false
                }
            }
            .onScrollPhaseChange { old, new in
                dragging = new == .interacting
                if old == .interacting, new != .interacting, armed, !refreshing { start() }
            }
            .overlay(alignment: .top) {
                PlateLoader(progress: refreshing ? 1 : min(1, pull / lock), spinning: refreshing)
                    .padding(.top, refreshing ? 18 : max(0, min(pull, lock) / 2 - 12))
                    .opacity(refreshing || pull > 6 ? 1 : 0)
                    .scaleEffect(armed && !refreshing ? 1.08 : 1)
                    .animation(Motion.animation(Motion.snap, reduceMotion: reduceMotion), value: armed)
            }
    }

    private func start() {
        Motion.perform(Motion.glide, reduceMotion: reduceMotion) { refreshing = true }
        Task {
            let began = Date.now
            await action()
            let left = 0.6 - Date.now.timeIntervalSince(began)
            if left > 0 { try? await Task.sleep(for: .seconds(left)) }
            Motion.perform(Motion.settle, reduceMotion: reduceMotion) {
                refreshing = false
                armed = false
            }
        }
    }
}

extension View {
    /// Pull to refresh with the plate loader.
    func plateRefresh(_ action: @escaping @Sendable () async -> Void) -> some View { modifier(PlateRefresh(action: action)) }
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
