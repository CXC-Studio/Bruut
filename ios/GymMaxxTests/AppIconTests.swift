#if DEBUG
import Foundation
import Testing
import UIKit
@testable import GymMaxx

private func workout(_ records: [String] = [], on date: Date = TestDay.one) -> WorkoutLog {
    WorkoutLog(date: date, volume: 10_000, records: records)
}

/// The earned app icons: the unlock rules (pure), the counts they read, and
/// that the built app actually carries every alternate icon and preview.
@MainActor
@Suite("App icons")
struct AppIconTests {
    // MARK: Rules

    @Test func mainAndBlackoutAreAlwaysAvailable() {
        let none = IconProgress(workouts: 0, records: 0)
        #expect(AppIconChoice.bruut.unlock.isMet(by: none))
        #expect(AppIconChoice.blackout.unlock.isMet(by: none))
        #expect(AppIconChoice.bruut.unlock.status(none) == nil)
    }

    @Test func goldUnlocksAtTenRecords() {
        let rule = AppIconChoice.gold.unlock
        #expect(!rule.isMet(by: IconProgress(workouts: 500, records: 9)))
        #expect(rule.isMet(by: IconProgress(workouts: 1, records: 10)))
        #expect(rule.status(IconProgress(workouts: 3, records: 4)) == "4 of 10 so far")
        #expect(rule.status(IconProgress(workouts: 3, records: 12)) == nil)
    }

    @Test func ironAndChalkUnlockOnWorkouts() {
        #expect(!AppIconChoice.iron.unlock.isMet(by: IconProgress(workouts: 49, records: 99)))
        #expect(AppIconChoice.iron.unlock.isMet(by: IconProgress(workouts: 50, records: 0)))
        #expect(!AppIconChoice.chalk.unlock.isMet(by: IconProgress(workouts: 99, records: 0)))
        #expect(AppIconChoice.chalk.unlock.isMet(by: IconProgress(workouts: 100, records: 0)))
    }

    @Test func fractionIsClamped() {
        let rule = IconUnlock.workouts(50)
        #expect(rule.fraction(IconProgress(workouts: 0, records: 0)) == 0)
        #expect(rule.fraction(IconProgress(workouts: 25, records: 0)) == 0.5)
        #expect(rule.fraction(IconProgress(workouts: 80, records: 0)) == 1)
        #expect(IconUnlock.always.fraction(IconProgress(workouts: 0, records: 0)) == 1)
        #expect(IconUnlock.records(0).isMet(by: IconProgress(workouts: 0, records: 0)))
    }

    @Test func howToReadsPlainly() {
        #expect(IconUnlock.records(10).howTo == "Set 10 records")
        #expect(IconUnlock.records(1).howTo == "Set your first record")
        #expect(IconUnlock.workouts(50).howTo == "Finish 50 workouts")
    }

    // MARK: Words (the picker's carousel)

    @Test func everyIconHasOneDryLine() {
        for c in AppIconChoice.allCases {
            let line = c.line
            #expect(!line.isEmpty)
            #expect(line.count <= 48, "\(c.title)'s line is too long for one line")
            #expect(!line.contains("!"), "\(c.title)'s line shouts")
            #expect(!line.contains("\n"))
        }
        let lines = AppIconChoice.allCases.map(\.line)
        #expect(Set(lines).count == lines.count)
        #expect(AppIconChoice.iron.line == "Bare metal, nothing polished.")
    }

    @Test func earnedReadsPlainly() {
        #expect(IconUnlock.always.earned == "Yours from day one")
        #expect(IconUnlock.records(10).earned == "Earned with 10 records")
        #expect(IconUnlock.workouts(50).earned == "Earned with 50 workouts")
        #expect(IconUnlock.workouts(1).earned == "Earned with your first workout")
    }

    // MARK: Counts

    @Test func progressCountsWorkoutsAndEveryRecord() {
        let p = IconProgress(logs: [workout(["Bench", "Squat"], on: TestDay.one), workout(on: TestDay.two),
                                     workout(["Deadlift"], on: TestDay.three)])
        #expect(p.workouts == 3)
        #expect(p.records == 3)
        #expect(IconProgress(logs: []) == IconProgress(workouts: 0, records: 0))
    }

    @Test func progressReadsTheSavedLog() {
        withTrainingLog { _ in
            TrainingLog.save([workout(["Bench"], on: TestDay.one), workout(["Squat", "Row"], on: TestDay.two)])
            let p = IconProgress(logs: TrainingLog.logs)
            #expect(p.workouts == TrainingLog.sessionCount)
            #expect(p.records == 3)
        }
    }

    // MARK: Names

    @Test func iconNamesAreUniqueAndRoundTrip() {
        let names = AppIconChoice.allCases.compactMap(\.iconName)
        #expect(Set(names).count == names.count)
        #expect(AppIconChoice.bruut.iconName == nil)
        for c in AppIconChoice.allCases {
            #expect(AppIconChoice.from(iconName: c.iconName) == c)
        }
        #expect(AppIconChoice.from(iconName: "Nope") == .bruut)
    }

    /// The asset catalog's alternate icons reach the app's Info.plist only
    /// when project.yml lists them; a missing one would make iOS refuse it.
    @Test func builtAppListsEveryAlternateIcon() {
        let info = Bundle.main.infoDictionary ?? [:]
        let icons = (info["CFBundleIcons"] ?? info["CFBundleIcons~ipad"]) as? [String: Any]
        let alternates = icons?["CFBundleAlternateIcons"] as? [String: Any] ?? [:]
        for name in AppIconChoice.allCases.compactMap(\.iconName) {
            #expect(alternates[name] != nil, "\(name) is missing from CFBundleAlternateIcons")
        }
    }

    @Test func everyPreviewImageShips() {
        for c in AppIconChoice.allCases {
            #expect(UIImage(named: c.preview) != nil, "\(c.preview) is missing")
        }
    }
}
#endif
