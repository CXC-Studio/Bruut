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

    static let sleepQuiet = Quiet(caps: "Sleep · tonight", title: "Aim for\n8 hours.",
                                  why: "Your nights show here once a watch, or Sleep in the Health app, shares them with Apple Health.")

    static let stepsQuiet = Quiet(caps: "Today · steps", title: "Your phone\ncounts them.",
                                  why: "Bruut reads steps from Apple Health. Your iPhone counts them on its own, no watch needed.")

    /// Body with no weigh-ins: the goal stays in the caps when there is one.
    static func bodyQuiet(goal: String?) -> Quiet {
        Quiet(caps: goal.map { "Body · goal \($0)" } ?? "Body · no weigh-ins",
              title: "Step on\nthe scale.",
              why: "Your trend starts with the second weigh-in. Weights already in Apple Health come in on their own.")
    }

    static let labsQuiet = Quiet(caps: "Labs · none yet", title: "Add your\nfirst panel.",
                                 why: "A photo of the report or its PDF. Bruut reads it on this phone and you check each value.")

    /// Labs' one line about results, on the page and on a marker: Bruut
    /// shows the values, units and the report's own range, and never says
    /// what a result means, why it moved or how to prepare for a test.
    static let labsNote = "Results outside your report's range are for your doctor."

    static let supplementsQuiet = Quiet(caps: "Supplements · none yet", title: "Add what\nyou take.",
                                        why: "Each one gets a check for today and Bruut's read of the research. Nothing is ever sold here.")

    // MARK: Heroes

    /// Steps' sentence: "2,588 to go.", "Goal met." (green) and "1,206
    /// past.", "Goal paused." when sick mode is on. `lead` is the green part.
    static func stepsLine(count: Int, goal: Int, locale: Locale = .current) -> (lead: String?, rest: String) {
        let n: (Int) -> String = { $0.formatted(.number.grouping(.automatic).locale(locale)) }
        guard goal > 0 else { return (nil, "Goal paused. Sick mode is on.") }
        if count >= goal {
            return count == goal ? ("Goal met.", "") : ("Goal met.", " \(n(count - goal)) past.")
        }
        return (nil, "\(n(goal - count)) to go.")
    }

    /// Labs' headline: "2 high.", "1 low.", "3 out." and its tone; "All
    /// clear." green when every marker is in range.
    static func labsHeadline(high: Int, low: Int) -> (text: String, warning: Bool) {
        switch (high > 0, low > 0) {
        case (true, false): return ("\(high) high.", true)
        case (false, true): return ("\(low) low.", true)
        case (true, true): return ("\(high + low) out.", true)
        case (false, false): return ("All clear.", false)
        }
    }

    /// Labs' sentence: the markers out of range by name, "CK and creatinine.";
    /// "Every marker in range." when none are.
    static func labsSentence(_ names: [String]) -> String {
        guard !names.isEmpty else { return "Every marker in range." }
        let list = ReadinessWhy.list(names.map(inSentence))
        return list.prefix(1).uppercased() + list.dropFirst() + "."
    }

    /// A marker's name inside a sentence: "Creatinine" is "creatinine",
    /// "Vitamin D" is "vitamin D"; "CK", "LDL" and "HbA1c" keep their case.
    static func inSentence(_ name: String) -> String {
        let first = name.split(separator: " ").first.map(String.init) ?? name
        let capitals = first.filter(\.isUppercase).count
        guard capitals == 1, first.first?.isUppercase == true, !first.contains(where: \.isNumber) else { return name }
        return name.prefix(1).lowercased() + name.dropFirst()
    }

    /// Supplements' hero, "3 of 5", and whether it's green (all taken).
    static func supplementsHeadline(taken: Int, total: Int) -> (text: String, done: Bool) {
        ("\(taken) of \(total)", total > 0 && taken >= total)
    }

    /// When a slot says it in a sentence: " before Pull", " this morning",
    /// " tonight", " today".
    static func when(_ slot: SupplementSlot, workout: String?) -> String {
        switch slot {
        case .morning: " this morning"
        case .training: " before \(workout ?? "training")"
        case .night: " tonight"
        case .anytime: " today"
        }
    }

    /// Supplements' sentence, the next one to take: "Caffeine before Pull."
    static func supplementNext(_ name: String, slot: SupplementSlot, workout: String?) -> String {
        name.prefix(1).uppercased() + name.dropFirst() + when(slot, workout: workout) + "."
    }

    /// The grey line under it: what comes after the next one and what's
    /// done. "Then magnesium tonight. Creatine, vitamin D3 and omega-3 are
    /// done for today."; nil when there's nothing to say.
    static func supplementsAfter(_ left: [(name: String, slot: SupplementSlot)], done: [String], workout: String? = nil) -> String? {
        var parts: [String] = []
        if !left.isEmpty {
            parts.append("Then " + ReadinessWhy.list(left.map { $0.name + when($0.slot, workout: workout) }) + ".")
        }
        if !done.isEmpty {
            let list = ReadinessWhy.list(done)
            parts.append(list.prefix(1).uppercased() + list.dropFirst() + (done.count == 1 ? " is" : " are") + " done for today.")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }

    /// Body's sentence: "Down 0.6 lb a week." (`lead` green only toward the
    /// goal), "Steady.", or "Your trend needs a week." before a rate.
    static func bodyLine(rate: Double?, unit: String, towardGoal: Bool) -> (lead: String, rest: String, green: Bool) {
        guard let rate else { return ("", "Your trend needs a week.", false) }
        if abs(rate) < 0.05 { return ("Steady.", "", false) }
        let amount = (abs(rate) * 10).rounded() / 10
        let number = amount.formatted(.number.precision(.fractionLength(1)))
        return ("\(rate < 0 ? "Down" : "Up") \(number) \(unit)", " a week.", towardGoal)
    }
}
