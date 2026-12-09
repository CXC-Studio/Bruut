import SwiftUI

// What keeps lifters coming back (retention-research.md): a weekly streak
// that treats rest as training, one goal for month one, a Monday recap that
// ties sleep to lifting, and one gentle nudge after a missed week.

// MARK: - Weekly streak

// The streak itself is on Home's week board (WeekBoard, HomeBoards.swift).

/// One column a week, one notch a session (green when done), a snowflake
/// on steel for a frozen week, this week outlined in white.
struct WeekColumns: View {
    let weeks: [TrainingWeek]

    var body: some View {
        HStack(alignment: .bottom, spacing: 5) {
            ForEach(weeks) { week in
                VStack(spacing: 3) {
                    if week.state == .frozen {
                        Image(systemName: "snowflake")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Sprint.steelInk)
                            .frame(maxWidth: .infinity, minHeight: 40)
                            .background(BoardPalette.steel, in: .rect(cornerRadius: 5, style: .continuous))
                    } else {
                        ForEach((0..<week.target).reversed(), id: \.self) { i in
                            RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                                .fill(fill(week, notch: i))
                                .frame(height: max(4, 40 / CGFloat(week.target) - 3))
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(2)
                .overlay {
                    if week.state == .current {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.7), style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                    }
                }
            }
        }
        .frame(height: 48)
        .accessibilityHidden(true)
    }

    private func fill(_ w: TrainingWeek, notch: Int) -> Color {
        guard notch < w.sessions else { return Color.white.opacity(0.12) }
        return w.state == .missed ? Sprint.muted.opacity(0.5) : Sprint.done
    }
}

// MARK: - First 12 sessions

// Counted on Home's week board (WeekBoard's footer).

// MARK: - Comeback

// The comeback is Home's Today board after a week off (HomeView).

extension Lift {
    /// A lighter copy for the comeback: 3 sets at 90%, same reps.
    func lighter(_ fraction: Double, sets: Int) -> Lift {
        let step = equipment == .barbell ? 5.0 : 2.5
        let w = Int((Double(today) * fraction / step).rounded() * step)
        return Lift(id: "\(id)-comeback", name: name, kit: kit, sets: sets, reps: reps, today: w,
                    best: best, bestReps: bestReps, bestWhen: bestWhen, e1rm: e1rm, gain: gain,
                    trend: trend, history: history, repBests: repBests, volume: volume,
                    primary: primary, secondary: secondary, steps: steps, cue: cue, mistake: mistake,
                    restSeconds: min(restSeconds, 120), hands: hands, unilateral: unilateral)
    }

    /// The last three lifts you logged, at 90% of last time's top set. The
    /// screenshot walk uses the demo lifts.
    static var comeback: [Lift] {
        if Motion.uiTesting {
            return ["bench", "ohp", "incline"].compactMap { id in Mock.lifts.first { $0.id == id }?.lighter(0.9, sets: 3) }
        }
        var names: [String] = []
        for s in LiftHistory.all.sorted(by: { $0.date > $1.date }) {
            if names.contains(where: { $0.lowercased() == s.lift.lowercased() }) { continue }
            names.append(s.lift)
            if names.count == 3 { break }
        }
        return names.compactMap { name -> Lift? in
            guard let e = ExerciseLibrary.named(name),
                  let top = LiftHistory.lastWorkout(for: name).max(by: { $0.weight < $1.weight }) else { return nil }
            let base = Lift.planned(e, scheme: "3 × \(top.reps)", weight: top.weight)
            return LiftHistory.apply(base).lighter(0.9, sets: 3)
        }
    }
}

// MARK: - Monday recap

struct RecapCard: View {
    let recap: TrainingLog.Recap
    let open: () -> Void

    /// One slim board row: the week in a line and a way in. No primary fill: on
    /// Home the START action is the one action.
    var body: some View {
        Button(action: open) {
            BoardRow(icon: "calendar", title: "Week \(recap.weekNumber) recap",
                     detail: "\(Voice.weekVerdict(done: recap.sessions, target: recap.target, records: recap.records.count)) \(recap.sessions) of \(recap.target) sessions, \(countLabel(recap.records.count, "record")).",
                     chevron: true, divider: false)
                .boardCard()
                .contentShape(.rect)
        }
        .pressFeel()
        .accessibilityHint("Opens your week: sessions, sleep and next week's weights")
        .accessibilityIdentifier("recapCard")
    }
}

/// Three pages of boards every Monday: what you did, how sleep lined up
/// with your best sets, and next week's weights. Tap the right side or
/// Next to go on, the left side to go back. Share is the one action.
struct RecapView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let recap: TrainingLog.Recap
    @State private var page = 0
    @State private var card: Image?
    private let pages = 3

    private var shareText: String {
        "Week \(recap.weekNumber): \(recap.sessions) of \(recap.target) sessions, \(recap.records.count) records, \(recap.streak)-week streak. Logged with Bruut."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            HStack(spacing: 4) {
                ForEach(0..<pages, id: \.self) { i in
                    Rectangle()
                        .fill(i <= page ? Color.white : Color.white.opacity(0.12))
                        .frame(height: 3)
                }
            }
            .padding(.top, Space.g2)
            .accessibilityHidden(true)

            HStack(spacing: Space.g3) {
                Text("Week \(recap.weekNumber)")
                    .boardTag()
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                IconButton(systemName: "xmark", label: "Close recap") { dismiss() }
                    .accessibilityIdentifier("closeRecap")
            }

            ScrollView {
                Group {
                    switch page {
                    case 0: whatYouDid
                    case 1: sleepAndLifting
                    default: nextWeek
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, Space.g1)
                .padding(.bottom, Space.g4)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .id(page)
            .transition(reduceMotion ? .opacity : .asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                                              removal: .move(edge: .leading).combined(with: .opacity)))
            .contentShape(.rect)
            .gesture(SpatialTapGesture().onEnded { e in
                if e.location.x < 110 { go(-1) } else { go(1) }
            })

            HStack(spacing: Space.g3) {
                Group {
                    if let card {
                        ShareLink(item: card, subject: Text("Week \(recap.weekNumber) on Bruut"), message: Text(shareText),
                                  preview: SharePreview("Week \(recap.weekNumber) recap", image: card)) {
                            Label("Share", systemImage: "square.and.arrow.up")
                        }
                    } else {
                        ShareLink(item: shareText) { Label("Share", systemImage: "square.and.arrow.up") }
                    }
                }
                .buttonStyle(.sprint(.primary, .large))
                .accessibilityIdentifier("shareRecap")
                Button(page == pages - 1 ? "Done" : "Next") {
                    if page == pages - 1 { dismiss() } else { go(1) }
                }
                .buttonStyle(.sprint(.secondary, .large))
                .accessibilityIdentifier("recapNext")
            }
            .padding(.bottom, Space.g3)
        }
        .padding(.horizontal, Space.gutter)
        .bruutBackground()
        .task { renderCard() }
    }

    /// The week as a story-size card (1080 by 1920), so a share lands as
    /// a picture and not a line of text.
    private func renderCard() {
        let renderer = ImageRenderer(content: RecapShareCard(recap: recap).frame(width: 360, height: 640))
        renderer.scale = 3
        if let ui = renderer.uiImage { card = Image(uiImage: ui) }
    }

    private func go(_ delta: Int) {
        let next = page + delta
        guard next >= 0, next < pages else { if next >= pages { dismiss() }; return }
        Feel.selection()
        Motion.perform(Motion.glide, reduceMotion: reduceMotion) { page = next }
    }

    private func count(_ n: Int) -> String { "\(n) of \(pages)" }

    // MARK: Page 1: the week

    private var whatYouDid: some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            WeekStateBoard(recap: recap, count: count(1))
            RecapBoard(tag: "Last 12 weeks") {
                WeekColumns(weeks: TrainingLog.summary().weeks)
                    .padding(14)
            }
            RecapRecordsBoard(records: recap.records)
            if let badge = weekBadge {
                RecapBoard(tag: "New badge") {
                    HStack(spacing: Space.g3) {
                        LiftMedal(badge: badge, size: 44, showsProgress: false)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(badge.name).tTitle()
                            if let earned = badge.earned {
                                Text(earned).tSub().fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, Space.g3)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("recapBadge")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("recapPage0")
    }

    /// Monday to Sunday of the week the recap covers.
    private var weekRange: Range<Date>? {
        let cal = TrainingLog.calendar
        guard let thisWeek = cal.dateInterval(of: .weekOfYear, for: .now)?.start,
              let lastWeek = cal.date(byAdding: .day, value: -7, to: thisWeek) else { return nil }
        return lastWeek..<thisWeek
    }

    /// A badge earned during the recap's week, if one was.
    private var weekBadge: LiftBadge? {
        if Motion.uiTesting {
            return recap.records.isEmpty ? nil : LiftBadge.all.first { $0.id == "three-plates" }
        }
        guard let range = weekRange else { return nil }
        return LiftBadge.all.first { b in b.earnedOn.map { range.contains($0) } ?? false }
    }

    /// The heaviest set of each lift logged that week, heaviest first.
    private var weekTopSets: [LoggedSet] {
        guard let range = weekRange else { return [] }
        let byLift = Dictionary(grouping: LiftHistory.all.filter { range.contains($0.date) }, by: { $0.lift.lowercased() })
        let tops = byLift.values.compactMap { list in
            list.max { a, b in a.weight == b.weight ? a.reps < b.reps : a.weight < b.weight }
        }
        return Array(tops.sorted { $0.weight > $1.weight }.prefix(3))
    }

    // MARK: Page 2: sleep

    private var sleepAndLifting: some View {
        RecapBoard(tag: "Recovery and lifting", trailing: count(2)) {
            VStack(alignment: .leading, spacing: Space.g4) {
                Text("Sleep before your sessions")
                    .font(.displaySection)
                    .textCase(.uppercase)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                SleepBars(nights: recap.nights)
                HStack(spacing: Space.g4) {
                    Label("7 h or more", systemImage: "checkmark")
                        .foregroundStyle(Sprint.done)
                    Label("Under 7 h", systemImage: "moon.zzz.fill")
                        .foregroundStyle(Sprint.amber)
                    HStack(spacing: Space.g1) {
                        BoardPlate(size: 11)
                        Text("Record").foregroundStyle(Sprint.gold)
                    }
                }
                .font(.caption.weight(.semibold))
                .labelStyle(.titleAndIcon)
                .accessibilityHidden(true)
                Text(recap.sleepLine).tSub().fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("recapPage1")
    }

    // MARK: Page 3: next week

    @ViewBuilder private var nextWeek: some View {
        if Motion.uiTesting { sampleNextWeek } else { topSetsPage }
    }

    /// Real accounts: last week's heaviest set of each lift, from the log.
    private var topSetsPage: some View {
        let tops = weekTopSets
        return RecapBoard(tag: "Your top sets", trailing: count(3)) {
            if tops.isEmpty {
                Text("No sets logged that week. Nothing to beat yet.")
                    .tSub()
                    .padding(14)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(tops.enumerated()), id: \.offset) { i, s in
                        LiftRow(name: s.lift, glyph: LiftKit.lift(named: s.lift)?.glyph ?? .barbell,
                                scheme: "× \(s.reps)", weight: Units.number(s.weight), divider: i < tops.count - 1,
                                spoken: "\(s.lift), \(Units.spoken(s.weight)) for \(s.reps)")
                    }
                    BoardRule()
                    Text("The heaviest set of each lift you logged that week.")
                        .tSub()
                        .padding(14)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("recapPage2")
    }

    /// The screenshot walk's mockup page.
    private var sampleNextWeek: some View {
        let lifts = Array(Mock.lifts.prefix(3))
        return RecapBoard(tag: "Next week", trailing: count(3)) {
            VStack(spacing: 0) {
                Text("Push, Legs, Pull at these weights")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.top, Space.g3)
                    .padding(.bottom, Space.g1)
                ForEach(Array(lifts.enumerated()), id: \.element.id) { i, lift in
                    LiftRow(name: lift.name, glyph: lift.glyph, scheme: lift.target,
                            weight: Units.number(Loading.nudge(lift.today, up: true, lift.equipment)),
                            divider: i < lifts.count - 1)
                }
                BoardRule()
                Text("Adapt adjusts each one on the day from your readiness.")
                    .tSub()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("recapPage2")
    }
}

// MARK: - Recap boards

/// A recap board: a tag, an optional count on the right, the content.
private struct RecapBoard<Content: View>: View {
    let tag: String
    var trailing: String = ""
    @ViewBuilder var content: Content

    var body: some View {
        Board(tag) {
            if !trailing.isEmpty {
                Text(trailing).boardTag(14).foregroundStyle(Sprint.muted)
            }
        } content: {
            VStack(alignment: .leading, spacing: 0) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// The week as a verdict: green WEEK DONE with a closed ring at the
/// target, gold RECORD WEEK with the plate when it also set a record, white
/// TWO SHORT with the ring still open short of it; then volume, records and
/// the streak as a centred stat grid.
private struct WeekStateBoard: View {
    let recap: TrainingLog.Recap
    let count: String

    private var done: Bool { recap.sessions >= recap.target }
    private var record: Bool { done && !recap.records.isEmpty }

    /// The plate for a record week (a record outranks done), else the ring.
    private var mark: StateMark {
        if record { return .plate }
        return .ring(progress: Double(recap.sessions) / Double(max(1, recap.target)),
                     value: "\(recap.sessions)", unit: "of \(recap.target)")
    }

    var body: some View {
        Board("Week \(recap.weekNumber) recap") {
            Text(count).boardTag(14).foregroundStyle(Sprint.muted)
        } content: {
            StateHeadline(kind: record ? .record : (done ? .trained : .open),
                          title: Voice.weekWord(done: recap.sessions, target: recap.target, records: recap.records.count),
                          line: "\(recap.sessions) of \(recap.target) sessions. \(Voice.streak(recap.streak)).",
                          mark: mark)
            BoardRule()
            HStack(spacing: 0) {
                StatCell(label: "Volume", value: volumeText, valueSize: 30,
                         tint: recap.volumeChange > 0 ? Sprint.done : .white)
                divider
                StatCell(label: recap.records.count == 1 ? "Record" : "Records", value: "\(recap.records.count)",
                         valueSize: 30, tint: recap.records.isEmpty ? .white : Sprint.gold)
                divider
                StatCell(label: "Streak", value: "\(recap.streak)", unit: recap.streak == 1 ? "week" : "weeks",
                         valueSize: 30)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var volumeText: String {
        recap.volumeChange > 0 ? "+\(recap.volumeChange)%" : recap.volumeChange < 0 ? "−\(-recap.volumeChange)%" : "0%"
    }

    private var divider: some View {
        Rectangle().fill(BoardPalette.rule).frame(width: 0.5)
    }
}

/// The week's records as gold rows, or a line when there were none.
private struct RecapRecordsBoard: View {
    let records: [String]

    var body: some View {
        RecapBoard(tag: "Records", trailing: records.isEmpty ? "" : "\(records.count)") {
            if records.isEmpty {
                Text("No records this week.")
                    .tSub()
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(14)
            } else {
                ForEach(Array(records.enumerated()), id: \.offset) { i, r in
                    HStack(spacing: Space.g3) {
                        Text(r)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        Spacer(minLength: Space.g2)
                        BoardPlate(size: 15)
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: 48)
                    .overlay(alignment: .bottom) {
                        if i < records.count - 1 { BoardRule().padding(.leading, 14) }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(r), a new best")
                }
            }
        }
    }
}

/// The nights before each session: green at 7 hours or more, amber under,
/// a plate over a night that led to a record.
private struct SleepBars: View {
    let nights: [(day: String, sleep: Double, record: Bool)]

    var body: some View {
        HStack(alignment: .bottom, spacing: Space.g4) {
            ForEach(Array(nights.enumerated()), id: \.offset) { _, n in
                VStack(spacing: Space.g1) {
                    if n.record {
                        BoardPlate(size: 16)
                    }
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(n.sleep <= 0 ? Color.white.opacity(0.12) : n.sleep >= 7 ? Sprint.done : Sprint.amber)
                        .frame(width: 30, height: max(8, CGFloat(n.sleep) * 14))
                    Text(n.day).tCap()
                    Text(hours(n.sleep))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Sprint.muted)
                        .monospacedDigit()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(nights.map { $0.sleep > 0 ? String(format: "%@, %.1f hours", $0.day, $0.sleep) : "\($0.day), no sleep data" }.joined(separator: ". "))
    }

    private func hours(_ h: Double) -> String { h > 0 ? String(format: "%.1f h", h) : "–" }
}

/// The shareable week: the count huge, the streak, the records in gold
/// and twelve weeks of bars. Drawn for a story, 9 by 16, at fixed sizes:
/// the card is a picture, so it doesn't grow with the phone's text size.
struct RecapShareCard: View {
    let recap: TrainingLog.Recap

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g5) {
            HStack {
                Text("Week \(recap.weekNumber)").font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
                Spacer()
                // The brand mark, red on the black card (fixed size).
                BrandWordmark(height: 14)
            }
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 0) {
                Text("\(recap.sessions) of \(recap.target)")
                    .font(YearShareCard.figures(96))
                    .foregroundStyle(recap.sessions >= recap.target ? Sprint.done : Color.white)
                    .lineLimit(1).minimumScaleFactor(0.5)
                Text(recap.sessions >= recap.target
                     ? "Sessions. \(Voice.weekVerdict(done: recap.sessions, target: recap.target, records: recap.records.count))"
                     : "Sessions this week").tTitle()
            }
            HStack(alignment: .firstTextBaseline, spacing: Space.g2) {
                StreakFlame(state: .lit, size: 26, tint: Sprint.done)
                    .alignmentGuide(.firstTextBaseline) { d in d[.bottom] - 3 }
                Text("\(recap.streak)")
                    .font(YearShareCard.figures(30))
                    .foregroundStyle(.white)
                Text("week streak")
                    .font(YearShareCard.face(22))
                    .textCase(.uppercase)
                    .foregroundStyle(.white)
            }
            if !recap.records.isEmpty {
                VStack(alignment: .leading, spacing: Space.g2) {
                    ForEach(recap.records.prefix(3), id: \.self) { r in
                        HStack(spacing: Space.g2) {
                            BoardPlate(size: 16)
                            Text(r).tTitle().foregroundStyle(Sprint.gold).lineLimit(1)
                        }
                    }
                }
            }
            Text(Voice.volume(change: recap.volumeChange))
                .tSub()
            Spacer(minLength: 0)
            WeekColumns(weeks: TrainingLog.summary().weeks)
                .frame(height: 64)
        }
        .padding(Space.g6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .shareCardBackground()
        .environment(\.colorScheme, .dark)
        .dynamicTypeSize(.large)
    }
}
