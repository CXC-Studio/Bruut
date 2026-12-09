#if DEBUG
import Foundation
import HealthKit
import SwiftUI
import Testing
@testable import GymMaxx

/// Onboarding's rules: the program its answers pick (ProgramChoice), what
/// R1's strip shows after each answer, the Days step's sentence, the Apple
/// Health step's list against the request, the payoff's card against
/// Home's day-one card, and the icons' path data read whole.
@MainActor
@Suite("Onboarding")
struct OnboardingTests {
    private let anyKit: (TrainingProgram) -> Bool = { _ in true }
    private let dumbbellsOnly: (TrainingProgram) -> Bool = { $0.needs == .dumbbells }

    /// Monday 7 December 2026, 7:41 AM: the mockups' moment.
    private static var monday: Date {
        var c = DateComponents()
        c.year = 2026
        c.month = 12
        c.day = 7
        c.hour = 7
        c.minute = 41
        return Calendar.current.date(from: c) ?? .now
    }

    private static func strip(_ a: OnboardingStrip.Answers) -> OnboardingStrip {
        OnboardingStrip.make(a, now: monday, today: 0)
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

    /// Changed on purpose (Phase 0): this used to expect Power Upper Lower,
    /// an intermediate program. A beginner wanting muscle at four days gets
    /// Dumbbell Upper Lower, one of the three beginner programs.
    @Test func muscleBeginnersFourDaysGetDumbbellUpperLower() {
        let p = ProgramChoice.pick(goal: 1, experience: 0, days: 4, fits: anyKit)
        #expect(p.id == "dbUL")
    }

    @Test func dumbbellsOnlyFourDaysIsDumbbellUpperLower() {
        let p = ProgramChoice.pick(goal: 0, experience: 1, days: 4, fits: dumbbellsOnly)
        #expect(p.id == "dbUL")
    }

    /// A beginner only ever gets Novice 5×5, Dumbbell Full Body or Dumbbell
    /// Upper Lower: never an intermediate program, never one that needs
    /// more than four days, whatever the goal, days or kit.
    @Test func beginnersOnlyGetTheBeginnerPrograms() {
        for goal in 0...3 {
            for days in 2...6 {
                for fits in [anyKit, dumbbellsOnly] {
                    let p = ProgramChoice.pick(goal: goal, experience: 0, days: days, fits: fits)
                    #expect(ProgramChoice.beginnerPrograms.contains(p.id), "\(goal) \(days): \(p.name)")
                    #expect(p.level == "Beginner" || p.id == "dbUL", "\(p.name) is \(p.level)")
                    #expect(p.days.lowerBound <= 4, "\(p.name)")
                    #expect(fits(p), "\(p.name)")
                }
            }
        }
    }

    @Test func aBeginnerWithABarbellWhoWantsStrengthGetsNovice() {
        #expect(ProgramChoice.pick(goal: 0, experience: 0, days: 3, fits: anyKit).id == "novice")
        #expect(ProgramChoice.pick(goal: 0, experience: 0, days: 5, fits: anyKit).id == "novice")
        // Any other goal: the dumbbell plans, by days.
        #expect(ProgramChoice.pick(goal: 2, experience: 0, days: 3, fits: anyKit).id == "dbFull")
        #expect(ProgramChoice.pick(goal: 3, experience: 0, days: 6, fits: anyKit).id == "dbUL")
        #expect(ProgramChoice.pick(goal: 0, experience: 0, days: 2, fits: dumbbellsOnly).id == "dbFull")
    }

    /// Nobody who trains two days a week is given a four- or six-day
    /// program: the closest runs three.
    @Test func aTwoDayWeekNeverGetsAFourOrSixDayProgram() {
        for goal in 0...3 {
            for experience in 0...2 {
                for fits in [anyKit, dumbbellsOnly] {
                    let p = ProgramChoice.pick(goal: goal, experience: experience, days: 2, fits: fits)
                    #expect(p.days.lowerBound <= 3, "\(goal) \(experience): \(p.name)")
                }
            }
        }
    }

    /// No program needs more days a week than you said (two days: three).
    @Test func noProgramNeedsMoreDaysThanYouSaid() {
        for goal in 0...3 {
            for experience in 0...2 {
                for days in 2...6 {
                    for fits in [anyKit, dumbbellsOnly] {
                        let p = ProgramChoice.pick(goal: goal, experience: experience, days: days, fits: fits)
                        #expect(p.days.lowerBound <= max(3, days), "\(goal) \(experience) \(days): \(p.name)")
                    }
                }
            }
        }
    }

    /// Never answered "How long have you been lifting?": a beginner.
    @Test func experienceDefaultsToABeginner() {
        let d = UserDefaults.standard
        let before = d.object(forKey: "experience")
        d.removeObject(forKey: "experience")
        defer { if let before { d.set(before, forKey: "experience") } }
        let days = d.object(forKey: "daysPerWeek") == nil ? 4 : d.integer(forKey: "daysPerWeek")
        let beginner = ProgramChoice.pick(goal: d.integer(forKey: "goal"), experience: 0, days: days, fits: { KitFit.fits($0) })
        #expect(ProgramChoice.forYou == beginner)
        #expect(ProgramChoice.beginnerPrograms.contains(ProgramChoice.forYou.id))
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

    // MARK: The strip after each answer

    @Test func theNameTypesIntoTheGreeting() {
        let s = Self.strip(OnboardingStrip.Answers(name: "Sam"))
        #expect(s.greeting == "Good morning, Sam")
        #expect(s.card.title.isEmpty)
        #expect(s.card.rows.isEmpty)
        #expect(s.card.lit.isEmpty)
        #expect(s.card.week.target == 0)
    }

    @Test func aSkippedNameIsAGreetingWithNoName() {
        let skipped = Self.strip(OnboardingStrip.Answers(name: ""))
        let spaces = Self.strip(OnboardingStrip.Answers(name: "   "))
        #expect(skipped.greeting == "Good morning")
        #expect(spaces.greeting == "Good morning")
    }

    @Test func theStripSaysDayOneFromTheStart() {
        let s = Self.strip(OnboardingStrip.Answers(name: "Sam"))
        #expect(s.card.eyebrow == "Day one")
        #expect(s.readinessSlot == false)
    }

    @Test func goalLightsTheFigureAndJoinsTheStats() {
        let s = Self.strip(OnboardingStrip.Answers(name: "Sam", goal: 0))
        let values = s.card.rows.map(\.value)
        #expect(values == ["Stronger"])
        #expect(s.card.lit == OnboardingWords.goalMuscles(0))
        #expect(s.card.lit.isEmpty == false)
    }

    @Test func experienceAddsTheYears() {
        let s = Self.strip(OnboardingStrip.Answers(name: "Sam", goal: 0, experience: 1))
        let words = s.card.rows.map(\.spoken)
        #expect(words == ["Stronger", "1–3 years"])
    }

    @Test func daysLightTheWeekAndTheCount() {
        let plan = Array("S-B-DP-")
        let s = Self.strip(OnboardingStrip.Answers(name: "Sam", goal: 0, experience: 1, days: 4, plan: plan))
        let planned = s.card.week.days.filter { $0.kind == .planned }.map(\.index)
        #expect(s.card.week.count == "0 of 4")
        #expect(planned == [0, 2, 4, 5])
        #expect(s.card.rows.last?.spoken == "4 days")
        #expect(s.card.week.days.first?.isToday == true)
    }

    @Test func aPlanBeforeDaysLightsNothing() {
        let s = Self.strip(OnboardingStrip.Answers(name: "Sam", goal: 0, experience: 1, plan: Array("S-B-DP-")))
        let planned = s.card.week.days.filter { $0.kind == .planned }
        #expect(planned.isEmpty)
        #expect(s.card.week.target == 0)
    }

    @Test func kitResolvesTheStripToTheRealDayOneCard() throws {
        let p = try #require(TrainingProgram.all.first { $0.id == "waves" })
        let day = try #require(OnboardingPayoff.firstDay(p))
        let card = OnboardingPayoff.dayOneCard(p, day: day, now: Self.monday)
        let s = Self.strip(OnboardingStrip.Answers(name: "Sam", goal: 0, experience: 1, days: 4, plan: Array(p.week), dayOne: card))
        #expect(s.card == card)
        #expect(s.card.title == "First workout")
    }

    @Test func appleHealthsStepShowsTheReadinessSlot() {
        let s = Self.strip(OnboardingStrip.Answers(name: "Sam", goal: 0, onHealth: true))
        let spoken = HomeCardStrip.spoken(s.card, greeting: s.greeting, readinessSlot: s.readinessSlot)
        #expect(s.readinessSlot)
        #expect(spoken.contains("Readiness"))
    }

    @Test func declinedHealthLeavesNoReadinessOnTheCard() throws {
        // Not now goes on to the payoff: off Health's step there is no
        // slot, and the day-one card says only "Day one".
        let p = try #require(TrainingProgram.all.first { $0.id == "waves" })
        let day = try #require(OnboardingPayoff.firstDay(p))
        let card = OnboardingPayoff.dayOneCard(p, day: day, now: Self.monday)
        let s = Self.strip(OnboardingStrip.Answers(name: "Sam", goal: 0, experience: 1, days: 4, dayOne: card, onHealth: false))
        let spoken = HomeCardStrip.spoken(s.card, greeting: s.greeting, readinessSlot: s.readinessSlot)
        #expect(s.readinessSlot == false)
        #expect(card.eyebrow == "Day one")
        #expect(spoken.contains("Readiness") == false)
    }

    @Test func theStripShortensExercisesToLifts() {
        #expect(HomeCardStrip.shortWord("exercises") == "lifts")
        #expect(HomeCardStrip.shortWord("exercise") == "lift")
        #expect(HomeCardStrip.shortWord("min") == "min")
    }

    // MARK: The Days step's sentence

    @Test func theDaysSentenceIsTrueForThePickedProgram() {
        for goal in 0...3 {
            for experience in 0...2 {
                for days in 2...6 {
                    let line = OnboardingWords.daysLine(goal: goal, experience: experience, days: days)
                    let barbell = ProgramChoice.pick(goal: goal, experience: experience, days: days, fits: anyKit)
                    let dumbbells = ProgramChoice.pick(goal: goal, experience: experience, days: days, fits: dumbbellsOnly)
                    let barbellRuns = OnboardingWords.runs(barbell, days: days)
                    let dumbbellRuns = OnboardingWords.runs(dumbbells, days: days)
                    #expect(line.barbellRuns == barbellRuns, "\(goal) \(experience) \(days)")
                    #expect(line.dumbbellRuns == dumbbellRuns, "\(goal) \(experience) \(days)")
                    #expect(line.minutes.contains(barbell.minutes), "\(goal) \(experience) \(days)")
                    #expect(line.minutes.contains(dumbbells.minutes), "\(goal) \(experience) \(days)")
                    let text = line.text.lowercased()
                    let said = OnboardingWords.number(days).lowercased()
                    let a = OnboardingWords.number(barbellRuns).lowercased()
                    let b = OnboardingWords.number(dumbbellRuns).lowercased()
                    #expect(text.hasPrefix(said), "\(line.text)")
                    #expect(text.contains(a), "\(line.text)")
                    #expect(text.contains(b), "\(line.text)")
                }
            }
        }
    }

    @Test func theDaysSentenceNamesNoSplit() {
        let splits = ["upper", "lower", "push", "pull", "legs", "full body"]
        for goal in 0...3 {
            for experience in 0...2 {
                for days in 2...6 {
                    let text = OnboardingWords.daysLine(goal: goal, experience: experience, days: days).text.lowercased()
                    let named = splits.filter { text.contains($0) }
                    #expect(named.isEmpty, "\(text)")
                }
            }
        }
    }

    @Test func fourDaysStrongerIsAboutAnHour() {
        let line = OnboardingWords.daysLine(goal: 0, experience: 1, days: 4)
        #expect(line.text == "Four days, about an hour each.")
    }

    /// Changed on purpose (Phase 0): this used to expect four, because a
    /// two-day lifter was given the four-day waves. No program runs two
    /// days; the closest now runs three (Tiered LP with a barbell,
    /// Dumbbell Full Body with dumbbells only).
    @Test func twoDaysSaysWhatTheClosestPlanRuns() {
        let line = OnboardingWords.daysLine(goal: 0, experience: 1, days: 2)
        #expect(line.barbellRuns == 3)
        #expect(line.dumbbellRuns == 3)
        #expect(line.text == "Two days: the closest plan runs three, about an hour each.")
    }

    // MARK: The Apple Health step

    @Test func theHealthListCoversEverythingTheRequestAsks() {
        let rows = OnboardingWords.healthRows
        let listed = rows.flatMap(\.asks)
        #expect(Set(listed) == Set(HealthAsk.read))
        // Each kind on one row only.
        #expect(listed.count == Set(listed).count)
    }

    @Test func theHealthListMarksWhatIsSaved() {
        let saved = Set(OnboardingWords.healthRows.filter(\.saves).flatMap(\.asks))
        #expect(saved == Set(HealthAsk.save))
        #expect(Set(HealthAsk.save).isSubset(of: Set(HealthAsk.read)))
    }

    @Test func theRequestReadsElevenKinds() {
        let kinds = Set(HealthAsk.read.map { $0.objectType.identifier })
        #expect(kinds.count == 11)
    }

    // MARK: The payoff's card is Home's day-one card

    @Test func thePayoffCardIsHomesDayOneCard() throws {
        let p = try #require(TrainingProgram.all.first { $0.id == "waves" })
        let day = try #require(OnboardingPayoff.firstDay(p))
        let now = Self.monday
        let homeWeek = HomeWeek.make(trained: [], plan: Array(p.week), today: HomeWeek.dayIndex(now, calendar: TrainingLog.calendar),
                                     target: HomeView.weekTarget(now: now))
        let home = HomeCardContent.dayOne(day, minutes: TrainPace.freshEstimate(day), week: homeWeek)
        let payoff = OnboardingPayoff.dayOneCard(p, day: day, now: now)
        #expect(payoff == home)
        #expect(payoff.eyebrow == "Day one")
        #expect(payoff.title == "First workout")
        #expect(payoff.heroID == "todayHero")
    }

    @Test func thePayoffCardsRowsAreHomesPlanRows() throws {
        let p = try #require(TrainingProgram.all.first { $0.id == "dbUL" })
        let day = try #require(OnboardingPayoff.firstDay(p))
        let card = OnboardingPayoff.dayOneCard(p, day: day, now: Self.monday)
        let rows = HomeCardContent.planRows(day, minutes: TrainPace.freshEstimate(day))
        #expect(card.rows == rows)
        #expect(card.rows.last?.lift == true)
    }

    @Test func thePayoffWeekIsHomesWeekMondayFirst() throws {
        let p = try #require(TrainingProgram.all.first { $0.id == "waves" })
        let week = OnboardingPayoff.firstWeek(p, now: Self.monday)
        let planned = week.days.filter { $0.kind == .planned }.map(\.index)
        #expect(planned == [0, 2, 4, 5])
        #expect(week.done == 0)
        #expect(week.days.first?.isToday == true)
    }

    @Test func dayOneIsHomesStateAfterOnboarding() {
        let today = HomeDay.resolve(firstDone: false, active: false, trainedToday: false, recordToday: false,
                                    lapsed: false, restRecommended: false, deload: false)
        #expect(today == .dayOne)
        #expect(HomeSlot.pick(today) == .startWithPrograms)
    }

    @Test func theHandOffSplashBringsTheCardInWithoutMovingIt() {
        // The payoff showed the card in Home's frame; after it the Stamp's
        // card fades up in place. A cold launch's Stamp still raises it.
        let handoff = SplashScript.look(.card, t: 0.8, fading: false, landing: .stamp, handoff: true)
        let launch = SplashScript.look(.card, t: 0.8, fading: false, landing: .stamp)
        #expect(handoff.lift == 0)
        #expect(handoff.opacity > 0)
        #expect(launch.lift > 0)
    }

    @Test func theDayIndexIsMondayFirst() {
        let index = HomeWeek.dayIndex(Self.monday, calendar: TrainingLog.calendar)
        #expect(index == 0)
    }

    // MARK: Words

    @Test func theStartButtonNamesTheDay() {
        #expect(OnboardingPayoff.startTitle(nil) == "Start workout")
    }

    @Test func theProgramLineSaysTheDaysItRuns() throws {
        let p = try #require(TrainingProgram.all.first { $0.id == "meso" })
        let line = OnboardingPayoff.line(p, goal: 1, days: 4)
        #expect(line.hasSuffix("4 days a week."))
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
