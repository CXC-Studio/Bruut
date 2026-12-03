import SwiftUI

// Train's own board pieces. The shared kit (boards, bands, the lift row,
// tags, quiet buttons and the week's squares) is in DesignSystem; these
// are Train's quick links, its week and the sets per muscle.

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
                    .font(.numeralTile)
                    .foregroundStyle(gold ? Sprint.gold : .white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(label)
                    .font(.system(size: 11, weight: .semibold))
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
        .boardCard()
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(tag), \(value) \(label)")
        .accessibilityAddTraits(.isButton)
    }
}

/// The week board's hero: the count as the big numeral ("2 of 4"), the
/// sentence that does the maths under it ("2 done this week. 2 to go."),
/// and the ring that closes at the target.
struct WeekHero: View {
    let done: Int
    let target: Int

    var body: some View {
        let line = Voice.week(done: done, target: target)
        HStack(alignment: .center, spacing: Space.g3) {
            VStack(alignment: .leading, spacing: 2) {
                Text(target > 0 ? "\(done) of \(target)" : "\(done)")
                    .font(.numeralHero)
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(line)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(StateTone.line)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            MarkView(mark: .ring(progress: target > 0 ? Double(done) / Double(target) : 0), size: .hero)
        }
        .padding(.horizontal, 14)
        .padding(.top, Space.g3)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("This week, \(done) of \(target). \(line)")
        .accessibilityIdentifier("trainWeekHero")
    }
}

extension WeekSquares {
    /// Train's week, Monday first: green with a tick on a day you trained,
    /// today outlined, and the program's letter on a day it plans that
    /// isn't done.
    /// - Parameters:
    ///   - trained: days trained this week, 0 for Monday.
    ///   - today: today's index, 0 for Monday.
    ///   - plan: the program's week, a letter per day, "-" for rest.
    init(trained: Set<Int>, today: Int, plan: [Character]) {
        let letters = ["M", "T", "W", "T", "F", "S", "S"]
        let days: [WeekSquare] = (0..<7).map { (i: Int) -> WeekSquare in
            let planned: String? = ((i < plan.count) && (plan[i] != "-")) ? String(plan[i]) : nil
            let kind: WeekSquare.Kind
            if trained.contains(i) {
                kind = .trained
            } else if i < today {
                kind = .open
            } else if i == today {
                kind = .today
            } else {
                kind = .future
            }
            return WeekSquare(id: i, letter: letters[i], kind: kind, isToday: i == today, plan: planned)
        }
        self.init(days: days, height: 34)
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
