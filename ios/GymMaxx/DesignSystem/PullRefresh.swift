import SwiftUI

// Pull to refresh with the rendered barbell.
//
// The indicator is a whole Olympic bar from the same Blender studio as the
// rest of the equipment art (Scripts/equipment/refresh_bar.py), in layers:
// the empty bar, then per side the 45, 25 and 10 bumpers and the collar at
// their loaded places. Pulling slides the pairs on one at a time (45, then
// 25, then 10 with the collars); the last pair arms the refresh with one
// mechanical haptic. While the work runs the space stays open and the bar
// does a slow, small lift; when it's done the bar settles and the space
// closes. Reduce Motion: the loaded bar, still, fading in and out.
//
// It only reads the scroll view (onScrollGeometryChange and
// onScrollPhaseChange), so it never fights the scroll, and it holds space
// (a top content margin) only while refreshing. The images are small and
// fixed in size: pulling moves, scales and fades them, nothing re-lays out.

extension View {
    /// Pull to refresh with the barbell. Apply it to a ScrollView; `action`
    /// runs once per pull, and the bar stays up until it returns.
    func bruutRefresh(_ action: @escaping () async -> Void) -> some View {
        modifier(BruutRefresh(action: action))
    }
}

struct BruutRefresh: ViewModifier {
    let action: () async -> Void

    /// Pull that arms a refresh: the 10s and the collars go on, one haptic.
    static let lock: CGFloat = 96
    /// Space held open at the top while the action runs.
    static let hold: CGFloat = 84
    /// Pull, as a share of `lock`, at which the 45s, the 25s and the 10s go on.
    static let stages: [CGFloat] = [0.40, 0.62, 1.0]
    /// A pair that's on stays on until the pull drops this far below its mark.
    static let slack: CGFloat = 8
    /// The refreshing lift, in points.
    static let lift: CGFloat = 6
    /// Shortest time the bar stays up, so a fast reload still reads.
    static let minimum: Double = 0.9

    @State private var pull: CGFloat = 0
    @State private var stage: Int = 0
    @State private var refreshing = false
    @State private var dragging = false
    @State private var lifted = false
    @State private var dimmed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .contentMargins(.top, refreshing ? Self.hold : 0, for: .scrollContent)
            .onScrollGeometryChange(for: CGFloat.self) { (geo: ScrollGeometry) -> CGFloat in
                // How far the top is pulled past its resting place; 0 while
                // scrolling normally, so this only fires near the top.
                max(0, -(geo.contentOffset.y + geo.contentInsets.top))
            } action: { (_: CGFloat, value: CGFloat) in
                pulled(value)
            }
            .onScrollPhaseChange { (old: ScrollPhase, new: ScrollPhase) in
                dragging = (new == .interacting)
                let released: Bool = (old == .interacting) && (new != .interacting)
                if released && (stage == 3) && !refreshing { start() }
            }
            .overlay(alignment: .top) { indicator }
    }

    // MARK: Indicator

    @ViewBuilder private var indicator: some View {
        let gap: CGFloat = refreshing ? Self.hold : pull
        if gap > 0.5 {
            let width: CGFloat = RefreshBarbell.width
            let height: CGFloat = width / RefreshArt.aspect
            let reveal: CGFloat = min(1, max(0, (gap - 8) / (height * 0.55)))
            let scale: CGFloat = reduceMotion ? 1 : (0.7 + 0.3 * reveal)
            let fade: Double = dimmed ? 0.5 : 1
            RefreshBarbell(stage: reduceMotion ? 3 : stage)
                .frame(width: width, height: height)
                .scaleEffect(scale)
                .offset(y: lifted ? -Self.lift : 0)
                .opacity(Double(reveal) * fade)
                // centred in the gap above the content, and never over it
                .frame(maxWidth: .infinity)
                .frame(height: gap)
                .clipped()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    // MARK: Pull

    private func pulled(_ value: CGFloat) {
        pull = value
        guard !refreshing else { return }
        if value < 1 {
            // back at rest: unload out of sight, ready for the next pull
            if (stage != 0) && !dragging { unload() }
            return
        }
        guard dragging else { return }
        let next: Int = Self.pairs(at: value, current: stage)
        guard next != stage else { return }
        if next == 3 { EquipmentMotion.clunk(45) }
        let animation: Animation? = EquipmentMotion.animation(EquipmentMotion.plateSlide, reduceMotion: reduceMotion)
        withAnimation(animation) { stage = next }
    }

    /// The pairs on at this pull: 0 (the bare bar) to 3 (loaded, armed).
    static func pairs(at pull: CGFloat, current: Int) -> Int {
        var result: Int = 0
        for (index, share) in stages.enumerated() {
            let mark: CGFloat = share * lock
            let threshold: CGFloat = (index < current) ? (mark - slack) : mark
            if pull >= threshold { result = index + 1 }
        }
        return result
    }

    private func unload() {
        var quiet = Transaction()
        quiet.disablesAnimations = true
        withTransaction(quiet) { stage = 0 }
    }

    // MARK: Refresh

    private func start() {
        withAnimation(.spring(duration: 0.35, bounce: 0)) { refreshing = true }
        let words: String = "Refreshing"
        AccessibilityNotification.Announcement(words).post()
        let loops: Bool = !Motion.uiTesting
        let still: Bool = reduceMotion
        Task {
            let began: Date = .now
            if loops {
                if still {
                    // no motion: a slow fade in place says it's working
                    withAnimation(.easeInOut(duration: 1).repeatForever(autoreverses: true)) { dimmed = true }
                } else {
                    // a calm rep: up a few points, down, again
                    withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true).delay(0.3)) { lifted = true }
                }
            }
            await action()
            let left: Double = Self.minimum - Date.now.timeIntervalSince(began)
            if left > 0 { try? await Task.sleep(for: .seconds(left)) }
            // settle: the bar comes down onto the floor with a small stop
            withAnimation(.spring(duration: 0.4, bounce: 0.25)) {
                lifted = false
                dimmed = false
            }
            try? await Task.sleep(for: .milliseconds(260))
            withAnimation(.spring(duration: 0.4, bounce: 0)) { refreshing = false }
            try? await Task.sleep(for: .milliseconds(450))
            if !dragging && (pull < 1) { unload() }
        }
    }
}

// MARK: - The barbell

/// The rendered barbell with `stage` pairs on (0 to 3: 45s, 25s, then 10s
/// with the collars). Pairs slide along the sleeves as `stage` changes.
struct RefreshBarbell: View {
    /// Width on screen; the height follows the render.
    static let width: CGFloat = 196

    let stage: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let width: CGFloat = Self.width
        let height: CGFloat = width / RefreshArt.aspect
        let size = CGSize(width: width, height: height)
        // Back to front: the bar, the left side outside in, the right side
        // inside out (from this camera the right end is the near one).
        ZStack(alignment: .topLeading) {
            RefreshPiece(layer: RefreshArt.bar, canvas: size)
            piece(RefreshArt.left, 3, travel: RefreshArt.travelLeft, size: size)
            piece(RefreshArt.left, 2, travel: RefreshArt.travelLeft, size: size)
            piece(RefreshArt.left, 1, travel: RefreshArt.travelLeft, size: size)
            piece(RefreshArt.left, 0, travel: RefreshArt.travelLeft, size: size)
            piece(RefreshArt.right, 0, travel: RefreshArt.travelRight, size: size)
            piece(RefreshArt.right, 1, travel: RefreshArt.travelRight, size: size)
            piece(RefreshArt.right, 2, travel: RefreshArt.travelRight, size: size)
            piece(RefreshArt.right, 3, travel: RefreshArt.travelRight, size: size)
        }
        .frame(width: width, height: height, alignment: .topLeading)
    }

    /// The stage at which piece `index` (45, 25, 10, collar) goes on.
    static func stageNeeded(_ index: Int) -> Int { min(3, index + 1) }

    @ViewBuilder private func piece(_ side: [RefreshLayer], _ index: Int, travel: CGVector, size: CGSize) -> some View {
        if (index < side.count) && (stage >= Self.stageNeeded(index)) {
            RefreshPiece(layer: side[index], canvas: size)
                .transition(slide(travel, size: size))
        }
    }

    private func slide(_ travel: CGVector, size: CGSize) -> AnyTransition {
        if reduceMotion { return AnyTransition.opacity }
        let dx: CGFloat = travel.dx * size.width
        let dy: CGFloat = travel.dy * size.height
        return AnyTransition.offset(x: dx, y: dy).combined(with: .opacity)
    }
}

/// One layer placed on the barbell's canvas.
private struct RefreshPiece: View {
    let layer: RefreshLayer
    let canvas: CGSize

    var body: some View {
        let r: CGRect = layer.rect
        Image(layer.asset)
            .resizable()
            .interpolation(.high)
            .frame(width: r.width * canvas.width, height: r.height * canvas.height)
            .offset(x: r.minX * canvas.width, y: r.minY * canvas.height)
    }
}

nonisolated struct RefreshLayer: Sendable {
    let asset: String
    let rect: CGRect
}

// BEGIN GENERATED by Scripts/equipment/refresh_export.py: do not edit by hand.
/// The refresh barbell's layers on one canvas: each rect is where that
/// image sits, in fractions of the canvas. Plates are at their loaded
/// places (45 on the shoulder, then 25, then 10, then the collar).
nonisolated enum RefreshArt {
    static let aspect: CGFloat = 3.09244
    static let bar = RefreshLayer(asset: "RefreshBar", rect: CGRect(x: 0.00906, y: 0.33333, width: 0.98188, height: 0.33333))
    /// 45, 25, 10, collar: back to front on the left, front to back on the right.
    static let left: [RefreshLayer] = [
        RefreshLayer(asset: "RefreshL45", rect: CGRect(x: 0.13949, y: 0.04202, width: 0.13496, height: 0.77591)),
        RefreshLayer(asset: "RefreshL25", rect: CGRect(x: 0.11957, y: 0.03641, width: 0.12319, height: 0.77311)),
        RefreshLayer(asset: "RefreshL10", rect: CGRect(x: 0.10598, y: 0.03361, width: 0.11685, height: 0.77311)),
        RefreshLayer(asset: "RefreshLCollar", rect: CGRect(x: 0.12681, y: 0.33333, width: 0.04167, height: 0.17927)),
    ]
    static let right: [RefreshLayer] = [
        RefreshLayer(asset: "RefreshR45", rect: CGRect(x: 0.72554, y: 0.18207, width: 0.13496, height: 0.77591)),
        RefreshLayer(asset: "RefreshR25", rect: CGRect(x: 0.75725, y: 0.19048, width: 0.12319, height: 0.77311)),
        RefreshLayer(asset: "RefreshR10", rect: CGRect(x: 0.77717, y: 0.19608, width: 0.11685, height: 0.77031)),
        RefreshLayer(asset: "RefreshRCollar", rect: CGRect(x: 0.83062, y: 0.48739, width: 0.04076, height: 0.18207)),
    ]
    /// How far a piece slides on or off, in fractions of the canvas.
    static let travelLeft = CGVector(dx: -0.06165, dy: -0.01474)
    static let travelRight = CGVector(dx: 0.06165, dy: 0.01474)
}
// END GENERATED

#Preview("Refresh barbell") {
    VStack(spacing: 24) {
        ForEach(0..<4, id: \.self) { (stage: Int) in
            RefreshBarbell(stage: stage)
        }
    }
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Color.black)
}
