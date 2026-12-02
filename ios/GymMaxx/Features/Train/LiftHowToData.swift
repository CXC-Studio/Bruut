import Foundation

// How to do each lift, for the lift sheet's How to section.
//
// SOURCE OF TRUTH. Two kinds of entry, marked per lift by `source`:
// - `.plan`: the six demo lifts' steps, cue and mistake as the app has
//   always shipped them (Mock.lifts), kept word for word and given setup,
//   more cues and muscles around them.
// - `.bruut`: standard, widely taught coaching basics for common gym lifts,
//   written for Bruut: how to set up, the movement in order, the cues every
//   coach gives, the usual faults. Technique only: no medical, injury or
//   rehab claims, and no per-person advice. Safety lines are about kit
//   (safeties, spotters, collars), never about health.
// A library lift with no entry here shows its muscles and kit and says its
// coaching isn't written yet. It never borrows another lift's steps,
// except the listed variants (`aliases`), which are the same movement.

nonisolated struct LiftGuide: Sendable {
    nonisolated enum Source: Sendable { case plan, bruut }

    /// The muscles it mainly works, in the muscle map's words. Nil keeps the
    /// library's group ("Chest", "Back").
    var main: String?
    /// The muscles that help, in the muscle map's words.
    var helpers: String
    /// Kit and position before the first rep: bench angle, rack height, grip.
    var setup: [String]
    /// One rep, in order.
    var steps: [String]
    var cues: [String]
    var mistakes: [String]
    /// Kit safety, where a lift needs it.
    var safety: String?
    var source: Source

    /// Variant lifts carry one extra setup line on top of the base lift's.
    func adding(setup line: String) -> LiftGuide {
        var g = self
        g.setup.insert(line, at: 0)
        return g
    }
}

enum LiftHowTo {
    private static func g(main: String? = nil, _ helpers: String, setup: [String], steps: [String], cues: [String],
                          mistakes: [String], safety: String? = nil, source: LiftGuide.Source = .bruut) -> LiftGuide {
        LiftGuide(main: main, helpers: helpers, setup: setup, steps: steps, cues: cues, mistakes: mistakes,
                  safety: safety, source: source)
    }

    /// The guide for a lift: its own entry, a variant's base entry, or the
    /// plan's steps when the lift carries some. Nil when nothing is written.
    static func guide(for lift: Lift) -> LiftGuide? {
        var name = lift.name
        if name.hasSuffix(", volume") { name = String(name.dropLast(", volume".count)) }
        if let own = byName[name.lowercased()] { return own }
        if let alias = aliases[name.lowercased()], let base = byName[alias.base.lowercased()] {
            return base.adding(setup: alias.note)
        }
        guard !lift.steps.isEmpty else { return nil }
        return LiftGuide(main: nil, helpers: lift.secondary == "nothing else" ? "" : lift.secondary, setup: [],
                         steps: lift.steps, cues: lift.cue.isEmpty ? [] : [lift.cue],
                         mistakes: lift.mistake.isEmpty ? [] : [lift.mistake], safety: nil, source: .plan)
    }

    /// Every lift with its own entry, as written.
    static var written: [String] { entries.map(\.0) }

    /// Every guide with its own entry, for checks.
    static var allGuides: [LiftGuide] { entries.map(\.1) }

    /// Whether a library lift has coaching written, counting variants.
    static func hasGuide(_ name: String) -> Bool {
        byName[name.lowercased()] != nil || aliases[name.lowercased()] != nil
    }

    /// The same movement with other kit: the base lift's guide and one line.
    static let aliases: [String: (base: String, note: String)] = [
        "weighted pull-up": ("Pull-Up", "Hang the plate from a dip belt, chain short so it sits between your knees."),
        "assisted pull-up": ("Pull-Up", "Kneel or stand on the pad; more weight on the stack means more help."),
        "weighted dip": ("Dip", "Hang the plate from a dip belt, chain short so it doesn't swing."),
        "assisted dip": ("Dip", "Kneel on the pad; more weight on the stack means more help."),
        "weighted push-up": ("Push-Up", "A plate flat across your upper back, or a partner sets it there."),
        "ez-bar curl": ("Barbell Curl", "Hold the angled grips: palms turned slightly in, easier on the wrists."),
        "kb goblet squat": ("Goblet Squat", "Hold the bell by the horns at your chest."),
    ]

    private static let byName: [String: LiftGuide] = Dictionary(
        entries.map { ($0.0.lowercased(), $0.1) }, uniquingKeysWith: { first, _ in first })

    // MARK: - Entries

    private static let entries: [(String, LiftGuide)] = [
        // MARK: Barbell
        ("Bench Press", g("front delts and triceps",
            setup: ["Flat bench in the rack. Bar at the height of your outstretched arms.",
                    "Grip just outside shoulder width, thumbs around the bar."],
            steps: ["Lie back with your eyes under the bar and feet flat.",
                    "Pinch your shoulder blades together. Grip just outside shoulder width.",
                    "Lower to your lower chest in about two seconds, elbows near 45°.",
                    "Press up and slightly back until your arms lock out."],
            cues: ["Wrists stacked over elbows. The bar touches your chest, it doesn't bounce.",
                   "Drive your feet into the floor and keep your glutes on the bench."],
            mistakes: ["Flaring the elbows straight out, which loads the shoulders instead of the chest.",
                       "Lifting the hips off the bench to finish a rep."],
            safety: "Set the safety arms just below your chest, or have a spotter for heavy sets. Lift without collars only with safeties.",
            source: .plan)),
        ("Incline Bench Press", g(main: "upper chest", "front delts and triceps",
            setup: ["Bench at 30 to 45°, under the bar so it racks above your eyes.",
                    "Grip a little wider than shoulder width."],
            steps: ["Unrack with straight arms over your shoulders.",
                    "Lower to just under your collarbones, elbows a little in from your sides.",
                    "Touch lightly, then press up and slightly back over your shoulders."],
            cues: ["Shoulder blades back and down into the bench.", "Forearms vertical at the bottom."],
            mistakes: ["A bench set too steep, which turns it into a shoulder press.",
                       "Bouncing the bar off the chest."],
            safety: "Set the safety arms just above your chest at the bottom."))
        ,
        ("Close-Grip Bench", g(main: "triceps", "chest and front delts",
            setup: ["Flat bench in the rack. Hands about shoulder width, no narrower."],
            steps: ["Unrack over your shoulders with locked arms.",
                    "Lower to the bottom of your chest, elbows close to your sides.",
                    "Press straight up until your elbows lock."],
            cues: ["Elbows tucked, forearms vertical.", "Squeeze the bar hard."],
            mistakes: ["Hands too close together, which strains the wrists.", "Elbows flaring out as you press."],
            safety: "Set the safety arms just below your chest."))
        ,
        ("Standing OHP", g(main: "shoulders", "triceps, upper chest and core",
            setup: ["Bar in the rack at upper-chest height. Grip just outside your shoulders.",
                    "Feet hip width. Bar on your front delts, forearms vertical."],
            steps: ["Brace your stomach and squeeze your glutes.",
                    "Press straight up, moving your head back to let the bar pass.",
                    "Lock out over the middle of your feet, head through.",
                    "Lower under control back to your shoulders."],
            cues: ["Bar travels in a straight line.", "Ribs down, glutes tight."],
            mistakes: ["Leaning back to finish the rep.", "Pressing the bar out in front instead of over your head."]))
        ,
        ("Seated OHP", g(main: "shoulders", "triceps and upper chest",
            setup: ["Upright bench in the rack, bar at chin height when seated.",
                    "Grip just outside your shoulders."],
            steps: ["Sit tall, back on the pad, bar at chin height.",
                    "Brace and press straight up.",
                    "Move your head back as the bar passes, then lock out."],
            cues: ["Ribs down. No leaning back to finish a rep.", "Elbows a little in front of the bar."],
            mistakes: ["Arching the lower back to move more weight."],
            source: .plan))
        ,
        ("Barbell Row", g(main: "upper back and lats", "rear delts, biceps and lower back",
            setup: ["Bar on the floor over your midfoot. Grip a little wider than shoulder width."],
            steps: ["Hinge until your torso is close to parallel, back flat, knees soft.",
                    "Pull the bar to your lower ribs, elbows back.",
                    "Pause, then lower until your arms are straight."],
            cues: ["Chest stays down, back stays flat.", "Lead with the elbows."],
            mistakes: ["Standing up as you pull, turning it into a shrug.", "Jerking the weight with your hips."]))
        ,
        ("Back Squat", g(main: "quads and glutes", "adductors, hamstrings and lower back",
            setup: ["Bar in the rack at mid-chest height. Duck under and set it on your upper back.",
                    "Hands just outside your shoulders. Feet about shoulder width, toes slightly out."],
            steps: ["Unrack, take two steps back and brace.",
                    "Sit down and back, knees moving out over your toes.",
                    "Go to at least thighs parallel, or as deep as you keep a flat back.",
                    "Drive up through your whole foot until you stand tall."],
            cues: ["Big breath, brace, then go down.", "Knees follow your toes."],
            mistakes: ["Knees caving in on the way up.", "Heels lifting, weight on the toes."],
            safety: "Set the safety arms just below the bottom of your squat. If a rep stalls, sit it down onto them."))
        ,
        ("Front Squat", g(main: "quads", "glutes, upper back and core",
            setup: ["Bar in the rack at shoulder height, resting on your front delts.",
                    "Clean grip with fingertips under the bar, or arms crossed."],
            steps: ["Unrack with elbows high, step back, brace.",
                    "Sit straight down between your heels, torso upright.",
                    "Drive up, leading with your elbows."],
            cues: ["Elbows up the whole rep.", "Stay tall, chest proud."],
            mistakes: ["Elbows dropping so the bar rolls forward."],
            safety: "Set the safety arms just below your lowest point. To bail, push the bar forward and step back."))
        ,
        ("Deadlift", g(main: "hamstrings, glutes and lower back", "quads, upper back, traps and forearms",
            setup: ["Bar over your midfoot, feet hip width.",
                    "Grip just outside your legs, double overhand or mixed."],
            steps: ["Hinge down to the bar, shins touching it, back flat.",
                    "Take the slack out: pull the bar up into your hands without moving it.",
                    "Push the floor away, keeping the bar against your legs.",
                    "Stand tall with hips through, then lower it the same way."],
            cues: ["Chest up, lats tight, bar close.", "Hips and shoulders rise together."],
            mistakes: ["Hips shooting up first, so the back does the lifting.", "The bar drifting away from your legs."],
            safety: "Stop the set when your back starts to round. Use collars so plates can't slide."))
        ,
        ("Romanian Deadlift", g(main: "hamstrings and glutes", "lower back and forearms",
            setup: ["Start standing, bar from the rack or the floor. Grip just outside your legs."],
            steps: ["Soften your knees, then push your hips back.",
                    "Slide the bar down your thighs until you feel a hamstring stretch, usually just below the knee.",
                    "Drive your hips forward to stand tall."],
            cues: ["Hips back, not down.", "Bar stays on your legs."],
            mistakes: ["Bending the knees into a squat.", "Rounding the back to reach lower."]))
        ,
        ("Hip Thrust", g(main: "glutes", "hamstrings and quads",
            setup: ["Upper back against a bench, the edge just under your shoulder blades.",
                    "Bar over your hip crease, with a pad. Feet flat, about hip width."],
            steps: ["Tuck your chin and brace.",
                    "Drive through your heels until your hips are level with your knees and shoulders.",
                    "Squeeze for a second, then lower under control."],
            cues: ["Shins vertical at the top.", "Ribs down, chin tucked."],
            mistakes: ["Arching the lower back instead of extending the hips.", "Feet too far out, which shifts it to the hamstrings."]))
        ,
        ("Barbell Curl", g(main: "biceps", "forearms",
            setup: ["Stand tall, bar at arm's length, palms forward, hands about shoulder width."],
            steps: ["Curl the bar up, elbows staying at your sides.",
                    "Squeeze at the top, just short of the shoulders.",
                    "Lower slowly until your arms are straight."],
            cues: ["Elbows pinned.", "Full stretch at the bottom."],
            mistakes: ["Swinging the weight with your hips and back."]))
        ,
        ("Trap Bar Deadlift", g(main: "quads, glutes and hamstrings", "lower back, traps and forearms",
            setup: ["Stand in the middle of the bar, feet hip width.",
                    "Use the high or low handles; grip them in the middle."],
            steps: ["Hips back and down until you reach the handles, back flat.",
                    "Brace, then push the floor away.",
                    "Stand tall, then lower the same way."],
            cues: ["Chest up, arms long.", "Push through the whole foot."],
            mistakes: ["Squatting too low and losing a flat back."]))
        ,
        ("EZ-Bar Skull Crusher", g(main: "triceps", "",
            setup: ["Lie on a flat bench, bar over your chest on the angled grips, hands about shoulder width apart or a bit closer."],
            steps: ["Tilt your upper arms back slightly towards your head.",
                    "Bend only at the elbows, lowering the bar to just above your forehead.",
                    "Straighten your arms back up."],
            cues: ["Upper arms stay still.", "Slow on the way down."],
            mistakes: ["Elbows flaring wide.", "Turning it into a press by moving the upper arms."]))
        ,

        // MARK: Dumbbells
        ("DB Bench Press", g(main: "chest", "front delts and triceps",
            setup: ["Flat bench. Sit with the dumbbells on your thighs, then lie back and kick them up."],
            steps: ["Start with the dumbbells over your shoulders, palms forward.",
                    "Lower them to the sides of your chest, elbows near 45°.",
                    "Press up and slightly in until they nearly touch."],
            cues: ["Shoulder blades pinned back.", "Forearms vertical."],
            mistakes: ["Dropping the elbows straight out to the sides."],
            safety: "To finish, bring the dumbbells to your chest and sit up with them, or lower them to the floor with control."))
        ,
        ("Incline DB Press", g(main: "upper chest", "front delts and triceps",
            setup: ["Bench at about 30°. Dumbbells on your thighs, then kick them up as you lie back."],
            steps: ["Set the bench to about 30°.",
                    "Start with the dumbbells over your shoulders, palms forward.",
                    "Lower them to the sides of your upper chest.",
                    "Press up and in until they nearly touch."],
            cues: ["Shoulder blades stay back against the bench."],
            mistakes: ["A bench set too steep, which turns it into a shoulder press."],
            source: .plan))
        ,
        ("DB Fly", g(main: "chest", "front delts",
            setup: ["Flat bench, dumbbells over your chest, palms facing each other."],
            steps: ["With a slight bend in the elbows, open your arms wide.",
                    "Lower until you feel a stretch across your chest.",
                    "Bring them back together in an arc."],
            cues: ["Hug a tree. The elbow angle never changes."],
            mistakes: ["Going too heavy and bending the elbows into a press."]))
        ,
        ("Seated DB Press", g(main: "shoulders", "triceps and upper chest",
            setup: ["Bench upright or one notch back. Dumbbells at shoulder height, palms forward."],
            steps: ["Brace with your back against the pad.",
                    "Press up until your arms are straight, the dumbbells close at the top.",
                    "Lower back to shoulder height."],
            cues: ["Wrists over elbows.", "Ribs down."],
            mistakes: ["Arching off the pad to finish reps."]))
        ,
        ("Lateral Raise", g(main: "side delts", "upper traps",
            setup: ["Stand tall, dumbbells at your sides, palms facing in."],
            steps: ["Dumbbells at your sides, slight bend in the elbows.",
                    "Raise them out to shoulder height.",
                    "Lower over two to three seconds."],
            cues: ["Lead with the elbows, not the hands.", "Stop at shoulder height."],
            mistakes: ["Swinging the weight up with your hips."],
            source: .plan))
        ,
        ("Rear Delt Fly", g(main: "rear delts", "mid back",
            setup: ["Hinge forward until your torso is nearly flat, or lie face down on an incline bench."],
            steps: ["Let the dumbbells hang under your shoulders, elbows soft.",
                    "Raise them out to the sides until your arms line up with your shoulders.",
                    "Lower slowly."],
            cues: ["Think wide, not up.", "Keep your neck long."],
            mistakes: ["Squeezing the shoulder blades so the back takes over."]))
        ,
        ("Single-Arm DB Row", g(main: "lats and mid back", "rear delts and biceps",
            setup: ["One hand and knee on a flat bench, the other foot on the floor.",
                    "Dumbbell hanging under your shoulder."],
            steps: ["Back flat, pull the dumbbell up towards your hip.",
                    "Pause with your elbow past your torso.",
                    "Lower until your arm is straight."],
            cues: ["Pull to the hip, not the chest.", "Shoulders stay square to the floor."],
            mistakes: ["Twisting the torso to lift more."]))
        ,
        ("Chest-Supported DB Row", g(main: "mid back and lats", "rear delts and biceps",
            setup: ["Incline bench at about 30°. Lie face down, chest on the pad, dumbbells hanging."],
            steps: ["Pull both dumbbells up, elbows back.",
                    "Squeeze your shoulder blades together at the top.",
                    "Lower until your arms are straight."],
            cues: ["Chest stays on the pad."],
            mistakes: ["Lifting the chest off the pad to swing the weight."]))
        ,
        ("DB Shrug", g(main: "traps", "forearms",
            setup: ["Stand tall, dumbbells at your sides."],
            steps: ["Lift your shoulders straight up towards your ears.",
                    "Hold for a second at the top.",
                    "Lower all the way down."],
            cues: ["Straight up and down, no rolling."],
            mistakes: ["Bending the elbows to help."]))
        ,
        ("DB Curl", g(main: "biceps", "forearms",
            setup: ["Stand or sit tall, dumbbells at your sides, palms forward."],
            steps: ["Curl up, keeping your elbows at your sides.",
                    "Squeeze at the top.",
                    "Lower slowly to straight arms."],
            cues: ["Elbows pinned.", "Slow on the way down."],
            mistakes: ["Swinging the dumbbells up."]))
        ,
        ("Hammer Curl", g(main: "biceps and forearms", "",
            setup: ["Stand tall, dumbbells at your sides, palms facing in."],
            steps: ["Curl up with your palms still facing each other.",
                    "Stop just short of your shoulders.",
                    "Lower slowly."],
            cues: ["Thumbs up the whole rep."],
            mistakes: ["Elbows drifting forward."]))
        ,
        ("Overhead DB Extension", g(main: "triceps", "",
            setup: ["Sit or stand tall. Hold one dumbbell overhead with both hands under the top plate."],
            steps: ["Lower it behind your head by bending your elbows.",
                    "Go until you feel a stretch in the triceps.",
                    "Straighten your arms back up."],
            cues: ["Elbows point up, close to your head."],
            mistakes: ["Arching the lower back."]))
        ,
        ("Goblet Squat", g(main: "quads and glutes", "adductors and core",
            setup: ["Hold one dumbbell upright at your chest, hands under the top end.",
                    "Feet a little wider than hips, toes slightly out."],
            steps: ["Sit down between your heels, elbows inside your knees.",
                    "Go as deep as you keep your back flat.",
                    "Stand up through your whole foot."],
            cues: ["Chest up, weight on the heels.", "Knees push out."],
            mistakes: ["Letting the dumbbell pull you forward."]))
        ,
        ("Bulgarian Split Squat", g(main: "quads and glutes", "adductors and hamstrings",
            setup: ["Back foot on a bench behind you, laces down.",
                    "Front foot far enough forward that your knee stays over your foot."],
            steps: ["Lower straight down until your back knee nearly touches the floor.",
                    "Drive up through the front foot.",
                    "Finish all reps, then switch legs."],
            cues: ["Most of your weight on the front leg.", "Torso tall or a slight lean."],
            mistakes: ["Front foot too close, so the heel lifts."]))
        ,
        ("DB Walking Lunge", g(main: "quads and glutes", "hamstrings and adductors",
            setup: ["Dumbbells at your sides. Clear a straight path."],
            steps: ["Step forward and lower until both knees are about 90°.",
                    "Push through the front foot and bring the back foot through into the next step.",
                    "Alternate legs; count each side."],
            cues: ["Long enough step that the front heel stays down.", "Stay tall."],
            mistakes: ["Short, choppy steps onto the toes."]))
        ,
        ("DB Romanian Deadlift", g(main: "hamstrings and glutes", "lower back and forearms",
            setup: ["Stand tall, dumbbells in front of your thighs."],
            steps: ["Soften your knees and push your hips back.",
                    "Slide the dumbbells down your legs until you feel a hamstring stretch.",
                    "Drive your hips forward to stand tall."],
            cues: ["Hips back, back flat.", "Dumbbells close to your legs."],
            mistakes: ["Rounding the back to reach lower."]))
        ,
        ("Farmer's Carry", g(main: "forearms and traps", "core, glutes and quads",
            setup: ["Heavy dumbbells at your sides. Pick them up like a deadlift."],
            steps: ["Stand tall, shoulders down.",
                    "Walk with short, quick steps for the distance or time.",
                    "Set them down the way you picked them up."],
            cues: ["Crush the handles.", "Walk tall, don't lean."],
            mistakes: ["Shoulders creeping up to the ears."]))
        ,

        // MARK: Kettlebell
        ("Kettlebell Swing", g(main: "glutes and hamstrings", "lower back, core and forearms",
            setup: ["Bell a foot in front of you, feet a little wider than hips."],
            steps: ["Hinge and grab the bell, then hike it back between your legs.",
                    "Snap your hips forward to float it to chest height.",
                    "Let it fall back and hinge again to meet it."],
            cues: ["It's a hinge, not a squat.", "Arms are ropes; the hips do the work."],
            mistakes: ["Lifting the bell with the arms.", "Squatting down instead of pushing the hips back."],
            safety: "Clear space in front of and behind you."))
        ,

        // MARK: Cable
        ("Cable Fly", g(main: "chest", "front delts",
            setup: ["Single handles on both pulleys. Stand in the middle, one foot forward."],
            steps: ["Set both pulleys at shoulder height. Take a split stance.",
                    "Elbows soft, sweep your hands together in front of your chest.",
                    "Squeeze for a second, then open slowly to a stretch."],
            cues: ["Hug a tree. The elbow angle never changes."],
            mistakes: ["Bending the elbows as you go, which turns it into a press."],
            source: .plan))
        ,
        ("Tricep Pushdown", g(main: "triceps", "",
            setup: ["Pulley at the top, a bar or rope attached. Stand close, slight forward lean."],
            steps: ["Elbows tucked at your sides.",
                    "Push down until your arms are straight.",
                    "Let it rise until your forearms pass parallel."],
            cues: ["Only your forearms move."],
            mistakes: ["Elbows drifting forward so your body weight does the work."],
            source: .plan))
        ,
        ("Face Pull", g(main: "rear delts", "mid back and traps",
            setup: ["Rope on a pulley at face height or a little above. Grip with thumbs towards you."],
            steps: ["Step back until your arms are straight.",
                    "Pull the rope towards your face, hands ending beside your ears.",
                    "Return slowly."],
            cues: ["Pull the rope apart as you pull it in.", "Elbows high."],
            mistakes: ["Leaning back to move more weight."]))
        ,
        ("Lat Pulldown", g(main: "lats", "biceps, rear delts and mid back",
            setup: ["Thigh pad snug. Grip the bar a little wider than shoulder width."],
            steps: ["Sit tall with arms straight.",
                    "Pull the bar to your upper chest, elbows down and back.",
                    "Let it rise until your arms are straight again."],
            cues: ["Chest up to meet the bar.", "Drive the elbows to your back pockets."],
            mistakes: ["Leaning far back and rowing it.", "Pulling the bar behind the neck."]))
        ,
        ("Seated Cable Row", g(main: "mid back and lats", "rear delts and biceps",
            setup: ["Feet on the platform, knees soft. Close-grip handle."],
            steps: ["Sit tall with arms straight.",
                    "Pull the handle to your stomach, elbows back.",
                    "Return until your arms are straight, shoulders reaching forward a little."],
            cues: ["Torso stays still.", "Squeeze the shoulder blades at the end."],
            mistakes: ["Rocking back and forth to move the weight."]))
        ,
        ("Cable Curl", g(main: "biceps", "forearms",
            setup: ["Bar on the low pulley. Stand close, palms up."],
            steps: ["Curl the bar up, elbows at your sides.",
                    "Squeeze at the top.",
                    "Lower slowly to straight arms."],
            cues: ["Elbows pinned."],
            mistakes: ["Leaning back to start the rep."]))
        ,
        ("Overhead Cable Extension", g(main: "triceps", "",
            setup: ["Rope on a pulley at about chest height. Face away, rope behind your head, split stance."],
            steps: ["Lean forward slightly, elbows by your head.",
                    "Straighten your arms forward and up.",
                    "Return slowly to a deep stretch."],
            cues: ["Elbows stay where they are."],
            mistakes: ["Moving the elbows down into a press."]))
        ,

        // MARK: Machines
        ("Machine Chest Press", g(main: "chest", "front delts and triceps",
            setup: ["Seat height so the handles line up with the middle of your chest."],
            steps: ["Sit back against the pad, shoulder blades pinned.",
                    "Press the handles out until your arms are nearly straight.",
                    "Return slowly until you feel a chest stretch."],
            cues: ["Back stays on the pad."],
            mistakes: ["Seat too low, so it turns into a shoulder press."]))
        ,
        ("Leg Press", g(main: "quads and glutes", "adductors and hamstrings",
            setup: ["Back and hips flat on the pad. Feet shoulder width in the middle of the platform."],
            steps: ["Release the stops and lower the platform under control.",
                    "Go as deep as your lower back stays on the pad.",
                    "Press back up without locking your knees hard."],
            cues: ["Knees follow your toes.", "Push through the whole foot."],
            mistakes: ["Going so deep the hips roll off the pad.", "Bouncing at the bottom."],
            safety: "Keep the safety stops in reach; lock them before you get out."))
        ,
        ("Leg Extension", g(main: "quads", "",
            setup: ["Knees in line with the machine's pivot. Pad just above your ankles."],
            steps: ["Hold the handles and sit back.",
                    "Straighten your legs fully.",
                    "Lower slowly."],
            cues: ["Pause at the top."],
            mistakes: ["Kicking the weight up and letting it drop."]))
        ,
        ("Seated Leg Curl", g(main: "hamstrings", "calves",
            setup: ["Knees in line with the pivot. Pad above your heels, thigh pad down snug."],
            steps: ["Curl your heels down and back as far as you can.",
                    "Pause.",
                    "Return slowly to straight legs."],
            cues: ["Hips stay down on the seat."],
            mistakes: ["Rushing the way back up."]))
        ,
        ("Machine Calf Raise", g(main: "calves", "",
            setup: ["Balls of the feet on the edge of the step, shoulders under the pads."],
            steps: ["Lower your heels as far as they go.",
                    "Pause in the stretch.",
                    "Rise as high as you can onto your toes."],
            cues: ["Full range, slow."],
            mistakes: ["Bouncing through short reps."]))
        ,

        // MARK: Bodyweight
        ("Push-Up", g(main: "chest", "front delts, triceps and core",
            setup: ["Hands just outside your shoulders, body in a straight line from head to heels."],
            steps: ["Lower your chest towards the floor, elbows near 45°.",
                    "Stop just above the floor.",
                    "Push back up to straight arms."],
            cues: ["Squeeze your glutes; the body moves as one piece."],
            mistakes: ["Hips sagging.", "Only going halfway down."]))
        ,
        ("Pull-Up", g(main: "lats", "biceps, mid back and rear delts",
            setup: ["Hands on the bar a little wider than your shoulders, palms away."],
            steps: ["Hang with straight arms, shoulders pulled down.",
                    "Pull until your chin passes the bar.",
                    "Lower all the way to straight arms."],
            cues: ["Chest to the bar.", "Elbows drive down to your sides."],
            mistakes: ["Kipping or swinging for reps.", "Stopping short of straight arms."]))
        ,
        ("Chin-Up", g(main: "lats and biceps", "mid back",
            setup: ["Hands on the bar about shoulder width, palms facing you."],
            steps: ["Hang with straight arms.",
                    "Pull until your chin passes the bar.",
                    "Lower all the way down."],
            cues: ["Pull your elbows to your ribs."],
            mistakes: ["Craning the neck to reach the bar."]))
        ,
        ("Dip", g(main: "triceps and chest", "front delts",
            setup: ["Hands on parallel bars, arms locked, shoulders down."],
            steps: ["Lower by bending your elbows, leaning slightly forward.",
                    "Go until your upper arms are about parallel to the floor.",
                    "Press back up to locked arms."],
            cues: ["Shoulders down, away from the ears."],
            mistakes: ["Dropping too deep with the shoulders rolling forward."]))
        ,
        ("Inverted Row", g(main: "mid back and lats", "biceps and rear delts",
            setup: ["Bar in the rack at about waist height. Hang under it, heels on the floor, body straight."],
            steps: ["Pull your chest to the bar.",
                    "Pause, squeezing your shoulder blades.",
                    "Lower to straight arms."],
            cues: ["Body stays straight, like a plank."],
            mistakes: ["Hips dropping as you tire."]))
        ,
        ("Hanging Leg Raise", g(main: "abs", "obliques",
            setup: ["Hang from a bar, hands shoulder width."],
            steps: ["Raise your legs, knees bent or straight, until your thighs pass parallel.",
                    "Curl your pelvis up at the top.",
                    "Lower slowly without swinging."],
            cues: ["Tilt the pelvis, don't just lift the legs."],
            mistakes: ["Swinging to get the legs up."]))
        ,
    ]
}
