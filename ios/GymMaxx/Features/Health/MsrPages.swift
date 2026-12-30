import SwiftUI

// Measurements: the card on Health, the page with a tile per part, and a
// part's own history. MsrLogPage.swift logs them, MsrPhotos.swift keeps
// the photos.

// MARK: - Health's card

/// The part that moved most the last time you measured: where it is on the
/// figure, the number and its change. Measure opens the logger.
struct MsrHealthCard: View {
    let m: BruutMetrics
    let open: () -> Void
    let measure: () -> Void
    @State private var store = BodyStore.shared
    @Environment(\.dynamicTypeSize) private var type

    /// What Measure takes under the words: its text's line and the chip round
    /// it, never less than a touch target, and a gap above.
    nonisolated static func keyRoom(_ text: CGFloat) -> CGFloat { max(44, text * 1.2 + 20) + 10 }

    var body: some View {
        let fact = MsrFacts.newest(store)
        // Nothing yet: Measure stands in the middle of the card, as Log
        // weight does in its own.
        let level = fact == nil && !type.isAccessibilitySize
        // At the accessibility sizes Measure goes under the words: beside
        // them it would lie over the part's name.
        let under = type.isAccessibilitySize
        Button(action: open) {
            PrgCard(m: m) {
                HStack(spacing: m.pad) {
                    MsrFigure(site: fact?.site)
                        .frame(width: m.small ? 38 : 42, height: m.small ? 72 : 80)
                    if let fact {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(fact.title)
                                .font(BruutFont.text(15, .semibold, type))
                                .foregroundStyle(BruutColor.text)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            PrgNumberRow(value: fact.figure, unit: fact.figureUnit, size: m.tileNumber) {
                                if !type.isAccessibilitySize {
                                    MsrSpark(part: fact.site.part, points: MsrFacts.line(fact.site.part, store))
                                        .frame(width: m.small ? 72 : 84, height: 28)
                                }
                            }
                            PrgCaption(fact.changeText(store.calendar))
                        }
                    } else {
                        Text("Nothing measured yet")
                            .font(BruutFont.text(15, .semibold, type))
                            .foregroundStyle(BruutColor.grey1)
                            .padding(.trailing, level ? 92 : 0)
                        Spacer(minLength: 0)
                    }
                }
                .padding(.top, level ? 2 : 14)
                .padding(.bottom, under ? Self.keyRoom(HomeType.size(13, type)) : 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(BruutPressStyle(scale: 0.98))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Measurements")
        .accessibilityValue(fact.map { "\($0.title), \($0.spoken(store.calendar))" } ?? "Nothing measured yet")
        .accessibilityHint("Opens measurements")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("healthMeasurements")
        .overlay(alignment: level ? .trailing : under ? .bottomLeading : .topTrailing) {
            Button("Measure") {
                Feel.selection()
                measure()
            }
            .buttonStyle(.bruutChip)
            .padding(.top, level || under ? 0 : m.pad - 2)
            .padding(.bottom, under ? m.pad : 0)
            .padding(.horizontal, m.pad)
            .accessibilityIdentifier("healthMeasure")
        }
    }
}

// MARK: - The page

/// Measure, your photos, and every part as a tile that opens its history.
struct MsrPage: View {
    @State private var store = BodyStore.shared
    @State private var photos = BodyPhotoStore.shared
    @State private var m = BruutMetrics.phone
    @Environment(\.dynamicTypeSize) private var type

    private var lastDate: Date? {
        store.siteReadings.values.compactMap { list in list.last { $0.isLogged }?.date }.max()
    }

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: m.gap, alignment: .top), count: type.isAccessibilitySize ? 1 : 2)
        PrgPage(title: "Measurements", identifier: "measurementsPage") {
            PrgTitleBlock(label: lastDate.map { MsrWords.lastMeasured($0, calendar: store.calendar) } ?? "",
                          title: "Measurements", m: m)
                .padding(.horizontal, m.gutter)
            NavigationLink { MsrLogPage() } label: {
                HStack(spacing: 8) {
                    PrgGlyphView(glyph: .plus, size: HomeType.size(18, type), color: BruutColor.text)
                    Text("Measure")
                }
            }
            // Build 29: no white buttons; Measure is a secondary.
            .buttonStyle(BruutSecondaryStyle(height: BruutButton.secondaryHeight))
            .accessibilityIdentifier("measureAll")
            .padding(.horizontal, m.gutter)
            .padding(.top, m.small ? 14 : 18)
            if !photos.days.isEmpty {
                MsrPhotoStrip(m: m)
                    .padding(.top, m.small ? 14 : 18)
            }
            LazyVGrid(columns: columns, spacing: m.gap) {
                ForEach(MsrWords.order) { part in
                    MsrTile(part: part, store: store, m: m)
                }
            }
            .padding(.horizontal, m.gutter)
            .padding(.top, m.small ? 14 : 18)
        }
        .prgMetrics($m)
        .task { await store.refreshIfNeeded() }
    }
}

/// Where a tile goes, settled when it opens: the first measurement saved
/// there doesn't swap the page under you.
private struct MsrTileDestination: View {
    let part: BodyPart
    @State private var logs: Bool

    init(part: BodyPart, logs: Bool) {
        self.part = part
        _logs = State(initialValue: logs)
    }

    var body: some View {
        if logs { MsrLogPage(start: part.sites[0]) } else { MsrPartPage(part: part) }
    }
}

/// One part: its name, the latest number (left and right for a pair), how
/// far it moved and its line; the figure until it has been measured.
struct MsrTile: View {
    let part: BodyPart
    let store: BodyStore
    let m: BruutMetrics
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let facts = part.sites.compactMap { MsrFacts.fact($0, store) }
        NavigationLink { MsrTileDestination(part: part, logs: facts.isEmpty) } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    BruutEyebrow(text: MsrWords.title(part))
                    Spacer(minLength: 2)
                    if !facts.isEmpty { BruutEndChevron(size: 9) }
                }
                .frame(minHeight: 16)
                if facts.isEmpty {
                    HStack(alignment: .center, spacing: 8) {
                        Text("Add")
                            .font(BruutFont.text(15, .semibold, type))
                            .foregroundStyle(BruutColor.grey1)
                        Spacer(minLength: 4)
                        MsrFigure(part: part)
                            .frame(width: 36, height: 69)
                    }
                    .padding(.top, 6)
                } else {
                    numbers(facts)
                        .frame(minHeight: 28, alignment: .leading)
                        .padding(.top, 6)
                    PrgCaption(caption(facts))
                        .padding(.top, 1)
                    MsrSpark(part: part, points: MsrFacts.line(part, store))
                        .frame(height: 24)
                        .padding(.top, 10)
                }
            }
            .padding(.top, m.pad - 2)
            .padding([.horizontal, .bottom], m.pad)
            .frame(maxWidth: .infinity, minHeight: m.small ? 128 : 130, alignment: .topLeading)
            .bruutSurface()
            .contentShape(.rect)
        }
        .buttonStyle(PrgRowButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(MsrWords.title(part))
        .accessibilityValue(spoken(facts))
        .accessibilityHint(facts.isEmpty ? "Logs it" : "Opens its history")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("bodyPart-\(part.rawValue)")
    }

    @ViewBuilder private func numbers(_ facts: [MsrFact]) -> some View {
        if part.isPair {
            // Side by side they fill the tile at the usual size: any larger
            // and the right one goes under the left.
            let layout = type > .large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: m.small ? 8 : 10))
            layout {
                ForEach(facts, id: \.site) { f in
                    BruutNumber(value: f.number, unit: f.site.side == .left ? "L" : "R", size: m.small ? 15 : 17, unitSize: 11)
                }
            }
        } else if let f = facts.first {
            BruutNumber(value: f.figure, unit: f.figureUnit, size: m.tileNumber, unitSize: 13)
        }
    }

    /// "−0.4 since Nov 29"; a pair says each side's change.
    private func caption(_ facts: [MsrFact]) -> String {
        let moved = facts.filter { $0.change != nil }
        if facts.count == 2, moved.count == 2 {
            return moved.map { BodyFormat.signed($0.change ?? 0) }.joined(separator: " · ")
        }
        return (moved.first ?? facts.first)?.changeText(store.calendar) ?? ""
    }

    private func spoken(_ facts: [MsrFact]) -> String {
        guard !facts.isEmpty else { return "Not measured yet" }
        return facts.map { f in
            (part.isPair ? (f.site.side == .left ? "Left " : "Right ") : "") + f.spoken(store.calendar)
        }.joined(separator: ". ")
    }
}

// MARK: - A part's history

/// One part over time: the latest number and its change, the chart, and
/// every entry. Tap one you logged to edit or delete it.
struct MsrPartPage: View {
    let part: BodyPart
    @State private var store = BodyStore.shared
    @State private var site: BodySite
    @State private var editing: EditTarget?
    @State private var viewing: BodyReading?
    @State private var failedDelete: BodyDeleteAttempt?
    @State private var m = BruutMetrics.phone
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct EditTarget: Identifiable { let id: UUID }

    init(part: BodyPart) {
        self.part = part
        let first = part.sites.first { BodyStore.shared.latest($0) != nil } ?? part.sites[0]
        _site = State(initialValue: first)
    }

    var body: some View {
        let readings = store.readings(for: site)
        let units = store.units
        PrgPage(title: MsrWords.title(part), identifier: "measurePart-\(part.rawValue)") {
            PrgTitleBlock(label: "", title: MsrWords.title(part), m: m)
                .padding(.horizontal, m.gutter)
            if part.isPair {
                MiniTrack(options: part.sites, selected: site, title: { $0.side == .left ? "Left" : "Right" },
                          identifier: { "measureSide-\($0.rawValue)" }, label: "Side") { side in
                    withAnimation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion)) { site = side }
                }
                    .padding(.horizontal, m.gutter)
                    .padding(.top, 8)
            }
            latest(units)
                .padding(.horizontal, m.gutter)
                .padding(.top, m.small ? 10 : 14)
            NavigationLink { MsrLogPage(start: site) } label: {
                HStack(spacing: 8) {
                    PrgGlyphView(glyph: .plus, size: HomeType.size(18, type), color: BruutColor.text)
                    Text("Measure")
                }
            }
            // The same key as on the page before.
            .buttonStyle(BruutSecondaryStyle(height: BruutButton.secondaryHeight))
            .accessibilityIdentifier("partMeasure")
            .padding(.horizontal, m.gutter)
            .padding(.top, 14)
            if readings.count > 1 {
                PrgCard(m: m) {
                    BodyValueChart(readings: readings, site: site, units: units)
                        .frame(height: m.small ? 160 : 190)
                        .id(site)
                }
                .padding(.horizontal, m.gutter)
                .padding(.top, 16)
            }
            if !readings.isEmpty {
                entries(readings, units)
                    .padding(.horizontal, m.gutter)
                    .padding(.top, readings.count > 1 ? m.gap : 16)
            }
        }
        .prgMetrics($m)
        .bodyUndo(store)
        .safeAreaInset(edge: .bottom) {
            if failedDelete != nil {
                BodyDeleteRetry(attempt: $failedDelete, currentUnits: store.units,
                                remove: { store.deleteMeasurement($0.id, screenUnits: $0.units) })
                    .clearsNav(else: 0)
            }
        }
        .sheet(item: $editing) { target in MeasurementEditSheet(store: store, id: target.id) }
        .sheet(item: $viewing) { r in HealthReadingSheet(reading: r, units: store.units, isWeight: false, site: site) }
    }

    private func latest(_ units: BodyUnits) -> some View {
        let fact = MsrFacts.fact(site, store)
        return HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                BruutNumber(value: fact?.figure ?? "–", unit: MsrWords.unitApart(units.symbol(for: site)), size: m.small ? 34 : 40,
                            color: fact == nil ? BruutColor.grey2 : BruutColor.text, unitSize: 15)
                    .contentTransition(.numericText())
                PrgCaption(fact?.changeText(store.calendar) ?? "Not measured yet")
                PrgNote(text: MsrWords.tip(part))
                    .padding(.top, 2)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(MsrWords.title(site)), latest")
            .accessibilityValue(fact?.spoken(store.calendar) ?? "Not measured yet")
            .accessibilityIdentifier("partLatest")
            Spacer(minLength: 0)
            if !type.isAccessibilitySize {
                MsrFigure(site: site)
                    .frame(width: m.small ? 47 : 52, height: m.small ? 90 : 100)
            }
        }
    }

    private func entries(_ readings: [BodyReading], _ units: BodyUnits) -> some View {
        let rows = Array(readings.reversed())
        return PrgCard(m: m, bottom: 4) {
            PrgCardLabel(label: "History", note: "\(rows.count)")
            LazyVStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { i, r in
                    row(r, units, last: i == rows.count - 1)
                        .accessibilityIdentifier("partEntry-\(i)")
                        .contextMenu {
                            if let id = r.entryID {
                                Button("Edit", systemImage: "pencil") { editing = EditTarget(id: id) }
                                    .accessibilityIdentifier("partEntryEdit")
                                Button("Delete", systemImage: "trash", role: .destructive) { delete(id, units) }
                                    .accessibilityIdentifier("partEntryDelete")
                            }
                        }
                        // Only on one you logged: Bruut can't delete another app's.
                        .accessibilityActions {
                            if let id = r.entryID { Button("Delete") { delete(id, units) } }
                        }
                }
            }
            .padding(.top, 4)
        }
    }

    private func row(_ r: BodyReading, _ units: BodyUnits, last: Bool) -> some View {
        Button {
            if let id = r.entryID { editing = EditTarget(id: id) } else { viewing = r }
        } label: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(BodyDates.short(r.date, calendar: store.calendar))
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                    if !r.isLogged {
                        Text(r.sourceName)
                            .font(BruutFont.text(13, .medium, type))
                            .foregroundStyle(BruutColor.grey2)
                    }
                }
                .lineLimit(1)
                Spacer(minLength: 8)
                BruutNumber(value: MsrWords.figure(BodyFormat.one(units.shown(r.value, site: site)), units.symbol(for: site)),
                            unit: MsrWords.unitApart(units.symbol(for: site)),
                            size: m.small ? 16 : 17, unitSize: 11)
                BruutEndChevron(size: 9)
            }
            .padding(.vertical, 8)
            .frame(minHeight: 48)
            .contentShape(.rect)
            .overlay(alignment: .bottom) {
                if !last { BruutColor.hair.frame(height: 1) }
            }
        }
        .buttonStyle(PrgRowButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(BodyDates.spoken(r.date))
        .accessibilityValue("\(BodyFormat.one(units.shown(r.value, site: site))) \(MsrWords.spokenUnit(site, units))")
        .accessibilityHint(r.isLogged ? "Edit or delete" : "Shows where it came from")
        .accessibilityAddTraits(.isButton)
    }

    private func delete(_ id: UUID, _ units: BodyUnits) {
        failedDelete = store.deleteMeasurement(id, screenUnits: units) ? nil : BodyDeleteAttempt(id: id, units: units)
    }
}
