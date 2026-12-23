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
//   rehab claims, no invented numbers, and no per-person advice. Safety
//   lines are about kit (safeties, spotters, collars), never about health.
//   Lifts that are hard to describe safely in a few lines (the snatch,
//   cleans, the get-up, the pistol) keep to conservative basics and say
//   "Learn this one with a coach or a light weight first."
// Every library lift has an entry or a declared base lift (`aliases`);
// LiftSeriesTests fails if a new library lift ships without one.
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
        "weighted dip": ("Dip", "Hang the plate from a dip belt, chain short so it doesn’t swing."),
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
            cues: ["Wrists stacked over elbows. The bar touches your chest, it doesn’t bounce.",
                   "Drive your feet into the floor and keep your glutes on the bench."],
            mistakes: ["Flaring the elbows straight out, which loads the shoulders instead of the chest.",
                       "Lifting the hips off the bench to finish a rep."],
            safety: "Use the equipment as directed. Get qualified help setting up the rack, safeties and spotter.",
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
            safety: "Ask a qualified coach to check the rack, safeties and spotting arrangements for this bench angle. Skip the lift if the setup is uncertain."))
        ,
        ("Close-Grip Bench", g(main: "triceps", "chest and front delts",
            setup: ["Flat bench in the rack. Hands about shoulder width, no narrower."],
            steps: ["Unrack over your shoulders with locked arms.",
                    "Lower to the bottom of your chest, elbows close to your sides.",
                    "Press straight up until your elbows lock."],
            cues: ["Elbows tucked, forearms vertical.", "Squeeze the bar hard."],
            mistakes: ["Hands too close together, which strains the wrists.", "Elbows flaring out as you press."],
            safety: "Ask a qualified coach to check the rack, safeties and spotting arrangements for this setup. Skip the lift if the setup is uncertain."))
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
                    "Lower only as far as you can control comfortably.",
                    "Drive up through your whole foot until you stand tall."],
            cues: ["Keep the descent controlled.", "Knees follow your toes."],
            mistakes: ["Knees caving in on the way up.", "Heels lifting, weight on the toes."],
            safety: "Have a qualified coach check the rack and show you how to stop safely on this equipment before adding weight. Skip the lift if you are unsure."))
        ,
        ("Front Squat", g(main: "quads", "glutes, upper back and core",
            setup: ["Bar in the rack at shoulder height, resting on your front delts.",
                    "Clean grip with fingertips under the bar, or arms crossed."],
            steps: ["Unrack with elbows high, step back, brace.",
                    "Sit straight down between your heels, torso upright.",
                    "Drive up, leading with your elbows."],
            cues: ["Elbows up the whole rep.", "Stay tall, chest proud."],
            mistakes: ["Elbows dropping so the bar rolls forward."],
            safety: "Have a qualified coach check the rack and show you how to stop safely on this equipment before adding weight. Skip the lift if you are unsure."))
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
            safety: "Stop the set when your back starts to round. Use collars so plates can’t slide."))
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
            setup: ["Stand tall, bar at arm’s length, palms forward, hands about shoulder width."],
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
            cues: ["Crush the handles.", "Walk tall, don’t lean."],
            mistakes: ["Shoulders creeping up to the ears."]))
        ,

        // MARK: Kettlebell
        ("Kettlebell Swing", g(main: "glutes and hamstrings", "lower back, core and forearms",
            setup: ["Bell a foot in front of you, feet a little wider than hips."],
            steps: ["Hinge and grab the bell, then hike it back between your legs.",
                    "Snap your hips forward to float it to chest height.",
                    "Let it fall back and hinge again to meet it."],
            cues: ["It’s a hinge, not a squat.", "Arms are ropes; the hips do the work."],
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
            steps: ["Have a qualified coach demonstrate the controls first. Lower the platform under control.",
                    "Go as deep as your lower back stays on the pad.",
                    "Press back up without locking your knees hard."],
            cues: ["Knees follow your toes.", "Push through the whole foot."],
            mistakes: ["Going so deep the hips roll off the pad.", "Bouncing at the bottom."],
            safety: "Follow the machine instructions to secure the platform before getting out. Skip this exercise if you are unsure."))
        ,
        ("Leg Extension", g(main: "quads", "",
            setup: ["Knees in line with the machine’s pivot. Pad just above your ankles."],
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
            cues: ["Tilt the pelvis, don’t just lift the legs."],
            mistakes: ["Swinging to get the legs up."]))
        ,
        // MARK: More barbell
        ("Landmine Press", g(main: "shoulders and upper chest", "triceps and core",
            setup: ["One end of the bar in a landmine or a padded corner, plates on the other end.",
                    "Stand facing the loaded end, feet hip width, or kneel on one knee."],
            steps: ["Hold the end of the bar at your shoulder, elbow tucked in.",
                    "Press up and forward until your arm is straight.",
                    "Lower it back to your shoulder under control.",
                    "Finish all reps, then switch sides."],
            cues: ["Ribs down, glutes tight.", "Reach through at the top of each rep."],
            mistakes: ["Leaning back to push the weight up."]))
        ,

        // MARK: More dumbbell: chest
        ("DB Floor Press", g(main: "chest", "triceps and front delts",
            setup: ["Lie on the floor, knees bent, feet flat. Dumbbells over your chest, palms forward."],
            steps: ["Lower the dumbbells until your upper arms rest on the floor.",
                    "Pause for a moment with the weight still in your hands.",
                    "Press back up until your arms are straight."],
            cues: ["Elbows near 45° from your sides.", "Settle the elbows down, don’t bounce them."],
            mistakes: ["Dropping the elbows into the floor to rebound out of the bottom."]))
        ,
        ("Incline DB Fly", g(main: "upper chest", "front delts",
            setup: ["Bench at about 30°. Dumbbells over your upper chest, palms facing each other."],
            steps: ["With a slight bend in the elbows, open your arms out wide.",
                    "Lower until you feel a stretch across the top of your chest.",
                    "Bring the dumbbells back together in the same arc."],
            cues: ["The elbow angle stays the same all the way.", "Shoulder blades stay back on the bench."],
            mistakes: ["Bending the elbows so it turns into a press."]))
        ,
        ("DB Pullover", g(main: "lats and chest", "triceps",
            setup: ["Lie on a flat bench. Hold one dumbbell over your chest with both hands cupped under the top end."],
            steps: ["Keep a slight bend in the elbows.",
                    "Lower the dumbbell back behind your head until you feel a stretch in your lats and chest.",
                    "Pull it back up over your chest in the same arc."],
            cues: ["Elbows keep the same slight bend.", "Ribs stay down; don’t arch to reach further."],
            mistakes: ["Bending the elbows so it becomes a triceps extension."],
            safety: "The dumbbell passes over your face: hold it firmly by the top plate, and only use one with tight, fixed plates."))
        ,
        ("DB Squeeze Press", g(main: "chest", "triceps and front delts",
            setup: ["Flat bench. Hold the dumbbells over your chest, palms facing in, pressed together."],
            steps: ["Squeeze the dumbbells together hard.",
                    "Keep squeezing as you lower them to your chest.",
                    "Press back up without letting them come apart."],
            cues: ["The squeeze never lets up.", "Shoulder blades pinned back."],
            mistakes: ["Letting the dumbbells drift apart so it becomes a normal press."]))
        ,

        // MARK: More dumbbell: shoulders
        ("Standing DB Press", g(main: "shoulders", "triceps and core",
            setup: ["Stand tall, feet hip width. Dumbbells at shoulder height, palms forward."],
            steps: ["Brace your stomach and squeeze your glutes.",
                    "Press the dumbbells up until your arms are straight.",
                    "Lower back to shoulder height."],
            cues: ["Ribs down, no leaning back.", "Wrists over elbows."],
            mistakes: ["Arching the lower back to finish the rep."]))
        ,
        ("Arnold Press", g(main: "shoulders", "triceps and upper chest",
            setup: ["Sit tall on an upright bench. Dumbbells in front of your shoulders, palms facing you."],
            steps: ["Press up and turn your palms to face forward as the dumbbells rise.",
                    "Finish with your arms straight overhead, palms forward.",
                    "Lower and turn them back to palms facing you."],
            cues: ["One smooth turn, not a twist at the top.", "Back stays against the pad."],
            mistakes: ["Rushing the turn and losing control of the dumbbells."]))
        ,
        ("Single-Arm DB Press", g(main: "shoulders", "triceps and core",
            setup: ["Stand or sit tall, one dumbbell at shoulder height, palm forward. Free hand on your hip."],
            steps: ["Brace and press the dumbbell straight up.",
                    "Lock out over your shoulder.",
                    "Lower back to shoulder height.",
                    "Finish all reps, then switch sides."],
            cues: ["Stay square; don’t lean away from the weight.", "Ribs down."],
            mistakes: ["Side-bending to get the dumbbell up."]))
        ,
        ("Leaning Lateral Raise", g(main: "side delts", "upper traps",
            setup: ["Hold an upright or rack with one hand and lean away from it. Dumbbell in the other hand, at your side."],
            steps: ["With a slight bend in the elbow, raise the dumbbell out to the side.",
                    "Stop at about shoulder height.",
                    "Lower slowly.",
                    "Finish all reps, then switch sides."],
            cues: ["Lead with the elbow.", "The lean stays the same; only the arm moves."],
            mistakes: ["Swinging your body to start the rep."]))
        ,
        ("Front Raise", g(main: "front delts", "upper chest",
            setup: ["Stand tall, dumbbells in front of your thighs, palms facing you."],
            steps: ["Raise the dumbbells in front of you, elbows soft.",
                    "Stop at about shoulder height.",
                    "Lower slowly."],
            cues: ["Stay tall; don’t lean back.", "Slow on the way down."],
            mistakes: ["Swinging the weight up with your hips."]))
        ,
        ("DB Y Raise", g(main: "traps and side delts", "rear delts",
            setup: ["Lie face down on a bench at about 30°, light dumbbells hanging, thumbs up."],
            steps: ["Raise your arms up and out into a Y, in line with your body.",
                    "Pause at the top.",
                    "Lower slowly."],
            cues: ["Thumbs point up.", "Shoulders down, away from your ears."],
            mistakes: ["Going heavy and shrugging the weight up."]))
        ,
        ("DB Upright Row", g(main: "side delts and traps", "biceps and forearms",
            setup: ["Stand tall, dumbbells in front of your thighs, palms facing you."],
            steps: ["Pull the dumbbells up along your body, elbows leading.",
                    "Stop when they reach the bottom of your chest.",
                    "Lower slowly."],
            cues: ["Elbows stay higher than the hands.", "Keep the dumbbells close to your body."],
            mistakes: ["Pulling the dumbbells right up to your chin."]))
        ,

        // MARK: More dumbbell: back
        ("Bent-Over DB Row", g(main: "mid back and lats", "rear delts, biceps and lower back",
            setup: ["Dumbbells in hand, hinge until your torso is close to parallel, back flat, knees soft."],
            steps: ["Let the dumbbells hang under your shoulders.",
                    "Pull them towards your hips, elbows back.",
                    "Lower until your arms are straight."],
            cues: ["Torso stays still.", "Pull to the hips, not the chest."],
            mistakes: ["Standing up a little more on every rep."]))
        ,
        ("Kroc Row", g(main: "lats and mid back", "rear delts, biceps and forearms",
            setup: ["Free hand on a bench or rack, feet staggered. Heavy dumbbell hanging under your shoulder."],
            steps: ["Back flat, pull the dumbbell up towards your hip.",
                    "Lower it all the way to a full stretch.",
                    "Keep going for the full set of reps, then switch sides."],
            cues: ["A little body movement is fine; the back still stays flat.", "Full stretch at the bottom."],
            mistakes: ["Rounding the back as the set gets hard."]))
        ,
        ("Renegade Row", g(main: "mid back and lats", "core and triceps",
            setup: ["High plank with your hands on two dumbbells, feet wider than hips."],
            steps: ["Brace and row one dumbbell to your hip.",
                    "Set it back down under control.",
                    "Row the other side; that’s one rep."],
            cues: ["Hips stay square to the floor.", "Push the floor away with the other hand."],
            mistakes: ["Twisting the hips to lift the dumbbell."],
            safety: "Use hex dumbbells that sit flat, so they can’t roll under your hands."))
        ,
        ("DB Seal Row", g(main: "mid back and lats", "rear delts and biceps",
            setup: ["Lie face down on a flat bench raised high enough that your arms hang straight without the dumbbells touching the floor."],
            steps: ["Let the dumbbells hang under your shoulders.",
                    "Pull them up, elbows back, until they reach the bench.",
                    "Lower until your arms are straight."],
            cues: ["Chest stays on the bench.", "Squeeze the shoulder blades at the top."],
            mistakes: ["Lifting the head and chest to swing the weight."],
            safety: "Raise the bench only on a stable base made for it, never on loose plates."))
        ,

        // MARK: More dumbbell: arms
        ("Incline DB Curl", g(main: "biceps", "forearms",
            setup: ["Bench at about 45 to 60°. Sit back, arms hanging straight down behind your body, palms forward."],
            steps: ["Curl the dumbbells up, upper arms staying still.",
                    "Squeeze at the top.",
                    "Lower slowly all the way down."],
            cues: ["Let the arms hang back for the stretch.", "Elbows don’t drift forward."],
            mistakes: ["Lifting the shoulders off the bench to swing the weight."]))
        ,
        ("Concentration Curl", g(main: "biceps", "forearms",
            setup: ["Sit on a bench, feet wide. Back of your upper arm against the inside of your thigh."],
            steps: ["Curl the dumbbell up towards your shoulder.",
                    "Squeeze at the top.",
                    "Lower slowly to a straight arm.",
                    "Finish all reps, then switch sides."],
            cues: ["The upper arm stays pinned to your thigh.", "Slow on the way down."],
            mistakes: ["Using your shoulder or back to lift the weight."]))
        ,
        ("Spider Curl", g(main: "biceps", "forearms",
            setup: ["Lie chest down on an incline bench, arms hanging straight down, palms forward."],
            steps: ["Curl the dumbbells up, upper arms staying vertical.",
                    "Squeeze at the top.",
                    "Lower slowly to straight arms."],
            cues: ["Upper arms don’t move.", "Chest stays on the pad."],
            mistakes: ["Swinging the elbows forward to finish the rep."]))
        ,
        ("Zottman Curl", g(main: "biceps and forearms", "",
            setup: ["Stand tall, dumbbells at your sides, palms forward."],
            steps: ["Curl up with your palms facing up.",
                    "At the top, turn your palms to face down.",
                    "Lower slowly with your palms down, then turn them back up at the bottom."],
            cues: ["Elbows pinned to your sides.", "Lower slower than you lift."],
            mistakes: ["Turning the hands halfway down instead of at the top."]))
        ,
        ("DB Skull Crusher", g(main: "triceps", "",
            setup: ["Lie on a flat bench, dumbbells over your shoulders, palms facing each other."],
            steps: ["Bend only at the elbows, lowering the dumbbells beside your head.",
                    "Go until you feel a stretch in the triceps.",
                    "Straighten your arms back up."],
            cues: ["Upper arms stay still.", "Slow on the way down."],
            mistakes: ["Elbows flaring out wide."]))
        ,
        ("DB Kickback", g(main: "triceps", "",
            setup: ["Hinge forward with a hand and knee on a bench. Upper arm against your side, parallel to the floor."],
            steps: ["Straighten your elbow until your arm is in line with your body.",
                    "Squeeze for a second.",
                    "Bend back to about 90°.",
                    "Finish all reps, then switch sides."],
            cues: ["Only the forearm moves.", "Light weight, full lockout."],
            mistakes: ["Swinging the upper arm to move the weight."]))
        ,
        ("Tate Press", g(main: "triceps", "chest",
            setup: ["Lie on a flat bench, dumbbells over your chest, palms facing your feet, ends touching."],
            steps: ["Bend your elbows out to the sides, lowering the dumbbells to your chest.",
                    "Keep the ends of the dumbbells together.",
                    "Straighten your elbows to press back up."],
            cues: ["Upper arms stay out to the sides.", "Light weight, controlled."],
            mistakes: ["Turning it into a bench press by moving the upper arms."]))
        ,
        ("DB Wrist Curl", g(main: "forearms", "",
            setup: ["Sit with your forearms on your thighs or a bench, wrists just past the edge, palms up."],
            steps: ["Let the dumbbells roll down towards your fingers.",
                    "Curl your wrists up as far as they go.",
                    "Lower slowly."],
            cues: ["Forearms stay flat.", "Small range, full control."],
            mistakes: ["Lifting the forearms to help."]))
        ,

        // MARK: More dumbbell: legs
        ("DB Reverse Lunge", g(main: "glutes and quads", "hamstrings and adductors",
            setup: ["Stand tall, dumbbells at your sides."],
            steps: ["Step one foot back.",
                    "Lower until your back knee nearly touches the floor.",
                    "Push through the front foot to step back up.",
                    "Alternate legs, or finish one side first."],
            cues: ["Most of your weight on the front leg.", "Torso tall."],
            mistakes: ["Stepping back so short the front heel lifts."]))
        ,
        ("DB Step-Up", g(main: "quads and glutes", "hamstrings and adductors",
            setup: ["A box or bench about knee height or lower. Dumbbells at your sides."],
            steps: ["Put your whole foot on the box.",
                    "Drive through that foot to stand up on it.",
                    "Step back down with control.",
                    "Finish all reps, then switch legs."],
            cues: ["The top leg does the work; don’t push off the back foot.", "Stand tall at the top."],
            mistakes: ["A box so high your hips drop below your knee and you lean far forward."],
            safety: "Use a box or bench that can’t slide or tip."))
        ,
        ("Single-Leg DB RDL", g(main: "hamstrings and glutes", "lower back and core",
            setup: ["Stand on one leg, knee soft, a dumbbell in the opposite hand. Hold a rack with your free hand if you need balance."],
            steps: ["Hinge forward at the hip as the free leg reaches back.",
                    "Lower until you feel a hamstring stretch, back flat.",
                    "Drive the hip forward to stand tall.",
                    "Finish all reps, then switch legs."],
            cues: ["Hips stay level; don’t let them open up.", "Back leg in line with your body."],
            mistakes: ["Rounding the back to reach the floor."]))
        ,
        ("DB Sumo Squat", g(main: "glutes and adductors", "quads",
            setup: ["Feet wide, toes turned out. Hold one dumbbell by its top end, hanging between your legs."],
            steps: ["Sit straight down, knees moving out over your toes.",
                    "Go as deep as your back stays flat.",
                    "Stand up through your whole foot."],
            cues: ["Knees track your toes.", "Chest up."],
            mistakes: ["Knees caving in as you stand."]))
        ,
        ("DB Hip Thrust", g(main: "glutes", "hamstrings and quads",
            setup: ["Upper back against a bench, the edge just under your shoulder blades.",
                    "One dumbbell across your hips, held at both ends. Feet flat, about hip width."],
            steps: ["Tuck your chin and brace.",
                    "Drive through your heels until your hips are level with your knees and shoulders.",
                    "Squeeze for a second, then lower under control."],
            cues: ["Shins vertical at the top.", "Ribs down, chin tucked."],
            mistakes: ["Arching the lower back instead of extending the hips."]))
        ,
        ("DB Calf Raise", g(main: "calves", "",
            setup: ["Balls of your feet on the edge of a step, dumbbells at your sides. Hold a support if you need it."],
            steps: ["Lower your heels as far as they go.",
                    "Pause in the stretch.",
                    "Rise as high as you can onto your toes."],
            cues: ["Full range, slow.", "Pause at the top."],
            mistakes: ["Bouncing through short reps."]))
        ,
        ("Single-Leg DB Calf Raise", g(main: "calves", "",
            setup: ["Ball of one foot on a step, dumbbell in the same-side hand, the other hand on a support."],
            steps: ["Lower your heel as far as it goes.",
                    "Pause in the stretch.",
                    "Rise as high as you can.",
                    "Finish all reps, then switch legs."],
            cues: ["Full range, slow.", "The support is for balance, not for pulling."],
            mistakes: ["Bending the knee to bounce the weight up."]))
        ,

        // MARK: More dumbbell: full body
        ("Suitcase Carry", g(main: "obliques and forearms", "core and traps",
            setup: ["One heavy dumbbell at your side. Pick it up like a deadlift."],
            steps: ["Stand tall, shoulders level.",
                    "Walk with short, steady steps for the distance or time.",
                    "Set it down, switch hands and walk back."],
            cues: ["Don’t lean towards the weight or away from it.", "Crush the handle."],
            mistakes: ["Letting the loaded shoulder drop."]))
        ,
        ("DB Thruster", g(main: "quads, glutes and shoulders", "triceps and core",
            setup: ["Dumbbells at your shoulders, palms facing in. Feet shoulder width."],
            steps: ["Squat down, elbows up, chest tall.",
                    "Drive up hard out of the bottom.",
                    "Use that drive to press the dumbbells overhead in one movement.",
                    "Lower them to your shoulders as you sit into the next squat."],
            cues: ["Legs start the press.", "Lock out overhead, ribs down."],
            mistakes: ["Pressing before you’ve stood up, so the arms do all the work."]))
        ,
        ("DB Snatch", g(main: "glutes, hamstrings and shoulders", "traps, quads and core",
            setup: ["One dumbbell on the floor between your feet, feet hip width."],
            steps: ["Hinge down and grab it, back flat.",
                    "Drive hard through your legs and hips, pulling the dumbbell up close to your body.",
                    "As it rises, turn your elbow under and punch it straight overhead.",
                    "Lower it to your shoulder, then to the floor, under control.",
                    "Finish all reps, then switch hands."],
            cues: ["The hips do the lifting; the arm guides it.", "Keep it close to your body."],
            mistakes: ["Swinging it out in front instead of pulling it up close.", "Pressing it out instead of punching under it."],
            safety: "Learn this one with a coach or a light weight first. Clear the space around you and lower the dumbbell rather than dropping it."))
        ,
        ("DB Clean and Press", g(main: "shoulders, glutes and quads", "hamstrings, traps and triceps",
            setup: ["Dumbbells on the floor at your sides, feet hip width."],
            steps: ["Hinge down and grab the dumbbells, back flat.",
                    "Stand up fast and pull them up, dropping under to catch them at your shoulders.",
                    "Press them overhead.",
                    "Lower to your shoulders, then back to the floor."],
            cues: ["Jump the weight up with your legs.", "Ribs down for the press."],
            mistakes: ["Curling the dumbbells up with your arms."],
            safety: "Learn this one with a coach or a light weight first."))
        ,

        // MARK: More kettlebell
        ("KB Overhead Press", g(main: "shoulders", "triceps and core",
            setup: ["Bell in the rack position: handle in your palm, bell resting on your forearm, elbow tucked."],
            steps: ["Brace and squeeze your glutes.",
                    "Press the bell straight up until your arm is locked.",
                    "Lower back to the rack position.",
                    "Finish all reps, then switch sides."],
            cues: ["Wrist straight, knuckles to the ceiling.", "Ribs down, no lean."],
            mistakes: ["Letting the wrist bend back under the bell."]))
        ,
        ("KB Row", g(main: "lats and mid back", "rear delts and biceps",
            setup: ["Hand and knee on a bench, or a staggered stance with a hand on your knee. Bell hanging under your shoulder."],
            steps: ["Back flat, pull the bell up towards your hip.",
                    "Pause at the top.",
                    "Lower until your arm is straight.",
                    "Finish all reps, then switch sides."],
            cues: ["Pull to the hip.", "Shoulders square to the floor."],
            mistakes: ["Twisting the torso to lift more."]))
        ,
        ("KB Clean", g(main: "glutes and hamstrings", "forearms, traps and core",
            setup: ["Bell a little in front of you, feet hip width."],
            steps: ["Hinge and hike the bell back between your legs.",
                    "Snap your hips forward and guide the bell up close to your body.",
                    "Let it settle into the rack position on your forearm, elbow tucked.",
                    "Drop it back between your legs for the next rep."],
            cues: ["Keep the bell close; zip it up your body.", "Loose grip as it turns over."],
            mistakes: ["Swinging the bell wide so it flips over and hits your forearm."],
            safety: "Learn this one with a coach or a light weight first. Clear space in front of and behind you."))
        ,
        ("Turkish Get-Up", g(main: "core and shoulders", "glutes, obliques and triceps",
            setup: ["Lie on your back with the bell pressed straight up over your shoulder, that knee bent, foot flat."],
            steps: ["Roll up onto the opposite elbow, then onto that hand, eyes on the bell.",
                    "Lift your hips into a bridge and sweep the straight leg back under you to kneel.",
                    "Bring your torso upright, then stand up from the kneel.",
                    "Reverse every step slowly to get back to the floor."],
            cues: ["The arm holding the bell stays locked and vertical.", "Move slowly; each position is a pause."],
            mistakes: ["Taking your eyes off the bell or letting the arm bend."],
            safety: "Learn this one with a coach or a light weight first. Many people learn it with a shoe balanced on the fist instead of a bell."))
        ,
        ("KB Rack Carry", g(main: "core", "shoulders, upper back and forearms",
            setup: ["Clean two bells into the rack position: handles in your palms, bells on your forearms, elbows tucked."],
            steps: ["Stand tall and brace.",
                    "Walk with short, steady steps for the distance or time.",
                    "Lower the bells under control."],
            cues: ["Ribs down; don’t lean back.", "Elbows stay tucked in."],
            mistakes: ["Arching the lower back under the weight."]))
        ,

        // MARK: More cable
        ("Cable Lateral Raise", g(main: "side delts", "upper traps",
            setup: ["Pulley at the bottom, single handle. Stand side-on, the handle in the far hand, crossing in front of you."],
            steps: ["With a slight bend in the elbow, raise your arm out to the side.",
                    "Stop at about shoulder height.",
                    "Lower slowly.",
                    "Finish all reps, then switch sides."],
            cues: ["Lead with the elbow.", "Stay tall; only the arm moves."],
            mistakes: ["Leaning away from the machine to swing the weight."]))
        ,
        ("Single-Arm Cable Row", g(main: "lats and mid back", "rear delts and biceps",
            setup: ["Single handle on a pulley at about chest height. Staggered stance, arm straight."],
            steps: ["Pull the handle to your side, elbow back.",
                    "Pause with your shoulder blade pulled back.",
                    "Return until your arm is straight, letting the shoulder reach forward a little.",
                    "Finish all reps, then switch sides."],
            cues: ["Torso stays square.", "Elbow close to your side."],
            mistakes: ["Twisting your whole body to move the weight."]))
        ,
        ("Cable Crunch", g(main: "abs", "obliques",
            setup: ["Rope on a high pulley. Kneel facing the machine, rope ends beside your head."],
            steps: ["Hips stay still.",
                    "Crunch your ribs down towards your hips, rounding your back.",
                    "Return slowly until you feel a stretch in your stomach."],
            cues: ["Curl the spine; the hips don’t move.", "Exhale as you crunch."],
            mistakes: ["Sitting back on your heels so the hips do the work."]))
        ,
        ("Cable Glute Kickback", g(main: "glutes", "hamstrings",
            setup: ["Ankle strap on a low pulley. Face the machine, hands on it, slight forward lean."],
            steps: ["With a slight bend in the knee, push the strapped leg straight back.",
                    "Squeeze your glute at the top.",
                    "Return slowly.",
                    "Finish all reps, then switch legs."],
            cues: ["Hips stay square.", "The movement is at the hip, not the lower back."],
            mistakes: ["Arching the lower back to kick higher."]))
        ,

        // MARK: More machines
        ("Pec Deck", g(main: "chest", "front delts",
            setup: ["Seat height so the handles are at chest height. Back flat on the pad."],
            steps: ["Elbows soft, bring the handles together in front of your chest.",
                    "Squeeze for a second.",
                    "Open slowly until you feel a stretch across your chest."],
            cues: ["Elbows stay slightly bent the whole way.", "Shoulder blades stay back."],
            mistakes: ["Letting the weight pull your arms back past a comfortable stretch."]))
        ,
        ("Machine Shoulder Press", g(main: "shoulders", "triceps and upper chest",
            setup: ["Seat height so the handles start at about shoulder height. Back flat on the pad."],
            steps: ["Grip the handles and brace.",
                    "Press up until your arms are nearly straight.",
                    "Lower back to shoulder height."],
            cues: ["Back stays on the pad.", "Wrists over elbows."],
            mistakes: ["Arching off the pad to finish reps."]))
        ,
        ("Machine Row", g(main: "mid back and lats", "rear delts and biceps",
            setup: ["Chest pad set so your arms are straight when you hold the handles."],
            steps: ["Chest on the pad, pull the handles back, elbows close.",
                    "Squeeze your shoulder blades together.",
                    "Return until your arms are straight."],
            cues: ["Chest stays on the pad.", "Lead with the elbows."],
            mistakes: ["Leaning back off the pad to move the weight."]))
        ,
        ("Hack Squat", g(main: "quads", "glutes and adductors",
            setup: ["Back flat on the pad, shoulders under the pads. Feet shoulder width in the middle of the platform."],
            steps: ["Have a qualified coach demonstrate how to start and stop on this machine first.",
                    "Lower under control as deep as your back stays on the pad.",
                    "Drive back up through your whole foot."],
            cues: ["Knees follow your toes.", "Back and hips stay on the pad."],
            mistakes: ["Heels lifting off the platform."],
            safety: "Secure the machine as shown before stepping out. Skip this exercise if you are unsure."))
        ,
        ("Smith Machine Squat", g(main: "quads and glutes", "adductors and hamstrings",
            setup: ["Bar on your upper back. Feet shoulder width, a little in front of the bar."],
            steps: ["Release the bar as shown for this machine.",
                    "Lower only as far as you can control comfortably.",
                    "Drive up through your whole foot.",
                    "Secure the bar as shown for this machine before you step away."],
            cues: ["Knees follow your toes.", "Keep each rep controlled."],
            mistakes: ["Feet set so far forward that your lower back rounds at the bottom."],
            safety: "Follow the instructions for this machine. Ask a qualified coach to check its stops and show you how to secure the bar. Skip the lift if you are unsure."))
        ,

        // MARK: More bodyweight
        ("Pistol Squat", g(main: "quads and glutes", "adductors and core",
            setup: ["Stand on one leg, the other leg held out in front. Hold a rack or post for balance while you learn it."],
            steps: ["Reach your arms forward and sit down on the standing leg.",
                    "Go as deep as you can control, or down to a box.",
                    "Drive up through the whole foot.",
                    "Finish all reps, then switch legs."],
            cues: ["Heel stays down.", "Knee follows your toes."],
            mistakes: ["Dropping into the bottom without control."],
            safety: "Learn this one with a coach or a light weight first. Squatting to a box or holding a support is the usual way in."))
        ,

        // MARK: Build 22: body-weight rungs
        ("Bodyweight Squat", g(main: "quads and glutes", "adductors and hamstrings",
            setup: ["Feet about shoulder width, toes turned out a little. Arms forward for balance.",
                    "Squat to a chair or bench behind you while you learn the depth."],
            steps: ["Sit your hips back and down, knees bending over your toes.",
                    "Go as low as you can keep your heels down and back long.",
                    "Stand up through your whole foot."],
            cues: ["Knees follow your toes.", "Chest up, weight over the middle of the foot."],
            mistakes: ["Heels lifting at the bottom.", "Knees caving in as you stand."]))
        ,
        ("Split Squat", g(main: "quads and glutes", "adductors and hamstrings",
            setup: ["One foot forward, one back, a long stride apart, back heel up. Hold a wall or chair for balance."],
            steps: ["Lower straight down until the back knee is just above the floor.",
                    "Keep the front heel down.",
                    "Push through the front foot to stand.",
                    "Finish all reps, then switch legs."],
            cues: ["Move up and down, not forward.", "Front knee follows the toes."],
            mistakes: ["A stride so short the front heel lifts.", "Dropping onto the back knee."]))
        ,
        ("Reverse Lunge", g(main: "glutes and quads", "adductors and hamstrings",
            setup: ["Stand tall, feet hip width. Hold a wall or chair if you need balance."],
            steps: ["Step one foot back and lower until the back knee is just above the floor.",
                    "Keep most of your weight on the front foot.",
                    "Push through the front foot to step back up.",
                    "Finish all reps, then switch legs."],
            cues: ["Long step back, torso tall.", "Front knee follows the toes."],
            mistakes: ["Pushing off the back foot instead of the front.", "Letting the front knee cave in."]))
        ,
        ("Glute Bridge", g(main: "glutes", "hamstrings and core",
            setup: ["Lie on your back, knees bent, feet flat and hip width, close to your hips."],
            steps: ["Squeeze your glutes and lift your hips until knees, hips and shoulders line up.",
                    "Pause for a second at the top.",
                    "Lower your hips to the floor."],
            cues: ["Push through your heels.", "Ribs down; the glutes do the lifting, not the lower back."],
            mistakes: ["Arching the lower back at the top.", "Feet so far away the hamstrings cramp."]))
        ,
        ("Couch Hip Thrust", g(main: "glutes", "hamstrings and quads",
            setup: ["Upper back against the edge of a sturdy couch or bench, knees bent, feet flat and hip width.",
                    "Check the couch can’t slide before the first rep."],
            steps: ["Drive your hips up until your thighs and torso are level.",
                    "Squeeze your glutes for a second at the top.",
                    "Lower your hips under control."],
            cues: ["Chin tucked, ribs down.", "Shins about vertical at the top."],
            mistakes: ["Over-arching the lower back to get higher.", "Pushing through the toes."],
            safety: "Use furniture that is stable and can’t slide. A couch against a wall is the usual way."))
        ,
        ("Single-Leg Glute Bridge", g(main: "glutes", "hamstrings and core",
            setup: ["Lie on your back, one knee bent with the foot flat, the other leg straight or held to your chest."],
            steps: ["Push through the planted heel and lift your hips level.",
                    "Pause at the top without letting the hips tilt.",
                    "Lower under control.",
                    "Finish all reps, then switch legs."],
            cues: ["Hips stay level.", "Squeeze the working glute."],
            mistakes: ["One hip dropping.", "Pushing up with the lower back."]))
        ,
        ("Incline Push-Up", g(main: "chest", "front delts, triceps and core",
            setup: ["Hands on a sturdy counter, table or bench edge, a little wider than your shoulders.",
                    "Walk your feet back until your body is straight. Higher hands make it easier."],
            steps: ["Lower your chest to the edge, elbows near 45°.",
                    "Touch lightly.",
                    "Push back to straight arms."],
            cues: ["Body moves as one piece.", "Squeeze your glutes."],
            mistakes: ["Hips sagging.", "Flaring the elbows straight out."],
            safety: "Use a surface that can’t slide or tip."))
        ,
        ("Decline Push-Up", g(main: "upper chest", "front delts, triceps and core",
            setup: ["Feet on a low, sturdy step or bench, hands on the floor just outside your shoulders."],
            steps: ["Lower your chest towards the floor, elbows near 45°.",
                    "Stop just above the floor.",
                    "Push back to straight arms."],
            cues: ["Body straight from head to heels.", "Start with a low step."],
            mistakes: ["Hips piking up.", "Dropping the head first."]))
        ,
        ("Close-Grip Push-Up", g(main: "triceps", "chest and front delts",
            setup: ["Hands under your shoulders or a little closer, body straight. Hands on a bench or counter make it easier."],
            steps: ["Lower your chest, elbows close to your sides.",
                    "Stop just above the floor or the edge.",
                    "Push back to straight arms."],
            cues: ["Elbows brush your ribs.", "Body moves as one piece."],
            mistakes: ["Elbows flaring out.", "Hips sagging."]))
        ,
        ("Pike Push-Up", g(main: "shoulders", "triceps and upper chest",
            setup: ["Hands on the floor shoulder width, hips high so your body makes an upside-down V."],
            steps: ["Bend your elbows and lower the top of your head towards the floor between your hands.",
                    "Stop just above the floor.",
                    "Push back up to straight arms."],
            cues: ["Hips stay high.", "Head moves forward of your hands at the bottom, like a triangle."],
            mistakes: ["Turning it into a push-up by dropping the hips.", "Going faster than you can control."]))
        ,
        ("Negative Pull-Up", g(main: "lats", "biceps, mid back and rear delts",
            setup: ["Step up on a box or chair until your chin is over the bar, hands a little wider than shoulders."],
            steps: ["Take your feet off the support with your chin over the bar.",
                    "Lower yourself slowly, about three to five seconds, to straight arms.",
                    "Step back up to the top for the next rep."],
            cues: ["Shoulders pulled down as you lower.", "Control the whole way down."],
            mistakes: ["Dropping the last part of the rep.", "Jumping off the support to start."],
            safety: "Use a bar that is fixed securely and a stable box or chair."))
        ,
        ("Plank", g(main: "abs", "obliques, glutes and shoulders",
            setup: ["Forearms on the floor under your shoulders, legs straight, on your toes. Knees down makes it easier."],
            steps: ["Lift your body into one straight line from head to heels.",
                    "Hold, breathing normally, for the seconds shown.",
                    "Lower your knees to finish. Log the seconds you held as reps."],
            cues: ["Squeeze your glutes and brace your stomach.", "Push the floor away with your forearms."],
            mistakes: ["Hips sagging or piking up.", "Holding your breath."]))
        ,
        ("Calf Raise", g(main: "calves", "feet and ankles",
            setup: ["Stand with the balls of your feet on a step, heels off the edge. Hold a rail or wall."],
            steps: ["Lower your heels below the step.",
                    "Pause at the bottom.",
                    "Rise as high as you can onto your toes."],
            cues: ["Full range, slow.", "Pause at the top."],
            mistakes: ["Bouncing through short reps."],
            safety: "Hold something solid so you can’t slip off the step."))
        ,

        // MARK: Build 22: bands
        ("Band Row", g(main: "mid back and lats", "biceps and rear delts",
            setup: ["Sit with legs straight and loop the band round the soles of your feet, or anchor it in a door at chest height.",
                    "Number your bands 1 (lightest) to 5. Use the one the plan names."],
            steps: ["Sit or stand tall, arms straight, band taut.",
                    "Pull your hands to your lower ribs, squeezing your shoulder blades.",
                    "Return slowly to straight arms."],
            cues: ["Elbows close to your sides.", "Shoulders down, away from your ears."],
            mistakes: ["Leaning back to finish the rep.", "Letting the band snap back."],
            safety: "Check the band for nicks or tears before every workout, and that a door anchor sits in a closed door that opens away from you."))
        ,
        ("Band Pulldown", g(main: "lats", "biceps and mid back",
            setup: ["Anchor the band high in a closed door. Kneel facing it, arms up and the band taut."],
            steps: ["Pull your elbows down to your sides.",
                    "Squeeze your back at the bottom.",
                    "Let your arms return up slowly."],
            cues: ["Chest up, elbows drive down.", "Move further from the door to make it harder."],
            mistakes: ["Pulling with the arms only.", "Rocking the body back."],
            safety: "Check the band for nicks or tears before every workout, and that the anchor sits in a closed door that opens away from you."))
        ,
        ("Band Overhead Press", g(main: "shoulders", "triceps and upper chest",
            setup: ["Stand on the middle of the band, feet hip width, a handle at each shoulder."],
            steps: ["Brace your stomach.",
                    "Press the handles overhead until your arms are straight.",
                    "Lower slowly to your shoulders."],
            cues: ["Ribs down, glutes tight.", "A wider stance on the band makes it harder."],
            mistakes: ["Arching the lower back.", "Letting the band yank the hands down."],
            safety: "Check the band for nicks or tears before every workout, and keep it well under your feet."))
        ,
        ("Band Curl", g(main: "biceps", "forearms",
            setup: ["Stand on the middle of the band, a handle in each hand, palms forward."],
            steps: ["Curl your hands up to your shoulders.",
                    "Squeeze at the top.",
                    "Lower slowly to straight arms."],
            cues: ["Elbows stay at your sides."],
            mistakes: ["Swinging the body.", "Letting the hands drop fast."],
            safety: "Check the band for nicks or tears before every workout."))
        ,
        ("Band Lateral Raise", g(main: "side delts", "traps",
            setup: ["Stand on the band, a handle in each hand at your sides. A light band is plenty."],
            steps: ["Raise your arms out to the sides, elbows soft, to shoulder height.",
                    "Pause at the top.",
                    "Lower slowly."],
            cues: ["Lead with the elbows.", "Stop at shoulder height."],
            mistakes: ["Shrugging the shoulders up.", "Swinging to get the band up."],
            safety: "Check the band for nicks or tears before every workout."))
        ,
        ("Band Pull-Apart", g(main: "rear delts", "mid back and traps",
            setup: ["Hold a light band in front of your chest, hands shoulder width, arms straight."],
            steps: ["Pull the band apart until it touches your chest, arms straight.",
                    "Squeeze your shoulder blades.",
                    "Return slowly to the start."],
            cues: ["Shoulders down.", "Hands at chest height."],
            mistakes: ["Bending the elbows to make it easier.", "Shrugging."],
            safety: "Check the band for nicks or tears before every workout."))
        ,
    ]
}
