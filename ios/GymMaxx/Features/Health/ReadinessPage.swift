import SwiftUI

/// Readiness, opened from Health's hero (DESIGN.md, "Readiness"): the same
/// number and gauge with yesterday and the 7-day average beside it, one
/// line on what to do and a grey why, last night's four readings against
/// your 30-day normal, and this week's scores.
struct ReadinessPage: View {
    @Environment(WorkoutSession.self) private var session
    @State private var recovery = Recovery.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                BackHeader(title: "Readiness")
                    .padding(.bottom, Space.g3)
                if let call = HealthCall.today {
                    content(call)
                } else {
                    let empty = recovery.emptyState
                    VStack(alignment: .leading, spacing: Space.g2) {
                        Text("No reading yet").wide(.screen).foregroundStyle(Sprint.muted)
                        Text("\(empty.title). \(empty.detail)")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Color.white.opacity(0.86))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityIdentifier("readinessEmpty")
                }
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, Space.g8 * 2)
        }
        .scrollIndicators(.hidden)
        .aheadPage()
        .accessibilityIdentifier("readinessPage")
    }

    private func content(_ call: HealthCall) -> some View {
        let days = ReadinessDays.scores(today: call.readiness)
        let readings = ReadingOrder.sorted(call.readings)
        return VStack(alignment: .leading, spacing: 0) {
            ReadinessHero(call: call, page: true)
                .padding(.bottom, 14)
            ReadinessMeter(score: call.readiness)
                .padding(.bottom, 18)
            ReadinessSentence(band: call.verdict, workout: session.title, page: true)
                .padding(.bottom, Space.g1)
            Text(call.reason)
                .font(.footnote.weight(.medium))
                .foregroundStyle(Sprint.muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, Space.g5)
            if !readings.isEmpty {
                HealthCaps(title: "Last night", trailing: "vs your 30-day normal")
                    .padding(.bottom, Space.g1)
                VStack(spacing: 0) {
                    ForEach(Array(readings.enumerated()), id: \.element.id) { i, r in
                        ReadingRow(reading: r, divider: i < readings.count - 1)
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("readings")
                .padding(.bottom, Space.g5)
            }
            HealthCaps(title: "This week", trailing: ReadinessWeekRow.summary(days))
                .padding(.bottom, Space.g2)
            ReadinessWeekRow(days: days)
                .padding(.bottom, Space.g5)
            Text("Guidance from your sleep, HRV and resting heart rate. Not a diagnosis. Bruut changes your plan only when two readings agree.")
                .font(.caption.weight(.medium))
                .foregroundStyle(Sprint.faint)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
