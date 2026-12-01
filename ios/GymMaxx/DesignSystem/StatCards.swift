import SwiftUI

// Section 38: the stat cards shared by the monthly recap and the Done
// screen, and the glowing workout progress bar shared by the logger and
// Done. Each card has a small icon by its caps label and the same icon
// drawn big and faint in its bottom right corner, clipped by the card.

/// The icon a stat card carries: one of Bruut's equipment glyphs, the
/// record mark, or a clock for time.
enum StatIcon: Equatable {
    case equipment(EquipmentGlyph.Kind)
    case record
    case clock
    /// An SF Symbol, for Home's food, steps and water tiles.
    case symbol(String)
}

/// A stat icon at a size. The record mark is always gold; the others take
/// the foreground style.
struct StatIconView: View {
    let icon: StatIcon
    var size: CGFloat = 14
    var weight: Font.Weight = .semibold

    var body: some View {
        switch icon {
        case .equipment(let kind):
            EquipmentIcon(kind: kind, size: size, weight: weight)
        case .record:
            RecordMark(size: size, outline: true)
        case .clock:
            Image(systemName: "clock")
                .font(.system(size: size * 0.82, weight: weight))
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        case .symbol(let name):
            Image(systemName: name)
                .font(.system(size: size * 0.82, weight: weight))
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        }
    }
}

/// The small change pill at a card's top right: "+2", "+10%", "−1.2".
/// Green when the change is good for you, coral when it isn't.
struct ChangePill: View {
    let text: String
    var good = true

    var body: some View {
        let tint = good ? Sprint.green : Sprint.coral
        Text(text)
            .font(.caption2.weight(.bold))
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(tint)
            .padding(.horizontal, 6)
            .frame(height: 20)
            .background(tint.opacity(0.14) as Color, in: .capsule)
            .contentTransition(.numericText())
    }

    /// "+2" or "−1" with a true minus sign.
    static func signed(_ v: Int, _ unit: String = "") -> String {
        "\(v >= 0 ? "+" : "\u{2212}")\(abs(v))\(unit)"
    }

    /// "+0.6" or "−1.2", one decimal.
    static func signed(_ v: Double) -> String {
        "\(v >= 0 ? "+" : "\u{2212}")\(String(format: "%.1f", abs(v)))"
    }
}

/// One stat card: icon and caps label, the number big with its unit, the
/// change pill at the top right, then whatever the card draws below.
struct StatCard<Viz: View>: View {
    let icon: StatIcon
    let label: String
    let value: String
    var unit: String?
    var change: String?
    var changeGood = true
    var gold = false
    var numberSize: CGFloat = 28
    var minHeight: CGFloat = 114
    /// When the number rolls up from zero; nil shows it straight away.
    var rollDelay: Duration?
    /// Played once when the roll lands.
    var tick: (() -> Void)?
    let viz: Viz

    init(icon: StatIcon, label: String, value: String, unit: String? = nil,
         change: String? = nil, changeGood: Bool = true, gold: Bool = false,
         numberSize: CGFloat = 28, minHeight: CGFloat = 114, rollDelay: Duration? = nil,
         tick: (() -> Void)? = nil, @ViewBuilder viz: () -> Viz) {
        self.icon = icon
        self.label = label
        self.value = value
        self.unit = unit
        self.change = change
        self.changeGood = changeGood
        self.gold = gold
        self.numberSize = numberSize
        self.minHeight = minHeight
        self.rollDelay = rollDelay
        self.tick = tick
        self.viz = viz()
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 18, style: .continuous) }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g1) {
            HStack(spacing: 6) {
                StatIconView(icon: icon, size: 14, weight: .bold)
                    .foregroundStyle(gold ? Sprint.gold : Sprint.coral)
                Text(label)
                    .font(.caption2.weight(.bold))
                    .tracking(0.6)
                    .textCase(.uppercase)
                    .foregroundStyle(Sprint.muted)
                    .lineLimit(1)
            }
            HStack(alignment: .center, spacing: Space.g1) {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    RollNumber(value, from: rollDelay.map { _ in RollNumber.zeroed(value) },
                               delay: rollDelay ?? .zero,
                               font: .display(numberSize, .black),
                               color: gold ? Sprint.gold : .white,
                               tick: tick)
                    if let unit { UnitText(unit) }
                }
                Spacer(minLength: Space.g1)
                if let change { ChangePill(text: change, good: changeGood) }
            }
            Spacer(minLength: 0)
            viz
        }
        .padding(.top, Space.g3)
        .padding(.bottom, Space.g3)
        .padding(.leading, 11)
        .padding(.trailing, 10)
        .frame(maxWidth: .infinity, minHeight: minHeight, maxHeight: .infinity, alignment: .topLeading)
        .background(alignment: .bottomTrailing) {
            ZStack(alignment: .bottomTrailing) {
                shape.fill(Sprint.s1)
                CardGhost(icon: icon, gold: gold)
            }
        }
        .clipShape(shape)
        .overlay { shape.strokeBorder(Color.white.opacity(0.05), lineWidth: 1) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue([value + (unit.map { " \($0)" } ?? ""), change.map { "change \($0)" }].compactMap { $0 }.joined(separator: ", "))
    }
}

/// The card's icon drawn big and faint, tucked into the bottom right corner
/// and tilted a little. The card clips it.
struct CardGhost: View {
    let icon: StatIcon
    var gold = false
    var size: CGFloat = 78

    var body: some View {
        StatIconView(icon: icon, size: size, weight: .light)
            .foregroundStyle(gold ? Sprint.gold : Color.white)
            .opacity(gold || icon == .record ? 0.12 : 0.07)
            .rotationEffect(.degrees(-11))
            .offset(x: 12, y: 14)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Two cards side by side at the same height.
struct StatCardRow<A: View, B: View>: View {
    @ViewBuilder var leading: A
    @ViewBuilder var trailing: B

    var body: some View {
        HStack(alignment: .top, spacing: Space.g3) {
            leading.frame(maxHeight: .infinity)
            trailing.frame(maxHeight: .infinity)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Cards rise into place one after another. Reduce Motion fades them in;
/// UI tests show them at once.
struct StaggerIn: ViewModifier {
    let index: Int
    let shown: Bool
    var step: Double = 0.07
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 14)
            .animation(animation, value: shown)
    }

    private var animation: Animation? {
        if Motion.uiTesting { return nil }
        if reduceMotion { return .easeOut(duration: 0.2) }
        return .spring(duration: 0.5, bounce: 0.12).delay(Double(index) * step)
    }
}

extension View {
    func staggerIn(_ index: Int, _ shown: Bool, step: Double = 0.07) -> some View {
        modifier(StaggerIn(index: index, shown: shown, step: step))
    }
}

// MARK: - Glow progress bar

/// The workout's progress: a caption with the percent in coral, a thin
/// track with a coral to orange fill and a glowing knob at its end, and a
/// line under it. The fill springs to each new value; bump `flare` and the
/// knob flares once. At 100% the fill warms toward gold.
struct GlowProgressBar: View {
    let label: String
    /// 0 to 1.
    let value: Double
    let detail: String
    /// Change it (up) to flare the knob, like when a set is ticked.
    var flare: Int = 0
    /// One row: detail, track, percent. For screens where height is tight.
    var compact: Bool = false
    var fillAnimation: Animation = .spring(duration: 0.7, bounce: 0.25)

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var flaring = false
    @State private var breathing = false

    private var still: Bool { reduceMotion || Motion.uiTesting }
    private var clamped: Double { max(0, min(1, value)) }
    private var full: Bool { clamped >= 0.999 }
    private var percent: Int { Int((clamped * 100).rounded()) }

    private static let deep = Color(red: 0.54, green: 0.18, blue: 0.11)
    private static let peach = Color(red: 1.0, green: 0.63, blue: 0.54)
    private static let warm = Color(red: 1.0, green: 0.56, blue: 0.44)

    var body: some View {
        content
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue("\(percent) percent. \(detail)")
        .onChange(of: flare) { old, new in
            guard new > old, !still else { return }
            withAnimation(.easeOut(duration: 0.16)) { flaring = true }
            Task {
                try? await Task.sleep(for: .milliseconds(240))
                withAnimation(.easeInOut(duration: 0.5)) { flaring = false }
            }
        }
        .onAppear {
            guard !still else { return }
            breathing = true
        }
    }

    @ViewBuilder private var content: some View {
        if compact {
            HStack(spacing: Space.g3) {
                Text(detail)
                    .font(.footnote.weight(.semibold)).foregroundStyle(Sprint.muted)
                    .lineLimit(1).fixedSize()
                track
                RollNumber("\(percent)%", font: .display(17, .black), color: Sprint.coral)
                    .shadow(color: Sprint.coral.opacity(0.55), radius: 6)
                    .frame(minWidth: 40, alignment: .trailing)
            }
        } else {
            VStack(alignment: .leading, spacing: Space.g2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(label).font(.footnote.weight(.semibold)).foregroundStyle(Sprint.muted)
                    Spacer(minLength: Space.g2)
                    RollNumber("\(percent)%", font: .display(22, .black), color: Sprint.coral)
                        .shadow(color: Sprint.coral.opacity(0.55), radius: 7)
                }
                track
                Text(detail).tSub().lineLimit(1).minimumScaleFactor(0.85)
            }
        }
    }

    private var fillGradient: LinearGradient {
        if full {
            return LinearGradient(stops: [.init(color: Sprint.coral, location: 0),
                                          .init(color: Self.warm, location: 0.6),
                                          .init(color: Sprint.gold, location: 1)],
                                  startPoint: .leading, endPoint: .trailing)
        }
        return LinearGradient(stops: [.init(color: Self.deep, location: 0),
                                      .init(color: Sprint.coral, location: 0.7),
                                      .init(color: Self.peach, location: 1)],
                              startPoint: .leading, endPoint: .trailing)
    }

    private var track: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let x = w * CGFloat(clamped)
            ZStack(alignment: .leading) {
                Capsule().fill(Sprint.s2).frame(height: 10)
                Capsule().fill(fillGradient)
                    .frame(width: x, height: 10)
                    .shadow(color: Sprint.coral.opacity(flaring ? 0.9 : 0.6), radius: flaring ? 9 : 6)
                    .shadow(color: (full ? Sprint.gold : Sprint.coral).opacity(0.3), radius: 14)
                    .opacity(x > 0.5 ? 1 : 0)
                knob
                    .offset(x: min(max(0, x - 12), max(0, w - 16)))
                    .opacity(x > 0.5 ? 1 : 0)
            }
            .frame(width: w, height: 18)
            .animation(still ? nil : fillAnimation, value: clamped)
        }
        .frame(height: 18)
    }

    /// A white-hot tip with a coral halo. It breathes slowly, and flares
    /// when a set lands.
    private var knob: some View {
        Circle()
            .fill(RadialGradient(stops: [.init(color: .white, location: 0),
                                         .init(color: .white, location: 0.3),
                                         .init(color: Color(red: 1.0, green: 0.82, blue: 0.77), location: 0.45),
                                         .init(color: Sprint.coral.opacity(0.9), location: 0.62),
                                         .init(color: Sprint.coral.opacity(0), location: 0.72)],
                                 center: .center, startRadius: 0, endRadius: 8))
            .frame(width: 16, height: 16)
            .shadow(color: Sprint.coral.opacity(0.75), radius: flaring ? 11 : 7)
            .scaleEffect(flaring ? 1.55 : (breathing ? 1.08 : 0.94))
            .animation(still ? nil : .easeInOut(duration: 1.2).repeatForever(autoreverses: true), value: breathing)
    }
}
