import SwiftUI

/// A lift's how-to as a page of its own (from a lift's art tile, or the
/// library), in Train's page kit: the name, the muscles in a sentence, your
/// best and last top set and the halftone figure, then setup, the steps,
/// the cues, the mistakes, a safety line and swaps, each as short numbered
/// lines. The demonstration slot stays silent until Bruut films its own:
/// no drawing, no words, no third-party media. Every line comes from
/// `LiftHowTo`.
struct LiftHowToPage: View {
    let name: String
    /// The library lift with this phone's history, built once.
    @State private var lift: Lift
    @State private var history: Lift?
    @Environment(\.dynamicTypeSize) private var type

    init(name: String) {
        self.name = name
        let e = ExerciseLibrary.named(name) ?? ExerciseLibrary.all[0]
        _lift = State(initialValue: LiftHistory.apply(Lift.fresh(e)))
    }

    private var exercise: Exercise? { ExerciseLibrary.named(name) }

    var body: some View {
        let guide = LiftHowTo.guide(for: lift)
        let mainWords = guide?.main ?? lift.primary
        let helperWords = guide?.helpers ?? (lift.secondary == "nothing else" ? "" : lift.secondary)
        let onHistory: () -> Void = {
            Feel.selection()
            history = lift
        }
        TrnPage(title: "How to", action: "History", actionID: "howToHistory", onAction: onHistory) {
            TrnTitle(label: kitLine(lift), title: HomeLiftName.shown(name))
                .accessibilityIdentifier("howToName")
            liftCard(main: mainWords, helpers: helperWords)
                .padding(.top, 12)
            section("Setup", lines: guide?.setup ?? [], id: "howToSetup")
            if let guide, !guide.steps.isEmpty {
                section("How to do it", trailing: "\(guide.steps.count) \(guide.steps.count == 1 ? "step" : "steps")",
                        lines: guide.steps, id: "howToSteps")
                section("Key cues", lines: guide.cues, id: "howToCues")
                section("Common mistakes", lines: guide.mistakes, id: "howToMistakes")
                if let safety = guide.safety {
                    section("Safety", lines: [safety], numbered: false, id: "howToSafety")
                }
            } else {
                section("How to do it",
                        lines: ["Step-by-step coaching for \(name) isn’t written yet. The muscles and equipment come from the exercise library."],
                        numbered: false, id: "howToNotWritten")
            }
            swaps
            if let guide {
                TrnNote(text: guide.source == .plan ? "Steps from your plan." : "Coaching basics written for Bruut.", size: 12)
                    .padding(.top, 16)
            }
        }
        .accessibilityIdentifier("howToPage")
        .sheet(item: $history) { l in LiftDetailSheet(lift: l, footer: "Close", startPane: .history) }
    }

    /// The muscles in a sentence (the main ones white), your best and last
    /// top set, and the halftone figure with the main muscles lit. A real
    /// demonstration, once filmed, sits above it.
    private func liftCard(main: String, helpers: String) -> some View {
        let mainMuscles = Set(Muscle.named(in: main))
        let side = HalftonePick.side(for: mainMuscles)
        // Only the helpers this side of the body shows.
        let helping = Set(Muscle.named(in: helpers)).subtracting(mainMuscles)
            .intersection(MuscleShapes.boxes(side).map(\.muscle))
        let slug = ExerciseArt.slug(for: name)
        let demo = slug.map { DemonstrationProvider.demonstration(for: $0) != nil } ?? false
        let sets = Motion.uiTesting
            ? PlateWall.currentSets().filter { $0.lift.lowercased() == name.lowercased() && $0.dropOf == nil }
            : LiftHistory.compatibleSets(for: lift)
        let best = LiftHistory.topComparable(sets, for: lift)
        let lastDate = sets.map(\.date).max()
        let last = LiftHistory.topComparable(sets.filter { $0.date == lastDate }, for: lift)
        let m = main.prefix(1).uppercased() + main.dropFirst()
        return VStack(alignment: .leading, spacing: 0) {
            if let slug, demo {
                ExerciseArtLoop(slug: slug)
                    .frame(height: 200)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 12)
            }
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 0) {
                    let rest = helpers.isEmpty ? "." : ", with \(helpers.lowercased())."
                    Text("\(Text(verbatim: m).foregroundStyle(BruutColor.text))\(Text(verbatim: rest).foregroundStyle(BruutColor.grey1))")
                        .font(BruutFont.text(15, .medium, type))
                        .fixedSize(horizontal: false, vertical: true)
                    if best != nil || last != nil {
                        // One over the other: the column is about as tall as
                        // the figure beside it.
                        VStack(alignment: .leading, spacing: 14) {
                            if let best { stat("Your best", best) }
                            if let last, last != best { stat("Last time", last) }
                        }
                        .padding(.top, 14)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(spacing: 8) {
                    ZStack {
                        // Everything the lift works at 45%, then the main
                        // muscles alone in full over it.
                        HalftoneBody(side: side, lit: mainMuscles.union(helping), spacing: 3.0,
                                     litColor: BruutColor.text.opacity(helping.isEmpty ? 1 : 0.45))
                        if !helping.isEmpty {
                            HalftoneBody(side: side, lit: mainMuscles, spacing: 3.0, tint: .clear, litColor: BruutColor.text)
                        }
                    }
                    .frame(width: 88, height: 160)
                    if !helping.isEmpty {
                        HStack(spacing: 10) {
                            key("Main", 1)
                            key("Helps", 0.45)
                        }
                        .fixedSize()
                    }
                }
                // The sentence beside it says which muscles.
                .accessibilityHidden(true)
            }
        }
        .trnCard()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Muscles worked: \(main)\(helpers.isEmpty ? "" : ", helped by \(helpers)").")
    }

    /// The figure's key: a dot as bright as its muscles, and the word.
    private func key(_ word: String, _ strength: Double) -> some View {
        HStack(spacing: 4) {
            Circle().fill(BruutColor.text.opacity(strength)).frame(width: 6, height: 6)
            Text(word)
                .font(BruutFont.text(11, .semibold, min(type, .xLarge)))
                .foregroundStyle(BruutColor.grey2)
        }
    }

    /// "YOUR BEST" over "405 × 2".
    private func stat(_ label: String, _ s: LoggedSet) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            BruutEyebrow(text: label)
            if s.weight > 0 {
                BruutNumber(value: "\(Units.number(s.weight)) × \(s.reps)", size: 17)
            } else {
                BruutNumber(value: "\(s.reps)", unit: "reps", size: 17)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func kitLine(_ lift: Lift) -> String {
        var bits = [lift.equipment.label]
        if let e = exercise { bits.append(contentsOf: e.stations.map { $0.title.lowercased() }) }
        return bits.joined(separator: " · ")
    }

    /// A section: its head and a quiet note, then numbered lines on a card.
    @ViewBuilder
    private func section(_ title: String, trailing: String? = nil, lines: [String], numbered: Bool = true, id: String) -> some View {
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                TrnSection(title: title, note: trailing ?? "", bottom: 10)
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { i, line in
                        HStack(alignment: .firstTextBaseline, spacing: 14) {
                            if numbered {
                                Text("\(i + 1)")
                                    .font(BruutFont.wide(13, type))
                                    .foregroundStyle(BruutColor.grey2)
                                    .frame(width: 18, alignment: .leading)
                            }
                            Text(line)
                                .font(BruutFont.text(15, .medium, type))
                                .foregroundStyle(BruutColor.text)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 11)
                        .overlay(alignment: .top) {
                            if i > 0 { Rectangle().fill(BruutColor.hair).frame(height: 1) }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .trnCard(top: 2, bottom: 2)
            }
            .accessibilityIdentifier(id)
        }
    }

    /// Lifts of the same movement: each opens its own how-to.
    @ViewBuilder private var swaps: some View {
        let alternatives = ExerciseLibrary.alternatives(to: name)
        if !alternatives.isEmpty {
            TrnSection(title: "Swap for", note: "Same movement", bottom: 10)
            VStack(spacing: 0) {
                ForEach(Array(alternatives.enumerated()), id: \.element.id) { i, e in
                    NavigationLink(value: Route.howTo(e.name)) {
                        TrnRow(title: HomeLiftName.shown(e.name), sub: e.detail, last: i == alternatives.count - 1, inset: true) {
                            TrnLiftGlyph(name: e.name)
                        }
                    }
                    .buttonStyle(BruutPressStyle())
                    .accessibilityHint("Opens its how to")
                    .accessibilityIdentifier("swap-\(e.id)")
                }
            }
            .trnCard(top: 2, bottom: 2)
        }
    }
}
