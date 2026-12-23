import SwiftUI

/// The lift sheet's How to section, strong without a video: the muscles it works on the figure, setup and kit,
/// numbered steps, key cues, common mistakes, a kit safety line where one
/// matters, and swaps from the library. Coaching comes from `LiftHowTo`
/// (LiftHowToData.swift, which marks its sources); a lift without any says
/// so instead of printing empty labels.
struct LiftHowToView: View {
    let lift: Lift
    /// Opens another lift's sheet, for a swap.
    var openSwap: (Exercise) -> Void = { _ in }
    @Environment(\.dynamicTypeSize) private var type

    private var name: String {
        lift.name.hasSuffix(", volume") ? String(lift.name.dropLast(", volume".count)) : lift.name
    }
    private var exercise: Exercise? { ExerciseLibrary.named(name) }
    private var guide: LiftGuide? { LiftHowTo.guide(for: lift) }

    var body: some View {
        let g = self.guide
        VStack(alignment: .leading, spacing: 12) {
            demonstration
            muscles(g)
            setup(g)
            if let g, !g.steps.isEmpty {
                steps(g.steps)
                if !g.cues.isEmpty { list("Key cues", g.cues, cross: false, id: "howToCues") }
                if !g.mistakes.isEmpty { list("Common mistakes", g.mistakes, cross: true, id: "howToMistakes") }
                if let safety = g.safety { safetyNote(safety) }
            } else {
                notWritten
            }
            swaps
            if let g {
                Text(g.source == .plan ? "Steps from your plan." : "Coaching basics written for Bruut.")
                    .font(BruutFont.text(12, .medium, type))
                    .foregroundStyle(BruutColor.grey2)
                    .padding(.horizontal, 2)
                    .padding(.top, 4)
            }
        }
    }

    // MARK: The card

    /// A section: its caps and a quiet note, then the content on a card.
    private func card<Content: View>(_ title: String, note: String = "", @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                BruutEyebrow(text: title)
                Spacer(minLength: 8)
                if !note.isEmpty {
                    Text(note)
                        .font(BruutFont.text(11, .semibold, type))
                        .foregroundStyle(BruutColor.grey2)
                }
            }
            .padding(.horizontal, 4)
            .accessibilityAddTraits(.isHeader)
            content()
                .frame(maxWidth: .infinity, alignment: .leading)
                .bruutSurface()
        }
    }

    private var rule: some View { Rectangle().fill(BruutColor.hair).frame(height: 1) }

    // MARK: Demonstration

    /// The lift's demonstration key, for library lifts.
    private var slug: String? { ExerciseArt.slug(for: name) }

    /// Whether Bruut's own demonstration exists for this lift yet.
    private var demoReady: Bool { slug.map { DemonstrationProvider.demonstration(for: $0) != nil } ?? false }

    /// A real demonstration gets its own card, full width. Until then the
    /// shared placeholder sits small and silent beside the muscle figure
    /// (see `muscles`), so the slot is kept without an empty box or words.
    @ViewBuilder private var demonstration: some View {
        if let slug, demoReady {
            ExerciseArtLoop(slug: slug)
                .frame(height: 220)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .bruutSurface()
        }
    }

    // MARK: Muscles

    private func mainWords(_ g: LiftGuide?) -> String { g?.main ?? lift.primary }

    private func helperWords(_ g: LiftGuide?) -> String {
        if let g { return g.helpers }
        return lift.secondary == "nothing else" ? "" : lift.secondary
    }

    private func muscles(_ g: LiftGuide?) -> some View {
        let main = Muscle.named(in: mainWords(g))
        let helpers = Muscle.named(in: helperWords(g)).filter { !main.contains($0) }
        let week = Muscle.works(primary: mainWords(g), secondary: helperWords(g))
        return card("Muscles worked", note: exercise?.pattern.rawValue ?? lift.primary) {
            VStack(spacing: 0) {
                HStack(alignment: .center, spacing: 8) {
                    if let slug, !demoReady {
                        // The demonstration's place, silent: the placeholder only.
                        ExerciseArtLoop(slug: slug)
                            .frame(width: 104, height: 150)
                            .accessibilityHidden(true)
                    }
                    MuscleMapView(mode: .sets, week: week, selected: .constant(nil), interactive: false, fresh: Set(main))
                        .frame(height: slug != nil && !demoReady ? 170 : 210)
                        .frame(maxWidth: .infinity)
                }
                .padding(12)
                rule
                legend("Main", main.isEmpty ? [lift.primary] : main.map(\.name), swatch: MuscleShade.high,
                       divider: !helpers.isEmpty)
                if !helpers.isEmpty {
                    legend("Helping", helpers.map(\.name), swatch: MuscleShade.moderate, divider: false)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(musclesSpoken(main: main, helpers: helpers))
        .accessibilityIdentifier("howToMuscles")
    }

    private func legend(_ title: String, _ names: [String], swatch: Color, divider: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 3, style: .continuous).fill(swatch)
                    .frame(width: 12, height: 12)
                    .alignmentGuide(.firstTextBaseline) { d in d[.bottom] - 1 }
                Text(title)
                    .font(BruutFont.text(13, .semibold, type))
                    .foregroundStyle(BruutColor.grey1)
            }
            .frame(width: 92, alignment: .leading)
            Text(names.joined(separator: ", "))
                .font(BruutFont.text(15, .semibold, type))
                .foregroundStyle(BruutColor.text)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) { if divider { rule.padding(.leading, 14) } }
    }

    private func musclesSpoken(main: [Muscle], helpers: [Muscle]) -> String {
        var s = "Muscles worked. Main: \((main.isEmpty ? [lift.primary] : main.map(\.name)).joined(separator: ", "))."
        if !helpers.isEmpty { s += " Helping: \(helpers.map(\.name).joined(separator: ", "))." }
        return s
    }

    // MARK: Setup

    private var kitLine: String {
        var bits = [lift.equipment.label]
        if let e = exercise {
            bits.append(contentsOf: e.stations.map(\.title))
            if e.unilateral { bits.append("one side at a time") }
            else if e.equipment == .dumbbell || e.equipment == .kettlebell { bits.append(e.hands == 2 ? "a pair" : "one") }
        }
        return bits.joined(separator: " · ")
    }

    /// One numbered or marked line of a card.
    private func line(_ text: String, mark: some View, divider: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            mark.frame(width: 24, alignment: .leading)
            Text(text)
                .font(BruutFont.text(15, .medium, type))
                .foregroundStyle(BruutColor.text)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .overlay(alignment: .bottom) { if divider { rule.padding(.leading, 50) } }
    }

    private func setup(_ g: LiftGuide?) -> some View {
        let lines = g?.setup ?? []
        let gap = exercise.flatMap { HomeKit.missing($0) }
        return card("Setup") {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    TrnLiftGlyph(name: name, color: BruutColor.text)
                        .frame(width: 24)
                    Text(kitLine)
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 48)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Equipment: \(kitLine)")
                if let gap {
                    rule.padding(.leading, 14)
                    Text("Your home gym has no \(gap.title.lowercased()). Try a swap below.")
                        .font(BruutFont.text(13, .semibold, type))
                        .foregroundStyle(BruutColor.redText)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 14)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
                ForEach(Array(lines.enumerated()), id: \.offset) { _, text in
                    rule.padding(.leading, 14)
                    line(text, mark: Circle().fill(BruutColor.grey2).frame(width: 5, height: 5), divider: false)
                }
            }
        }
        .accessibilityIdentifier("howToSetup")
    }

    // MARK: Steps

    private func steps(_ steps: [String]) -> some View {
        card("How to do it", note: "\(steps.count) \(steps.count == 1 ? "step" : "steps")") {
            VStack(spacing: 0) {
                ForEach(Array(steps.enumerated()), id: \.offset) { i, step in
                    line(step, mark: Text("\(i + 1)").font(BruutFont.wide(15, type)).foregroundStyle(BruutColor.grey1),
                         divider: i < steps.count - 1)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Step \(i + 1) of \(steps.count). \(step)")
                }
            }
        }
        .accessibilityIdentifier("howToSteps")
    }

    private func list(_ title: String, _ items: [String], cross: Bool, id: String) -> some View {
        card(title) {
            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                    line(item, mark: BruutGlyphShape(d: cross ? "M3 3l8 8M11 3l-8 8" : "M2.5 7.5l3 3 6-7")
                        .stroke(cross ? BruutColor.grey2 : BruutColor.text,
                                style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        .frame(width: 12, height: 12), divider: i < items.count - 1)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }

    private func safetyNote(_ text: String) -> some View {
        card("Safety") {
            Text(text)
                .font(BruutFont.text(15, .medium, type))
                .foregroundStyle(BruutColor.grey1)
                .fixedSize(horizontal: false, vertical: true)
                .padding(14)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("howToSafety")
    }

    private var notWritten: some View {
        card("How to do it") {
            Text("Step-by-step coaching for \(HomeLiftName.shown(name)) isn’t written yet. The muscles and equipment above come from the exercise library.")
                .font(BruutFont.text(15, .medium, type))
                .foregroundStyle(BruutColor.grey1)
                .fixedSize(horizontal: false, vertical: true)
                .padding(14)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("howToNotWritten")
    }

    // MARK: Swaps

    @ViewBuilder private var swaps: some View {
        let alternatives = ExerciseLibrary.alternatives(to: name)
        if !alternatives.isEmpty {
            card("Swap for", note: "Same movement") {
                VStack(spacing: 0) {
                    ForEach(Array(alternatives.enumerated()), id: \.element.id) { i, e in
                        Button {
                            Feel.selection()
                            openSwap(e)
                        } label: {
                            HStack(spacing: 12) {
                                TrnLiftGlyph(name: e.name)
                                    .frame(width: 24)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(HomeLiftName.shown(e.name))
                                        .font(BruutFont.text(15, .semibold, type))
                                        .foregroundStyle(BruutColor.text)
                                        .lineLimit(type.isAccessibilitySize ? 3 : 1)
                                    Text(e.detail)
                                        .font(BruutFont.text(13, .medium, type))
                                        .foregroundStyle(BruutColor.grey2)
                                        .lineLimit(type.isAccessibilitySize ? 3 : 1)
                                }
                                Spacer(minLength: 0)
                                BruutEndChevron(size: 9, color: BruutColor.grey3)
                            }
                            .padding(.horizontal, 14)
                            .frame(minHeight: 56)
                            .contentShape(.rect)
                        }
                        .buttonStyle(BruutPressStyle())
                        .overlay(alignment: .bottom) { if i < alternatives.count - 1 { rule.padding(.leading, 50) } }
                        .accessibilityHint("Opens its history and how to")
                        .accessibilityIdentifier("swap-\(e.id)")
                    }
                }
            }
        }
    }
}
