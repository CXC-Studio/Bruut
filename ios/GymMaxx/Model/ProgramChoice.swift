import Foundation

/// An automatic pick always fits the chosen equipment and exact weekly
/// schedule. No match keeps the person's own plan available. A shorter
/// option can be browsed and chosen explicitly.
enum ProgramChoice {
    static let beginnerPrograms: Set<String> = ["novice", "dbFull", "dbUL"]

    /// Goal 0 strength, 1 muscle, 2 fat loss, 3 attendance. Unknown
    /// experience uses the beginner list, with at most four sessions.
    static func order(goal: Int, experience: Int) -> [String] {
        guard (1...2).contains(experience) else {
            return goal == 0 ? ["novice", "dbUL", "dbFull"] : ["dbUL", "dbFull", "novice"]
        }
        switch (goal == 1, experience) {
        case (true, _): return ["meso", "ppl", "powerUL", "dbPPL", "dbUL", "dbFull", "novice"]
        case (false, 2): return ["waves", "volumeTM", "weeklyVI", "powerUL", "tiered", "dbUL", "dbPPL", "novice", "dbFull"]
        default: return ["waves", "powerUL", "tiered", "weeklyVI", "dbUL", "novice", "dbFull", "dbPPL", "meso"]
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
