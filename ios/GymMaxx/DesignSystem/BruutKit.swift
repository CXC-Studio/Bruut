import SwiftUI

// The Bruut kit (mockups/app-v1): the pieces Home is built from, made to be
// reused by Train, Progress, Health and the logger in the next steps. The
// values are the prototype's (src/home.js); BruutTokens.swift holds the
// colours, sizes and springs.

// MARK: - Surface

/// The two surfaces: the page (#151515) and a container on it (#202023, L1,
/// radius 20, nothing around it). The one hero on a screen (L2) is the same
/// container at radius 28 with a 1 pt top light at 7.5% white and a 1 pt
/// edge at 7%. No glow, no tint, no gradient, no shadow, and never a
/// card inside a card: groups inside one are rows with hairlines.
struct BruutSurface: ViewModifier {
    var radius: CGFloat = BruutRadius.card
    var fill: Color = BruutColor.surface
    /// Only the hero has an edge and a top light.
    var outline: Color = .clear
    var topLight = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background(shape.fill(fill))
            .overlay {
                shape.strokeBorder(outline, lineWidth: 1)
                    .allowsHitTesting(false)
            }
            .overlay(alignment: .top) {
                if topLight {
                    shape.strokeBorder(BruutColor.top, lineWidth: 1)
                        .mask(alignment: .top) { Rectangle().frame(height: 1) }
                        .allowsHitTesting(false)
                }
            }
    }
}

extension View {
    /// A card (L1): the fill and nothing around it.
    func bruutSurface(radius: CGFloat = BruutRadius.card, fill: Color = BruutColor.surface,
                      outline: Color = .clear) -> some View {
        modifier(BruutSurface(radius: radius, fill: fill, outline: outline))
    }

    /// The screen's one hero (L2).
    func bruutHero(fill: Color = BruutColor.hero) -> some View {
        modifier(BruutSurface(radius: BruutRadius.hero, fill: fill, outline: BruutColor.heroEdge, topLight: true))
    }
}

// MARK: - Words and numbers

/// An 11 pt caps label ("TODAY · WORKOUT 82").
struct BruutEyebrow: View {
    let text: String
    var color: Color = BruutColor.grey2
    @Environment(\.dynamicTypeSize) private var type

    // Build 29 (polish point 1): labels are sentence case, 13 medium; a
    // number carries its own unit, so fewer labels are needed at all.
    var body: some View {
        Text(text)
            .font(BruutFont.text(13, .medium, type))
            .foregroundStyle(color)
            .lineLimit(1)
    }
}

/// A number in Unbounded with its unit after it in the system face.
struct BruutNumber: View {
    let value: String
    var unit: String? = nil
    var size: CGFloat = 17
    var color: Color = BruutColor.text
    var unitColor: Color = BruutColor.grey2
    var unitSize: CGFloat? = nil
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: (size * 0.18).rounded()) {
            Text.tight(value, -0.03 * size)
                .font(BruutFont.wide(size, type))
                .foregroundStyle(color)
            if let unit, !unit.isEmpty {
                Text(unit)
                    .font(BruutFont.text(unitSize ?? (size >= 20 ? 13 : 11), .semibold, type))
                    .foregroundStyle(unitColor)
            }
        }
        .lineLimit(1)
        .fixedSize()
    }
}

// MARK: - Glyphs

/// A small line or solid glyph from SVG path data, on its own view box.
nonisolated struct BruutGlyphShape: Shape {
    let d: String
    var boxWidth: CGFloat = 14
    var boxHeight: CGFloat = 14

    func path(in rect: CGRect) -> Path {
        let p = SVGPath.parse(d)
        let t = CGAffineTransform(a: rect.width / boxWidth, b: 0, c: 0, d: rect.height / boxHeight,
                                  tx: rect.minX, ty: rect.minY)
        return p.applying(t)
    }
}

/// The prototype's small glyphs, by name.
enum BruutGlyph {
    case chevron, play, check, up, heart, drop, sliders, share, back, lines

    var shape: BruutGlyphShape {
        switch self {
        case .chevron: BruutGlyphShape(d: "M5 2.5L9.5 7 5 11.5")
        case .play: BruutGlyphShape(d: "M1.5 1.6v12.8l11.2-6.4z", boxWidth: 14, boxHeight: 16)
        case .check: BruutGlyphShape(d: "M3.6 8.4l2.9 2.9 5.9-6.4", boxWidth: 16, boxHeight: 16)
        case .up: BruutGlyphShape(d: "M5 8.6V1.8M2 4.6L5 1.6l3 3", boxWidth: 10, boxHeight: 10)
        case .heart: BruutGlyphShape(d: "M6 10.6S1 7.6 1 4.3A2.6 2.6 0 0 1 6 3a2.6 2.6 0 0 1 5 1.3C11 7.6 6 10.6 6 10.6z",
                                     boxWidth: 12, boxHeight: 12)
        case .drop: BruutGlyphShape(d: "M6 1.2S2.4 5.2 2.4 7.6a3.6 3.6 0 0 0 7.2 0C9.6 5.2 6 1.2 6 1.2z",
                                    boxWidth: 12, boxHeight: 12)
        case .sliders: BruutGlyphShape(d: "M2 4.5h7M13 4.5h1M2 11.5h1M7 11.5h7M13 4.5a2 2 0 1 1-4 0a2 2 0 1 1 4 0zM7 11.5a2 2 0 1 1-4 0a2 2 0 1 1 4 0z",
                                       boxWidth: 16, boxHeight: 16)
        case .share: BruutGlyphShape(d: "M8 11.5V1.8M4.6 5L8 1.6 11.4 5M3.5 8H2.6A1.1 1.1 0 0 0 1.5 9.1v6.3a1.1 1.1 0 0 0 1.1 1.1h10.8a1.1 1.1 0 0 0 1.1-1.1V9.1A1.1 1.1 0 0 0 13.4 8h-.9",
                                     boxWidth: 16, boxHeight: 18)
        case .back: BruutGlyphShape(d: "M5.2 2.6L2 5.6l3.2 3M2.4 5.6h6.1a3.6 3.6 0 0 1 0 7.2H6")
        case .lines: BruutGlyphShape(d: "M2.5 4.5h9M2.5 9.5h6")
        }
    }

    /// Filled glyphs; the rest are strokes.
    var solid: Bool { self == .play || self == .heart || self == .drop }

    /// The stroke on the glyph's own grid.
    var stroke: CGFloat {
        switch self {
        case .check, .chevron: 2.2
        case .up, .share, .back: 1.8
        case .lines: 1.7
        default: 1.6
        }
    }
}

/// A glyph at `size` points wide (its height follows its view box).
struct BruutGlyphView: View {
    let glyph: BruutGlyph
    var size: CGFloat = 12
    var color: Color = BruutColor.grey2

    var body: some View {
        let shape = glyph.shape
        let height = size * shape.boxHeight / shape.boxWidth
        Group {
            if glyph.solid {
                shape.fill(color)
            } else {
                shape.stroke(color, style: StrokeStyle(lineWidth: glyph.stroke * size / shape.boxWidth,
                                                       lineCap: .round, lineJoin: .round))
            }
        }
        .frame(width: size, height: height)
        .accessibilityHidden(true)
    }
}

/// The chevron at the end of a row or a link: its point, not its box,
/// meets the right edge, in line with everything else there.
struct BruutEndChevron: View {
    var size: CGFloat = 10
    var color: Color = BruutColor.grey2

    var body: some View {
        // 3.4 of the glyph's 14 units are empty to the right of its point.
        BruutGlyphView(glyph: .chevron, size: size, color: color)
            .padding(.trailing, -size * 3.4 / 14)
    }
}

/// A section's head on a page: its name, and on the right a quiet link to
/// its own page or a short note. 22 tall; the link's 44 pt tap area runs
/// past that without moving anything.
struct BruutSectionHeader: View {
    let title: String
    var link: String? = nil
    var note: String? = nil
    var linkIdentifier = "sectionLink"
    var action: (() -> Void)? = nil
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let large = type.isAccessibilitySize
        let layout = large
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
        layout {
            Text(title)
                .font(BruutFont.text(17, .semibold, type))
                .foregroundStyle(BruutColor.text)
                .lineLimit(large ? 2 : 1)
                .accessibilityAddTraits(.isHeader)
            if !large { Spacer(minLength: 8) }
            if let link, let action {
                Button(action: action) {
                    HStack(spacing: 4) {
                        Text(link)
                        BruutEndChevron(size: 9)
                    }
                    .font(BruutFont.text(13, .medium, type))
                    .foregroundStyle(BruutColor.grey2)
                    .lineLimit(1)
                    .hitSlop44()
                }
                .buttonStyle(BruutPressStyle())
                .accessibilityIdentifier(linkIdentifier)
            } else if let note {
                Text(note)
                    .font(BruutFont.text(13, .medium, type))
                    .foregroundStyle(BruutColor.grey2)
                    .monospacedDigit()
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 22, alignment: .leading)
    }
}

/// The one search field: a capsule on the raised fill, no outline, a clear
/// key once there is something to clear.
struct BruutSearchField: View {
    let prompt: String
    @Binding var text: String
    var identifier = ""
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(BruutFont.text(15, .semibold, type))
                .foregroundStyle(BruutColor.grey1)
                .accessibilityHidden(true)
            TextField("", text: $text, prompt: Text(prompt).foregroundStyle(BruutColor.grey2))
                .font(BruutFont.text(15, .medium, type))
                .foregroundStyle(BruutColor.text)
                .tint(BruutColor.text)
                .submitLabel(.search)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityIdentifier(identifier)
            if !text.isEmpty {
                Button { text = "" } label: {
                    BruutGlyphShape(d: "M3 3l8 8M11 3l-8 8")
                        .stroke(BruutColor.grey1, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .frame(width: 10, height: 10)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(BruutPressStyle())
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, text.isEmpty ? 16 : 2)
        .frame(minHeight: 44)
        .background(Capsule().fill(BruutColor.raised))
    }
}

/// The emerald disc with a dark tick: done.
struct BruutDoneDisc: View {
    var size: CGFloat = 22

    var body: some View {
        Circle().fill(BruutColor.green)
            .frame(width: size, height: size)
            .overlay { BruutGlyphView(glyph: .check, size: size * 0.74, color: BruutColor.onGreen) }
            .accessibilityHidden(true)
    }
}

/// The dashed circle: a planned day that wasn't logged.
struct BruutMissedRing: View {
    var size: CGFloat = 22

    var body: some View {
        Circle()
            .inset(by: size * 0.064)
            .stroke(BruutColor.grey2, style: StrokeStyle(lineWidth: size * 0.073, dash: [size * 0.136, size * 0.136]))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// The brand's B mark (the icon's B with its plates), at a width, in one
/// colour. The launch image holds the mark in its top 330 of 484 px.
struct BruutLogoMark: View {
    var width: CGFloat = 33
    var color: Color = BruutColor.red

    var body: some View {
        let imageHeight = width * 484 / 540
        Image("LaunchMark")
            .renderingMode(.template)
            .resizable()
            .interpolation(.high)
            .foregroundStyle(color)
            .frame(width: width, height: imageHeight)
            .frame(height: width * 330 / 540, alignment: .top)
            .clipped()
            .accessibilityHidden(true)
    }
}

// MARK: - Lift icons

/// The solid lift figures (BruutIconData), found by lift or workout name.
enum BruutIcons {
    private static var cache: [String: Path] = [:]

    /// The drawing for a lift: its own, an alias, the family its name
    /// belongs to, or the generic figure.
    static func key(lift name: String) -> String {
        if let k = BruutIconData.names[name] ?? BruutIconData.aliases[name], BruutIconData.drawings[k] != nil { return k }
        let lower = name.lowercased()
        if let k = BruutIconData.names.first(where: { $0.key.lowercased() == lower })?.value, BruutIconData.drawings[k] != nil {
            return k
        }
        return family(lower)
    }

    /// The figure for a day: push, pull, legs, rest or the generic one.
    static func key(workout name: String) -> String {
        let n = name.lowercased()
        if n.contains("push") || n.contains("chest") { return "push" }
        if n.contains("pull") || n.contains("back") { return "pull" }
        if n.contains("leg") || n.contains("lower") || n.contains("squat") { return "legs" }
        return "generic"
    }

    /// A lift the icon set doesn't name, by the words in its name.
    private static func family(_ n: String) -> String {
        func has(_ words: String...) -> Bool { words.contains { n.contains($0) } }
        let dumbbell = has("db ", "dumbbell")
        if has("romanian", "rdl", "stiff") { return "rdl" }
        if has("deadlift") { return "deadlift" }
        if has("goblet") { return "goblet" }
        if has("lunge", "split squat", "step-up", "step up") { return "lunge" }
        if has("squat", "leg press", "hack") { return "squat_back" }
        if has("leg curl", "hamstring curl") { return "leg_curl" }
        if has("calf") { return "calf_raise" }
        if has("pec deck") { return "pec_deck" }
        if has("fly", "flye") { return has("cable") ? "cable_fly" : "db_fly" }
        if has("bench", "chest press") {
            if has("incline") { return dumbbell ? "db_incline" : "bench_incline" }
            if has("close") { return "bench_close" }
            if has("machine") { return "machine_chest" }
            return dumbbell ? "db_bench" : "bench"
        }
        if has("dip") { return "dip" }
        if has("push-up", "pushup", "push up") { return "pushup" }
        if has("lateral raise") { return "lateral_raise" }
        if has("front raise") { return "front_raise" }
        if has("rear delt", "reverse fly") { return "rear_delt" }
        if has("upright row") { return "upright_row" }
        if has("face pull") { return "face_pull" }
        if has("landmine") { return "landmine" }
        if has("overhead press", "ohp", "shoulder press", "military") { return dumbbell ? "db_press_seated" : "ohp" }
        if has("pulldown", "pull-up", "pullup", "pull up", "chin") { return "pulldown" }
        if has("row") { return has("machine", "cable", "seated") ? "row_machine" : "row_bb" }
        if has("hammer") { return "curl_hammer" }
        if has("curl") { return "curl_bb" }
        if has("skull", "lying triceps") { return "skull" }
        if has("pushdown", "push-down") { return "pushdown" }
        if has("triceps", "tricep") { return "oh_ext" }
        return "generic"
    }

    static func drawing(_ key: String) -> BruutIconDrawing? {
        BruutIconData.drawings[key] ?? BruutIconData.drawings["generic"]
    }

    /// The parsed path on the 24 grid, kept once parsed.
    static func path(_ key: String, small: Bool) -> Path {
        let id = key + (small ? ".s" : ".m")
        if let hit = cache[id] { return hit }
        guard let d = drawing(key) else { return Path() }
        let parsed = SVGPath.parse(small ? d.small : d.medium)
        cache[id] = parsed
        return parsed
    }
}

nonisolated struct BruutIconShape: Shape {
    let grid: Path
    var shift: CGPoint = .zero

    func path(in rect: CGRect) -> Path {
        let k = min(rect.width, rect.height) / 24
        let t = CGAffineTransform(translationX: shift.x, y: shift.y)
            .concatenating(CGAffineTransform(scaleX: k, y: k))
            .concatenating(CGAffineTransform(translationX: rect.minX, y: rect.minY))
        return grid.applying(t)
    }
}

/// A solid lift figure. `centred` moves the ink to the middle of the box
/// (day tiles); rows keep the drawing's own place.
struct BruutLiftIcon: View {
    let key: String
    var size: CGFloat = 20
    var color: Color = BruutColor.grey1
    var centred = false

    var body: some View {
        let small = size <= 17
        let drawing = BruutIcons.drawing(key)
        let s = small ? drawing?.smallShift : drawing?.mediumShift
        let shift = centred ? CGPoint(x: s?.x ?? 0, y: s?.y ?? 0) : .zero
        BruutIconShape(grid: BruutIcons.path(key, small: small), shift: shift)
            .fill(color)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

// MARK: - The record medal

/// The gold medal for a record (the prototype's medal A): a two-strap
/// ribbon over a bevelled disc, the star from 14 pt up, a small glint.
/// `ring` draws a halo in the colour behind it, for a medal pinned over a
/// tile's corner. Gold is spent on records only.
struct BruutMedal: View {
    var size: CGFloat = 14
    var ring: Color? = nil

    /// The box the medal takes with its halo.
    static func side(_ size: CGFloat, ring: Bool) -> CGFloat {
        guard ring else { return size }
        let pad: CGFloat = size <= 13 ? 2.6 : 2.2
        return size * (20 + 2 * pad) / 20
    }

    var body: some View {
        let small = size <= 13
        let pad: CGFloat = ring == nil ? 0 : (small ? 2.6 : 2.2)
        let side = Self.side(size, ring: ring != nil)
        let halo = ring
        let g = (hi: BruutGold.high, lt: BruutGold.light, md: BruutGold.mid, dk: BruutGold.dark,
                 rb1: BruutGold.ribbon1, rb2: BruutGold.ribbon2, rb3: BruutGold.ribbon3,
                 fl: BruutGold.faceLight, fd: BruutGold.faceDark)
        Canvas { c, box in
            let k = box.width / (20 + 2 * pad)
            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: (x + pad) * k, y: (y + pad) * k) }
            func poly(_ p: [(CGFloat, CGFloat)]) -> Path {
                var path = Path()
                guard let first = p.first else { return path }
                path.move(to: pt(first.0, first.1))
                for q in p.dropFirst() { path.addLine(to: pt(q.0, q.1)) }
                path.closeSubpath()
                return path
            }
            func disc(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) -> Path {
                Path(ellipseIn: CGRect(x: (cx - r + pad) * k, y: (cy - r + pad) * k, width: 2 * r * k, height: 2 * r * k))
            }
            let cy: CGFloat = 12.8
            let radius: CGFloat = 6.9
            let strapL = poly([(3.1, 0.5), (7.9, 0.5), (11.4, 8.6), (6.6, 8.6)])
            let strapR = poly([(12.1, 0.5), (16.9, 0.5), (13.4, 8.6), (8.6, 8.6)])
            if let halo {
                let style = StrokeStyle(lineWidth: pad * 2 * k, lineJoin: .round)
                for strap in [strapL, strapR] {
                    c.fill(strap, with: .color(halo))
                    c.stroke(strap, with: .color(halo), style: style)
                }
                c.fill(disc(10, cy, radius + pad), with: .color(halo))
            }
            c.fill(strapR, with: .color(g.rb1))
            if !small {
                c.fill(poly([(14.0, 0.5), (15.1, 0.5), (12.0, 7.6), (10.9, 7.6)]), with: .color(g.md.opacity(0.45)))
            }
            c.fill(strapL, with: .linearGradient(Gradient(colors: [g.rb3, g.rb2]), startPoint: pt(0, 0.5), endPoint: pt(0, 8.6)))
            if !small {
                c.fill(poly([(4.9, 0.5), (6.1, 0.5), (9.5, 8.6), (8.3, 8.6)]), with: .color(g.lt.opacity(0.6)))
            }
            c.fill(disc(10, cy, radius),
                   with: .linearGradient(Gradient(stops: [.init(color: g.hi, location: 0), .init(color: g.lt, location: 0.32),
                                                          .init(color: g.md, location: 0.68), .init(color: g.dk, location: 1)]),
                                         startPoint: pt(10 - radius, cy - radius), endPoint: pt(10 + radius, cy + radius)))
            let inner: CGFloat = small ? 4.6 : 5
            c.fill(disc(10, cy, inner),
                   with: .linearGradient(Gradient(stops: [.init(color: g.fl, location: 0), .init(color: g.md, location: 0.55),
                                                          .init(color: g.fd, location: 1)]),
                                         startPoint: pt(10 + inner, cy + inner), endPoint: pt(10 - inner, cy - inner)))
            if !small {
                var star = Path()
                for i in 0..<10 {
                    let a = -Double.pi / 2 + Double(i) * Double.pi / 5
                    let r: CGFloat = i % 2 == 1 ? 3.1 * 0.45 : 3.1
                    let p = pt(10 + r * CGFloat(cos(a)), cy + 0.15 + r * CGFloat(sin(a)))
                    if i == 0 { star.move(to: p) } else { star.addLine(to: p) }
                }
                star.closeSubpath()
                c.fill(star, with: .color(g.hi.opacity(0.92)))
                c.stroke(star, with: .color(g.dk.opacity(0.7)), lineWidth: 0.35 * k)
            }
            let rx: CGFloat = small ? 1.7 : 1.9
            let ry: CGFloat = small ? 0.9 : 1
            let centre = pt(7.2, cy - 3.6)
            let glint = Path(ellipseIn: CGRect(x: -rx * k, y: -ry * k, width: 2 * rx * k, height: 2 * ry * k))
                .applying(CGAffineTransform(rotationAngle: -38 * .pi / 180))
                .applying(CGAffineTransform(translationX: centre.x, y: centre.y))
            c.fill(glint, with: .color(Color.white.opacity(0.55)))
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }
}

/// The medal pinned over the top-right corner of a tile or a glyph.
struct BruutMedalPin: ViewModifier {
    var size: CGFloat = 13
    var ring: Color = BruutColor.page
    var dx: CGFloat = 0
    var dy: CGFloat = 0

    func body(content: Content) -> some View {
        content.overlay(alignment: .topTrailing) {
            BruutMedal(size: size, ring: ring)
                .offset(x: size * 0.5 + dx, y: -size * 0.55 + dy)
                .allowsHitTesting(false)
        }
    }
}

extension View {
    func bruutMedalPin(size: CGFloat = 13, ring: Color = BruutColor.page, dx: CGFloat = 0, dy: CGFloat = 0) -> some View {
        modifier(BruutMedalPin(size: size, ring: ring, dx: dx, dy: dy))
    }
}

/// The hanging medal (motion spec S5): it falls onto its ribbon and swings
/// about its top until it's still. Under Reduce Motion it fades in. It
/// plays once per record per launch.
struct BruutHangingMedal: View {
    var size: CGFloat = 22
    /// What the medal stands for; the swing plays once a launch for it.
    let id: String
    var drop: CGFloat = 28
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var fall: CGFloat = 0
    @State private var angle: Double = 0
    @State private var shown = true
    private static var played: Set<String> = []

    var body: some View {
        BruutMedal(size: size)
            .rotationEffect(.degrees(angle), anchor: UnitPoint(x: 0.5, y: 0.03))
            .offset(y: fall)
            .opacity(shown ? 1 : 0)
            .onAppear(perform: hang)
            .onTapGesture { swing(7) }
    }

    private func hang() {
        guard !Motion.uiTesting, !Self.played.contains(id) else { return }
        Self.played.insert(id)
        if reduceMotion {
            shown = false
            withAnimation(BruutSpring.fade) { shown = true }
            return
        }
        fall = -drop
        shown = false
        withAnimation(.timingCurve(0.55, 0, 0.9, 0.5, duration: 0.23)) {
            fall = 0
            shown = true
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(230))
            swing(9)
        }
    }

    private func swing(_ push: Double) {
        guard !reduceMotion, !Motion.uiTesting else { return }
        angle = push
        withAnimation(BruutSpring.swing) { angle = 0 }
    }
}

// MARK: - Chips

/// The 18 pt chip: "+5" (the weight went up), "Best" (a record), "+3"
/// (lifts left over), or a neutral word.
struct BruutChip: View {
    enum Kind: Equatable {
        case up(String)
        case best
        case more(Int)
        case neutral(String)
    }

    let kind: Kind
    @Environment(\.dynamicTypeSize) private var type

    private var ink: Color {
        switch kind {
        case .up: BruutColor.green
        case .best: BruutColor.gold
        case .more, .neutral: BruutColor.grey1
        }
    }

    private var fill: Color {
        switch kind {
        case .up: BruutColor.upChip
        case .best, .more: BruutColor.raised
        case .neutral: BruutColor.chip
        }
    }

    private var outlined: Bool {
        if case .more = kind { return true }
        return false
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: BruutRadius.chip, style: .continuous)
        HStack(spacing: 2) {
            switch kind {
            case .up(let n):
                BruutGlyphView(glyph: .up, size: 9, color: BruutColor.green)
                Text(n)
            case .best:
                BruutMedal(size: 11)
                Text("Best")
            case .more(let n):
                Text("+\(n)")
            case .neutral(let t):
                Text(t)
            }
        }
        .font(BruutFont.text(11, .bold, type))
        .monospacedDigit()
        .foregroundStyle(ink)
        .lineLimit(1)
        .padding(.leading, 4.5)
        .padding(.trailing, 5)
        .frame(minHeight: 18)
        .background(shape.fill(fill))
        .overlay { if outlined { shape.strokeBorder(BruutColor.rim2, lineWidth: 1) } }
        .fixedSize()
    }
}

// MARK: - Keys

// The older key names, kept as doors into the one button system
// (BruutButtons.swift): nothing here draws a look of its own.

/// The red primary (Start, Resume, Finish): `BruutPrimaryStyle`.
struct BruutRedKeyStyle: ButtonStyle {
    var height: CGFloat = 48

    func makeBody(configuration: Configuration) -> some View {
        BruutPrimaryFace(label: configuration.label, pressed: configuration.isPressed, height: height)
    }
}

/// A full-width key that isn't Start: the secondary (`BruutSecondaryStyle`).
/// Build 29: no outline and no white or clear fills; `fill` is ignored.
struct BruutKeyStyle: ButtonStyle {
    var height: CGFloat = 48
    var ink: Color = BruutColor.text
    var fill: Color = BruutColor.chip

    func makeBody(configuration: Configuration) -> some View {
        // Dark words were for a white key: on the quiet fill they're white.
        let words = ink == BruutColor.ink ? BruutColor.text : ink
        BruutSecondaryFace(label: configuration.label, pressed: configuration.isPressed, height: height, ink: words)
    }
}

/// A small pill: the chip (`BruutChipStyle`). Water's blue and a picked
/// choice's white fill carry over; outlines are gone.
struct BruutPillStyle: ButtonStyle {
    var ink: Color = BruutColor.text
    var fill: Color = BruutColor.chip
    var outline: Color? = nil

    func makeBody(configuration: Configuration) -> some View {
        let tone: BruutChipStyle.Tone = fill == BruutColor.waterChip ? .water
            : fill == BruutColor.blue ? .waterPicked
            : fill == BruutColor.text ? .picked : .plain
        BruutChipFace(label: configuration.label, pressed: configuration.isPressed, tone: tone,
                      ink: ink == BruutColor.text ? nil : ink)
    }
}

// MARK: - Week tile

/// One day of the week row (and, smaller, of the Last 5 weeks grid): solid
/// emerald when done, white for today still to do, the card fill for a day
/// to come, a hairline for rest, dashed for a planned day not logged. The
/// selected day wears a ring 2 pt outside it. A record pins the medal on
/// the corner.
struct BruutWeekTile: View {
    enum Look: Equatable { case done, today, planned, rest, missed, none }

    let look: Look
    var iconKey: String = "generic"
    var record = false
    var selected = false
    var side: CGFloat = 38
    var iconSize: CGFloat = 20
    var medalSize: CGFloat = 13
    /// What the tile sits on, for the medal's ring.
    var behind: Color = BruutColor.page
    /// A day to come's fill: a card's, or Home's own on its grey page.
    var coming: Color = BruutColor.surface
    /// A missed day's dashes while it is chosen, 2 wide; nil is the quiet
    /// edge.
    var dashes: Color? = nil

    var body: some View {
        let r = BruutRadius.tile(side)
        let shape = RoundedRectangle(cornerRadius: r, style: .continuous)
        ZStack {
            switch look {
            case .done:
                shape.fill(BruutColor.green)
                BruutLiftIcon(key: iconKey, size: iconSize, color: BruutColor.onGreen, centred: true)
            case .today:
                shape.fill(BruutColor.text)
                BruutLiftIcon(key: iconKey, size: iconSize, color: BruutColor.ink, centred: true)
            case .planned:
                Color.clear.bruutSurface(radius: r, fill: coming)
                BruutLiftIcon(key: iconKey, size: iconSize, color: BruutColor.grey1, centred: true)
            case .rest:
                shape.strokeBorder(BruutColor.hair, lineWidth: 1)
                BruutLiftIcon(key: "rest", size: iconSize - 3, color: BruutColor.grey2, centred: true)
            case .missed:
                shape.strokeBorder(dashes ?? BruutColor.grey3,
                                   style: StrokeStyle(lineWidth: dashes == nil ? 1.5 : 2, dash: dashes == nil ? [3, 3] : [4, 4]))
                BruutLiftIcon(key: iconKey, size: iconSize - 2, color: BruutColor.grey2, centred: true)
            case .none:
                shape.strokeBorder(BruutColor.hair, lineWidth: 1)
            }
        }
        .frame(width: side, height: side)
        .overlay {
            if selected {
                RoundedRectangle(cornerRadius: r + 3, style: .continuous)
                    .stroke(BruutColor.text, lineWidth: 2)
                    .padding(-3)
                    .allowsHitTesting(false)
            }
        }
        .modifier(OptionalMedalPin(on: record, size: medalSize, ring: behind))
    }
}

private struct OptionalMedalPin: ViewModifier {
    let on: Bool
    let size: CGFloat
    let ring: Color

    @ViewBuilder
    func body(content: Content) -> some View {
        if on { content.bruutMedalPin(size: size, ring: ring) } else { content }
    }
}

// MARK: - Meters

/// A 6 pt track whose end is the goal. Anything above nothing shows at
/// least a sliver.
struct BruutMeter: View {
    let fraction: Double
    var color: Color = BruutColor.text
    var height: CGFloat = 6
    /// The unfilled part; Home's, on its page, is `homeTrack`.
    var track: Color = BruutColor.track

    var body: some View {
        GeometryReader { g in
            let f = fraction <= 0 ? 0 : max(0.035, min(1, fraction))
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                Capsule().fill(color).frame(width: g.size.width * f)
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// A row of segments: water's glasses. `filled` is how many are lit: a
/// whole number, or a fraction, which part-fills the last one (4.6 lights
/// four and 60% of the fifth).
struct BruutSegments: View {
    let count: Int
    let filled: Double
    let color: Color
    let height: CGFloat
    let gap: CGFloat
    /// An unlit segment; Home's, on its page, is `homeTrack`.
    let track: Color

    init(count: Int, filled: Double, color: Color = BruutColor.blue, height: CGFloat = 6, gap: CGFloat = 3,
         track: Color = BruutColor.track) {
        self.count = count
        self.filled = filled
        self.color = color
        self.height = height
        self.gap = gap
        self.track = track
    }

    init(count: Int, filled: Int, color: Color = BruutColor.blue, height: CGFloat = 6, gap: CGFloat = 3,
         track: Color = BruutColor.track) {
        self.init(count: count, filled: Double(filled), color: color, height: height, gap: gap, track: track)
    }

    /// How much of segment `i` is lit, 0 to 1.
    static func part(_ i: Int, filled: Double) -> Double {
        min(1, max(0, filled - Double(i)))
    }

    var body: some View {
        HStack(spacing: gap) {
            ForEach(0..<max(1, count), id: \.self) { i in
                GeometryReader { g in
                    Rectangle().fill(color)
                        .frame(width: g.size.width * Self.part(i, filled: filled))
                }
                .background(track)
                .clipShape(.capsule)
                .frame(height: height)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Tile

/// A stat tile: the caps label and a quiet note, the number on a 32 pt
/// line, a caption, and the meter or chart at the foot. 92 tall for a
/// small tile, 156 for a medium one; taller when the text is larger.
struct BruutTile<Note: View, Number: View, Viz: View>: View {
    let label: String
    let height: CGFloat
    let pad: CGFloat
    var caption: Text? = nil
    /// The foot is an axis line: 3 pt less padding under it.
    var axis = false
    @ViewBuilder var note: Note
    @ViewBuilder var number: Number
    @ViewBuilder var viz: Viz
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                BruutEyebrow(text: label)
                Spacer(minLength: 4)
                note
            }
            .frame(minHeight: 16)
            number
                .frame(minHeight: 32, alignment: .leading)
                .padding(.top, 4)
            if let caption {
                caption
                    .font(BruutFont.text(13, .medium, type))
                    .foregroundStyle(BruutColor.grey1)
                    .lineLimit(type.isAccessibilitySize ? 3 : 1)
                    .minimumScaleFactor(0.85)
            }
            Spacer(minLength: 6)
            viz
        }
        .padding(.top, pad - 2)
        .padding(.horizontal, pad)
        .padding(.bottom, axis ? pad - 1 : pad + 2)
        .frame(maxWidth: .infinity, minHeight: height, maxHeight: .infinity, alignment: .topLeading)
        .bruutSurface()
    }
}

/// An axis's two ends under a tile's chart.
struct BruutAxis: View {
    let leading: String
    let trailing: String
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        HStack {
            Text(leading)
            Spacer(minLength: 4)
            Text(trailing)
        }
        .font(BruutFont.text(11, .medium, type))
        .foregroundStyle(BruutColor.grey2)
        .monospacedDigit()
        .lineLimit(1)
        .padding(.top, 4)
    }
}

/// A trend line: a monotone curve through the points (it never overshoots
/// a value), ending on a dot, over a hairline floor.
struct BruutTrend: View {
    let points: [Double]
    var color: Color = BruutColor.text

    var body: some View {
        let hair = BruutColor.hair
        let points = points
        let color = color
        Canvas { c, size in
            let floor = Path { p in
                p.move(to: CGPoint(x: 0, y: size.height - 0.5))
                p.addLine(to: CGPoint(x: size.width, y: size.height - 0.5))
            }
            c.stroke(floor, with: .color(hair), lineWidth: 1)
            guard points.count >= 2, let lo = points.min(), let hi = points.max() else { return }
            let halo: CGFloat = 5
            let x0: CGFloat = 1, x1 = size.width - halo
            let y0 = halo, y1 = size.height - 4
            let span = hi - lo == 0 ? 1 : hi - lo
            let pts = points.enumerated().map { i, v in
                CGPoint(x: x0 + (x1 - x0) * CGFloat(i) / CGFloat(points.count - 1),
                        y: y0 + (y1 - y0) * CGFloat(1 - (v - lo) / span))
            }
            c.stroke(BruutTrend.smooth(pts), with: .color(color),
                     style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
            if let last = pts.last {
                c.fill(Path(ellipseIn: CGRect(x: last.x - halo, y: last.y - halo, width: 2 * halo, height: 2 * halo)),
                       with: .color(color.opacity(0.16)))
                c.fill(Path(ellipseIn: CGRect(x: last.x - 3, y: last.y - 3, width: 6, height: 6)), with: .color(color))
            }
        }
        .accessibilityHidden(true)
    }

    /// The prototype's SMOOTH: Fritsch–Carlson monotone cubic.
    nonisolated static func smooth(_ p: [CGPoint]) -> Path {
        var path = Path()
        guard let first = p.first else { return path }
        path.move(to: first)
        let n = p.count
        guard n >= 3 else {
            for q in p.dropFirst() { path.addLine(to: q) }
            return path
        }
        var dx: [CGFloat] = [], dy: [CGFloat] = [], m = [CGFloat](repeating: 0, count: n)
        for i in 0..<(n - 1) {
            dx.append(p[i + 1].x - p[i].x)
            dy.append(dx[i] == 0 ? 0 : (p[i + 1].y - p[i].y) / dx[i])
        }
        m[0] = dy[0]
        for i in 1..<(n - 1) { m[i] = dy[i - 1] * dy[i] <= 0 ? 0 : (dy[i - 1] + dy[i]) / 2 }
        m[n - 1] = dy[n - 2]
        for i in 0..<(n - 1) {
            if dy[i] == 0 { m[i] = 0; m[i + 1] = 0; continue }
            let a = m[i] / dy[i], b = m[i + 1] / dy[i], h = (a * a + b * b).squareRoot()
            if h > 3 { m[i] = 3 * a / h * dy[i]; m[i + 1] = 3 * b / h * dy[i] }
        }
        for i in 0..<(n - 1) {
            let t = dx[i] / 3
            path.addCurve(to: p[i + 1],
                          control1: CGPoint(x: p[i].x + t, y: p[i].y + m[i] * t),
                          control2: CGPoint(x: p[i + 1].x - t, y: p[i + 1].y - m[i + 1] * t))
        }
        return path
    }
}
