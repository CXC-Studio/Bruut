import SwiftUI

// Train's own board pieces. The shared kit (boards, bands, the lift row,
// tags and quiet buttons) is in DesignSystem; these are Train's quick
// links, the program week and the sets per muscle.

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
