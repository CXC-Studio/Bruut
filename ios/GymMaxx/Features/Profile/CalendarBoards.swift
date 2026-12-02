import SwiftUI

// The calendar's pieces of the board language (the kit itself is in
// DesignSystem/Board.swift and Bands.swift): the day's colours on the
// month grid, the picked day as a state band, and the day's words.

extension BoardPalette {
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
        VStack(spacing: 0) {
            BoardHeader(rule: false) {
                Text(day.isToday ? "Today · \(day.tagDate)" : day.tagDate).boardTag()
            } trailing: {
                Text(tag).boardTag(14).foregroundStyle(Sprint.muted)
            }
            let kind = Self.kind(day.band)
            // A trained day closes its ring; a record shows the plate.
            StateHeadline(kind: kind, title: day.bandTitle, line: line,
                          mark: kind == .trained ? .ring(progress: 1) : .standard(kind))
        }
        .boardCard()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(day.spokenDate). \(day.bandTitle). \(line)")
        .accessibilityIdentifier("dayBand")
    }

    /// The kit's band for the day: today and days to come are neutral.
    static func kind(_ band: HeatmapDay.Band) -> StateKind {
        switch band {
        case .trained: .trained
        case .record: .record
        case .rest: .rest
        case .today, .future: .neutral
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
