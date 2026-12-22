import SwiftUI

// Records: every record you've set, newest first by month or by lift, the
// set in gold. A row opens its lift; holding one opens the record's set,
// what it beat and a share card (PlateDetailSheet). The engraved plate
// pieces below draw that sheet and the share card. Plates come only from
// saved sets (PlateWallModel).

// MARK: - The screen

struct PlateWallView: View {
    /// The plate whose set, story and share card are open.
    @State private var selected: RecordPlate?
    @State private var order: PrgRecordOrder = .recent
    @State private var m = BruutMetrics.phone
    @Environment(\.dynamicTypeSize) private var type

    private let plates: [RecordPlate]
    private let racks: [PlateRack]
    /// Build 29: the plates a later record beat, and when.
    private let beaten: [String: Date]

    init(plates: [RecordPlate]? = nil) {
        let now = HomeDemo.now
        let list = (plates ?? PlateWall.current(now: now).filter { $0.date <= now }).sorted { $0.date > $1.date }
        self.plates = list
        self.racks = PlateWall.racks(list)
        self.beaten = PlateWall.beaten(list)
    }

    var body: some View {
        // Records (mockups/app-v1 src/t-records.js): the count since the
        // first, then by lift or newest first. A row opens its lift; hold
        // one to share the record.
        let first = plates.map(\.date).min()
        let label = first.map { "\(countLabel(plates.count, "record")) since \($0.formatted(.dateTime.month(.abbreviated).year()))" }
            ?? "No records yet"
        PrgPage(title: "Records", identifier: "plateWallView") {
            PrgPageTitle(title: "Records", facts: label, m: m)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("plateWallHero")
            if plates.isEmpty {
                PrgNote(text: "Your first workout with a lift sets a baseline. Beat it for a record.", size: 15)
                    .padding(.horizontal, m.gutter)
                    .padding(.top, 16)
                    .accessibilityIdentifier("plateWallEmpty")
            } else {
                PrgSegment(options: [(PrgRecordOrder.lift, "By lift"), (PrgRecordOrder.recent, "Recent")], selected: $order,
                           identifier: { "records-\($0.rawValue)" }, label: "Order")
                    .padding(.horizontal, m.gutter)
                    .padding(.top, m.small ? 12 : 16)
                switch order {
                case .recent: recent
                case .lift: byLift
                }
            }
            whatCounts
                .padding(.horizontal, m.gutter)
                .padding(.top, m.prgSectionTop)
        }
        .prgMetrics($m)
        .sheet(item: $selected) { plate in
            PlateDetailSheet(plate: plate)
        }
    }

    // MARK: Newest first, by month

    /// Build 29: the records that still stand first, in gold; then the
    /// ones since beaten, by month, in white with the day they fell.
    private var recent: some View {
        let cal = TrainingLog.calendar
        let standing = plates.filter { beaten[$0.id] == nil }
        let fallen = plates.filter { beaten[$0.id] != nil }
        let months = Dictionary(grouping: fallen, by: { cal.dateInterval(of: .month, for: $0.date)?.start ?? $0.date })
        let keys = months.keys.sorted(by: >)
        let thisYear = cal.component(.year, from: HomeDemo.now)
        return VStack(alignment: .leading, spacing: 0) {
            if !standing.isEmpty {
                BruutEyebrow(text: "Standing", color: BruutColor.gold)
                    .padding(.top, m.prgSectionTop - 6)
                    .padding(.bottom, 2)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("recordsStanding")
                ForEach(standing.indices, id: \.self) { i in
                    recordRow(standing[i], last: i == standing.count - 1)
                }
            }
            ForEach(keys, id: \.self) { month in
                let list = (months[month] ?? []).sorted { $0.date > $1.date }
                BruutEyebrow(text: cal.component(.year, from: month) == thisYear
                             ? month.formatted(.dateTime.month(.wide))
                             : month.formatted(.dateTime.month(.wide).year()))
                    .padding(.top, m.prgSectionTop - 6)
                    .padding(.bottom, 2)
                    .accessibilityAddTraits(.isHeader)
                ForEach(list.indices, id: \.self) { i in
                    recordRow(list[i], last: i == list.count - 1)
                }
            }
        }
        .padding(.horizontal, m.gutter)
    }

    private func recordRow(_ p: RecordPlate, last: Bool) -> some View {
        let fell = beaten[p.id]
        let day = p.date.formatted(.dateTime.month(.abbreviated).day())
        let sub = fell.map { "\(day) · \(RecordStanding.beatenText($0))" } ?? "\(day) · \(p.rowKind)"
        return NavigationLink { LiftPage(name: p.lift) } label: {
            PrgRow(title: ProgressInk.name(p.lift), sub: sub, value: p.setText,
                   valueColor: fell == nil ? BruutColor.gold : BruutColor.text, last: last, m: m) {
                if fell == nil {
                    BruutMedal(size: 18)
                } else {
                    BruutLiftIcon(key: BruutIcons.key(lift: p.lift), size: 20, color: BruutColor.grey2)
                }
            }
        }
        .buttonStyle(PrgRowButtonStyle())
        .contextMenu {
            Button { selected = p } label: { Label("Share record", systemImage: "square.and.arrow.up") }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(PlateWall.spoken(p))
        .accessibilityValue(fell.map { RecordStanding.beatenText($0) } ?? "Standing")
        .accessibilityHint("Opens the lift")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: "Share record") { selected = p }
        .accessibilityIdentifier("plate-\(p.id)")
    }

    // MARK: By lift

    private var byLift: some View {
        let fresh = TrainingLog.calendar.date(byAdding: .day, value: -30, to: HomeDemo.now) ?? HomeDemo.now
        return VStack(spacing: 0) {
            ForEach(racks.indices, id: \.self) { i in
                if let latest = racks[i].newest {
                    liftRow(racks[i], latest: latest, fresh: latest.date >= fresh, last: i == racks.count - 1)
                }
            }
        }
        .padding(.horizontal, m.gutter)
        .padding(.top, 8)
    }

    private func liftRow(_ rack: PlateRack, latest: RecordPlate, fresh: Bool, last: Bool) -> some View {
        let sub = "\(countLabel(rack.plates.count, "record")) · \(latest.date.formatted(.dateTime.month(.abbreviated).day()))"
        return NavigationLink { LiftPage(name: rack.lift) } label: {
            // The newest record on a bar always stands: gold (build 29).
            PrgRow(title: ProgressInk.name(rack.lift), sub: sub, value: latest.setText,
                   valueColor: BruutColor.gold, last: last, m: m) {
                BruutLiftIcon(key: BruutIcons.key(lift: rack.lift), size: 22, color: BruutColor.grey1)
                    .overlay(alignment: .topTrailing) {
                        if fresh { BruutMedal(size: 10).offset(x: 5, y: -5) }
                    }
            }
        }
        .buttonStyle(PrgRowButtonStyle())
        .contextMenu {
            Button { selected = latest } label: { Label("Share newest record", systemImage: "square.and.arrow.up") }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ProgressInk.name(rack.lift))
        .accessibilityValue("\(countLabel(rack.plates.count, "record")), newest \(latest.fullText)")
        .accessibilityHint("Opens the lift")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("plateRack-\(rack.id)")
    }

    // MARK: What counts

    private var whatCounts: some View {
        PrgCard(m: m) {
            PrgCardLabel(label: "What counts")
            PrgNote(text: "Your first workout with a lift sets a baseline. Beat the weight, or do more reps at that weight or heavier. One record per lift per workout.",
                    color: BruutColor.grey1)
                .padding(.top, 6)
        }
    }
}

/// The Records page's order.
enum PrgRecordOrder: String, Hashable {
    case lift, recent
}

private struct PlateRackBoard: View {
    let rack: PlateRack
    let zoom: Namespace.ID
    let open: (RecordPlate) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var focus: String?
    /// How far the plates lean on their pegs, in degrees.
    @State private var tilt: Double = 0

    var body: some View {
        let still = reduceMotion || Motion.uiTesting
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(rack.lift)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                Spacer(minLength: Space.g2)
                Text(countLabel(rack.plates.count, "plate"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(BruutColor.grey1)
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .accessibilityAddTraits(.isHeader)
            ZStack(alignment: .top) {
                PlateRod()
                    .padding(.top, PlateRackMetrics.rodTop)
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: PlateRackMetrics.gap) {
                        ForEach(Array(rack.plates.enumerated()), id: \.element.id) { i, plate in
                            Button { open(plate) } label: {
                                HungPlate(plate: plate, zoom: zoom, tilt: still ? 0 : tilt, newest: i == 0)
                            }
                            .pressFeel()
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(PlateWall.spoken(plate))
                            .accessibilityHint("Opens the record")
                            .accessibilityAddTraits(.isButton)
                            .accessibilityAction(named: "Next plate") { step(from: plate, by: 1) }
                            .accessibilityAction(named: "Previous plate") { step(from: plate, by: -1) }
                            .accessibilityIdentifier("plate-\(plate.id)")
                        }
                        NextSlot()
                    }
                    .scrollTargetLayout()
                }
                .scrollIndicators(.hidden)
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: $focus, anchor: .leading)
                .contentMargins(.horizontal, 14, for: .scrollContent)
                // A swinging plate and its shadow may pass the bar's frame;
                // the board's own corners still clip the rack.
                .scrollClipDisabled()
                .onScrollGeometryChange(for: CGFloat.self) { geo in
                    geo.contentOffset.x
                } action: { old, new in
                    guard !still else { return }
                    // Lean against the motion, eased so a frame's jump
                    // never jerks the plates.
                    let target = max(-7, min(7, -(new - old) * 0.45))
                    tilt = tilt * 0.6 + target * 0.4
                }
                .onScrollPhaseChange { _, phase in
                    guard !still, phase == .idle else { return }
                    // Let go: they swing past upright once or twice and settle.
                    withAnimation(.spring(response: 0.55, dampingFraction: 0.32)) { tilt = 0 }
                }
            }
            .padding(.top, Space.g3)
            .padding(.bottom, Space.g4)
        }
        .aheadTile()
        .onAppear {
            // Start on the newest plate, so the first flick ticks too.
            if focus == nil { focus = rack.plates.first?.id }
        }
        .onChange(of: focus) { old, new in
            // A tick each time a plate settles at the front, not when the
            // bar first lays out.
            if old != nil, new != nil, old != new { Feel.selection() }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("plateRack-\(rack.id)")
    }

    /// VoiceOver's Next and Previous plate: slide the bar one plate along.
    private func step(from plate: RecordPlate, by delta: Int) {
        guard let i = rack.plates.firstIndex(where: { $0.id == plate.id }) else { return }
        let next = i + delta
        guard rack.plates.indices.contains(next) else { return }
        withAnimation(reduceMotion ? nil : Motion.glide) { focus = rack.plates[next].id }
    }
}

/// The rack's sizes, shared by the bar, the pegs and the plates.
private enum PlateRackMetrics {
    /// The plate's side: three on a bar, the set still readable.
    static let side: CGFloat = 60
    /// Between plates, so the pegs stand 88 apart.
    static let gap: CGFloat = 28
    /// From the top of the rack to the top of the bar.
    static let rodTop: CGFloat = 6
    static let rodHeight: CGFloat = 9
    /// The peg, from its cap on the bar to where the rim sits on it.
    static let peg: CGFloat = 16
}

/// A plate on its peg: the real engraved award hanging from the peg's top,
/// a neutral contact shadow under it, and its date on a small steel tag on
/// a string below.
private struct HungPlate: View {
    let plate: RecordPlate
    /// The record sheet zooms out of the plate itself.
    var zoom: Namespace.ID? = nil
    /// Degrees from upright, swinging about the peg's top.
    var tilt: Double = 0
    /// The newest plate on the bar hangs furthest off true.
    var newest = false

    var body: some View {
        let side = PlateRackMetrics.side
        VStack(spacing: 0) {
            PlatePeg()
                .frame(width: 12, height: PlateRackMetrics.peg)
            VStack(spacing: 0) {
                // A steel pin through the plate near its rim.
                Circle()
                    .fill(RadialGradient(colors: [Color(red: 0.85, green: 0.85, blue: 0.87), Color(red: 0.35, green: 0.35, blue: 0.38)],
                                         center: UnitPoint(x: 0.35, y: 0.35), startRadius: 0, endRadius: 5))
                    .frame(width: 8, height: 8)
                    .shadow(color: Color.black.opacity(0.6), radius: 1, x: 0, y: 1)
                    .padding(.bottom, -12)
                    .zIndex(1)
                EngravedPlate(set: plate.setText, side: side)
                    .shadow(color: Color.black.opacity(0.55), radius: 5, x: 0, y: 4)
                    .zoomSource(plate.id, in: zoom, cornerRadius: side / 2)
                    // The peg runs behind the rim, so the plate hangs on it.
                    .padding(.top, -10)
                DateTag(text: PlateWall.dayText(plate.date))
            }
            // Swings from the peg, so the pivot is the top of this stack;
            // hung a degree or two off true, like a real plate.
            .rotationEffect(.degrees(tilt + Self.lean(plate.id, newest: newest)), anchor: .top)
        }
        .frame(width: side)
        .frame(minHeight: Space.minHit)
        .contentShape(.rect)
    }
}

extension HungPlate {
    /// A degree or two either way, the same for a plate every time; the
    /// newest one, hung last, about four degrees, as drawn.
    static func lean(_ id: String, newest: Bool = false) -> Double {
        if newest { return -4 }
        let h = id.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        let leans: [Double] = [1.5, -1.5, 2, 1, -2, -1]
        return leans[h % leans.count]
    }
}

/// The record plate with its set engraved: "140" wide and gold, "LB × 8"
/// in caps under it.
struct EngravedPlate: View {
    let set: String
    let side: CGFloat

    var body: some View {
        let parts = set.components(separatedBy: " × ")
        let number = parts.first ?? set
        let rest = parts.count > 1 ? "\(Units.current.caps) × \(parts[1])" : ""
        ZStack {
            GoldPlateView()
                .frame(width: side, height: side)
            VStack(spacing: 0) {
                Text(number)
                    .font(TileType.number(side * 0.25))
                    .tracking(-0.05 * side * 0.25)
                    .foregroundStyle(BruutColor.gold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                if !rest.isEmpty {
                    Text(rest)
                        .font(.caption2.weight(.heavy))
                        .foregroundStyle(BruutColor.gold.opacity(0.85))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .dynamicTypeSize(...DynamicTypeSize.large)
                }
            }
            .frame(width: side * 0.7)
        }
        .frame(width: side, height: side)
    }
}

/// A free peg at the end of the bar: where the next record will hang.
private struct NextSlot: View {
    var body: some View {
        VStack(spacing: 0) {
            PlatePeg()
                .frame(width: 12, height: PlateRackMetrics.peg)
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Sprint.steelInk.opacity(0.3), style: StrokeStyle(lineWidth: 1.2, dash: [4, 4]))
                .frame(width: PlateRackMetrics.side * 0.7, height: PlateRackMetrics.side * 0.8)
                .overlay {
                    Text("Next\none")
                        .font(.caption2.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(Sprint.faint)
                }
                .padding(.top, -4)
        }
        .frame(width: PlateRackMetrics.side)
        .accessibilityLabel("Your next record hangs here")
    }
}

/// The date on a small steel tag, hung from the plate by a short string.
private struct DateTag: View {
    let text: String

    var body: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Color.white.opacity(0.3))
                .frame(width: 1, height: 12)
            Text(text)
                .font(.caption2.weight(.heavy))
                .textCase(.uppercase)
                .tracking(0.6)
                .monospacedDigit()
                .foregroundStyle(Color(red: 0.85, green: 0.85, blue: 0.87))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 7)
                .frame(minWidth: 48, minHeight: 19)
                .background(LinearGradient(colors: [Color(red: 0.29, green: 0.29, blue: 0.31), Color(red: 0.18, green: 0.18, blue: 0.2)],
                                           startPoint: .top, endPoint: .bottom),
                            in: .rect(cornerRadius: 4, style: .continuous))
                .overlay(alignment: .top) {
                    Rectangle().fill(Color.white.opacity(0.18)).frame(height: 1).padding(.horizontal, 3)
                }
        }
        .accessibilityHidden(true)
    }
}

/// The steel bar the pegs stand on, across the whole tile: light along
/// its top edge, dark under it.
private struct PlateRod: View {
    var body: some View {
        Rectangle()
            .fill(LinearGradient(stops: [.init(color: Color(red: 0.54, green: 0.54, blue: 0.57), location: 0),
                                         .init(color: Color(red: 0.29, green: 0.29, blue: 0.31), location: 0.45),
                                         .init(color: Color(red: 0.165, green: 0.165, blue: 0.18), location: 1)],
                                 startPoint: .top, endPoint: .bottom))
            .frame(height: PlateRackMetrics.rodHeight)
            .shadow(color: Color.black.opacity(0.6), radius: 0, x: 0, y: 1)
            .accessibilityHidden(true)
    }
}

/// One peg: a steel post 6 wide hanging from the bar, round along its length.
private struct PlatePeg: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 2, style: .continuous)
            .fill(LinearGradient(colors: [Color(red: 0.23, green: 0.23, blue: 0.25), Color(red: 0.54, green: 0.54, blue: 0.57),
                                          Color(red: 0.23, green: 0.23, blue: 0.25)],
                                 startPoint: .leading, endPoint: .trailing))
            .frame(width: 6)
            .frame(maxHeight: .infinity)
            .accessibilityHidden(true)
    }
}

/// No records yet: a board with a bare peg on an empty bar, and what will
/// hang there.
private struct BarePegBoard: View {
    var body: some View {
        Board("Plate Wall") {
            Text("No records yet").boardTag(14).foregroundStyle(BruutColor.grey1)
        } content: {
            VStack(spacing: Space.g4) {
                ZStack(alignment: .top) {
                    PlateRod()
                        .padding(.horizontal, Space.g6)
                        .padding(.top, PlateRackMetrics.rodTop)
                    VStack(spacing: 0) {
                        PlatePeg()
                            .frame(width: 12, height: 40)
                        // Where the first plate will hang: its outline, dashed.
                        Circle()
                            .strokeBorder(Sprint.steelInk.opacity(0.25), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                            .frame(width: 96, height: 96)
                            .padding(.top, -6)
                    }
                }
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
                VStack(spacing: Space.g2) {
                    Text("Your first record lands here")
                        .font(.displaySection)
                        .textCase(.uppercase)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Beat a best from an earlier workout and its gold plate hangs on this peg, engraved with the set and the day.")
                        .tSub()
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 14)
                .accessibilityElement(children: .combine)
            }
            .padding(.top, Space.g3)
            .padding(.bottom, Space.g5)
        }
        .accessibilityIdentifier("plateWallEmpty")
    }
}

// MARK: - One plate

/// A plate up close, as an object sheet: the plate tile, the lift and the
/// rule it passed, a ×. The plate drops onto the sheet, then the set, the
/// day, the best it beat and by how much. Once down it leans with the
/// phone and a shake spins it (`TiltPlate`; still under Reduce Motion).
/// Replay drops it again; Share sends a story-size card.
struct PlateDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var type
    let plate: RecordPlate

    @State private var drops = 0
    @State private var landed = Motion.uiTesting
    @State private var card: Image?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                    .padding(.top, 16)

                PlateDrop(falls: !reduceMotion && !Motion.uiTesting, delay: .milliseconds(drops == 0 ? 300 : 60),
                          rebound: 10, onImpact: impact) {
                    // In the hand: it leans with the phone, a shake spins it.
                    TiltPlate {
                        GoldPlateView(title: plate.lift, detail: plate.setText)
                    }
                }
                .frame(width: 200, height: 200)
                .id(drops)
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)

                setBoard
                    .opacity(landed ? 1 : 0)

                actions
                    .padding(.bottom, Space.g4)
            }
            .padding(.horizontal, Space.gutter)
        }
        .scrollBounceBehavior(.basedOnSize)
        .bruutBackground()
        .bruutSheet()
        .task { render() }
        .accessibilityIdentifier("plateDetail")
    }

    /// The object's header: the medal, the lift in Unbounded, the rule it
    /// passed in gold, and the ×.
    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            BruutMedal(size: 28)
                .frame(width: 34)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                BruutEyebrow(text: plate.kindTitle, color: BruutColor.gold)
                    .lineLimit(1)
                Text(ProgressInk.name(plate.lift))
                    .font(BruutFont.wide(22, type))
                    .tracking(-0.8)
                    .foregroundStyle(BruutColor.text)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 8)
            CloseButton { dismiss() }
        }
        .frame(minHeight: 56)
    }

    /// The set, the day, and what it beat.
    private var setBoard: some View {
        PrgCard(m: .phone) {
            PrgCardLabel(label: "The set", note: PlateWall.tagText(plate.date))
            VStack(alignment: .leading, spacing: 2) {
                Text(plate.fullText)
                    .font(BruutFont.wide(28, type))
                    .tracking(-1)
                    .foregroundStyle(BruutColor.gold)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                PrgCaption(plate.date.formatted(.dateTime.weekday(.wide).day().month(.wide).year()))
            }
            .padding(.top, 6)
            .accessibilityElement(children: .combine)
            comparison
        }
    }

    /// The best it beat and by how much, side by side.
    @ViewBuilder private var comparison: some View {
        BruutColor.hair.frame(height: 1)
            .padding(.top, 12)
        if plate.before.isEmpty {
            PrgNote(text: plate.line, color: BruutColor.grey1)
                .padding(.top, 10)
        } else {
            HStack(alignment: .top, spacing: 12) {
                cell("Previous best", value: plate.before, sub: plate.previousDate.map { PlateWall.tagText($0) }, color: BruutColor.text)
                cell("Beat it by", value: plate.gain.isEmpty ? "–" : plate.gain,
                     sub: plate.gainLabel.isEmpty ? nil : plate.gainLabel, color: BruutColor.gold)
            }
            .padding(.top, 10)
            PrgNote(text: plate.line)
                .padding(.top, 10)
        }
    }

    private func cell(_ label: String, value: String, sub: String?, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            BruutEyebrow(text: label, color: BruutColor.grey2)
            Text(value)
                .font(BruutFont.wide(20, type))
                .foregroundStyle(color)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if let sub {
                PrgCaption(sub, color: BruutColor.grey2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    /// Share is the one action; Replay and Done are secondary.
    private var actions: some View {
        VStack(spacing: 10) {
            share
            HStack(spacing: 10) {
                // Under Reduce Motion the plate only fades in, so there's
                // no drop to replay.
                if !reduceMotion {
                    Button {
                        drops += 1
                    } label: {
                        Text("Replay").frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(PlateKeyStyle(primary: false))
                    .accessibilityHint("Drops the plate again")
                    .accessibilityIdentifier("plateReplay")
                }
                Button { dismiss() } label: {
                    Text("Done").frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(PlateKeyStyle(primary: false))
                .accessibilityIdentifier("plateDone")
            }
        }
    }

    @ViewBuilder private var share: some View {
        let text = "New record on \(plate.lift): \(plate.fullText), \(plate.dateText). Logged with Bruut."
        Group {
            if let card {
                ShareLink(item: card, subject: Text("\(plate.lift) record"), message: Text(text),
                          preview: SharePreview("\(plate.lift) record", image: card)) {
                    Text("Share").frame(maxWidth: .infinity, minHeight: 48)
                }
            } else {
                ShareLink(item: text) { Text("Share").frame(maxWidth: .infinity, minHeight: 48) }
            }
        }
        .buttonStyle(PlateKeyStyle(primary: true))
        .accessibilityIdentifier("plateShare")
    }

    private func impact() {
        EquipmentMotion.clunk(45)
        // The drop itself (PlateDrop) keeps its own physical timing.
        withAnimation(EquipmentMotion.animation(Motion.glide, reduceMotion: reduceMotion)) { landed = true }
    }

    /// The plate as a story-size picture (1080 by 1920).
    private func render() {
        let renderer = ImageRenderer(content: PlateShareCard(plate: plate).frame(width: 360, height: 640))
        renderer.scale = 3
        if let ui = renderer.uiImage { card = Image(uiImage: ui) }
    }
}

/// The record as a 9:16 card: the plate, the set and what it beat. Flat
/// black, no gradient, a small wordmark.
struct PlateShareCard: View {
    let plate: RecordPlate

    var body: some View {
        VStack(spacing: Space.g5) {
            HStack {
                // The brand mark, red on the black card (fixed size).
                BrandWordmark(height: 14)
                Spacer()
                Text(plate.dateText).font(.caption.weight(.semibold)).foregroundStyle(BruutColor.grey1)
            }
            Spacer(minLength: 0)
            GoldPlateView(title: plate.lift, detail: plate.setText)
                .frame(width: 260, height: 260)
            VStack(spacing: 6) {
                Text("New record")
                    .font(.subheadline.weight(.heavy)).textCase(.uppercase).tracking(1.2)
                    .foregroundStyle(BruutColor.gold)
                Text(plate.lift)
                    .font(YearShareCard.face(34)).textCase(.uppercase)
                    .lineLimit(2).minimumScaleFactor(0.6)
                    .foregroundStyle(Color.white)
                Text(plate.fullText)
                    .font(YearShareCard.figures(26))
                    .foregroundStyle(Color.white)
                if !plate.before.isEmpty {
                    Text("Previous best \(plate.before)")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(BruutColor.grey1)
                }
            }
            .multilineTextAlignment(.center)
            Spacer(minLength: 0)
        }
        .padding(Space.g6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Sprint.bg)
        .environment(\.colorScheme, .dark)
        .dynamicTypeSize(.large)
    }
}

// MARK: - Spoken

private extension RecordPlate {
    /// The row's words for what made it a record. The estimate's are the
    /// lift page's own, so the date and the reason fit an SE's row.
    var rowKind: String {
        kindTitle == RecordWording.Kind.estimatedMax.title ? "Best est. max" : kindTitle
    }
}

extension PlateWall {
    /// What VoiceOver says for a hung plate: "Bench Press, 235 pounds for
    /// 5, December 16, record. Heaviest weight."
    static func spoken(_ plate: RecordPlate) -> String {
        let set = plate.fullText
            .replacingOccurrences(of: " lb", with: " pounds")
            .replacingOccurrences(of: " kg", with: " kilograms")
            .replacingOccurrences(of: " × ", with: " for ")
        let day = plate.date.formatted(.dateTime.month(.wide).day())
        return "\(plate.lift), \(set), \(day), record. \(plate.kindTitle)."
    }
}

/// The record sheet's keys: secondaries, the quiet fill and no white
/// (build 29's one button system).
private struct PlateKeyStyle: ButtonStyle {
    let primary: Bool
    @Environment(\.dynamicTypeSize) private var type

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(BruutFont.text(primary ? 16 : 15, .semibold, type))
            .foregroundStyle(BruutColor.text)
            .background(Capsule().fill(BruutColor.chip))
            .contentShape(.capsule)
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}
