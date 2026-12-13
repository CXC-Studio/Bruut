import SwiftUI

/// Water's settings as rows, for Settings' Water group and the tracker's
/// settings sheet: the daily goal (a stepper, or tap the number to type
/// one), the unit, your drink, and saving to Apple Health. The caller
/// draws the card around them.
struct WaterSettingsRows: View {
    @AppStorage(TrainingMode.key, store: TrainingMode.store) private var eligibility = ""
    private var canConnect: Bool {
        _ = eligibility
        return ExternalAccess.adultConfirmed
    }
    @State private var water = WaterStore.shared
    @State private var typingGoal = false
    @State private var goalDraft = ""
    /// Waiting on Apple's permission sheet.
    @State private var enabling = false
    @State private var choosingDrink = false
    @State private var tileStyles = HomeTileStyles.shared

    /// The goal's limits in the display unit, inside `WaterStore.goalRange`.
    private var goalRange: ClosedRange<Double> {
        let unit = water.unit
        let low = unit.amount(fromMilliliters: WaterStore.goalRange.lowerBound).rounded(.up)
        let high = unit.amount(fromMilliliters: WaterStore.goalRange.upperBound).rounded(.down)
        return low...max(low, high)
    }

    private var goalStep: Double { water.unit == .ounces ? 4 : 100 }

    private var goalBinding: Binding<Double> {
        Binding {
            water.unit.rounded(water.goalMilliliters)
        } set: { value in
            water.setGoal(value)
        }
    }

    private var unitBinding: Binding<WaterUnit> {
        Binding {
            water.unit
        } set: { unit in
            water.setUnit(unit)
        }
    }

    private var healthBinding: Binding<Bool> {
        Binding {
            enabling || water.healthStatus == .on || water.healthStatus == .denied
        } set: { on in
            if on {
                enabling = true
                Task {
                    await water.enableHealthSync()
                    enabling = false
                }
            } else {
                water.disableHealthSync()
            }
        }
    }

    private var healthSub: String {
        switch water.healthStatus {
        case .off: "Turning this on can send water logged earlier today to Apple Health. Check for duplicates after edits."
        case .on: "Bruut tries to sync drinks. Check edits and deletions in Apple Health."
        case .denied: "Water sharing is unavailable. Check write permissions in Apple Health."
        case .unavailable: "Apple Health isn't available on this device. Water stays in Bruut."
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Row {
                TitleSub(title: "Daily goal", sub: "Optional personal setting")
            } trailing: {
                HStack(spacing: Space.g2) {
                    Button {
                        goalDraft = water.hasGoal ? WaterEntrySheet.text(for: water.unit.rounded(water.goalMilliliters), unit: water.unit) : ""
                        typingGoal = true
                    } label: {
                        Text(water.goalText)
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .fixedSize()
                            .padding(.horizontal, Space.g3)
                            .frame(minHeight: 32)
                            .background(Sprint.s2, in: .capsule)
                            .hitSlop44()
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(water.hasGoal ? "Daily goal, \(water.unit.spoken(water.goalMilliliters))" : "Daily goal off")
                    .accessibilityHint("Type a new goal")
                    .accessibilityIdentifier("waterGoalField")

                    if water.hasGoal {
                        Stepper("Daily goal", value: goalBinding, in: goalRange, step: goalStep)
                            .labelsHidden()
                            .fixedSize()
                            .accessibilityIdentifier("waterGoalStepper")
                    }
                }
            }

            Row {
                Text("Unit").tTitle()
            } trailing: {
                SegmentedTrack(options: WaterUnit.allCases, selected: water.unit, title: { $0.label },
                               identifier: { "waterUnit-\($0.rawValue)" }, label: "Unit") { unit in
                    unitBinding.wrappedValue = unit
                }
                .frame(width: 128)
                .accessibilityIdentifier("waterUnit")
            }

            Button { choosingDrink = true } label: {
                HStack(spacing: Space.g2) {
                    TitleSub(title: "Your drink", sub: "What every one-tap add logs: Water, Home, widgets and Control Centre")
                    Spacer(minLength: Space.g2)
                    Text(water.drinkText)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.white)
                        .lineLimit(1)
                        .fixedSize()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Sprint.faint)
                }
                .padding(.vertical, Space.g3)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .overlay(alignment: .bottom) { BoardRule() }
            .accessibilityIdentifier("waterQuickAdd")

            Row {
                TitleSub(title: "Home tile", sub: "How Water looks on Home")
            } trailing: {
                SegmentedTrack(options: WaterTileStyle.allCases, selected: tileStyles.water, title: { $0.title },
                               identifier: { "waterTile-\($0.rawValue)" }, label: "Home tile") { style in
                    tileStyles.setWater(style)
                }
                .frame(width: 196)
                .accessibilityIdentifier("waterTileStyle")
            }

            if canConnect {
                Toggle(isOn: healthBinding) {
                    VStack(alignment: .leading, spacing: Space.g1) {
                        Text("Save water to Apple Health").tTitle()
                        HStack(alignment: .firstTextBaseline, spacing: Space.g1) {
                            if water.healthStatus == .denied {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(Sprint.warning)
                                    .accessibilityHidden(true)
                            }
                            Text(healthSub).tSub()
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .tint(Sprint.done)
                .disabled(water.healthStatus == .unavailable || enabling)
                .padding(.vertical, Space.g3)
                .accessibilityIdentifier("waterHealth")
            }
        }
        .sheet(isPresented: $choosingDrink) { YourDrinkSheet() }
        .alert("Daily goal", isPresented: $typingGoal) {
            TextField(water.unit.label, text: $goalDraft)
                .keyboardType(.decimalPad)
            Button("Save") {
                if let value = WaterEntrySheet.parse(goalDraft), goalRange.contains(value) { water.setGoal(value) }
            }
            .disabled(!goalRange.contains(WaterEntrySheet.parse(goalDraft) ?? 0))
            if water.hasGoal {
                Button("Turn off goal") { water.clearGoal() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Use your own value in \(water.unit == .ounces ? "ounces" : "milliliters"). The entry limits of \(Int(goalRange.lowerBound)) to \(Int(goalRange.upperBound)) are software limits, not a recommended intake.")
        }
    }
}

/// The tracker's settings control opens this: the same rows as Settings.
struct WaterSettingsSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                WaterSettingsRows()
                    .padding(.horizontal, 14)
                    .boardCard()
                    .padding(.horizontal, Space.gutter)
                    .padding(.top, Space.g2)
                    .padding(.bottom, Space.g6)
            }
            .scrollIndicators(.hidden)
            .navigationTitle("Water settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("waterSettingsDone")
                }
            }
        }
        .bruutSheet([.medium, .large])
    }
}
