import SwiftUI

// Train in the board language (BoardKit): a tag header over a hairline, the
// workout's name in heavy condensed caps, one hairline row per lift with its
// equipment tile, and a full-bleed band at the foot that says what today is.
// Colour is state: coral only on the START band (the screen's one action),
// green done, gold records, amber caution, steel rest.

/// One lift on a board: glyph tile, name, sets × reps, the top weight as the
/// number, and "each" under it for a dumbbell pair.
struct BoardLiftRow: View {
    let name: String
    let glyph: EquipmentGlyph.Kind
    let scheme: String
    let weight: String
    var unit: String? = nil
    /// A lift finished in the workout under way: a green tick.
    var done = false
    var divider = true

    var body: some View {
        HStack(spacing: Space.g3) {
            LiftThumb(name: name, glyph: glyph, size: 34)
            Text(name)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: Space.g2)
            Text(scheme)
                .font(.footnote.weight(.medium))
                .foregroundStyle(Sprint.muted)
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
            VStack(alignment: .trailing, spacing: 0) {
                Text(weight).font(.numeral(24)).lineLimit(1).fixedSize()
                if let unit {
                    Text(unit)
                        .font(.system(size: 9, weight: .semibold))
                        .tracking(0.5)
                        .textCase(.uppercase)
                        .foregroundStyle(Sprint.muted)
                }
            }
            .frame(minWidth: 48, alignment: .trailing)
            if done {
                Image(systemName: "checkmark")
                    .font(.system(size: 13, weight: .heavy))
                    .foregroundStyle(Sprint.done)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 48)
        .overlay(alignment: .bottom) {
            if divider { BoardRule().padding(.leading, 14) }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(scheme), \(spokenWeight)\(done ? ", done" : "")")
    }

    private var spokenWeight: String {
        switch weight {
        case "BW": "body weight"
        case "–": "no weight yet"
        default: "\(weight) pounds\(unit.map { " \($0)" } ?? "")"
        }
    }
}

/// The board's foot: a full-bleed band, one per state. START and RESUME are
/// the screen's action (coral); TRAINED is done (green); REST DAY is steel.
struct TrainBand: View {
    enum Kind { case start, resume, trained, rest }
    let kind: Kind
    let title: String
    var line: String? = nil

    private var fill: Color {
        switch kind {
        case .start, .resume: Sprint.coral
        case .trained: Sprint.done
        case .rest: BoardPalette.steel
        }
    }

    private var ink: Color {
        switch kind {
        case .start, .resume: Sprint.coralInk
        case .trained: BoardPalette.greenInk
        case .rest: .white
        }
    }

    var body: some View {
        HStack(alignment: .center, spacing: Space.g3) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.display(kind == .start || kind == .resume ? 32 : 30, .black))
                    .textCase(.uppercase)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if let line {
                    Text(line)
                        .font(.footnote.weight(.semibold))
                        .opacity(0.85)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: Space.g2)
            pictogram
        }
        .foregroundStyle(ink)
        .padding(.horizontal, Space.g4)
        .padding(.vertical, Space.g3)
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
        .background(fill)
    }

    @ViewBuilder private var pictogram: some View {
        switch kind {
        case .start: Image(systemName: "play.fill").font(.system(size: 20, weight: .black))
        case .resume:
            HStack(spacing: Space.g2) {
                WorkoutClock().font(.numeral(24))
                Image(systemName: "bolt.fill").font(.system(size: 20, weight: .black))
            }
        case .trained: Image(systemName: "checkmark").font(.system(size: 26, weight: .black))
        case .rest: Image(systemName: "moon.fill").font(.system(size: 22, weight: .bold)).opacity(0.9)
        }
    }
}

/// A quiet action on a board: white on 8%, 44 tall. Never coral: the band
/// below is the screen's one action.
struct BoardQuietButton: View {
    let title: String
    let icon: String

    var body: some View {
        Label(title, systemImage: icon)
            .font(.footnote.weight(.semibold))
            .labelStyle(.titleAndIcon)
            .foregroundStyle(.white)
            .lineLimit(1)
            .padding(.horizontal, Space.g3)
            .frame(minHeight: 36)
            .background(Color.white.opacity(0.08), in: .capsule)
            .frame(minHeight: 44)
            .contentShape(.rect)
    }
}

/// A small tag on a board header: steel for a lighter week, amber for a kit
/// warning. (`BoardChip` is the tappable chip, in LiftDetailSheet.swift.)
struct BoardTag: View {
    let text: String
    var tint: Color = BoardPalette.steel
    var ink: Color = .white

    var body: some View {
        Text(text)
            .font(.caption2.weight(.bold))
            .tracking(0.5)
            .textCase(.uppercase)
            .foregroundStyle(ink)
            .padding(.horizontal, 7)
            .frame(height: 20)
            .background(tint, in: .rect(cornerRadius: Radius.micro, style: .continuous))
            .lineLimit(1)
    }
}

/// One quick link: a tiny caps label, the real number in heavy figures, a
/// unit under it, and a chevron. Gold only for records.
struct QuickTile: View {
    let tag: String
    let icon: String
    let value: String
    let label: String
    var gold = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(gold ? Sprint.gold : Sprint.muted)
                Text(tag).boardTag(14)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(Sprint.faint)
            }
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(value)
                    .font(.numeral(30))
                    .foregroundStyle(gold ? Sprint.gold : .white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(label)
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.5)
                    .textCase(.uppercase)
                    .foregroundStyle(Sprint.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, Space.g3)
        .frame(maxWidth: .infinity, minHeight: 76, alignment: .topLeading)
        .boardCard(radius: 18)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(tag), \(value) \(label)")
        .accessibilityAddTraits(.isButton)
    }
}

/// The week as seven squares, Monday first: green with a tick on a day you
/// trained, today outlined, a faint letter on a day the program plans.
struct TrainWeekCells: View {
    /// Days trained this week, 0 for Monday.
    let trained: Set<Int>
    let today: Int
    /// The program's week, a letter per day, "-" for rest.
    let plan: [Character]

    private static let letters = ["M", "T", "W", "T", "F", "S", "S"]
    private static let names = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<7, id: \.self) { i in
                let done = trained.contains(i)
                let planned = (i < plan.count) && (plan[i] != "-")
                let past = (i < today)
                VStack(spacing: 5) {
                    Text(Self.letters[i])
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(i == today ? .white : Sprint.faint)
                    ZStack {
                        RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
                            .fill(done ? Sprint.done : (past ? BoardPalette.restCell : BoardPalette.neutral))
                        if done {
                            Image(systemName: "checkmark").font(.system(size: 13, weight: .heavy)).foregroundStyle(BoardPalette.greenInk)
                        } else if planned {
                            Text(String(plan[i])).font(.display(15, .heavy))
                                .foregroundStyle(past ? Sprint.faint : Color.white.opacity(0.8))
                        }
                        if i == today {
                            RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.8), lineWidth: 1.5)
                        }
                    }
                    .frame(height: 38)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(Self.names[i])\(i == today ? ", today" : ""), \(done ? "trained" : planned ? "planned" : "rest")")
            }
        }
    }
}

/// One muscle's sets this week as dots: one per hard set, half a dot for a
/// set where it helped. No target colours: Bruut has no per-muscle target.
struct MuscleDotsRow: View {
    let name: String
    let sets: Double
    var divider = true

    var body: some View {
        let whole = Int(sets)
        let half = sets - Double(whole) >= 0.5
        let shown = min(whole, 20)
        HStack(spacing: Space.g3) {
            Text(name)
                .font(.footnote.weight(.semibold))
                .frame(width: 84, alignment: .leading)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            HStack(spacing: 3) {
                ForEach(0..<shown, id: \.self) { _ in Circle().fill(Color.white).frame(width: 6, height: 6) }
                if half, shown < 20 { Circle().fill(Color.white.opacity(0.4)).frame(width: 6, height: 6) }
                if whole == 0, !half { Circle().strokeBorder(Sprint.dim, lineWidth: 1).frame(width: 6, height: 6) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(sets.rounded() == sets ? "\(whole)" : String(format: "%.1f", sets))
                .font(.numeral(18))
                .foregroundStyle(whole == 0 && !half ? Sprint.faint : .white)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 30)
        .overlay(alignment: .bottom) { if divider { BoardRule().padding(.leading, 14) } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(sets.rounded() == sets ? "\(whole)" : String(format: "%.1f", sets)) sets this week")
    }
}
