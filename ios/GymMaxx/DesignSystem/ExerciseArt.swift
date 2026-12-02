import SwiftUI

// Exercise demonstrations.
//
// Bruut is making its own lift demonstrations. Until a lift has one, every
// place that would show it draws an in-house placeholder from the lift's
// equipment glyph: a bold solid glyph tile when small (lists, the logger)
// and a "Demonstration coming soon" panel when large (How to).
//
// To add a demonstration:
// 1. Put its frames in an asset catalog under Resources (for example a new
//    Demonstrations.xcassets), as template images if they should take the
//    tint the call site passes.
// 2. Add one entry to `DemonstrationProvider.catalog`, keyed by the lift's
//    `Exercise.id` in ExerciseLibrary ("bb-bench"), with the frame names in
//    play order.
// ExerciseArtLoop then plays it, LiftThumb shows its poster frame, and no
// call site changes. In a debug build, `ExerciseArt.missing` lists the
// library lifts still on the placeholder, and DemonstrationTests checks that
// every catalog entry names a real lift and real frames.

/// One of Bruut's own demonstrations: image set names, played in order and
/// looped down and back up.
nonisolated struct ExerciseDemonstration: Sendable, Hashable {
    let frames: [String]
    /// Line art that takes the call site's tint. Full-colour frames: false.
    var template = true

    /// The frame shown when it can't play: list thumbnails, Reduce Motion
    /// on a small tile, UI tests.
    var poster: String? { frames.isEmpty ? nil : frames[frames.count / 2] }
}

/// Where demonstrations come from, keyed by `Exercise.id`. Empty until the
/// first of Bruut's own ships.
nonisolated enum DemonstrationProvider {
    static let catalog: [String: ExerciseDemonstration] = [:]

    static func demonstration(for exerciseID: String) -> ExerciseDemonstration? { catalog[exerciseID] }
}

/// The key the call sites use for a lift's demonstration. The logger and the
/// lift sheet ask `slug(for:)` and hand the result to ExerciseArtLoop.
enum ExerciseArt {
    /// A library lift's demonstration key: its `Exercise.id`, whether a
    /// demonstration exists yet or not, so How to keeps its place for one.
    /// Lifts outside the library get nil and keep the muscle map alone.
    static func slug(for liftName: String) -> String? { ExerciseLibrary.named(liftName)?.id }

    /// The equipment glyph a placeholder draws for a key.
    static func glyph(for slug: String) -> EquipmentGlyph.Kind { byID[slug]?.glyph ?? .barbell }

    private static let byID: [String: Exercise] =
        Dictionary(ExerciseLibrary.all.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

    #if DEBUG
    /// Library lifts with no demonstration yet, by id.
    static var missing: [String] {
        ExerciseLibrary.all.map { $0.id }.filter { DemonstrationProvider.demonstration(for: $0) == nil }
    }
    #endif
}

/// A lift's demonstration: its frames on a slow loop, or the placeholder
/// while it has none. Each end of the rep holds for a moment and the frames
/// crossfade, so it reads as movement, not flicker. Reduce Motion shows the
/// frames side by side (How to) or the poster alone (a small tile, like the
/// logger's). UI tests hold the poster.
struct ExerciseArtLoop: View {
    let slug: String
    var tint: Color = .white
    /// Reduce Motion: every frame in a row (How to), or only the poster.
    var posesSideBySide = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step = 0

    private var demo: ExerciseDemonstration? {
        guard let d = DemonstrationProvider.demonstration(for: slug), !d.frames.isEmpty else { return nil }
        return d
    }

    private var label: String { demo == nil ? "Demonstration coming soon" : "Demonstration" }

    var body: some View {
        Group {
            if let demo {
                player(demo)
            } else {
                DemonstrationPlaceholder(glyph: ExerciseArt.glyph(for: slug), tint: tint)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityIdentifier("howToArt")
    }

    @ViewBuilder
    private func player(_ demo: ExerciseDemonstration) -> some View {
        let order = Self.order(demo.frames.count)
        if reduceMotion && posesSideBySide && demo.frames.count > 1 {
            HStack(spacing: 0) {
                ForEach(Array(demo.frames.enumerated()), id: \.offset) { _, name in frame(name, demo) }
            }
        } else if reduceMotion || Motion.uiTesting || demo.frames.count == 1 {
            if let poster = demo.poster { frame(poster, demo) }
        } else {
            ZStack {
                ForEach(Array(demo.frames.enumerated()), id: \.offset) { i, name in
                    frame(name, demo).opacity(order[step % order.count] == i ? 1 : 0)
                }
            }
            .task(id: slug) { await loop(order) }
        }
    }

    private func frame(_ name: String, _ demo: ExerciseDemonstration) -> some View {
        Image(name)
            .resizable()
            .renderingMode(demo.template ? .template : .original)
            .interpolation(.high)
            .scaledToFit()
            .foregroundStyle(tint)
    }

    /// Frame indices down and back up: 0, 1, 2, 1 for three frames.
    private static func order(_ count: Int) -> [Int] {
        guard count > 2 else { return Array(0..<max(count, 1)) }
        return Array(0..<count) + Array((1..<(count - 1)).reversed())
    }

    /// Each frame fades in over 0.35 s. The ends of the rep then hold for
    /// 0.7 s; the frames between only pass through.
    private func loop(_ order: [Int]) async {
        step = 0
        let last = order.max() ?? 0
        while !Task.isCancelled {
            let shown = order[step % order.count]
            let hold = (shown == 0 || shown == last) ? 700 : 180
            try? await Task.sleep(for: .milliseconds(350 + hold))
            if Task.isCancelled { return }
            withAnimation(.easeInOut(duration: 0.35)) { step += 1 }
        }
    }
}

/// What a demonstration's place shows until Bruut's own exists: the lift's
/// equipment glyph. On a small tile (the logger's), the solid glyph in the
/// tint; on a large one (How to), the glyph on a disc over "Demonstration
/// coming soon".
struct DemonstrationPlaceholder: View {
    let glyph: EquipmentGlyph.Kind
    var tint: Color = .white

    var body: some View {
        GeometryReader { geo in
            let side: CGFloat = min(geo.size.width, geo.size.height)
            Group {
                if geo.size.height >= 120 {
                    large
                } else {
                    EquipmentIcon(kind: glyph, filled: true, size: side * 0.62, weight: .bold)
                        .foregroundStyle(tint)
                        .environment(\.dynamicTypeSize, .large)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private var large: some View {
        VStack(spacing: Space.g3) {
            ZStack {
                Circle().fill(Sprint.s2)
                EquipmentIcon(kind: glyph, filled: true, size: 40, weight: .bold)
                    .foregroundStyle(Sprint.muted)
                    .environment(\.dynamicTypeSize, .large)
            }
            .frame(width: 84, height: 84)
            VStack(spacing: 2) {
                Text("Demonstration coming soon")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Text("Bruut is making its own.").tSub()
            }
            .multilineTextAlignment(.center)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
        .padding(.horizontal, Space.g4)
    }
}

/// A lift's thumbnail for lists: its demonstration's poster frame on a small
/// tile, or, until it has one, its equipment glyph, bold and solid.
struct LiftThumb: View {
    let name: String
    let glyph: EquipmentGlyph.Kind
    var size: CGFloat = 40

    private var demo: ExerciseDemonstration? {
        ExerciseArt.slug(for: name).flatMap { DemonstrationProvider.demonstration(for: $0) }
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).fill(Sprint.s2)
            if let demo, let poster = demo.poster {
                Image(poster)
                    .resizable()
                    .renderingMode(demo.template ? .template : .original)
                    .interpolation(.high)
                    .scaledToFit()
                    .foregroundStyle(Color.white.opacity(0.92))
                    .padding(size * 0.1)
            } else {
                // The tile is a fixed size, so the glyph doesn't follow Dynamic Type.
                EquipmentIcon(kind: glyph, filled: true, size: size * 0.52, weight: .bold)
                    .foregroundStyle(Color.white.opacity(0.92))
                    .environment(\.dynamicTypeSize, .large)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
