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

/// Reps and rest for one exercise in a personal routine: the setup (or the
/// routine's default), the starting weight, a pause, and rest.
struct ProgressionSheet: View {
    let lift: Lift
    let editRest: Bool
    let scope: String
    let submit: String
    let commit: (Lift) -> Bool
    @State private var draft: ProgressionDraft
    @State private var failed = false
    @Environment(\.dismiss) private var dismiss

    init(lift: Lift, routineDefault: ProgressionSetup?, editRest: Bool, scope: String, submit: String,
         commit: @escaping (Lift) -> Bool) {
        self.lift = lift
        self.editRest = editRest
        self.scope = scope
        self.submit = submit
        self.commit = commit
        _draft = State(initialValue: ProgressionDraft(lift, routineDefault: routineDefault))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(lift.name).font(.headline)
                    Text(scope)
                    if let routine = draft.routineDefault {
                        Toggle("Use the routine’s setup", isOn: $draft.follows)
                            .accessibilityIdentifier("setupFollowsRoutine")
                        if draft.follows { Text(routine.summary).monospacedDigit() }
                    }
                    if let legacy = draft.legacy {
                        let same = draft.legacyExact ? " The setup shown does the same next workout." : ""
                        let name = legacy.kind == .paced ? "\(legacy.kind.title) · \(legacy.summary)" : legacy.summary
                        Text("Current rule: \(name). It keeps working until you change the setup below.\(same)")
                    }
                }
                if !draft.follows {
                    suggested
                    ProgressionControls(setup: $draft.setup, stepWords: ProgressionSetup.stepWords(for: lift),
                                        hasWeight: lift.equipment.hasWeight && lift.equipment != .assisted, unit: draft.unit)
                }
                if lift.equipment.hasWeight { startingWeight }
                Section {
                    let weight = draft.typedWeight ?? lift.today
                    ForEach(Array(draft.chosen.preview(for: lift, weight: weight).enumerated()), id: \.offset) { _, line in
                        Text(line).monospacedDigit()
                    }
                    Text("Miss a set and the same targets come back. A short, lighter or stopped workout never moves you up.")
                    Toggle("Repeat the current target until I resume", isOn: $draft.paused)
                        .accessibilityIdentifier("pauseProgression")
                } header: {
                    Text("Next workouts")
                }
                if editRest {
                    Section("Rest after each set") {
                        let preview = draft.restPreview
                        Text("\(preview.source.rawValue) · \(preview.seconds) seconds")
                        Stepper("\(draft.rest) seconds", value: Binding(get: { draft.rest }, set: {
                            draft.rest = $0
                            draft.restOrigin = .plan
                        }), in: 0...3600, step: 15)
                        .accessibilityIdentifier("liftRestSeconds")
                        if draft.restOrigin != .plan {
                            Button("Use exactly \(draft.rest) seconds") { draft.restOrigin = .plan }
                        } else {
                            Button("Use the suggested timer") { draft.restOrigin = .suggested }
                        }
                    }
                } else {
                    Text("Superset rest follows the pair.")
                }
                if failed { Text("The plan changed. Close and reopen this sheet to check it.") }
            }
            .navigationTitle("Reps and rest")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(submit) {
                        guard TrainingMode.canTrain, let change = draft.result, commit(change) else {
                            failed = true
                            return
                        }
                        dismiss()
                    }
                    .disabled(draft.result == nil)
                    .accessibilityIdentifier("saveRepStyle")
                }
            }
        }
        .bruutSheet([.large])
    }

    /// The suggested setup for this exercise, its one-line reason, and a
    /// button to take it. Only ever an offer: Apply still has to be tapped.
    private var suggested: some View {
        Section {
            let offer = draft.suggestion
            Text(offer.setup.summary).monospacedDigit()
                .accessibilityIdentifier("suggestedSetup")
            Text(offer.reason)
            if draft.setup == offer.setup, draft.acceptedSuggestion || draft.savedSetup == offer.setup {
                Text(draft.acceptedSuggestion ? "Chosen. \(submit) to keep it." : "This exercise already uses it.")
            } else {
                Button("Use this suggestion") { draft.useSuggestion() }
                    .accessibilityIdentifier("useSuggestedSetup")
            }
        } header: {
            Text("Suggested for this exercise")
        } footer: {
            Text("A suggestion only. Change any number below, or leave the exercise as it is.")
        }
    }

    private var startingWeight: some View {
        Section {
            let label = lift.equipment == .assisted ? "Assistance" : (lift.isPair ? "Weight per hand" : "Weight")
            TextField("\(label) in \(draft.unit.spoken)", text: $draft.weight)
                .keyboardType(.decimalPad)
                .accessibilityLabel("\(label) in \(draft.unit.spoken)")
                .accessibilityIdentifier("repStyleWeight")
            if draft.result == nil {
                Text("Check the unit, weight and available equipment.")
            }
        } header: {
            Text("Starting weight · \(draft.unit.symbol)")
        } footer: {
            Text("A new setup or starting weight begins at the fewest reps. Earlier workouts stay in your history.")
        }
    }
}

/// The routine-wide setup: every exercise without its own follows it.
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
        NavigationStack {
            Form {
                Section {
                    Toggle("Same setup for every exercise", isOn: $on)
                        .accessibilityIdentifier("routineSetupOn")
                    Text(on ? "Exercises without their own setup use this. Change one exercise in its Reps and rest."
                            : "Each exercise keeps its own rule.")
                }
                if on {
                    ProgressionControls(setup: $setup, stepWords: "your equipment’s next weight",
                                        hasWeight: true, unit: Units.current)
                    Section {
                        Toggle("Use for new routines", isOn: $remember)
                            .accessibilityIdentifier("routineSetupRemember")
                    } footer: {
                        Text("New routines start with this setup. Routines you already have stay as they are.")
                    }
                } else if let useSuggestions, !pending.isEmpty {
                    Section {
                        ForEach(pending) { lift in
                            let offer = SetupSuggestion.make(for: lift)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(lift.name).font(.subheadline.weight(.semibold))
                                Text(offer.setup.summary).monospacedDigit()
                                Text(offer.reason).font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        Button("Use these suggestions") {
                            useSuggestions()
                            dismiss()
                        }
                        .accessibilityIdentifier("routineUseSuggestions")
                    } header: {
                        Text("Suggested for each exercise")
                    } footer: {
                        Text("Each exercise without a setup takes its own suggestion. You can change any of them in its Reps and rest.")
                    }
                }
            }
            .navigationTitle("Routine progression")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") {
                        let value = on && setup.isValid ? setup : nil
                        if let value, remember {
                            ProgressionSetup.appDefault = value
                        } else if wasRemembered {
                            ProgressionSetup.appDefault = nil
                        }
                        commit(value)
                        dismiss()
                    }
                    .disabled(on && !setup.isValid)
                    .accessibilityIdentifier("routineSetupApply")
                }
            }
        }
        .bruutSheet([.large])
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
