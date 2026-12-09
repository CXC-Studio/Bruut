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
            VStack(alignment: .leading, spacing: 12) {
                BackHeader(title: "How to", date: Day.header(HomeDemo.now)) {
                    Button { history = lift } label: {
                        GreyPill(title: "History", icon: "chart.line.uptrend.xyaxis")
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("howToHistory")
                }
                liftCard(main: mainWords, helpers: helperWords)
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
                        .padding(.horizontal, 4)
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

    /// The lift as a card (train-pages.html, `?shot=howto`): its kit in
    /// caps, the name, the muscles in a sentence (the main ones white), your
    /// best and last top set, and the halftone figure on the right with the
    /// main muscles lit. A real demonstration, once filmed, sits above it.
    private func liftCard(main: String, helpers: String) -> some View {
        let mainMuscles = Set(Muscle.named(in: main))
        let slug = ExerciseArt.slug(for: name)
        let demo = slug.map { DemonstrationProvider.demonstration(for: $0) != nil } ?? false
        let sets = PlateWall.currentSets().filter { $0.lift.lowercased() == name.lowercased() && $0.dropOf == nil }
        let best = sets.max { a, b in a.weight == b.weight ? a.reps < b.reps : a.weight < b.weight }
        let lastDate = sets.map(\.date).max()
        let last = sets.filter { $0.date == lastDate }.max { a, b in a.weight == b.weight ? a.reps < b.reps : a.weight < b.weight }
        return VStack(alignment: .leading, spacing: 0) {
            if let slug, demo {
                ExerciseArtLoop(slug: slug)
                    .frame(height: 200)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, Space.g3)
            }
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 0) {
                    TrainCaps(text: kitLine(lift))
                    Text(name)
                        .font(TrainLook.title)
                        .tracking(-0.045 * TrainLook.titleSize)
                        .foregroundStyle(Color.white)
                        .lineLimit(2)
                        .minimumScaleFactor(0.55)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 6)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("howToName")
                    TileType.text(musclesWords(main: main, helpers: helpers), size: 15, plain: TrainLook.second)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 12)
                    if best != nil || last != nil {
                        HStack(alignment: .top, spacing: 22) {
                            if let best { stat("Your best", best) }
                            if let last, last != best { stat("Last time", last) }
                        }
                        .padding(.top, 14)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                HalftoneBody(side: HalftonePick.side(for: mainMuscles), lit: mainMuscles, spacing: 3.0)
                    .frame(width: 104, height: 190)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 18)
        .background(TrainCardBackground())
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Muscles worked: \(main)\(helpers.isEmpty ? "" : ", helped by \(helpers)").")
    }

    /// "YOUR BEST" caps over "405 × 2".
    private func stat(_ label: String, _ s: LoggedSet) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            TrainCaps(text: label)
            Text(s.weight > 0 ? "\(Units.number(s.weight)) × \(s.reps)" : "\(s.reps) reps")
                .font(TrainLook.howToStat)
                .tracking(-0.03 * 17)
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .fixedSize()
        }
        .accessibilityElement(children: .combine)
    }

    /// "Hamstrings, glutes and lower back, with quads ...": the main
    /// muscles white, the helpers grey.
    private func musclesWords(main: String, helpers: String) -> TileWords {
        let m = main.prefix(1).uppercased() + main.dropFirst()
        if helpers.isEmpty { return TileWords([.bold(m), .plain(".")]) }
        return TileWords([.bold(m), .plain(", with \(helpers.lowercased()).")])
    }

    private func kitLine(_ lift: Lift) -> String {
        var bits = [lift.equipment.label]
        if let e = exercise { bits.append(contentsOf: e.stations.map { $0.title.lowercased() }) }
        return bits.joined(separator: " · ")
    }

    /// A card per section: its caps and a grey note on the right, then
    /// numbered rows (the number Unbounded, the line Inter 15) over hairlines.
    @ViewBuilder
    private func section(_ title: String, trailing: String? = nil, lines: [String], numbered: Bool = true, id: String) -> some View {
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    TrainCaps(text: title)
                    Spacer(minLength: Space.g2)
                    if let trailing {
                        TrainCaps(text: trailing, color: TrainLook.second)
                    }
                }
                .padding(.bottom, 8)
                .accessibilityAddTraits(.isHeader)
                ForEach(Array(lines.enumerated()), id: \.offset) { i, line in
                    HStack(alignment: .center, spacing: 14) {
                        if numbered {
                            Text("\(i + 1)")
                                .font(TrainLook.howToNumber)
                                .foregroundStyle(TrainLook.second)
                                .frame(width: 18, alignment: .leading)
                        }
                        Text(line)
                            .font(TrainLook.howToLine)
                            .foregroundStyle(Color.white.opacity(0.9))
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 11)
                    .overlay(alignment: .top) { if i > 0 { TrainRule() } }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 18)
            .padding(.bottom, 6)
            .background(TrainCardBackground())
            .accessibilityIdentifier(id)
        }
    }

    @ViewBuilder private var swaps: some View {
        let alternatives = ExerciseLibrary.alternatives(to: name)
        if !alternatives.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    TrainCaps(text: "Swap for")
                    Spacer()
                    TrainCaps(text: "Same movement", color: TrainLook.second)
                }
                .padding(.bottom, 6)
                ForEach(Array(alternatives.enumerated()), id: \.element.id) { i, e in
                    Button { swap = LiftHistory.apply(Lift.fresh(e)) } label: {
                        HStack(spacing: 11) {
                            LiftThumb(name: e.name, glyph: e.glyph, size: 30)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(e.name).font(TrainLook.rowName).foregroundStyle(Color.white).lineLimit(1)
                                Text(e.detail).font(TrainLook.rowScheme).foregroundStyle(TrainLook.quietInk).lineLimit(1)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(TrainLook.chevron)
                        }
                        .frame(minHeight: 50)
                        .contentShape(.rect)
                    }
                    .pressFeel()
                    .overlay(alignment: .top) { if i > 0 { TrainRule() } }
                    .accessibilityHint("Opens its history and how to")
                    .accessibilityIdentifier("swap-\(e.id)")
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 18)
            .padding(.bottom, 6)
            .background(TrainCardBackground())
        }
    }
}
