import SwiftUI
import WidgetKit

// The pieces every Bruut widget and the Live Activity are built from, on
// the round-2 grid (widget-research.md, lib2.cjs): the red BRUUT
// wordmark and the 48 pt header, the red icon mark where the name can't
// fit, the near-black card, full-bleed state bands with a second signal
// for the colourless modes, the solid glyph set, the workout track and the
// plates. Sizes are the spec's, in points.

typealias WS = WidgetStyle

// MARK: - Modes

/// How the surface draws colour: full colour, accented (tinted or clear
/// Home Screen: everything white, opacity kept), or vibrant (Lock Screen,
/// StandBy at night: brightness only).
enum InkMode {
    case full, accented, vibrant

    init(_ mode: WidgetRenderingMode) {
        if mode == .fullColor {
            self = .full
        } else if mode == .accented {
            self = .accented
        } else {
            self = .vibrant
        }
    }

    var isFull: Bool { self == .full }

    /// A state colour or its ink, as this mode can show it.
    func color(_ c: Color) -> Color { isFull ? c : .white }
    /// A secondary grey: opaque on the Lock Screen, as the HIG asks.
    var grey: Color { self == .vibrant ? WS.vibrantGrey : WS.muted }
}

// MARK: - Marks


/// The red wordmark at a cap height. Accented screens draw it white
/// (accentable), the Lock Screen and StandBy at night in an opaque grey;
/// `ink` puts it in one colour where red can't be used.
struct MarkView: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    var height: CGFloat = WS.mark
    var ink: Color? = nil

    var body: some View {
        let mode = InkMode(renderingMode)
        let color = ink ?? (mode == .full ? WS.red : mode == .accented ? Color.white : WS.vibrantGrey)
        BruutMark()
            .fill(color, style: FillStyle(eoFill: true))
            .frame(width: height * BruutMark.aspect, height: height)
            .widgetAccentable()
            .accessibilityLabel("Bruut")
    }
}

/// The red icon mark alone.
struct IconMarkView: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    var height: CGFloat = WS.iconMark
    var ink: Color? = nil

    var body: some View {
        let mode = InkMode(renderingMode)
        IconMark()
            .fill(ink ?? (mode == .full ? WS.red : Color.white))
            .frame(width: height * IconMark.aspect, height: height)
            .widgetAccentable()
            .accessibilityLabel("Bruut")
    }
}

// MARK: - Header

/// A header's size: Home widgets (every size the same, 48 pt) or the Live
/// Activity banner (36 pt). `.small` is the Home size, kept for callers.
enum HeaderSize { case medium, small, live }

/// The header every card shares: the red BRUUT mark left, a caps tag
/// (and anything else) right, a hairline under it when the body is black.
/// It always sits on the black strip, never on a band.
struct CardHeader<Trailing: View>: View {
    var size: HeaderSize = .medium
    var line = true
    @ViewBuilder var trailing: Trailing

    var body: some View {
        let live = size == .live
        HStack(spacing: 8) {
            MarkView(height: live ? WS.markLive : WS.mark)
            Spacer(minLength: 8)
            trailing
        }
        .padding(.horizontal, live ? WS.marginLive : WS.margin)
        .frame(height: live ? WS.headerLive : WS.header)
        .overlay(alignment: .bottom) {
            if line { WS.hairline.frame(height: 0.5) }
        }
    }
}

/// The header's tag: display caps at the mark's cap height.
struct TagText: View {
    let text: String
    var size: CGFloat = WS.tag
    var color: Color = .white

    var body: some View {
        Text(text.uppercased())
            .font(WS.display(size, .heavy))
            .tracking(size * 0.02)
            .monospacedDigit()
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }
}

/// Labels: 11 pt semibold caps, +6%.
struct LabelText: View {
    let text: String
    var color: Color = WS.muted

    init(_ text: String, color: Color = WS.muted) {
        self.text = text
        self.color = color
    }

    var body: some View {
        Text(text.uppercased())
            .font(WS.label())
            .tracking(WS.labelTracking())
            .foregroundStyle(color)
            .lineLimit(1)
    }
}

/// Display type: titles and hero numbers, on the seven steps.
struct DisplayText: View {
    let text: String
    var size: CGFloat
    var weight: Font.Weight? = nil
    var color: Color = .white

    init(_ text: String, size: CGFloat, weight: Font.Weight? = nil, color: Color = .white) {
        self.text = text
        self.size = size
        self.weight = weight
        self.color = color
    }

    var body: some View {
        let base = Text(text.uppercased())
            .font(WS.display(size, weight))
            .monospacedDigit()
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .contentTransition(.numericText())
        if size >= WS.d44 {
            // Heroes sit on a 0.8 line height, as the spec draws them: caps
            // and figures have no descenders, so the box hugs the glyphs.
            base.fixedSize(horizontal: false, vertical: true).frame(height: size * 0.8)
        } else {
            base
        }
    }
}

/// Text: 15 or 13, one line, names truncate at the tail.
struct BodyText: View {
    let text: String
    var size: CGFloat = WS.t13
    var weight: Font.Weight = .medium
    var color: Color = WS.muted

    init(_ text: String, size: CGFloat = WS.t13, weight: Font.Weight = .medium, color: Color = WS.muted) {
        self.text = text
        self.size = size
        self.weight = weight
        self.color = color
    }

    var body: some View {
        Text(text)
            .font(WS.text(size, weight))
            .monospacedDigit()
            .foregroundStyle(color)
            .lineLimit(1)
            .truncationMode(.tail)
    }
}

// MARK: - Card

/// The near-black card with a faint warm falloff from the top left: depth
/// without glow. It's the container background, so iOS can swap it.
struct CardBackground: View {
    var body: some View {
        ZStack {
            WS.card
            RadialGradient(colors: [Color(red: 0.478, green: 0.424, blue: 0.369).opacity(0.22), .clear],
                           center: .topLeading, startRadius: 0, endRadius: 320)
        }
    }
}

// MARK: - Round 3: the state language

/// The states a widget can show. One word colour and one mark each.
enum WidgetStateKind { case open, trained, record, rest, deload, ready, hold, backOff, streak }

/// The one place a state's colour is decided.
enum StateTint {
    static func color(_ k: WidgetStateKind) -> Color {
        switch k {
        case .open: .white
        case .trained, .ready, .streak: WS.green
        case .record: WS.gold
        case .rest, .deload: WS.steelInk
        case .hold, .backOff: WS.amber
        }
    }

    /// The disc's glyph for a state with no progress.
    static func glyph(_ k: WidgetStateKind) -> String {
        switch k {
        case .rest: "moon"
        case .deload: "bars"
        case .ready: "gauge2"
        case .hold: "pause"
        case .backOff: "gauge0"
        case .streak: "chev"
        case .record: "plate"
        case .open, .trained: "check"
        }
    }
}

/// What sits in the one mark slot: a ring for progress that closes, a
/// glyph on a 14% disc for a state without progress, the plate for a record.
enum SlotMark {
    case ring(progress: Double, value: String? = nil, unit: String? = nil)
    case disc(WidgetStateKind)
    case plate
}

struct SlotMarkView: View {
    let mark: SlotMark
    var diameter: CGFloat

    var body: some View {
        switch mark {
        case .ring(let p, let v, let u): ProgressRingMark(progress: p, value: v, unit: u, diameter: diameter)
        case .disc(let k): DiscMark(kind: k, diameter: diameter)
        case .plate: PlateMark(diameter: diameter)
        }
    }
}

/// The closing ring (the app's ProgressRing at widget sizes): stroke 11% of
/// the diameter, square ends, from 12 o'clock; green arc on white 10%. A
/// numeral inside while open, the stroked check once closed.
struct ProgressRingMark: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    let progress: Double
    var value: String? = nil
    var unit: String? = nil
    var diameter: CGFloat

    /// The clamped fraction a ring draws: 0 to 1, a bad value as 0.
    static func fraction(_ p: Double) -> Double { p.isFinite ? min(1, max(0, p)) : 0 }

    var body: some View {
        let mode = InkMode(renderingMode)
        let d = diameter
        let line = d * 0.11
        let f = Self.fraction(progress)
        let arc: Color = mode.isFull ? WS.green : .white
        let trackColor: Color = mode == .full ? WS.ringTrack : (mode == .accented ? Color.white.opacity(0.22) : WS.vibrantDim)
        ZStack {
            Circle().stroke(trackColor, lineWidth: line)
            Circle()
                .trim(from: 0, to: f)
                .stroke(arc, style: StrokeStyle(lineWidth: line, lineCap: .butt))
                .rotationEffect(.degrees(-90))
                .widgetAccentable()
            if f >= 0.999 {
                CheckStroke()
                    .stroke(arc, style: StrokeStyle(lineWidth: max(2, d * 0.07), lineCap: .square, lineJoin: .miter))
                    .frame(width: d * 0.44, height: d * 0.44)
                    .widgetAccentable()
            } else if let value, d >= 30 {
                VStack(spacing: 2) {
                    Text(value)
                        .font(WS.numeral(d >= 56 ? (value.count > 2 ? 18 : 22) : (d >= 40 ? 18 : 13)))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    // Units only where 11 pt fits (never on 44 pt rings).
                    if let unit, d >= 56 {
                        Text(unit.uppercased())
                            .font(WS.label())
                            .foregroundStyle(mode == .vibrant ? WS.vibrantGrey : WS.muted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
                .padding(.horizontal, line)
            }
        }
        .padding(line / 2)
        .frame(width: d, height: d)
        .accessibilityHidden(true)
    }
}


/// A state without progress: its glyph at 46% on the tint at 14%; back off
/// adds 3 pt stripes at 135°.
struct DiscMark: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    let kind: WidgetStateKind
    var diameter: CGFloat

    var body: some View {
        let mode = InkMode(renderingMode)
        let tint = StateTint.color(kind)
        let ink: Color = mode.isFull ? tint : .white
        ZStack {
            if mode == .vibrant {
                AccessoryWidgetBackground().clipShape(Circle())
            } else {
                Circle().fill(mode.isFull ? WS.disc(tint) : Color.white.opacity(0.16))
            }
            if kind == .backOff {
                DiscHatch().stroke(mode.isFull ? tint.opacity(0.16) : Color.white.opacity(0.22), lineWidth: 3)
                    .clipShape(Circle())
            }
            Glyph(StateTint.glyph(kind), size: diameter * 0.46, color: ink).widgetAccentable()
        }
        .frame(width: diameter, height: diameter)
        .accessibilityHidden(true)
    }
}

/// Stripes at 135°, every 6 pt (the app's HatchStripes).
nonisolated struct DiscHatch: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let h = rect.height
        var x = rect.minX - h
        while x < rect.maxX {
            p.move(to: CGPoint(x: x, y: rect.maxY))
            p.addLine(to: CGPoint(x: x + h, y: rect.minY))
            x += 6
        }
        return p
    }
}

/// The record: the gold plate render in full colour; the vector plate on a
/// disc everywhere colour can't go (a render would tint to a blob).
struct PlateMark: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.isLuminanceReduced) private var dimmed
    var diameter: CGFloat

    var body: some View {
        let mode = InkMode(renderingMode)
        Group {
            if mode.isFull && !dimmed {
                Image("GoldPlateSmall")
                    .resizable()
                    .scaledToFit()
                    .frame(width: diameter + 4, height: diameter + 4)
                    .padding(-2)
            } else {
                ZStack {
                    Circle().fill(dimmed && mode.isFull ? WS.gold.opacity(0.14) : Color.white.opacity(0.16))
                    PlateGlyph(size: diameter * 0.56, color: dimmed && mode.isFull ? WS.gold : .white).widgetAccentable()
                }
            }
        }
        .frame(width: diameter, height: diameter)
        .accessibilityHidden(true)
    }
}

/// A state headline: the word in its colour, one line under it, and the
/// mark in the slot on the right.
struct StateHeadline: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    let kind: WidgetStateKind
    let words: [String]
    var line: String? = nil
    var size: CGFloat = WS.d44
    var mark: SlotMark
    var diameter: CGFloat = WS.slotHero

    var body: some View {
        let mode = InkMode(renderingMode)
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: size >= WS.d44 ? 9 : 6) {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(words.indices, id: \.self) { i in
                        DisplayText(words[i], size: size, color: mode.color(StateTint.color(kind)))
                    }
                }
                if let line {
                    BodyText(line, size: size >= WS.d44 ? WS.t15 : WS.t13, weight: .semibold,
                             color: mode == .vibrant ? WS.muted : WS.stateLine)
                }
            }
            Spacer(minLength: 4)
            SlotMarkView(mark: mark, diameter: diameter)
        }
    }
}

/// Numbers: upright compressed numerals, white.
struct NumberText: View {
    let text: String
    var size: CGFloat
    var color: Color = .white

    init(_ text: String, size: CGFloat, color: Color = .white) {
        self.text = text
        self.size = size
        self.color = color
    }

    var body: some View {
        let base = Text(text)
            .font(WS.numeral(size))
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .contentTransition(.numericText())
        if size >= WS.d44 {
            // Figures have no descenders: the hero's box hugs them (0.8).
            base.fixedSize(horizontal: false, vertical: true).frame(height: size * 0.8)
        } else {
            base
        }
    }
}

// MARK: - The one primary action

/// The inset primary button's face: the verb in the display face, a note or a
/// load on the right, an optional ring for the lift under way, a trailing
/// mark. The primary fill in full colour; a 1.5 pt white outline on an 18% field
/// on tinted and clear screens; a 2 pt primary keyline on Always-On.
struct ActionButtonFace: View {
    enum Size { case small, medium, large, live, island }
    enum Trailing { case play, resume(Date), check, flag, plus, none }

    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.isLuminanceReduced) private var dimmed
    let title: String
    var note: String? = nil
    /// A load on the right in numerals (the Live Activity's set).
    var load: String? = nil
    var ring: Double? = nil
    var trailing: Trailing = .play
    var size: Size = .medium

    private var height: CGFloat {
        switch size {
        case .small: WS.buttonSmall
        case .medium: WS.buttonMedium
        case .large: WS.buttonLarge
        case .live, .island: WS.buttonLive
        }
    }

    private var titleSize: CGFloat {
        switch size {
        case .small: 20
        case .medium: 24
        case .large: 28
        case .live, .island: 26
        }
    }

    var body: some View {
        let mode = InkMode(renderingMode)
        let full = mode.isFull && !dimmed
        let ink: Color = full ? WS.onPrimary : (dimmed && mode.isFull ? WS.primary : .white)
        HStack(spacing: 10) {
            if let ring {
                ZStack {
                    Circle().stroke(ink.opacity(full ? 0.22 : 0.3), lineWidth: 3)
                    Circle().trim(from: 0, to: ProgressRingMark.fraction(ring))
                        .stroke(ink, style: StrokeStyle(lineWidth: 3, lineCap: .butt))
                        .rotationEffect(.degrees(-90))
                }
                .padding(1.5)
                .frame(width: WS.slotButton, height: WS.slotButton)
            }
            DisplayText(title, size: titleSize, weight: .black, color: ink)
                .layoutPriority(1)
            Spacer(minLength: 6)
            if let note {
                BodyText(note, weight: .semibold, color: ink.opacity(0.8))
            }
            if let load {
                NumberText(load, size: 24, color: ink).fixedSize()
            }
            trailingMark(ink)
        }
        .padding(.horizontal, 14)
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .background { face(full: full, dimmed: dimmed && mode.isFull) }
        .widgetAccentable()
    }

    @ViewBuilder
    private func trailingMark(_ ink: Color) -> some View {
        switch trailing {
        case .play: Glyph("play", size: titleSize * 0.74, color: ink)
        case .resume(let start):
            HStack(spacing: 6) {
                Text(start, style: .timer)
                    .font(WS.numeral(titleSize))
                    .foregroundStyle(ink)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 66, alignment: .trailing)
                Glyph("bolt", size: titleSize * 0.8, color: ink)
            }
        case .check:
            CheckStroke().stroke(ink, style: StrokeStyle(lineWidth: 3, lineCap: .square, lineJoin: .miter))
                .frame(width: titleSize * 0.86, height: titleSize * 0.86)
        case .flag: Glyph("flag", size: titleSize * 0.74, color: ink)
        case .plus: Glyph("plus", size: titleSize * 0.74, color: ink)
        case .none: EmptyView()
        }
    }

    @ViewBuilder
    private func face(full: Bool, dimmed: Bool) -> some View {
        switch size {
        case .live:
            shaped(RoundedRectangle(cornerRadius: WS.buttonLiveRadius, style: .continuous), full: full, dimmed: dimmed)
        case .island:
            shaped(RoundedRectangle(cornerRadius: WS.buttonIslandRadius, style: .continuous), full: full, dimmed: dimmed)
        default:
            shaped(ContainerRelativeShape(), full: full, dimmed: dimmed)
        }
    }

    @ViewBuilder
    private func shaped<S: InsettableShape>(_ shape: S, full: Bool, dimmed: Bool) -> some View {
        if full {
            shape.fill(WS.primary)
        } else if dimmed {
            shape.strokeBorder(WS.primary, lineWidth: 2)
        } else {
            shape.fill(Color.white.opacity(0.18)).overlay { shape.strokeBorder(Color.white, lineWidth: 1.5) }
        }
    }
}

/// A quiet key: −, −15, +15, Skip, Keep going, Open Bruut. Never the primary.
struct QuietKey: View {
    let text: String
    var display = false
    var height: CGFloat = 36
    var minWidth: CGFloat = 46
    var fill: Color = WS.key
    var color: Color = .white

    var body: some View {
        Group {
            if display {
                DisplayText(text, size: 17, color: color)
            } else {
                Text(text).font(.system(size: WS.t15, weight: .semibold)).monospacedDigit().foregroundStyle(color)
            }
        }
        .padding(.horizontal, 9)
        .frame(minWidth: minWidth, minHeight: height)
        .background(fill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// Rest running out: a 3 pt steel-ink line on white 10%. Hidden on
/// Always-On (the label says when rest ends instead).
struct RestDrain: View {
    @Environment(\.isLuminanceReduced) private var dimmed
    let range: ClosedRange<Date>

    var body: some View {
        if !dimmed {
            ProgressView(timerInterval: range, countsDown: true) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            }
            .progressViewStyle(.linear)
            .tint(WS.steelInk)
            .frame(height: 3)
            .accessibilityHidden(true)
        }
    }
}

// MARK: - Glyphs


/// A glyph from the set by name: barbell, dumbbell, stack, body, plate,
/// check, moon, lighter, gauge0/1/2, drop, chev, bolt, play, flag, q, clock.
struct Glyph: View {
    let name: String
    var size: CGFloat = 24
    var color: Color = .white

    init(_ name: String, size: CGFloat = 24, color: Color = .white) {
        self.name = name
        self.size = size
        self.color = color
    }

    var body: some View {
        Group {
            switch name {
            case "plate": PlateGlyph(size: size, color: color)
            case "lighter": LighterGlyph(size: size, color: color)
            case "gauge0": GaugeGlyph(size: size, color: color, band: .backOff)
            case "gauge1": GaugeGlyph(size: size, color: color, band: .hold)
            case "gauge2": GaugeGlyph(size: size, color: color, band: .ready)
            case "bars":
                ZStack {
                    GlyphShape(name: "bars").fill(color)
                    GlyphShape(name: "bar3").fill(color.opacity(0.45))
                }
                .frame(width: size, height: size)
            case "moon", "drop", "q", "clock":
                Image(systemName: Self.symbols[name] ?? "circle.fill")
                    .font(.system(size: size * 0.8, weight: .black))
                    .foregroundStyle(color)
                    .frame(width: size, height: size)
            default:
                GlyphShape(name: name).fill(color).frame(width: size, height: size)
            }
        }
        .accessibilityHidden(true)
    }

    private static let symbols = ["moon": "moon.fill", "drop": "drop.fill", "q": "questionmark", "clock": "clock.fill"]
}

/// The record plate: an outer ring and an inner ring round the hub.
struct PlateGlyph: View {
    var size: CGFloat
    var color: Color

    var body: some View {
        let k = size / 24
        ZStack {
            Circle().strokeBorder(color, lineWidth: 3.8 * k).frame(width: 22.4 * k, height: 22.4 * k)
            Circle().strokeBorder(color, lineWidth: 3.3 * k).frame(width: 11.8 * k, height: 11.8 * k)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Deload: a plate with a bar through it, the weight taken off.
struct LighterGlyph: View {
    var size: CGFloat
    var color: Color

    var body: some View {
        let k = size / 24
        ZStack {
            Circle().fill(color).frame(width: 22.4 * k, height: 22.4 * k)
            Rectangle().fill(Color.black).frame(width: 11.6 * k, height: 3.4 * k).blendMode(.destinationOut)
        }
        .compositingGroup()
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The readiness gauge: a solid arc and a needle, left for Back off, up for
/// Hold, right for Ready.
struct GaugeGlyph: View {
    var size: CGFloat
    var color: Color
    var band: ReadinessBand

    private var angle: Double {
        switch band {
        case .backOff: -49
        case .hold: 0
        case .ready: 49
        }
    }

    var body: some View {
        let k = size / 24
        ZStack {
            Circle()
                .trim(from: 0.5, to: 1)
                .stroke(color, style: StrokeStyle(lineWidth: 4.2 * k))
                .frame(width: 15.8 * k, height: 15.8 * k)
                .position(x: 12 * k, y: 18 * k)
            Capsule()
                .fill(color)
                .frame(width: 2 * k, height: 9 * k)
                .rotationEffect(.degrees(angle), anchor: .bottom)
                .position(x: 12 * k, y: 18 * k - 4.5 * k)
            Circle()
                .fill(color)
                .frame(width: 5.2 * k, height: 5.2 * k)
                .position(x: 12 * k, y: 18 * k)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Set track

/// The workout's shape (the app's SetTrack): one 5 pt square-ended segment
/// per working set, 2 pt within a lift, 6 between lifts, every segment the
/// same width. Done green, record gold, the set to log white, to come white
/// 12%. Colourless: done white, current a 1 pt outline, to come grey.
struct SetTrackView: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    let track: String

    var body: some View {
        let mode = InkMode(renderingMode)
        let groups = WorkoutTrack.parse(track)
        let total = max(1, groups.reduce(0) { $0 + $1.count })
        GeometryReader { g in
            let gaps = CGFloat(max(0, groups.count - 1)) * 6 + CGFloat(max(0, total - groups.count)) * 2
            let seg = max(1, (g.size.width - gaps) / CGFloat(total))
            HStack(spacing: 6) {
                ForEach(groups.indices, id: \.self) { gi in
                    HStack(spacing: 2) {
                        ForEach(groups[gi].indices, id: \.self) { i in
                            segment(groups[gi][i], mode: mode).frame(width: seg, height: 5)
                        }
                    }
                }
            }
        }
        .frame(height: 5)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func segment(_ mark: WorkoutTrack.Mark, mode: InkMode) -> some View {
        switch mark {
        case .done: Rectangle().fill(mode.isFull ? WS.green : Color.white)
        case .record: Rectangle().fill(mode.isFull ? WS.gold : Color.white)
        case .current:
            if mode.isFull {
                Rectangle().fill(Color.white)
            } else {
                Rectangle().strokeBorder(Color.white, lineWidth: 1)
            }
        case .open: Rectangle().fill(mode == .vibrant ? WS.vibrantDim : WS.segTodo)
        }
    }
}

/// An 11 pt muted line under the track, left and right.
struct SetTrackFoot: View {
    let leading: String
    var trailing: String? = nil
    var trailingColor: Color = WS.muted

    var body: some View {
        HStack {
            Text(leading).foregroundStyle(WS.muted)
            Spacer(minLength: 6)
            if let trailing { Text(trailing).foregroundStyle(trailingColor) }
        }
        .font(.system(size: WS.l11, weight: .semibold))
        .monospacedDigit()
        .lineLimit(1)
    }
}

/// Plates for one side, drawn as the icon's slanted bars: lightest outside,
/// heaviest by the sleeve, then the bar.
struct PlatesView: View {
    let plates: [Double]
    var scale: CGFloat = 1
    var color: Color = .white

    private func size(_ p: Double) -> (w: CGFloat, h: CGFloat) {
        switch p {
        case 45...: (11, 52)
        case 35..<45: (10, 46)
        case 25..<35: (9, 40)
        case 10..<25: (8, 34)
        case 5..<10: (7, 28)
        default: (6, 22)
        }
    }

    var body: some View {
        HStack(spacing: 4 * scale) {
            ForEach(Array(plates.sorted().prefix(8).enumerated()), id: \.offset) { _, p in
                let s = size(p)
                RoundedRectangle(cornerRadius: 2.5 * scale, style: .continuous)
                    .fill(color)
                    .frame(width: s.w * scale, height: s.h * scale)
                    .transformEffect(CGAffineTransform(a: 1, b: 0, c: -0.19438, d: 1, tx: 0.19438 * s.h * scale / 2, ty: 0))
            }
            Capsule().fill(color.opacity(0.4)).frame(width: 26 * scale, height: 4 * scale)
        }
        .accessibilityHidden(true)
    }
}
