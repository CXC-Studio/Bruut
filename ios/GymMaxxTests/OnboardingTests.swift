#if DEBUG
import Foundation
import SwiftUI
import Testing
@testable import GymMaxx

/// Onboarding's rules: the program its answers pick (ProgramChoice), the
/// payoff's week from today, and the icons' path data read whole.
@MainActor
@Suite("Onboarding")
struct OnboardingTests {
    private let anyKit: (TrainingProgram) -> Bool = { _ in true }
    private let dumbbellsOnly: (TrainingProgram) -> Bool = { $0.needs == .dumbbells }

    private static func letters(_ week: [(String, Character?)]) -> String {
        String(week.map { $0.1 ?? "-" })
    }

    // MARK: The program it picks

    @Test func strongerFourDaysIsTheWaves() {
        let p = ProgramChoice.pick(goal: 0, experience: 1, days: 4, fits: anyKit)
        #expect(p.id == "waves")
    }

    @Test func experienceChangesThePick() {
        let beginner = ProgramChoice.pick(goal: 0, experience: 0, days: 3, fits: anyKit)
        let veteran = ProgramChoice.pick(goal: 0, experience: 2, days: 4, fits: anyKit)
        #expect(beginner.id == "novice")
        #expect(veteran.id == "waves")
    }

    @Test func muscleBeginnersFourDaysGetPowerUpperLower() {
        let p = ProgramChoice.pick(goal: 1, experience: 0, days: 4, fits: anyKit)
        #expect(p.id == "powerUL")
    }

    @Test func dumbbellsOnlyFourDaysIsDumbbellUpperLower() {
        let p = ProgramChoice.pick(goal: 0, experience: 1, days: 4, fits: dumbbellsOnly)
        #expect(p.id == "dbUL")
    }

    @Test func thePickAlwaysFitsTheKit() {
        for goal in 0...3 {
            for experience in 0...2 {
                for days in 2...6 {
                    let p = ProgramChoice.pick(goal: goal, experience: experience, days: days, fits: dumbbellsOnly)
                    #expect(p.needs == .dumbbells)
                }
            }
        }
    }

    // MARK: The payoff's week

    @Test func theWeekStartsTodayOnTheFirstTrainingDay() {
        let week = OnboardingPayoff.week("S-B-DP-", startsTomorrow: false)
        let letters = Self.letters(week)
        #expect(letters == "S-B-DP-")
    }

    @Test func aLateStartBeginsTomorrow() {
        let week = OnboardingPayoff.week("UL-UL--", startsTomorrow: true)
        let letters = Self.letters(week)
        #expect(letters == "-UL-UL-")
    }

    @Test func aPatternWithARestFirstStillStartsOnATrainingDay() {
        let week = OnboardingPayoff.week("-A-B-C-", startsTomorrow: false)
        let first = week.first?.1
        #expect(first == "A")
    }

    @Test func theStartButtonNamesTheDay() {
        #expect(OnboardingPayoff.startTitle(nil) == "Start workout")
    }

    // MARK: Path data

    @Test func svgPathsReadWhole() {
        let square = SVGPath.parse("M2 2L22 2L22 22L2 22Z").boundingRect
        #expect(square == CGRect(x: 2, y: 2, width: 20, height: 20))
        let circle = SVGPath.parse(ObIconSet.circle(12, 12, 9.6)).boundingRect
        #expect(abs(circle.width - 19.2) < 0.05)
        #expect(abs(circle.midX - 12) < 0.05)
    }

    @Test func everyIconHasInk() {
        for icon in ObIcon.allCases {
            let box = ObIconSet.box(icon)
            #expect(box.width >= 24)
        }
    }

    @Test func theMarkIsAsWideAsItsBounds() {
        let mark = LoadedMarkShape().path(in: CGRect(x: 0, y: 0, width: 180, height: 110)).boundingRect
        #expect(abs(mark.width - 180) < 1)
    }
}
#endif
