import SwiftUI

/// Open exercise line art for the how-to: three poses per lift from
/// Workout Guide by Bryl Lim, built on Everkinetic's drawings, CC BY-SA 4.0.
/// The credit lives in Settings > About; the files ship unmodified (see
/// Resources/ExerciseArt-NOTICE.md) and are only tinted when drawn.
nonisolated enum ExerciseArt {
    /// Library and plan lift names to the artwork's exercise. A lift that
    /// isn't here keeps the muscle map alone.
    static let byName: [String: String] = [
        "Bench Press": "bench-press", "Incline Bench Press": "incline-bench-press",
        "Close-Grip Bench": "close-grip-bench-press", "Standing OHP": "overhead-press",
        "Barbell Row": "barbell-row", "Back Squat": "squat", "Front Squat": "front-squat",
        "Deadlift": "deadlift", "Romanian Deadlift": "romanian-deadlift", "Hip Thrust": "hip-thrust",
        "Landmine Press": "landmine-press", "Trap Bar Deadlift": "trap-bar-deadlift",
        "EZ-Bar Curl": "ez-bar-curl", "EZ-Bar Skull Crusher": "skull-crusher",
        "DB Bench Press": "dumbbell-bench-press", "Incline DB Press": "incline-dumbbell-press",
        "DB Fly": "dumbbell-fly", "Seated DB Press": "seated-dumbbell-press",
        "Standing DB Press": "standing-dumbbell-press", "Arnold Press": "arnold-press",
        "Lateral Raise": "lateral-raise", "Front Raise": "front-raise", "Rear Delt Fly": "rear-delt-fly",
        "Single-Arm DB Row": "one-arm-dumbbell-row", "Bent-Over DB Row": "dumbbell-bent-over-row",
        "DB Shrug": "dumbbell-shrug", "DB Curl": "bicep-curl", "Hammer Curl": "hammer-curl",
        "Incline DB Curl": "incline-dumbbell-curl", "Concentration Curl": "concentration-curl",
        "Spider Curl": "spider-curl", "DB Skull Crusher": "dumbbell-skull-crusher",
        "Overhead DB Extension": "dumbbell-overhead-tricep-extension", "DB Kickback": "tricep-kickback",
        "Goblet Squat": "goblet-squat", "Bulgarian Split Squat": "bulgarian-split-squat",
        "DB Walking Lunge": "walking-lunge", "DB Reverse Lunge": "reverse-lunge", "DB Step-Up": "step-up",
        "DB Romanian Deadlift": "dumbbell-romanian-deadlift", "Single-Leg DB RDL": "single-leg-romanian-deadlift",
        "DB Sumo Squat": "dumbbell-sumo-squat", "DB Hip Thrust": "dumbbell-hip-thrust",
        "Farmer's Carry": "farmer-carry", "Kettlebell Swing": "kettlebell-swing",
        "Cable Fly": "cable-fly", "Tricep Pushdown": "tricep-pushdown",
        "Overhead Cable Extension": "overhead-tricep-extension", "Cable Curl": "cable-curl",
        "Cable Lateral Raise": "cable-lateral-raise", "Face Pull": "face-pull", "Lat Pulldown": "lat-pulldown",
        "Seated Cable Row": "seated-row", "Single-Arm Cable Row": "single-arm-cable-row",
        "Cable Crunch": "cable-crunch", "Cable Glute Kickback": "cable-kickback",
        "Machine Chest Press": "machine-chest-press", "Pec Deck": "pec-deck",
        "Machine Shoulder Press": "machine-shoulder-press", "Machine Row": "machine-row",
        "Leg Press": "leg-press", "Hack Squat": "hack-squat", "Leg Extension": "leg-extension",
        "Seated Leg Curl": "seated-leg-curl", "Machine Calf Raise": "standing-calf-raise",
        "Smith Machine Squat": "smith-machine-squat", "Push-Up": "push-up", "Pull-Up": "pull-up",
        "Chin-Up": "chin-up", "Dip": "dip", "Inverted Row": "inverted-row",
        "Hanging Leg Raise": "hanging-leg-raise", "Pistol Squat": "pistol-squat",
        "Weighted Pull-Up": "weighted-pull-up", "Weighted Dip": "weighted-dip",
        "Weighted Push-Up": "weighted-push-up", "Assisted Pull-Up": "assisted-pull-up",
        "Assisted Dip": "assisted-dip",
    ]

    static func slug(for liftName: String) -> String? { byName[liftName] }

    /// The image set for one pose, 1 to 3.
    static func frame(_ slug: String, _ index: Int) -> String { "art-\(slug)-\(index)" }

    static let credit = "Original exercise artwork by Everkinetic, expanded by Bryl Lim, licensed under CC BY-SA 4.0."
    static let licenseURL = URL(string: "https://creativecommons.org/licenses/by-sa/4.0/")!
}

/// The how-to demo: the lift's three poses played as a slow loop, 1, 2, 3,
/// 2, so the rep reads down and back up. Each end of the rep holds for a
/// moment and the poses crossfade, so it reads as movement, not flicker.
/// Reduce Motion shows the three poses side by side instead, or the middle
/// pose alone on a small tile. UI tests hold the middle pose.
struct ExerciseArtLoop: View {
    let slug: String
    var tint: Color = .white
    /// Reduce Motion: all three poses in a row (the how-to), or only the
    /// middle one (a small tile, like the logger's).
    var posesSideBySide = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step = 1

    private let order = [1, 2, 3, 2]

    var body: some View {
        Group {
            if reduceMotion {
                if posesSideBySide {
                    HStack(spacing: 0) {
                        ForEach(1...3, id: \.self) { pose($0) }
                    }
                } else {
                    pose(2)
                }
            } else {
                ZStack {
                    ForEach(1...3, id: \.self) { i in
                        pose(i).opacity(order[step % order.count] == i ? 1 : 0)
                    }
                }
                .task { await loop() }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Demo drawing")
        .accessibilityIdentifier("howToArt")
    }

    private func pose(_ i: Int) -> some View {
        Image(ExerciseArt.frame(slug, i))
            .resizable()
            .renderingMode(.template)
            .interpolation(.high)
            .scaledToFit()
            .foregroundStyle(tint)
    }

    /// Each pose fades in over 0.35 s. The ends of the rep (poses 1 and 3)
    /// then hold for 0.7 s; the middle pose only passes through.
    private func loop() async {
        if Motion.uiTesting { step = 1; return }
        while !Task.isCancelled {
            let hold = order[step % order.count] == 2 ? 180 : 700
            try? await Task.sleep(for: .milliseconds(350 + hold))
            if Task.isCancelled { return }
            withAnimation(.easeInOut(duration: 0.35)) { step += 1 }
        }
    }
}

/// A lift's thumbnail for lists: the middle pose of its line art on a
/// small tile, or its equipment icon where there's no drawing yet.
struct LiftThumb: View {
    let name: String
    let glyph: EquipmentGlyph.Kind
    var size: CGFloat = 40

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).fill(Sprint.s2)
            if let slug = ExerciseArt.slug(for: name) {
                Image(ExerciseArt.frame(slug, 2))
                    .resizable()
                    .renderingMode(.template)
                    .interpolation(.high)
                    .scaledToFit()
                    .foregroundStyle(Color.white.opacity(0.92))
                    .padding(size * 0.1)
            } else {
                EquipmentIcon(kind: glyph, size: size * 0.45)
                    .foregroundStyle(Sprint.muted)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
