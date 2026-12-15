import Foundation

/// An automatic pick always fits the chosen equipment and exact weekly
/// schedule. No match keeps the person's own plan available. A shorter
/// option can be browsed and chosen explicitly.
enum ProgramChoice {
    static let beginnerPrograms: Set<String> = ["novice", "dbFull", "dbUL"]

    /// Goal 0 strength, 1 muscle, 2 fat loss, 3 attendance. Unknown
    /// experience uses the beginner list, with at most four sessions.
    ///
    /// Build 20: fat loss and "just show up" have a list of their own.
    /// They used to share the strength list, so a busy lifter with three
    /// years' training and five days was given High-Volume TM (nine main
    /// sets, 75 minutes). And a strength lifter with a barbell and six
    /// days was given the dumbbell push, pull, legs: the barbell one was
    /// missing from the strength lists.
    static func order(goal: Int, experience: Int) -> [String] {
        guard (1...2).contains(experience) else {
            return goal == 0 ? ["novice", "dbUL", "dbFull"] : ["dbUL", "dbFull", "novice"]
        }
        switch goal {
        case 1:
            return ["meso", "ppl", "powerUL", "dbPPL", "dbUL", "dbFull", "novice"]
        case 0:
            return experience == 2
                ? ["waves", "volumeTM", "weeklyVI", "powerUL", "tiered", "dbUL", "ppl", "dbPPL", "novice", "dbFull"]
                : ["waves", "powerUL", "tiered", "weeklyVI", "dbUL", "novice", "dbFull", "ppl", "dbPPL", "meso"]
        default:
            // Balanced plans by days: never a training-max or record program.
            return ["powerUL", "dbUL", "dbFull", "novice", "meso", "ppl", "dbPPL"]
        }
    }

    static func pick(goal: Int, experience: Int, days: Int, fits: (TrainingProgram) -> Bool) -> TrainingProgram? {
        for id in order(goal: goal, experience: experience) {
            if let p = TrainingProgram.all.first(where: { $0.id == id }), p.days.contains(days), fits(p) { return p }
        }
        return nil
    }

    /// A separate option, never silently assigned by onboarding.
    static func alternative(goal: Int, experience: Int, days: Int, fits: (TrainingProgram) -> Bool) -> TrainingProgram? {
        guard (3...6).contains(days) else { return nil }
        for n in stride(from: days - 1, through: 2, by: -1) {
            if let p = pick(goal: goal, experience: experience, days: n, fits: fits) { return p }
        }
        return nil
    }

    /// A first-time lifter can browse the full upper/lower rotation. Four
    /// available days alone do not opt them into its four-set exercises.
    static func needsReview(_ program: TrainingProgram, experience: Int) -> Bool {
        !(1...2).contains(experience) && program.kind == .dumbbellUpperLower
    }

    static var onboardingDefault: TrainingProgram? {
        guard let program = forYou, !needsReview(program, experience: UserDefaults.standard.integer(forKey: "experience"))
        else { return nil }
        return program
    }

    static var forYou: TrainingProgram? {
        let d = UserDefaults.standard
        return pick(goal: d.integer(forKey: "goal"), experience: d.integer(forKey: "experience"),
                    days: d.object(forKey: "daysPerWeek") as? Int ?? 4, fits: KitFit.fits)
    }
}
