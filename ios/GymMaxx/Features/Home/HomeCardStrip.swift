import SwiftUI

/// Home's workout card in its compact layout: onboarding's strip (R1, "The
/// question leads"; design/bruut-ahead/onboarding.html). Not a copy of the
/// card: the same model (`HomeCardContent`, fed with the answers so far),
/// the same figure (`HalftoneBody` picked by `HalftonePick`, at Home's
/// density), the same week squares (`HomeWeekSquare`) and the same faces
/// (`TileType.number`, `HomeLook`), laid out in one slim tile: the greeting
/// and the eyebrow on the label line, the title, the stats on one line, the
/// week along the foot and a small figure on the right. A title or stats
/// not known yet are dashed or grey slots. 128 pt tall, 104 on an iPhone SE.
///
/// Its type doesn't follow Dynamic Type (the sizes are fixed points, as the
/// card's are): it is a fixed-height picture of the Home being built, and
/// VoiceOver reads it whole as one sentence.
struct HomeCardStrip: View {
    let content: HomeCardContent
    let greeting: String
    var compact = false

    // Build 29 (onboarding notes §1): one flat card, #121213, r20, no rim,
    // 92 tall (80 on the SE); no body figure and no caps label.
    static func height(compact: Bool) -> CGFloat { compact ? 80 : 92 }

    private var k: CGFloat { compact ? 0.86 : 1 }
    private var figureWidth: CGFloat { compact ? 70 : 80 }
    private var squareWidth: CGFloat { compact ? 17 : 20 }
    private var squareHeight: CGFloat { compact ? 19 : 22 }

    var body: some View {
        let h = Self.height(compact: compact)
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        GeometryReader { geo in
            let column = max(0, geo.size.width - 32)
            VStack(alignment: .leading, spacing: compact ? 4 : 6) {
                if content.title.isEmpty {
                    labelLine
                    stats(column: column)
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        title(column: column * 0.45)
                        stats(column: column * 0.55)
                    }
                }
                Spacer(minLength: 0)
                week
            }
            .padding(.horizontal, 16)
            .padding(.vertical, compact ? 10 : 13)
            .frame(width: geo.size.width, height: h, alignment: .topLeading)
        }
        .frame(height: h)
        .background(BruutColor.surface, in: shape)
        .animation(Motion.settle, value: content)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.spoken(content, greeting: greeting))
        .accessibilityIdentifier("obStrip")
    }

    // MARK: Pieces

    /// The greeting, before day one is known.
    private var labelLine: some View {
        Text(greeting)
            .font(HomeLook.stripGreeting(k))
            .foregroundStyle(BruutColor.text)
            .minimumScaleFactor(0.8)
            .lineLimit(1)
    }

    /// The day's title in the card's face, or a dashed slot until the
    /// program is picked.
    @ViewBuilder
    private func title(column: CGFloat) -> some View {
        let size = 20 * k
        if content.title.isEmpty {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.white.opacity(0.16), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                .frame(width: 96 * k, height: 26 * k)
                .padding(.top, 5 * k)
        } else {
            Text(content.title)
                .font(TileType.number(size))
                .tracking(-0.05 * size)
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(width: column + 2, alignment: .leading)
                .offset(x: -2 * k)
        }
    }

    /// The rows on one line, "·" between them: the whole words when they
    /// fit, then the short ones ("2 lifts"), then the lift's short name.
    @ViewBuilder
    private func stats(column: CGFloat) -> some View {
        if content.rows.isEmpty {
            Capsule().fill(Color.white.opacity(0.07))
                .frame(width: 120 * k, height: 9 * k)
                .padding(.top, 4 * k)
        } else {
            ViewThatFits(in: .horizontal) {
                statsLine(short: false, shortLift: false)
                statsLine(short: true, shortLift: false)
                statsLine(short: true, shortLift: true)
            }
            .frame(width: column, alignment: .leading)
        }
    }

    private func statsLine(short: Bool, shortLift: Bool) -> some View {
        let size = 13.5 * k
        return HStack(alignment: .firstTextBaseline, spacing: 9) {
            ForEach(Array(content.rows.enumerated()), id: \.offset) { i, row in
                if i > 0 {
                    Text("·").font(HomeLook.stripWord(k)).foregroundStyle(HomeLook.stripDot)
                }
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(row.lift && shortLift ? (HomeLiftName.forms(row.value).last ?? row.value) : row.value)
                        .font(TileType.number(size))
                        .tracking(-0.03 * size)
                        .foregroundStyle(row.tone == .gold ? Sprint.gold : Color.white)
                    if let word = row.word {
                        Text(short ? Self.shortWord(word) : word)
                            .font(HomeLook.stripWord(k))
                            .foregroundStyle(TileInk.quiet)
                    }
                }
            }
        }
        .lineLimit(1)
        .fixedSize()
    }

    /// The week: the card's squares at 20 x 22, then "0 of 4" once the
    /// week has a target.
    private var week: some View {
        HStack(spacing: 4 * k) {
            ForEach(content.week.days) { d in
                HomeWeekSquare(day: d, radius: 6, ring: 1.5, letter: 0.375, lift: squareHeight * 0.12,
                               dot: 3, dotBottom: max(3, squareHeight * 0.17), tick: 1.8)
                    .frame(width: squareWidth, height: squareHeight)
            }
            if content.week.target > 0 {
                Text(content.week.count)
                    .font(TileType.number(12 * k))
                    .tracking(-0.03 * 12 * k)
                    .foregroundStyle(content.week.met ? Sprint.done : Color.white)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.leading, 6)
            }
        }
    }

    // MARK: Words

    /// A row's word as the strip shortens it when the line is tight.
    static func shortWord(_ word: String) -> String {
        switch word {
        case "exercises": "lifts"
        case "exercise": "lift"
        default: word
        }
    }

    /// The strip as VoiceOver reads it: "Your Home so far. Good morning,
    /// Sam. Day one. Stronger, 1–3 years, 4 days. This week, 0 of 4."
    static func spoken(_ content: HomeCardContent, greeting: String) -> String {
        var parts: [String] = ["Your Home so far", greeting, content.eyebrow]
        if !content.title.isEmpty { parts.append(content.title) }
        if !content.rows.isEmpty { parts.append(content.rows.map(\.spoken).joined(separator: ", ")) }
        if content.week.target > 0 { parts.append("This week, \(content.week.count)") }
        return parts.joined(separator: ". ") + "."
    }
}
