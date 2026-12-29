import SwiftUI

// The two strength calculators: your one-rep max with the weights around
// it, and your strength score.

// MARK: - One-rep max

struct MaxCalcPage: View {
    @State private var input = CalcInput.known()
    @State private var editing: CalcField?
    @State private var lifts: [BodyNumbers.BestSet] = []
    @State private var lift = ""
    @State private var percent = 85
    /// The picked lift's goal on its own page: the name it's saved under
    /// and the best estimate it starts from. Nil where that page has none.
    @State private var goalLift: (name: String, best: Int)?
    @State private var confirmsGoal = false
    @AppStorage(LiftGoal.key) private var savedGoal = Data()
    @State private var m = BruutMetrics.phone
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let fields: [CalcField] = [.load, .reps]

    var body: some View {
        let max = input.oneRepMax
        let unit = input.liftUnit
        CalcPage(kind: .max, result: max.map { "One-rep max \(CalcInput.lifted($0.epley, unit)) \(unit.symbol)" }, fields: Self.fields, input: $input, editing: $editing, m: $m) {
            if lifts.count > 1 {
                CalcChoice(label: "Lift", options: lifts.map { ($0.lift, $0.lift.hasPrefix("Bench") ? "Bench" : $0.lift) },
                           selected: Binding(get: { lift }, set: { pick($0) }), identifier: { "maxLift-\($0)" }, m: m)
            }
            CalcResult(label: "Estimated one-rep max", value: max.map { CalcInput.lifted($0.epley, unit) }, unit: unit.symbol, caption: caption(max),
                       identifier: "maxResult", m: m)
            BruutSectionHeader(title: "Your set")
                .padding(.top, m.prgSectionTop)
            CalcFields(fields: Self.fields, input: $input, editing: $editing, m: m)
                .padding(.top, 4)
            if let max {
                percents(max, unit: unit)
                    .padding(.top, 20)
                if let made = offer(max, unit) {
                    goalKey(made, text: goalText(max, unit))
                        .padding(.top, m.gap)
                }
            }
            DisclosureGroup("Formula notes") {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Epley uses weight × (1 + reps ÷ 30). A single rep shows the weight you lifted.")
                    if let max, let reps = input.reps, reps > 1 {
                        Text("Brzycki estimates \(CalcInput.lifted(max.brzycki, unit)) \(unit.symbol) for the same set.")
                    }
                }
                .font(.subheadline)
                .foregroundStyle(BruutColor.grey1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 8)
            }
            .tint(BruutColor.text)
            .padding(.top, 16)
        }
        .onAppear {
            guard lifts.isEmpty else { return }
            lifts = CalcFacts.lifts()
            if let first = lifts.first(where: { $0.lift.hasPrefix("Bench") }) ?? lifts.first { pick(first.lift) }
            if input.values[.reps] == nil { input.values[.reps] = 5 }
        }
    }

    private func caption(_ max: OneRepMax?) -> String {
        guard max != nil else { return "Enter a weight and reps" }
        guard let reps = input.reps else { return "" }
        if reps == 1 { return "What you lifted" }
        return "\(input.text(.load) ?? "") \(input.liftUnit.symbol) × \(reps) · Epley formula"
    }

    /// Opens on a lift's best recent set.
    private func pick(_ name: String) {
        guard let best = lifts.first(where: { $0.lift == name }) else { return }
        lift = name
        goalLift = LiftPage.goalLift(named: name == "Squat" ? MainLift.squat.exercise : name, now: HomeDemo.now)
        editing = nil
        input.values[.load] = Units.value(best.weight, input.liftUnit)
        input.values[.reps] = Double(min(OneRepMax.reps.upperBound, best.reps))
    }

    private func step(_ unit: WeightUnit) -> Double { unit == .kg ? KiloKit.barStep : 5 }

    /// About 5% over today's estimate.
    private func goal(_ max: OneRepMax, _ unit: WeightUnit) -> Double { max.load(105, step: step(unit)) }

    private func goalText(_ max: OneRepMax, _ unit: WeightUnit) -> String {
        "\(Units.trim(goal(max, unit))) \(unit.symbol)"
    }

    // MARK: The goal

    /// The goal these numbers make for the picked lift; nil with no lift,
    /// or when they don't beat its best estimate.
    private func offer(_ max: OneRepMax, _ unit: WeightUnit) -> LiftGoal? {
        guard let goalLift else { return nil }
        return LiftGoal.offered(lift: goalLift.name, best: goalLift.best, target: Units.pounds(goal(max, unit), unit), date: .now)
    }

    /// "Make 285 lb my bench goal": the goal the lift's page shows. There
    /// is one lift goal, so replacing one asks first.
    private func goalKey(_ offer: LiftGoal, text: String) -> some View {
        let saved = LiftGoal.read(savedGoal)
        let word = lift.hasPrefix("Bench") ? "bench" : lift.lowercased()
        return CalcKey(title: "Make \(text) my \(word) goal", doneTitle: "Goal set",
                       done: saved?.name == offer.name && saved?.target == offer.target, identifier: "maxGoal", m: m) {
            if saved == nil { save(offer) } else { confirmsGoal = true }
        }
        .confirmationDialog("Replace your goal?", isPresented: $confirmsGoal, titleVisibility: .visible) {
            Button("Replace goal") { save(offer) }
                .accessibilityIdentifier("maxGoalReplace")
            Button("Cancel", role: .cancel) {}
        } message: {
            if let saved {
                Text("Saving replaces your \(ProgressInk.name(saved.name)) goal of \(Units.text(saved.target)).")
            }
        }
    }

    private func save(_ offer: LiftGoal) {
        guard let data = try? JSONEncoder().encode(offer) else { return }
        savedGoal = data
    }

    // MARK: Percentages

    /// The weights under the max, and how to load the picked one.
    private func percents(_ max: OneRepMax, unit: WeightUnit) -> some View {
        PrgCard(m: m) {
            PrgCardLabel(label: "Percent of max")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: type.isAccessibilitySize ? 2 : 3), spacing: 6) {
                ForEach(OneRepMax.percents, id: \.self) { p in
                    percentKey(p, weight: Units.trim(max.load(p, step: step(unit))), unit: unit)
                }
            }
            .padding(.top, 10)
            loading(max.load(percent, step: step(unit)), unit: unit)
                .padding(.top, 14)
        }
    }

    private func percentKey(_ p: Int, weight: String, unit: WeightUnit) -> some View {
        let on = p == percent
        let reps = BodyMath.reps(atPercent: Double(p))
        return Button {
            guard !on else { return }
            Feel.selection()
            withAnimation(BruutSpring.pick(BruutSpring.fade, reduceMotion: reduceMotion)) { percent = p }
        } label: {
            VStack(spacing: 1) {
                Text(weight)
                    .font(BruutFont.wide(m.small ? 15 : 17, type))
                    .tracking(-0.5)
                    .foregroundStyle(on ? BruutColor.ink : BruutColor.text)
                Text("\(p)% · ×\(reps)")
                    .font(BruutFont.text(11, .semibold, type))
                    .foregroundStyle(on ? BruutColor.grey3 : BruutColor.grey2)
                    .monospacedDigit()
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(on ? BruutColor.text : BruutColor.raised))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(on ? BruutColor.text : BruutColor.rim2, lineWidth: 1)
            }
            .contentShape(.rect)
        }
        .buttonStyle(PrgRowButtonStyle())
        .accessibilityLabel("\(p) percent, \(weight) \(unit.spoken), about \(reps) reps")
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("pct-\(p)")
    }

    /// "45 + 45 + 2.5 a side" on your bar, with the bar drawn as the logger
    /// draws it. Picking another percent slides the plates on and off.
    private func loading(_ weight: Double, unit: WeightUnit) -> some View {
        let total = Units.pounds(weight, unit)
        let side = Loading.perSide(total)
        let fits = total >= Loading.barPounds && side.left == 0
        let plates = !fits ? "Doesn’t fit your plates" : side.list.isEmpty ? "Just the bar" : "\(Plates.line(side.list)) a side"
        return HStack(spacing: 12) {
            if fits, side.list.count <= PlateStack.maxPerSide, !type.isAccessibilitySize {
                BarbellLoadView(perSide: side.list, barWeight: Int(Loading.bar),
                                bar: LiftBar.home(Loading.bar, Loading.unit).type ?? .standard, animated: !reduceMotion)
                    .frame(width: 96, height: 74)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("\(Units.trim(weight)) \(unit.symbol) · \(percent)%")
                    .font(BruutFont.wide(17, type))
                    .foregroundStyle(BruutColor.text)
                Text(plates)
                    .font(BruutFont.text(15, .semibold, type))
                .foregroundStyle(fits ? BruutColor.text : BruutColor.grey1)
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Units.trim(weight)) \(unit.spoken). \(plates)")
        .accessibilityIdentifier("maxPlates")
    }
}

// MARK: - Strength score

/// DOTS, Wilks and IPF GL from your three lifts and the weight on screen.
enum CalcScore {
    static func points(_ kind: BodyNumbers.Score, lifts: [BodyNumbers.BestSet], weightKg: Double?, sex: TDEE.Sex?) -> Double? {
        guard lifts.count == 3, let weightKg, weightKg > 0, let sex else { return nil }
        let total = Double(lifts.reduce(0) { $0 + $1.estimatedMax }) * BodyUnits.kgPerLb
        guard total > 0 else { return nil }
        let male = sex == .male
        switch kind {
        case .dots: return BodyMath.dots(totalKg: total, bodyKg: weightKg, male: male)
        case .wilks: return BodyMath.wilks(totalKg: total, bodyKg: weightKg, male: male)
        case .gl: return BodyMath.ipfGL(totalKg: total, bodyKg: weightKg, male: male)
        }
    }
}

struct ScoreCalcPage: View {
    @State private var input = CalcInput.known()
    @State private var editing: CalcField?
    @State private var numbers = BodyNumbers.shared
    @State private var lifts: [BodyNumbers.BestSet] = []
    @State private var kind: BodyNumbers.Score = .dots
    @State private var goalSet = false
    @State private var m = BruutMetrics.phone

    var body: some View {
        let score = CalcScore.points(kind, lifts: lifts, weightKg: input.weightKg, sex: input.sex.sex)
        CalcPage(kind: .score, result: score.map { "\(kind.rawValue) \(text($0))" }, fields: [.weight], input: $input, editing: $editing, m: $m) {
            CalcResult(value: score.map { text($0) }, unit: "points", caption: caption(score), identifier: "scoreResult", m: m)
            // `pane-` ids: the screenshot walk picks a score by them.
            CalcChoice(label: "Score", options: BodyNumbers.Score.allCases.map { ($0, $0.rawValue) }, selected: $kind,
                       identifier: { "pane-\($0.rawValue)" }, m: m)
            BruutSectionHeader(title: "About you")
                .padding(.top, m.prgSectionTop)
            CalcFields(fields: [.weight], input: $input, editing: $editing, m: m)
                .padding(.top, 4)
            CalcChoice(label: "Sex", options: [(CalcSex.male, "Male"), (.female, "Female")],
                       selected: Binding(get: { input.sex }, set: { input.sex = $0; input.sexPicked = true }),
                       identifier: { "calcSex-\($0.rawValue)" }, m: m)
            if lifts.count == 3 {
                maxes
                    .padding(.top, 20)
            }
            if let score {
                CalcKey(title: "Aim for \(aim(score)) \(kind.rawValue)", doneTitle: "Goal set", done: goalSet, identifier: "scoreGoal", m: m) {
                    UserDefaults.standard.set("\(kind.rawValue) \(aim(score))", forKey: BodyKeys.scoreGoal)
                    goalSet = true
                }
                .padding(.top, m.gap)
            }
            CalcHow(text: "Your three estimated maxes against your body weight")
        }
        .onChange(of: kind) { goalSet = false }
        .onChange(of: input) { goalSet = false }
        .onAppear { if lifts.isEmpty { lifts = CalcFacts.lifts() } }
    }

    private func text(_ points: Double) -> String { kind.decimals ? BodyFormat.one(points) : "\(Int(points.rounded()))" }

    /// About 5% up.
    private func aim(_ points: Double) -> String {
        kind.decimals ? BodyFormat.one(BodyMath.round(points * 1.05, to: 0.5)) : "\(Int(BodyMath.round(points * 1.05, to: 5)))"
    }

    private func caption(_ score: Double?) -> String {
        if score != nil { return "Squat, bench and deadlift" }
        if lifts.count < 3 { return "Log a squat, bench and deadlift" }
        return input.missing([.weight]) ?? "Pick male or female"
    }

    /// The three maxes and their total; the demo's last 90 days under them.
    private var maxes: some View {
        let total = lifts.reduce(0) { $0 + $1.estimatedMax }
        let history = numbers.dotsHistory
        return PrgCard(m: m, bottom: history.count > 1 ? m.pad : 4) {
            PrgCardLabel(label: "Estimated maxes")
            VStack(spacing: 0) {
                ForEach(lifts, id: \.self) { best in
                    row(best.lift, Units.text(best.estimatedMax), last: false)
                }
                row("Total", "\(Units.total(total)) \(Units.current.symbol)", last: true)
            }
            .padding(.top, 2)
            if history.count > 1 {
                PrgSpark(points: history)
                    .frame(height: 36)
                    .padding(.top, 10)
                BruutAxis(leading: "90 days", trailing: "Now")
            }
        }
    }

    private func row(_ title: String, _ value: String, last: Bool) -> some View {
        CalcValueRow(title: title, value: value, last: last, m: m)
    }
}

/// A name and its number on one line.
struct CalcValueRow: View {
    let title: String
    let value: String
    var last = false
    let m: BruutMetrics
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .font(BruutFont.text(15, .semibold, type))
                .foregroundStyle(BruutColor.text)
            Spacer(minLength: 8)
            Text(value)
                .font(BruutFont.text(15, .medium, type))
                .foregroundStyle(BruutColor.grey1)
                .monospacedDigit()
                .contentTransition(.numericText())
                .animation(BruutSpring.pick(BruutSpring.roll, reduceMotion: reduceMotion), value: value)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, minHeight: m.prgRow1)
        .overlay(alignment: .bottom) { if !last { BruutColor.hair.frame(height: 1) } }
        .accessibilityElement(children: .combine)
    }
}
