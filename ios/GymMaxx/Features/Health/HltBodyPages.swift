import SwiftUI

/// What the weigh-in rows say beside each weight. Pure, for the tests.
nonisolated enum HltWeighInWords {
    /// How far a weigh-in moved, in the unit on screen: the difference
    /// between the two numbers as shown, so the row adds up.
    static func change(_ kilograms: Double, from before: Double, units: BodyUnits) -> Double {
        let now = (units.mass(kilograms) * 10).rounded()
        let then = (units.mass(before) * 10).rounded()
        return (now - then) / 10
    }

    /// Over the pad's time: "WHEN · TODAY", "WHEN · DEC 2", with the year
    /// when it isn't this one.
    static func whenLabel(_ date: Date, calendar: Calendar, now: Date = .now) -> String {
        let day: String
        if calendar.isDate(date, inSameDayAs: now) {
            day = "Today"
        } else if let y = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: y) {
            day = "Yesterday"
        } else if calendar.isDate(date, equalTo: now, toGranularity: .year) {
            day = date.formatted(.dateTime.month(.abbreviated).day())
        } else {
            day = date.formatted(.dateTime.month(.abbreviated).day().year())
        }
        return "When · \(day)".uppercased()
    }

    /// What a new weigh-in is compared with, in the sentence under it:
    /// "earlier today", "yesterday", "last time"; for a day already past, the
    /// one before it by its date.
    static func before(_ last: Date, weighed date: Date, calendar: Calendar, now: Date = .now) -> String {
        guard calendar.isDate(date, inSameDayAs: now) else {
            return calendar.isDate(last, inSameDayAs: date) ? "earlier that day"
                : last.formatted(.dateTime.month(.abbreviated).day())
        }
        if calendar.isDate(last, inSameDayAs: now) { return "earlier today" }
        if let y = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(last, inSameDayAs: y) { return "yesterday" }
        return "last time"
    }

    /// "Average 184.9 lb" for a month's weigh-ins; nil with none.
    static func average(_ kilograms: [Double], units: BodyUnits) -> String? {
        guard !kilograms.isEmpty else { return nil }
        let mean = kilograms.reduce(0, +) / Double(kilograms.count)
        return "Average \(BodyFormat.one(units.mass(mean))) \(units.massSymbol)"
    }
}

/// Every weigh-in, newest first, by month (b-pages.js P_WEIGHINS): a page,
/// because it is history. Tap one you logged to edit it, hold it to edit
/// or delete; one from another app says where it came from.
struct HltWeighInsPage: View {
    @State private var store = BodyStore.shared
    @State private var editing: EditTarget?
    @State private var viewing: BodyReading?
    @State private var failedDelete: BodyDeleteAttempt?
    @State private var m = BruutMetrics.phone

    private struct EditTarget: Identifiable { let id: UUID }

    private struct Month: Identifiable {
        let id: Date
        let rows: [BodyReading]
    }

    private var months: [Month] {
        let cal = store.calendar
        var out: [Month] = []
        for r in store.readings.reversed() {
            let start = cal.dateInterval(of: .month, for: r.date)?.start ?? r.date
            if let last = out.last, last.id == start {
                out[out.count - 1] = Month(id: start, rows: last.rows + [r])
            } else {
                out.append(Month(id: start, rows: [r]))
            }
        }
        return out
    }

    var body: some View {
        let all = months
        let units = store.units
        PrgPage(title: "Weigh-ins", identifier: "weighInsPage") {
            PrgTitleBlock(label: countLine, title: "Weigh-ins", m: m)
                .padding(.horizontal, m.gutter)
            if !store.readings.isEmpty {
                PrgCaption("Tap one you logged to edit it", color: BruutColor.grey2)
                    .padding(.horizontal, m.gutter)
                    .padding(.top, 4)
            }
            ForEach(Array(all.enumerated()), id: \.element.id) { i, month in
                PrgCard(m: m, bottom: 4) {
                    PrgCardLabel(label: month.id.formatted(.dateTime.month(.wide).year()),
                                 note: HltWeighInWords.average(month.rows.map(\.value), units: units))
                    VStack(spacing: 0) {
                        ForEach(Array(month.rows.enumerated()), id: \.element.id) { j, r in
                            WeighInRow(reading: r, previous: store.previous(before: r), units: units,
                                       calendar: store.calendar, divider: j < month.rows.count - 1, m: m) { open(r) }
                                .contextMenu {
                                    if let id = r.entryID {
                                        Button("Edit", systemImage: "pencil") { editing = EditTarget(id: id) }
                                        Button("Delete", systemImage: "trash", role: .destructive) {
                                            failedDelete = store.deleteWeight(id, screenUnits: units) ? nil : BodyDeleteAttempt(id: id, units: units)
                                        }
                                    }
                                }
                                // Only on one you logged: Bruut can't delete another app's.
                                .accessibilityActions {
                                    if let id = r.entryID {
                                        Button("Delete") {
                                            failedDelete = store.deleteWeight(id, screenUnits: units) ? nil : BodyDeleteAttempt(id: id, units: units)
                                        }
                                    }
                                }
                        }
                    }
                    .padding(.top, 4)
                }
                .padding(.horizontal, m.gutter)
                .padding(.top, i == 0 ? 16 : m.gap)
            }
        }
        .prgMetrics($m)
        .bodyUndo(store)
        .safeAreaInset(edge: .bottom) {
            if failedDelete != nil {
                BodyDeleteRetry(attempt: $failedDelete, currentUnits: store.units,
                                remove: { store.deleteWeight($0.id, screenUnits: $0.units) })
                    .clearsNav(else: 0)
            }
        }
        .sheet(item: $editing) { target in
            WeightEntrySheet(store: store, mode: .edit(target.id))
        }
        .sheet(item: $viewing) { r in
            HealthReadingSheet(reading: r, units: store.units, isWeight: true)
        }
    }

    /// "77 weigh-ins since Nov 3, 2024".
    private var countLine: String {
        guard let first = store.readings.first else { return "No weigh-ins yet" }
        let count: String = countLabel(store.readings.count, "weigh-in")
        return "\(count) since \(BodyDates.day(first.date, calendar: store.calendar))"
    }

    private func open(_ r: BodyReading) {
        if let id = r.entryID { editing = EditTarget(id: id) } else { viewing = r }
    }
}
