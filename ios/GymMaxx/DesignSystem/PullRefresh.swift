import SwiftUI
import UIKit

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
// Where it sits comes from measured geometry, not a guess at the safe area.
// The gap is the strip the pull opens: from where the content rests (the
// scroll view's own top content inset, from onScrollGeometryChange) down to
// where the content's top is now. The overlay is laid out in the scroll
// view's frame (checked against its container size), so that inset is in
// the overlay's space. Three lower bounds keep it out from under the status
// bar and Dynamic Island even if a measure is off: the window's top safe
// area (UIKit), SwiftUI's safe area for the overlay, and 0. The bar is
// scaled to fit inside the gap, below a margin that clears the stack's top
// edge fade, with room for the lift; until it fits at 0.7 it isn't drawn.
// Launch with -refreshDebug to outline the measured gap and the bar's box.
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

/// What the modifier reads from the scroll view. Every field is constant
/// while scrolling normally, so the action only fires near the top.
nonisolated struct RefreshMeasure: Equatable, Sendable {
    /// How far the content is pulled past its resting place.
    var pull: CGFloat = 0
    /// The scroll view's top content inset: where the content rests.
    var inset: CGFloat = 0
    /// The scroll view's height, to check the overlay shares its frame.
    var container: CGFloat = 0
}

struct BruutRefresh: ViewModifier {
    let action: () async -> Void

    /// Pull that arms a refresh: the white plates go on, one haptic.
    static let lock: CGFloat = 116
    /// Pull at which the coral plates go on.
    static let coralAt: CGFloat = 92
    /// A pair that's on stays on until the pull drops this far below its mark.
    static let slack: CGFloat = 8
    /// Clear space above the bar in the gap: clears the stack's top edge
    /// fade (EdgeFades, the status bar plus 10 pt) with a little to spare.
    static let topMargin: CGFloat = 14
    /// Clear space between the bar and the content below it.
    static let bottomMargin: CGFloat = 8
    /// The refreshing lift, in points. Room for it is always kept.
    static let lift: CGFloat = 5
    /// Smallest scale the bar is drawn at; it fades in from here to `shown`.
    static let smallest: CGFloat = 0.7
    static let shown: CGFloat = 0.82
    /// Shortest time the bar stays up, so a fast reload still reads.
    static let minimum: Double = 0.9
    /// UI tests and checks: outline the measured gap and the bar's box.
    static let debug: Bool = ProcessInfo.processInfo.arguments.contains("-refreshDebug")

    /// Space held open at the top while the action runs: the full-size bar,
    /// its lift and the margins.
    static var hold: CGFloat { (RefreshBarbell.height + topMargin + bottomMargin + lift).rounded(.up) }

    @State private var pull: CGFloat = 0
    /// The content's resting top inset, measured while not refreshing.
    @State private var restInset: CGFloat = 0
    @State private var container: CGFloat = 0
    /// The window's top safe area (status bar, Dynamic Island), in global points.
    @State private var statusBottom: CGFloat = 0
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
            .onScrollGeometryChange(for: RefreshMeasure.self) { (geo: ScrollGeometry) -> RefreshMeasure in
                RefreshMeasure(pull: max(0, -(geo.contentOffset.y + geo.contentInsets.top)),
                               inset: geo.contentInsets.top,
                               container: geo.containerSize.height)
            } action: { (_: RefreshMeasure, value: RefreshMeasure) in
                measured(value)
            }
            .onScrollPhaseChange { (old: ScrollPhase, new: ScrollPhase) in
                dragging = (new == .interacting)
                if new == .interacting { statusBottom = Self.windowTopInset() }
                let released: Bool = (old == .interacting) && (new != .interacting)
                if released && (stage == 2) && !refreshing { start() }
            }
            .overlay(alignment: .top) { indicator }
            .onAppear { statusBottom = Self.windowTopInset() }
    }

    // MARK: Where

    /// The top safe-area inset of the window this app shows in.
    static func windowTopInset() -> CGFloat {
        let scenes: [UIWindowScene] = UIApplication.shared.connectedScenes.compactMap { (scene: UIScene) -> UIWindowScene? in
            scene as? UIWindowScene
        }
        for scene in scenes {
            if let window = scene.keyWindow { return window.safeAreaInsets.top }
        }
        return scenes.first?.windows.first?.safeAreaInsets.top ?? 0
    }

    private func measured(_ m: RefreshMeasure) {
        container = m.container
        // while refreshing the inset includes the held space: keep the rest
        if !refreshing && !leaving { restInset = m.inset }
        pulled(m.pull)
    }

    /// The top of the gap, in the overlay's space: where the content rests,
    /// never above the status bar or the overlay's own safe area.
    private func gapTop(frame: CGRect, safeTop: CGFloat) -> CGFloat {
        let status: CGFloat = statusBottom - frame.minY
        let aligned: Bool = (container > 1) && (abs(frame.height - container) < 1.5)
        let rest: CGFloat = aligned ? restInset : 0
        return max(max(rest, status), max(safeTop, 0))
    }

    // MARK: Indicator

    private var indicator: some View {
        GeometryReader { (proxy: GeometryProxy) in
            let frame: CGRect = proxy.frame(in: .global)
            let top: CGFloat = gapTop(frame: frame, safeTop: proxy.safeAreaInsets.top)
            ZStack(alignment: .topLeading) {
                if Self.debug { debugOutline(top: top, width: proxy.size.width) }
                barbell(top: top, width: proxy.size.width)
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
        }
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

    @ViewBuilder private func debugOutline(top: CGFloat, width: CGFloat) -> some View {
        let gap: CGFloat = refreshing ? Self.hold : pull
        let look: Look = Self.look(gap: gap, refreshing: refreshing, reduceMotion: reduceMotion)
        let boxWidth: CGFloat = RefreshBarbell.width * look.scale
        let boxHeight: CGFloat = RefreshBarbell.height * look.scale
        Rectangle()
            .stroke(Color.blue, lineWidth: 1)
            .frame(width: width, height: max(0, gap))
            .offset(y: top)
        Rectangle()
            .stroke(Color.green, lineWidth: 1)
            .frame(width: boxWidth, height: boxHeight)
            .offset(x: (width - boxWidth) / 2, y: top + look.center - boxHeight / 2)
    }

    /// Where and how big the bar is for a gap: scaled to fit between the
    /// margins with the lift's room kept above, centred in what's left.
    struct Look {
        let scale: CGFloat
        let opacity: Double
        /// The bar's centre, from the top of the gap, at rest (not lifted).
        let center: CGFloat
    }

    static func look(gap: CGFloat, refreshing: Bool, reduceMotion: Bool) -> Look {
        let height: CGFloat = RefreshBarbell.height
        let room: CGFloat = gap - topMargin - bottomMargin - lift
        let fit: CGFloat = min(1, max(0, room / height))
        let center: CGFloat = topMargin + lift + room / 2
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
    static let width: CGFloat = 160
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
    static let aspect: CGFloat = 2.09150
    static let bar = RefreshLayer(asset: "RefreshBar", rect: CGRect(x: 0.02500, y: 0.40305, width: 0.95000, height: 0.19608))
    static let coralLeft = RefreshLayer(asset: "RefreshCoralLeft", rect: CGRect(x: 0.10833, y: 0.05664, width: 0.09271, height: 0.88889))
    static let coralRight = RefreshLayer(asset: "RefreshCoralRight", rect: CGRect(x: 0.79896, y: 0.05664, width: 0.09271, height: 0.88889))
    static let whiteLeft = RefreshLayer(asset: "RefreshWhiteLeft", rect: CGRect(x: 0.04063, y: 0.19608, width: 0.07500, height: 0.60784))
    static let whiteRight = RefreshLayer(asset: "RefreshWhiteRight", rect: CGRect(x: 0.88438, y: 0.19608, width: 0.07500, height: 0.61002))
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
