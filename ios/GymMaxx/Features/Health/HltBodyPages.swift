import SwiftUI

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
            PrgTitleBlock(label: "", title: "Weigh-ins", m: m)
                .padding(.horizontal, m.gutter)
            VStack(alignment: .leading, spacing: 0) {
                PrgCardLabel(label: store.readings.first.map { "Since \(BodyDates.day($0.date, calendar: store.calendar)) · tap one you logged to edit" } ?? "No weigh-ins yet")
                BruutNumber(value: "\(store.readings.count)", unit: store.readings.count == 1 ? "weigh-in" : "weigh-ins",
                            size: m.small ? 34 : 40, unitSize: 15)
                    .padding(.top, 4)
            }
            .padding(.horizontal, m.gutter)
            .padding(.top, m.small ? 10 : 14)
            ForEach(Array(all.enumerated()), id: \.element.id) { i, month in
                PrgCard(m: m, bottom: 4) {
                    PrgCardLabel(label: month.id.formatted(.dateTime.month(.wide).year()),
                                 note: countLabel(month.rows.count, "weigh-in"))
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
                                .accessibilityAction(named: "Delete") {
                                    if let id = r.entryID {
                                        failedDelete = store.deleteWeight(id, screenUnits: units) ? nil : BodyDeleteAttempt(id: id, units: units)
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

    private func open(_ r: BodyReading) {
        if let id = r.entryID { editing = EditTarget(id: id) } else { viewing = r }
    }
}
