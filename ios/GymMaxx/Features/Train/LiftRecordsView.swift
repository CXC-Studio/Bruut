import SwiftUI

/// The lift sheet's Records section: the best set ever as a gold plate,
/// the record board (each best with its day, its set and what it beat),
/// the rep records, the timeline of every record, and the way to the Plate
/// Wall. All of it from `LiftRecordBoard`, which reads the app's own record
/// rule and flags, so this, the Plate Wall and the gold banner agree.
struct LiftRecordsView: View {
    let series: LiftSeries
    let board: LiftRecordBoard

    @AppStorage("levelsOn") private var levelsOn = true
    @State private var openPlate: RecordPlate?
    @State private var showsWall = false
    @State private var allRecords = false
    @State private var allReps = false
    /// The best plate as a story-size picture, for Share.
    @State private var card: Image?

    private var lift: Lift { series.lift }
    private static let shortList = 5
    private static let repList = 8

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            if board.isEmpty {
                EmptyState(art: .goldPlate, title: "Your first record lands here",
                           message: "Log this lift once to set your baseline. Beat it, and the record is hung here in gold.")
                    .accessibilityIdentifier("liftNoHistory")
                if lift.keepsRecords { rules }
            } else {
                hero
                if hasBoardRows { bests }
                if !board.reps.isEmpty { repTable }
                level
                timeline
                wallLink
            }
        }
        .sheet(item: $openPlate) { plate in
            PlateDetailSheet(plate: plate)
        }
        .sheet(isPresented: $showsWall) {
            NavigationStack { PlateWallView() }
        }
        .task(id: board.bestPlate?.id) { render() }
    }

    // MARK: Hero

    private var bestTitle: String {
        switch series.rule {
        case .assist: "Least assist"
        case .reps: "Most reps"
        case .load: lift.equipment == .weighted ? "Most added" : "Heaviest set"
        }
    }

    @ViewBuilder private var hero: some View {
        if let t = board.topSet, let set = t.set {
            let plate = board.bestPlate
            Board("Best ever") {
                Text(PlateWall.tagText(t.date)).boardTag(14).foregroundStyle(Sprint.muted)
            } content: {
                VStack(spacing: 0) {
                    HStack(alignment: .center, spacing: 14) {
                        Group {
                            if plate != nil {
                                GoldPlateView(title: lift.name, detail: series.compactSet(set))
                            } else {
                                // A best from the first workout is a baseline,
                                // not a record: the plate waits, dimmed.
                                GoldPlateView(title: lift.name, detail: series.compactSet(set))
                                    .saturation(0.4)
                                    .opacity(0.5)
                            }
                        }
                        .frame(width: 124, height: 124)
                        .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(bestTitle)
                                .font(.caption.weight(.heavy)).tracking(1).textCase(.uppercase)
                                .foregroundStyle(plate != nil ? Sprint.gold : Sprint.muted)
                            Text(series.compactSet(set))
                                .font(.numeral(44))
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                            if lift.equipment != .bodyweight {
                                Text(series.unit(.topSet).uppercased())
                                    .boardTag(14)
                                    .foregroundStyle(Sprint.muted)
                            }
                            Text(beatLine(t, set: { series.compactSet($0) }))
                                .tSub()
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.top, 2)
                        }
                        .accessibilityElement(children: .combine)
                        Spacer(minLength: 0)
                    }
                    .padding(14)
                    if let plate {
                        BoardRule()
                        HStack(spacing: Space.g2) {
                            Button {
                                openPlate = plate
                            } label: {
                                Label("Open plate", systemImage: "circle.circle")
                            }
                            .buttonStyle(.sprint(.secondary, .small))
                            .accessibilityIdentifier("recordOpenPlate")
                            Spacer(minLength: 0)
                            share(plate)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, Space.g2)
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("recordHeroBoard")
        }
    }

    @ViewBuilder private func share(_ plate: RecordPlate) -> some View {
        let text = "\(plate.lift) record: \(plate.fullText), \(plate.dateText). Logged with Bruut."
        Group {
            if let card {
                ShareLink(item: card, subject: Text("\(plate.lift) record"), message: Text(text),
                          preview: SharePreview("\(plate.lift) record", image: card)) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
            } else {
                ShareLink(item: text) { Label("Share", systemImage: "square.and.arrow.up") }
            }
        }
        .buttonStyle(.sprint(.secondary, .small))
        .accessibilityIdentifier("recordShare")
    }

    /// The best plate as the Plate Wall's story card (1080 by 1920).
    private func render() {
        guard let plate = board.bestPlate, !Motion.uiTesting else { return }
        let renderer = ImageRenderer(content: PlateShareCard(plate: plate).frame(width: 360, height: 640))
        renderer.scale = 3
        if let ui = renderer.uiImage { card = Image(uiImage: ui) }
    }

    /// "Nov 18 · beat 235 × 3 from Nov 2", or the baseline's line.
    private func beatLine(_ b: BoardBest, set text: (LiftSeries.SetLine) -> String) -> String {
        let day = LiftSeries.shortDay(b.date)
        if let s = b.beatSet {
            let when = b.beatDate.map { " from \(LiftSeries.shortDay($0))" } ?? ""
            return "\(day) · beat \(text(s))\(when)"
        }
        if let v = b.beat {
            let when = b.beatDate.map { " from \(LiftSeries.shortDay($0))" } ?? ""
            return "\(day) · beat \(v.formatted())\(when)"
        }
        return "\(day) · your first workout's best"
    }

    /// What the logger counts as a record, in the order it checks: the
    /// same rule as `LiftHistory.beats`.
    private var rules: some View {
        let lines: [(String, String)] = switch series.rule {
        case .reps: [("Most reps", "More reps in a set than ever before.")]
        case .assist: [("Least assistance", "Less help than ever before."),
                       ("More reps", "More reps than ever with this much help or less.")]
        case .load: [("Heaviest weight", "Heavier than you've ever lifted it."),
                     ("More reps", "More reps than ever at this weight or heavier."),
                     ("Best est. 1RM", "A higher estimated max, from a set of 1 to 10 reps.")]
        }
        return Board("What counts as a record") {
            EmptyView()
        } content: {
            VStack(spacing: 0) {
                ForEach(Array(lines.enumerated()), id: \.offset) { i, line in
                    HStack(alignment: .firstTextBaseline, spacing: Space.g3) {
                        BoardPlate(size: 14)
                            .alignmentGuide(.firstTextBaseline) { d in d[.bottom] - 2 }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(line.0).tTitle()
                            Text(line.1).tSub().fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, Space.g3)
                    .overlay(alignment: .bottom) { if i < lines.count - 1 { BoardRule().padding(.leading, 40) } }
                    .accessibilityElement(children: .combine)
                }
                BoardRule()
                Text("Your first workout of a lift sets the baseline; records start the time after.")
                    .font(.footnote)
                    .foregroundStyle(Sprint.faint)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: Record board

    private var hasBoardRows: Bool {
        board.estimate != nil || (board.run?.weeks ?? 0) >= 2
            || (series.countsVolume && (board.setVolume != nil || board.sessionVolume != nil))
    }

    private var bests: some View {
        Board("Record board") {
            Text(countLabel(board.sessions, "session")).boardTag(14).foregroundStyle(Sprint.muted)
        } content: {
            VStack(spacing: 0) {
                // The best set itself is the gold hero above, so the board starts
                // with the estimate.
                if let e = board.estimate {
                    let from = e.set.map { "From \(series.compactSet($0)) · " } ?? ""
                    bestRow("Best est. 1RM", kind: "Estimated", value: Units.current == .kg ? Units.number(e.value) : e.value.formatted(), unit: series.unit(.estimate),
                            detail: from + estimateBeat(e))
                }
                if series.countsVolume, let v = board.setVolume, let set = v.set {
                    bestRow("Best set volume", kind: "Lifted", value: Units.whole(v.value).grouped, unit: Units.current.symbol,
                            detail: "\(series.compactSet(set)) · " + volumeBeat(v))
                }
                if series.countsVolume, let v = board.sessionVolume {
                    bestRow("Best session volume", kind: "Lifted", value: Units.whole(v.value).grouped, unit: Units.current.symbol,
                            detail: beatLine(v, set: { series.compactSet($0) }))
                }
                if let run = board.run, run.weeks >= 2 {
                    bestRow("Longest run", kind: nil, value: "\(run.weeks)", unit: "weeks",
                            detail: "In a row with this lift, \(LiftSeries.shortDay(run.start)) to \(LiftSeries.shortDay(run.end))",
                            divider: false)
                }
                if board.estimate != nil || lift.isPair {
                    BoardRule()
                    Text(footnote)
                        .font(.footnote)
                        .foregroundStyle(Sprint.faint)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .accessibilityIdentifier("recordBoard")
    }

    private var footnote: String {
        var bits: [String] = []
        if board.estimate != nil {
            bits.append("Est. 1RM is an estimate: weight × (1 + reps ÷ 30), the Epley formula, from sets of 1 to 10 reps only.")
        }
        if lift.isPair {
            bits.append(lift.equipment == .kettlebell ? "Weights are per bell; volume counts both bells." : "Weights are per dumbbell; volume counts both.")
        }
        return bits.joined(separator: " ")
    }

    /// "Nov 6 · beat 1,290 (215 × 6) from Oct 23".
    private func volumeBeat(_ v: BoardBest) -> String {
        let day = LiftSeries.shortDay(v.date)
        guard let before = v.beat else { return "\(day) · your first workout's best" }
        let set = v.beatSet.map { " (\(series.compactSet($0)))" } ?? ""
        let when = v.beatDate.map { " from \(LiftSeries.shortDay($0))" } ?? ""
        return "\(day) · beat \(Units.whole(before).grouped)\(set)\(when)"
    }

    private func estimateBeat(_ e: BoardBest) -> String {
        let day = LiftSeries.shortDay(e.date)
        guard let before = e.beat else { return "\(day) · your first workout's best" }
        if Units.current == .kg { return "\(day) · up \(Units.gap(e.value, before)) from \(Units.number(before))" }
        return "\(day) · up \((e.value - before).formatted()) from \(before.formatted())"
    }

    private func bestRow(_ title: String, kind: String?, value: String, unit: String, detail: String,
                         divider: Bool = true) -> some View {
        HStack(alignment: .center, spacing: Space.g3) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(title).tTitle()
                    if let kind {
                        Text(kind)
                            .font(.system(size: 10, weight: .bold)).tracking(0.5).textCase(.uppercase)
                            .foregroundStyle(Sprint.muted)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Sprint.s2, in: .capsule)
                    }
                }
                Text(detail).tSub().fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: Space.g2)
            VStack(alignment: .trailing, spacing: 0) {
                Text(value).font(.numeral(26)).lineLimit(1).minimumScaleFactor(0.6)
                Text(unit).boardTag(12).foregroundStyle(Sprint.muted)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, Space.g3)
        .frame(minHeight: 60)
        .overlay(alignment: .bottom) { if divider { BoardRule().padding(.leading, 14) } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title)\(kind.map { ", \($0.lowercased())" } ?? ""): \(value) \(unit.replacingOccurrences(of: "lb", with: "pounds").replacingOccurrences(of: "kg", with: "kilograms")). \(detail)")
    }

    // MARK: Rep records

    private var weightHead: String {
        switch lift.equipment {
        case .assisted: "Assist"
        case .weighted: "Added"
        default: lift.isPair ? "Each" : "Weight"
        }
    }

    private var repTable: some View {
        let rows = allReps ? board.reps : Array(board.reps.prefix(Self.repList))
        return Board("Rep records") {
            Text(series.rule == .assist ? "least help first" : "heaviest first").boardTag(14).foregroundStyle(Sprint.muted)
        } content: {
            VStack(spacing: 0) {
                HStack(spacing: Space.g2) {
                    Text(weightHead).frame(maxWidth: .infinity, alignment: .leading)
                    Text("Best reps").frame(width: 72, alignment: .trailing)
                    if series.hasEstimate { Text("Est. 1RM").frame(width: 64, alignment: .trailing) }
                    Text("First").frame(width: 64, alignment: .trailing)
                }
                .font(.system(size: 10, weight: .semibold)).tracking(0.6).textCase(.uppercase)
                .foregroundStyle(Sprint.muted)
                .padding(.horizontal, 14)
                .frame(minHeight: 32)
                .accessibilityHidden(true)
                BoardRule()
                ForEach(Array(rows.enumerated()), id: \.element.id) { i, r in
                    HStack(spacing: Space.g2) {
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text(weightText(r.weight)).font(.numeral(22))
                            Text(lift.equipment == .assisted ? "\(Units.current.symbol) assist" : Units.current.symbol).font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Text("\(r.reps)")
                            .font(.numeral(22))
                            .frame(width: 72, alignment: .trailing)
                        if series.hasEstimate {
                            Text(r.estimate.map { "\($0)" } ?? "–")
                                .font(.numeral(18))
                                .foregroundStyle(Sprint.muted)
                                .frame(width: 64, alignment: .trailing)
                        }
                        Text(r.date.map { LiftSeries.shortDay($0) } ?? "–")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Sprint.muted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .frame(width: 64, alignment: .trailing)
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: 44)
                    .overlay(alignment: .bottom) { if i < rows.count - 1 { BoardRule().padding(.leading, 14) } }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(repSpoken(r))
                }
                BoardRule()
                Text(series.rule == .assist
                     ? "The most reps you've done with this much help or less. Beat one for a record."
                     : "The most reps you've done at each weight or heavier. Beat one for a record.")
                    .font(.footnote)
                    .foregroundStyle(Sprint.faint)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if board.reps.count > rows.count {
                    Button("Show all \(board.reps.count) weights") { allReps = true }
                        .buttonStyle(.sprint(.secondary, .small))
                        .padding(.bottom, Space.g3)
                }
            }
        }
        .accessibilityIdentifier("repRecords")
    }

    private func weightText(_ w: Int) -> String { lift.equipment == .weighted ? "+\(Units.number(w))" : Units.number(w) }

    private func repSpoken(_ r: RepRecord) -> String {
        let w = lift.weightText(r.weight).replacingOccurrences(of: "lb", with: "pounds").replacingOccurrences(of: "kg", with: "kilograms")
        var s = "\(w): \(r.reps) \(r.reps == 1 ? "rep" : "reps")"
        if let e = r.estimate { s += ", estimated max \(e)" }
        if let d = r.date { s += ", first done \(LiftSeries.spokenDay(d))" }
        return s
    }

    // MARK: Strength level

    /// Only for the four main lifts by their exact name, with a body weight
    /// you gave (Equipment, or your weigh-ins): the level is a rough guide
    /// and says so. Without one it waits quietly.
    @ViewBuilder private var level: some View {
        if levelsOn, let bodyweight = Loading.bodyweight, let e = board.estimate?.value,
           let main = MainLift.allCases.first(where: { $0.exercise == lift.name }),
           let strength = SmartSets.level(lift: main.rawValue, estimated: e, bodyweight: Double(bodyweight)) {
            StrengthLevelRow(lift: main.rawValue, level: strength, bodyweight: bodyweight)
        }
    }

    // MARK: Timeline

    private var timeline: some View {
        let plates = board.plates
        let rows = allRecords ? plates : Array(plates.prefix(Self.shortList))
        return Board("Record timeline") {
            Text(countLabel(plates.count, "record")).boardTag(14)
                .foregroundStyle(plates.isEmpty ? Sprint.muted : Sprint.gold)
        } content: {
            VStack(spacing: 0) {
                if plates.isEmpty {
                    HStack(spacing: Space.g3) {
                        BoardPlate(size: 26, color: Sprint.faint)
                        Text(lift.keepsRecords
                             ? "No records yet. Your first workout set the baseline; beat any best above and it lands here."
                             : "Extra volume sets don't count records.")
                            .tSub()
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                ForEach(Array(rows.enumerated()), id: \.element.id) { i, plate in
                    Button { openPlate = plate } label: {
                        HStack(alignment: .center, spacing: Space.g3) {
                            VStack(alignment: .leading, spacing: 0) {
                                Text(plate.date.formatted(.dateTime.month(.abbreviated).day()))
                                    .boardTag(15)
                                Text(plate.date.formatted(.dateTime.year()))
                                    .font(.caption2.weight(.semibold)).foregroundStyle(Sprint.faint)
                            }
                            .frame(width: 58, alignment: .leading)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(plate.kindTitle).tTitle()
                                Text(plate.before.isEmpty ? plate.line : "Beat \(plate.before)")
                                    .tSub().lineLimit(2)
                            }
                            Spacer(minLength: Space.g2)
                            HStack(spacing: 5) {
                                BoardPlate(size: 13)
                                Text(plate.setText)
                                    .font(.numeral(20))
                                    .foregroundStyle(Sprint.gold)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                            }
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Sprint.faint)
                        }
                        .padding(.horizontal, 14)
                        .frame(minHeight: 58)
                        .contentShape(.rect)
                    }
                    .pressFeel()
                    .overlay(alignment: .bottom) { if i < rows.count - 1 { BoardRule().padding(.leading, 14) } }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(LiftSeries.spokenDay(plate.date)). \(plate.kindTitle): \(plate.fullText). \(plate.line)")
                    .accessibilityHint("Opens the plate, with Share")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityIdentifier("recordRow-\(i)")
                }
                if plates.count > rows.count {
                    BoardRule()
                    Button("Show all \(plates.count) records") { allRecords = true }
                        .buttonStyle(.sprint(.secondary, .small))
                        .padding(.vertical, Space.g3)
                }
            }
        }
        .accessibilityIdentifier("recordTimeline")
    }

    private var wallLink: some View {
        Button { showsWall = true } label: {
            HStack(spacing: Space.g3) {
                GoldPlateView(compact: true)
                    .frame(width: 36, height: 36)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text("See all on Plate Wall").boardTag(17)
                    Text("Every record you've set, every lift").tSub()
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Sprint.faint)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 60)
            .boardCard()
            .contentShape(.rect)
        }
        .pressFeel()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("See all on Plate Wall")
        .accessibilityHint("Every record you've set, every lift")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("recordsPlateWall")
    }
}

/// Where a main lift's estimated max sits on a rough body-weight guide.
/// Placeholder multiples for men (SmartSets.thresholds) until the real
/// percentile table ships, so it says "rough guide", never a ranking.
struct StrengthLevelRow: View {
    let lift: String
    let level: SmartSets.Level
    /// The body weight it was judged at: always one you gave.
    let bodyweight: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            BoardHeader {
                Text("Strength level").boardTag()
            } trailing: {
                Text("Rough guide").boardTag(14).foregroundStyle(Sprint.muted)
            }
            VStack(alignment: .leading, spacing: Space.g2) {
                Text(level.name)
                    .font(.display(28, .heavy)).textCase(.uppercase)
                HStack(spacing: 3) {
                    ForEach(SmartSets.levels.indices, id: \.self) { i in
                        ProgressBar(value: i < level.index ? 1 : i == level.index ? level.progress : 0,
                                    tint: Color.white.opacity(0.85))
                    }
                }
                Text(level.index == SmartSets.levels.count - 1
                     ? "At the top of the guide for \(Units.text(bodyweight)) body weight."
                     : "\(Int((level.progress * 100).rounded()))% of the way to \(level.next), from your est. 1RM against \(Units.text(bodyweight)) body weight. A rough guide, not a ranking.")
                    .tSub()
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
        }
        .boardCard()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("strengthLevel")
    }
}
