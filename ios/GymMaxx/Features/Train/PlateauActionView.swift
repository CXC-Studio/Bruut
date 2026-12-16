import SwiftUI

struct PlateauActionView: View {
    let session: WorkoutSession
    let lift: Lift
    let help: Plateau.Trial
    @Environment(\.dynamicTypeSize) private var type

    /// The coach's offer when a lift has stalled, as a card on the lift:
    /// the sentence, what changes, the try key and Keep my plan.
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            BruutEyebrow(text: "Coach")
            Text(help.prompt)
                .font(BruutFont.text(15, .semibold, type))
                .foregroundStyle(BruutColor.text)
                .fixedSize(horizontal: false, vertical: true)
            Text(help.milestone == nil
                 ? "Only this lift today · \(help.originalRest)s → \(help.seconds)s. Your targets stay the same."
                 : "Plan · " + planned + ". The milestone doesn’t replace your targets.")
                .lgrSub()
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button(help.milestone == nil ? "Try \(help.seconds)s today" : "Try one extra rep") { choose(.accepted) }
                    .buttonStyle(LgrKey.primary(44))
                Button("Keep my plan") { choose(.dismissed) }
                    .buttonStyle(LgrKey.plain(44))
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: BruutRadius.card, style: .continuous).fill(BruutColor.surface))
        .accessibilityElement(children: .contain)
        .onAppear {
            guard var trial = session.plateauSuggestion(for: lift), trial.shown == nil else { return }
            trial.shown = .now
            session.updatePlateau(trial, for: lift.id)
        }
    }

    private var planned: String {
        session.prescriptions[lift.id]?.targets.map { String($0.numbers.reps) }.joined(separator: "/") ?? ""
    }

    private func choose(_ response: Plateau.Choice) {
        guard var trial = session.plateauSuggestion(for: lift) else { return }
        trial.choice = response
        session.updatePlateau(trial, for: lift.id)
    }
}

struct ActiveTrialView: View {
    let session: WorkoutSession
    let lift: Lift
    let trial: Plateau.Trial
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let planned = session.prescriptions[lift.id]?.targets.map { String($0.numbers.reps) }.joined(separator: "/") ?? ""
        VStack(alignment: .leading, spacing: 6) {
            Text(trial.milestone != nil ? trial.prompt : "Trial today · \(trial.seconds)s. Usually \(trial.originalRest)s.")
                .font(BruutFont.text(15, .semibold, type))
                .foregroundStyle(BruutColor.text)
                .fixedSize(horizontal: false, vertical: true)
            Text("Plan · " + planned).lgrSub()
            if let request = session.prescriptions[lift.id], !request.temporary,
               let gain = trial.firstGain(rows: session.sets[lift.id] ?? [], request: request) {
                Text(gain)
                    .font(BruutFont.text(14, .semibold, type))
                    .foregroundStyle(BruutColor.green)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if trial.milestone == nil, let rows = session.sets[lift.id], rows.allSatisfy(\.done) {
                Button(trial.confirmedSeconds == nil ? "I rested \(trial.seconds)s between sets" : "Remove rest confirmation") {
                    session.confirmTrialRest(for: lift.id, confirmed: trial.confirmedSeconds == nil)
                }
                .buttonStyle(LgrKey.plain(44))
            }
            Button("Undo trial for this lift") { session.chooseRestToday(nil, for: lift.id) }
                .font(BruutFont.text(14, .semibold, type))
                .foregroundStyle(BruutColor.grey1)
                .frame(minHeight: 44)
        }
    }
}
