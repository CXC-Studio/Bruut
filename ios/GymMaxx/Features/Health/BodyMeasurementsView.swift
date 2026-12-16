import Charts
import SwiftUI

// Measurements on Progress › Body: the card on the pane, the sheet that logs
// any subset of sites in one go, each part's history, and the figure that
// shows where the tape goes.

// MARK: - Card

/// MEASUREMENTS · NOV 29 with "+ Log tape", then the four newest parts as
/// tiles, two to a row, 60 tall: the name, the change since the time
/// before in white, the value in Unbounded 18 and a 46 pt sparkline (a
/// pair shows both sides, no line). Tap one for its history. Changes are
/// plain white: a bigger arm and a smaller waist are both up to you.
struct BodyMeasurementsCard: View {
    let store: BodyStore
    let log: () -> Void
    let open: (BodyPart) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    private var lastDate: Date? {
        store.siteReadings.values.compactMap { $0.last?.date }.max()
    }

    /// The four parts measured most recently; on the same day, the ones a
    /// cut is read by first (waist, body fat, arms, chest).
    private var newest: [BodyPart] {
        let parts = store.loggedParts
        let order: [BodyPart] = [.waist, .bodyFat, .arm, .chest, .shoulders, .hips, .thigh, .neck, .forearm, .calf]
        func latest(_ p: BodyPart) -> Date {
            let d = p.sites.compactMap { store.latest($0)?.date }.max() ?? .distantPast
            return store.calendar.startOfDay(for: d)
        }
        func rank(_ p: BodyPart) -> Int { order.firstIndex(of: p) ?? order.count }
        return Array(parts.sorted { a, b in
            let da = latest(a), db = latest(b)
            return da != db ? da > db : rank(a) < rank(b)
        }.prefix(4))
    }

    var body: some View {
        // One tile (health-pages.html, Body A): MEASUREMENTS · DEC 1 and
        // "+ Log tape" at its head, then the newest four as cells split by
        // hairlines, two to a row.
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                BruutEyebrow(text: lastDate.map { "Measurements · \(BodyDates.day($0, calendar: store.calendar))" } ?? "Measurements",
                             color: BruutColor.grey2)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Button { log() } label: {
                    HStack(spacing: 5) {
                        PrgGlyphView(glyph: .plus, size: 11, color: BruutColor.text)
                        Text("Log tape")
                    }
                    .font(BruutFont.text(13, .semibold, typeSize))
                    .foregroundStyle(BruutColor.text)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
                }
                .buttonStyle(PrgRowButtonStyle())
                .accessibilityIdentifier("logMeasurements")
            }
            .padding(.horizontal, 16)
            if store.hasMeasurements {
                let parts = newest
                let rows = stride(from: 0, to: parts.count, by: typeSize.isAccessibilitySize ? 1 : 2).map { i in
                    Array(parts[i..<min(parts.count, i + (typeSize.isAccessibilitySize ? 1 : 2))])
                }
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    BruutColor.hair.frame(height: 1)
                    HStack(spacing: 0) {
                        ForEach(Array(row.enumerated()), id: \.element) { j, part in
                            if j > 0 { BruutColor.hair.frame(width: 1) }
                            BodyPartTile(store: store, part: part, flat: true) { open(part) }
                        }
                        if row.count == 1, !typeSize.isAccessibilitySize {
                            BruutColor.hair.frame(width: 1)
                            Color.clear.frame(maxWidth: .infinity)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                BruutColor.hair.frame(height: 1)
                empty
            }
        }
        .padding(.top, 4)
        .bruutSurface()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("measurementsCard")
    }

    private var empty: some View {
        HStack(alignment: .center, spacing: Space.g4) {
            BodyFigureDiagram(highlight: nil, showsAll: true)
                .frame(width: 70, height: 136)
            VStack(alignment: .leading, spacing: Space.g2) {
                Text("No measurements yet")
                    .font(BruutFont.text(15, .semibold, typeSize))
                    .foregroundStyle(BruutColor.text)
                Text("A tape every two to four weeks shows what the scale can't, like a waist going down while your arms go up.")
                    .font(BruutFont.text(13, .medium, typeSize))
                    .foregroundStyle(BruutColor.grey1)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(Space.g4)
        .accessibilityIdentifier("measurementsEmpty")
    }
}

/// One part as a tile: name and change on top, the value (left · right
/// for a pair) and a sparkline under them.
struct BodyPartTile: View {
    let store: BodyStore
    let part: BodyPart
    /// A cell inside the measurements tile rather than a tile of its own.
    var flat = false
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let units = store.units
        let sites = part.sites.filter { store.latest($0) != nil }
        let history = sites.first.map { store.readings(for: $0) } ?? []
        let pair = sites.count > 1
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(part.title)
                        .font(BruutFont.text(13, .semibold, type))
                        .foregroundStyle(BruutColor.grey1)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(changeText(units, sites))
                        .font(BruutFont.text(11, .bold, type))
                        .monospacedDigit()
                        .foregroundStyle(BruutColor.grey1)
                        .lineLimit(1)
                }
                HStack(alignment: .lastTextBaseline, spacing: 2) {
                    Text(sites.compactMap { s in store.latest(s).map { BodyFormat.one(units.shown($0.value, site: s)) } }.joined(separator: " · "))
                        .font(BruutFont.wide(18, type))
                        .foregroundStyle(BruutColor.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(part == .bodyFat ? "%" : units.lengthSymbol)
                        .font(BruutFont.text(11, .semibold, type))
                        .foregroundStyle(BruutColor.grey2)
                    Spacer(minLength: 4)
                    if !pair, history.count > 1 {
                        Sparkline(values: history.suffix(12).map(\.value))
                            .frame(width: 46, height: 16)
                            .accessibilityHidden(true)
                    }
                }
            }
            .padding(.horizontal, flat ? 16 : 12)
            .padding(.vertical, flat ? 14 : 10)
            .frame(maxWidth: .infinity, minHeight: flat ? 66 : 60, alignment: .topLeading)
            .background { if !flat { RoundedRectangle(cornerRadius: BruutRadius.card, style: .continuous).fill(BruutColor.surface) } }
            .overlay { if !flat { RoundedRectangle(cornerRadius: BruutRadius.card, style: .continuous).strokeBorder(BruutColor.rim, lineWidth: 1) } }
            .contentShape(.rect)
        }
        .buttonStyle(PrgRowButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(part.title)
        .accessibilityValue(spoken(units, sites))
        .accessibilityHint("Shows its history")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("bodyPart-\(part.rawValue)")
    }

    /// The change since the time before, "▼ 0.5", or nothing the first time.
    private func changeText(_ units: BodyUnits, _ sites: [BodySite]) -> String {
        guard let s = sites.first, let c = store.lastChange(s) else { return "" }
        let v = units.shown(c, site: s)
        if abs(v) < 0.05 { return "=" }
        return "\(v < 0 ? "▼" : "▲") \(BodyFormat.one(abs(v)))"
    }

    private func spoken(_ units: BodyUnits, _ sites: [BodySite]) -> String {
        sites.compactMap { s -> String? in
            guard let r = store.latest(s) else { return nil }
            let unit = s.isPercent ? "percent" : units.lengthSpoken
            var line = "\(s.side == .left ? "left " : s.side == .right ? "right " : "")\(BodyFormat.one(units.shown(r.value, site: s))) \(unit)"
            if let c = store.lastChange(s) { line += ", " + BodyFormat.spoken(units.shown(c, site: s), unit: unit) + " since the time before" }
            return line
        }
        .joined(separator: "; ")
    }
}

/// A tiny line of the last few values, no axes.
struct Sparkline: View {
    let values: [Double]

    var body: some View {
        let ink: Color = Color.white.opacity(0.7)
        let end: Color = Color.white
        let vs = values
        Canvas { ctx, size in
            guard vs.count > 1, let lo = vs.min(), let hi = vs.max() else { return }
            let span = max(hi - lo, 0.000_1)
            let step = size.width / CGFloat(vs.count - 1)
            func point(_ i: Int) -> CGPoint {
                CGPoint(x: CGFloat(i) * step, y: 3 + (size.height - 6) * CGFloat(1 - (vs[i] - lo) / span))
            }
            var p = Path()
            p.move(to: point(0))
            for i in 1..<vs.count { p.addLine(to: point(i)) }
            ctx.stroke(p, with: .color(ink), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
            let last = point(vs.count - 1)
            ctx.fill(Path(ellipseIn: CGRect(x: last.x - 2.5, y: last.y - 2.5, width: 5, height: 5)), with: .color(end))
        }
    }
}

// MARK: - Figure

/// Where each part is measured, as a line across the app's neutral muscle
/// figure, in the figure's own unit box (one tall, `MuscleArt.aspect` wide).
/// The figure is drawn as your reflection: your left is on the left.
nonisolated enum BodyFigureMarks {
    nonisolated struct Mark: Sendable {
        let y: Double
        let x0: Double
        let x1: Double
    }

    static func marks(_ part: BodyPart) -> [Mark] {
        switch part {
        case .bodyFat: []
        case .neck: [Mark(y: 0.168, x0: 0.222, x1: 0.299)]
        case .shoulders: [Mark(y: 0.222, x0: 0.104, x1: 0.417)]
        case .chest: [Mark(y: 0.252, x0: 0.150, x1: 0.371)]
        case .arm: [Mark(y: 0.322, x0: 0.068, x1: 0.163), Mark(y: 0.322, x0: 0.357, x1: 0.453)]
        case .forearm: [Mark(y: 0.392, x0: 0.042, x1: 0.128), Mark(y: 0.392, x0: 0.392, x1: 0.478)]
        case .waist: [Mark(y: 0.392, x0: 0.178, x1: 0.342)]
        case .hips: [Mark(y: 0.505, x0: 0.154, x1: 0.366)]
        case .thigh: [Mark(y: 0.565, x0: 0.156, x1: 0.258), Mark(y: 0.565, x0: 0.262, x1: 0.365)]
        case .calf: [Mark(y: 0.770, x0: 0.159, x1: 0.247), Mark(y: 0.770, x0: 0.273, x1: 0.361)]
        }
    }

    /// The side of a pair's marks: the first is your left.
    static func marks(_ site: BodySite) -> [Mark] {
        let all = marks(site.part)
        switch site.side {
        case .left: return Array(all.prefix(1))
        case .right: return Array(all.suffix(1))
        case nil: return all
        }
    }
}

/// The neutral muscle figure with the tape lines on it: the highlighted
/// part bright, the rest faint when `showsAll`. Decorative; the text beside
/// it says the same.
struct BodyFigureDiagram: View {
    var highlight: BodyPart?
    var side: BodySite.Side? = nil
    var showsAll = false

    var body: some View {
        let aspect = CGFloat(MuscleArt.aspect)
        let faint: [BodyFigureMarks.Mark] = showsAll
            ? BodyPart.allCases.filter { $0 != highlight }.flatMap { BodyFigureMarks.marks($0) }
            : []
        let shown = litMarks
        let bright: Color = Color.white
        let dim: Color = Color.white.opacity(0.28)
        return ZStack {
            NeutralMuscleFigure()
            Canvas { ctx, size in
                let scale: CGFloat = min(size.height, size.width / aspect)
                let dx: CGFloat = (size.width - aspect * scale) / 2
                let dy: CGFloat = (size.height - scale) / 2
                func line(_ m: BodyFigureMarks.Mark) -> Path {
                    var p = Path()
                    p.move(to: CGPoint(x: dx + CGFloat(m.x0) * scale, y: dy + CGFloat(m.y) * scale))
                    p.addLine(to: CGPoint(x: dx + CGFloat(m.x1) * scale, y: dy + CGFloat(m.y) * scale))
                    return p
                }
                for m in faint {
                    ctx.stroke(line(m), with: .color(dim), style: StrokeStyle(lineWidth: 1, lineCap: .round, dash: [2, 2.5]))
                }
                for m in shown {
                    ctx.stroke(line(m), with: .color(bright), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                    for x in [m.x0, m.x1] {
                        let c = CGPoint(x: dx + CGFloat(x) * scale, y: dy + CGFloat(m.y) * scale)
                        ctx.fill(Path(ellipseIn: CGRect(x: c.x - 2.6, y: c.y - 2.6, width: 5.2, height: 5.2)), with: .color(bright))
                    }
                }
            }
        }
        .aspectRatio(aspect, contentMode: .fit)
        .accessibilityHidden(true)
    }

    /// The highlighted part's lines, one side only when `side` is set.
    private var litMarks: [BodyFigureMarks.Mark] {
        guard let highlight else { return [] }
        let all = BodyFigureMarks.marks(highlight)
        guard let side, all.count == 2 else { return all }
        return side == .left ? [all[0]] : [all[1]]
    }
}

// MARK: - Logging

/// Log any subset of sites in one go. Each row shows the last value, then
/// the change once you type. Left and right can be linked to log one number
/// for both. The figure shows where the field you're in is measured.
struct MeasurementsEntrySheet: View {
    let store: BodyStore

    @State private var texts: [BodySite: String] = [:]
    @State private var linked: Set<BodyPart> = []
    @State private var date = Date.now
    @State private var shownPart: BodyPart = .waist
    @FocusState private var focus: BodySite?
    @Environment(\.dismiss) private var dismiss

    @State private var failedSave = false
    @State private var units: BodyUnits

    init(store: BodyStore) {
        self.store = store
        _units = State(initialValue: store.units)
    }

    /// The fields in order, skipping the right side of a linked pair.
    private var order: [BodySite] {
        BodySite.allCases.filter { !($0.side == .right && linked.contains($0.part)) }
    }

    private func text(_ site: BodySite) -> String {
        if site.side == .right, linked.contains(site.part), let left = site.part.sites.first { return texts[left] ?? "" }
        return texts[site] ?? ""
    }

    /// Typed values, stored units. Nil for blank; .nan for a typo.
    private func value(_ site: BodySite) -> Double? {
        let t = text(site).trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return nil }
        guard let shown = BodyParse.number(t) else { return .nan }
        let v = units.stored(shown, site: site)
        return BodyLimits.isValid(v, site: site) ? v : .nan
    }

    private var values: [BodySite: Double] {
        var out: [BodySite: Double] = [:]
        for s in BodySite.allCases { if let v = value(s), !v.isNaN { out[s] = v } }
        return out
    }

    private var hasProblem: Bool { BodySite.allCases.contains { value($0)?.isNaN == true } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.g4) {
                    guide
                    HStack {
                        Label("When", systemImage: "clock")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(BruutColor.grey1)
                        Spacer()
                        DatePicker("When", selection: $date, in: BodyLimits.earliest...Date.now,
                                   displayedComponents: [.date, .hourAndMinute])
                            .labelsHidden()
                            .tint(BruutColor.green)
                    }
                    .frame(minHeight: 44)
                    VStack(spacing: 0) {
                        ForEach(Array(BodyPart.allCases.enumerated()), id: \.element) { i, part in
                            row(part)
                                .overlay(alignment: .bottom) {
                                    if i < BodyPart.allCases.count - 1 { BoardRule() }
                                }
                        }
                    }
                    .padding(.horizontal, Space.g4)
                    .boardCard()
                    Text("Fill in any you measured; blanks are skipped. Measure on the same day of the week, in the morning, tape snug but not pressing.")
                        .tSub()
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, Space.gutter)
                .padding(.bottom, Space.g6)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) { saveBar }
            .bruutBackground()
            .navigationTitle("Measurements")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Button { move(-1) } label: { Image(systemName: "chevron.up") }
                        .accessibilityLabel("Previous")
                    Button { move(1) } label: { Image(systemName: "chevron.down") }
                        .accessibilityLabel("Next")
                    Spacer()
                    Button("Done") { focus = nil }.fontWeight(.semibold)
                }
            }
            .onChange(of: focus) { _, f in
                if let f, f.part != shownPart {
                    shownPart = f.part
                    Feel.selection()
                }
            }
        }
        .bruutSheet()
    }

    /// The figure with the focused part lit, and how to measure it.
    private var guide: some View {
        HStack(alignment: .top, spacing: Space.g4) {
            BodyFigureDiagram(highlight: shownPart, showsAll: true)
                .frame(width: 88, height: 170)
            VStack(alignment: .leading, spacing: Space.g2) {
                Caps(text: "Where to measure")
                Text(shownPart.title).tM()
                Text(shownPart.tip).font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                if shownPart.isPair {
                    Text("Drawn as your reflection: your left is on the left.").tCap()
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .animation(.snappy(duration: 0.2), value: shownPart)
            Spacer(minLength: 0)
        }
        .padding(Space.g4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .boardCard()
        .accessibilityElement(children: .combine)
    }

    /// A single site: name and last value, the field on the right. A pair:
    /// name on top, then left, the link and right across the row.
    @ViewBuilder private func row(_ part: BodyPart) -> some View {
        let sites = part.sites
        let isLinked = linked.contains(part)
        let title = VStack(alignment: .leading, spacing: 2) {
            Text(part.title).tTitle()
            Text(lastLine(part))
                .font(.caption.weight(.medium))
                .foregroundStyle(sites.contains { value($0)?.isNaN == true } ? Sprint.amber : BruutColor.grey1)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
        .onTapGesture { shownPart = part; focus = sites.first }
        if part.isPair, let left = sites.first, let right = sites.last {
            VStack(alignment: .leading, spacing: Space.g2) {
                title
                HStack(spacing: Space.tile) {
                    field(left, label: "L")
                    Button {
                        if isLinked { linked.remove(part) } else { linked.insert(part) }
                        Feel.selection()
                    } label: {
                        Image(systemName: "link")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(isLinked ? BruutColor.green : Sprint.faint)
                            .frame(width: 36, height: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Same for left and right")
                    .accessibilityAddTraits(isLinked ? .isSelected : [])
                    .accessibilityIdentifier("link-\(part.rawValue)")
                    field(right, label: "R", disabled: isLinked)
                }
            }
            .padding(.vertical, Space.g3)
        } else if let site = sites.first {
            HStack(alignment: .center, spacing: Space.g2) {
                title
                field(site, label: nil)
            }
            .padding(.vertical, Space.g2)
            .frame(minHeight: 60)
        }
    }

    private func field(_ site: BodySite, label: String?, disabled: Bool = false) -> some View {
        let bad = value(site)?.isNaN == true
        let binding = Binding<String> {
            text(site)
        } set: { new in
            texts[site] = String(new.prefix(6))
        }
        return HStack(alignment: .firstTextBaseline, spacing: 3) {
            if let label {
                Text(label).font(.caption2.weight(.heavy)).foregroundStyle(BruutColor.grey1)
            }
            TextField("–", text: binding)
                .keyboardType(.decimalPad)
                .focused($focus, equals: site)
                .multilineTextAlignment(.trailing)
                .font(.numeral(22))
                .foregroundStyle(disabled ? BruutColor.grey1 : bad ? Sprint.amber : Color.white)
                .disabled(disabled)
                .frame(minWidth: 44)
                .accessibilityLabel(site.title)
                .accessibilityValue(text(site).isEmpty ? "empty" : "\(text(site)) \(units.symbol(for: site) == "%" ? "percent" : units.lengthSpoken)")
                .accessibilityIdentifier("measure-\(site.rawValue)")
            Text(units.symbol(for: site)).font(.caption.weight(.semibold)).foregroundStyle(Sprint.faint)
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: label == nil ? CGFloat(104) : CGFloat.infinity, minHeight: 44, maxHeight: 44)
        .frame(width: label == nil ? CGFloat(104) : nil)
        .background(focus == site ? Sprint.s3 : Sprint.s2, in: .rect(cornerRadius: 12, style: .continuous))
        .overlay {
            if bad { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Sprint.amber, lineWidth: 1.5) }
        }
        .contentShape(.rect)
        .onTapGesture { if !disabled { focus = site } }
    }

    /// "Last 15.3 · 15.4 on Nov 29", the change once typed, or the range.
    private func lastLine(_ part: BodyPart) -> String {
        let sites = part.sites
        if let bad = sites.first(where: { value($0)?.isNaN == true }) {
            let r = bad.validRange
            return "Check it: \(BodyFormat.one(units.shown(r.lowerBound, site: bad)))–\(BodyFormat.one(units.shown(r.upperBound, site: bad))) \(units.symbol(for: bad))"
        }
        let last = sites.compactMap { store.latest($0) }
        guard let when = last.map(\.date).max() else { return "First time" }
        let day = BodyDates.day(when, calendar: store.calendar)
        let typed = sites.compactMap { s -> String? in
            guard let v = value(s), let l = store.latest(s) else { return nil }
            return BodyFormat.signed(units.shown(v - l.value, site: s))
        }
        if !typed.isEmpty { return typed.joined(separator: " · ") + " since \(day)" }
        let values = sites.compactMap { s in store.latest(s).map { BodyFormat.one(units.shown($0.value, site: s)) } }
        return "Last \(values.joined(separator: " · ")) on \(day)"
    }

    private var saveBar: some View {
        let n = values.count
        return VStack(spacing: Space.g1) {
            if failedSave { BodySaveWarning(changedUnits: units != store.units) }
            Button(failedSave ? "Retry save" : n == 0 ? "Save" : n == 1 ? "Save 1 measurement" : "Save \(n) measurements") { save() }
                .buttonStyle(.sprint(.primary, .large))
                .disabled(n == 0 || hasProblem)
                .opacity(n == 0 || hasProblem ? 0.45 : 1)
                .accessibilityIdentifier("saveMeasurements")
            if store.healthSyncEnabled, values[.waist] != nil || values[.bodyFat] != nil {
                Text("Bruut will try to save waist and body fat to Apple Health where allowed.")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Sprint.faint)
            }
        }
        .padding(.horizontal, Space.g4)
        .padding(.top, Space.g2)
        .padding(.bottom, Space.g2)
        .background(Sprint.bg.opacity(0.92))
    }

    private func move(_ by: Int) {
        let o = order
        guard let f = focus, let i = o.firstIndex(of: f) else { focus = o.first; return }
        let j = i + by
        focus = o.indices.contains(j) ? o[j] : nil
    }

    private func save() {
        let v = values
        guard !v.isEmpty, !hasProblem else { Feel.error(); return }
        failedSave = store.addMeasurements(v, at: date, screenUnits: units).isEmpty
        if failedSave {
            Feel.error()
        } else {
            Feel.entered()
            dismiss()
        }
    }
}

// MARK: - A part's history

/// One part over time: the latest value, a chart you can scrub, and every
/// entry. Swipe one you logged to edit or delete it.
struct BodyPartSheet: View {
    let store: BodyStore
    let part: BodyPart

    @State private var site: BodySite
    @State private var editing: EditTarget?
    @State private var viewing: BodyReading?
    @Environment(\.dismiss) private var dismiss

    struct EditTarget: Identifiable { let id: UUID }

    init(store: BodyStore, part: BodyPart) {
        self.store = store
        self.part = part
        let first = part.sites.first { store.latest($0) != nil } ?? part.sites[0]
        _site = State(initialValue: first)
    }


    @State private var failedDelete: BodyDeleteAttempt?

    var body: some View {
        let readings = store.readings(for: site)
        let units = store.units
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: Space.g4) {
                        HStack(alignment: .top, spacing: Space.g4) {
                            BodyFigureDiagram(highlight: part, side: site.side)
                                .frame(width: 52, height: 100)
                            VStack(alignment: .leading, spacing: Space.g1) {
                                Caps(text: part.isPair ? site.title : part.title)
                                if let last = readings.last {
                                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                                        Text(BodyFormat.one(units.shown(last.value, site: site))).bigNumber(52)
                                        Text(units.symbol(for: site)).tTitle().foregroundStyle(BruutColor.grey1)
                                    }
                                    if let first = readings.first, readings.count > 1 {
                                        Text("\(BodyFormat.signed(units.shown(last.value - first.value, site: site))) since \(BodyDates.day(first.date, calendar: store.calendar))")
                                            .tSub()
                                    }
                                } else {
                                    Text("Nothing logged yet").tSub()
                                }
                            }
                            Spacer(minLength: 0)
                        }
                        if part.isPair {
                            HStack(spacing: Space.tile) {
                                ForEach(part.sites) { s in
                                    Chip(title: s.side == .left ? "Left" : "Right", selected: site == s) {
                                        site = s
                                        Feel.selection()
                                    }
                                }
                            }
                        }
                        if readings.count > 1 {
                            BodyValueChart(readings: readings, site: site, units: units)
                                .frame(height: 150)
                        }
                        Text(part.tip).tSub()
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, Space.g2)
                    .listRowBackground(Sprint.s1)
                }
                Section {
                    ForEach(Array(readings.reversed())) { r in
                        Button { open(r) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(BodyDates.short(r.date, calendar: store.calendar)).font(.subheadline.weight(.semibold))
                                    Text(r.sourceName).font(.caption.weight(.medium)).foregroundStyle(BruutColor.grey1)
                                }
                                Spacer()
                                HStack(alignment: .firstTextBaseline, spacing: 3) {
                                    Text(BodyFormat.one(units.shown(r.value, site: site))).font(.numeral(22))
                                    UnitText(units.symbol(for: site))
                                }
                            }
                            .frame(minHeight: 44)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(Sprint.s1)
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            if let id = r.entryID {
                                Button("Delete", systemImage: "trash", role: .destructive) {
                                    failedDelete = store.deleteMeasurement(id, screenUnits: units) ? nil : BodyDeleteAttempt(id: id, units: units)
                                }
                                Button("Edit", systemImage: "pencil") { editing = EditTarget(id: id) }
                                    .tint(Sprint.s3)
                            }
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityHint(r.isLogged ? "Edits it. Swipe for delete." : "Shows where it came from")
                    }
                } header: {
                    Text("History").font(.display(16, .heavy)).textCase(.uppercase).foregroundStyle(Color.white)
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .bruutBackground()
            .navigationTitle(part.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.fontWeight(.semibold)
                }
            }
        }
        .safeAreaInset(edge: .top) {
            BodyDeleteRetry(attempt: $failedDelete, currentUnits: store.units,
                            remove: { store.deleteMeasurement($0.id, screenUnits: $0.units) })
        }
        .sheet(item: $editing) { MeasurementEditSheet(store: store, id: $0.id) }
        .sheet(item: $viewing) { HealthReadingSheet(reading: $0, units: units, isWeight: false, site: site) }
        .bruutSheet()
    }

    private func open(_ r: BodyReading) {
        if let id = r.entryID { editing = EditTarget(id: id) } else { viewing = r }
    }
}

/// A site's readings as dots on a line, scrubbable: one soft tick per
/// reading reached; the readout above rewrites in place.
struct BodyValueChart: View {
    let readings: [BodyReading]
    let site: BodySite
    let units: BodyUnits

    @State private var picked: Date?
    @State private var selected: Int?

    var body: some View {
        let u = units
        let s = site
        let pts = readings
        let held = selected.flatMap { pts.indices.contains($0) ? pts[$0] : nil }
        let shown = held ?? pts.last
        let ink: Color = Color.white
        let ring: Color = Sprint.s1
        let grid: Color = Color.white.opacity(0.14)
        let axisInk: Color = Sprint.faint
        let vs = pts.map { u.shown($0.value, site: s) }
        let lo = vs.min() ?? 0, hi = vs.max() ?? 1
        let pad = max(hi - lo, 0.5) * 0.2
        VStack(alignment: .leading, spacing: Space.g2) {
            if let shown {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(BodyDates.day(shown.date)).font(.caption.weight(.semibold)).foregroundStyle(BruutColor.grey1)
                    Text("\(BodyFormat.one(u.shown(shown.value, site: s))) \(u.symbol(for: s))").font(.caption.weight(.bold))
                }
                .contentTransition(.numericText())
            }
            Chart {
                if let held {
                    RuleMark(x: .value("Date", held.date))
                        .foregroundStyle(Color.white.opacity(0.28))
                        .lineStyle(StrokeStyle(lineWidth: 1))
                }
                ForEach(pts) { r in
                    LineMark(x: .value("Date", r.date), y: .value(s.title, u.shown(r.value, site: s)))
                        .foregroundStyle(ink.opacity(0.85))
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    PointMark(x: .value("Date", r.date), y: .value(s.title, u.shown(r.value, site: s)))
                        .foregroundStyle(ink)
                        .symbolSize(24)
                }
                if let held {
                    PointMark(x: .value("Date", held.date), y: .value(s.title, u.shown(held.value, site: s)))
                        .symbolSize(150).foregroundStyle(ring)
                    PointMark(x: .value("Date", held.date), y: .value(s.title, u.shown(held.value, site: s)))
                        .symbolSize(64).foregroundStyle(ink)
                }
            }
            .chartYScale(domain: (lo - pad)...(hi + pad))
            .chartXSelection(value: $picked)
            .chartYAxis {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { v in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 3])).foregroundStyle(grid)
                    AxisValueLabel {
                        if let d = v.as(Double.self) { Text(BodyFormat.one(d)) }
                    }
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(axisInk)
                }
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                    AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(axisInk)
                }
            }
            .onChange(of: picked) { _, date in
                guard let date else { return }
                let i = pts.indices.min { abs(pts[$0].date.timeIntervalSince(date)) < abs(pts[$1].date.timeIntervalSince(date)) }
                if let i, i != selected {
                    selected = i
                    Feel.selection()
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(s.title) chart")
            .accessibilityValue(shown.map { "\(BodyDates.spoken($0.date)), \(BodyFormat.one(u.shown($0.value, site: s))) \(s.isPercent ? "percent" : u.lengthSpoken)" } ?? "")
            .accessibilityHint("Swipe up or down to move between entries.")
            .accessibilityAdjustableAction { d in
                let i = selected ?? (pts.count - 1)
                let j = min(max(0, i + (d == .increment ? 1 : -1)), pts.count - 1)
                if j != i { selected = j }
            }
        }
    }
}

/// Change or delete one measurement you logged.
struct MeasurementEditSheet: View {
    let store: BodyStore
    let id: UUID

    @State private var failedDelete: BodyDeleteAttempt?
    @State private var failedSave = false
    @State private var units: BodyUnits
    @State private var text: String
    @State private var date: Date
    @FocusState private var focused: Bool
    @Environment(\.dismiss) private var dismiss
    private let original: String

    init(store: BodyStore, id: UUID) {
        _units = State(initialValue: store.units)
        self.store = store
        self.id = id
        let e = store.measurement(id)
        let shown = e.map { BodyFormat.one(store.units.shown($0.value, site: $0.site)) } ?? ""
        _text = State(initialValue: shown)
        _date = State(initialValue: e?.date ?? .now)
        original = shown
    }

    private var entry: MeasurementEntry? { store.measurement(id) }

    private var stored: Double? {
        guard let e = entry, let v = BodyParse.number(text) else { return nil }
        let s = units.stored(v, site: e.site)
        return BodyLimits.isValid(s, site: e.site) ? s : nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g4) {
            FormSheetBar(title: entry?.site.title ?? "Measurement", identifier: "measurementCancel") { dismiss() }
            if let e = entry {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    TextField("–", text: $text)
                        .keyboardType(.decimalPad)
                        .focused($focused)
                        .font(.numeral(56))
                        .foregroundStyle(stored == nil ? Sprint.amber : Color.white)
                        .accessibilityLabel(e.site.title)
                    Text(units.symbol(for: e.site)).tTitle().foregroundStyle(BruutColor.grey1)
                }
                HStack {
                    Label("When", systemImage: "clock").font(.subheadline.weight(.semibold)).foregroundStyle(BruutColor.grey1)
                    Spacer()
                    DatePicker("When", selection: $date, in: BodyLimits.earliest...Date.now, displayedComponents: [.date, .hourAndMinute])
                        .labelsHidden()
                        .tint(BruutColor.green)
                }
                .frame(minHeight: 44)
                if failedSave { BodySaveWarning(changedUnits: units != store.units) }
                Button(failedSave ? "Retry save" : "Save") {
                    let changed = text != original
                    if store.updateMeasurement(id, value: changed ? stored : nil, date: date, screenUnits: units) {
                        failedSave = false
                        Feel.entered()
                        dismiss()
                    } else {
                        failedSave = true
                        Feel.error()
                    }
                }
                .buttonStyle(.sprint(.primary, .large))
                .disabled(stored == nil)
                Button("Delete", role: .destructive) {
                    if store.deleteMeasurement(id, screenUnits: units) { dismiss() } else { failedDelete = BodyDeleteAttempt(id: id, units: units) }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Sprint.destructive)
                .frame(maxWidth: .infinity, minHeight: 44)
            } else {
                Text("This measurement was deleted.").tSub()
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Space.gutter)
        .padding(.vertical, Space.g4)
        .safeAreaInset(edge: .top) {
            BodyDeleteRetry(attempt: $failedDelete, currentUnits: store.units,
                            remove: { store.deleteMeasurement($0.id, screenUnits: $0.units) }, done: { dismiss() })
        }
        .bruutSheet([.medium, .large])
        .onAppear { focused = true }
    }
}
