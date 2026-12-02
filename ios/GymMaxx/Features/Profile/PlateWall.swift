import SwiftUI

// The Plate Wall: every record you've set, as an engraved gold plate hung
// on a bar, one bar a lift, the newest plate first. Flick along a bar and
// the plates swing a little on their pegs and click into place, with a
// selection tick each time one settles. Tap a plate for the set, what it
// beat and a share card. Plates come only from saved sets (PlateWallModel).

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
        VStack(spacing: 0) {
            header
                .padding(.horizontal, Space.gutter)
                .padding(.top, Space.g2)
                .padding(.bottom, Space.g3)
            if racks.isEmpty {
                ScrollView {
                    BarePeg()
                        .padding(.top, Space.g8)
                        .sprintScreen()
                }
                .scrollBounceBehavior(.basedOnSize)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: Space.g6) {
                        Text(summary)
                            .tSub()
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, Space.gutter)
                        ForEach(racks) { rack in
                            PlateRackRow(rack: rack, zoom: zoom) { selected = $0 }
                        }
                    }
                    .padding(.bottom, Space.g8)
                }
                .scrollIndicators(.hidden)
            }
        }
        .bruutBackground()
        .toolbarVisibility(.hidden, for: .navigationBar)
        .sheet(item: $selected) { plate in
            PlateDetailSheet(plate: plate)
                .zoomDestination(plate.id, in: zoom)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("plateWallView")
    }

    private var header: some View {
        HStack(spacing: Space.g3) {
            IconButton(systemName: "chevron.left", label: "Back") { dismiss() }
                .accessibilityIdentifier("plateWallBack")
            VStack(alignment: .leading, spacing: 0) {
                Text("Plate Wall")
                    .font(.display(28, .black))
                    .textCase(.uppercase)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(plates.isEmpty ? "No records yet" : countLabel(plates.count, "record"))
                    .tCap()
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
        }
    }

    /// "14 plates on 5 bars. Newest: Bench Press 230 × 5, 14 Nov 2026."
    private var summary: String {
        var s = "\(countLabel(plates.count, "plate")) on \(countLabel(racks.count, "bar"))."
        if let newest = plates.first { s += " Newest: \(newest.lift) \(newest.setText), \(newest.dateText)." }
        return s
    }
}

// MARK: - One bar

/// One lift's plates hung on a bar. Swipe along it: the plates snap into
/// place one at a time with a selection tick, swinging a little on their
/// pegs as they pass (still under Reduce Motion).
private struct PlateRackRow: View {
    let rack: PlateRack
    let zoom: Namespace.ID
    let open: (RecordPlate) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var focus: String?

    private static let side: CGFloat = 150

    var body: some View {
        let still = reduceMotion || Motion.uiTesting
        // Read once here: the transition runs off the main actor.
        let swing: Double = still ? 0 : 9
        let shrink: CGFloat = still ? 1 : 0.93
        VStack(alignment: .leading, spacing: Space.g2) {
            HStack(alignment: .firstTextBaseline, spacing: Space.g2) {
                Text(rack.lift)
                    .font(.display(22, .heavy))
                    .textCase(.uppercase)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: Space.g2)
                Text(countLabel(rack.plates.count, "plate")).tSub()
            }
            .padding(.horizontal, Space.gutter)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            ZStack(alignment: .top) {
                PlateRod()
                    .padding(.top, 5)
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: Space.g5) {
                        ForEach(rack.plates) { plate in
                            Button { open(plate) } label: {
                                HungPlate(plate: plate, side: Self.side, zoom: zoom)
                            }
                            .pressFeel()
                            .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                                content
                                    .rotationEffect(.degrees(phase.value * -swing), anchor: .top)
                                    .scaleEffect(phase.isIdentity ? 1 : shrink, anchor: .top)
                            }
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
                .contentMargins(.horizontal, Space.gutter, for: .scrollContent)
            }
        }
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
}

/// A plate on its peg, with its date on a tag under it.
private struct HungPlate: View {
    let plate: RecordPlate
    let side: CGFloat
    /// The record sheet zooms out of the plate itself.
    var zoom: Namespace.ID? = nil

    var body: some View {
        VStack(spacing: 0) {
            PlatePeg()
                .frame(width: 8, height: 22)
            GoldPlateView(title: plate.lift, detail: plate.setText)
                .frame(width: side, height: side)
                .zoomSource(plate.id, in: zoom, cornerRadius: side / 2)
                // The peg runs behind the rim, so the plate hangs on it.
                .padding(.top, -8)
            Text(plate.dateText)
                .font(.caption.weight(.bold))
                .textCase(.uppercase)
                .tracking(0.6)
                .monospacedDigit()
                .foregroundStyle(Sprint.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.top, Space.g1)
        }
        .frame(width: side)
        .frame(minHeight: 44)
        .contentShape(.rect)
    }
}

/// The steel bar the pegs stand on: flat, with one thin lit edge.
private struct PlateRod: View {
    var body: some View {
        Capsule()
            .fill(Color(white: 0.22))
            .frame(height: 9)
            .overlay(alignment: .top) {
                Capsule().fill(Color.white.opacity(0.14)).frame(height: 1).padding(.horizontal, 6)
            }
            .accessibilityHidden(true)
    }
}

/// One peg: a short steel post with a cap.
private struct PlatePeg: View {
    var body: some View {
        VStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(Color(white: 0.46))
                .frame(width: 12, height: 5)
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(Color(white: 0.34))
                .frame(maxWidth: 8, maxHeight: .infinity)
        }
        .accessibilityHidden(true)
    }
}

/// No records yet: a bare peg on an empty bar, and what will hang there.
private struct BarePeg: View {
    var body: some View {
        VStack(spacing: Space.g5) {
            ZStack(alignment: .top) {
                PlateRod()
                    .frame(width: 220)
                    .padding(.top, 5)
                PlatePeg()
                    .frame(width: 8, height: 64)
            }
            .frame(height: 64)
            VStack(spacing: Space.g2) {
                Text("Your first record lands here")
                    .font(.display(26, .heavy))
                    .textCase(.uppercase)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Beat a best from an earlier workout and its gold plate hangs on this peg, engraved with the set and the day.")
                    .tSub()
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
        }
        .frame(maxWidth: .infinity)
        .accessibilityIdentifier("plateWallEmpty")
    }
}

// MARK: - One plate

/// A plate up close: it drops onto the sheet again, then the set, the day,
/// the best it beat and by how much. Replay drops it again; Share sends a
/// story-size card.
struct PlateDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let plate: RecordPlate

    @State private var drops = 0
    @State private var landed = Motion.uiTesting
    @State private var card: Image?

    var body: some View {
        ScrollView {
            VStack(spacing: Space.g4) {
                HStack {
                    Text(plate.lift).tCap()
                    Spacer(minLength: Space.g2)
                    Text(plate.dateText).tCap()
                }
                .padding(.top, Space.g4)

                PlateDrop(falls: !reduceMotion && !Motion.uiTesting, delay: .milliseconds(drops == 0 ? 300 : 60),
                          rebound: 10, onImpact: impact) {
                    GoldPlateView(title: plate.lift, detail: plate.setText)
                }
                .frame(width: 220, height: 220)
                .id(drops)
                .accessibilityHidden(true)

                VStack(spacing: Space.g2) {
                    Text(plate.kindTitle)
                        .font(.subheadline.weight(.heavy)).textCase(.uppercase).tracking(1.2)
                        .foregroundStyle(Sprint.gold)
                    Text(plate.fullText)
                        .font(.numeral(34))
                        .lineLimit(1).minimumScaleFactor(0.6)
                    Text(plate.date.formatted(.dateTime.weekday(.wide).day().month(.wide).year()))
                        .tSub()
                }
                .multilineTextAlignment(.center)
                .opacity(landed ? 1 : 0)
                .accessibilityElement(children: .combine)

                comparison
                    .opacity(landed ? 1 : 0)

                HStack(spacing: Space.g3) {
                    // Under Reduce Motion the plate only fades in, so
                    // there's no drop to replay.
                    if !reduceMotion {
                        Button {
                            drops += 1
                        } label: {
                            Label("Replay", systemImage: "arrow.counterclockwise")
                        }
                        .buttonStyle(.sprint(.secondary, .medium))
                        .accessibilityHint("Drops the plate again")
                        .accessibilityIdentifier("plateReplay")
                    }
                    share
                }
                Button("Done") { dismiss() }
                    .buttonStyle(.sprint())
                    .accessibilityIdentifier("plateDone")
                    .padding(.bottom, Space.g4)
            }
            .padding(.horizontal, Space.g5)
        }
        .scrollBounceBehavior(.basedOnSize)
        .bruutBackground()
        .presentationDragIndicator(.visible)
        .task { render() }
        .accessibilityIdentifier("plateDetail")
    }

    /// The best it beat and by how much, side by side.
    @ViewBuilder private var comparison: some View {
        if plate.before.isEmpty {
            Text(plate.line)
                .tSub()
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            VStack(alignment: .leading, spacing: Space.g3) {
                HStack(alignment: .top, spacing: Space.g3) {
                    fact("Previous best", plate.before,
                         plate.previousDate.map { PlateWall.tagText($0) } ?? "")
                    fact("Beat it by", plate.gain.isEmpty ? "–" : plate.gain, plate.gainLabel, gold: true)
                }
                Text(plate.line)
                    .font(.footnote)
                    .foregroundStyle(Sprint.faint)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .card()
        }
    }

    private func fact(_ label: String, _ value: String, _ detail: String, gold: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).tCap()
            Text(value)
                .font(.numeral(26))
                .foregroundStyle(gold ? Sprint.gold : Color.white)
                .lineLimit(1).minimumScaleFactor(0.6)
            if !detail.isEmpty {
                Text(detail).tSub().lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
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
        .buttonStyle(.sprint(.secondary, .medium))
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
                Text("BRUUT").font(YearShareCard.face(18)).foregroundStyle(Color.white)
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

// MARK: - Profile's entry

/// Profile's way in: how many plates, the newest one, or the bare peg.
struct PlateWallCard: View {
    let plates: [RecordPlate]

    var body: some View {
        HStack(spacing: Space.g4) {
            Group {
                if plates.isEmpty {
                    ZStack(alignment: .top) {
                        PlateRod().frame(width: 44).padding(.top, 4)
                        PlatePeg().frame(width: 8, height: 34)
                    }
                    .frame(height: 44, alignment: .top)
                } else {
                    GoldPlateView(compact: true)
                }
            }
            .frame(width: 56, height: 56)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Caps(text: "Plate Wall")
                Text(plates.isEmpty ? "No plates yet" : countLabel(plates.count, "plate"))
                    .font(.display(24, .heavy))
                    .textCase(.uppercase)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(detail)
                    .tSub()
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.bold))
                .foregroundStyle(Sprint.faint)
                .accessibilityHidden(true)
        }
        .card()
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens your records as gold plates")
    }

    private var detail: String {
        guard let newest = plates.first else { return "Your first record lands here." }
        return "Newest: \(newest.lift) \(newest.setText) · \(newest.dateText)"
    }
}
