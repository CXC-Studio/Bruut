import Observation
import UIKit

/// How an app icon is earned. Icons are only ever earned by training,
/// never sold.
nonisolated enum IconUnlock: Hashable, Sendable {
    /// Yours from the first launch.
    case always
    /// After this many records, counted the way Profile counts them.
    case records(Int)
    /// After this many finished workouts.
    case workouts(Int)
    /// After this many weeks running on the weekly workout target, counted
    /// the way the "Weeks on target" badges count them (a snowflake keeps
    /// the run going).
    case weekRun(Int)
    /// Every muscle group on the map trained inside one 7-day window,
    /// credited the way the map credits it.
    case everyMuscle
    /// Any lift badge at the top rung of its ladder. Step awards don't count.
    case topRung

    /// The muscle groups `everyMuscle` needs: all of them, 18.
    static var muscleCount: Int { Muscle.allCases.count }

    /// The count the rule needs, nil for `always`.
    var goal: Int? {
        switch self {
        case .always: nil
        case .records(let n), .workouts(let n), .weekRun(let n): n
        case .everyMuscle: Self.muscleCount
        case .topRung: 1
        }
    }

    /// Where you are on this rule's count right now: the current run of
    /// weeks, the muscles trained in the last 7 days, the top rungs earned.
    func have(_ p: IconProgress) -> Int {
        switch self {
        case .always: 0
        case .records: p.records
        case .workouts: p.workouts
        case .weekRun: p.weekStreak
        case .everyMuscle: p.musclesNow
        case .topRung: p.topRungs
        }
    }

    /// Earned for good once reached: a run that later breaks, or a week
    /// that rolls out of the map's window, doesn't take the icon back.
    func isMet(by p: IconProgress) -> Bool {
        guard let goal else { return true }
        switch self {
        case .weekRun: return max(p.bestWeekRun, p.weekStreak) >= goal
        case .everyMuscle: return max(p.bestMuscleWeek, p.musclesNow) >= goal
        default: return have(p) >= goal
        }
    }

    /// 0...1 toward the goal; 1 for `always` and once earned. Top rung
    /// follows the locked top rung closest to earned.
    func fraction(_ p: IconProgress) -> Double {
        guard let goal, goal > 0 else { return 1 }
        if isMet(by: p) { return 1 }
        if case .topRung = self { return min(1, max(0, p.closestTop?.progress ?? 0)) }
        return min(1, max(0, Double(have(p)) / Double(goal)))
    }

    /// The number in the progress ring while locked; nil shows the ring alone.
    func ringValue(_ p: IconProgress) -> String? {
        switch self {
        case .always, .topRung: nil
        default: "\(min(have(p), goal ?? 0))"
        }
    }

    /// How to earn it, in a few words.
    var howTo: String {
        switch self {
        case .always: "Yours from day one"
        case .records(let n): n == 1 ? "Set your first record" : "Set \(n) records"
        case .workouts(let n): n == 1 ? "Finish your first workout" : "Finish \(n) workouts"
        case .weekRun(let n): n == 1 ? "Hit your weekly target" : "Hit \(n) weeks running"
        case .everyMuscle: "Every muscle in a week"
        case .topRung: "Top rung of a badge"
        }
    }

    /// Once it's yours: "Yours from day one", "Earned with 50 workouts".
    var earned: String {
        switch self {
        case .always: "Yours from day one"
        case .records(let n): n == 1 ? "Earned with your first record" : "Earned with \(n) records"
        case .workouts(let n): n == 1 ? "Earned with your first workout" : "Earned with \(n) workouts"
        case .weekRun(let n): n == 1 ? "Earned with a week on target" : "Earned with \(n) weeks running"
        case .everyMuscle: "Earned with all \(Self.muscleCount) muscles in a week"
        case .topRung: "Earned at the top of a badge ladder"
        }
    }

    /// "4 of 10 so far" while locked; nil once earned or for `always`.
    func status(_ p: IconProgress) -> String? {
        guard let goal, !isMet(by: p) else { return nil }
        switch self {
        case .weekRun:
            return "\(min(have(p), goal)) of \(goal) weeks so far"
        case .everyMuscle:
            return "\(min(have(p), goal)) of \(goal) in the last 7 days"
        case .topRung:
            guard let top = p.closestTop else { return "No badge at its top rung yet" }
            return top.toGo.isEmpty ? "Closest: \(top.name)" : "Closest: \(top.name). \(top.toGo)"
        default:
            return "\(min(have(p), goal)) of \(goal) so far"
        }
    }
}

/// Lifetime totals the unlock rules read, from the training log.
nonisolated struct IconProgress: Hashable, Sendable {
    /// The locked top rung closest to earned, for the Platinum board.
    nonisolated struct TopRung: Hashable, Sendable {
        /// The badge's name: "Four plates".
        var name: String
        /// 0 to 1 toward it.
        var progress: Double
        /// What's left, in the badge's own words: "Deadlift 375 now. 30 lb to go."
        var toGo: String
    }

    var workouts: Int
    var records: Int
    /// Weeks running on the weekly target now: Profile's week streak.
    var weekStreak: Int
    /// The longest run of weeks on target ever reached.
    var bestWeekRun: Int
    /// Muscle groups the map shows as trained in the last 7 days.
    var musclesNow: Int
    /// The most muscle groups the map's 7-day window has ever held at once.
    var bestMuscleWeek: Int
    /// Lift badges earned at the top rung of their ladder.
    var topRungs: Int
    var closestTop: TopRung?

    init(workouts: Int, records: Int, weekStreak: Int = 0, bestWeekRun: Int = 0, musclesNow: Int = 0,
         bestMuscleWeek: Int = 0, topRungs: Int = 0, closestTop: TopRung? = nil) {
        self.workouts = workouts
        self.records = records
        self.weekStreak = weekStreak
        self.bestWeekRun = bestWeekRun
        self.musclesNow = musclesNow
        self.bestMuscleWeek = bestMuscleWeek
        self.topRungs = topRungs
        self.closestTop = closestTop
    }

    /// The same counts Profile shows: one workout per log, and every record
    /// a workout set.
    init(logs: [WorkoutLog]) {
        self.init(workouts: logs.count, records: logs.reduce(0) { $0 + $1.records.count })
    }
}

@MainActor
extension IconProgress {
    /// Every count, from the app's own sources: the log's counts, the
    /// weeks on target as the badges read them (`weeks`, oldest first, and
    /// Profile's `streak`), the map's crediting of `sets`, and the lift
    /// badges' top rungs.
    init(logs: [WorkoutLog], weeks: [TrainingWeek], streak: Int, sets: [LoggedSet], badges: [LiftBadge],
         now: Date = .now) {
        self.init(logs: logs)
        weekStreak = streak
        bestWeekRun = LiftBadgeRules.longestRun(weeks)
        musclesNow = MuscleActivity.trained(sets, now: now).count
        bestMuscleWeek = MuscleActivity.mostTrainedInAWeek(sets)
        let tops = badges.filter { $0.rung == $0.rungs }
        topRungs = tops.filter { !$0.locked }.count
        closestTop = tops.filter { $0.locked && $0.progress > 0 }
            .max { $0.progress < $1.progress }
            .map { TopRung(name: $0.name, progress: $0.progress, toGo: $0.toGo) }
    }

    /// Today's counts on this phone.
    static func fromPhone(now: Date = .now) -> IconProgress {
        let summary = TrainingLog.summary(now: now, weeksBack: 600)
        return IconProgress(logs: TrainingLog.logs, weeks: summary.weeks, streak: summary.streak,
                            sets: MuscleActivity.loggedSets(session: nil, now: now), badges: LiftBadge.all, now: now)
    }
}

/// Bruut's app icons: the main one and the alternates you earn. The names
/// must match the app icon sets in Resources/AppIcons.xcassets and
/// ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES in project.yml. The art is
/// the confirmed set exported in design/bruut-ahead/icon-export. Cases run
/// in picker order, easiest first. Raw values are kept as they are: iOS
/// remembers the icon by `iconName`, and a name that's gone reads as the
/// main icon (`from(iconName:)`).
nonisolated enum AppIconChoice: String, CaseIterable, Identifiable, Hashable, Sendable {
    case bruut, blackout, inverse, gold, iron, emerald, chalk, halftone, platinum

    var id: String { rawValue }

    /// The alternate icon's name for `setAlternateIconName`; nil is the main icon.
    var iconName: String? {
        switch self {
        case .bruut: nil
        case .blackout: "AppIconBlackout"
        case .inverse: "AppIconInverse"
        case .gold: "AppIconGold"
        case .iron: "AppIconIron"
        case .emerald: "AppIconEmerald"
        case .chalk: "AppIconChalk"
        case .halftone: "AppIconHalftone"
        case .platinum: "AppIconPlatinum"
        }
    }

    /// A 60 pt image of the icon (app icon sets can't be loaded as images).
    var preview: String {
        switch self {
        case .bruut: "IconPreview"
        case .blackout: "IconPreviewBlackout"
        case .inverse: "IconPreviewInverse"
        case .gold: "IconPreviewGold"
        case .iron: "IconPreviewIron"
        case .emerald: "IconPreviewEmerald"
        case .chalk: "IconPreviewChalk"
        case .halftone: "IconPreviewHalftone"
        case .platinum: "IconPreviewPlatinum"
        }
    }

    var title: String {
        switch self {
        case .bruut: "Bruut"
        case .blackout: "Blackout"
        case .inverse: "Inverse"
        case .gold: "Gold"
        case .iron: "Iron"
        case .emerald: "Emerald"
        case .chalk: "Chalk"
        case .halftone: "Halftone"
        case .platinum: "Platinum"
        }
    }

    /// One line of character under the name, in Bruut's dry voice.
    var line: String {
        switch self {
        case .bruut: "Red on black. The house colours."
        case .blackout: "Grey on black. Says nothing, lifts anyway."
        case .inverse: "Black on red. Same mark, louder."
        case .gold: "Gold is for records. You know the rule."
        case .iron: "Bare metal, nothing polished."
        case .emerald: "Green means done. Twelve weeks of it."
        case .chalk: "Black on chalk. A hundred sessions of dust."
        case .halftone: "Every muscle, one dot at a time."
        case .platinum: "The top rung. Not silver. Look again."
        }
    }

    var unlock: IconUnlock {
        switch self {
        case .bruut, .blackout: .always
        case .inverse: .workouts(10)
        case .gold: .records(10)
        case .iron: .workouts(50)
        case .emerald: .weekRun(12)
        case .chalk: .workouts(100)
        case .halftone: .everyMuscle
        case .platinum: .topRung
        }
    }

    /// The choice for the icon iOS has set; an unknown name reads as the main icon.
    static func from(iconName: String?) -> AppIconChoice {
        allCases.first { $0.iconName == iconName } ?? .bruut
    }
}

/// The icon in use, and switching it. iOS shows its own alert when an app
/// changes its icon; that's expected.
@MainActor
@Observable
final class AppIconStore {
    static let shared = AppIconStore()

    private(set) var current: AppIconChoice

    init() {
        current = AppIconChoice.from(iconName: UIApplication.shared.alternateIconName)
    }

    var supported: Bool { UIApplication.shared.supportsAlternateIcons }

    /// Today's counts from the training log, the map and the badges.
    var progress: IconProgress { IconProgress.fromPhone() }

    /// Switches to `choice` if it's earned. False when iOS refused.
    @discardableResult
    func choose(_ choice: AppIconChoice) async -> Bool {
        guard choice != current else { return true }
        guard choice.unlock.isMet(by: progress), supported else { return false }
        do {
            try await UIApplication.shared.setAlternateIconName(choice.iconName)
            current = choice
            return true
        } catch {
            // Re-read in case iOS changed it anyway.
            current = AppIconChoice.from(iconName: UIApplication.shared.alternateIconName)
            return false
        }
    }
}
