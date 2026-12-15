import SwiftUI

// What keeps lifters coming back (retention-research.md): a weekly streak
// that treats rest as training, one goal for month one, a Monday recap that
// summarizes the log, and one gentle nudge after a missed week.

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

// The comeback is Home's Today board after two weeks off (HomeView).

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

    /// Up to three lifts from completed, comparable work. The
    /// screenshot walk uses the demo lifts.
    static var comeback: [Lift] {
        if Motion.uiTesting {
            return ["bench", "ohp", "incline"].compactMap { id in Mock.lifts.first { $0.id == id }?.lighter(0.9, sets: 3) }
        }
        return LiftHistory.withSnapshot { comeback(now: .now) }
    }

    private static func comeback(now: Date) -> [Lift] {
        let sources = PlanHistory.returnSources(logs: TrainingLog.logs, rows: LiftHistory.committedSets(now: now),
                                                now: now, unit: Units.current) { scope in
            scope.gym == LiftPrescription.currentGym(for: scope.equipment) &&
            scope.station == StationBook.currentID(kit: scope.equipment, exerciseID: scope.exercise)
        }
        var result: [Lift] = []
        let kit = KitFit.kit
        // Reusing an occurrence is safe only when it identifies one source.
        let grouped = Dictionary(grouping: sources, by: { $0.request.occurrence })
        for attempt in sources {
            let request = attempt.request
            guard !request.occurrence.isEmpty, grouped[request.occurrence]?.count == 1,
                  let e = ExerciseLibrary.named(attempt.name), kit.allows(e),
                  e.equipment != .dumbbell || Loading.hasValidRack(Units.current),
                  request.exerciseID == e.id, request.equipment == e.equipment.rawValue,
                  request.unilateral == e.unilateral, request.hands == e.hands,
                  let first = request.targets.first?.numbers,
                  let weight = returnWeight(first.weight, equipment: e.equipment) else { continue }
            let count = min(3, request.targets.count)
            let base = Lift.planned(e, scheme: "\(count) × \(first.reps)", weight: weight, occurrenceID: request.occurrence)
            result.append(LiftHistory.apply(base))
            if result.count == 3 { break }
        }
        return result
    }

    /// Aim near nine tenths in the loading unit, never above the verified
    /// baseline. Never turn a lighter return into less assistance.
    static func returnWeight(_ original: Int, equipment: Equipment) -> Int? {
        guard (0...100_000).contains(original) else { return nil }
        let target = Units.pounds(Units.value(original) * 0.9)
        let weight: Int
        switch equipment {
        case .assisted:
            guard Loading.pin(for: original, equipment) == original else { return nil }
            weight = original
        case .bodyweight: return original == 0 ? 0 : nil
        // A band level stays the same band.
        case .band: return (BandLevel.lightest...BandLevel.heaviest).contains(original) ? original : nil
        case .barbell:
            let bar = Loading.barPounds
            guard original >= bar else { return nil }
            let side = Loading.perSide(max(bar, target))
            weight = Units.pounds(Loading.bar + 2 * side.list.reduce(0, +))
            guard Loading.perSide(weight).left == 0 else { return nil }
            // Rounding down on a sparse bar can turn 35 kg into 15 kg.
            // If the old mark is closer to the requested fraction, keep it
            // only if this bar can actually carry it.
            if abs(10 * Units.value(weight) - 9 * Units.value(original)) > Units.value(original) {
                return Loading.perSide(original).left == 0 ? original : nil
            }
        case .weighted: weight = Loading.pin(for: target, .weighted)
        case .dumbbell:
            let rack = Loading.dumbbellRack
            weight = rack.nearest(target)
            guard rack.owns(weight) else { return nil }
        case .kettlebell, .cable, .machine:
            weight = Loading.snap(target, equipment)
        }
        guard weight <= original,
              weight > 0 || equipment == .assisted || equipment == .weighted else { return nil }
        guard abs(10 * Units.value(weight) - 9 * Units.value(original)) <= Units.value(original) else {
            // A tie on the rounded target can choose the wrong side of
            // a sparse rack. Do not discard a closer, verified old size.
            switch equipment {
            case .dumbbell: return Loading.dumbbellRack.owns(original) ? original : nil
            case .kettlebell: return Loading.kettlebells.contains(original) ? original : nil
            case .weighted, .machine, .cable:
                return Loading.pin(for: original, equipment) == original ? original : nil
            default: return nil
            }
        }
        return weight
    }
}

/// Snapshot what the user is about to open, excluding transient occurrence IDs.
struct ComebackPreview: Equatable {
    private struct Item: Equatable {
        let exercise: String?
        let name: String
        let kit: String
        let hands: Int
        let side: Bool
        let sets: Int
        let reps: Int
        let weight: Int
        let station: UUID?
    }
    private let unit = Units.current
    private let gym = UserDefaults.standard.integer(forKey: "gymKind")
    private let items: [Item]

    init(_ lifts: [Lift]) {
        items = lifts.map {
            Item(exercise: $0.exerciseID, name: $0.name, kit: $0.kit,
                 hands: $0.hands, side: $0.unilateral, sets: $0.sets, reps: $0.reps, weight: $0.today,
                 station: StationBook.currentID(kit: $0.kit, exerciseID: $0.exerciseID))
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
                     detail: "\(Voice.weekVerdict(done: recap.sessions, target: recap.target, records: recap.records.count)) \(recap.sessions) of \(recap.target) training days, \(countLabel(recap.records.count, "record")).",
                     chevron: true, divider: false)
                .boardCard()
                .contentShape(.rect)
        }
        .pressFeel()
        .accessibilityHint("Opens your weekly sessions and top sets")
        .accessibilityIdentifier("recapCard")
    }
}

/// Weekly sessions and top sets, with optional sharing.
struct RecapView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let recap: TrainingLog.Recap
    @State private var page = 0
    @State private var card: Image?
    private let pages = 2

    private var shareText: String {
        "Week \(recap.weekNumber): \(recap.sessions) of \(recap.target) training days, \(recap.records.count) records, \(recap.streak)-week streak. Logged with Bruut."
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
        let week = LiftHistory.all.filter { range.contains($0.date) && $0.dropOf == nil }
        let tops = PlateWall.loadGroups(week).compactMap { list in
            list.max { a, b in a.weight == b.weight ? a.reps < b.reps : a.weight < b.weight }
        }
        return Array(tops.sorted { $0.weight > $1.weight }.prefix(3))
    }

    // MARK: Page 2: top sets

    @ViewBuilder private var nextWeek: some View {
        if Motion.uiTesting { sampleTopSets } else { topSetsPage }
    }

    /// Real accounts: last week's heaviest set of each lift, from the log.
    private var topSetsPage: some View {
        let tops = weekTopSets
        return RecapBoard(tag: "Your top sets", trailing: count(2)) {
            if tops.isEmpty {
                Text("No comparable sets for your current equipment that week.")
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
                    Text("Heaviest sets for your selected machines and other lifts. Assistance is excluded.")
                        .tSub()
                        .padding(14)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("recapPage2")
    }

    /// The screenshot walk's page: the real page's words, with the demo
    /// lifter's top sets. Nothing here promises next week's weights.
    private var sampleTopSets: some View {
        let lifts = Array(Mock.lifts.prefix(3))
        return RecapBoard(tag: "Your top sets", trailing: count(2)) {
            VStack(spacing: 0) {
                ForEach(Array(lifts.enumerated()), id: \.element.id) { i, lift in
                    LiftRow(name: lift.name, glyph: lift.glyph, scheme: "× \(lift.reps)",
                            weight: Units.number(lift.today), divider: i < lifts.count - 1)
                }
                BoardRule()
                Text("The heaviest set of each lift you logged that week.")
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
                          line: "\(recap.sessions) of \(recap.target) training days. \(Voice.streak(recap.streak)).",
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
                     ? "Training days. \(Voice.weekVerdict(done: recap.sessions, target: recap.target, records: recap.records.count))"
                     : "Training days this week").tTitle()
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
