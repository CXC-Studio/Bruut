import Foundation

/// The program picked from onboarding's answers: the goal and how long
/// you've lifted set the order to look in, then the first that fits your
/// kit and your days a week. Onboarding's payoff and Programs' "Picked for
/// you" both show it.
enum ProgramChoice {
    /// Program ids in the order to try, by goal (0 stronger, 1 muscle,
    /// 2 lose fat, 3 just show up) and experience (0 under a year,
    /// 1 one to three years, 2 three or more).
    static func order(goal: Int, experience: Int) -> [String] {
        let muscle = goal == 1
        switch (muscle, min(2, max(0, experience))) {
        case (true, 0): return ["ppl", "powerUL", "meso", "dbUL", "dbFull", "dbPPL"]
        case (true, _): return ["meso", "ppl", "powerUL", "dbPPL", "dbUL", "dbFull"]
        case (false, 0): return ["novice", "tiered", "powerUL", "waves", "dbFull", "dbUL", "dbPPL"]
        case (false, 2): return ["waves", "volumeTM", "weeklyVI", "powerUL", "tiered", "dbUL", "dbPPL", "dbFull"]
        default: return ["waves", "powerUL", "tiered", "weeklyVI", "dbUL", "dbFull", "dbPPL"]
        }
    }

    /// The first program in the order that fits the kit and the days, then
    /// the first that fits the kit, then the first for the days.
    static func pick(goal: Int, experience: Int, days: Int, fits: (TrainingProgram) -> Bool) -> TrainingProgram {
        let ranked = order(goal: goal, experience: experience).compactMap { id in TrainingProgram.all.first { $0.id == id } }
            + TrainingProgram.all
        return ranked.first { fits($0) && $0.days.contains(days) }
            ?? ranked.first { fits($0) }
            ?? ranked.first { $0.days.contains(days) } ?? TrainingProgram.all[0]
    }

    /// From the answers saved on this phone and the kit you set.
    static var forYou: TrainingProgram {
        let d = UserDefaults.standard
        let experience = d.object(forKey: "experience") == nil ? 1 : d.integer(forKey: "experience")
        let days = d.object(forKey: "daysPerWeek") == nil ? 4 : d.integer(forKey: "daysPerWeek")
        return pick(goal: d.integer(forKey: "goal"), experience: experience, days: days, fits: { KitFit.fits($0) })
    }
}
