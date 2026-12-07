import SwiftUI

/// Health › Labs (DESIGN.md, "Labs"): what's out of range as the hero
/// ("2 high." in amber) with how many sit in range at the right, the
/// markers named in the sentence, a segment per marker in the gauge's
/// place, one line of advice, then the panel as a tile, a row per marker
/// with out of range first. Tap a marker for its history. With no panel it
/// says how to add the first and what Bruut explains for lifters. Results
/// stay on this phone.
struct LabsPage: View {
    @State private var store = LabStore.shared
    @State private var marker: Mock.Marker?
    @State private var adding = false
    @State private var showsHealthRecords = false
    @State private var confirmDelete: UUID?

    var body: some View {
        let summary = LabSummary.current(store)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                BackHeader(title: "Labs", date: Day.header(HomeDemo.now)) {
                    HeaderCircle(systemName: "plus", label: "Add a panel") { adding = true }
                        .accessibilityIdentifier("addLabs")
                }
                .padding(.bottom, 8)
                if let summary {
                    hero(summary)
                    panelTile(summary)
                        .padding(.top, 18)
                    if !Motion.uiTesting {
                        ForEach(store.panels.dropFirst()) { p in
                            olderPanel(p)
                                .padding(.top, 10)
                        }
                    }
                    HStack(spacing: Space.g2) {
                        HealthFootnote(text: "Bruut explains. Your doctor interprets.")
                        Spacer(minLength: Space.g2)
                        Button { adding = true } label: { HealthPill(title: "Add a panel", icon: "plus") }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("addPanel")
                    }
                    .padding(.top, 10)
                    if let id = summary.panelID {
                        Button("Delete this panel", role: .destructive) { confirmDelete = id }
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Sprint.destructive)
                            .frame(minHeight: Space.minHit)
                    }
                } else {
                    empty
                }
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, Space.g8 * 3)
        }
        .scrollIndicators(.hidden)
        .aheadPage()
        .sheet(item: $marker) { MarkerSheet(marker: $0) }
        .sheet(isPresented: $adding) { LabImportView() }
        .alert("Apple Health records", isPresented: $showsHealthRecords) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("This needs the Health Records capability turned on for Bruut first. Until then, add a PDF or a photo.")
        }
        .confirmationDialog("Delete this panel?", isPresented: Binding(get: { confirmDelete != nil }, set: { if !$0 { confirmDelete = nil } }),
                            titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let id = confirmDelete { store.delete(id) }
                confirmDelete = nil
            }
        } message: {
            Text("Its results are removed from this phone.")
        }
        .accessibilityIdentifier("labsPage")
    }

    // MARK: Hero

    private func hero(_ s: LabSummary) -> some View {
        let ranged = s.rows.filter { $0.band != nil }
        let high = s.outOfRange.filter { $0.band?.flag == "High" }
        let low = s.outOfRange.filter { $0.band?.flag == "Low" }
        let inRange = ranged.count - s.outOfRange.count
        let head = HealthPageWords.labsHeadline(high: high.count, low: low.count)
        let sentence = HealthPageWords.labsSentence(s.outOfRange.map { Self.short($0.name) })
        return VStack(alignment: .leading, spacing: 0) {
            HealthHero(headline: HealthHeadline(text: head.text, color: head.warning ? Sprint.amber : Sprint.green),
                       sentence: HealthSentence(sentence)) {
                HealthFigure(caps: "In range", value: "\(inRange)", unit: "of \(ranged.count)")
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(head.text) \(sentence) \(inRange) of \(ranged.count) in range.")
            .accessibilityIdentifier("labsHero")
            MarkerStrip(rows: s.rows, high: high.count, low: low.count, inRange: inRange,
                        source: "\(s.dateText) · \(s.source)")
                .padding(.top, 20)
            Text(advice(s))
                .font(HealthLook.why)
                .foregroundStyle(Sprint.faint)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 16)
        }
    }

    private func advice(_ s: LabSummary) -> String {
        let ids = Set(s.outOfRange.compactMap { $0.marker?.id })
        let names = Set(s.outOfRange.map { $0.name.lowercased() })
        if ids.contains("ck") || ids.contains("cre") || names.contains("ck") || names.contains("creatinine") {
            return "Hard training and creatine both raise them. Before your next draw, skip heavy work for 48 hours and tell the lab you take creatine."
        }
        if s.outOfRange.isEmpty { return "Steady. Keep the same draw routine so the next panel compares fairly." }
        return "Bring the ones out of range up at your next checkup."
    }

    /// "Creatine kinase (CK)" says "CK"; "Creatinine" stays "Creatinine"
    /// (the sentence lowers it).
    static func short(_ name: String) -> String {
        if let open = name.firstIndex(of: "("), let close = name.firstIndex(of: ")"), open < close {
            return String(name[name.index(after: open)..<close])
        }
        return name
    }

    // MARK: The panel

    private func panelTile(_ s: LabSummary) -> some View {
        VStack(spacing: 0) {
            HealthTileHead(title: "The panel") {
                Label("Read on this phone", systemImage: "checkmark")
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 4)
            ForEach(Array(s.rows.enumerated()), id: \.element.id) { i, r in
                Group {
                    if let m = r.marker {
                        Button { marker = m } label: { row(r, divider: i < s.rows.count - 1) }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("marker-\(m.id)")
                    } else {
                        row(r, divider: i < s.rows.count - 1)
                    }
                }
            }
        }
        .padding(.bottom, 6)
        .aheadTile()
    }

    /// One marker, 40 tall: the name with an amber HIGH or LOW tag, the
    /// range bar, the value (amber out of range) and its unit in caps.
    private func row(_ r: LabSummary.Row, divider: Bool) -> some View {
        let flag = r.band?.flag
        return HStack(spacing: Space.g3) {
            HStack(spacing: 8) {
                Text(r.name)
                    .font(HealthLook.rowWord.weight(.semibold))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if let flag {
                    Text(flag.uppercased())
                        .font(HealthLook.figureUnit.weight(.heavy))
                        .tracking(0.6)
                        .foregroundStyle(Sprint.amber)
                        .padding(.horizontal, 8)
                        .frame(height: 20)
                        .background(Sprint.amber.opacity(0.16), in: .capsule)
                }
            }
            .layoutPriority(1)
            Spacer(minLength: Space.g2)
            if let band = r.band {
                RangeDotBar(scale: band.scale, range: band.ok, value: band.value, width: 54)
            } else if let detail = r.detail {
                Text(detail).font(HealthLook.change).foregroundStyle(Sprint.faint).lineLimit(1)
            }
            HealthValue(value: r.value, unit: r.unit, step: .value, color: flag == nil ? Color.white : Sprint.amber)
                .frame(minWidth: 88, alignment: .trailing)
        }
        .padding(.leading, 16)
        .padding(.trailing, 14)
        .frame(minHeight: 40)
        .overlay(alignment: .bottom) { if divider { TileRule().padding(.horizontal, 16) } }
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(r.name), \(r.value) \(r.unit)")
        .accessibilityValue(flag.map { "\($0), outside the range" } ?? (r.band == nil ? (r.detail ?? "") : "In range"))
    }

    /// An older panel: its date and rows, touch and hold to delete.
    private func olderPanel(_ panel: LabStore.Panel) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HealthTileHead(title: "\(panel.added.formatted(.dateTime.month(.abbreviated).day().year())) · \(panel.source)")
                .padding(.horizontal, 16)
                .padding(.bottom, 4)
            ForEach(Array(panel.readings.enumerated()), id: \.offset) { i, r in
                let band = LabBand.report(r.range, value: r.value)
                row(LabSummary.Row(id: "\(i)", name: r.name, value: r.value.formatted(), unit: r.unit, band: band,
                                   detail: band == nil ? (r.range.map { "Range \($0)" } ?? "No range") : nil, marker: nil),
                    divider: i < panel.readings.count - 1)
            }
        }
        .padding(.bottom, 6)
        .aheadTile()
        .contextMenu {
            Button("Delete this panel", systemImage: "trash", role: .destructive) { store.delete(panel.id) }
        }
    }

    // MARK: None yet

    /// What Bruut explains for lifters, marker by marker.
    private static let explains: [(String, String)] = [
        ("CK", "Rises for days after hard training"),
        ("Creatinine", "Creatine and muscle both raise it"),
        ("Testosterone", "Moves with sleep and body fat"),
        ("Vitamin D", "Often low by winter"),
        ("Ferritin", "Iron stores; low means tired"),
        ("HbA1c", "Three months of blood sugar"),
    ]

    private var empty: some View {
        let words = HealthPageWords.labsQuiet
        return VStack(alignment: .leading, spacing: 0) {
            HealthQuietHero(caps: words.caps, title: words.title, why: words.why) {
                Button { adding = true } label: { HealthPill(title: "Photo", icon: "camera.fill") }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("addLabsPhoto")
                Button { adding = true } label: { HealthPill(title: "PDF", icon: "doc.fill") }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("addLabsPDF")
                Button { showsHealthRecords = true } label: {
                    HealthPill(title: "Apple Health", icon: "heart.fill", iconColor: HealthLook.healthPink)
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 10)
            VStack(spacing: 0) {
                HealthTileHead(title: "What Bruut explains for lifters").padding(.bottom, 4)
                ForEach(Array(Self.explains.enumerated()), id: \.offset) { i, e in
                    HStack(spacing: 12) {
                        Text(e.0).font(HealthLook.rowWord.weight(.semibold)).foregroundStyle(Color.white)
                            .frame(width: 100, alignment: .leading)
                        Text(e.1).font(HealthLook.rowSub).foregroundStyle(Sprint.faint)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: 44)
                    .overlay(alignment: .bottom) { if i < Self.explains.count - 1 { TileRule() } }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 6)
            .aheadTile()
            .padding(.top, 22)
            HealthFootnote(text: "Bruut explains. Your doctor interprets.")
                .padding(.top, 16)
        }
        .accessibilityIdentifier("labsEmpty")
    }
}

/// A segment per marker in the gauge's place: amber out of range, green
/// in range (markers with no range to read are left out); "2 HIGH" amber,
/// "6 IN RANGE" green and the panel's date and lab under it.
struct MarkerStrip: View {
    let rows: [LabSummary.Row]
    let high: Int
    let low: Int
    let inRange: Int
    let source: String

    var body: some View {
        let ranged = rows.filter { $0.band != nil }
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                ForEach(ranged) { r in
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(r.band?.flag == nil ? Sprint.green.opacity(0.92) : Sprint.amber)
                        .frame(height: 12)
                }
            }
            HStack(spacing: 14) {
                if high > 0 { Text("\(high) high").foregroundStyle(Sprint.amber) }
                if low > 0 { Text("\(low) low").foregroundStyle(Sprint.amber) }
                Text("\(inRange) in range").foregroundStyle(Sprint.green)
                Spacer(minLength: Space.g2)
                Text(source).foregroundStyle(HealthLook.footInk)
            }
            .font(HealthLook.gaugeLabel)
            .tracking(0.76)
            .textCase(.uppercase)
            .lineLimit(1)
        }
        .accessibilityHidden(true)
        .accessibilityIdentifier("markerStrip")
    }
}
