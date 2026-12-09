import Foundation

/// The program picked from onboarding's answers. Onboarding's payoff and
/// Programs' "Picked for you" both show it.
///
/// - A beginner ("Under a year", and anyone who hasn't said) only ever gets
///   one of three: Novice 5×5 to get stronger with a barbell, else Dumbbell
///   Full Body, or Dumbbell Upper Lower at four days or more. Beginners
///   train four days at most; nothing intermediate, nothing longer.
/// - Everyone else: the goal and how long you've lifted set the order to
///   look in, then the first that fits your kit and your days a week.
/// - Nobody gets a program that needs more days than they said, except
///   that the shortest programs run three: a two-day week gets a three-day
///   program, never a four- or six-day one.
enum ProgramChoice {
    /// The programs a beginner can be given (bruut-spec.md §9, Phase 0).
    static let beginnerPrograms: Set<String> = ["novice", "dbFull", "dbUL"]

    /// A beginner's program: Novice 5×5 to get stronger with a barbell;
    /// otherwise Dumbbell Full Body, or Dumbbell Upper Lower for four days
    /// or more.
    static func beginner(goal: Int, days: Int, barbell: Bool) -> String {
        if goal == 0, barbell { return "novice" }
        return days >= 4 ? "dbUL" : "dbFull"
    }

    /// Program ids in the order to try, by goal (0 stronger, 1 muscle,
    /// 2 lose fat, 3 just show up) and experience (1 one to three years,
    /// 2 three or more). Beginners don't use it (`beginner`).
    static func order(goal: Int, experience: Int) -> [String] {
        let muscle = goal == 1
        switch (muscle, min(2, max(1, experience))) {
        case (true, _): return ["meso", "ppl", "powerUL", "dbPPL", "dbUL", "dbFull"]
        case (false, 2): return ["waves", "volumeTM", "weeklyVI", "powerUL", "tiered", "dbUL", "dbPPL", "dbFull"]
        default: return ["waves", "powerUL", "tiered", "weeklyVI", "dbUL", "dbFull", "dbPPL"]
        }
    }

    /// A beginner's program (`beginner`). Anyone else: the first program in
    /// the order that fits the kit and the days; else the first that fits
    /// the kit with fewer days than you said; else (two days) the first
    /// that runs three.
    static func pick(goal: Int, experience: Int, days: Int, fits: (TrainingProgram) -> Bool) -> TrainingProgram {
        let all = TrainingProgram.all
        func program(_ id: String) -> TrainingProgram? { all.first { $0.id == id } }
        let fallback = program("dbFull") ?? all[0]
        if experience <= 0 {
            let barbell = program("novice").map(fits) ?? false
            return program(beginner(goal: goal, days: days, barbell: barbell)) ?? fallback
        }
        let ranked = order(goal: goal, experience: experience).compactMap(program).filter(fits)
        return ranked.first { $0.days.contains(days) }
            ?? ranked.first { $0.days.upperBound <= days }
            ?? ranked.first { $0.days.lowerBound <= max(3, days) }
            ?? fallback
    }

    /// From the answers saved on this phone and the kit you set. With no
    /// answer to "How long have you been lifting?", a beginner.
    static var forYou: TrainingProgram {
        let d = UserDefaults.standard
        let experience = d.object(forKey: "experience") == nil ? 0 : d.integer(forKey: "experience")
        let days = d.object(forKey: "daysPerWeek") == nil ? 4 : d.integer(forKey: "daysPerWeek")
        return pick(goal: d.integer(forKey: "goal"), experience: experience, days: days, fits: { KitFit.fits($0) })
    }
}
