import SwiftUI

// The widget language, for the calendar and the Profile card: a near-black
// smoky board with a tag header over a hairline, one idea per card, heavy
// condensed caps titles with tiny labels, the number as the hero, and a
// full-bleed state band only when there is a state to report (green
// trained, gold record, steel rest). Colour is state only: no glow, no
// coloured shadows, coral only for the one link.

/// The board colours. The band inks are the dark text on a bright band.
enum BoardPalette {
    /// The board: #0E0E0E, a shade under the card grey.
    static let surface = Color(red: 0.055, green: 0.055, blue: 0.055)
    /// The warm smoke in the top-left corner, like light on carbon.
    static let smoke = Color(red: 0.47, green: 0.42, blue: 0.36)
    /// Text on the green band: #04220F, about 9:1 on it.
    static let greenInk = Color(red: 0.016, green: 0.133, blue: 0.059)
    /// Text on the gold band: #2A1C00, about 10:1 on it.
    static let goldInk = Color(red: 0.165, green: 0.11, blue: 0.0)
    /// The rest band: #2E3238 steel.
    static let steel = Color(red: 0.18, green: 0.196, blue: 0.22)
    /// Today with nothing yet, and days to come: the control grey.
    static let neutral = Sprint.s2
    /// Hairlines on the board: white 12%.
    static let rule = Color.white.opacity(0.12)
    /// A rest day's square on the board.
    static let restCell = Color.white.opacity(0.065)

    /// A trained day's square: the done green at three strengths over the
    /// board, by the day's volume (see `HeatmapDay.tier(peak:)`).
    static func trained(_ tier: Int) -> Color {
        switch tier {
        case ...1: Sprint.done.opacity(0.42)
        case 2: Sprint.done.opacity(0.70)
        default: Sprint.done
        }
    }

    /// The day number on a square: white on the faintest green, dark ink on
    /// the brighter two and on gold, all above 4.5:1.
    static func number(_ level: HeatmapDay.Level, tier: Int, emphasised: Bool) -> Color {
        switch level {
        case .record: goldInk
        case .trained: tier <= 1 ? Color.white.opacity(0.94) : greenInk
        case .rest: emphasised ? Color.white : Sprint.muted
        case .future: emphasised ? Color.white : Sprint.faint.opacity(0.6)
        }
    }

    static func band(_ band: HeatmapDay.Band) -> Color {
        switch band {
        case .trained: Sprint.done
        case .record: Sprint.gold
        case .rest: steel
        case .today, .future: neutral
        }
    }

    static func ink(_ band: HeatmapDay.Band) -> Color {
        switch band {
        case .trained: greenInk
        case .record: goldInk
        case .rest, .today, .future: Color.white
        }
    }
}

// MARK: - Surface

/// The board's surface: #0E0E0E with a faint warm smoke from the top-left,
/// a darker bottom-right and the app's grain, a 0.5 pt outline. Flat: no
/// glow, no shadow.
struct BoardSurface: ViewModifier {
    var radius: CGFloat = Radius.card

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                ZStack {
                    BoardPalette.surface
                    RadialGradient(colors: [BoardPalette.smoke.opacity(0.26), BoardPalette.smoke.opacity(0.08), .clear],
                                   center: .topLeading, startRadius: 0, endRadius: 320)
                    RadialGradient(colors: [Color.black.opacity(0.45), .clear],
                                   center: .bottomTrailing, startRadius: 0, endRadius: 260)
                    GrainLayer()
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .clipShape(shape)
            .sprintStroke(radius: radius)
    }
}

extension View {
    /// The widget-language card: see `BoardSurface`. It has no padding of
    /// its own; the header and bands run edge to edge.
    func boardCard(radius: CGFloat = Radius.card) -> some View {
        modifier(BoardSurface(radius: radius))
    }

    /// A header tag: heavy condensed italic caps, 16 pt.
    func boardTag(_ size: CGFloat = 16) -> some View {
        font(.display(size, .heavy))
            .textCase(.uppercase)
            .tracking(0.5)
            .lineLimit(1)
    }
}

/// The board's header: a tag on the left, something on the right, and a
/// hairline under them, 44 pt tall.
struct BoardHeader<Leading: View, Trailing: View>: View {
    var rule = true
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: Space.g2) {
            leading
            Spacer(minLength: Space.g2)
            trailing
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 44)
        .overlay(alignment: .bottom) {
            if rule { BoardRule() }
        }
    }
}

/// A hairline across a board.
struct BoardRule: View {
    var body: some View {
        Rectangle().fill(BoardPalette.rule).frame(height: 0.5).accessibilityHidden(true)
    }
}

// MARK: - Pictograms

/// The record plate: a weight plate drawn solid in one ink, the record
/// pictogram on a gold band and beside a gold number.
struct BoardPlate: View {
    var size: CGFloat = 16
    var color: Color = Sprint.gold

    var body: some View {
        ZStack {
            // The widgets' plate: an outer ring and an inner ring round the hub.
            Circle().strokeBorder(color, lineWidth: size * 3.4 / 24)
                .frame(width: size * 22 / 24, height: size * 22 / 24)
            Circle().strokeBorder(color, lineWidth: size * 4 / 24)
                .frame(width: size * 12.8 / 24, height: size * 12.8 / 24)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Faint plate rings running off the gold band's corner.
struct BoardPlateRings: View {
    var color: Color

    var body: some View {
        ZStack {
            Circle().strokeBorder(color, lineWidth: 15)
            Circle().stroke(color, lineWidth: 6).padding(55)
            Circle().stroke(color, lineWidth: 12).padding(88)
        }
        .frame(width: 230, height: 230)
        .offset(x: 70, y: -40)
        .accessibilityHidden(true)
    }
}

/// One small stat: an icon, the number, a tiny label. Gold only for records.
struct BoardStat: View {
    enum Mark { case symbol(String), plate }
    let mark: Mark
    let value: String
    let label: String
    var gold = false
    var size: CGFloat = 22

    var body: some View {
        HStack(alignment: .center, spacing: 6) {
            Group {
                switch mark {
                case .symbol(let name):
                    Image(systemName: name)
                        .font(.system(size: size * 0.62, weight: .bold))
                        .foregroundStyle(Sprint.muted)
                case .plate:
                    BoardPlate(size: size * 0.68, color: gold ? Sprint.gold : Sprint.muted)
                }
            }
            .frame(width: size * 0.8)
            Text(value)
                .font(.numeral(size))
                .foregroundStyle(gold ? Sprint.gold : Color.white)
                .lineLimit(1)
                .contentTransition(.numericText())
            Text(label)
                .font(.system(size: 9.5, weight: .semibold))
                .tracking(0.6)
                .textCase(.uppercase)
                .foregroundStyle(Sprint.muted)
                .lineLimit(1)
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(value) \(label)")
    }
}

// MARK: - The state band

/// The picked day as a full-bleed band: green TRAINED, gold NEW RECORD,
/// steel REST DAY, neutral NOTHING YET. A tag header over it, a heavy caps
/// title, one line under it and one pictogram.
struct DayBand: View {
    let day: HeatmapDay
    /// The line under the title.
    let line: String
    /// The header's right tag: "2 workouts", "Week 50".
    let tag: String

    var body: some View {
        let band = day.band
        let ink = BoardPalette.ink(band)
        VStack(spacing: 0) {
            BoardHeader(rule: false) {
                Text(day.isToday ? "Today · \(day.tagDate)" : day.tagDate).boardTag()
            } trailing: {
                Text(tag).boardTag(14).foregroundStyle(Sprint.muted)
            }
            HStack(alignment: .bottom, spacing: Space.g3) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(day.bandTitle)
                        .font(.display(44, .black))
                        .textCase(.uppercase)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(line)
                        .font(.footnote.weight(.semibold))
                        .opacity(0.85)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                pictogram(band, ink: ink)
                    .padding(.bottom, 6)
            }
            .foregroundStyle(ink)
            .padding(.horizontal, Space.g4)
            .padding(.top, Space.g4)
            .padding(.bottom, 15)
            .frame(maxWidth: .infinity, minHeight: 104, alignment: .bottomLeading)
            .background {
                ZStack(alignment: .topTrailing) {
                    BoardPalette.band(band)
                    if band == .record { BoardPlateRings(color: ink.opacity(0.12)) }
                }
                .clipped()
            }
        }
        .boardCard()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(day.spokenDate). \(day.bandTitle). \(line)")
        .accessibilityIdentifier("dayBand")
    }

    @ViewBuilder
    private func pictogram(_ band: HeatmapDay.Band, ink: Color) -> some View {
        switch band {
        case .trained:
            Image(systemName: "checkmark").font(.system(size: 34, weight: .black))
        case .record:
            BoardPlate(size: 42, color: ink)
        case .rest:
            Image(systemName: "moon.fill").font(.system(size: 30, weight: .bold)).opacity(0.9)
        case .today, .future:
            Image(systemName: "clock").font(.system(size: 28, weight: .bold)).opacity(0.75)
        }
    }
}

extension HeatmapDay {
    /// "Wed 16 Dec", the header tag's date.
    var tagDate: String { date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)) }

    /// "Wednesday, December 16", or "Today, Wednesday, December 16".
    var spokenDate: String {
        let when = date.formatted(.dateTime.weekday(.wide).month(.wide).day())
        return isToday ? "Today, \(when)" : when
    }

    /// How each of the day's lifts reads its weight, by lowercased name.
    var styles: [String: SetStyle] {
        var out: [String: SetStyle] = [:]
        for name in liftNames { out[name.lowercased()] = SetStyle.of(name) }
        for g in recordLifts where out[g.id] == nil { out[g.id] = SetStyle.of(g.name) }
        return out
    }
}
