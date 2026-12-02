import SwiftUI

// Pull to refresh with the rendered barbell.
//
// The indicator is Bruut's barbell glyph made real: a short knurled steel
// bar seen exactly side-on, a coral plate and a smaller off-white plate each
// side, rendered in Blender (Scripts/equipment/refresh_bar.py) and lit for
// where it lives, from the top of a black screen. It comes in layers: the
// bare bar, the coral plates, the white plates.
//
// Pulling: the bare bar appears once it fits, growing to full size with the
// pull; the coral plates slide on, then the white plates, which arm the
// refresh with one mechanical haptic. Refreshing: the space stays open and
// the bar does a slow, small lift. Done: the bar settles, fades, and the
// space closes. Reduce Motion: the loaded bar at full size, still, fading.
//
// Never clipped: the bar sits in the gap between the safe area (status bar,
// Dynamic Island) and the content, and is scaled to fit inside it, with room
// for the lift; while it can't fit at a readable size it isn't drawn.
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

    /// Pull that arms a refresh: the white plates go on, one haptic.
    static let lock: CGFloat = 92
    /// Pull at which the coral plates go on.
    static let coralAt: CGFloat = 64
    /// A pair that's on stays on until the pull drops this far below its mark.
    static let slack: CGFloat = 8
    /// Clear space above and below the bar inside the gap.
    static let margin: CGFloat = 6
    /// The refreshing lift, in points. Room for it is always kept.
    static let lift: CGFloat = 5
    /// Smallest scale the bar is drawn at; it fades in from here to `shown`.
    static let smallest: CGFloat = 0.72
    static let shown: CGFloat = 0.84
    /// Shortest time the bar stays up, so a fast reload still reads.
    static let minimum: Double = 0.9

    /// Space held open at the top while the action runs: the full-size bar,
    /// its lift and a margin either side.
    static var hold: CGFloat { (RefreshBarbell.height + 2 * margin + lift).rounded(.up) + 1 }

    @State private var pull: CGFloat = 0
    @State private var stage: Int = 0
    @State private var refreshing = false
    @State private var dragging = false
    @State private var lifted = false
    @State private var dimmed = false
    @State private var leaving = false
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
                if released && (stage == 2) && !refreshing { start() }
            }
            .overlay(alignment: .top) { indicator }
    }

    // MARK: Indicator

    /// The overlay reaches up under the status bar only to measure it: the
    /// content rests at the top safe-area inset, so the gap starts there.
    private var indicator: some View {
        GeometryReader { (proxy: GeometryProxy) in
            barbell(top: proxy.safeAreaInsets.top, width: proxy.size.width)
        }
        .ignoresSafeArea(.container, edges: .top)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func barbell(top: CGFloat, width: CGFloat) -> some View {
        let gap: CGFloat = refreshing ? Self.hold : pull
        let look: Look = Self.look(gap: gap, refreshing: refreshing, reduceMotion: reduceMotion)
        if look.opacity > 0.001 {
            let fade: Double = (dimmed ? 0.5 : 1) * (leaving ? 0 : 1)
            RefreshBarbell(stage: reduceMotion ? 2 : stage)
                .scaleEffect(look.scale * (leaving ? 0.92 : 1))
                .offset(y: lifted ? -Self.lift : 0)
                .opacity(look.opacity * fade)
                .position(x: width / 2, y: top + look.center)
        }
    }

    /// Where and how big the bar is for a gap: scaled to fit between the
    /// margins with the lift's room kept above, centred in what's left.
    struct Look: Equatable {
        let scale: CGFloat
        let opacity: Double
        /// The bar's centre, from the top of the gap, at rest (not lifted).
        let center: CGFloat
    }

    static func look(gap: CGFloat, refreshing: Bool, reduceMotion: Bool) -> Look {
        let height: CGFloat = RefreshBarbell.height
        let room: CGFloat = gap - 2 * margin - lift
        let fit: CGFloat = min(1, max(0, room / height))
        let center: CGFloat = (gap + lift) / 2
        // the held space always fits the full-size bar
        if refreshing { return Look(scale: 1, opacity: 1, center: center) }
        if reduceMotion {
            // no growing: full size once it fits, faded in by the pull
            guard room >= height else { return Look(scale: 1, opacity: 0, center: center) }
            let opacity: CGFloat = min(1, 0.35 + (room - height) / 14)
            return Look(scale: 1, opacity: Double(opacity), center: center)
        }
        guard fit >= smallest else { return Look(scale: fit, opacity: 0, center: center) }
        let opacity: CGFloat = min(1, (fit - smallest) / (shown - smallest))
        return Look(scale: fit, opacity: Double(opacity), center: center)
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
        if next == 2 { EquipmentMotion.clunk(45) }
        let animation: Animation? = EquipmentMotion.animation(EquipmentMotion.plateSlide, reduceMotion: reduceMotion)
        withAnimation(animation) { stage = next }
    }

    /// The pairs on at this pull: 0 (the bare bar), 1 (coral), 2 (white too: armed).
    static func pairs(at pull: CGFloat, current: Int) -> Int {
        let marks: [CGFloat] = [coralAt, lock]
        var result: Int = 0
        for (index, mark) in marks.enumerated() {
            let threshold: CGFloat = (index < current) ? (mark - slack) : mark
            if pull >= threshold { result = index + 1 }
        }
        return result
    }

    private func unload() {
        var quiet = Transaction()
        quiet.disablesAnimations = true
        withTransaction(quiet) {
            stage = 0
            leaving = false
        }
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
            // settle: the bar comes down with a small stop
            withAnimation(.spring(duration: 0.35, bounce: 0.25)) {
                lifted = false
                dimmed = false
            }
            try? await Task.sleep(for: .milliseconds(300))
            // fade out in place first, so nothing is left to overlap the
            // content as the space closes
            withAnimation(.easeOut(duration: 0.18)) { leaving = true }
            try? await Task.sleep(for: .milliseconds(180))
            withAnimation(.spring(duration: 0.4, bounce: 0)) { refreshing = false }
            try? await Task.sleep(for: .milliseconds(450))
            if !dragging && (pull < 1) {
                unload()
            } else {
                var quiet = Transaction()
                quiet.disablesAnimations = true
                withTransaction(quiet) { leaving = false }
            }
        }
    }
}

// MARK: - The barbell

/// The rendered barbell with `stage` pairs on: 0 the bare bar, 1 the coral
/// plates, 2 the white plates too. Plates slide along the bar as `stage`
/// changes; under Reduce Motion they fade.
struct RefreshBarbell: View {
    /// Size on screen at scale 1; the height follows the render.
    static let width: CGFloat = 112
    static var height: CGFloat { width / RefreshArt.aspect }

    let stage: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let size = CGSize(width: Self.width, height: Self.height)
        // The plates never overlap each other in this view, only the bar.
        ZStack(alignment: .topLeading) {
            RefreshPiece(layer: RefreshArt.bar, canvas: size)
            piece(RefreshArt.coralLeft, on: stage >= 1, slide: -RefreshArt.coralTravel, size: size)
            piece(RefreshArt.coralRight, on: stage >= 1, slide: RefreshArt.coralTravel, size: size)
            piece(RefreshArt.whiteLeft, on: stage >= 2, slide: -RefreshArt.whiteTravel, size: size)
            piece(RefreshArt.whiteRight, on: stage >= 2, slide: RefreshArt.whiteTravel, size: size)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    @ViewBuilder private func piece(_ layer: RefreshLayer, on: Bool, slide: CGFloat, size: CGSize) -> some View {
        if on {
            RefreshPiece(layer: layer, canvas: size)
                .transition(slideOn(slide * size.width))
        }
    }

    /// On and off along the bar from past its end, fading as it goes.
    private func slideOn(_ dx: CGFloat) -> AnyTransition {
        if reduceMotion { return AnyTransition.opacity }
        return AnyTransition.offset(x: dx, y: 0).combined(with: .opacity)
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
/// image sits, in fractions of the canvas, plates at their loaded places.
nonisolated enum RefreshArt {
    static let aspect: CGFloat = 2.08696
    static let bar = RefreshLayer(asset: "RefreshBar", rect: CGRect(x: 0.02381, y: 0.39752, width: 0.95238, height: 0.20497))
    static let coralLeft = RefreshLayer(asset: "RefreshCoralLeft", rect: CGRect(x: 0.10714, y: 0.05280, width: 0.09524, height: 0.89441))
    static let coralRight = RefreshLayer(asset: "RefreshCoralRight", rect: CGRect(x: 0.79762, y: 0.05280, width: 0.09524, height: 0.89441))
    static let whiteLeft = RefreshLayer(asset: "RefreshWhiteLeft", rect: CGRect(x: 0.03869, y: 0.19255, width: 0.07887, height: 0.61491))
    static let whiteRight = RefreshLayer(asset: "RefreshWhiteRight", rect: CGRect(x: 0.88244, y: 0.19255, width: 0.07887, height: 0.61491))
    /// How far each plate slides on from past the sleeve end, in fractions
    /// of the canvas width (outward on each side).
    static let coralTravel: CGFloat = 0.20732
    static let whiteTravel: CGFloat = 0.12173
}
// END GENERATED

#Preview("Refresh barbell") {
    VStack(spacing: 24) {
        ForEach(0..<3, id: \.self) { (stage: Int) in
            RefreshBarbell(stage: stage)
        }
    }
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Color.black)
}
