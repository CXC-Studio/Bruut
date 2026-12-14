import Foundation

/// Use the same Monday, distinct days and streak rules as Progress.
extension TrainingCalendar {
    struct ProfileWeek: Identifiable {
        let start: Date
        let dates: [Date]
        let sessions: Int
        var id: Date { start }
    }

    var profileWeeks: [ProfileWeek] {
        let first = weeks.min() ?? week
        return weekStarts(4).filter { $0 >= first }.map { start in
            let dates = (0..<7).map { add(.day, $0, to: start) }
            return ProfileWeek(start: start, dates: dates, sessions: dates.filter { days.contains($0) }.count)
        }
    }
}

/// These explanations can be read in any order. Only explicit “Got it”
/// actions change the count. A local bit per stable lesson ID, erased with Settings.
enum ProfileLessons {
    static let key = "profileLessonsReadV1"
    struct Lesson: Identifiable {
        let id: Int
        let title: String
        let explanation: String

        func read(in mask: Int) -> Bool { mask & (1 << id) != 0 }
    }

    static let all: [Lesson] = [
        .init(id: 0, title: "Why the start is light", explanation: "Pick a weight you can control from the first rep to the last. The first few sessions give you time to learn the movement."),
        .init(id: 1, title: "Warm up first", explanation: "Try an easy set before the first working set. Use it to check your setup, balance and range of motion."),
        .init(id: 2, title: "How many more could you do?", explanation: "After a set, think about how many more good reps you could do. An effort rating of 8 out of 10 usually means about two more reps."),
        .init(id: 3, title: "Why it’s heavier", explanation: "Your program may add weight once you finish all the planned reps. Check the jump against the weights available to you."),
        .init(id: 4, title: "What estimated max means", explanation: "A set’s weight and reps give a rough estimate of what you could lift once. More reps make that estimate less certain."),
        .init(id: 5, title: "Missed a rep", explanation: "Enter the reps you actually finished. A shorter set still belongs in your log and can help explain why a weight repeats."),
        .init(id: 6, title: "Your first record", explanation: "Your first session gives you a starting point. Compare later sets of the same lift by both the weight and the reps."),
        .init(id: 7, title: "Why rest matters", explanation: "A break between hard sets helps you repeat the movement with control. Use the timer as a guide and take longer if you need it."),
        .init(id: 8, title: "A lighter week", explanation: "Some programs include an easier week. You can keep practising the same lifts with less work."),
        .init(id: 9, title: "More warm-up sets", explanation: "For heavier lifts, build up in smaller steps. Keep those sets short so you have energy for the working sets."),
        .init(id: 10, title: "When a lift stops going up", explanation: "Look at several sessions together. More reps at the same weight can be progress, even if the weight hasn’t changed."),
        .init(id: 11, title: "A missed week", explanation: "Resume with a manageable session. There’s no need to fit two weeks of work into one."),
        .init(id: 12, title: "Training with control", explanation: "End a set when the reps stop looking like the first ones. Good reps count more than extra ones."),
        .init(id: 13, title: "Your strength goal", explanation: "The goal in Your max is an optional reference. Setting it leaves your workout weights unchanged.")
    ]
}
