import SwiftUI
import WidgetKit

// The Steps and Water tiles' drawing (steps-widget.html round 3 and 4,
// water-widget.html "Water styles"): the lanes and walker A, Hourly's bars,
// Stride's horizon, the water loop and its drop, the glasses, the step
// icon and the drop, and the tile's type. Every size is the mockup's at a
// 150 x 132 tile, times `k` for the tile as drawn, so the tile is the
// mockup scaled to the phone. The rules (where the tip is, what the words
// say, how many glasses) are in Shared/HomeTileRules.swift.
//
// The small Steps and Water widgets draw the same pieces at the widget's
// own sizes (k = 1, the widget palette below), so this file is compiled
// into the app and the widget extension. Every isolation is written out.

/// The tiles' colours (the mockups' `.tile.full`), and the widget's where
/// they differ (`.full`).
nonisolated enum TileInk {
    /// #151517: the in-app tile's surface.
    static let tile = Color(red: 0.082, green: 0.082, blue: 0.090)
    /// #2FD67B: emerald, the goal met.
    static let done = Color(red: 0.184, green: 0.839, blue: 0.482)
    /// #4AA3FF: water blue.
    static let water = Color(red: 0.290, green: 0.639, blue: 1.0)
    /// #303036: Track's empty lane on a tile.
    static let lane = Color(red: 0.188, green: 0.188, blue: 0.212)
    /// #8D8D94: plain words, the miles, the start tick, the flag before the goal.
    static let quiet = Color(red: 0.553, green: 0.553, blue: 0.580)
    /// #26262B: your usual day behind Hourly's bars.
    static let ghost = Color(red: 0.149, green: 0.149, blue: 0.169)
    /// #2C2C31: Stride's line and ticks, an hour still to come.
    static let off = Color(red: 0.173, green: 0.173, blue: 0.192)
    /// #55555C: an hour under 250 steps.
    static let low = Color(red: 0.333, green: 0.333, blue: 0.361)
    /// #1F2A36: the Loop's empty lane.
    static let waterLane = Color(red: 0.122, green: 0.165, blue: 0.212)
    /// #4B6178: the Loop's start tick.
    static let waterTick = Color(red: 0.294, green: 0.380, blue: 0.471)
    /// #36444F: an empty glass.
    static let glass = Color(red: 0.212, green: 0.267, blue: 0.310)
    /// #F4F4F5: the next glass, the add.
    static let next = Color(red: 0.957, green: 0.957, blue: 0.961)
    /// #22303F with #BFE0FF ink: the tile's "+12 oz" chip.
    static let chip = Color(red: 0.133, green: 0.188, blue: 0.247)
    static let chipInk = Color(red: 0.749, green: 0.878, blue: 1.0)

    // The Home Screen widget's palette (widgets.html `.full`).

    /// #0C0C0D: the widget's surface.
    static let widget = Color(red: 0.047, green: 0.047, blue: 0.051)
    /// #2E2E33: Track's empty lane on the widget.
    static let widgetLane = Color(red: 0.180, green: 0.180, blue: 0.200)
    /// #232327: your usual day on the widget.
    static let widgetGhost = Color(red: 0.137, green: 0.137, blue: 0.153)
    /// #2A2A2F: a segment, a line or an hour still to come on the widget.
    static let widgetOff = Color(red: 0.165, green: 0.165, blue: 0.184)
    /// #1D2733: the Loop's empty lane on the widget.
    static let widgetWaterLane = Color(red: 0.114, green: 0.153, blue: 0.200)
    /// #33414F: an empty glass on the widget.
    static let widgetGlass = Color(red: 0.200, green: 0.255, blue: 0.310)
    /// #B9B9BF: the second grey.
    static let second = Color(red: 0.725, green: 0.725, blue: 0.749)
}

/// The tiles' type: Unbounded Bold for the numbers, the system face for
/// the words, at the mockup's size times the tile's scale. Fixed sizes,
/// like a widget's: the tile is a picture of the day, read at a glance.
nonisolated enum TileType {
    /// The bundled face (Resources/Fonts), in the app and the widgets.
    static let fontName = "Unbounded-Bold"

    static func number(_ size: CGFloat) -> Font { .custom(fontName, fixedSize: size) }
    static func words(_ size: CGFloat, _ weight: Font.Weight = .medium) -> Font { .system(size: size, weight: weight) }

    /// A line of tile words: plain runs grey, bold runs white, the goal's
    /// words emerald (`.sent` in the mockups).
    static func text(_ words: TileWords, size: CGFloat, plain: Color = TileInk.quiet,
                     plainWeight: Font.Weight = .medium) -> Text {
        var out = AttributedString()
        for run in words.runs {
            var part = AttributedString(run.text)
            switch run.weight {
            case .plain:
                part.font = Font.system(size: size, weight: plainWeight)
                part.foregroundColor = plain
            case .bold:
                part.font = Font.system(size: size, weight: .semibold)
                part.foregroundColor = Color.white
            case .met:
                part.font = Font.system(size: size, weight: .semibold)
                part.foregroundColor = TileInk.done
            }
            out += part
        }
        return Text(out)
    }

    /// "58oz": the number in Unbounded with its unit at half size (`NUMW`).
    static func amount(_ number: String, unit: String, size: CGFloat, color: Color) -> Text {
        var n = AttributedString(number)
        n.font = Self.number(size)
        n.tracking = -0.045 * size
        n.foregroundColor = color
        var u = AttributedString("\u{200A}" + unit)
        u.font = Self.number(size * 0.5)
        u.tracking = -0.01 * size
        u.foregroundColor = color
        return Text(n + u)
    }

    /// "7.4K": Stride's number, the K at 42% (40% on the widget).
    static func short(_ number: String, suffix: String, size: CGFloat, color: Color,
                      tracking: CGFloat = -0.05, suffixScale: CGFloat = 0.42) -> Text {
        var n = AttributedString(number)
        n.font = Self.number(size)
        n.tracking = tracking * size
        n.foregroundColor = color
        guard !suffix.isEmpty else { return Text(n) }
        var s = AttributedString("\u{200A}" + suffix)
        s.font = Self.number(size * suffixScale)
        s.tracking = -0.013 * size
        s.foregroundColor = color
        return Text(n + s)
    }
}

// MARK: - Icons

/// The step icon: a solid white sneaker with the sole and two laces cut
/// out in the surface colour, on the 24 pt grid.
struct TileShoe: View {
    var size: CGFloat = 15
    var surface: Color = TileInk.tile
    var color: Color = .white

    var body: some View {
        Canvas { ctx, _ in
            var c = ctx
            c.scaleBy(x: size / 24, y: size / 24)
            let shoe = TileGlyph.shoe
            c.fill(shoe, with: .color(color))
            c.stroke(shoe, with: .color(color), style: StrokeStyle(lineWidth: 1.2, lineJoin: .round))
            c.stroke(TileGlyph.shoeSole, with: .color(surface), lineWidth: 1.7)
            c.stroke(TileGlyph.shoeLaces, with: .color(surface), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The drop: white with its highlight cut out (water-widget.html `DROPI`).
struct TileDrop: View {
    var size: CGFloat = 15
    var color: Color = .white
    var surface: Color = TileInk.tile

    var body: some View {
        Canvas { ctx, _ in
            var c = ctx
            c.scaleBy(x: size / 24, y: size / 24)
            c.fill(TileGlyph.drop, with: .color(color))
            c.stroke(TileGlyph.dropShine, with: .color(surface), style: StrokeStyle(lineWidth: 1.7, lineCap: .round))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The tile's name row: the icon and "Steps" or "Water", Semibold 13, white.
struct TileNameRow: View {
    enum Icon { case shoe, drop }
    let icon: Icon
    let title: String
    let k: CGFloat
    var iconSize: CGFloat = 15
    var textSize: CGFloat = 13
    var gap: CGFloat = 6

    var body: some View {
        HStack(spacing: gap * k) {
            switch icon {
            case .shoe: TileShoe(size: iconSize * k)
            case .drop: TileDrop(size: iconSize * k)
            }
            Text(title)
                .font(TileType.words(textSize * k, .semibold))
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .fixedSize()
        }
        .frame(height: (iconSize - 1) * k)
    }
}

// MARK: - The walker

nonisolated enum WalkerDraw {
    /// Draws walker A (or the upright one) with `transform` from grid
    /// units: the keyline in `surface` first, then the figure. No surface,
    /// no keyline (pull to refresh's walker, alone on his lane).
    static func draw(in ctx: GraphicsContext, transform: CGAffineTransform, phase: Double, pose: WalkerPose,
                     color: Color, surface: Color?, stroke: CGFloat = WalkerFigure.smallStroke) {
        let figure = WalkerFigure.limbs(phase: phase, pose: pose)
        var c = ctx
        c.concatenate(transform)
        let r = WalkerFigure.headRadius
        let h = figure.head
        func head(_ radius: CGFloat) -> Path {
            Path(ellipseIn: CGRect(x: h.x - radius, y: h.y - radius, width: radius * 2, height: radius * 2))
        }
        if let surface {
            c.stroke(figure.path, with: .color(surface),
                     style: StrokeStyle(lineWidth: stroke + WalkerFigure.haloStroke, lineCap: .round, lineJoin: .round))
            c.fill(head(r + WalkerFigure.haloHead), with: .color(surface))
        }
        c.stroke(figure.path, with: .color(color), style: StrokeStyle(lineWidth: stroke, lineCap: .round, lineJoin: .round))
        c.fill(head(r), with: .color(color))
    }
}

// MARK: - Track

/// Track's lanes (`track3`): the outer lane, the grey start tick and the
/// white arc of lap 1; one unbroken emerald ring at the goal; past it the
/// walked part of lap 2 in the inner lane, with no empty lane under it (a
/// finished lap 2 is an emerald ring). Walker A rides the tip, or the
/// runner dot with the walker off. The widget's lanes are its own corner
/// inset (`TrackMetrics.corners`, W2); the tile's are round.
struct StepsTrackArt: View {
    let progress: TrackProgress
    let metrics: TrackMetrics
    let k: CGFloat
    var walker = true
    var phase: Double = .pi / 2
    var pose: WalkerPose = .walk
    /// He walks the lap as the tile appears: through a corner he narrows
    /// and turns instead of snapping to the mirror.
    var turning = false
    var surface: Color = TileInk.tile
    /// The empty lane: #303036 on the tile, #2E2E33 on the widget.
    var lane: Color = TileInk.lane

    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.faceCornerRadius) private var faceCorner

    var body: some View {
        switch metrics.corners {
        case .circular: canvas
        case .container: concentric
        }
    }

    private var painter: TrackPainter {
        TrackPainter(progress: progress, metrics: metrics, k: k, walker: walker, phase: phase, pose: pose, turning: turning)
    }

    // MARK: The tile: round corners, one Canvas

    private var canvas: some View {
        let paint = painter
        return Canvas { ctx, size in
            let m = metrics
            let outer = m.loop(size: size)
            let inner = m.loop(size: size, inner: true)
            ctx.stroke(outer.path(), with: .color(lane), lineWidth: m.stroke)
            let tip: (point: CGPoint, angle: CGFloat)
            var half = m.stroke / 2
            if progress.lane == .outer, !progress.atGoal {
                paint.drawTick(in: ctx, size: size, color: TileInk.quiet)
                if progress.tip > 0 {
                    let walked = CGFloat(progress.tip) * outer.length
                    let fade = paint.fadeLength(walked: walked, loop: outer)
                    let path = outer.path(to: progress.tip)
                    if fade > 0.5 {
                        if walked - fade > 0.01 {
                            ctx.stroke(path.trimmedPath(from: fade / walked, to: 1), with: .color(.white), lineWidth: m.stroke)
                        }
                        paint.drawTrail(in: ctx, loop: outer, walked: walked, fade: fade)
                    } else {
                        ctx.stroke(path, with: .color(.white), lineWidth: m.stroke)
                    }
                }
                tip = outer.point(at: progress.tip)
            } else if progress.atGoal {
                ctx.stroke(outer.path(), with: .color(TileInk.done), lineWidth: m.stroke)
                tip = outer.point(at: 0)
            } else {
                ctx.stroke(outer.path(), with: .color(TileInk.done), lineWidth: m.stroke)
                // Lap 2: only what's walked; a finished lap 2 is emerald.
                if progress.innerDone {
                    ctx.stroke(inner.path(), with: .color(TileInk.done), lineWidth: m.laneStroke)
                }
                if progress.tip > 0 {
                    ctx.stroke(inner.path(to: progress.tip), with: .color(.white), lineWidth: m.laneStroke)
                }
                tip = inner.point(at: progress.tip)
                half = m.laneStroke / 2
            }
            paint.drawRunner(in: ctx, tip: tip, half: half, keyline: surface)
        }
        .accessibilityHidden(true)
    }

    // MARK: The widget: the container's corner, inset

    /// The lanes are the widget's own shape inset (`ContainerRelativeShape`),
    /// so the 4.5 pt gaps hold round the bend on any phone. The walked part
    /// is that lane shown through a mask cut along `TrackLoop`'s continuous
    /// lane (a few points wider than the lane, so a corner estimate a point
    /// off still shows the whole lane); the tick, the trail's fade and the
    /// walker ride that same loop. Tinted and clear Home Screens keep only
    /// each colour's opacity, so there the empty lane is 28% and a finished
    /// lap 55%, and the walker loses his keyline (it would print as ink).
    private var concentric: some View {
        let m = metrics
        let tinted = renderingMode != .fullColor
        let laneInk: Color = tinted ? Color.white.opacity(0.28) : lane
        let doneInk: Color = tinted ? Color.white.opacity(0.55) : TileInk.done
        let tickInk: Color = tinted ? Color.white.opacity(0.6) : TileInk.quiet
        let keyline: Color? = tinted ? nil : surface
        let lapOne = progress.lane == .outer && !progress.atGoal
        let onInner = progress.lane == .inner
        let corner = faceCorner
        let paint = painter
        return ZStack {
            ContainerRelativeShape().inset(by: m.inset)
                .stroke(lapOne ? laneInk : doneInk, lineWidth: m.stroke)
            if onInner && progress.innerDone {
                ContainerRelativeShape().inset(by: m.inset + m.lane)
                    .stroke(doneInk, lineWidth: m.laneStroke)
            }
            if lapOne {
                Canvas { ctx, size in paint.drawTick(in: ctx, size: size, color: tickInk) }
            }
            if (lapOne || onInner) && progress.tip > 0 {
                ContainerRelativeShape().inset(by: onInner ? m.inset + m.lane : m.inset)
                    .stroke(Color.white, lineWidth: onInner ? m.laneStroke : m.stroke)
                    .mask {
                        Canvas { ctx, size in
                            let loop = m.loop(size: size, inner: onInner, container: corner)
                            var path = loop.path(to: progress.tip)
                            if lapOne {
                                let walked = CGFloat(progress.tip) * loop.length
                                let fade = paint.fadeLength(walked: walked, loop: loop)
                                if fade > 0.5 {
                                    guard walked - fade > 0.01 else { return }
                                    path = path.trimmedPath(from: fade / walked, to: 1)
                                }
                            }
                            let width = (onInner ? m.laneStroke : m.stroke) + 4 * k
                            ctx.stroke(path, with: .color(.black), style: StrokeStyle(lineWidth: width, lineCap: .butt))
                        }
                    }
            }
            Canvas { ctx, size in
                let outer = m.loop(size: size, container: corner)
                let tip: (point: CGPoint, angle: CGFloat)
                var half = m.stroke / 2
                if lapOne {
                    if progress.tip > 0 {
                        let walked = CGFloat(progress.tip) * outer.length
                        let fade = paint.fadeLength(walked: walked, loop: outer)
                        if fade > 0.5 { paint.drawTrail(in: ctx, loop: outer, walked: walked, fade: fade) }
                    }
                    tip = outer.point(at: progress.tip)
                } else if progress.atGoal {
                    tip = outer.point(at: 0)
                } else {
                    tip = m.loop(size: size, inner: true, container: corner).point(at: progress.tip)
                    half = m.laneStroke / 2
                }
                paint.drawRunner(in: ctx, tip: tip, half: half, keyline: keyline)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Track's drawing steps, as plain values the Canvas closures can carry
/// (they run outside the main actor).
nonisolated struct TrackPainter: Sendable {
    let progress: TrackProgress
    let metrics: TrackMetrics
    let k: CGFloat
    let walker: Bool
    let phase: Double
    let pose: WalkerPose
    let turning: Bool

    /// The grey start tick across the outer lane at top centre.
    func drawTick(in ctx: GraphicsContext, size: CGSize, color: Color) {
        let m = metrics
        let tick = CGRect(x: size.width / 2 - 1.1 * k, y: m.inset - m.stroke / 2 - 1.5 * k,
                          width: 2.2 * k, height: m.stroke + 3 * k)
        ctx.fill(Path(roundedRect: tick, cornerRadius: 1.1 * k), with: .color(color))
    }

    /// How much of a short walk fades in from the tick (`TrackTrail`).
    func fadeLength(walked: CGFloat, loop: TrackLoop) -> CGFloat {
        walker ? TrackTrail.fade(walked: walked, figure: metrics.figure, lead: loop.lead) : 0
    }

    /// A short walk is his trail: it fades in from the tick, a wedge
    /// widening to the lane, and only the end near him is solid.
    func drawTrail(in ctx: GraphicsContext, loop: TrackLoop, walked: CGFloat, fade: CGFloat) {
        let m = metrics
        let start = loop.point(at: 0).point
        let end = TrackTrail.end(solid: walked - fade, figure: m.figure)
        let w0 = m.stroke * TrackTrail.startWidth / 2
        let w1 = m.stroke * end.width / 2
        // Half a point under the solid lane, so no seam shows where they meet.
        let x1 = start.x + fade + (walked - fade > 0.5 ? 0.5 * k : 0)
        var wedge = Path()
        wedge.move(to: CGPoint(x: start.x, y: start.y - w0))
        wedge.addLine(to: CGPoint(x: x1, y: start.y - w1))
        wedge.addLine(to: CGPoint(x: x1, y: start.y + w1))
        wedge.addLine(to: CGPoint(x: start.x, y: start.y + w0))
        wedge.closeSubpath()
        let trail = Gradient(stops: [
            .init(color: Color.white.opacity(TrackTrail.startOpacity), location: 0),
            .init(color: Color.white.opacity(0.5 * end.opacity), location: 0.6),
            .init(color: Color.white.opacity(end.opacity), location: 1),
        ])
        ctx.fill(wedge, with: .linearGradient(trail, startPoint: start,
                                              endPoint: CGPoint(x: start.x + fade, y: start.y)))
    }

    /// Walker A on the tip, drawn last over the tick and the walked lane,
    /// or the runner dot with the walker off.
    func drawRunner(in ctx: GraphicsContext, tip: (point: CGPoint, angle: CGFloat), half: CGFloat, keyline: Color?) {
        if walker {
            let shown: WalkerPose = progress.atGoal && pose != .stand ? .cheer : pose
            let at = metrics.riding(tip.point, heading: tip.angle)
            let t = WalkerFigure.onTrack(point: at, angle: tip.angle, height: metrics.figure, turning: turning)
            WalkerDraw.draw(in: ctx, transform: t, phase: phase, pose: shown, color: .white, surface: keyline)
        } else if !progress.atGoal {
            let r = half * 2 * 0.95
            let dot = Path(ellipseIn: CGRect(x: tip.point.x - r, y: tip.point.y - r, width: r * 2, height: r * 2))
            if let keyline { ctx.stroke(dot, with: .color(keyline), lineWidth: 2 * k) }
            ctx.fill(dot, with: .color(.white))
        }
    }
}

extension EnvironmentValues {
    /// The corner of the surface the app's widget gallery draws a face on
    /// (`FaceSurface`), so the walker's lane matches the drawn one exactly.
    /// Nil on a Home Screen, where the system's container is the corner and
    /// `TrackMetrics.containerRadius(for:)` stands in for the walker.
    @Entry var faceCornerRadius: CGFloat? = nil
}

// MARK: - Hourly

/// Hourly's bars (`sky2`), `height` tall plus the dot's row under them.
struct HourlyBarsArt: View {
    let bars: HourlyBars
    let met: Bool
    let height: CGFloat
    let k: CGFloat
    /// Between bars: 2.2 on the small sizes, 3 on the medium widget's 306.
    var gap: CGFloat? = nil
    var ghost: Color = TileInk.ghost
    var off: Color = TileInk.off

    var body: some View {
        Canvas { ctx, size in
            let n = bars.values.count
            guard n > 0 else { return }
            let h = height
            let g = gap ?? 2.2 * k
            let bw = max(0.5, (size.width - CGFloat(n - 1) * g) / CGFloat(n))
            let rx = min(1.6 * k, bw / 2)
            let scale = CGFloat(max(1, bars.scale))
            for i in 0..<n {
                let x = CGFloat(i) * (bw + g)
                if let usual = bars.usual {
                    let gh = min(h, max(2 * k, CGFloat(usual[i]) / scale * h))
                    ctx.fill(Path(roundedRect: CGRect(x: x, y: h - gh, width: bw, height: gh), cornerRadius: rx),
                             with: .color(ghost))
                } else if i > bars.now {
                    ctx.fill(Path(roundedRect: CGRect(x: x, y: h - 2 * k, width: bw, height: 2 * k), cornerRadius: k),
                             with: .color(off))
                }
                let v = bars.values[i]
                if i <= bars.now, v > 0 || i == bars.now {
                    let bh = min(h, max(2 * k, CGFloat(v) / scale * h))
                    let ink: Color
                    if let hit = bars.hit, i >= hit {
                        ink = TileInk.done
                    } else {
                        ink = v >= HourlyBars.busyHour ? .white : TileInk.low
                    }
                    ctx.fill(Path(roundedRect: CGRect(x: x, y: h - bh, width: bw, height: bh), cornerRadius: rx),
                             with: .color(ink))
                }
                if i == bars.now, !met {
                    let r = 1.7 * k
                    ctx.fill(Path(ellipseIn: CGRect(x: x + bw / 2 - r, y: h + 4.6 * k - r, width: r * 2, height: r * 2)),
                             with: .color(.white))
                }
            }
        }
        .frame(height: height + 7 * k)
        .accessibilityHidden(true)
    }
}

// MARK: - Stride

/// Stride's horizon (`horizon2`): the line, the quarter ticks, the walked
/// part, the flag at the goal and the walker on the line.
struct StrideArt: View {
    let horizon: StrideHorizon
    /// The line's length.
    let width: CGFloat
    let walkerHeight: CGFloat
    let k: CGFloat
    var walker = true
    var phase: Double = .pi / 2
    var pose: WalkerPose = .walk
    var surface: Color = TileInk.tile
    var off: Color = TileInk.off

    var body: some View {
        let ly = walkerHeight + 3 * k
        // The flag stands above the line and its cloth flies past the
        // line's end: the canvas has room for both, outside the layout.
        let top = 8 * k
        let right = 16 * k
        Canvas { ctx, size in
            ctx.translateBy(x: 0, y: top)
            let w = size.width - right
            let ink: Color = horizon.met ? TileInk.done : .white
            ctx.fill(Path(roundedRect: CGRect(x: 0, y: ly - k, width: w, height: 2 * k), cornerRadius: k), with: .color(off))
            if !horizon.met {
                for f in [0.25, 0.5, 0.75] {
                    let x = CGFloat(f) * horizon.flagX - k
                    ctx.fill(Path(roundedRect: CGRect(x: x, y: ly - 4 * k, width: 2 * k, height: 8 * k), cornerRadius: k),
                             with: .color(off))
                }
            }
            ctx.fill(Path(roundedRect: CGRect(x: 0, y: ly - 1.5 * k, width: horizon.walkedX, height: 3 * k), cornerRadius: 1.5 * k),
                     with: .color(ink))
            var flag = ctx
            flag.translateBy(x: horizon.flagX - 1.6 * k, y: ly - 18.4 * k)
            flag.scaleBy(x: k, y: k)
            let flagInk: Color = horizon.met ? TileInk.done : TileInk.quiet
            flag.stroke(TileGlyph.flagPole, with: .color(flagInk), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            flag.fill(TileGlyph.flagCloth, with: .color(flagInk))
            flag.stroke(TileGlyph.flagCloth, with: .color(flagInk), style: StrokeStyle(lineWidth: 1, lineJoin: .round))
            let y = ly - walkerHeight / 2 - 0.6 * k
            if walker {
                let x = horizon.cheers ? horizon.walkedX - 12 * k : horizon.walkedX
                let t = WalkerFigure.upright(center: CGPoint(x: x, y: y), height: walkerHeight)
                WalkerDraw.draw(in: ctx, transform: t, phase: phase, pose: horizon.cheers ? .cheer : pose,
                                color: ink, surface: surface)
            } else {
                let r = 3 * k
                let dot = Path(ellipseIn: CGRect(x: horizon.walkedX - r, y: ly - r, width: r * 2, height: r * 2))
                ctx.stroke(dot, with: .color(surface), lineWidth: 2 * k)
                ctx.fill(dot, with: .color(ink))
            }
        }
        .frame(width: width + right, height: ly + 4 * k + top)
        .padding(.top, -top)
        .padding(.trailing, -right)
        .accessibilityHidden(true)
    }
}

// MARK: - Loop

/// Water's Loop (`waterTrack`): Track's lanes in water blue, a white drop
/// riding the tip, round end first, emerald at the goal, past it the
/// walked part of lap 2 inside with no empty lane under it. On the widget
/// the lanes are its own corner inset, as Track's (W2).
struct WaterLoopArt: View {
    let progress: TrackProgress
    let metrics: TrackMetrics
    let k: CGFloat
    var surface: Color = TileInk.tile
    /// The empty lane: #1F2A36 on the tile, #1D2733 on the widget.
    var lane: Color = TileInk.waterLane

    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.faceCornerRadius) private var faceCorner

    var body: some View {
        switch metrics.corners {
        case .circular: canvas
        case .container: concentric
        }
    }

    private var canvas: some View {
        let paint = LoopPainter(metrics: metrics, k: k)
        return Canvas { ctx, size in
            let m = metrics
            let outer = m.loop(size: size)
            let inner = m.loop(size: size, inner: true)
            ctx.stroke(outer.path(), with: .color(lane), lineWidth: m.stroke)
            let tip: (point: CGPoint, angle: CGFloat)
            if progress.lane == .outer, !progress.atGoal {
                paint.drawTick(in: ctx, size: size, color: TileInk.waterTick)
                if progress.tip > 0 {
                    ctx.stroke(outer.path(to: progress.tip), with: .color(TileInk.water), lineWidth: m.stroke)
                }
                tip = outer.point(at: progress.tip)
            } else if progress.atGoal {
                ctx.stroke(outer.path(), with: .color(TileInk.done), lineWidth: m.stroke)
                tip = outer.point(at: 0)
            } else {
                ctx.stroke(outer.path(), with: .color(TileInk.done), lineWidth: m.stroke)
                // Lap 2: only what's drunk; a finished lap 2 is emerald.
                if progress.innerDone {
                    ctx.stroke(inner.path(), with: .color(TileInk.done), lineWidth: m.laneStroke)
                }
                if progress.tip > 0 {
                    ctx.stroke(inner.path(to: progress.tip), with: .color(TileInk.water), lineWidth: m.laneStroke)
                }
                tip = inner.point(at: progress.tip)
            }
            paint.drawDrop(in: ctx, tip: tip, keyline: surface)
        }
        .accessibilityHidden(true)
    }

    /// As `StepsTrackArt.concentric`: the container's own lanes, the drunk
    /// part shown through a mask along the continuous loop, the tinted inks.
    private var concentric: some View {
        let m = metrics
        let tinted = renderingMode != .fullColor
        let laneInk: Color = tinted ? Color.white.opacity(0.28) : lane
        let doneInk: Color = tinted ? Color.white.opacity(0.55) : TileInk.done
        let tickInk: Color = tinted ? Color.white.opacity(0.6) : TileInk.waterTick
        let drunk: Color = tinted ? Color.white : TileInk.water
        let keyline: Color? = tinted ? nil : surface
        let lapOne = progress.lane == .outer && !progress.atGoal
        let onInner = progress.lane == .inner
        let corner = faceCorner
        let paint = LoopPainter(metrics: metrics, k: k)
        return ZStack {
            ContainerRelativeShape().inset(by: m.inset)
                .stroke(lapOne ? laneInk : doneInk, lineWidth: m.stroke)
            if onInner && progress.innerDone {
                ContainerRelativeShape().inset(by: m.inset + m.lane)
                    .stroke(doneInk, lineWidth: m.laneStroke)
            }
            if lapOne {
                Canvas { ctx, size in paint.drawTick(in: ctx, size: size, color: tickInk) }
            }
            if (lapOne || onInner) && progress.tip > 0 {
                ContainerRelativeShape().inset(by: onInner ? m.inset + m.lane : m.inset)
                    .stroke(drunk, lineWidth: onInner ? m.laneStroke : m.stroke)
                    .mask {
                        Canvas { ctx, size in
                            let path = m.loop(size: size, inner: onInner, container: corner).path(to: progress.tip)
                            let width = (onInner ? m.laneStroke : m.stroke) + 4 * k
                            ctx.stroke(path, with: .color(.black), style: StrokeStyle(lineWidth: width, lineCap: .butt))
                        }
                    }
            }
            Canvas { ctx, size in
                let tip: (point: CGPoint, angle: CGFloat)
                if lapOne {
                    tip = m.loop(size: size, container: corner).point(at: progress.tip)
                } else if progress.atGoal {
                    tip = m.loop(size: size, container: corner).point(at: 0)
                } else {
                    tip = m.loop(size: size, inner: true, container: corner).point(at: progress.tip)
                }
                paint.drawDrop(in: ctx, tip: tip, keyline: keyline)
            }
        }
        .accessibilityHidden(true)
    }
}

/// The Loop's drawing steps, as plain values the Canvas closures can carry.
nonisolated struct LoopPainter: Sendable {
    let metrics: TrackMetrics
    let k: CGFloat

    func drawTick(in ctx: GraphicsContext, size: CGSize, color: Color) {
        let m = metrics
        let tick = CGRect(x: size.width / 2 - 1.1 * k, y: m.inset - m.stroke / 2 - 1.5 * k,
                          width: 2.2 * k, height: m.stroke + 3 * k)
        ctx.fill(Path(roundedRect: tick, cornerRadius: 1.1 * k), with: .color(color))
    }

    /// The drop: round end on the lane and leading, the tail behind, cut
    /// out of the lanes by a keyline in the surface colour.
    func drawDrop(in ctx: GraphicsContext, tip: (point: CGPoint, angle: CGFloat), keyline: Color?) {
        let s = metrics.drop / 13.2
        var c = ctx
        c.translateBy(x: tip.point.x, y: tip.point.y)
        c.rotate(by: .radians(Double(tip.angle) - .pi / 2))
        c.scaleBy(x: s, y: s)
        c.translateBy(x: -12, y: -14.7)
        let drop = TileGlyph.drop
        if let keyline {
            c.fill(drop, with: .color(keyline))
            c.stroke(drop, with: .color(keyline), style: StrokeStyle(lineWidth: 3.4 * k / s, lineJoin: .round))
        }
        c.fill(drop, with: .color(.white))
    }
}

// MARK: - Glasses

/// Glasses (`glasses`): one glass per drink, tapered, a heavy base, filled
/// blue with a light meniscus; the next one to fill white with a "+";
/// all emerald at the goal. `rowHeight` tall per row.
struct GlassesArt: View {
    let plan: GlassPlan
    /// Today and the goal in the display unit.
    let amount: Double
    let goal: Double
    let rowHeight: CGFloat
    let k: CGFloat
    /// An empty glass: #36444F on the tile, #33414F on the widget.
    var empty: Color = TileInk.glass

    var body: some View {
        let rg = 4 * k
        let total = CGFloat(plan.rows) * rowHeight + CGFloat(plan.rows - 1) * rg
        Canvas { ctx, size in
            let gap = 3.6 * k
            let cols = max(1, plan.columns)
            let met = amount >= goal
            let gw = min(rowHeight * 0.78, (size.width - CGFloat(cols - 1) * gap) / CGFloat(cols))
            let next = met ? nil : plan.next(amount: amount, goal: goal)
            for i in 0..<plan.count {
                let row = i / cols, col = i % cols
                let f = plan.fill(i, amount: amount)
                let last = i == plan.count - 1
                let sc = last ? CGFloat(plan.lastScale) : 1
                let h = rowHeight * sc
                let ww = gw * (0.6 + 0.4 * sc)
                let x = CGFloat(col) * (gw + gap) + (gw - ww) / 2
                let y0 = CGFloat(row) * (rowHeight + rg) + (rowHeight - h)
                let isNext = i == next
                let ins = ww * 0.14
                let bh = max(2 * k, h * 0.13)
                let yb = y0 + h - 0.8 * k
                let yt = yb - bh
                let top = y0 + 0.8 * k
                func xl(_ t: CGFloat) -> CGFloat { x + 0.75 * k + ins * t }
                func xr(_ t: CGFloat) -> CGFloat { x + ww - 0.75 * k - ins * t }
                let tt = (yt - top) / max(0.001, yb - top)
                let full = f >= 1 - 1e-9
                let ink: Color = met ? TileInk.done : full ? TileInk.water : isNext ? TileInk.next : empty
                var cup = Path()
                cup.move(to: CGPoint(x: xl(0), y: top))
                cup.addLine(to: CGPoint(x: xr(0), y: top))
                cup.addLine(to: CGPoint(x: xr(tt), y: yt))
                cup.addLine(to: CGPoint(x: xl(tt), y: yt))
                cup.closeSubpath()
                if f > 0 {
                    let level = yt - (yt - top - 1.4 * k) * CGFloat(f)
                    var water = ctx
                    water.clip(to: cup)
                    water.fill(Path(CGRect(x: x, y: level, width: ww, height: h)), with: .color(met ? TileInk.done : TileInk.water))
                    water.fill(Path(CGRect(x: x, y: level, width: ww, height: 1.1 * k)),
                               with: .color(Color.white.opacity(met ? 0.35 : 0.45)))
                }
                var base = Path()
                base.move(to: CGPoint(x: xl(tt), y: yt))
                base.addLine(to: CGPoint(x: xr(tt), y: yt))
                base.addLine(to: CGPoint(x: xr(1), y: yb))
                base.addLine(to: CGPoint(x: xl(1), y: yb))
                base.closeSubpath()
                ctx.fill(base, with: .color(ink.opacity(isNext || met || full ? 1 : 0.9)))
                var outline = Path()
                outline.move(to: CGPoint(x: xl(0), y: top))
                outline.addLine(to: CGPoint(x: xr(0), y: top))
                outline.addLine(to: CGPoint(x: xr(1), y: yb))
                outline.addLine(to: CGPoint(x: xl(1), y: yb))
                outline.closeSubpath()
                ctx.stroke(outline, with: .color(ink), style: StrokeStyle(lineWidth: (isNext ? 1.6 : 1.3) * k, lineJoin: .round))
                if isNext {
                    let cx = x + ww / 2, cy = (yt + top) / 2 + 0.3 * k
                    let a = min(ww * 0.26, 3.2 * k, h * 0.18)
                    var plus = Path()
                    plus.move(to: CGPoint(x: cx - a, y: cy))
                    plus.addLine(to: CGPoint(x: cx + a, y: cy))
                    plus.move(to: CGPoint(x: cx, y: cy - a))
                    plus.addLine(to: CGPoint(x: cx, y: cy + a))
                    ctx.stroke(plus, with: .color(TileInk.next), style: StrokeStyle(lineWidth: 1.6 * k, lineCap: .round))
                }
            }
        }
        .frame(height: total)
        .accessibilityHidden(true)
    }
}

// MARK: - The chip

/// "+12 oz": your drink as the tile's chip, #22303F with #BFE0FF ink,
/// shrinking to fit (`TCHIP`).
struct TileDrinkChip: View {
    let text: String
    let k: CGFloat
    var height: CGFloat = 26
    var size: CGFloat = 12
    var padding: CGFloat = 8
    var maxWidth: CGFloat = 62
    var alignment: Alignment = .trailing

    var body: some View {
        Text(text)
            .font(TileType.words(size * k, .semibold))
            .foregroundStyle(TileInk.chipInk)
            .lineLimit(1)
            .minimumScaleFactor(9.5 / size)
            .padding(.horizontal, padding * k)
            .frame(height: height * k)
            .background(TileInk.chip, in: .capsule)
            .frame(maxWidth: maxWidth * k, alignment: alignment)
    }
}

// MARK: - Tight words

extension Text {
    /// Words set closer than the font does (`tracking` under zero), the last
    /// letter left as it is. Tracking takes its room after every letter, the
    /// last one too, so a word tracked whole gets a box narrower than its
    /// ink and the last letter's edge is cut off. The app and the widgets
    /// both use it.
    nonisolated static func tight(_ words: String, _ tracking: CGFloat) -> Text {
        guard tracking < 0, let last = words.last else { return Text(verbatim: words).tracking(tracking) }
        let head = Text(verbatim: String(words.dropLast())).tracking(tracking)
        return Text("\(head)\(Text(verbatim: String(last)))")
    }
}
