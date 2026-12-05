import SwiftUI

/// Health › Labs (DESIGN.md, "Labs"): how many markers sit in range, the
/// ones that don't named in amber, one line of advice, then the panel as a
/// tile, a row per marker with out of range first. Tap a marker for its
/// history. Results stay on this phone.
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
                BackHeader(title: "Labs") {
                    HeaderCircle(systemName: "plus", label: "Add a panel") { adding = true }
                        .accessibilityIdentifier("addLabs")
                }
                .padding(.bottom, Space.g3)
                if let summary {
                    hero(summary)
                        .padding(.bottom, Space.g5)
                    panelTile(summary)
                        .padding(.bottom, Space.g4)
                    if !Motion.uiTesting {
                        ForEach(store.panels.dropFirst()) { p in
                            olderPanel(p)
                                .padding(.bottom, Space.g3)
                        }
                    }
                    Text("Bruut explains. Your doctor interprets.")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Sprint.muted)
                        .padding(.bottom, Space.g2)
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
            .padding(.bottom, Space.g8 * 2)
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
        let total = s.rows.filter { $0.band != nil }.count
        let inRange = total - s.outOfRange.count
        return VStack(alignment: .leading, spacing: Space.g2) {
            HStack(alignment: .lastTextBaseline, spacing: 8) {
                Text("\(inRange) of \(total)")
                    .wide(.number)
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(inRange) of \(total) markers in range")
            MathLine(text: sentence(s), size: HealthLook.sentence)
            Text(advice(s))
                .font(.footnote.weight(.medium))
                .foregroundStyle(Sprint.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// "in range. 2 high: CK and creatinine." with the out-of-range part
    /// in amber.
    private func sentence(_ s: LabSummary) -> Text {
        let high = s.outOfRange.filter { $0.band?.flag == "High" }.map { Self.short($0.name) }
        let low = s.outOfRange.filter { $0.band?.flag == "Low" }.map { Self.short($0.name) }
        guard !(high.isEmpty && low.isEmpty) else {
            return Text("in range. \(Text("All of them.").foregroundStyle(Sprint.done).fontWeight(.heavy))")
        }
        var parts: [Text] = []
        if !high.isEmpty {
            parts.append(Text("\(Text("\(high.count) high:").fontWeight(.heavy)) \(SupplementsPage.list(high)).").foregroundStyle(Sprint.amber))
        }
        if !low.isEmpty {
            parts.append(Text("\(Text("\(low.count) low:").fontWeight(.heavy)) \(SupplementsPage.list(low)).").foregroundStyle(Sprint.amber))
        }
        return parts.reduce(Text("in range.")) { Text("\($0) \($1)") }
    }

    private func advice(_ s: LabSummary) -> String {
        let ids = Set(s.outOfRange.compactMap { $0.marker?.id })
        if ids.contains("ck") || ids.contains("cre") {
            return "Skip hard training for 48 hours before your next draw, and tell the lab you take creatine. Both move CK and creatinine."
        }
        if s.outOfRange.isEmpty { return "Steady. Keep the same draw routine so the next panel compares fairly." }
        return "Bring the ones out of range up at your next checkup."
    }

    /// "Creatine kinase (CK)" says "CK"; "Creatinine" says "creatinine".
    static func short(_ name: String) -> String {
        if let open = name.firstIndex(of: "("), let close = name.firstIndex(of: ")"), open < close {
            return String(name[name.index(after: open)..<close])
        }
        guard let first = name.first, name.dropFirst().contains(where: { $0.isLowercase }) else { return name }
        return first.lowercased() + name.dropFirst()
    }

    // MARK: The panel

    private func panelTile(_ s: LabSummary) -> some View {
        VStack(spacing: 0) {
            HStack {
                Caps(text: "\(s.dateText) · \(s.source)")
                Spacer(minLength: Space.g2)
                Label("Read on this phone", systemImage: "checkmark")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Sprint.muted)
                    .lineLimit(1)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 40)
            TileRule()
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
            if Motion.uiTesting || store.panels.count <= 1 {
                TileRule()
                HStack(spacing: Space.g2) {
                    Button { adding = true } label: { GreyPill(title: "Add a panel", icon: "plus") }
                        .buttonStyle(.plain)
                    Button { showsHealthRecords = true } label: { GreyPill(title: "From Apple Health", icon: "heart.fill") }
                        .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .aheadTile(radius: 22)
    }

    /// One marker, 37 tall at least: the name with an amber HIGH or LOW
    /// tag, the range bar, the value (amber out of range) and its unit.
    private func row(_ r: LabSummary.Row, divider: Bool) -> some View {
        let flag = r.band?.flag
        return HStack(spacing: Space.g3) {
            HStack(spacing: 6) {
                Text(r.name)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if let flag {
                    Text(flag.uppercased())
                        .font(.caption2.weight(.heavy))
                        .tracking(0.4)
                        .foregroundStyle(Sprint.amber)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Sprint.amber.opacity(0.16), in: .rect(cornerRadius: 5, style: .continuous))
                }
            }
            .layoutPriority(1)
            Spacer(minLength: Space.g2)
            if let band = r.band {
                RangeDotBar(scale: band.scale, range: band.ok, value: band.value, width: 50)
            } else if let detail = r.detail {
                Text(detail).font(.caption2.weight(.medium)).foregroundStyle(Sprint.faint).lineLimit(1)
            }
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(r.value).wide(.value).foregroundStyle(flag == nil ? Color.white : Sprint.amber)
                Text(r.unit).font(.caption2.weight(.semibold)).foregroundStyle(Sprint.muted)
            }
            .lineLimit(1)
            .fixedSize()
            .frame(minWidth: 78, alignment: .trailing)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 40)
        .overlay(alignment: .bottom) { if divider { TileRule().padding(.leading, 16) } }
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(r.name), \(r.value) \(r.unit)")
        .accessibilityValue(flag.map { "\($0), outside the range" } ?? (r.band == nil ? (r.detail ?? "") : "In range"))
    }

    /// An older panel: its date and rows, touch and hold to delete.
    private func olderPanel(_ panel: LabStore.Panel) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Caps(text: "\(panel.added.formatted(.dateTime.month(.abbreviated).day().year())) · \(panel.source)")
                .padding(.horizontal, 16)
                .frame(minHeight: 40)
            TileRule()
            ForEach(Array(panel.readings.enumerated()), id: \.offset) { i, r in
                let band = LabBand.report(r.range, value: r.value)
                row(LabSummary.Row(id: "\(i)", name: r.name, value: r.value.formatted(), unit: r.unit, band: band,
                                   detail: band == nil ? (r.range.map { "Range \($0)" } ?? "No range") : nil, marker: nil),
                    divider: i < panel.readings.count - 1)
            }
        }
        .aheadTile(radius: 22)
        .contextMenu {
            Button("Delete this panel", systemImage: "trash", role: .destructive) { store.delete(panel.id) }
        }
    }

    // MARK: Empty

    private var empty: some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            Text("No lab results yet").wide(.screen).foregroundStyle(Sprint.muted)
                .lineLimit(1).minimumScaleFactor(0.6)
            Text("Add a PDF or a photo of a report. You check every value before it's saved, and results stay on this phone. Bruut shows what the report says. Your doctor interprets.")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.white.opacity(0.86))
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: Space.g2) {
                Button { adding = true } label: { GreyPill(title: "Add a panel", icon: "plus") }
                    .buttonStyle(.plain)
                Button { showsHealthRecords = true } label: { GreyPill(title: "From Apple Health", icon: "heart.fill") }
                    .buttonStyle(.plain)
            }
        }
        .accessibilityIdentifier("labsEmpty")
    }
}
