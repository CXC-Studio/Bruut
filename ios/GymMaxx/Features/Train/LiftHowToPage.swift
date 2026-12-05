import SwiftUI

/// A lift's how-to as a page of its own (from a lift's art tile, or the
/// library): the name as the hero, the muscles in a sentence, the halftone
/// figure front and back, then setup, the steps, the cues, the mistakes, a
/// safety line and swaps, each as short numbered lines. The demonstration
/// slot stays silent until Bruut films its own: no drawing, no words, no
/// third-party media. Every line comes from `LiftHowTo`.
struct LiftHowToPage: View {
    let name: String
    /// The library lift with this phone's history, built once.
    @State private var lift: Lift
    @State private var history: Lift?
    @State private var swap: Lift?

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
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g4) {
                BackHeader(title: "How to") {
                    Button { history = lift } label: {
                        GreyPill(title: "History", icon: "chart.line.uptrend.xyaxis")
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("howToHistory")
                }
                VStack(alignment: .leading, spacing: Space.g2) {
                    Text(name)
                        .wide(.screen)
                        .lineLimit(2)
                        .minimumScaleFactor(0.6)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("howToName")
                    Text(musclesLine(main: mainWords, helpers: helperWords))
                        .font(.subheadline)
                        .foregroundStyle(Color.white.opacity(0.86))
                        .fixedSize(horizontal: false, vertical: true)
                }
                figure(main: mainWords, helpers: helperWords)

                VStack(alignment: .leading, spacing: Space.g4) {
                    section("Setup", trailing: kitLine(lift), lines: guide?.setup ?? [], id: "howToSetup")
                    if let guide, !guide.steps.isEmpty {
                        section("How to do it", trailing: countLabel(guide.steps.count, "step"), lines: guide.steps, id: "howToSteps")
                        section("Key cues", lines: guide.cues, id: "howToCues")
                        section("Common mistakes", lines: guide.mistakes, id: "howToMistakes")
                        if let safety = guide.safety {
                            section("Safety", lines: [safety], numbered: false, id: "howToSafety")
                        }
                    } else {
                        section("How to do it",
                                lines: ["Step-by-step coaching for \(name) isn't written yet. The muscles and kit come from the exercise library."],
                                numbered: false, id: "howToNotWritten")
                    }
                    swaps
                    if let guide {
                        Text(guide.source == .plan
                             ? "Steps from your plan. Technique cues, not medical advice."
                             : "Coaching basics written for Bruut. Technique cues, not medical advice.")
                            .font(.caption)
                            .foregroundStyle(Sprint.faint)
                    }
                }
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, 120)
        }
        .scrollIndicators(.hidden)
        .aheadPage()
        .accessibilityIdentifier("howToPage")
        .sheet(item: $history) { l in LiftDetailSheet(lift: l, footer: "Close", startPane: .history) }
        .sheet(item: $swap) { l in LiftDetailSheet(lift: l, footer: "Close", startPane: .how) }
    }

    /// "Chest, with front delts and triceps."
    private func musclesLine(main: String, helpers: String) -> String {
        let m = main.prefix(1).uppercased() + main.dropFirst()
        return helpers.isEmpty ? "\(m)." : "\(m), with \(helpers.lowercased())."
    }

    /// The halftone figure, front and back: the main muscles full, the
    /// helpers mid. A real demonstration, once filmed, sits above it.
    private func figure(main: String, helpers: String) -> some View {
        let mainMuscles = Muscle.named(in: main)
        let slug = ExerciseArt.slug(for: name)
        let demo = slug.map { DemonstrationProvider.demonstration(for: $0) != nil } ?? false
        return VStack(spacing: 0) {
            if let slug, demo {
                ExerciseArtLoop(slug: slug)
                    .frame(height: 200)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Space.g3)
                TileRule()
            }
            // The halftone figure, front and back: today's main muscles lit.
            HStack(spacing: Space.g4) {
                HalftoneBody(side: .front, lit: Set(mainMuscles), spacing: 3.0)
                    .frame(width: 112, height: 170)
                HalftoneBody(side: .back, lit: Set(mainMuscles), spacing: 3.0)
                    .frame(width: 112, height: 170)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, Space.g4)
        }
        .aheadTile()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Muscles worked: \(main)\(helpers.isEmpty ? "" : ", helped by \(helpers)").")
    }

    private func kitLine(_ lift: Lift) -> String {
        var bits = [lift.equipment.label]
        if let e = exercise { bits.append(contentsOf: e.stations.map { $0.title.lowercased() }) }
        return bits.joined(separator: " · ")
    }

    /// A small caps head, then short numbered lines.
    @ViewBuilder
    private func section(_ title: String, trailing: String? = nil, lines: [String], numbered: Bool = true, id: String) -> some View {
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: Space.g2) {
                HStack {
                    Caps(text: title)
                    Spacer(minLength: Space.g2)
                    if let trailing {
                        Text(trailing).font(.caption.weight(.medium)).foregroundStyle(Sprint.muted).lineLimit(1)
                    }
                }
                .accessibilityAddTraits(.isHeader)
                ForEach(Array(lines.enumerated()), id: \.offset) { i, line in
                    HStack(alignment: .firstTextBaseline, spacing: Space.g3) {
                        if numbered {
                            Text("\(i + 1)").font(.subheadline.weight(.bold)).frame(width: 14, alignment: .leading)
                        }
                        Text(line).font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .accessibilityIdentifier(id)
        }
    }

    @ViewBuilder private var swaps: some View {
        let alternatives = ExerciseLibrary.alternatives(to: name)
        if !alternatives.isEmpty {
            VStack(spacing: 0) {
                TileHead(title: "Swap for", trailing: "Same movement")
                ForEach(Array(alternatives.enumerated()), id: \.element.id) { i, e in
                    Button { swap = LiftHistory.apply(Lift.fresh(e)) } label: {
                        HStack(spacing: Space.g3) {
                            LiftThumb(name: e.name, glyph: e.glyph, size: 30)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(e.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                                Text(e.detail).font(.caption.weight(.medium)).foregroundStyle(Sprint.muted).lineLimit(1)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Sprint.faint)
                        }
                        .padding(.horizontal, 16)
                        .frame(minHeight: 50)
                        .contentShape(.rect)
                    }
                    .pressFeel()
                    .overlay(alignment: .bottom) { if i < alternatives.count - 1 { TileRule().padding(.leading, 58) } }
                    .accessibilityHint("Opens its history and how to")
                    .accessibilityIdentifier("swap-\(e.id)")
                }
            }
            .aheadTile()
        }
    }
}
