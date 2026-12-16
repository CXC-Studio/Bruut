import SwiftUI

// MARK: - Build 19: one progression setup

/// The three numbers of a setup, with the ranges people pick most. Used by
/// the per-exercise sheet and the routine default sheet alike.
struct ProgressionControls: View {
    @Binding var setup: ProgressionSetup
    /// "+5 lb", "+2.5 kg", "next pair": what "Next step" means for this kit.
    let stepWords: String
    let hasWeight: Bool
    let unit: WeightUnit

    private struct Preset: Hashable {
        let title: String
        let low: Int
        let high: Int
    }

    private static let presets: [Preset] = [
        Preset(title: "8–12 reps", low: 8, high: 12), Preset(title: "10–12 reps", low: 10, high: 12),
        Preset(title: "10–15 reps", low: 10, high: 15), Preset(title: "12–15 reps", low: 12, high: 15),
        Preset(title: "5 reps, one target", low: 5, high: 5),
    ]

    var body: some View {
        Section {
            Stepper("Fewest reps · \(setup.low)", value: Binding(get: { setup.low }, set: { value in
                setup.low = min(100, max(1, value))
                if setup.high < setup.low { setup.high = setup.low }
            }), in: 1...100)
            .accessibilityIdentifier("setupLow")
            Stepper("Most reps · \(setup.high)", value: Binding(get: { setup.high }, set: { value in
                setup.high = min(100, max(1, value))
                if setup.low > setup.high { setup.low = setup.high }
            }), in: 1...100)
            .accessibilityIdentifier("setupHigh")
            Menu("Common ranges") {
                ForEach(Self.presets, id: \.self) { preset in
                    Button(preset.title) {
                        setup.low = preset.low
                        setup.high = preset.high
                    }
                }
            }
            .accessibilityIdentifier("setupPresets")
        } header: {
            Text("Rep range")
        } footer: {
            Text(setup.isFixed
                 ? "One target: \(setup.low) on every set. Fewest and most the same means weight goes up each time you hit it."
                 : "Start at \(setup.low) on every set and build to \(setup.high).")
        }
        if !setup.isFixed {
            Section("Each workout") {
                Stepper("Add \(setup.addReps) \(setup.addReps == 1 ? "rep" : "reps") a set",
                        value: $setup.addReps, in: 1...5)
                    .accessibilityIdentifier("setupAddReps")
            }
        }
        if hasWeight {
            Section {
                Picker("Add weight", selection: weightKey) {
                    Text("Next step · \(stepWords)").tag("step")
                    ForEach(choices, id: \.self) { key in
                        Text(Self.label(key)).tag(key)
                    }
                }
                .accessibilityIdentifier("setupAddWeight")
            } header: {
                Text(setup.isFixed ? "When you hit it" : "At \(setup.high) on every set")
            } footer: {
                Text("Snapped to what your equipment can load. The first step is always allowed; a bigger jump stops at 10%.")
            }
        }
    }

    /// "step", or "5|lb".
    private var weightKey: Binding<String> {
        Binding(get: {
            guard let amount = setup.addWeight, let unit = setup.unit else { return "step" }
            return Self.key(amount, unit)
        }, set: { key in
            let parts = key.split(separator: "|")
            guard parts.count == 2, let amount = Double(parts[0]), let unit = WeightUnit(rawValue: String(parts[1])) else {
                setup.addWeight = nil
                setup.unit = nil
                return
            }
            setup.addWeight = amount
            setup.unit = unit
        })
    }

    private var choices: [String] {
        var keys = ProgressionSetup.weightChoices(unit).map { Self.key($0, unit) }
        // An amount saved in the other unit stays listed until changed.
        if let amount = setup.addWeight, let saved = setup.unit, !keys.contains(Self.key(amount, saved)) {
            keys.append(Self.key(amount, saved))
        }
        return keys
    }

    private static func key(_ amount: Double, _ unit: WeightUnit) -> String { "\(Units.trim(amount))|\(unit.rawValue)" }

    private static func label(_ key: String) -> String {
        let parts = key.split(separator: "|")
        guard parts.count == 2 else { return key }
        return "+\(parts[0]) \(parts[1])"
    }
}

extension ProgressionSetup {
    /// What "Next step" adds for this lift now: "+5 lb", "+2.5 kg".
    @MainActor static func stepWords(for lift: Lift) -> String {
        let kit = Progression.kit(for: lift.equipment)
        guard let next = Progression.firstStep(from: lift.today, kit: kit) else {
            return lift.equipment == .dumbbell ? "next pair" : "one step"
        }
        return "+\(Units.gap(next, lift.today, kit.unit)) \(kit.unit.symbol)"
    }

    /// The rule played forward from today's weight, as the logger would
    /// open it after each workout where every set hits: "100 lb × 10 → 11
    /// → 12", then "Then 105 lb × 10". Read-only; nothing is scored.
    @MainActor func preview(for lift: Lift, weight: Int) -> [String] {
        guard isValid, (1...100).contains(lift.sets) else { return [] }
        let kit = Progression.kit(for: lift.equipment)
        let side = lift.unilateral
        let row = Progression.Numbers(weight: weight, reps: low, repsRight: side ? low : nil)
        var requested = Array(repeating: row, count: lift.sets)
        var reps = ["\(low)"]
        for _ in 0..<40 {
            guard let plan = Progression.styled(style, kit: kit, requested: requested, actual: requested),
                  let first = plan.sets.first else { break }
            if plan.sets == requested {
                let start = Progression.setupNumbers(weight: weight, reps: [low], kit: kit)
                return [reps.count > 1 ? "\(start) → " + reps.dropFirst().joined(separator: " → ") : start,
                        plan.reason ?? "Then the same targets."]
            }
            if first.weight != requested[0].weight {
                let start = Progression.setupNumbers(weight: weight, reps: [low], kit: kit)
                let climb = reps.count > 1 ? "\(start) → " + reps.dropFirst().joined(separator: " → ") : start
                return [climb, "Then \(Progression.setupNumbers(weight: first.weight, reps: [first.reps], kit: kit))"]
            }
            requested = plan.sets
            reps.append("\(first.reps)")
        }
        return ["\(Progression.setupNumbers(weight: weight, reps: [low], kit: kit)) → " + reps.dropFirst().joined(separator: " → ")]
    }
}

/// A separate draft so cancelling leaves the active and saved plans intact.
struct ProgressionDraft {
    let source: Lift
    let unit: WeightUnit
    let revision = UUID()
    let routineDefault: ProgressionSetup?
    /// One of the six older styles, shown until the lifter saves a setup.
    let legacy: RepStyle?
    let legacyExact: Bool
    private let startSetup: ProgressionSetup
    private let startPaused: Bool
    private let startFollows: Bool
    private let startWeight: String
    var follows: Bool
    var setup: ProgressionSetup
    var paused: Bool
    var weight: String
    var rest: Int
    var restOrigin: RestPolicy.Origin?
    /// The lifter tapped "Use this suggestion" (build 20). A lift with no
    /// rule opens on one target at its own reps, which can equal the
    /// suggestion: the tap is what makes saving write it.
    var acceptedSuggestion = false

    init(_ lift: Lift, routineDefault: ProgressionSetup?) {
        source = lift
        unit = Units.current
        self.routineDefault = routineDefault
        if let style = lift.repStyle {
            let mapped = ProgressionSetup.migrated(style)
            setup = mapped.setup
            paused = mapped.paused
            legacy = style.isSetup ? nil : style
            legacyExact = mapped.exact
            follows = routineDefault != nil && style.isSetup && ProgressionSetup(style) == routineDefault
        } else {
            let reps = min(100, max(1, lift.reps))
            setup = routineDefault ?? ProgressionSetup(low: reps, high: reps)
            paused = false
            legacy = nil
            legacyExact = true
            follows = routineDefault != nil
        }
        weight = (0...100_000).contains(lift.today) ? Units.number(lift.today, unit) : ""
        rest = lift.restSeconds
        restOrigin = lift.restOrigin
        startSetup = setup
        startPaused = paused
        startFollows = follows
        startWeight = weight
    }

    var chosen: ProgressionSetup { follows ? (routineDefault ?? setup) : setup }

    /// Untouched, a lift keeps the rule it has, including an older style
    /// or none: opening the sheet to change rest changes nothing else.
    private var untouched: Bool {
        setup == startSetup && paused == startPaused && follows == startFollows && weight == startWeight
            && !acceptedSuggestion
    }

    /// The suggested setup for this lift at the weight typed so far.
    var suggestion: SetupSuggestion.Result {
        SetupSuggestion.make(for: source, weight: source.equipment.hasWeight ? typedWeight : nil)
    }

    /// The setup the lift has saved now, when it is a build 19 setup.
    var savedSetup: ProgressionSetup? {
        guard let style = source.repStyle, style.isSetup else { return nil }
        return ProgressionSetup(style)
    }

    /// Takes the suggestion into the draft. Nothing is saved until Apply.
    mutating func useSuggestion() {
        setup = suggestion.setup
        follows = false
        acceptedSuggestion = true
    }

    var restPreview: RestPolicy.Selection {
        var lift = source
        lift.restSeconds = rest
        lift.restOrigin = restOrigin
        return WorkoutSession.baseRest(for: lift)
    }

    var typedWeight: Int? {
        guard source.equipment.hasWeight else { return source.today }
        guard let mark = Units.typed(weight, unit), mark >= 0, mark <= 9999 else { return nil }
        return Units.pounds(mark, unit)
    }

    var result: Lift? {
        guard unit == Units.current, (0...3600).contains(rest) || rest == source.restSeconds else { return nil }
        var edited: Lift
        if untouched {
            edited = source
        } else {
            guard chosen.isValid, let pounds = typedWeight else { return nil }
            var style = chosen.style
            if paused { style.paused = true }
            guard let made = source.choosingStyle(style, weight: pounds, unit: unit, revision: revision) else { return nil }
            edited = made
        }
        edited.restOrigin = restOrigin
        edited.restSeconds = rest
        return edited
    }
}

/// The setup's ladder (t-prog's "If every set lands"): the lift's next
/// workouts as the engine plays the rule forward from the weight given, each
/// one with every set hit. The first is where the setup starts. Read-only.
enum TrnLadder {
    struct Step: Hashable {
        let weight: Int
        let reps: Int
    }

    static func steps(_ setup: ProgressionSetup, paused: Bool, lift: Lift, weight: Int, count: Int = 4) -> [Step] {
        guard setup.isValid, (1...100).contains(lift.sets), count > 0 else { return [] }
        let kit = Progression.kit(for: lift.equipment)
        let row = Progression.Numbers(weight: weight, reps: setup.low, repsRight: lift.unilateral ? setup.low : nil)
        var requested = Array(repeating: row, count: lift.sets)
        var out = [Step(weight: weight, reps: setup.low)]
        guard !paused else { return out }
        while out.count < count {
            guard let plan = Progression.styled(setup.style, kit: kit, requested: requested, actual: requested),
                  let first = plan.sets.first, plan.sets != requested else { break }
            out.append(Step(weight: first.weight, reps: first.reps))
            requested = plan.sets
        }
        return out
    }
}

/// The setup's controls on a page (t-prog): the common ranges as chips,
/// then fewest reps, most reps, reps to add and weight to add as steppers.
struct TrnSetupControls: View {
    @Binding var setup: ProgressionSetup
    let hasWeight: Bool
    let unit: WeightUnit
    @Environment(\.trnMetrics) private var k
    @Environment(\.dynamicTypeSize) private var type

    private static let presets: [(title: String, low: Int, high: Int)] = [
        ("8–12", 8, 12), ("10–12", 10, 12), ("10–15", 10, 15), ("12–15", 12, 15), ("5 reps", 5, 5),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(Self.presets, id: \.title) { p in
                        TrnChip(text: p.title, on: setup.low == p.low && setup.high == p.high, id: "preset-\(p.low)-\(p.high)") {
                            setup.low = p.low
                            setup.high = p.high
                        }
                    }
                }
                .padding(.horizontal, k.gutter)
            }
            .scrollIndicators(.hidden)
            .accessibilityIdentifier("setupPresets")
            VStack(spacing: 0) {
                line("Fewest reps") {
                    TrnStepper(value: "\(setup.low)", canDown: setup.low > 1, canUp: setup.low < 100,
                               label: "Fewest reps", id: "setupLow",
                               down: { setup.low = max(1, setup.low - 1) },
                               up: {
                                   setup.low = min(100, setup.low + 1)
                                   if setup.high < setup.low { setup.high = setup.low }
                               })
                }
                line("Most reps") {
                    TrnStepper(value: "\(setup.high)", canDown: setup.high > 1, canUp: setup.high < 100,
                               label: "Most reps", id: "setupHigh",
                               down: {
                                   setup.high = max(1, setup.high - 1)
                                   if setup.low > setup.high { setup.low = setup.high }
                               },
                               up: { setup.high = min(100, setup.high + 1) })
                }
                if !setup.isFixed {
                    line("Reps to add", last: !hasWeight) {
                        TrnStepper(value: "+\(setup.addReps)", canDown: setup.addReps > 1, canUp: setup.addReps < 5,
                                   label: "Reps to add each workout", id: "setupAddReps",
                                   down: { setup.addReps = max(1, setup.addReps - 1) },
                                   up: { setup.addReps = min(5, setup.addReps + 1) })
                    }
                }
                if hasWeight {
                    let options = weightOptions
                    let i = options.firstIndex(of: current) ?? 0
                    line(setup.isFixed ? "Weight to add" : "Then add", last: true) {
                        TrnStepper(value: current.map { "+\(Units.trim($0.amount))" } ?? "Next",
                                   unit: current?.unit.symbol ?? "step",
                                   canDown: i > 0, canUp: i < options.count - 1,
                                   label: "Weight to add", id: "setupAddWeight",
                                   down: { choose(options[max(0, i - 1)]) },
                                   up: { choose(options[min(options.count - 1, i + 1)]) })
                    }
                }
            }
            .padding(.horizontal, k.gutter)
            .padding(.top, 4)
        }
    }

    private struct Amount: Hashable {
        let amount: Double
        let unit: WeightUnit
    }

    private var current: Amount? {
        guard let a = setup.addWeight, let u = setup.unit else { return nil }
        return Amount(amount: a, unit: u)
    }

    /// The equipment's next step, then the amounts people pick; one saved
    /// in the other unit stays listed until changed.
    private var weightOptions: [Amount?] {
        var list: [Amount?] = [nil] + ProgressionSetup.weightChoices(unit).map { Amount(amount: $0, unit: unit) }
        if let current, !list.contains(current) { list.append(current) }
        return list
    }

    private func choose(_ a: Amount?) {
        setup.addWeight = a?.amount
        setup.unit = a?.unit
    }

    private func line<C: View>(_ title: String, last: Bool = false, @ViewBuilder control: () -> C) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(BruutFont.text(15, .semibold, type))
                .foregroundStyle(BruutColor.text)
                .lineLimit(2)
            Spacer(minLength: 8)
            control()
        }
        .frame(minHeight: k.row2)
        .overlay(alignment: .bottom) { if !last { Rectangle().fill(BruutColor.hair).frame(height: 1) } }
    }
}

/// The ladder on its card: Next, Then, Then, Then; a heavier step in green.
struct TrnLadderCard: View {
    let steps: [TrnLadder.Step]
    let lift: Lift
    @Environment(\.trnMetrics) private var k
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let kit = Progression.kit(for: lift.equipment)
        let weighted = lift.equipment.hasWeight && lift.equipment != .bodyweight
        VStack(alignment: .leading, spacing: 8) {
            TrnLabel(text: "If every set lands", note: weighted ? kit.unit.symbol + (lift.isPair ? " each" : "") : "")
            let columns = Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .leading),
                                count: type.isAccessibilitySize ? 2 : 4)
            LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                ForEach(Array(steps.enumerated()), id: \.offset) { i, s in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(i == 0 ? "Next" : "Then")
                            .font(BruutFont.text(11, .medium, type))
                            .foregroundStyle(BruutColor.grey2)
                        HStack(alignment: .firstTextBaseline, spacing: 2) {
                            Text(weighted ? Units.number(s.weight, kit.unit) : "\(s.reps)")
                                .font(BruutFont.wide(17, type))
                                .tracking(-0.5)
                                .foregroundStyle(i > 0 && s.weight > steps[i - 1].weight ? BruutColor.green : BruutColor.text)
                            Text(weighted ? "× \(s.reps)" : "reps")
                                .font(BruutFont.text(13, .semibold, type))
                                .foregroundStyle(BruutColor.grey2)
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .monospacedDigit()
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            if steps.count == 1 {
                Text("Held: the same targets each time.")
                    .font(BruutFont.text(13, .medium, type))
                    .foregroundStyle(BruutColor.grey2)
            }
        }
        .padding(.top, k.pad - 2)
        .padding(.bottom, k.pad)
        .padding(.horizontal, k.pad)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bruutSurface()
        .padding(.horizontal, k.gutter)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("setupLadder")
    }
}

/// A toggle row on a Train page.
struct TrnToggleRow: View {
    let title: String
    var sub: String = ""
    @Binding var isOn: Bool
    var id: String
    var last = false
    @Environment(\.trnMetrics) private var k
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        Toggle(isOn: Binding(get: { isOn }, set: { Feel.play(.tick); isOn = $0 })) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(BruutFont.text(15, .semibold, type))
                    .foregroundStyle(BruutColor.text)
                if !sub.isEmpty {
                    Text(sub)
                        .font(BruutFont.text(13, .medium, type))
                        .foregroundStyle(BruutColor.grey2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .tint(BruutColor.green)
        .frame(minHeight: k.row2)
        .padding(.vertical, 4)
        .overlay(alignment: .bottom) { if !last { Rectangle().fill(BruutColor.hair).frame(height: 1) } }
        .padding(.horizontal, k.gutter)
        .accessibilityIdentifier(id)
    }
}

/// Reps and rest for one exercise in a personal routine (t-prog, a page):
/// the setup or the routine's, the ladder it makes, the starting weight, a
/// hold, and rest.
struct ProgressionSheet: View {
    let lift: Lift
    let editRest: Bool
    let scope: String
    let submit: String
    let commit: (Lift) -> Bool
    @State private var draft: ProgressionDraft
    @State private var failed = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type

    init(lift: Lift, routineDefault: ProgressionSetup?, editRest: Bool, scope: String, submit: String,
         commit: @escaping (Lift) -> Bool) {
        self.lift = lift
        self.editRest = editRest
        self.scope = scope
        self.submit = submit
        self.commit = commit
        _draft = State(initialValue: ProgressionDraft(lift, routineDefault: routineDefault))
    }

    /// The controls show what the lift will follow; a change makes it its own.
    private var setup: Binding<ProgressionSetup> {
        Binding(get: { draft.chosen }, set: { value in
            draft.setup = value
            draft.follows = false
        })
    }

    var body: some View {
        let weight = draft.typedWeight ?? lift.today
        let now = lift.equipment.hasWeight && lift.today > 0
            ? "\(lift.sets) sets · now \(lift.weightText(lift.today)) × \(lift.reps)" : "\(lift.sets) sets · now \(lift.reps) reps"
        TrnPage(title: lift.name, action: submit, actionEnabled: draft.result != nil, actionID: "saveRepStyle", onAction: {
            guard TrainingMode.canTrain, let change = draft.result, commit(change) else {
                Feel.play(.nope)
                failed = true
                return
            }
            Feel.play(.done)
            dismiss()
        }) {
            TrnTitle(label: "Progression", title: lift.name)
            TrnNote(text: now, size: 15, color: BruutColor.grey1)
                .padding(.top, 8)
            if let legacy = draft.legacy {
                let name = legacy.kind == .paced ? "\(legacy.kind.title) · \(legacy.summary)" : legacy.summary
                TrnNote(text: "Now: \(name). It keeps working until you change it.")
                    .padding(.top, 6)
            }
            TrnSetupControls(setup: setup, hasWeight: lift.equipment.hasWeight && lift.equipment != .assisted, unit: draft.unit)
                .padding(.top, 14)
            if lift.equipment.hasWeight && lift.equipment != .assisted && draft.chosen.addWeight == nil {
                TrnNote(text: "Next step is \(ProgressionSetup.stepWords(for: lift)) for this lift.")
                    .padding(.top, 6)
            }
            TrnLadderCard(steps: TrnLadder.steps(draft.chosen, paused: draft.paused, lift: lift, weight: weight), lift: lift)
                .padding(.top, 12)
            routineLine
                .padding(.top, 12)
            suggestion
            TrnSection(title: "More")
            VStack(spacing: 0) {
                if lift.equipment.hasWeight { startingWeight }
                TrnToggleRow(title: "Hold", sub: "Repeat the current target until you turn this off.",
                             isOn: $draft.paused, id: "pauseProgression", last: !editRest)
                if editRest { rest }
            }
            .padding(.top, 4)
            TrnNote(text: "Miss a set and the same targets come back. A short, lighter or stopped workout never moves you up. "
                    + scope)
                .padding(.top, 12)
            if failed {
                TrnNote(text: "The plan changed. Go back and open this again.", color: BruutColor.redText)
                    .padding(.top, 8)
            }
        }
    }

    /// "Use the routine’s setting", or that it already is.
    @ViewBuilder
    private var routineLine: some View {
        if let routine = draft.routineDefault {
            if draft.follows {
                TrnNote(text: "This is the routine’s setting: \(TrnWords.rule(routine)).")
                    .accessibilityIdentifier("setupFollowsRoutine")
            } else {
                Button {
                    Feel.play(.tick)
                    draft.follows = true
                } label: {
                    Text("Use the routine’s setting")
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(BruutColor.grey1)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("setupFollowsRoutine")
            }
        }
    }

    /// The suggested setup for this exercise and its reason, with Use it.
    /// Only ever an offer: Save still has to be tapped.
    @ViewBuilder
    private var suggestion: some View {
        let offer = draft.suggestion
        let taken = draft.chosen == offer.setup && (draft.acceptedSuggestion || draft.savedSetup == offer.setup)
        if !taken {
            VStack(alignment: .leading, spacing: 4) {
                TrnLabel(text: "Suggested")
                Text(TrnWords.rule(offer.setup))
                    .font(BruutFont.text(15, .semibold, type))
                    .foregroundStyle(BruutColor.text)
                    .accessibilityIdentifier("suggestedSetup")
                Text(offer.reason)
                    .font(BruutFont.text(13, .medium, type))
                    .foregroundStyle(BruutColor.grey2)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Use it") {
                    Feel.play(.tick)
                    draft.useSuggestion()
                }
                .buttonStyle(BruutPillStyle())
                .frame(minHeight: 44)
                .accessibilityIdentifier("useSuggestedSetup")
            }
            .trnCard()
            .padding(.top, 12)
        }
    }

    private var startingWeight: some View {
        let label = lift.equipment == .assisted ? "Assistance" : (lift.isPair ? "Weight per hand" : "Starting weight")
        return HStack(spacing: 12) {
            Text(label)
                .font(BruutFont.text(15, .semibold, type))
                .foregroundStyle(BruutColor.text)
            Spacer(minLength: 8)
            TextField("0", text: $draft.weight)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .font(BruutFont.wide(17, type))
                .foregroundStyle(draft.result == nil ? BruutColor.redText : BruutColor.text)
                .tint(BruutColor.red)
                .frame(maxWidth: 110, minHeight: 44)
                .accessibilityLabel("\(label) in \(draft.unit.spoken)")
                .accessibilityIdentifier("repStyleWeight")
            Text(draft.unit.symbol)
                .font(BruutFont.text(13, .semibold, type))
                .foregroundStyle(BruutColor.grey2)
        }
        .frame(minHeight: TrnMetrics(m: .phone).row2)
        .overlay(alignment: .bottom) { Rectangle().fill(BruutColor.hair).frame(height: 1) }
        .padding(.horizontal, TrnMetrics(m: .phone).gutter)
    }

    private var rest: some View {
        let preview = draft.restPreview
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Rest")
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                    Text(draft.restOrigin == .plan ? "Exactly this" : "\(preview.source.rawValue) · \(preview.seconds) s")
                        .font(BruutFont.text(13, .medium, type))
                        .foregroundStyle(BruutColor.grey2)
                }
                Spacer(minLength: 8)
                TrnStepper(value: TimeInterval(draft.rest).clock, canDown: draft.rest > 0, canUp: draft.rest < 3600,
                           label: "Rest after each set", id: "liftRestSeconds",
                           down: { draft.rest = max(0, draft.rest - 15); draft.restOrigin = .plan },
                           up: { draft.rest = min(3600, draft.rest + 15); draft.restOrigin = .plan })
            }
            .frame(minHeight: TrnMetrics(m: .phone).row2)
            Button {
                Feel.play(.tick)
                draft.restOrigin = draft.restOrigin == .plan ? .suggested : .plan
            } label: {
                Text(draft.restOrigin == .plan ? "Use the suggested timer" : "Use exactly \(TimeInterval(draft.rest).clock)")
                    .font(BruutFont.text(13, .semibold, type))
                    .foregroundStyle(BruutColor.grey1)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, TrnMetrics(m: .phone).gutter)
    }
}

/// The routine-wide setup (t-prog for the routine): every exercise without
/// its own follows it.
struct RoutineProgressionSheet: View {
    let commit: (ProgressionSetup?) -> Void
    /// The routine's exercises that have no rule of their own yet, and
    /// what taking each one's suggestion does (build 20).
    let pending: [Lift]
    let useSuggestions: (() -> Void)?
    @State private var on: Bool
    @State private var setup: ProgressionSetup
    @State private var remember: Bool
    private let wasRemembered: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type

    init(initial: ProgressionSetup?, lifts: [Lift] = [], useSuggestions: (() -> Void)? = nil,
         commit: @escaping (ProgressionSetup?) -> Void) {
        self.commit = commit
        pending = lifts.filter { $0.repStyle == nil }
        self.useSuggestions = useSuggestions
        let saved = ProgressionSetup.appDefault
        _on = State(initialValue: initial != nil)
        _setup = State(initialValue: initial ?? saved ?? .starter)
        let remembered = initial != nil && initial == saved
        _remember = State(initialValue: remembered)
        wasRemembered = remembered
    }

    var body: some View {
        TrnPage(title: "Progression", action: "Done", actionEnabled: !on || setup.isValid, actionID: "routineSetupApply",
                onAction: {
                    let value = on && setup.isValid ? setup : nil
                    if let value, remember {
                        ProgressionSetup.appDefault = value
                    } else if wasRemembered {
                        ProgressionSetup.appDefault = nil
                    }
                    Feel.play(.done)
                    commit(value)
                    dismiss()
                }) {
            TrnTitle(label: "Progression", title: "Every lift")
            TrnNote(text: on ? "Lifts without their own setting follow this one." : "Each lift keeps its own rule.",
                    size: 15, color: BruutColor.grey1)
                .padding(.top, 8)
            TrnToggleRow(title: "One setting for every lift", isOn: $on, id: "routineSetupOn", last: true)
                .padding(.top, 8)
            if on {
                TrnSetupControls(setup: $setup, hasWeight: true, unit: Units.current)
                    .padding(.top, 12)
                TrnToggleRow(title: "Use for new routines", sub: "Routines you have stay as they are.",
                             isOn: $remember, id: "routineSetupRemember", last: true)
                    .padding(.top, 12)
            } else if let useSuggestions, !pending.isEmpty {
                TrnSection(title: "Suggested", note: TrnWords.lifts(pending.count))
                VStack(spacing: 0) {
                    ForEach(Array(pending.enumerated()), id: \.offset) { i, lift in
                        let offer = SetupSuggestion.make(for: lift)
                        TrnRow(title: lift.name, sub: TrnWords.rule(offer.setup), chevron: false, last: i == pending.count - 1) {
                            BruutLiftIcon(key: BruutIcons.key(lift: lift.name), size: 22, color: BruutColor.grey1)
                        }
                    }
                }
                .padding(.top, 4)
                Button("Use these") {
                    Feel.play(.tick)
                    useSuggestions()
                    dismiss()
                }
                .buttonStyle(BruutKeyStyle(height: 48))
                .padding(.horizontal, TrnMetrics(m: .phone).gutter)
                .padding(.top, 12)
                .accessibilityIdentifier("routineUseSuggestions")
            }
        }
    }
}

extension Lift {
    /// The routine's setup written onto a lift that follows it: one with no
    /// rule of its own, or one still on the routine's previous setup. Any
    /// other rule is the lifter's override and stays. A lift the setup
    /// can't apply to (an unowned pair, say) keeps what it has.
    func following(_ setup: ProgressionSetup?, previous: ProgressionSetup?) -> Lift {
        guard let setup, setup.isValid else { return self }
        let follows: Bool
        if let style = repStyle {
            follows = style.isSetup && previous != nil && ProgressionSetup(style) == previous
        } else {
            follows = true
        }
        guard follows, (1...100).contains(sets) else { return self }
        var style = setup.style
        if repStyle?.paused == true { style.paused = true }
        return choosingStyle(style, weight: today, unit: Units.current) ?? self
    }

    /// The suggested setup written onto a lift that has no rule of its own
    /// (build 20). A lift with a rule keeps it, and so does one the
    /// suggestion cannot apply to (an unowned pair, say).
    func takingSuggestion() -> Lift {
        guard repStyle == nil, (1...100).contains(sets) else { return self }
        let offer = SetupSuggestion.make(for: self)
        guard offer.setup.isValid else { return self }
        return choosingStyle(offer.setup.style, weight: today, unit: Units.current) ?? self
    }

    /// True when the lift's rule is the routine's setup.
    func follows(_ setup: ProgressionSetup?) -> Bool {
        guard let setup, let style = repStyle, style.isSetup else { return false }
        return ProgressionSetup(style) == setup
    }
}
