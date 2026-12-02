import Charts
import SwiftUI

// MARK: - Today by hour

/// Twenty-four slim bars, one per hour of today, real data, the current
/// hour ringed in white. Drag a finger across to read an hour: one soft
/// selection tick per bar, the app's chart scrub (`TrendChart`'s
/// `chartXSelection` and `Feel.selection()`). Swift Charts builds the Audio
/// Graph for VoiceOver.
struct WaterHourStrip: View {
    /// Millilitres per hour, 0 to 23.
    let hours: [Double]
    /// The hour now, for the ring; nil on another day.
    let current: Int?
    @Binding var selected: Int?

    @State private var picked: Int?

    private var peak: Double { max(hours.max() ?? 0, 1) }

    var body: some View {
        Chart {
            ForEach(0..<24, id: \.self) { h in
                // The slot, so an empty hour still reads as a place.
                BarMark(x: .value("Hour", h), yStart: .value("Floor", 0), yEnd: .value("Top", peak), width: .ratio(0.6))
                    .foregroundStyle(Color.white.opacity(h == selected ? 0.14 : 0.05))
                    .cornerRadius(2)
                if hours[h] > 0 {
                    BarMark(x: .value("Hour", h), yStart: .value("Floor", 0), yEnd: .value("Water", hours[h]), width: .ratio(0.6))
                        .foregroundStyle(barColor(h))
                        .cornerRadius(2)
                }
            }
        }
        .chartXScale(domain: -0.5...23.5)
        .chartYScale(domain: 0...peak)
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: [0, 6, 12, 18, 23]) { value in
                AxisValueLabel(centered: true) {
                    if let h = value.as(Int.self) { Text(Self.label(h)) }
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Sprint.faint)
            }
        }
        .chartXSelection(value: $picked)
        .onChange(of: picked) { _, hour in
            guard let hour else {
                selected = nil
                return
            }
            let h = min(23, max(0, hour))
            if h != selected {
                selected = h
                Feel.selection()
            }
        }
        .accessibilityLabel("Water by hour today")
    }

    private func barColor(_ h: Int) -> Color {
        if let selected { return h == selected ? Color.white : Sprint.info.opacity(0.55) }
        return h == current ? Color.white : Sprint.info
    }

    /// "12A", "6A", "12P", "6P", "11P".
    static func label(_ hour: Int) -> String {
        let h = hour % 12 == 0 ? 12 : hour % 12
        return "\(h)\(hour < 12 ? "A" : "P")"
    }
}

// MARK: - All of today's drinks

/// Every drink logged today, newest first: tap one to edit it, swipe or Edit
/// to delete. Opened from the tracker's "Show all" row, so the tracker
/// itself never grows past a few rows however many drinks there are.
struct WaterDayListSheet: View {
    @State private var water = WaterStore.shared
    @State private var sheet: WaterEntrySheet.Mode?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let today = Array(water.todayEntries.reversed())
        let totals = WaterDaySummary.totals(today)
        NavigationStack {
            List {
                Section {
                    ForEach(Array(today.enumerated()), id: \.element.id) { index, entry in
                        row(entry)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) { remove(entry) } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                            .accessibilityAction(named: "Delete") { remove(entry) }
                            .accessibilityIdentifier("waterAllEntry-\(index)")
                    }
                    .onDelete { offsets in
                        for i in offsets where today.indices.contains(i) { remove(today[i]) }
                    }
                    .listRowBackground(Sprint.s1)
                } header: {
                    Caps(text: WaterTrackerView.summaryLine(totals, water: water))
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Sprint.bg)
            .overlay {
                if today.isEmpty {
                    Text("Nothing logged today.")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Sprint.muted)
                }
            }
            .navigationTitle("Today's drinks")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    EditButton()
                        .disabled(today.isEmpty)
                        .accessibilityIdentifier("waterAllEdit")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("waterAllDone")
                }
            }
            .sheet(item: $sheet) { mode in
                WaterEntrySheet(mode: mode)
            }
        }
        .bruutSheet()
    }

    private func row(_ entry: WaterEntry) -> some View {
        Button { sheet = .edit(entry) } label: {
            HStack(spacing: Space.g3) {
                Text(entry.date, format: .dateTime.hour().minute())
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                Spacer(minLength: Space.g2)
                Text(water.format(entry.milliliters).uppercased())
                    .font(.numeral(20))
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Sprint.faint)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: Space.minHit)
            .contentShape(.rect)
        }
        .pressFeel()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(entry.date.formatted(date: .omitted, time: .shortened)), \(water.unit.spoken(entry.milliliters))")
        .accessibilityHint("Edits this drink")
        .accessibilityAddTraits(.isButton)
    }

    private func remove(_ entry: WaterEntry) {
        _ = WaterMoments.shared.perform { water.remove(entry.id) }
    }
}
