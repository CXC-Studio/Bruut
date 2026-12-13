import SwiftUI

/// A local snapshot, built on demand. The comparison never advances a plan,
/// changes a record, writes history or adds fields to an export.
struct PlanHistoryButton: View {
    let lift: Lift
    @State private var report: PlanReport?

    var body: some View {
        if TrainingMode.adultConfirmed, let exercise = lift.exerciseID, !exercise.isEmpty {
            Button {
                guard TrainingMode.adultConfirmed else { return }
                let scope = PlanHistory.Scope(
                    exercise: exercise, equipment: lift.kit, hands: lift.hands, unilateral: lift.unilateral,
                    gym: LiftPrescription.currentGym(for: lift.kit),
                    station: StationBook.currentID(kit: lift.kit, exerciseID: exercise),
                    role: lift.keepsRecords ? "working" : "volume"
                )
                let comparisons = PlanHistory.recent(
                    scope: scope, logs: TrainingLog.logs, rows: LiftHistory.all, now: .now
                )
                report = PlanReport(name: lift.name, scope: scope, items: comparisons)
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "list.clipboard")
                        .font(.title3)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Plan vs. log").font(.headline)
                        Text("Compare each target with the set you saved.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                .multilineTextAlignment(.leading)
                .frame(minHeight: 44)
                .padding(16)
                .aheadTile()
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("planHistory")
            .sheet(item: $report) { report in
                PlanHistorySheet(report: report)
            }
        }
    }
}

private struct PlanReport: Identifiable {
    let id = UUID()
    let name: String
    let scope: PlanHistory.Scope
    let items: [PlanHistory.Comparison]
}

private struct PlanHistorySheet: View {
    let report: PlanReport
    @Environment(\.dismiss) private var dismiss

    private var sameSetup: Bool {
        let s = report.scope
        return s.gym == LiftPrescription.currentGym(for: s.equipment) &&
            s.station == StationBook.currentID(kit: s.equipment, exerciseID: s.exercise)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    if TrainingMode.adultConfirmed, sameSetup {
                        Text(report.name)
                            .font(.title2.bold())
                            .accessibilityAddTraits(.isHeader)
                        if report.items.isEmpty {
                            Text("No saved targets to compare yet. Older sessions and sets without a matching plan stay in your log.")
                                .foregroundStyle(.secondary)
                        } else {
                            Text("Up to 12 recent entries for this setup, in the units you used. Extra sets don’t replace planned sets. These comparisons don’t change your next workout.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            ForEach(report.items) { entry in
                                PlanHistoryCard(entry: entry)
                            }
                        }
                    } else {
                        Text("This view has changed. Close it and reopen the lift.")
                    }
                }
                .padding()
            }
            .bruutBackground()
            .navigationTitle("Plan vs. log")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}

private struct PlanHistoryCard: View {
    let entry: PlanHistory.Comparison

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(entry.date.formatted(date: .abbreviated, time: .shortened))
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Text(details)
                .font(.footnote)
                .foregroundStyle(.secondary)
            Text(entry.summary).font(.subheadline.bold())
            ForEach(entry.lines) { line in
                Divider()
                VStack(alignment: .leading, spacing: 4) {
                    Text("Set \(line.number)").font(.subheadline.bold())
                    Text("Target · \(line.target)").foregroundStyle(.secondary)
                    Text("Log · \(line.actual)")
                    if !line.outcome.isEmpty {
                        Text(line.outcome).font(.footnote.weight(.medium))
                    }
                }
                .font(.subheadline)
                .monospacedDigit()
                .accessibilityElement(children: .combine)
            }
            if entry.extras > 0 {
                Text(entry.extras == 1 ? "1 extra set logged separately" : "\(entry.extras) extra sets logged separately")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .aheadTile()
    }

    private var details: String {
        var parts = [entry.source]
        if entry.slot > 1 { parts.append("Repeat \(entry.slot)") }
        if entry.temporary { parts.append("Temporary plan") }
        if entry.skipped && entry.completed > 0 { parts.append("Marked skipped") }
        return parts.joined(separator: " · ")
    }
}
