import SwiftUI

// Health's AHEAD pieces (design/bruut-ahead/DESIGN.md, "Health" to
// "Profile"): the readiness gauge, the segment bar, the range bar with its
// dot, the glyph tile, a settings row, a header that turns black once the
// page scrolls, and the sheet's top row. Pages name these instead of
// writing sizes and colours.

/// Health's type and colour.
enum HealthLook {
    /// "Ready", "Hold", "Back off": Inter ExtraBold 24.
    static var bandWord: Font { .system(size: 24, weight: .heavy) }
    /// One sentence of maths under a hero: Inter Semibold 18.
    static var sentence: Font { .system(size: 18, weight: .semibold) }
    /// A smaller sentence (the log sheet's): Inter Semibold 17.
    static var sheetSentence: Font { .system(size: 17, weight: .semibold) }
    /// The gauge's band names: Inter Bold 9.5 caps.
    static var gaugeLabel: Font { .system(size: 9.5, weight: .bold) }
    /// A row's name: Inter Semibold 15.
    static var rowName: Font { .system(size: 15, weight: .semibold) }
    /// A row's grey line: Inter Medium 12.
    static var rowNote: Font { .system(size: 12, weight: .medium) }
    /// A unit after a big number ("lb" after the trend): Inter Medium 20.
    static var bigUnit: Font { .system(size: 20, weight: .medium) }
    /// A unit after a row's number, in caps: Inter Bold 10.
    static var rowUnit: Font { .system(size: 10, weight: .bold) }
    /// A caps label over a block ("LAST NIGHT"): Inter Bold 11.
    static var caps: Font { .system(size: 11, weight: .bold) }

    /// #26262A: a range bar's track.
    static let track = Color(red: 0.149, green: 0.149, blue: 0.165)
    /// #22303F and #BFE0FF: the water chip and its ink.
    static let waterChip = Color(red: 0.133, green: 0.188, blue: 0.247)
    static let waterChipInk = Color(red: 0.749, green: 0.878, blue: 1.0)
    /// #1F6BFF: the top of Water's wash.
    static let waterWash = Color(red: 0.122, green: 0.420, blue: 1.0)
    /// #D6D6DB: a glyph on its tile.
    static let glyph = Color(red: 0.839, green: 0.839, blue: 0.859)
    /// #B9B9BF: a Health tile's label ("Steps").
    static let tileLabel = Color(red: 0.725, green: 0.725, blue: 0.749)
    /// #9FCFFF: Water's label and drop on its tile.
    static let waterLabel = Color(red: 0.624, green: 0.812, blue: 1.0)
    /// #232326, #2E2E33 and #3A3A3F: the drink sheets, their tiles and
    /// their round buttons (water-widget.html).
    static let drinkSheet = Color(red: 0.137, green: 0.137, blue: 0.149)
    static let drinkTile = Color(red: 0.180, green: 0.180, blue: 0.200)
    static let drinkButton = Color(red: 0.227, green: 0.227, blue: 0.247)
    /// #A3A3AA: a drink sheet's grey line.
    static let sheetNote = Color(red: 0.639, green: 0.639, blue: 0.667)
    /// #E4E4E8: a "Strong" evidence tag.
    static let strongInk = Color(red: 0.894, green: 0.894, blue: 0.910)
    /// #55555B: the ring of a dose not taken yet.
    static let dotRing = Color(red: 0.333, green: 0.333, blue: 0.357)
    /// #4A4A52: a Steps bar under 250 an hour.
    static let quietBar = Color(red: 0.290, green: 0.290, blue: 0.322)
    /// The height of a row on a Health tile.
    static let rowHeight: CGFloat = 52
}

// MARK: - Caps label

/// Small caps over a block, "LAST NIGHT", with an optional grey note on the
/// right ("vs your 30-day normal").
struct HealthCaps: View {
    let title: String
    var trailing: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(HealthLook.caps)
                .tracking(0.9)
                .textCase(.uppercase)
                .foregroundStyle(Sprint.muted)
                .lineLimit(1)
            Spacer(minLength: Space.g2)
            if let trailing {
                Text(trailing)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Sprint.muted)
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Readiness gauge

/// Readiness as a straight gauge, never a ring (a score is not progress):
/// 32 segments 5.2 wide and `height` tall, the band the score is in lit in
/// its colour at 92%, the rest white 13%, a white needle (1.9 of the
/// segments' height) with a 2.5 pt black ring at the score, and the band
/// names 12 under the segments (BACK OFF at 0, HOLD at 50, READY at 70),
/// the current one coloured. The same thresholds as `ReadinessBand`.
struct ReadinessMeter: View {
    let score: Int
    var height: CGFloat = 12

    private static let count = 32
    private static let segment: CGFloat = 5.2

    var body: some View {
        let band = ReadinessBand(score: score)
        let tint = band.tint
        let lit: [Bool] = (0..<Self.count).map { (i: Int) -> Bool in
            let mid = Int(((Double(i) + 0.5) * 100 / Double(Self.count)).rounded(.down))
            return ReadinessBand(score: mid) == band
        }
        let on: Color = tint.opacity(0.92)
        let off: Color = Color.white.opacity(0.13)
        let seg = Self.segment
        let h = height
        let needle = (h * 1.9).rounded()
        let clamped = CGFloat(min(max(score, 0), 100))
        VStack(alignment: .leading, spacing: max(0, 12 - (needle + 5 - h) / 2)) {
            GeometryReader { geo in
                let w = geo.size.width
                ZStack(alignment: .topLeading) {
                    Canvas { ctx, size in
                        let n = lit.count
                        guard n > 1 else { return }
                        let gap = max(0, (size.width - seg * CGFloat(n)) / CGFloat(n - 1))
                        for i in 0..<n {
                            let r = CGRect(x: CGFloat(i) * (seg + gap), y: (size.height - h) / 2, width: seg, height: h)
                            ctx.fill(Path(roundedRect: r, cornerRadius: 2.5), with: .color(lit[i] ? on : off))
                        }
                    }
                    ZStack {
                        Capsule().fill(Sprint.bg).frame(width: 10, height: needle + 5)
                        Capsule().fill(Color.white).frame(width: 5, height: needle)
                    }
                    .position(x: min(max(5, w * clamped / 100), w - 5), y: geo.size.height / 2)
                }
            }
            .frame(height: needle + 5)
            GeometryReader { geo in
                let w = geo.size.width
                ZStack(alignment: .topLeading) {
                    label("Back off", at: 0, of: w, current: band == .backOff, tint: tint)
                    label("Hold", at: CGFloat(ReadinessBand.holdFrom) / 100, of: w, current: band == .hold, tint: tint)
                    label("Ready", at: CGFloat(ReadinessBand.readyFrom) / 100, of: w, current: band == .ready, tint: tint)
                }
            }
            .frame(height: 12)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Readiness gauge")
        .accessibilityValue("\(score), \(band.word)")
    }

    private func label(_ text: String, at share: CGFloat, of width: CGFloat, current: Bool, tint: Color) -> some View {
        Text(text)
            .font(HealthLook.gaugeLabel)
            .tracking(0.76)
            .textCase(.uppercase)
            .foregroundStyle(current ? tint : HealthLook.footInk)
            .lineLimit(1)
            .fixedSize()
            .offset(x: share * width)
    }
}

// MARK: - Segment bar

/// A bar of `count` segments (Home's tiles use 20): filled up to `fraction`,
/// the rest in `empty`. Every segment turns green at the goal when the
/// caller passes the green.
struct SegmentBar: View {
    let fraction: Double
    var count = 20
    var fill: Color = Color.white
    var empty: Color = Color(white: 0.17)
    var height: CGFloat = 14

    var body: some View {
        let lit = Int((min(max(fraction, 0), 1) * Double(count)).rounded(.down))
        let shown = fraction > 0 ? max(1, lit) : 0
        HStack(spacing: 2) {
            ForEach(0..<count, id: \.self) { (i: Int) in
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(i < shown ? fill : empty)
                    .frame(height: height)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Range bar

/// Where a value sits against a range: a 4 pt track, the range in white
/// 34%, and the value as a 10 pt dot with a 2 pt ring of the tile's
/// colour, white inside the range and amber outside it.
struct RangeDotBar: View {
    let scale: ClosedRange<Double>
    let range: ClosedRange<Double>
    let value: Double
    var width: CGFloat = 52

    var body: some View {
        let span = max(scale.upperBound - scale.lowerBound, 0.000_1)
        let x: (Double) -> CGFloat = { v in
            CGFloat(min(max((v - scale.lowerBound) / span, 0), 1)) * width
        }
        let lo = x(max(range.lowerBound, scale.lowerBound))
        let hi = x(min(range.upperBound, scale.upperBound))
        let inside = range.contains(value)
        ZStack(alignment: .leading) {
            Capsule().fill(HealthLook.track).frame(width: width, height: 4)
            Capsule().fill(Color.white.opacity(0.34)).frame(width: max(4, hi - lo), height: 4).offset(x: lo)
            Circle()
                .fill(inside ? Color.white : Sprint.amber)
                .frame(width: 10, height: 10)
                .background(Circle().fill(Sprint.s1).padding(-2))
                .offset(x: min(max(0, x(value) - 5), width - 10))
        }
        .frame(width: width, height: 10)
        .accessibilityHidden(true)
    }
}

// MARK: - Glyph tile

/// A row's glyph on a #1D1D20 rounded tile, the glyph about half the
/// tile (16 on 34, 14 on 28), #D6D6DB as the mockups draw it.
struct GlyphTile: View {
    let systemName: String
    var size: CGFloat = 34
    var tint: Color = HealthLook.glyph

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.48, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(Sprint.s2, in: .rect(cornerRadius: size * 0.3, style: .continuous))
            .accessibilityHidden(true)
    }
}

// MARK: - Settings row

/// One row of a Profile group in the Health tab's row style, 46 tall at
/// least: the glyph tile (30), the name in Inter Semibold 15, the value
/// grey on the right and a #55555B chevron, a hairline under it from the
/// name.
struct AheadSettingsRow<Accessory: View>: View {
    let icon: String
    let title: String
    var value: String? = nil
    var divider = true
    var iconColor: Color = Sprint.muted
    let accessory: Accessory

    init(icon: String, title: String, value: String? = nil, divider: Bool = true,
         iconColor: Color = Sprint.muted, @ViewBuilder accessory: () -> Accessory) {
        self.icon = icon
        self.title = title
        self.value = value
        self.divider = divider
        self.iconColor = iconColor
        self.accessory = accessory()
    }

    var body: some View {
        HStack(spacing: Space.g3) {
            GlyphTile(systemName: icon, size: 30, tint: iconColor)
            Text(title)
                .font(HealthLook.rowName)
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Spacer(minLength: Space.g2)
            accessory
            if let value {
                Text(value)
                    .font(HealthLook.pill.weight(.medium))
                    .foregroundStyle(Sprint.faint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Image(systemName: "chevron.right")
                .font(.caption.weight(.bold))
                .foregroundStyle(HealthLook.chevron)
                .accessibilityHidden(true)
        }
        .padding(.leading, 16)
        .padding(.trailing, 12)
        .frame(minHeight: 46)
        .overlay(alignment: .bottom) {
            if divider { TileRule().padding(.leading, 58).padding(.trailing, 12) }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

extension AheadSettingsRow where Accessory == EmptyView {
    init(icon: String, title: String, value: String? = nil, divider: Bool = true, iconColor: Color = Sprint.muted) {
        self.init(icon: icon, title: title, value: value, divider: divider, iconColor: iconColor) { EmptyView() }
    }
}

// MARK: - A header that stays

/// A pushed page's header pinned to the top: clear over the page (or its
/// wash) at first, black once the page has scrolled, with `trailing`
/// showing only then ("58 of 100 oz", "7,412 today").
struct PinnedBackHeader<Trailing: View>: View {
    let title: String
    var onWash = false
    let scrolled: Bool
    let trailing: Trailing

    init(title: String, onWash: Bool = false, scrolled: Bool, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.onWash = onWash
        self.scrolled = scrolled
        self.trailing = trailing()
    }

    var body: some View {
        BackHeader(title: title, onWash: onWash && !scrolled) {
            trailing
                .opacity(scrolled ? 1 : 0)
        }
        .padding(.horizontal, Space.gutter)
        .padding(.bottom, Space.g2)
        .background {
            Sprint.bg
                .opacity(scrolled ? 1 : 0)
                .ignoresSafeArea(edges: .top)
        }
        .animation(.easeOut(duration: 0.18), value: scrolled)
    }
}

extension View {
    /// Sets `scrolled` once the page has moved more than `threshold` points.
    func trackScrolled(_ scrolled: Binding<Bool>, threshold: CGFloat = 120) -> some View {
        onScrollGeometryChange(for: Bool.self) { geo in
            geo.contentOffset.y + geo.contentInsets.top > threshold
        } action: { _, now in
            if scrolled.wrappedValue != now { scrolled.wrappedValue = now }
        }
    }
}

// MARK: - A sheet's top row

/// The × (36) top LEFT, the standard place (DESIGN.md, "Back, close and
/// minimise"), then "Log" and anything after it.
struct SheetTopRow<Middle: View>: View {
    let title: String
    let middle: Middle
    let close: () -> Void

    init(title: String, close: @escaping () -> Void, @ViewBuilder middle: () -> Middle) {
        self.title = title
        self.close = close
        self.middle = middle()
    }

    var body: some View {
        HStack(spacing: Space.g3) {
            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Color.white)
                    .frame(width: 36, height: 36)
                    .background(Sprint.s2, in: .circle)
                    .contentShape(MinHitShape())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
            .accessibilityIdentifier("sheetClose")
            Text(title)
                .font(.headline.weight(.bold))
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            middle
            Spacer(minLength: Space.g2)
        }
        .frame(minHeight: Space.minHit)
    }
}

extension SheetTopRow where Middle == EmptyView {
    init(title: String, close: @escaping () -> Void) {
        self.init(title: title, close: close) { EmptyView() }
    }
}

// MARK: - Chips

/// A grey chip 44 tall (#1D1D20), like Water's quick adds and the log
/// sheet's nudges. `picked` draws a 2 pt white ring.
struct AheadChip: View {
    let title: String
    var unit: String? = nil
    var picked = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(title)
                .font(.wide(.small))
                .tracking(Wide.small.tracking)
            if let unit {
                Text(unit)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Sprint.muted)
            }
        }
        .foregroundStyle(Color.white)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, minHeight: 44)
        .background(Sprint.s2, in: .capsule)
        .overlay {
            if picked { Capsule().strokeBorder(Color.white, lineWidth: 2) }
        }
        .contentShape(.capsule)
    }
}
