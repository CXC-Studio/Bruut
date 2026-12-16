import SwiftUI

// Health's two estimate pages (mockups/app-v1 src/t-health.js h-energy and
// h-numbers). Both are rough ranges, never targets, and neither saves what
// you enter (the privacy policy says so): the inputs live only while the
// page is open.

// MARK: - Maintenance

/// Sex for the estimate: either equation, or both ("Skip") for a wider range.
enum HltSex: String, Hashable, CaseIterable {
    case male, female, skip
}

/// The Maintenance page: about how many calories a day keep your weight,
/// as a range from the National Academies' equations (`TDEE`).
struct HltEnergyPage: View {
    @State private var age = 30
    @State private var heightCm: Double
    @State private var weightKg: Double
    @State private var sex: HltSex = .skip
    @State private var activity: TDEE.Activity = .low
    @State private var m = BruutMetrics.phone
    private let trendKg: Double?
    private let units: BodyUnits
    @Environment(\.dynamicTypeSize) private var type

    init() {
        let trend = BodyStore.shared.trend
        trendKg = trend
        units = BodyStore.shared.units
        _heightCm = State(initialValue: HltEnergy.clampHeight(BodyNumbers.shared.stats.heightCm ?? 175))
        _weightKg = State(initialValue: min(250, max(35, trend ?? 75)))
    }

    var body: some View {
        let estimate = HltEnergy.estimate(age: age, sex: sex, activity: activity, heightCm: heightCm, weightKg: weightKg)
        PrgPage(title: "Maintenance", identifier: "healthEnergy") {
            PrgTitleBlock(label: "Rough estimate", title: "Maintenance", m: m)
                .padding(.horizontal, m.gutter)
            PrgCard(m: m) {
                PrgCardLabel(label: "About", note: "a day")
                if let estimate {
                    PrgNumberRow(value: "\(estimate.range.lowerBound.formatted())–\(estimate.range.upperBound.formatted())",
                                 unit: "kcal", size: m.small ? 26 : 30)
                    PrgCaption("Middle \(estimate.middle.formatted()) · not a target")
                    if estimate.rough {
                        PrgCaption("Outside the study’s range · rougher", color: BruutColor.grey2)
                    }
                } else {
                    PrgNumberRow(value: "–", unit: "kcal", color: BruutColor.grey2, size: m.small ? 26 : 30)
                    PrgCaption("Check your height and weight")
                }
            }
            .padding(.horizontal, m.gutter)
            .padding(.top, m.small ? 12 : 16)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("energyResult")
            PrgSection(title: "About you")
                .padding(.horizontal, m.gutter)
                .padding(.top, m.prgSectionTop)
            VStack(spacing: 0) {
                inputRow("Age in years") {
                    PrgStepper(value: "\(age)", label: "Age", canDown: age > 19, canUp: age < 100,
                               down: { age = max(19, age - 1) }, up: { age = min(100, age + 1) })
                }
                inputRow("Height") {
                    PrgStepper(value: HltEnergy.heightText(heightCm, units: units), minWidth: 64, label: "Height",
                               canDown: heightCm > HltEnergy.heights.lowerBound + 0.5,
                               canUp: heightCm < HltEnergy.heights.upperBound - 0.5,
                               down: { heightCm = HltEnergy.step(heightCm, by: -1, units: units) },
                               up: { heightCm = HltEnergy.step(heightCm, by: 1, units: units) })
                }
                inputRow("Weight", last: true) {
                    if let trendKg {
                        Text("\(Text("\(BodyFormat.one(units.mass(trendKg))) \(units.massSymbol) ").foregroundStyle(BruutColor.grey1))\(Text("trend").foregroundStyle(BruutColor.grey2))")
                            .font(BruutFont.text(15, .semibold, type))
                            .monospacedDigit()
                            .lineLimit(1)
                    } else {
                        PrgStepper(value: BodyFormat.trimmed(units.mass(weightKg).rounded()), unit: units.massSymbol,
                                   label: "Weight", canDown: weightKg > 36, canUp: weightKg < 249,
                                   down: { weightKg = HltEnergy.stepWeight(weightKg, by: -1, units: units) },
                                   up: { weightKg = HltEnergy.stepWeight(weightKg, by: 1, units: units) })
                    }
                }
            }
            .padding(.horizontal, m.gutter)
            .padding(.top, 4)
            BruutEyebrow(text: "Sex")
                .padding(.horizontal, m.gutter)
                .padding(.top, 12)
            PrgSegment(options: [(HltSex.male, "Male"), (HltSex.female, "Female"), (HltSex.skip, "Skip")], selected: $sex,
                       identifier: { "energySex-\($0.rawValue)" }, label: "Sex")
                .padding(.horizontal, m.gutter)
                .padding(.top, 4)
            BruutEyebrow(text: "Training")
                .padding(.horizontal, m.gutter)
                .padding(.top, 16)
            PrgSegment(options: TDEE.Activity.allCases.map { ($0, HltEnergy.short($0)) }, selected: $activity,
                       identifier: { "energyActivity-\(HltEnergy.short($0).lowercased())" }, label: "Training")
                .padding(.horizontal, m.gutter)
                .padding(.top, 4)
            PrgNote(text: "Not saved. Your weight is your trend.")
                .padding(.horizontal, m.gutter)
                .padding(.top, 16)
        }
        .prgMetrics($m)
    }

    private func inputRow<Control: View>(_ title: String, last: Bool = false, @ViewBuilder control: () -> Control) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(BruutFont.text(15, .semibold, type))
                .foregroundStyle(BruutColor.text)
                .lineLimit(type.isAccessibilitySize ? 2 : 1)
            Spacer(minLength: 8)
            control()
        }
        .frame(minHeight: m.prgRow2)
        .overlay(alignment: .bottom) {
            if !last { BruutColor.hair.frame(height: 1) }
        }
    }
}

/// The Maintenance page's arithmetic: pure, so tests can hand it numbers.
enum HltEnergy {
    struct Estimate: Equatable {
        let range: ClosedRange<Int>
        let middle: Int
        /// Outside the people the equations were drawn from.
        let rough: Bool
    }

    /// Heights the equations take, in centimetres.
    static let heights: ClosedRange<Double> = 120...230

    static func clampHeight(_ cm: Double) -> Double { min(heights.upperBound, max(heights.lowerBound, cm)) }

    /// One equation, or with "Skip" both: the lower low and the higher high.
    static func estimate(age: Int, sex: HltSex, activity: TDEE.Activity, heightCm: Double, weightKg: Double) -> Estimate? {
        let sexes: [TDEE.Sex]
        if sex == .male {
            sexes = [.male]
        } else if sex == .female {
            sexes = [.female]
        } else {
            sexes = [.female, .male]
        }
        let all = sexes.compactMap {
            TDEE(adultConfirmed: true, age: age, sex: $0, activity: activity, heightCm: heightCm, weightKg: weightKg)
        }
        guard all.count == sexes.count, let lo = all.map(\.range.lowerBound).min(),
              let hi = all.map(\.range.upperBound).max() else { return nil }
        let mid = all.map(\.estimatedKcal).reduce(0, +) / Double(all.count)
        return Estimate(range: lo...hi, middle: Int((mid / 10).rounded()) * 10, rough: all.contains { $0.beyondReportedSample })
    }

    /// "5′10″" in pounds, "178 cm" in kilograms.
    static func heightText(_ cm: Double, units: BodyUnits) -> String {
        guard units == .imperial else { return "\(Int(cm.rounded())) cm" }
        let inches = Int((cm / 2.54).rounded())
        return "\(inches / 12)′\(inches % 12)″"
    }

    /// An inch at a time in pounds, a centimetre in kilograms.
    static func step(_ cm: Double, by delta: Int, units: BodyUnits) -> Double {
        let next: Double
        if units == .imperial {
            next = (Double(Int((cm / 2.54).rounded()) + delta)) * 2.54
        } else {
            next = Double(Int(cm.rounded()) + delta)
        }
        return clampHeight(next)
    }

    /// A pound or a kilogram at a time.
    static func stepWeight(_ kg: Double, by delta: Int, units: BodyUnits) -> Double {
        let shown = units.mass(kg).rounded() + Double(delta)
        return min(250, max(35, units.kilograms(shown)))
    }

    static func short(_ activity: TDEE.Activity) -> String {
        switch activity {
        case .inactive: "Inactive"
        case .low: "Low"
        case .active: "Active"
        case .very: "Very"
        }
    }
}

// MARK: - Your numbers

/// Protein and BMI from your trend weight and Health's height; FFMI once a
/// body-fat reading exists. The other calculators sit below.
struct HltNumbersPage: View {
    @State private var bodyStore = BodyStore.shared
    @State private var numbers = BodyNumbers.shared
    @State private var adding = false
    @State private var m = BruutMetrics.phone

    var body: some View {
        let units = bodyStore.units
        let stats = numbers.stats
        let facts = HltFacts(trendKg: bodyStore.trend, heightCm: stats.heightCm, bodyFat: stats.bodyFat)
        PrgPage(title: "Your numbers", identifier: "healthNumbers") {
            PrgTitleBlock(label: "From trend weight", title: "Your numbers", m: m)
                .padding(.horizontal, m.gutter)
            if let kg = bodyStore.trend {
                if let cm = stats.heightCm {
                    filled(facts, kg: kg, cm: cm, bodyFat: stats.bodyFat, units: units)
                } else {
                    PrgNote(text: "Needs your height from Apple Health", size: 15, color: BruutColor.grey1)
                        .padding(.horizontal, m.gutter)
                        .padding(.top, 12)
                }
            } else {
                PrgNote(text: "No weigh-ins yet", size: 15, color: BruutColor.grey1)
                    .padding(.horizontal, m.gutter)
                    .padding(.top, 12)
                Button("Add weight") { adding = true }
                    .buttonStyle(BruutPillStyle())
                    .padding(.horizontal, m.gutter)
                    .padding(.top, 12)
                    .accessibilityIdentifier("numbersAddWeight")
            }
            PrgSection(title: "More")
                .padding(.horizontal, m.gutter)
                .padding(.top, m.prgSectionTop)
            NavigationLink { YourNumbersView() } label: {
                PrgRow(glyph: .ruler, title: "Other calculators", last: true, m: m)
            }
            .buttonStyle(PrgRowButtonStyle())
            .padding(.horizontal, m.gutter)
            .padding(.top, 4)
            .accessibilityIdentifier("healthCalculators")
        }
        .prgMetrics($m)
        .sheet(isPresented: $adding) { WeightEntrySheet(store: bodyStore, mode: .new) }
        .task { await numbers.refresh() }
    }

    @ViewBuilder
    private func filled(_ facts: HltFacts, kg: Double, cm: Double, bodyFat: Double?, units: BodyUnits) -> some View {
        let weight = "\(BodyFormat.one(units.mass(kg))) \(units.massSymbol)"
        if let protein = facts.protein {
            PrgCard(m: m) {
                PrgCardLabel(label: "Protein · about", note: "a day")
                PrgNumberRow(value: "\(protein.lowerBound)–\(protein.upperBound)", unit: "g", size: m.tileNumber)
                PrgCaption("1.4–1.8 g per kg")
            }
            .padding(.horizontal, m.gutter)
            .padding(.top, m.small ? 12 : 16)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("numbersProtein")
        }
        if let bmi = facts.bmi {
            PrgCard(m: m) {
                PrgCardLabel(label: "BMI", note: "\(weight) · \(HltEnergy.heightText(cm, units: units))")
                PrgNumberRow(value: String(format: "%.1f", bmi), size: m.tileNumber)
                PrgCaption("Reads high on muscle")
            }
            .padding(.horizontal, m.gutter)
            .padding(.top, m.gap)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("numbersBMI")
        }
        if let ffmi = facts.ffmi, let bodyFat {
            let lean = units.mass(kg * (1 - bodyFat / 100))
            PrgCard(m: m) {
                PrgCardLabel(label: "FFMI", note: "at \(BodyFormat.trimmed(bodyFat))% body fat")
                PrgNumberRow(value: String(format: "%.1f", ffmi), size: m.tileNumber)
                PrgCaption("Lean \(Int(lean.rounded())) \(units.massSymbol) ÷ height²")
            }
            .padding(.horizontal, m.gutter)
            .padding(.top, m.gap)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("numbersFFMI")
        }
    }
}
