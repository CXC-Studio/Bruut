import SwiftUI

// The routine page's pieces (mockups/app-v1 t-train.js, t-routine): a
// lift's row with its scheme, its rule and the weight Start opens it on,
// and the volume of the routine's last few workouts as bars.

extension TrnWords {
    /// The weight Start opens a lift on, as the row shows it: "165" and the
    /// unit, "body weight", or nothing to show.
    static func weight(_ lift: Lift, top: Int) -> (value: String, unit: String?)? {
        let w = lift.boardWeight(top)
        switch w.value {
        case "BW": return ("body weight", nil)
        case "–": return nil
        default: return (w.value, w.unit == "assist" ? "assist" : Units.current.symbol)
        }
    }

    /// "3 × 5 · +5 lb when all sets land", "3 × 10 · each hand · build to 12, then +5 lb".
    static func liftLine(_ lift: Lift, sets: Int? = nil) -> String {
        let n = sets ?? lift.sets
        var parts = ["\(n) × \(lift.reps)"]
        if lift.isPair { parts.append("each hand") }
        if let rule = rule(lift.repStyle) { parts.append(rule) }
        return parts.joined(separator: " · ")
    }

    /// "13.7k", "940": a volume in the lifter's unit, short.
    static func volume(_ pounds: Int) -> String {
        let v = Units.whole(pounds)
        guard v >= 10_000 else { return v.formatted() }
        let k = Double(v) / 1000
        return (k * 10).rounded() / 10 == k.rounded() ? "\(Int(k.rounded()))k" : String(format: "%.1fk", k)
    }
}

/// A lift in a routine's card (LIFTROW): its figure, name and weight over
/// its scheme and rule; a hairline under every row but the last.
struct TrnLiftRow<Trailing: View>: View {
    let lift: Lift
    var sets: Int? = nil
    var top: Int? = nil
    var last = false
    var dim = false
    /// The coach's pen on the weight (S9), and whether it plays now.
    var pen: TrnPenChange? = nil
    var penPlays = false
    let trailing: Trailing

    /// A lift row with something on its right (a stepper, a remove key).
    init(lift: Lift, sets: Int? = nil, top: Int? = nil, last: Bool = false, dim: Bool = false,
         pen: TrnPenChange? = nil, penPlays: Bool = false, @ViewBuilder trailing: () -> Trailing) {
        self.pen = pen
        self.penPlays = penPlays
        self.lift = lift
        self.sets = sets
        self.top = top
        self.last = last
        self.dim = dim
        self.trailing = trailing()
    }
    @Environment(\.trnMetrics) private var k
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let large = type.isAccessibilitySize
        let weight = TrnWords.weight(lift, top: top ?? lift.today)
        HStack(spacing: 12) {
            BruutLiftIcon(key: BruutIcons.key(lift: lift.name), size: 22, color: BruutColor.grey1)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 1) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(lift.name)
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(dim ? BruutColor.grey1 : BruutColor.text)
                        .lineLimit(large ? 3 : 1)
                        .truncationMode(.tail)
                    Spacer(minLength: 4)
                    if Trailing.self == EmptyView.self, let weight {
                        if weight.unit == nil {
                            Text(weight.value)
                                .font(BruutFont.text(13, .semibold, type))
                                .foregroundStyle(BruutColor.grey1)
                                .fixedSize()
                        } else if let pen, weight.unit == Units.current.symbol {
                            TrnPenNumber(lift: lift, pen: pen, play: penPlays, size: k.m.small ? 16 : 17)
                        } else {
                            BruutNumber(value: weight.value, unit: weight.unit, size: k.m.small ? 16 : 17)
                        }
                    }
                }
                Text(TrnWords.liftLine(lift, sets: sets))
                    .font(BruutFont.text(13, .medium, type))
                    .foregroundStyle(BruutColor.grey2)
                    .monospacedDigit()
                    .lineLimit(large ? 3 : 1)
                    .truncationMode(.tail)
            }
            .padding(.vertical, k.m.small ? 6 : 7)
            trailing
        }
        .frame(maxWidth: .infinity, minHeight: k.m.small ? 48 : 50, alignment: .leading)
        .overlay(alignment: .bottom) {
            if !last { Rectangle().fill(BruutColor.hair).frame(height: 1).padding(.leading, 36) }
        }
        .contentShape(.rect)
    }
}

extension TrnLiftRow where Trailing == EmptyView {
    init(lift: Lift, sets: Int? = nil, top: Int? = nil, last: Bool = false, dim: Bool = false,
         pen: TrnPenChange? = nil, penPlays: Bool = false) {
        self.pen = pen
        self.penPlays = penPlays
        self.lift = lift
        self.sets = sets
        self.top = top
        self.last = last
        self.dim = dim
        self.trailing = EmptyView()
    }
}

/// Bars for a few values, the last one white (TK.BARS), with the first and
/// last dates under them.
struct TrnBars: View {
    let values: [Double]
    let first: String
    let last: String
    var height: CGFloat = 40
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let top = max(values.max() ?? 1, 1)
        VStack(spacing: 6) {
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(i == values.count - 1 ? BruutColor.text : BruutColor.track)
                        .frame(height: max(4, height * v / top))
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: height, alignment: .bottom)
            HStack {
                Text(first)
                Spacer(minLength: 8)
                Text(last)
            }
            .font(BruutFont.text(11, .medium, type))
            .foregroundStyle(BruutColor.grey2)
            .monospacedDigit()
            .lineLimit(1)
        }
        .accessibilityHidden(true)
    }
}
