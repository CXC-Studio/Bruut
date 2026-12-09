import SwiftUI

// Home's workout card (design/bruut-ahead/home.html, CE2; home-1.png and
// home-2.png): one dark card on the wash holding today. The caps eyebrow
// ("TODAY · 4TH OF 4"), the day's title, its stats down the left with
// hairlines between them, the dotted figure on the right, and the week
// along the foot. The sizes are `HomeCardMetrics` at the card's height;
// the words and rules are in HomeToday.swift.

/// One stat on the card: a wide number and its grey word ("49 min"), or
/// the day's main lift alone in the wide face ("Deadlift").
struct HomeCardRow: Identifiable, Equatable {
    enum Tone { case plain, gold }

    let value: String
    var word: String? = nil
    var tone: Tone = .plain
    /// A lift's name: it takes its shorter forms (`HomeLiftName`) to fit.
    var lift = false
    var id: String { "\(value)|\(word ?? "")" }

    var spoken: String {
        if lift { return "main lift \(value)" }
        return word.map { "\(value) \($0)" } ?? value
    }
}

/// What the card shows in a state.
struct HomeCardContent: Equatable {
    var eyebrow: String
    var title: String
    /// The green "Trained" line over the rows.
    var trained = false
    /// Or a grey line in its place ("Next · tomorrow" on a rest day).
    var note: String? = nil
    var rows: [HomeCardRow]
    var lit: Set<Muscle>
    var week: HomeWeek
    /// The identifier the card's words answer to in UI tests.
    var heroID: String
    /// A tap on the words opens today's lifts.
    var opens = true

    /// A line over the rows ("Trained", or the note): the rows sit closer.
    var hasStatus: Bool { trained || note != nil }

    /// The card's words as VoiceOver reads them, one sentence each.
    var spoken: String {
        var parts: [String] = [eyebrow, title]
        if trained { parts.append("Trained") }
        if let note { parts.append(note) }
        return (parts + rows.map(\.spoken)).joined(separator: ". ")
    }

    /// "49 min", "5 exercises", then the day's main lift, its first.
    static func planRows(_ workout: TodayWorkout, minutes: Int?) -> [HomeCardRow] {
        var out: [HomeCardRow] = []
        if let minutes { out.append(HomeCardRow(value: "\(minutes)", word: "min")) }
        let n = workout.items.count
        out.append(HomeCardRow(value: "\(n)", word: n == 1 ? "exercise" : "exercises"))
        if let lift = workout.items.first?.lift.name { out.append(HomeCardRow(value: lift, lift: true)) }
        return out
    }

    /// Day one's card (CE2): "DAY ONE", "First workout", the first
    /// workout's stats and muscles, this week. Home shows it until the first
    /// workout is saved; onboarding's strip resolves to it at Kit and its
    /// payoff shows it whole, from this one constructor, so the hand-off is
    /// the same card.
    static func dayOne(_ workout: TodayWorkout, minutes: Int?, week: HomeWeek) -> HomeCardContent {
        HomeCardContent(eyebrow: HomeCardWords.eyebrow(.dayOne, week: week, trainedToday: false, doneAt: nil, daysOff: nil),
                        title: "First workout", rows: planRows(workout, minutes: minutes),
                        lit: HomeView.muscles(workout.items.map(\.shown)), week: week, heroID: "todayHero")
    }
}

struct HomeWorkoutCard: View {
    let content: HomeCardContent
    var openWorkout: () -> Void = {}
    var openMuscles: () -> Void = {}
    var openWeek: () -> Void = {}
    /// Off, nothing on it is a button: onboarding's payoff shows the card
    /// before there is anything to open, read whole by VoiceOver.
    var live = true

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let room = Self.titleWidth(cardWidth: size.width, figureLeft: figureFrame(size, metrics: HomeCardMetrics()).minX,
                                       pad: HomeCardMetrics().pad)
            let m = HomeCardMetrics.fit(height: size.height, rows: content.rows.count, status: content.hasStatus) { s in
                let f = fit(width: room, maximum: s)
                return HomeCardMetrics.titleBlock(size: f.size, lines: f.lines.count)
            }
            let fitted = fit(width: room, maximum: m.title)
            card(size: size, metrics: m, title: fitted)
        }
        .background(Sprint.s1, in: .rect(cornerRadius: HomeLook.cardRadius, style: .continuous))
        .clipShape(.rect(cornerRadius: HomeLook.cardRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: HomeLook.cardRadius, style: .continuous)
                .strokeBorder(Color.white.opacity(0.06), lineWidth: 1)
        }
    }

    // MARK: Layout

    /// The figure's box: the card's right half, from under the eyebrow to
    /// 6 over the week's hairline (home.html: x 178 of 353, y 30 to 286).
    private func figureFrame(_ size: CGSize, metrics m: HomeCardMetrics) -> CGRect {
        let left = (size.width * 0.504).rounded()
        let bottom = hairline(size, metrics: m) - 6
        return CGRect(x: left, y: m.figureTop, width: size.width - left, height: max(0, bottom - m.figureTop))
    }

    /// The week's hairline, from the card's foot.
    private func hairline(_ size: CGSize, metrics m: HomeCardMetrics) -> CGFloat {
        size.height - m.weekBand
    }

    /// The title's room beside the figure: up to the figure's shoulders,
    /// about a fifth of the way into its box, and never more than 60% of
    /// the card's inside (home.html: "Pull" ends 11 pt short of them).
    static func titleWidth(cardWidth: CGFloat, figureLeft: CGFloat, pad: CGFloat) -> CGFloat {
        let column = cardWidth - figureLeft
        return max(80, min((cardWidth - 2 * pad) * 0.6, figureLeft + 0.18 * column - pad))
    }

    private func fit(width: CGFloat, maximum: CGFloat) -> HomeTitleFit.Fit {
        HomeTitleFit.fit(content.title, width: width, maximum: maximum, minimum: 26) { text, size in
            HomeLook.titleWidth(text, size: size)
        }
    }

    private func card(size: CGSize, metrics m: HomeCardMetrics, title: HomeTitleFit.Fit) -> some View {
        let figure = figureFrame(size, metrics: m)
        let line = hairline(size, metrics: m)
        let titleTop = m.top + m.eyebrowGap
        let rowsTop = titleTop + HomeCardMetrics.titleBlock(size: title.size, lines: title.lines.count) + m.titleGap
        let column = max(0, figure.minX - m.pad - 4)
        return Color.clear
            .frame(width: size.width, height: size.height)
            // The figure first, so the words sit over its edge if they meet.
            .overlay(alignment: .topLeading) {
                figureView(figure)
                    .offset(x: figure.minX, y: figure.minY)
            }
            .overlay(alignment: .topLeading) {
                words(metrics: m, title: title, titleTop: titleTop, rowsTop: rowsTop, column: column,
                      bottom: line - 2)
            }
            .overlay(alignment: .topLeading) {
                Rectangle().fill(Color.white.opacity(0.07))
                    .frame(width: size.width, height: 1)
                    .offset(y: line)
            }
            .overlay(alignment: .topLeading) {
                weekView(width: size.width - 2 * m.pad, metrics: m)
                    .offset(x: m.pad, y: line + 1 + m.weekTop)
            }
    }

    /// The figure: a tap opens the muscle map.
    @ViewBuilder
    private func figureView(_ figure: CGRect) -> some View {
        let dots = HalftoneBody(side: HalftonePick.side(for: content.lit), lit: content.lit,
                                region: HalftonePick.region(for: content.lit), density: HomeLook.bodyDensity)
            .frame(width: figure.width, height: figure.height)
        if live {
            Button(action: openMuscles) { dots.contentShape(.rect) }
                .buttonStyle(.plain)
                .accessibilityLabel("Muscles")
                .accessibilityValue(content.lit.isEmpty ? "" : "Today: \(HomeView.names(content.lit, limit: 4))")
                .accessibilityHint("Opens the muscle map")
                .accessibilityIdentifier("homeBody")
        } else {
            dots
        }
    }

    /// The week: a tap opens the calendar. Home's squares are where the
    /// launch splash lands its plates.
    @ViewBuilder
    private func weekView(width: CGFloat, metrics m: HomeCardMetrics) -> some View {
        if live {
            Button(action: openWeek) {
                HomeWeekStrip(week: content.week, height: m.square, splash: true)
                    .frame(width: width, height: m.square)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the calendar")
            .accessibilityIdentifier("homeWeek")
        } else {
            HomeWeekStrip(week: content.week, height: m.square)
                .frame(width: width, height: m.square)
        }
    }

    // MARK: The words

    /// The eyebrow, the title and the rows: one target that opens today's
    /// lifts, read as one sentence.
    @ViewBuilder
    private func words(metrics m: HomeCardMetrics, title: HomeTitleFit.Fit, titleTop: CGFloat, rowsTop: CGFloat,
                       column: CGFloat, bottom: CGFloat) -> some View {
        let block = ZStack(alignment: .topLeading) {
            Color.clear.frame(width: column + m.pad, height: max(0, bottom))
            // The eyebrow's baseline 9 under its box's top (Inter 10.5, line height 1).
            Text(content.eyebrow.uppercased())
                .font(HomeLook.eyebrow)
                .tracking(HomeLook.eyebrowTracking)
                .foregroundStyle(TileInk.quiet)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: max(0, column + (figureSlack(m))), alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .alignmentGuide(.top) { $0[.firstTextBaseline] - (m.top + 9.1) }
                .alignmentGuide(.leading) { _ in -m.pad }
            // Each line's baseline 0.776 em under the box's top (Unbounded,
            // line height 0.8), the next a full em lower, its left bearing
            // pulled back onto the padding.
            ForEach(Array(title.lines.enumerated()), id: \.offset) { i, text in
                Text(text)
                    .font(TileType.number(title.size))
                    .tracking(-0.05 * title.size)
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .fixedSize()
                    .alignmentGuide(.top) { $0[.firstTextBaseline] - (titleTop + 0.776 * title.size + CGFloat(i) * title.size) }
                    .alignmentGuide(.leading) { _ in -(m.pad - 0.058 * title.size) }
                    .accessibilityAddTraits(.isHeader)
            }
            rows(metrics: m, column: column)
                .alignmentGuide(.top) { _ in -rowsTop }
                .alignmentGuide(.leading) { _ in -m.pad }
        }
        let spoken = content.spoken
        if content.opens, live {
            Button(action: openWorkout) { block.contentShape(.rect) }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken)
                .accessibilityHint("Opens the lifts")
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier(content.heroID)
        } else {
            block
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken)
                .accessibilityIdentifier(content.heroID)
        }
    }

    /// The eyebrow may run a little past the rows' column, over the empty
    /// top of the figure's box.
    private func figureSlack(_ m: HomeCardMetrics) -> CGFloat { 40 }

    /// The rows, hairline to hairline: the "Trained" line first when the
    /// day is done.
    private func rows(metrics m: HomeCardMetrics, column: CGFloat) -> some View {
        let status = content.hasStatus
        let number = m.number(status: status)
        let word = m.word(status: status)
        return VStack(alignment: .leading, spacing: 0) {
            if content.trained {
                HStack(spacing: 7) {
                    GreenTick(size: 17)
                    Text("Trained")
                        .font(HomeLook.status(14))
                        .foregroundStyle(Sprint.done)
                        .lineLimit(1)
                }
                .frame(width: column, height: m.status, alignment: .leading)
            } else if let note = content.note {
                Text(note)
                    .font(HomeLook.status(14))
                    .foregroundStyle(TileInk.quiet)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(width: column, height: m.status, alignment: .leading)
            }
            ForEach(Array(content.rows.enumerated()), id: \.element.id) { i, row in
                rowView(row, number: number, word: word, width: column)
                    .frame(width: column, height: m.row, alignment: .leading)
                    .overlay(alignment: .top) {
                        Rectangle().fill(Color.white.opacity(i == 0 ? 0.1 : 0.07)).frame(height: 1)
                    }
            }
        }
    }

    @ViewBuilder
    private func rowView(_ row: HomeCardRow, number: CGFloat, word: CGFloat, width: CGFloat) -> some View {
        let ink: Color = row.tone == .gold ? Sprint.gold : Color.white
        if row.lift {
            let forms = HomeLiftName.forms(row.value)
            ViewThatFits(in: .horizontal) {
                wide(forms[0], number, ink).fixedSize()
                wide(forms[min(1, forms.count - 1)], number, ink).fixedSize()
                wide(forms[min(2, forms.count - 1)], number, ink).fixedSize()
                wide(forms[forms.count - 1], number, ink).minimumScaleFactor(0.6)
            }
            .frame(width: width, alignment: .leading)
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                wide(row.value, number, ink).fixedSize()
                if let w = row.word {
                    Text(w)
                        .font(HomeLook.rowWord(word))
                        .foregroundStyle(TileInk.quiet)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
        }
    }

    private func wide(_ text: String, _ size: CGFloat, _ ink: Color) -> some View {
        Text(text)
            .font(TileType.number(size))
            .tracking(-0.03 * size)
            .foregroundStyle(ink)
            .lineLimit(1)
    }
}
