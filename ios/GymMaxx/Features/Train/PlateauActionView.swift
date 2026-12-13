import SwiftUI

struct PlateauActionView: View {
    let session: WorkoutSession
    let lift: Lift
    let help: Plateau.Trial

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(help.prompt).font(.body).fixedSize(horizontal: false, vertical: true)
            Text(help.milestone == nil
                 ? "Only this lift today · \(help.originalRest)s → \(help.seconds)s. Your targets stay the same."
                 : "Plan · " + planned + ". The milestone doesn’t replace your targets.")
                .font(.subheadline).fixedSize(horizontal: false, vertical: true)
            Button(help.milestone == nil ? "Try \(help.seconds) seconds today" : "Try one extra rep") { choose(.accepted) }
                .frame(minHeight: 44)
            Button("Keep my plan") { choose(.dismissed) }
                .frame(minHeight: 44)
        }
        .padding()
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

    var body: some View {
        let planned = session.prescriptions[lift.id]?.targets.map { String($0.numbers.reps) }.joined(separator: "/") ?? ""
        VStack(alignment: .leading) {
            Text(trial.milestone != nil ? trial.prompt : "Trial today · \(trial.seconds)s. Usually \(trial.originalRest)s.")
            Text("Plan · " + planned)
            if let request = session.prescriptions[lift.id], !request.temporary,
               let gain = trial.firstGain(rows: session.sets[lift.id] ?? [], request: request) {
                Text(gain)
            }
            if trial.milestone == nil, let rows = session.sets[lift.id], rows.allSatisfy(\.done) {
                Button(trial.confirmedSeconds == nil ? "I rested \(trial.seconds)s between sets" : "Remove rest confirmation") {
                    session.confirmTrialRest(for: lift.id, confirmed: trial.confirmedSeconds == nil)
                }
                .frame(minHeight: 44)
            }
            Button("Undo trial for this lift") { session.chooseRestToday(nil, for: lift.id) }
                .frame(minHeight: 44)
        }
        .font(.subheadline)
    }
}
