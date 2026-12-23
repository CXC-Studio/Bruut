import Charts
import SwiftUI

// What the measurement pages (Msr….swift) share: where each part is
// measured on the figure, a part's chart, and the sheet that changes or
// deletes one entry.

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
        case .abdomen: [Mark(y: 0.435, x0: 0.172, x1: 0.348)]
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

// MARK: - A part's chart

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
        let grid: Color = BruutColor.hair
        let axisInk: Color = Sprint.faint
        let dayFormat = Self.dayFormat(from: pts.first?.date, to: pts.last?.date)
        let vs = pts.map { u.shown($0.value, site: s) }
        let lo = vs.min() ?? 0, hi = vs.max() ?? 1
        let pad = max(hi - lo, 0.5) * 0.2
        VStack(alignment: .leading, spacing: Space.g2) {
            if let shown {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(BodyDates.day(shown.date)).font(.caption.weight(.semibold)).foregroundStyle(BruutColor.grey1)
                    Text(MsrWords.amount(BodyFormat.one(u.shown(shown.value, site: s)), u.symbol(for: s))).font(.caption.weight(.bold))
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
            // Room at both ends: the last dot stands clear of the scale.
            .chartXScale(range: .plotDimension(padding: 8))
            .chartYScale(domain: (lo - pad)...(hi + pad))
            .chartXSelection(value: $picked)
            .chartYAxis {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { v in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(grid)
                    AxisValueLabel {
                        if let d = v.as(Double.self) { Text(BodyFormat.one(d)) }
                    }
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(axisInk)
                }
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                    AxisValueLabel(format: dayFormat)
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
            .accessibilityLabel("\(MsrWords.title(s)) chart")
            .accessibilityValue(shown.map { "\(BodyDates.spoken($0.date)), \(BodyFormat.one(u.shown($0.value, site: s))) \(s.isPercent ? "percent" : u.lengthSpoken)" } ?? "")
            .accessibilityHint("Swipe up or down to move between entries.")
            .accessibilityAdjustableAction { d in
                let i = selected ?? (pts.count - 1)
                let j = min(max(0, i + (d == .increment ? 1 : -1)), pts.count - 1)
                if j != i { selected = j }
            }
        }
    }

    /// "Oct", as Body weight says it; "Oct 14" while the readings cover too
    /// few months for that to tell the marks apart, "Oct 25" over a year.
    private static func dayFormat(from first: Date?, to last: Date?) -> Date.FormatStyle {
        let span = first.flatMap { a in last.map { $0.timeIntervalSince(a) } } ?? 0
        if span < 100 * 86_400 { return Date.FormatStyle().month(.abbreviated).day() }
        if span < 300 * 86_400 { return Date.FormatStyle().month(.abbreviated) }
        return Date.FormatStyle().month(.abbreviated).year(.twoDigits)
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
            FormSheetBar(title: entry.map { MsrWords.title($0.site) } ?? "Measurement", identifier: "measurementCancel") { dismiss() }
            if let e = entry {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    TextField("–", text: $text)
                        .keyboardType(.decimalPad)
                        .focused($focused)
                        .font(.numeral(56))
                        .foregroundStyle(stored == nil ? Sprint.amber : Color.white)
                        .accessibilityLabel(MsrWords.title(e.site))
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
