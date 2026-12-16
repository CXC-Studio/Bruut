import SwiftUI

// The calculators live in Features/Calculators; this is the piece of them
// the logger shows.

// MARK: - In Train

/// The logger's press-and-hold: a weight as a percent of your max.
struct PercentOfMax: View {
    let weight: Int
    let max: Int

    var body: some View {
        let p = Int((Double(weight) / Double(Swift.max(1, max)) * 100).rounded())
        VStack(alignment: .leading, spacing: 2) {
            Text("\(p)% of \(Units.number(max))").font(.caption.weight(.semibold)).foregroundStyle(BruutColor.grey1)
            HStack(alignment: .lastTextBaseline, spacing: 3) {
                Text(Units.number(weight)).font(.numeralTile).foregroundStyle(Color.white)
                    .padding(.trailing, 2)
                Text(Units.current.symbol).font(.caption.weight(.semibold)).foregroundStyle(BruutColor.grey1)
            }
            Text(p >= 100 ? "At or past your est. max" : "About \(BodyMath.reps(atPercent: Double(p))) reps in you").tCap()
        }
        .padding(Space.g4)
        .fixedSize()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("percentOfMax")
    }
}
