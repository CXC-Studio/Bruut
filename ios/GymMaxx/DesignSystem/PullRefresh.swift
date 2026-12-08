import SwiftUI
import UIKit

// Pull to refresh, W1 · Walker (DESIGN.md "Pull to refresh",
// design/bruut-ahead/pull-to-refresh.png).
//
// The Steps tile's walker (WalkerFigure, drawn by WalkerDraw: one walker in
// the app) walks a short lane in the tile's own look as you pull: a grey
// track, white progress, a grey finish tick. He walks at the progress tip,
// his feet planted on the lane (`RefreshWalk.strideGround`), and the lane
// is progress, not steps, so it reads the same on every tab. At the
// threshold (100 pt of content travel) the tick lights, the lane thickens,
// he hops and stands, with one soft haptic; dropping 8 pt back disarms it.
// Let go armed and the gap holds at 76 pt: he walks back to the middle and
// walks in place on a treadmill moving at his walking speed. Done: he
// cheers with a small springy hop, the lane turns green, and after 0.45 s
// the gap closes on a critically damped spring. Reduce Motion: he stands
// at the progress tip, the lane still fills, loading is an opacity pulse,
// no hop or cheer. Every number is `RefreshWalk`'s.
//
// The content follows the finger through the scroll view's own rubber
// band; this only reads the scroll view (onScrollGeometryChange and
// onScrollPhaseChange), so it never fights the scroll, and it holds space
// (a top content margin) only while refreshing.
//
// Where it sits comes from measured geometry, not a guess at the safe area.
// The gap is the strip the pull opens: from where the content rests (the
// scroll view's own top content inset) down to where the content's top is
// now. Three lower bounds keep it out from under the status bar and the
// Dynamic Island even if a measure is off: the window's top safe area
// (UIKit), SwiftUI's safe area for the overlay, and 0. The drawing is
// clipped to the gap, so it never overlaps the content, and on a phone
// with the island never above 50 pt. Launch with -refreshDebug to outline
// the measured gap. The screenshot walk stages exact frames with
// -refreshStage (`RefreshWalk.staged`, UI tests only).

/// How much of the page's Start slot shows while a pull is open, shared
/// from `BruutRefresh` to the slot (`refreshSlot()`), so only the slot
/// redraws as the pull moves.
@Observable
final class RefreshSlot {
    var opacity: Double = 1
}

extension View {
    /// The page's Start slot under a pull to refresh: it fades out as the
    /// pull's gap opens (pushed down beside the nav it would show as white
    /// bars), stays out while the gap is held for loading and comes back as
    /// the page settles. It takes taps only when fully back, which is as soon
    /// as the page is at rest. A fade in place: nothing moves, Reduce Motion
    /// or not. Outside a `bruutRefresh` it's the slot as it is.
    func refreshSlot() -> some View {
        modifier(RefreshSlotFade())
    }

    /// Pull to refresh with the walker. Apply it to a ScrollView; `action`
    /// runs once per pull, and the gap stays open until it returns (and at
    /// least `RefreshWalk.minimum`). `surface` is what's behind the gap:
    /// the day's wash (Home, Train, Progress) or flat black (Health, Steps).
    func bruutRefresh(on surface: RefreshSurface = .wash, _ action: @escaping () async -> Void) -> some View {
        modifier(BruutRefresh(surface: surface, action: action))
    }
}

/// What's behind the gap: the lane's greys differ, the ink is white on both.
nonisolated enum RefreshSurface: Sendable {
    case wash, black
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

private struct RefreshSlotFade: ViewModifier {
    @Environment(RefreshSlot.self) private var slot: RefreshSlot?

    func body(content: Content) -> some View {
        let shown: Double = slot?.opacity ?? 1
        content
            .opacity(shown)
            .allowsHitTesting(shown > 0.99)
    }
}

struct BruutRefresh: ViewModifier {
    let surface: RefreshSurface
    let action: () async -> Void

    /// UI tests and checks: outline the measured gap.
    static let debug: Bool = ProcessInfo.processInfo.arguments.contains("-refreshDebug")

    /// The screenshot walk's frame: `-refreshStage rest|pull|threshold|loading|done`,
    /// with `-refreshPull <pt>` and `-refreshAge <s>`. UI tests only.
    static let stage: (phase: RefreshWalk.Phase, gap: CGFloat)? = {
        guard ProcessInfo.processInfo.arguments.contains("-uiTesting") else { return nil }
        let d = UserDefaults.standard
        guard let name = d.string(forKey: "refreshStage") else { return nil }
        let pull: CGFloat? = d.object(forKey: "refreshPull") != nil ? CGFloat(d.double(forKey: "refreshPull")) : nil
        let age: Double? = d.object(forKey: "refreshAge") != nil ? d.double(forKey: "refreshAge") : nil
        return RefreshWalk.staged(name, pull: pull, age: age)
    }()

    /// A staged frame that holds the gap open as loading does.
    private static var stageHolds: Bool {
        guard let staged = Self.stage else { return false }
        if case .pulling = staged.phase { return false }
        return true
    }

    /// Reduce Motion for the screenshot walk's Reduce Motion frames.
    static let forcedReduceMotion: Bool = ProcessInfo.processInfo.arguments.contains("-uiTesting")
        && ProcessInfo.processInfo.arguments.contains("-reduceMotion")

    @State private var pull: CGFloat = 0
    /// The content's resting top inset, measured while not refreshing.
    @State private var restInset: CGFloat = 0
    @State private var container: CGFloat = 0
    /// The window's top safe area (status bar, Dynamic Island), in global points.
    @State private var statusBottom: CGFloat = 0
    @State private var dragging = false
    @State private var armed = false
    @State private var armedAt: Date?
    /// The gap is held open (a top content margin).
    @State private var refreshing = BruutRefresh.stageHolds
    @State private var loadingSince: Date?
    @State private var doneSince: Date?
    /// The page's Start slot, faded with the gap (`refreshSlot()`).
    @State private var slot = RefreshSlot()
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    private var reduceMotion: Bool { systemReduceMotion || Self.forcedReduceMotion }

    func body(content: Content) -> some View {
        content
            .environment(slot)
            .contentMargins(.top, heldMargin, for: .scrollContent)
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
                if released { letGo() }
            }
            // The walk's staged pull: the content moved down as a pull moves it.
            .offset(y: Self.stagedOffset)
            .overlay(alignment: .top) { indicator }
            .onAppear {
                statusBottom = Self.windowTopInset()
                // The walk's staged frame: the slot as that moment has it.
                if let staged = Self.stage {
                    var holding = false
                    if case .loading = staged.phase { holding = true }
                    slot.opacity = RefreshWalk.slotOpacity(gap: staged.gap, holding: holding)
                }
            }
    }

    /// The space held over the content: the hold while refreshing; in the
    /// walk's staged loading and done frames, that moment's gap, so a frame
    /// of the gap closing shows the content on its way back up.
    private var heldMargin: CGFloat {
        if let staged = Self.stage { return Self.stageHolds ? staged.gap : 0 }
        return refreshing ? RefreshWalk.hold : 0
    }

    /// How far a staged pull moves the content (0 outside the walk).
    private static var stagedOffset: CGFloat {
        guard let staged = Self.stage, !stageHolds else { return 0 }
        return staged.gap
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
        if !refreshing { restInset = m.inset }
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

    /// The phase and the gap at `now`.
    private func look(at now: Date) -> (phase: RefreshWalk.Phase, gap: CGFloat) {
        if let staged = Self.stage { return staged }
        if let doneSince {
            let age = now.timeIntervalSince(doneSince)
            var gap = RefreshWalk.doneGap(age: age)
            // Closing: never below the content, wherever the scroll view has it.
            if !refreshing { gap = min(gap, pull) }
            return (.done(age: age), gap)
        }
        if let loadingSince {
            let armedFor = armedAt.map { now.timeIntervalSince($0) }
            return (.loading(age: now.timeIntervalSince(loadingSince), armedFor: armedFor), RefreshWalk.hold)
        }
        let armedFor: Double? = armed ? armedAt.map { now.timeIntervalSince($0) } : nil
        return (.pulling(gap: pull, armedFor: armedFor), pull)
    }

    /// The timeline runs while something moves on its own: the hop, the
    /// treadmill, the cheer and the close. A pull alone redraws with the pull.
    private var moving: Bool {
        guard Self.stage == nil, !Motion.uiTesting else { return false }
        return armed || refreshing || (loadingSince != nil) || (doneSince != nil)
    }

    private var indicator: some View {
        GeometryReader { (proxy: GeometryProxy) in
            let frame: CGRect = proxy.frame(in: .global)
            let top: CGFloat = gapTop(frame: frame, safeTop: proxy.safeAreaInsets.top)
            // With the Dynamic Island nothing above 50 pt (the window's top
            // inset is the island's bottom plus a little).
            let edge: CGFloat = statusBottom > 40 ? RefreshWalk.edge - frame.minY : -CGFloat.infinity
            TimelineView(.animation(minimumInterval: nil, paused: !moving)) { timeline in
                let now: (phase: RefreshWalk.Phase, gap: CGFloat) = look(at: timeline.date)
                RefreshWalkerArt(frame: RefreshWalk.frame(now.phase, gap: now.gap, reduceMotion: reduceMotion),
                                 top: top, gap: now.gap, clipTop: max(top, edge), surface: surface,
                                 debug: Self.debug)
                    .frame(width: proxy.size.width, height: proxy.size.height)
            }
        }
        // The scroll view runs under the status bar and its insets are from
        // its own top: the reader must start there too, not at the safe area.
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: Pull

    private func pulled(_ value: CGFloat) {
        pull = value
        guard Self.stage == nil, !refreshing, loadingSince == nil else { return }
        // The slot follows the finger: out over the first 24 pt of pull.
        let shown: Double = RefreshWalk.slotOpacity(gap: value, holding: false)
        if shown != slot.opacity { slot.opacity = shown }
        if !dragging {
            // Back at rest without a refresh: ready for the next pull.
            if value < 1, armed { disarm() }
            return
        }
        let next: Bool = RefreshWalk.armed(pull: value, was: armed)
        guard next != armed else { return }
        if next {
            armed = true
            armedAt = .now
            Feel.refreshArmed()
        } else {
            disarm()
        }
    }

    private func disarm() {
        armed = false
        armedAt = nil
    }

    // MARK: Refresh

    /// Let go: armed starts the refresh; otherwise the pull just settles back.
    private func letGo() {
        guard Self.stage == nil, !refreshing, loadingSince == nil else { return }
        if armed { start() }
    }

    private func start() {
        let began: Date = .now
        loadingSince = began
        slot.opacity = 0
        withAnimation(.spring(response: RefreshWalk.settleResponse, dampingFraction: RefreshWalk.settleDamping)) {
            refreshing = true
        }
        let words: String = "Refreshing"
        AccessibilityNotification.Announcement(words).post()
        Task {
            await action()
            let left: Double = RefreshWalk.minimum - Date.now.timeIntervalSince(began)
            if left > 0 { try? await Task.sleep(for: .seconds(left)) }
            // Done: he cheers, the lane turns green, then the gap closes.
            doneSince = .now
            try? await Task.sleep(for: .seconds(RefreshWalk.confirm))
            withAnimation(.spring(response: RefreshWalk.closeResponse, dampingFraction: 1)) { refreshing = false }
            // The page settling: the slot fades back in once the closing gap
            // is under its 24 pt (0.15 s into the close), so it never shows
            // pushed down beside the nav.
            try? await Task.sleep(for: .milliseconds(RefreshWalk.slotBackAfter))
            withAnimation(.easeOut(duration: 0.2)) { slot.opacity = 1 }
            try? await Task.sleep(for: .milliseconds(700 - RefreshWalk.slotBackAfter))
            loadingSince = nil
            doneSince = nil
            disarm()
        }
    }
}

// MARK: - The drawing

/// One frame of the walker on his lane, in a full-size canvas over the
/// scroll view: clipped to the gap (and under 50 pt with the island).
private struct RefreshWalkerArt: View {
    let frame: RefreshWalk.Frame
    let top: CGFloat
    let gap: CGFloat
    let clipTop: CGFloat
    let surface: RefreshSurface
    var debug = false

    var body: some View {
        let f: RefreshWalk.Frame = frame
        let top: CGFloat = top
        let gap: CGFloat = gap
        let clipTop: CGFloat = clipTop
        let track: Color = surface == .wash ? Color.black.opacity(0.26) : Color.white.opacity(0.16)
        let grey: Color = surface == .wash ? Color.black.opacity(0.45) : Color.white.opacity(0.4)
        let ink: Color = Color.white.mix(with: Sprint.done, by: f.green, in: .device)
        let debug: Bool = debug
        Canvas { (ctx: inout GraphicsContext, size: CGSize) in
            if debug {
                ctx.stroke(Path(CGRect(x: 0, y: top, width: size.width, height: max(0, gap))), with: .color(.blue), lineWidth: 1)
            }
            guard f.opacity > 0.001 else { return }
            let bottom: CGFloat = top + gap
            guard bottom > clipTop else { return }
            ctx.clip(to: Path(CGRect(x: 0, y: clipTop, width: size.width, height: bottom - clipTop)))
            ctx.opacity = f.opacity
            let cx: CGFloat = size.width / 2
            let y: CGFloat = top + f.laneY
            let x0: CGFloat = cx - RefreshWalk.laneHalf
            let x1: CGFloat = cx + RefreshWalk.laneHalf
            var line = Path()
            line.move(to: CGPoint(x: x0, y: y))
            line.addLine(to: CGPoint(x: x1, y: y))
            ctx.stroke(line, with: .color(track), style: StrokeStyle(lineWidth: f.laneStroke, lineCap: .round))
            if let phase = f.dashPhase {
                ctx.stroke(line, with: .color(ink),
                           style: StrokeStyle(lineWidth: f.laneStroke, lineCap: .round, dash: RefreshWalk.dash, dashPhase: phase))
            } else if f.fill > 0 {
                var done = Path()
                done.move(to: CGPoint(x: x0, y: y))
                done.addLine(to: CGPoint(x: x0 + (x1 - x0) * f.fill, y: y))
                ctx.stroke(done, with: .color(ink), style: StrokeStyle(lineWidth: f.laneStroke, lineCap: .round))
            }
            let tick = CGRect(x: x1 - RefreshWalk.tickWidth / 2, y: y - RefreshWalk.tickHeight / 2,
                              width: RefreshWalk.tickWidth, height: RefreshWalk.tickHeight)
            ctx.fill(Path(roundedRect: tick, cornerRadius: RefreshWalk.tickWidth / 2), with: .color(f.tickLit ? ink : grey))
            let t: CGAffineTransform = RefreshWalk.walkerTransform(x: cx + f.walkerX, feet: top + f.feetY)
            WalkerDraw.draw(in: ctx, transform: t, phase: f.stride, pose: f.pose, color: .white, surface: nil)
        }
    }
}

#Preview("Refresh walker") {
    VStack(spacing: 0) {
        ForEach(["pull", "threshold", "loading", "done"], id: \.self) { (name: String) in
            if let s = RefreshWalk.staged(name) {
                RefreshWalkerArt(frame: RefreshWalk.frame(s.phase, gap: s.gap, reduceMotion: false),
                                 top: 0, gap: s.gap, clipTop: 0, surface: .black)
                    .frame(width: 393, height: 120)
            }
        }
    }
    .background(Color.black)
}
