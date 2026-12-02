import SwiftUI

// The Plate Wall: every record you've set as a gold plate, one board a
// lift, the newest plate first. A hero board leads with the count in gold
// and the newest plate. Flick along a lift's plates and each one ticks as
// it settles at the front. Tap a plate for the set, what it beat and a
// share card. Plates come only from saved sets (PlateWallModel).

// MARK: - The screen

struct PlateWallView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var selected: RecordPlate?
    /// A plate grows into its record.
    @Namespace private var zoom

    private let plates: [RecordPlate]
    private let racks: [PlateRack]

    init(plates: [RecordPlate]? = nil) {
        let list = plates ?? PlateWall.current()
        self.plates = list
        self.racks = PlateWall.racks(list)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g3) {
                if racks.isEmpty {
                    EmptyState(art: .goldPlate,
                               title: "Your first record lands here",
                               message: "Beat a best from an earlier workout and its gold plate hangs here, engraved with the set and the day.")
                        .frame(maxWidth: .infinity)
                        .padding(.top, Space.g8)
                        .accessibilityIdentifier("plateWallEmpty")
                } else {
                    PlateWallHero(plates: plates, racks: racks)
                    ForEach(racks) { rack in
                        PlateRackBoard(rack: rack, zoom: zoom) { selected = $0 }
                    }
                }
            }
            .sprintScreen()
            .padding(.top, Space.g2)
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .bruutBackground()
        .navigationTitle("Plate Wall")
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        // Its own back: pushed it pops, at the root of a sheet it closes it.
        .navigationBarBackButtonHidden(true)
        // Its own back button, so keep the edge swipe back too.
        .keepsSwipeBack()
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                }
                .accessibilityLabel("Back")
                .accessibilityIdentifier("plateWallBack")
            }
        }
        .sheet(item: $selected) { plate in
            PlateDetailSheet(plate: plate)
                .zoomDestination(plate.id, in: zoom)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("plateWallView")
    }
}

// MARK: - Hero

/// The count in gold, how many lifts it spans, the newest plate.
private struct PlateWallHero: View {
    let plates: [RecordPlate]
    let racks: [PlateRack]

    var body: some View {
        Board("Plate Wall") {
            Text(countLabel(plates.count, "record")).boardTag(14).foregroundStyle(Sprint.muted)
        } content: {
            HStack(alignment: .center, spacing: Space.g3) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text("\(plates.count)")
                            .bigNumber(TypeScale.xxl)
                            .foregroundStyle(Sprint.gold)
                            .lineLimit(1)
                        Text(plates.count == 1 ? "plate hung" : "plates hung")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Sprint.muted)
                    }
                    Text(line)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Sprint.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                GoldPlateView(compact: true)
                    .frame(width: 64, height: 64)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 14)
            .padding(.top, Space.g3)
            .padding(.bottom, 14)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("plateWallHero")
    }

    /// "Newest: Bench Press 235 × 5 · Dec 16, 2026. On 3 lifts."
    private var line: String {
        var s = ""
        if let newest = plates.first { s = "Newest: \(newest.lift) \(newest.setText) · \(newest.dateText). " }
        return s + "On \(countLabel(racks.count, "lift"))."
    }
}

// MARK: - One lift

/// One lift's plates on a board: small gold plates with the set in gold
/// numerals under each. Swipe along: each plate ticks as it settles at
/// the front.
private struct PlateRackBoard: View {
    let rack: PlateRack
    let zoom: Namespace.ID
    let open: (RecordPlate) -> Void

    @State private var focus: String?

    var body: some View {
        Board(rack.lift) {
            Text(countLabel(rack.plates.count, "plate")).boardTag(14).foregroundStyle(Sprint.muted)
        } content: {
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: Space.g4) {
                    ForEach(rack.plates) { plate in
                        Button { open(plate) } label: {
                            SmallPlate(plate: plate, zoom: zoom)
                        }
                        .pressFeel()
                        .accessibilityLabel("\(plate.lift), \(plate.fullText), \(plate.dateText). \(plate.kindTitle).")
                        .accessibilityHint("Opens the record")
                        .accessibilityIdentifier("plate-\(plate.id)")
                    }
                }
                .scrollTargetLayout()
            }
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $focus, anchor: .leading)
            .contentMargins(.horizontal, 14, for: .scrollContent)
            .padding(.vertical, 14)
        }
        .onAppear {
            // Start on the newest plate, so the first flick ticks too.
            if focus == nil { focus = rack.plates.first?.id }
        }
        .onChange(of: focus) { old, new in
            // A tick each time a plate settles at the front, not when the
            // row first lays out.
            if old != nil, new != nil, old != new { Feel.selection() }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("plateRack-\(rack.id)")
    }
}

/// A plate on a lift's board: the small gold award, the set in gold
/// numerals, the day under it.
private struct SmallPlate: View {
    let plate: RecordPlate
    /// The record sheet zooms out of the plate itself.
    var zoom: Namespace.ID? = nil

    private static let side: CGFloat = 60

    var body: some View {
        VStack(spacing: Space.g1) {
            GoldPlateView(compact: true)
                .frame(width: Self.side, height: Self.side)
                .zoomSource(plate.id, in: zoom, cornerRadius: Self.side / 2)
            Text(plate.setText)
                .font(.numeralMicro)
                .foregroundStyle(Sprint.gold)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(PlateWall.dayText(plate.date))
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Sprint.muted)
                .lineLimit(1)
        }
        .frame(minWidth: 72)
        .frame(minHeight: 44)
        .contentShape(.rect)
    }
}

// MARK: - One plate

/// A plate up close, as an object sheet: the plate tile, the lift and the
/// rule it passed, a ×. The plate drops onto the sheet, then the set, the
/// day, the best it beat and by how much. Replay drops it again; Share
/// sends a story-size card.
struct PlateDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let plate: RecordPlate

    @State private var drops = 0
    @State private var landed = Motion.uiTesting
    @State private var card: Image?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g4) {
                header
                    .padding(.top, Space.g4)

                PlateDrop(falls: !reduceMotion && !Motion.uiTesting, delay: .milliseconds(drops == 0 ? 300 : 60),
                          rebound: 10, onImpact: impact) {
                    GoldPlateView(title: plate.lift, detail: plate.setText)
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

    /// The object's header: the plate tile, the lift in the display face,
    /// the rule it passed as a tag, and the ×.
    private var header: some View {
        HStack(alignment: .center, spacing: Space.g3) {
            GoldPlateView(compact: true)
                .frame(width: 56, height: 56)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Space.g1) {
                Text(plate.lift)
                    .font(.displayScreen)
                    .textCase(.uppercase)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                StateTag(text: plate.kindTitle, tint: Sprint.goldSoft, ink: Sprint.gold)
            }
            Spacer(minLength: Space.g2)
            CloseButton { dismiss() }
        }
        .frame(minHeight: 56)
    }

    /// The set, the day, and what it beat.
    private var setBoard: some View {
        Board("The set") {
            Text(PlateWall.tagText(plate.date)).boardTag(14).foregroundStyle(Sprint.muted)
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plate.fullText)
                        .font(.numeralBig)
                        .foregroundStyle(Sprint.gold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(plate.date.formatted(.dateTime.weekday(.wide).day().month(.wide).year()))
                        .tSub()
                }
                .padding(14)
                .accessibilityElement(children: .combine)
                comparison
            }
        }
    }

    /// The best it beat and by how much, as a two-cell grid.
    @ViewBuilder private var comparison: some View {
        BoardRule()
        if plate.before.isEmpty {
            Text(plate.line)
                .tSub()
                .fixedSize(horizontal: false, vertical: true)
                .padding(14)
        } else {
            HStack(spacing: 0) {
                StatCell(label: "Previous best", value: plate.before,
                         sub: plate.previousDate.map { PlateWall.tagText($0) }, valueSize: 24)
                Rectangle().fill(BoardPalette.rule).frame(width: 0.5)
                StatCell(label: "Beat it by", value: plate.gain.isEmpty ? "–" : plate.gain,
                         sub: plate.gainLabel.isEmpty ? nil : plate.gainLabel, valueSize: 24, tint: Sprint.gold)
            }
            .fixedSize(horizontal: false, vertical: true)
            BoardRule()
            Text(plate.line)
                .font(.footnote)
                .foregroundStyle(Sprint.faint)
                .fixedSize(horizontal: false, vertical: true)
                .padding(14)
        }
    }

    /// Share is the one action; Replay and Done are secondary.
    private var actions: some View {
        VStack(spacing: Space.g3) {
            share
            HStack(spacing: Space.g3) {
                // Under Reduce Motion the plate only fades in, so there's
                // no drop to replay.
                if !reduceMotion {
                    Button {
                        drops += 1
                    } label: {
                        Label("Replay", systemImage: "arrow.counterclockwise")
                    }
                    .buttonStyle(.sprint(.secondary, .medium))
                    .frame(maxWidth: .infinity)
                    .accessibilityHint("Drops the plate again")
                    .accessibilityIdentifier("plateReplay")
                }
                Button("Done") { dismiss() }
                    .buttonStyle(.sprint(.secondary, .medium))
                    .frame(maxWidth: .infinity)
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
                    Label("Share", systemImage: "square.and.arrow.up")
                }
            } else {
                ShareLink(item: text) { Label("Share", systemImage: "square.and.arrow.up") }
            }
        }
        .buttonStyle(.sprint(.primary, .large))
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
                // The brand mark, coral on the black card (fixed size).
                BrandWordmark(height: 14)
                Spacer()
                Text(plate.dateText).font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
            }
            Spacer(minLength: 0)
            GoldPlateView(title: plate.lift, detail: plate.setText)
                .frame(width: 260, height: 260)
            VStack(spacing: 6) {
                Text("New record")
                    .font(.subheadline.weight(.heavy)).textCase(.uppercase).tracking(1.2)
                    .foregroundStyle(Sprint.gold)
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
                        .foregroundStyle(Sprint.muted)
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
