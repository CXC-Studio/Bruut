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

    private var name: String {
        lift.name.hasSuffix(", volume") ? String(lift.name.dropLast(", volume".count)) : lift.name
    }
    private var exercise: Exercise? { ExerciseLibrary.named(name) }
    private var guide: LiftGuide? { LiftHowTo.guide(for: lift) }

    var body: some View {
        let g = self.guide
        VStack(alignment: .leading, spacing: Space.g3) {
            demonstration
            muscles(g)
            setup(g)
            if let g, !g.steps.isEmpty {
                steps(g.steps)
                if !g.cues.isEmpty { list("Key cues", g.cues, symbol: "checkmark", ink: .white, id: "howToCues") }
                if !g.mistakes.isEmpty { list("Common mistakes", g.mistakes, symbol: "xmark", ink: Sprint.muted, id: "howToMistakes") }
                if let safety = g.safety { safetyNote(safety) }
            } else {
                notWritten
            }
            swaps
            if let g {
                Text(g.source == .plan
                     ? "Steps from your plan. Technique cues, not medical advice."
                     : "Coaching basics written for Bruut. Technique cues, not medical advice.")
                    .font(.caption)
                    .foregroundStyle(Sprint.faint)
                    .padding(.horizontal, 2)
                    .padding(.top, Space.g1)
            }
        }
    }

    // MARK: Demonstration

    /// The lift's demonstration key, for library lifts.
    private var slug: String? { ExerciseArt.slug(for: name) }

    /// Whether Bruut's own demonstration exists for this lift yet.
    private var demoReady: Bool { slug.map { DemonstrationProvider.demonstration(for: $0) != nil } ?? false }

    /// A real demonstration gets its own board, full width. Until then the
    /// shared placeholder sits small and silent beside the muscle figure
    /// (see `muscles`), so the slot is kept without an empty box or words.
    @ViewBuilder private var demonstration: some View {
        if let slug, demoReady {
            ExerciseArtLoop(slug: slug)
                .frame(height: 220)
                .frame(maxWidth: .infinity)
                .padding(.vertical, Space.g3)
                .boardCard()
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
        return LiftBoard("Muscles worked") {
            Text(exercise?.pattern.rawValue ?? lift.primary).boardTag(14).foregroundStyle(Sprint.muted)
        } content: {
            VStack(spacing: 0) {
                HStack(alignment: .center, spacing: Space.g2) {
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
                .padding(.horizontal, Space.g3)
                .padding(.vertical, Space.g3)
                BoardRule()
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
        HStack(alignment: .firstTextBaseline, spacing: Space.g3) {
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 3, style: .continuous).fill(swatch)
                    .frame(width: 12, height: 12)
                    .alignmentGuide(.firstTextBaseline) { d in d[.bottom] - 1 }
                Text(title).boardTag(15)
            }
            .frame(width: 92, alignment: .leading)
            Text(names.joined(separator: ", "))
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, Space.g3)
        .overlay(alignment: .bottom) { if divider { BoardRule().padding(.leading, 14) } }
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

    private func setup(_ g: LiftGuide?) -> some View {
        let lines = g?.setup ?? []
        let gap = exercise.flatMap { HomeKit.missing($0) }
        return LiftBoard("Setup") {
            EmptyView()
        } content: {
            VStack(spacing: 0) {
                HStack(spacing: Space.g3) {
                    EquipmentIcon(kind: lift.glyph, filled: true, size: 22, weight: .bold)
                        .foregroundStyle(Color.white)
                        .frame(width: 28)
                    Text(kitLine).font(.subheadline.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 48)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Kit: \(kitLine)")
                if let gap {
                    BoardRule().padding(.leading, 14)
                    HStack(spacing: Space.g3) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(Sprint.warning)
                            .frame(width: 28)
                        Text("Your home gym has no \(gap.title.lowercased()). Try a swap below.")
                            .tSub()
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: 44)
                    .accessibilityElement(children: .combine)
                }
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    BoardRule().padding(.leading, 14)
                    HStack(alignment: .firstTextBaseline, spacing: Space.g3) {
                        Circle().fill(Sprint.muted).frame(width: 5, height: 5)
                            .frame(width: 28)
                            .alignmentGuide(.firstTextBaseline) { d in d[.bottom] + 4 }
                        Text(line).font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, Space.g3)
                }
            }
        }
        .accessibilityIdentifier("howToSetup")
    }

    // MARK: Steps

    private func steps(_ steps: [String]) -> some View {
        LiftBoard("How to do it") {
            Text(countLabel(steps.count, "step")).boardTag(14).foregroundStyle(Sprint.muted)
        } content: {
            VStack(spacing: 0) {
                ForEach(Array(steps.enumerated()), id: \.offset) { i, step in
                    HStack(alignment: .firstTextBaseline, spacing: Space.g3) {
                        Text("\(i + 1)")
                            .font(.numeral(30))
                            .frame(width: 28, alignment: .leading)
                        Text(step)
                            .font(.body)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, Space.g3)
                    .overlay(alignment: .bottom) { if i < steps.count - 1 { BoardRule().padding(.leading, 54) } }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Step \(i + 1) of \(steps.count). \(step)")
                }
            }
        }
        .accessibilityIdentifier("howToSteps")
    }

    private func list(_ title: String, _ items: [String], symbol: String, ink: Color, id: String) -> some View {
        LiftBoard(title) {
            EmptyView()
        } content: {
            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                    HStack(alignment: .firstTextBaseline, spacing: Space.g3) {
                        Image(systemName: symbol)
                            .font(.system(size: 12, weight: .black))
                            .foregroundStyle(ink)
                            .frame(width: 28)
                        Text(item).font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, Space.g3)
                    .overlay(alignment: .bottom) { if i < items.count - 1 { BoardRule().padding(.leading, 54) } }
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }

    private func safetyNote(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.g3) {
            Image(systemName: "shield.lefthalf.filled")
                .font(.footnote.weight(.bold))
                .foregroundStyle(Sprint.info)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text("Safety").boardTag(15)
                Text(text).font(.subheadline).foregroundStyle(Sprint.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .boardCard()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("howToSafety")
    }

    private var notWritten: some View {
        LiftBoard("How to do it") {
            EmptyView()
        } content: {
            HStack(alignment: .top, spacing: Space.g3) {
                Image(systemName: "pencil.line")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Sprint.muted)
                    .frame(width: 28)
                Text("Step-by-step coaching for \(name) isn't written yet. The muscles and kit above come from the exercise library.")
                    .tSub()
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(14)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("howToNotWritten")
    }

    // MARK: Swaps

    @ViewBuilder private var swaps: some View {
        let alternatives = ExerciseLibrary.alternatives(to: name)
        if !alternatives.isEmpty {
            LiftBoard("Swap for") {
                Text("Same movement").boardTag(14).foregroundStyle(Sprint.muted)
            } content: {
                VStack(spacing: 0) {
                    ForEach(Array(alternatives.enumerated()), id: \.element.id) { i, e in
                        Button { openSwap(e) } label: {
                            HStack(spacing: Space.g3) {
                                LiftThumb(name: e.name, glyph: e.glyph, size: 36)
                                TitleSub(title: e.name, sub: e.detail)
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(Sprint.faint)
                            }
                            .padding(.horizontal, 14)
                            .frame(minHeight: 56)
                            .contentShape(.rect)
                        }
                        .pressFeel()
                        .overlay(alignment: .bottom) { if i < alternatives.count - 1 { BoardRule().padding(.leading, 62) } }
                        .accessibilityHint("Opens its history and how to")
                        .accessibilityIdentifier("swap-\(e.id)")
                    }
                }
            }
        }
    }
}
