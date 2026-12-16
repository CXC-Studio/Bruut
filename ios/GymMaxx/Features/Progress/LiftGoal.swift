import SwiftUI

/// A single personal estimated-max goal. Stored in whole pounds like Lift.
/// Independent of the Profile score goal and of every training prescription.
nonisolated struct LiftGoal: Codable, Equatable {
    static let key = "progressStrengthGoal"
    let name: String
    let start: Int
    let target: Int
    let date: Date

    static func read(_ data: Data) -> Self? {
        guard let goal = try? JSONDecoder().decode(Self.self, from: data),
              goal.start > 0, goal.target > goal.start, goal.target <= 100_000 else { return nil }
        return goal
    }

    func fraction(_ value: Int) -> Double {
        guard target > start else { return 0 }
        return min(1, max(0, (Double(value) - Double(start)) / Double(target - start)))
    }

    /// A marker on the display scale, never a suggested working load.
    func next(_ value: Int) -> Int {
        guard value < target else { return target }
        let step: Double = Units.current == .kg ? 2.5 : 5
        let next = (floor(Units.value(value) / step) + 1) * step
        return min(target, Units.pounds(next))
    }
}

struct LiftGoalCard: View {
    let goal: LiftGoal
    let current: Int
    var body: some View {
        let next = goal.next(current)
        VStack(alignment: .leading, spacing: 8) {
            ProgressHeading(text: "Your goal · " + ProgressInk.name(goal.name), opens: true)
            HStack(alignment: .firstTextBaseline) {
                Text(Units.number(current)).font(TileType.number(32))
                Text("of \(Units.text(goal.target)) est. max").font(.subheadline).foregroundStyle(BruutColor.grey1)
            }
            Text(current >= goal.target ? "Goal reached" : "\(Units.gap(goal.target, current)) \(Units.current.symbol) to go").progressCaption()
            GeometryReader { g in
                let width = max(0, g.size.width - 4)
                ZStack(alignment: .leading) {
                    Capsule().fill(BruutColor.track)
                    Capsule().fill(current >= goal.target ? BruutColor.green : BruutColor.text)
                        .frame(width: width * CGFloat(goal.fraction(current)) + 4)
                    Capsule().fill(BruutColor.grey2).frame(width: 3, height: 12)
                        .offset(x: width * CGFloat(goal.fraction(next)))
                }
            }.frame(height: 12).accessibilityHidden(true)
            HStack {
                Text("\(Units.number(goal.start)) on \(goal.date.formatted(.dateTime.month(.abbreviated).day()))").progressCaption()
                Spacer()
                if current < goal.target { Text("Next · \(Units.text(next))").font(.caption.bold()) }
            }
        }.progressCard()
    }
}

struct LiftGoalControl: View {
    let lift: String
    let value: Int
    @AppStorage(LiftGoal.key) private var saved = Data()
    @State private var editing = false
    @State private var target = ""
    @State private var confirm = false

    private var proposed: Int? {
        guard let number = Double(target.replacingOccurrences(of: ",", with: ".")),
              number.isFinite, number > 0, number <= 100_000 else { return nil }
        let pounds = Units.pounds(number)
        guard pounds > value, pounds <= 100_000, Units.value(pounds) == number else { return nil }
        return pounds
    }

    var body: some View {
        let goal = LiftGoal.read(saved)
        Button {
            target = goal.flatMap { $0.name == lift ? Units.number($0.target) : nil } ?? ""
            confirm = false
            editing = true
        } label: {
            if let goal, goal.name == lift {
                LiftGoalCard(goal: goal, current: value)
            } else {
                HealthRow(icon: "flag", title: "Set a goal", sub: "Choose an estimated max for this lift").progressCard(vertical: 8)
            }
        }
        .accessibilityIdentifier("liftGoal")
        .sheet(isPresented: $editing) {
            NavigationStack {
                Form {
                    Section {
                        Text("Best estimate · \(Units.text(value))")
                        TextField("Goal in \(Units.current.symbol)", text: $target).keyboardType(.decimalPad)
                        if let goal, goal.name != lift {
                            Text("Saving replaces your \(ProgressInk.name(goal.name)) goal of \(Units.text(goal.target)).")
                        }
                    } footer: {
                        Text("Use a number above your best estimate. This goal won’t change your workout weights.")
                    }
                    if goal?.name == lift {
                        Button(confirm ? "Tap again to remove goal" : "Remove goal") {
                            if confirm { saved = Data(); editing = false } else { confirm = true }
                        }.foregroundStyle(confirm ? BruutColor.redText : BruutColor.text)
                    }
                }
                .navigationTitle(ProgressInk.name(lift))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { editing = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            guard TrainingMode.featuresOn, let proposed else { return }
                            let goal = LiftGoal(name: lift, start: value, target: proposed, date: .now)
                            guard let data = try? JSONEncoder().encode(goal) else { return }
                            saved = data
                            editing = false
                        }.disabled(proposed == nil)
                    }
                }
            }.bruutSheet()
        }
    }
}
