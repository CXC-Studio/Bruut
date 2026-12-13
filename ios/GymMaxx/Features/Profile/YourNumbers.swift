import SwiftUI

// MARK: - Shared pieces

private func n0(_ v: Double) -> String { Int(v.rounded()).formatted(.number.grouping(.automatic)) }
private func n1(_ v: Double) -> String { v.formatted(.number.precision(.fractionLength(1))) }
/// Body weight in pounds as your unit shows it: "184.2 lb" or "83.5 kg".
private func mass(_ lb: Double, whole: Bool = false) -> String {
    let kilos = BodyUnits.app == .metric
    let v = kilos ? lb * BodyUnits.kgPerLb : lb
    return "\(whole ? n0(v) : n1(v)) \(kilos ? "kg" : "lb")"
}

/// A lifted weight in whole pounds as your unit shows it, no unit: "315", "143".
private func lifted(_ lb: Int) -> String { Units.current == .kg ? Units.number(lb) : n0(Double(lb)) }

/// A result: digits that roll, then the unit on the same baseline. At the
/// largest text sizes the unit drops below.
private struct CalcNumber: View {
    let text: String
    var unit = ""
    var font: Font = .numeralHero
    var color: Color = .white
    var rollIn = true
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let number = RollNumber(text, from: rollIn ? RollNumber.zeroed(text) : nil, font: font, color: color)
            .padding(.trailing, 2)
        Group {
            if type.isAccessibilitySize && !unit.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    number
                    Text(unit).font(.footnote.weight(.semibold)).foregroundStyle(Sprint.muted)
                }
            } else {
                HStack(alignment: .lastTextBaseline, spacing: Space.g1) {
                    number
                    if !unit.isEmpty {
                        Text(unit).font(.footnote.weight(.semibold)).foregroundStyle(Sprint.muted)
                            .lineLimit(1).fixedSize()
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(text) \(unit)")
    }
}

/// One line of working on a board: what it is, where it came from, the
/// value. The line it adds up to is a size bigger.
private struct MathRow: View {
    let title: String
    var sub: String?
    let value: String
    var total = false
    var divider = true

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.g3) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).tTitle()
                if let sub { Text(sub).tCap() }
            }
            Spacer(minLength: Space.g2)
            Text(value)
                .font(total ? .numeralRow : .numeralStat)
                .foregroundStyle(Color.white)
                .fixedSize()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, Space.g3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { if divider { BoardRule().padding(.leading, 14) } }
        .accessibilityElement(children: .combine)
    }
}

/// The one primary action on a calculator. Once used it goes grey with a
/// green check, so the screen has no primary fill left to press.
private struct UseButton: View {
    let title: String
    let doneTitle: String
    @Binding var done: Bool
    var action: () -> Void

    var body: some View {
        Button {
            withAnimation(Motion.settle) { done.toggle() }
            if done { action(); Feel.finished() } else { Feel.selection() }
        } label: {
            HStack(spacing: Space.g2) {
                if done {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.heavy))
                        .foregroundStyle(Sprint.done)
                        .transition(.scale.combined(with: .opacity))
                }
                Text(done ? doneTitle : title)
            }
        }
        .buttonStyle(.sprint(done ? .secondary : .primary))
    }
}

/// Screen frame for every calculator: the title in the nav bar only, the
/// boards straight under it.
private struct CalcScreen<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g3) { content }
                .sprintScreen()
                .padding(.top, Space.g1)
                .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .bruutBackground()
        .navigationTitle(title)
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The muted line at the top of a calculator: where its numbers come from.
private struct ContextLine: View {
    let text: String

    var body: some View {
        Text(text)
            .tSub()
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Space.g1)
    }
}

/// A failed Health refresh can leave earlier readings in the body store.
private struct BodyRefreshNotice: View {
    var body: some View {
        if BodyStore.shared.healthReadFailed {
            ContextLine(text: "Some Apple Health measurements couldn’t refresh. Check the dates in Body before using body composition or strength scores.")
        }
    }
}

// MARK: - Your numbers

struct YourNumbersView: View {
    @State private var numbers = BodyNumbers.shared
    /// The strength-score goal Pound for pound's "Aim for" sets, like "DOTS 412".
    @AppStorage(BodyKeys.scoreGoal) private var scoreGoal = ""
    /// Each calculator grows out of its row.
    @Namespace private var zoom

    enum Page: String { case maintenance, protein, bodyFat, ffmi, max, score }


    private struct Tile: Identifiable {
        let page: Page
        let title: String
        let value: String?
        let unit: String
        let sub: String
        var id: Page { page }

        /// The value as the row shows it, like "2,450 kcal".
        var valueText: String {
            guard let value else { return "" }
            return unit.isEmpty ? value : unit == "%" ? "\(value)%" : "\(value) \(unit)"
        }
    }

    private var tiles: [Tile] {
        let n = numbers
        var ffmi: Double?, bmi: Double?
        if let kg = n.kg, let m = n.meters {
            bmi = BodyMath.bmi(kg: kg, m: m)
            if let bf = n.stats.bodyFat, bf > 0, bf < 100 { ffmi = BodyMath.ffmi(kg: kg, bodyFat: bf, m: m) }
        }
        // Use one read of the same three lifts for the bench, total and score.
        // An empty outer array means history changed twice during this read.
        let sets = LiftHistory.withSnapshot { [n.bestSets] }.first
        let changed = sets == nil ? "History changed. Reopen to refresh." : nil
        let bench = sets?.first { $0.lift.hasPrefix("Bench") }
        let total = sets?.reduce(0) { $0 + $1.estimatedMax } ?? 0
        let dots = sets?.count == 3 ? n.score(.dots, totalLb: total) : nil
        return [
            Tile(page: .maintenance, title: "Maintenance", value: nil, unit: "", sub: "Daily energy expenditure · ages 19–100"),
            Tile(page: .protein, title: "Protein", value: nil, unit: "", sub: "Daily range for adults who lift"),
            Tile(page: .bodyFat, title: "Body fat", value: n.stats.bodyFat.map(n0), unit: "%", sub: n.stats.bodyFatSource ?? "Add it in Body"),
            Tile(page: .ffmi, title: "Adjusted FFMI", value: ffmi.map(n1), unit: "", sub: bmi.map { "BMI says \(n1($0))" } ?? "Needs height"),
            Tile(page: .max, title: "Estimated bench max", value: bench.map { lifted($0.estimatedMax) }, unit: Units.current.symbol,
                 sub: bench.map { "\(Units.number($0.weight)) × \($0.reps) · \($0.when)" } ?? changed ?? "No recent matched set"),
            Tile(page: .score, title: "DOTS", value: dots.map(n0), unit: "",
                 sub: changed ?? (scoreGoal.isEmpty ? (sets?.count == 3 ? "Total \(lifted(total)) \(Units.current.symbol)" : "Squat, bench and deadlift") : "Goal: \(scoreGoal)")),
        ]
    }

    var body: some View {
        let all = tiles
        let connected = ExternalAccess.adultConfirmed
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("CALCULATORS").font(.caption2.bold()).tracking(1).foregroundStyle(Sprint.muted)
                    Text("Your numbers").font(ProfileStyle.identity).accessibilityAddTraits(.isHeader)
                    Text("Estimates · they stay on your phone").font(.subheadline)
                }
                calculatorPanel("Daily estimates", pages: [.maintenance, .protein], all: all)
                calculatorPanel("Strength", pages: connected ? [.max, .score] : [.max], all: all)
                if connected {
                    BodyRefreshNotice()
                    calculatorPanel("Body", pages: [.bodyFat, .ffmi], all: all)
                }
                ProfilePanel(title: "How these are worked out") {
                    Text("Energy uses your age, weight, height, sex category and typical activity. Protein uses your height and weight. Both give ranges and discard your entries when you leave.")
                        .font(.subheadline).foregroundStyle(Sprint.muted)
                }
                if connected, numbers.canConnect {
                    ContextLine(text: "Apple Health can supply height, weight, body fat and sex for body composition and strength scores. Energy and protein estimates use only the details you enter in each calculator.")
                    Button("Connect Apple Health") { Task { await numbers.connect() } }
                        .buttonStyle(.sprint(.secondary, .medium))
                }
            }
            .padding(16).padding(.bottom, 24)
        }
        .background(ProfileStyle.page.ignoresSafeArea())
        .navigationTitle("")
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .task { if connected { await numbers.refresh() } }
    }

    private func calculatorPanel(_ title: String, pages: [Page], all: [Tile]) -> some View {
        ProfilePanel(title: title) {
            ForEach(pages, id: \.self) { p in
                if let t = all.first(where: { $0.page == p }) {
                    NavigationLink {
                        page(p).zoomDestination(p, in: zoom)
                    } label: {
                        ProfileRow(icon: symbol(p), title: t.title, detail: t.sub,
                                   value: t.value == nil ? nil : t.valueText, divider: p != pages.last)
                            .zoomSource(p, in: zoom, cornerRadius: 12)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("calcTile-\(p.rawValue)")
                }
            }
        }
    }

    private func symbol(_ p: Page) -> String {
        switch p {
        case .maintenance: "flame.fill"
        case .protein: "fork.knife"
        case .max: "dumbbell.fill"
        case .score: "trophy.fill"
        case .bodyFat: "percent"
        case .ffmi: "figure.strengthtraining.traditional"
        }
    }

    @ViewBuilder private func page(_ p: Page) -> some View {
        switch p {
        case .maintenance: MaintenanceCalc()
        case .protein: ProteinCalc()
        case .bodyFat, .ffmi: BodyCompCalc()
        case .max: MaxCalc(lift: "Bench")
        case .score: ScoreCalc()
        }
    }
}

// MARK: - Daily protein

/// Transient input only. Neither the profile nor Apple Health supplies a measurement.
private struct ProteinCalc: View {
    @State private var localAdult = false
    @State private var units = BodyUnits.app
    @State private var height = ""
    @State private var weight = ""
    @FocusState private var editing: Bool

    var body: some View {
        CalcScreen(title: "Daily protein") {
            if !ExternalAccess.adultConfirmed {
                Toggle("I’m 18 or older", isOn: $localAdult)
                    .accessibilityIdentifier("proteinEligibility")
                    .tint(Sprint.green)
                ContextLine(text: "This adult reference is optional. Your answer stays in this calculator.")
            }
            if ExternalAccess.adultConfirmed || localAdult {
                ContextLine(text: "A general range for adults who lift and eat about as much energy as they use. It includes protein from all food and drinks. Supplements are optional.")
                    .accessibilityIdentifier("proteinIntroduction")
                Board("Your measurements") {
                    EmptyView()
                } content: {
                    VStack(alignment: .leading, spacing: Space.g3) {
                        SegmentedTrack(options: [BodyUnits.metric, .imperial], selected: units,
                                       title: { $0 == .metric ? "kg · cm" : "lb · in" },
                                       identifier: { "proteinUnits-\($0.rawValue)" }, label: "Units") { next in
                            height = ""
                            weight = ""
                            units = next
                        }
                        field("Height in \(units.lengthSpoken)", value: $height, id: "proteinHeight")
                        field("Weight in \(units.massSpoken)", value: $weight, id: "proteinWeight")
                    }
                    .padding(14)
                }
                if let estimate = ProteinEstimate(adultConfirmed: ExternalAccess.adultConfirmed || localAdult,
                                                   height: height, weight: weight, imperial: units == .imperial) {
                    result(estimate)
                } else if height.isEmpty || weight.isEmpty {
                    ContextLine(text: units == .metric
                                ? "Enter height and weight to see a range."
                                : "Enter height in total inches and weight in pounds. Six feet is 72 inches.")
                } else {
                    ContextLine(text: units == .metric
                                ? "Enter 120–230 cm and 35–250 kg, with up to six decimal places."
                                : "For whole numbers, enter 48–90 in and 78–551 lb. Use up to six decimal places within 120–230 cm and 35–250 kg after conversion.")
                        .accessibilityIdentifier("proteinInvalid")
                }
                ContextLine(text: "Bruut discards these entries when you close the calculator. It doesn’t track your intake.")
                DisclosureGroup("How the range works") {
                    VStack(alignment: .leading, spacing: Space.g2) {
                        Text("Strength training research suggests about 1.6 g per kg per day as a useful reference. Bruut uses 1.4–1.8 g/kg per day (about 0.64–0.82 g/lb) and rounds the result to the nearest 5 g. Your needs may differ.")
                        Text("We use the lower of your weight and 27.5 times your height in metres squared. This keeps the estimate from rising indefinitely with weight. The adjustment is a Bruut approximation. It cannot tell how much of your weight is muscle.")
                        Text("Some off-season bodybuilders choose 1 g per pound (about 2.2 g/kg) each day. At 180 lb, 0.8 g/lb gives 144 g a day and 1 g/lb gives 180 g. Research hasn’t shown that the extra 36 g consistently builds more muscle.")
                            .accessibilityIdentifier("proteinBodybuildingExample")
                        Text("That example assumes body weight is a useful guide. The same rule can overestimate protein needs at higher body fat levels.")
                        Text("Sources • Morton et al., British Journal of Sports Medicine (2018). Jäger et al., International Society of Sports Nutrition (2017). Iraki et al., Sports (2019), on off-season bodybuilding. The height adjustment remains unvalidated.")
                    }
                    .font(.footnote)
                    .foregroundStyle(Sprint.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, Space.g2)
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { editing = false }
            }
        }
    }

    private func field(_ label: String, value: Binding<String>, id: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).tTitle()
            TextField(label, text: value)
                .keyboardType(.decimalPad)
                .textFieldStyle(.roundedBorder)
                .focused($editing)
                .accessibilityIdentifier(id)
        }
    }

    private func result(_ estimate: ProteinEstimate) -> some View {
        // Preserve the entered digits. 62.49 and 62.5 kg can give different ranges.
        let shown = units.mass(estimate.referenceKg)
        let value = estimate.usesReference ? n1(shown) : shown.formatted(.number.precision(.fractionLength(1...6)))
        let basis = "\(value) \(units.massSymbol)"
        let cue = estimate.usesReference ? "Height-based example. " : ""
        let explanation = "We used a height-based reference of about \(basis). This isn’t a goal weight."
        let caution = "The adjustment hasn’t been validated and may give a low estimate for muscular builds."
        let spokenLimit = estimate.usesReference ? ". \(caution)" : ""
        return Board(estimate.usesReference ? "Height-based example" : "Estimated daily total") {
            EmptyView()
        } content: {
            VStack(alignment: .leading, spacing: Space.g2) {
                Text("\(estimate.range.lowerBound)–\(estimate.range.upperBound) g/day")
                    .font(.title2.bold()).monospacedDigit()
                    .accessibilityLabel("\(cue)\(estimate.range.lowerBound) to \(estimate.range.upperBound) grams per day\(spokenLimit)")
                    .accessibilityIdentifier("proteinRange")
                if estimate.usesReference {
                    Text("\(explanation) \(caution)")
                        .tSub()
                        .accessibilityLabel(explanation)
                        .accessibilityIdentifier("proteinAdjusted")
                } else {
                    Text("Based on your entered weight of \(basis).").tSub()
                        .accessibilityIdentifier("proteinActual")
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(14)
        }
    }
}

// MARK: - Daily energy expenditure

/// The entire form is transient. Health permissions, prior goals, and old
/// defaults have no effect on the result. No result is stored or exported.
struct MaintenanceCalc: View {
    @State private var units = BodyUnits.app
    @State private var height = ""
    @State private var weight = ""
    @State private var age = ""
    @State private var sex: TDEE.Sex?
    @State private var activity: TDEE.Activity?
    @FocusState private var editing: Bool

    private var estimate: TDEE? {
        TDEE(adultConfirmed: (Int(age) ?? 0) >= 19,
             age: Int(age), sex: sex, activity: activity,
             heightCm: TDEE.measurement(height).map(units.centimetres),
             weightKg: TDEE.measurement(weight).map(units.kilograms), imperial: units == .imperial)
    }

    var body: some View {
        CalcScreen(title: "Energy expenditure") {
            ContextLine(text: "Total daily energy expenditure (TDEE) estimates how much energy your body uses in a typical day, including exercise. It doesn’t tell you how much to eat.")
                .accessibilityIdentifier("tdeeIntroduction")

            ContextLine(text: "For adults aged 19–100 at a stable weight. The equation doesn’t account for pregnancy or breastfeeding.")
                .accessibilityIdentifier("tdeeScope")
            measurements
            activityPicker
            result
            ContextLine(text: "Your entries stay in this calculator and are discarded when you close it.")
        }
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { editing = false }
            }
        }
    }

    private var measurements: some View {
        Board("Your details") {
            EmptyView()
        } content: {
            VStack(alignment: .leading, spacing: Space.g3) {
                Picker("Units", selection: $units) {
                    Text("kg · cm").tag(BodyUnits.metric)
                    Text("lb · in").tag(BodyUnits.imperial)
                }
                .pickerStyle(.menu)
                .onChange(of: units) {
                    // Never reinterpret the same digits in different units.
                    weight = ""
                    height = ""
                }
                field("Age in years", value: $age, id: "tdeeAge")
                field("Height in \(units.lengthSpoken)", value: $height, id: "tdeeHeight")
                field("Weight in \(units.massSpoken)", value: $weight, id: "tdeeWeight")
                Picker("Sex used by the equation", selection: $sex) {
                    Text("Choose or skip").tag(nil as TDEE.Sex?)
                    ForEach(TDEE.Sex.allCases, id: \.self) { option in
                        Text(option.rawValue).tag(Optional(option))
                    }
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("tdeeSex")
                Text("The published equations require a sex category. If neither applies or you’d prefer to skip it, no estimate is shown.")
                    .tSub()
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
        }
    }

    private func field(_ label: String, value: Binding<String>, id: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).tTitle()
            TextField(label, text: value)
                .keyboardType(id == "tdeeAge" ? .numberPad : .decimalPad)
                .textFieldStyle(.roundedBorder)
                .focused($editing)
                .accessibilityIdentifier(id)
        }
    }

    private var activityPicker: some View {
        Board("Usual daily activity") {
            EmptyView()
        } content: {
            VStack(alignment: .leading, spacing: Space.g3) {
                Text("Include work, travel, chores and training across a typical week. Steps and workouts are already included in your activity choice. Choose the closest daily example. The examples are approximate. Skip this estimate during prolonged extreme activity or if none fits your week.")
                    .tSub()
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(TDEE.Activity.allCases, id: \.self) { level in
                    Button {
                        editing = false
                        activity = level
                    } label: {
                        HStack {
                            Image(systemName: activity == level ? "checkmark.circle.fill" : "circle")
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(level.rawValue).tTitle()
                                Text(example(level)).tSub().fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(activity == level ? .isSelected : [])
                    .accessibilityIdentifier("tdeeActivity-\(level.rawValue)")
                }
            }
            .padding(14)
        }
    }

    // Illustrative equivalents from Health Canada's adult activity categories.
    private func example(_ level: TDEE.Activity) -> String {
        switch level {
        case .inactive: "Daily living, such as 30 minutes of walking and 90 minutes of light to moderate chores."
        case .low: "Daily living plus 60–80 minutes of brisk walking."
        case .active: "Daily living plus 30–50 minutes of brisk walking, 45 minutes of moderate cycling and 40 minutes of doubles tennis."
        case .very: "Daily living plus 45 minutes of moderate cycling, 25 minutes of jogging at 10 km/h and 60 minutes of doubles tennis."
        }
    }

    @ViewBuilder private var result: some View {
        if let estimate {
            let dataLimit = estimate.beyondReportedSample
                ? "Your inputs go beyond the published data for this group. Treat this range as a rough example."
                : "Very large or small builds can fall outside the study data."
            Board("Estimated daily expenditure") {
                EmptyView()
            } content: {
                VStack(alignment: .leading, spacing: Space.g2) {
                    Text("\(estimate.range.lowerBound.formatted())–\(estimate.range.upperBound.formatted()) kcal/day")
                        .font(.title2.bold()).monospacedDigit()
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("tdeeRange")
                        .accessibilityLabel("\(estimate.range.lowerBound.formatted()) to \(estimate.range.upperBound.formatted()) kilocalories per day. \(dataLimit)")
                    Text(dataLimit)
                        .tSub()
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityHidden(true)
                    Text("The range uses the prediction error for an example adult of average age and size in the active category. Your error may differ. Your actual expenditure can fall outside this range. Selecting a higher activity category can sometimes produce a lower estimate because the formulas differ.")
                        .tSub()
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(14)
            }
        } else if sex != nil, activity != nil, !weight.isEmpty, !height.isEmpty, !age.isEmpty {
            ContextLine(text: units == .metric
                        ? "Use up to six decimal places. This calculator supports ages 19–100, height 120–230 cm and weight 35–250 kg."
                        : "Use up to six decimal places. Use ages 19–100. For whole numbers, enter 48–90 in and 78–551 lb. Decimal entries must convert to 120–230 cm and 35–250 kg.")
        } else {
            ContextLine(text: "Complete all five details to see an estimate.")
        }
        ContextLine(text: "Sources • National Academies, Dietary Reference Intakes for Energy (2023), tables 5-5, 5-8 and H-5. The range extends one example standard error in each direction, rounded outward to 50 kcal. Activity examples come from Health Canada.")
    }
}

// MARK: - BMI vs FFMI

struct BodyCompCalc: View {
    @State private var numbers = BodyNumbers.shared

    var body: some View {
        CalcScreen(title: "Body measurements") {
            BodyRefreshNotice()
            ContextLine(text: "BMI uses total weight. FFMI uses fat-free mass, including bone and water as well as muscle. Neither number diagnoses health or measures strength.")
                .accessibilityIdentifier("bodyCompositionIntroduction")
            if let kg = numbers.kg, let m = numbers.meters, kg > 0, kg.isFinite, m > 0, m.isFinite {
                let bmi = BodyMath.bmi(kg: kg, m: m)
                ContextLine(text: "BMI · \(n1(bmi)) kg/m²")
                if let bf = numbers.stats.bodyFat, bf > 0, bf < 100 {
                    let ffmi = BodyMath.ffmi(kg: kg, bodyFat: bf, m: m)
                    ContextLine(text: "Recorded body fat · \(n1(bf))%. Estimated FFMI adjusted to 1.8 m · \(n1(ffmi)) kg/m². The readings may be from different days. Measurement error affects this estimate.")
                } else {
                    ContextLine(text: "FFMI needs a recorded body-fat measurement.")
                }
            } else {
                ContextLine(text: "Needs weight and height.")
            }
        }
    }
}

// MARK: - Your max

struct MaxCalc: View {
    let lift: String
    @State private var numbers = BodyNumbers.shared
    @State private var weight = 0
    @State private var reps = 5
    @State private var percent = 85
    @State private var done = false
    @Environment(\.dynamicTypeSize) private var type

    private static let percents = [95, 90, 85, 80, 75, 70]

    private var best: BodyNumbers.BestSet? { numbers.bestSets.first { $0.lift.hasPrefix(lift) } }
    private var max1: Int { StrengthPreview.estimate(pounds: weight, reps: reps) }
    private func at(_ p: Int) -> Int {
        StrengthPreview.load(estimate: max1, percent: p, unit: Units.current)
    }

    var body: some View {
        CalcScreen(title: "Your max") {
            ContextLine(text: cap)

            Board("Your set") {
                EmptyView()
            } content: {
                HStack(spacing: 0) {
                    stepper("Weight (\(Units.current.symbol))", value: Units.number(weight), id: "weight",
                            minus: { weight = StrengthPreview.step(weight, up: false, unit: Units.current) },
                            plus: { weight = StrengthPreview.step(weight, up: true, unit: Units.current) })
                    Rectangle().fill(BoardPalette.rule).frame(width: 0.5).accessibilityHidden(true)
                    stepper("Reps", value: String(reps), id: "reps", minus: { reps = Swift.max(1, reps - 1) }, plus: { reps = Swift.min(15, reps + 1) })
                }
                .fixedSize(horizontal: false, vertical: true)
            }

            if weight > 0 {
                Board("Estimated max") {
                    EmptyView()
                } content: {
                    VStack(alignment: .leading, spacing: Space.g2) {
                        CalcNumber(text: lifted(max1),
                                   unit: "\(Units.current.symbol) est. max", rollIn: false)
                        Text(reps == 1 ? "One rep shows the weight entered. Your maximum may differ." : "Epley estimate from \(weight) lb × (1 + \(reps) ÷ 30), rounded in pounds.")
                            .tSub()
                            .monospacedDigit()
                        if reps > 10 {
                            // Amber words with an icon: a caution, never a slab.
                            Label("An estimate from more than 10 reps is less certain.", systemImage: "exclamationmark.triangle.fill")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(Sprint.amber)
                                .fixedSize(horizontal: false, vertical: true)
                                .transition(.opacity.combined(with: .move(edge: .top)))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                }

                Board("Percent of max") {
                    Text("\(percent)%").boardTag(14).foregroundStyle(Sprint.muted).monospacedDigit()
                } content: {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: type.isAccessibilitySize ? 3 : 6), spacing: 6) {
                        ForEach(Self.percents, id: \.self) { p in percentButton(p) }
                    }
                    .padding(14)
                    BoardRule()
                    plates
                }

                ContextLine(text: "Optional goal, about 5% above this estimate. It won’t change your workout.")
                UseButton(title: "Make \(Units.text(goal)) my goal", doneTitle: "Goal set: \(Units.text(goal))", done: $done) {
                    UserDefaults.standard.set(goal, forKey: BodyKeys.maxGoal)
                }
                .accessibilityIdentifier("maxGoal")
            } else {
                ContextLine(text: "Choose the weight and reps you completed to see an estimate.")
            }
        }
        .animation(Motion.glide, value: reps > 10)
        .onChange(of: weight) { done = false }
        .onChange(of: reps) { done = false }
        .task {
            if let b = best { weight = b.weight; reps = b.reps }
        }
    }

    private var cap: String {
        guard let b = best, b.weight == weight, b.reps == reps else { return "\(lift) · Manual calculation" }
        return b.when == "From setup" ? "\(b.lift), from your setup answer." : "\(b.lift), from your \(b.when) set."
    }

    /// About 5% over today's estimate, to the nearest 5.
    private var goal: Int { Swift.max(max1, at(105)) }

    private func stepper(_ name: String, value: String, id: String, minus: @escaping () -> Void, plus: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            Text(name).tCap()
            HStack(spacing: Space.g1) {
                roundButton("minus", "\(name) down", id: "\(id)Down") { minus(); Feel.key() }
                Text(value).font(.numeralTile).monospacedDigit()
                    .padding(.trailing, 2)
                    .frame(maxWidth: .infinity)
                roundButton("plus", "\(name) up", id: "\(id)Up") { plus(); if id == "reps" && reps > 10 { Feel.error() } else { Feel.key() } }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(name) \(value)")
    }

    private func roundButton(_ symbol: String, _ label: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.footnote.weight(.heavy))
                .frame(width: 32, height: 32)
                .background(Sprint.s2, in: .circle)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }

    /// A percent of the estimate: the weight, the reps it's good for. The
    /// picked one is white with black figures.
    private func percentButton(_ p: Int) -> some View {
        let on = p == percent
        return Button {
            guard !on else { return }
            withAnimation(Motion.snap) { percent = p }
            Feel.selection()
        } label: {
            VStack(spacing: 2) {
                Text("\(p)%").font(.caption2.weight(.bold))
                    .foregroundStyle(on ? Color.black : Sprint.muted)
                Text(Units.number(at(p))).font(.numeralStat).monospacedDigit().foregroundStyle(on ? Color.black : Color.white)
                    .padding(.trailing, 1)
                Text("×\(BodyMath.reps(atPercent: Double(p)))").font(.caption2.weight(.semibold))
                    .foregroundStyle(on ? Color.black.opacity(0.6) : Sprint.faint)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(on ? Color.white : Sprint.s2, in: .rect(cornerRadius: Radius.key, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(p) percent, \(Units.spoken(at(p))), about \(BodyMath.reps(atPercent: Double(p))) reps")
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("pct-\(p)")
    }

    @ViewBuilder private var plates: some View {
        let total = at(percent)
        let side = Loading.perSide(total)
        if total < Loading.barPounds || side.left != 0 {
            Text("The rounded estimate of \(Units.text(total)) cannot be loaded on your configured bar.")
                .font(.subheadline)
                .padding(14)
        } else {
            let longStack = side.list.count > PlateStack.maxPerSide
            let details = side.list.isEmpty ? "Just the bar" : SmartSets.plateText(side.list)
            let note = side.list.count >= PlateStack.maxPerSide ? "Check pairs and sleeve space." : ""
            VStack(alignment: .leading, spacing: Space.g3) {
                Text("\(percent)% rounds to \(Units.text(total)). Each side").tCap()
                HStack(spacing: Space.g4) {
                    if !longStack && !type.isAccessibilitySize {
                        BarSide(plates: side.list)
                            .frame(width: 120, alignment: .leading)
                            .animation(Motion.settle, value: side.list)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(details).font(.numeralStat)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("on a \(Plates.text(Loading.bar)) \(Units.current.symbol) bar").tCap()
                    }
                }
                if !note.isEmpty { Text(note).tSub().fixedSize(horizontal: false, vertical: true) }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(percent) percent rounds to \(Units.spoken(total)). Bar \(Plates.text(Loading.bar)) \(Units.current.spoken). Each side: \(details). \(note)")
        }
    }
}

// MARK: - Strength score

struct ScoreCalc: View {
    @State private var numbers = BodyNumbers.shared
    @State private var kind: BodyNumbers.Score = .dots
    @State private var done = false

    var body: some View {
        let n = numbers
        let score = n.score(kind)
        CalcScreen(title: "Strength score") {
            BodyRefreshNotice()
            ContextLine(text: "Pound for pound, from your estimated maxes and your trend weight.")

            Board("Pound for pound") {
                EmptyView()
            } content: {
                VStack(alignment: .leading, spacing: Space.g3) {
                    // `pane-` ids: the screenshot walk picks a score by them.
                    SegmentedTrack(options: BodyNumbers.Score.allCases, selected: kind, title: { $0.rawValue },
                                   identifier: { "pane-\($0.rawValue)" }, label: "Score") { picked in
                        withAnimation(Motion.glide) { kind = picked }
                        done = false
                    }
                    if let s = score {
                        VStack(alignment: .leading, spacing: Space.g1) {
                            CalcNumber(text: kind.decimals ? n1(s) : n0(s), unit: "points")
                                .id(kind)
                            Text(kind.note)
                                .tSub()
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    } else {
                        Text(n.kg == nil ? "Needs a logged weight." : n.stats.male == nil ? "Needs a supported sex category from Apple Health." : "Needs recent matching work or setup values for squat, bench and deadlift.").tSub()
                    }
                }
                .padding(14)
            }

            if let s = score {
                Board("From your maxes") {
                    EmptyView()
                } content: {
                    let u = Units.current.symbol
                    MathRow(title: "Squat", value: "\(lifted(n.estimatedMax("Squat"))) \(u)")
                    MathRow(title: "Bench", value: "\(lifted(n.estimatedMax("Bench"))) \(u)")
                    MathRow(title: "Deadlift", value: "\(lifted(n.estimatedMax("Deadlift"))) \(u)")
                    MathRow(title: "Total", value: "\(lifted(n.totalLb)) \(u)", total: true)
                    MathRow(title: "Bodyweight, trend", value: mass(n.lb ?? 0), divider: false)
                }
                trend
                ContextLine(text: "Built for meet totals. From gym maxes it's an estimate.")
                let aim = kind.decimals ? n1(BodyMath.round(s * 1.05, to: 0.5)) : n0(BodyMath.round(s * 1.05, to: 5))
                UseButton(title: "Aim for \(aim) \(kind.rawValue)", doneTitle: "Goal set: \(aim)", done: $done) {
                    UserDefaults.standard.set("\(kind.rawValue) \(aim)", forKey: BodyKeys.scoreGoal)
                }
                .accessibilityIdentifier("scoreGoal")
            }
        }
    }

    private var trend: some View {
        let h = numbers.dotsHistory
        return Board("Last 90 days") {
            EmptyView()
        } content: {
            VStack(alignment: .leading, spacing: Space.g2) {
                Text("Estimated maxes").tCap()
                if h.count > 1, let lo = h.min(), let hi = h.max(), let first = h.first, let last = h.last {
                    Spark(values: h, lo: lo, hi: hi)
                        .stroke(Color.white, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                        .frame(height: 48)
                        .overlay(alignment: .topTrailing) {
                            Circle().fill(Color.white).frame(width: 8, height: 8).offset(x: 4, y: -4)
                        }
                        .accessibilityHidden(true)
                    Text("\(Int(last - first)) points over this period").tSub()
                } else {
                    Text("Your estimate uses matching recent sets or saved setup values.").tSub()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
        }
    }
}

nonisolated private struct Spark: Shape {
    let values: [Double]
    let lo: Double
    let hi: Double
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let span = max(hi - lo, 0.001)
        for (i, v) in values.enumerated() {
            let pt = CGPoint(x: rect.width * CGFloat(i) / CGFloat(values.count - 1),
                             y: rect.height * CGFloat(1 - (v - lo) / span))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        return p
    }
}

// MARK: - In Train

/// The logger's press-and-hold: a weight as a percent of your max.
struct PercentOfMax: View {
    let weight: Int
    let max: Int

    var body: some View {
        let p = Int((Double(weight) / Double(Swift.max(1, max)) * 100).rounded())
        VStack(alignment: .leading, spacing: 2) {
            Text("\(p)% of \(Units.number(max))").font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
            HStack(alignment: .lastTextBaseline, spacing: 3) {
                Text(Units.number(weight)).font(.numeralTile).foregroundStyle(Color.white)
                    .padding(.trailing, 2)
                Text(Units.current.symbol).font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
            }
            Text(p >= 100 ? "At or past your est. max" : "About \(BodyMath.reps(atPercent: Double(p))) reps in you").tCap()
        }
        .padding(Space.g4)
        .fixedSize()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("percentOfMax")
    }
}
