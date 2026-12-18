import SwiftUI
import UIKit

// Pull to refresh, the pulley (build 27, mockups/brainstorm-b27/round3b,
// replacing the walker).
//
// A lat machine's top pulley hangs centred under the Dynamic Island, seen
// from the seat on its edge; its braided cable comes down behind it, over
// the wheel and straight down to a straight lat bar whose grips rest on the
// page's top edge, so the page is the handle. As you pull, the cable pays
// out and the wheel's notches run with it (the wheel turns by exactly the
// cable's travel); the bar swings a little as a damped pendulum. At the
// threshold (100 pt of content travel) the wheel clicks half a notch, the
// bar jolts, the cable brightens, with one soft haptic; dropping 8 pt back
// disarms it. Let go armed and the gap holds at 76 pt while the page does
// slow reps (0.7 s down, a beat, 0.8 s up, 9 pt deep). Done: an emerald tick
// grows over the hub, and after 0.45 s the page springs shut. Reduce Motion:
// no swing, click, jolt or reps; the art fades in with the pull, loading is
// an opacity pulse, the tick fades in. Every number is `RefreshWalk`'s; the
// renders are Equipment.xcassets' Refresh* (Blender, round 3b).
//
// The content follows the finger through the scroll view's own rubber
// band; this only reads the scroll view (onScrollGeometryChange and
// onScrollPhaseChange), so it never fights the scroll, and it holds space
// (a top content margin) only while refreshing. The reps move the page by
// an offset on top of that.
//
// Where it sits comes from measured geometry, not a guess at the safe area.
// The gap is the strip the pull opens: from where the content rests (the
// scroll view's own top content inset) down to where the content's top is
// now. Three lower bounds keep it out from under the status bar and the
// Dynamic Island even if a measure is off: the window's top safe area
// (UIKit), SwiftUI's safe area for the overlay, and 0. The drawing is
// clipped to the gap and the page's edge, and on a phone with the island
// never above 50 pt. Launch with -refreshDebug to outline the measured gap.
// The screenshot walk stages exact frames with -refreshStage
// (`RefreshWalk.staged`, UI tests only).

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

    /// Pull to refresh with the pulley. Apply it to a ScrollView; `action`
    /// runs once per pull, and the gap stays open until it returns (and at
    /// least `RefreshWalk.minimum`). `surface` is what's behind the gap:
    /// the day's wash (Home, Train, Progress) or flat black (Health, Steps).
    func bruutRefresh(on surface: RefreshSurface = .wash, _ action: @escaping () async -> Void) -> some View {
        modifier(BruutRefresh(surface: surface, action: action))
    }
}

/// What's behind the gap. The renders read on both; kept so each page says
/// what it has.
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
    static let debug: Bool = Motion.uiTesting && ProcessInfo.processInfo.arguments.contains("-refreshDebug")

    /// The screenshot walk's frame: `-refreshStage rest|pull|threshold|loading|done`,
    /// with `-refreshPull <pt>` and `-refreshAge <s>`. UI tests only.
    static let stage: (phase: RefreshWalk.Phase, gap: CGFloat)? = {
        guard Motion.uiTesting else { return nil }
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
    static let forcedReduceMotion: Bool = Motion.uiTesting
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
    /// The page's rep offset while something moves (`RefreshWalk.bob`).
    @State private var rep: CGFloat = 0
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
            // The walk's staged pull: the content moved down as a pull
            // moves it; and the rep, ready jolt or last rep.
            .offset(y: Self.stagedOffset + (moving ? rep : RefreshWalk.bob(look(at: .now).phase, reduceMotion: reduceMotion)))
            // The reps move the page by an offset only: the page stays out
            // of the timeline, which runs only while something moves on its
            // own and writes the one number.
            .background {
                if moving {
                    TimelineView(.animation(minimumInterval: nil, paused: false)) { timeline in
                        Color.clear
                            .onChange(of: timeline.date, initial: true) { (_: Date, date: Date) in
                                rep = RefreshWalk.bob(look(at: date).phase, reduceMotion: reduceMotion)
                            }
                    }
                    .accessibilityHidden(true)
                }
            }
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
            let loaded = loadingSince.map { doneSince.timeIntervalSince($0) } ?? 0
            var gap = RefreshWalk.doneGap(age: age)
            // Closing: never below the content, wherever the scroll view has it.
            if !refreshing { gap = min(gap, pull) }
            return (.done(age: age, loaded: loaded), gap)
        }
        if let loadingSince {
            let armedFor = armedAt.map { now.timeIntervalSince($0) }
            return (.loading(age: now.timeIntervalSince(loadingSince), armedFor: armedFor), RefreshWalk.hold)
        }
        let armedFor: Double? = armed ? armedAt.map { now.timeIntervalSince($0) } : nil
        return (.pulling(gap: pull, armedFor: armedFor), pull)
    }

    /// The timeline runs while something moves on its own: the click and
    /// swing, the reps, the tick and the close. A pull alone redraws with
    /// the pull.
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
                RefreshPulleyArt(frame: RefreshWalk.frame(now.phase, gap: now.gap, reduceMotion: reduceMotion),
                                 top: top, gap: now.gap, clipTop: max(top, edge), reduceMotion: reduceMotion,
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
            // Done: the tick over the hub, then the page springs shut.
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

/// One frame of the pulley, its cable and the lat bar, in a full-size canvas
/// over the scroll view: clipped to the gap down to the page's edge (and
/// under 50 pt with the island).
private struct RefreshPulleyArt: View {
    let frame: RefreshWalk.Frame
    let top: CGFloat
    let gap: CGFloat
    let clipTop: CGFloat
    var reduceMotion = false
    var debug = false

    var body: some View {
        let f: RefreshWalk.Frame = frame
        let top: CGFloat = top
        let gap: CGFloat = gap
        let clipTop: CGFloat = clipTop
        let rm: Bool = reduceMotion
        let debug: Bool = debug
        let n: Int = f.wheelFrame
        let wheel: Image = Image("RefreshPulley" + (n < 10 ? "0" : "") + String(n))
        let green: Color = BruutColor.green
        let onGreen: Color = BruutColor.onGreen
        let bar: Image = Image("RefreshLatBar")
        let cable: Image = Image("RefreshCable")
        Canvas { (ctx: inout GraphicsContext, size: CGSize) in
            if debug {
                ctx.stroke(Path(CGRect(x: 0, y: top, width: size.width, height: max(0, gap))), with: .color(.blue), lineWidth: 1)
            }
            guard f.opacity > 0.001 else { return }
            let bottom: CGFloat = top + f.page + RefreshWalk.overlap
            guard bottom > clipTop else { return }
            ctx.clip(to: Path(CGRect(x: 0, y: clipTop, width: size.width, height: bottom - clipTop)))
            ctx.opacity = f.opacity
            let cx: CGFloat = size.width / 2
            let axle: CGFloat = top + RefreshWalk.axle
            let hang: CGFloat = top + f.hang
            // The cable coming down behind the pulley, out of the top.
            Self.cable(&ctx, cable, x: cx, from: clipTop - 2, to: axle, travel: f.cable, bright: f.bright)
            // The bar, swinging on the end of the cable.
            var hung = ctx
            hung.translateBy(x: cx, y: hang)
            hung.rotate(by: .radians(f.swing))
            let w: CGFloat = RefreshWalk.barSize.width, h: CGFloat = RefreshWalk.barSize.height
            hung.draw(bar, in: CGRect(x: -w / 2, y: -RefreshWalk.barHang, width: w, height: h))
            // The pulley, its notches turned by the cable's travel.
            let p: CGSize = RefreshWalk.pulleySize
            ctx.draw(wheel, in: CGRect(x: cx - p.width / 2, y: top + RefreshWalk.pulleyTop,
                                                           width: p.width, height: p.height))
            // The cable leaving the front of the wheel, straight down to the bar.
            Self.cable(&ctx, cable, x: cx, from: axle, to: hang + 0.5, travel: f.cable, bright: f.bright)
            // Done: the emerald tick over the hub.
            if f.tick > 0 {
                let r: CGFloat = RefreshWalk.tickRadius * CGFloat(RefreshWalk.tickScale(f.tick, reduceMotion: rm))
                var t = ctx
                t.opacity *= min(1, f.tick * 2)
                t.fill(Path(ellipseIn: CGRect(x: cx - r, y: axle - r, width: 2 * r, height: 2 * r)), with: .color(green))
                var check = Path()
                check.move(to: CGPoint(x: cx - r * 0.4, y: axle + r * 0.03))
                check.addLine(to: CGPoint(x: cx - r * 0.09, y: axle + r * 0.35))
                check.addLine(to: CGPoint(x: cx + r * 0.43, y: axle - r * 0.32))
                t.stroke(check, with: .color(onGreen),
                         style: StrokeStyle(lineWidth: r * 0.24, lineCap: .round, lineJoin: .round))
            }
        }
    }

    /// A straight run of the braided cable: the rendered tile repeated,
    /// moved `travel` along its length; the ready flash brightens it.
    nonisolated private static func cable(_ ctx: inout GraphicsContext, _ cable: Image, x: CGFloat, from y0: CGFloat, to y1: CGFloat,
                              travel: CGFloat, bright: Double) {
        let length: CGFloat = y1 - y0
        guard length > 0 else { return }
        let w: CGFloat = RefreshWalk.cableWidth, tile: CGFloat = RefreshWalk.cableTile
        ctx.drawLayer { (layer: inout GraphicsContext) in
            layer.clip(to: Path(CGRect(x: x - w / 2 - 0.5, y: y0, width: w + 1, height: length)))
            if bright > 0 { layer.addFilter(.brightness(bright * 0.35)) }
            let image: GraphicsContext.ResolvedImage = layer.resolve(cable)
            let offset: CGFloat = (travel.truncatingRemainder(dividingBy: tile) + tile).truncatingRemainder(dividingBy: tile)
            var t: CGFloat = offset - tile
            while t < length {
                layer.draw(image, in: CGRect(x: x - w / 2, y: y0 + t, width: w, height: tile + 0.3))
                t += tile
            }
        }
    }
}

#Preview("Refresh pulley") {
    VStack(spacing: 0) {
        ForEach(["pull", "threshold", "loading", "done"], id: \.self) { (name: String) in
            if let s = RefreshWalk.staged(name) {
                RefreshPulleyArt(frame: RefreshWalk.frame(s.phase, gap: s.gap, reduceMotion: false),
                                 top: 0, gap: s.gap, clipTop: 0)
                    .frame(width: 402, height: 130)
            }
        }
    }
    .background(Color.black)
}
