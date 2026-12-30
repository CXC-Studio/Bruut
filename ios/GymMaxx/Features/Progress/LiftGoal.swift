import SwiftUI

/// A single personal estimated-max goal. Stored in whole pounds like Lift.
/// Independent of the Profile score goal and of every training prescription.
nonisolated struct LiftGoal: Codable, Equatable {
    static let key = "progressStrengthGoal"
    let name: String
    let start: Int
    let target: Int
    let date: Date

    /// The lifts a goal can be set on: Home's main lifts, and every main lift
    /// Progress lists, Deadlift among them.
    @MainActor static func offers(_ lift: String) -> Bool {
        HomeGlance.isMainLift(lift) || MainLift.allCases.contains { $0.exercise.lowercased() == lift.lowercased() }
    }

    static func read(_ data: Data) -> Self? {
        guard let goal = try? JSONDecoder().decode(Self.self, from: data),
              goal.start > 0, goal.target > goal.start, goal.target <= 100_000 else { return nil }
        return goal
    }

    /// The goal the max calculator offers a lift: only above its best
    /// estimate, the same rule as the sheet's Save.
    static func offered(lift: String, best: Int, target: Int, date: Date) -> Self? {
        guard best > 0, target > best, target <= 100_000 else { return nil }
        return Self(name: lift, start: best, target: target, date: date)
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

/// The lift's goal, compact (c-pages2.js P_LIFT goal card): the goal, how
/// far there is to go, a meter that turns green once it's hit, and Edit.
struct LiftGoalCard: View {
    let goal: LiftGoal
    let current: Int
    var m = BruutMetrics.phone
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let met = current >= goal.target
        LiftGoalFrame(action: "Edit", m: m) {
            HStack(alignment: .firstTextBaseline) {
                BruutNumber(value: Units.number(goal.target), unit: Units.current.symbol, size: BruutMetrics.phone.tileNumber, unitSize: 13)
                Spacer(minLength: 8)
                Text(met ? "Hit" : "\(Units.gap(goal.target, current)) \(Units.current.symbol) to go")
                    .font(BruutFont.text(13, .semibold, type))
                    .foregroundStyle(met ? BruutColor.green : BruutColor.grey1)
                    .monospacedDigit()
            }
            .frame(minHeight: 32)
            .padding(.top, 4)
            BruutMeter(fraction: goal.fraction(current), color: met ? BruutColor.green : BruutColor.text)
                .padding(.top, 8)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Goal, \(Units.spoken(goal.target)) estimated max")
        .accessibilityValue(met ? "Hit" : "\(Units.gap(goal.target, current)) \(Units.current.spoken) to go")
        .accessibilityHint("Edits the goal")
    }
}

/// The goal card's frame: the Goal label with Set or Edit on the right.
struct LiftGoalFrame<Content: View>: View {
    let action: String
    /// The page's sizes, so its words line up with the card above it.
    var m = BruutMetrics.phone
    @ViewBuilder var content: Content
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                BruutEyebrow(text: "Goal")
                Spacer(minLength: 8)
                Text(action)
                    .font(BruutFont.text(13, .semibold, type))
                    .foregroundStyle(BruutColor.text)
                BruutEndChevron(size: 9)
            }
            .frame(minHeight: 16)
            content
        }
        .padding(.top, m.pad - 2)
        .padding(.horizontal, m.pad)
        .padding(.bottom, m.pad)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bruutSurface()
        .contentShape(.rect)
    }
}

struct LiftGoalControl: View {
    let lift: String
    let value: Int
    var m = BruutMetrics.phone
    @AppStorage(LiftGoal.key) private var saved = Data()
    @State private var editing = false
    @State private var target = ""
    @State private var confirm = false
    @Environment(\.dynamicTypeSize) private var type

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
                LiftGoalCard(goal: goal, current: value, m: m)
            } else {
                LiftGoalFrame(action: "Set", m: m) {
                    Text("No goal yet")
                        .font(BruutFont.text(15, .medium, type))
                        .foregroundStyle(BruutColor.grey1)
                        .padding(.top, 6)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Goal")
                .accessibilityValue("No goal yet")
                .accessibilityHint("Sets a goal")
            }
        }
        .buttonStyle(PrgRowButtonStyle())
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
                    .listRowBackground(BruutColor.surface)
                    if goal?.name == lift {
                        Button(confirm ? "Tap again to remove goal" : "Remove goal") {
                            if confirm { saved = Data(); editing = false } else { confirm = true }
                        }.foregroundStyle(confirm ? BruutColor.redText : BruutColor.text)
                            .listRowBackground(BruutColor.surface)
                    }
                }
                .bruutFormGround()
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
