import Foundation

/// The Health pages' heroes and no-data blocks in words (DESIGN.md, "The
/// Health pages"). Pure and nonisolated, so the tests read the same lines
/// the pages draw.
nonisolated enum HealthPageWords {
    /// A no-data block: caps, the title on two lines, one grey line.
    nonisolated struct Quiet: Equatable, Sendable {
        let caps: String
        let title: String
        let why: String
    }

    static let stepsQuiet = Quiet(caps: "Today · steps", title: "Step history",
                                  why: "Choose whether Bruut can read steps, walking and running distance, and flights climbed from Apple Health. Your iPhone counts steps, no watch needed.")

    /// Body with no weigh-ins: the goal stays in the caps when there is one.
    static func bodyQuiet(goal: String?) -> Quiet {
        Quiet(caps: goal.map { "Body · goal \($0)" } ?? "Body · no weigh-ins",
              title: "Weight\nhistory",
              why: "Recording weight is optional. You can also use measurements you choose to share from Apple Health.")
    }

    static let supplementsQuiet = Quiet(caps: "Supplements · none yet", title: "Add what\nyou take.",
                                        why: "Your check marks are a personal record. This log does not recommend products, amounts or timing.")

    /// The Steps card with no count for today: nothing while Apple Health is
    /// still being read, today alone when other days came back, and that none
    /// did (it was refused, or never counted) when there is nothing at all.
    static func stepsMissing(loaded: Bool, any: Bool) -> String {
        guard loaded else { return "" }
        return any ? "No reading today" : "No steps came back"
    }

    // MARK: Heroes

    /// Steps' sentence: "2,588 to go.", "Goal met." (green) and "1,206
    /// past.", "Step goal paused." on a paused day. `lead` is the green part.
    static func stepsLine(count: Int, goal: Int, locale: Locale = .current) -> (lead: String?, rest: String) {
        let n: (Int) -> String = { $0.formatted(.number.grouping(.automatic).locale(locale)) }
        guard goal > 0 else { return (nil, "Step goal paused.") }
        if count >= goal {
            return count == goal ? ("Goal met.", "") : ("Goal met.", " \(n(count - goal)) past.")
        }
        return (nil, "\(n(goal - count)) to go.")
    }

    /// Supplements' hero, "3 of 5", and whether it's green (all taken).
    static func supplementsHeadline(taken: Int, total: Int) -> (text: String, done: Bool) {
        ("\(taken) of \(total)", total > 0 && taken >= total)
    }

    /// The journal reports check marks without generating a dosing or timing cue.
    static var supplementStatus: String { "Personal log" }

    /// Do not infer a weekly trajectory from intermittent weigh-ins.
    static let bodyLine = "A smoothed estimate from recorded weights."
}
