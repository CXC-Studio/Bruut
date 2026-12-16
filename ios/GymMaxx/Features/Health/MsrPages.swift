import SwiftUI

// Measurements: the card on Health, the page with a tile per part, the
// page that logs them one after the other, and a part's own history.

// MARK: - Health's card

/// The part that moved most the last time you measured: where it is on the
/// figure, the number and its change. Measure opens the logger.
struct MsrHealthCard: View {
    let m: BruutMetrics
    let open: () -> Void
    let measure: () -> Void
    @State private var store = BodyStore.shared
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let fact = MsrFacts.newest(store)
        Button(action: open) {
            PrgCard(m: m) {
                PrgCardLabel(label: "Measurements")
                    .padding(.trailing, 96)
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
                            PrgNumberRow(value: fact.number, unit: fact.symbol, size: m.tileNumber) {
                                if !type.isAccessibilitySize {
                                    PrgSpark(points: MsrFacts.line(fact.site.part, store))
                                        .frame(width: m.small ? 72 : 84, height: 28)
                                }
                            }
                            PrgCaption(fact.changeText(store.calendar))
                        }
                    } else {
                        Text("Nothing measured yet")
                            .font(BruutFont.text(15, .semibold, type))
                            .foregroundStyle(BruutColor.grey1)
                        Spacer(minLength: 0)
                    }
                }
                .padding(.top, 14)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Measurements")
        .accessibilityValue(fact.map { "\($0.title), \($0.spoken(store.calendar))" } ?? "Nothing measured yet")
        .accessibilityHint("Opens measurements")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("healthMeasurements")
        .overlay(alignment: .topTrailing) {
            Button("Measure") {
                Feel.play(.tick)
                measure()
            }
            .buttonStyle(BruutPillStyle(ink: BruutColor.text, fill: BruutColor.raised, outline: BruutColor.rim3))
            .padding(.top, 6)
            .padding(.trailing, 6)
            .accessibilityIdentifier("healthMeasure")
        }
    }
}

// MARK: - The page

/// Every part as a tile: tap one to log it, its corner key for its history.
struct MsrPage: View {
    @State private var store = BodyStore.shared
    @State private var m = BruutMetrics.phone
    @Environment(\.dynamicTypeSize) private var type

    private var lastDate: Date? {
        store.siteReadings.values.compactMap { $0.last?.date }.max()
    }

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: m.gap, alignment: .top), count: type.isAccessibilitySize ? 1 : 2)
        PrgPage(title: "Measurements", identifier: "measurementsPage") {
            PrgTitleBlock(label: lastDate.map { "Last measured \(BodyDates.relative($0, calendar: store.calendar))" } ?? "",
                          title: "Measurements", m: m)
                .padding(.horizontal, m.gutter)
            NavigationLink { MsrLogPage() } label: {
                HStack(spacing: 8) {
                    PrgGlyphView(glyph: .plus, size: 13, color: BruutColor.ink)
                    Text("Measure")
                }
            }
            .buttonStyle(BruutKeyStyle(height: m.key, ink: BruutColor.ink, fill: BruutColor.text))
            .accessibilityIdentifier("measureAll")
            .padding(.horizontal, m.gutter)
            .padding(.top, m.small ? 14 : 18)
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

/// One part: its name, the latest number (left and right for a pair), how
/// far it moved and its line; the figure until it has been measured.
struct MsrTile: View {
    let part: BodyPart
    let store: BodyStore
    let m: BruutMetrics
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let facts = part.sites.compactMap { MsrFacts.fact($0, store) }
        NavigationLink { MsrLogPage(start: part.sites[0]) } label: {
            VStack(alignment: .leading, spacing: 0) {
                BruutEyebrow(text: MsrWords.title(part))
                    .frame(minHeight: 16)
                    .padding(.trailing, facts.isEmpty ? 0 : 30)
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
                    PrgSpark(points: MsrFacts.line(part, store))
                        .frame(height: 24)
                        .padding(.top, 10)
                }
            }
            .padding(.top, m.pad - 2)
            .padding([.horizontal, .bottom], m.pad)
            .frame(maxWidth: .infinity, minHeight: m.small ? 119 : 121, alignment: .topLeading)
            .bruutSurface()
            .contentShape(.rect)
        }
        .buttonStyle(PrgRowButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(MsrWords.title(part))
        .accessibilityValue(spoken(facts))
        .accessibilityHint("Logs it")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("bodyPart-\(part.rawValue)")
        .overlay(alignment: .topTrailing) {
            if !facts.isEmpty {
                NavigationLink { MsrPartPage(part: part) } label: {
                    Image(systemName: "chart.line.uptrend.xyaxis")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(BruutColor.grey1)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(BruutColor.raised))
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(PrgRowButtonStyle())
                .accessibilityLabel("\(MsrWords.title(part)) history")
                .accessibilityIdentifier("partHistory-\(part.rawValue)")
            }
        }
    }

    @ViewBuilder private func numbers(_ facts: [MsrFact]) -> some View {
        if part.isPair {
            HStack(alignment: .firstTextBaseline, spacing: m.small ? 8 : 10) {
                ForEach(facts, id: \.site) { f in
                    BruutNumber(value: f.number, unit: f.site.side == .left ? "L" : "R", size: m.small ? 15 : 17, unitSize: 11)
                }
            }
        } else if let f = facts.first {
            BruutNumber(value: f.number, unit: f.symbol, size: m.tileNumber, unitSize: 13)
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

// MARK: - Logging

/// Log measurements one after the other without leaving the page: the part
/// on the figure, the number it opened on, and the pad. Save & next goes
/// to the next part; the chips go to any, with a green tick once saved.
struct MsrLogPage: View {
    private let store: BodyStore
    @State private var site: BodySite
    @State private var draft: BodyDraft
    @State private var units: BodyUnits
    /// What this visit saved, so saving a part again corrects it.
    @State private var saved: [BodySite: UUID] = [:]
    @State private var failedSave = false
    @State private var m = BruutMetrics.phone
    @Environment(\.dismiss) private var dismiss
    @Environment(\.navRoom) private var navRoom
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(start: BodySite? = nil) {
        let store = BodyStore.shared
        self.store = store
        let first = start ?? MsrWords.sites[0]
        let units = store.units
        _units = State(initialValue: units)
        _site = State(initialValue: first)
        _draft = State(initialValue: Self.opening(first, store, units))
    }

    /// The pad opens on the last number for the part.
    private static func opening(_ site: BodySite, _ store: BodyStore, _ units: BodyUnits) -> BodyDraft {
        BodyDraft(store.latest(site).map { units.shown($0.value, site: site) })
    }

    private var stored: Double? {
        guard let v = draft.value else { return nil }
        let s = units.stored(v, site: site)
        return BodyLimits.isValid(s, site: site) ? s : nil
    }

    private var next: BodySite? {
        guard let i = MsrWords.sites.firstIndex(of: site), i + 1 < MsrWords.sites.count else { return nil }
        return MsrWords.sites[i + 1]
    }

    var body: some View {
        PrgPage(title: MsrWords.title(site), identifier: "measureLogPage", action: {
            NavigationLink { MsrPartPage(part: site.part) } label: {
                Text("History")
                    .font(BruutFont.text(15, .semibold, type))
                    .foregroundStyle(BruutColor.text)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(PrgRowButtonStyle())
            .accessibilityIdentifier("measureHistory")
        }, content: {
            chips
            hero
                .padding(.horizontal, m.gutter)
                .padding(.top, m.small ? 8 : 16)
        })
        // The docked pad leaves the nav's room itself.
        .environment(\.navRoom, 0)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            dock.environment(\.navRoom, navRoom)
        }
        .prgMetrics($m)
        .onAppear { Feel.prepareLogger() }
    }

    // MARK: Parts

    private var chips: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(MsrWords.sites) { s in
                        chip(s).id(s)
                    }
                }
                .padding(.horizontal, m.gutter)
            }
            .scrollIndicators(.hidden)
            .onAppear { proxy.scrollTo(site, anchor: .center) }
            .onChange(of: site) { _, now in
                withAnimation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion)) {
                    proxy.scrollTo(now, anchor: .center)
                }
            }
        }
    }

    private func chip(_ s: BodySite) -> some View {
        let on = s == site
        let done = saved[s] != nil
        return Button {
            guard !on else { return }
            Feel.play(.tick)
            go(to: s)
        } label: {
            HStack(spacing: 6) {
                if done { BruutDoneDisc(size: 16) }
                Text(MsrWords.title(s))
            }
        }
        .buttonStyle(BruutPillStyle(ink: on ? BruutColor.ink : BruutColor.grey1, fill: on ? BruutColor.text : BruutColor.raised,
                                    outline: on ? nil : BruutColor.rim2))
        .accessibilityLabel(MsrWords.title(s) + (done ? ", saved" : ""))
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("measureSite-\(s.rawValue)")
    }

    // MARK: The number

    private var hero: some View {
        let size: CGFloat = m.small ? 40 : 48
        let bad = draft.value != nil && stored == nil && !draft.fresh
        return HStack(alignment: .center, spacing: m.small ? 16 : 24) {
            if !type.isAccessibilitySize {
                MsrFigure(site: site)
                    .frame(width: m.small ? 68 : 94, height: m.small ? 130 : 180)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(MsrWords.title(site))
                    .font(BruutFont.text(17, .semibold, type))
                    .foregroundStyle(BruutColor.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .accessibilityAddTraits(.isHeader)
                number(size: size, bad: bad)
                PrgCaption(bad ? rangeText : lastText, color: bad ? BruutColor.redText : BruutColor.grey1)
                    .accessibilityIdentifier("measureLast")
                PrgNote(text: MsrWords.tip(site.part))
                    .padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func number(size: CGFloat, bad: Bool) -> some View {
        let ink: Color = bad ? BruutColor.redText : (draft.fresh ? BruutColor.grey1 : BruutColor.text)
        return HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(draft.text.isEmpty ? "–" : draft.text)
                .font(BruutFont.wide(size, type))
                .tracking(-0.04 * size)
                .foregroundStyle(ink)
                .contentTransition(.numericText())
                .minimumScaleFactor(0.5)
            Text(units.symbol(for: site))
                .font(BruutFont.text(17, .semibold, type))
                .foregroundStyle(BruutColor.grey2)
        }
        .lineLimit(1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(MsrWords.title(site)) value")
        .accessibilityValue(draft.text.isEmpty ? "empty" : "\(draft.text) \(MsrWords.spokenUnit(site, units))")
        .accessibilityAdjustableAction { d in nudge(d == .increment ? 0.1 : -0.1) }
        .accessibilityIdentifier("measureValue")
    }

    /// "Last 15.3 · Dec 2".
    private var lastText: String {
        guard let last = store.latest(site) else { return "First time" }
        return "Last \(BodyFormat.one(units.shown(last.value, site: site))) · \(BodyDates.relative(last.date, calendar: store.calendar))"
    }

    private var rangeText: String {
        let r = site.validRange
        let low = BodyFormat.trimmed(units.shown(r.lowerBound, site: site))
        let high = BodyFormat.trimmed(units.shown(r.upperBound, site: site))
        return "\(low)–\(high) \(units.symbol(for: site))"
    }

    // MARK: The pad

    private var dock: some View {
        VStack(spacing: m.small ? 8 : 10) {
            if failedSave { BodySaveWarning(changedUnits: units != store.units) }
            HStack(spacing: 6) {
                ForEach([-0.5, -0.1, 0.1, 0.5], id: \.self) { step in
                    nudgeKey(step)
                }
            }
            NumberPad(keys: WeightEntrySheet.keys, columns: 3, height: m.small ? 42 : 48) { press($0) }
            saveKeys
        }
        .padding(.horizontal, m.gutter)
        .padding(.top, m.small ? 8 : 12)
        .clearsNav(else: 12)
        .background {
            BruutColor.surface
                .overlay(alignment: .top) { BruutColor.rim.frame(height: 1) }
                .ignoresSafeArea(edges: .bottom)
        }
    }

    private func nudgeKey(_ step: Double) -> some View {
        let off = draft.value == nil
        let size = BodyFormat.one(abs(step))
        return Button(BodyFormat.signed(step)) { nudge(step) }
            .buttonStyle(BruutKeyStyle(height: 44))
            .buttonRepeatBehavior(.enabled)
            .disabled(off)
            .opacity(off ? 0.38 : 1)
            .accessibilityLabel("\(step > 0 ? "Add" : "Take off") \(size) \(MsrWords.spokenUnit(site, units))")
            .accessibilityIdentifier("measureNudge\(step > 0 ? "+" : "-")\(size)")
    }

    private var saveKeys: some View {
        let off = stored == nil
        let skips = draft.text.isEmpty
        let lead = next == nil
        return HStack(spacing: 8) {
            Button("Save") { if save() { dismiss() } }
                .buttonStyle(BruutKeyStyle(height: m.key, ink: lead ? BruutColor.ink : BruutColor.text,
                                           fill: lead ? BruutColor.text : BruutColor.raised))
                .disabled(off)
                .opacity(off ? 0.38 : 1)
                .accessibilityIdentifier("measureSave")
            if let next {
                Button(skips ? "Skip" : "Save & next") {
                    if skips {
                        Feel.play(.tick)
                        go(to: next)
                    } else if save() {
                        go(to: next)
                    }
                }
                .buttonStyle(BruutKeyStyle(height: m.key, ink: BruutColor.ink, fill: BruutColor.text))
                .disabled(!skips && off)
                .opacity(!skips && off ? 0.38 : 1)
                .accessibilityIdentifier("measureNext")
            }
        }
    }

    private func press(_ key: String) {
        guard draft.press(key) else { Feel.error(); return }
        if key == "⌫" { Feel.backspace() } else { Feel.key() }
    }

    private func nudge(_ step: Double) {
        guard draft.value != nil else { return }
        draft.nudge(step)
        Feel.play(.tick)
    }

    private func go(to s: BodySite) {
        failedSave = false
        units = store.units
        withAnimation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion)) {
            site = s
            draft = Self.opening(s, store, units)
        }
    }

    /// Saves the number on screen: a new entry, or a correction of the one
    /// this visit already saved for the part.
    private func save() -> Bool {
        guard let value = stored else { Feel.error(); return false }
        var ok = false
        if let id = saved[site], store.measurement(id) != nil {
            ok = store.updateMeasurement(id, value: value, screenUnits: units)
        } else if let made = store.addMeasurements([site: value], screenUnits: units).first {
            saved[site] = made.id
            ok = true
        }
        failedSave = !ok
        if ok { Feel.entered() } else { Feel.error() }
        return ok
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
                PrgSegment(options: part.sites.map { ($0, $0.side == .left ? "Left" : "Right") }, selected: $site,
                           identifier: { "measureSide-\($0.rawValue)" }, label: "Side")
                    .padding(.horizontal, m.gutter)
                    .padding(.top, 8)
            }
            latest(units)
                .padding(.horizontal, m.gutter)
                .padding(.top, m.small ? 10 : 14)
            NavigationLink { MsrLogPage(start: site) } label: {
                HStack(spacing: 8) {
                    PrgGlyphView(glyph: .plus, size: 13, color: BruutColor.text)
                    Text("Measure")
                }
            }
            .buttonStyle(BruutKeyStyle(height: m.key))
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
                BruutNumber(value: fact?.number ?? "–", unit: units.symbol(for: site), size: m.small ? 34 : 40,
                            color: fact == nil ? BruutColor.grey2 : BruutColor.text, unitSize: 15)
                PrgCaption(fact?.changeText(store.calendar) ?? "Not measured yet")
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
                        .accessibilityAction(named: "Delete") {
                            if let id = r.entryID { delete(id, units) }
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
                BruutNumber(value: BodyFormat.one(units.shown(r.value, site: site)), unit: units.symbol(for: site),
                            size: m.small ? 16 : 17, unitSize: 11)
                BruutGlyphView(glyph: .chevron, size: 9, color: BruutColor.grey3)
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
