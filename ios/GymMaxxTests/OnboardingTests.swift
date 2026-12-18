#if DEBUG
import Foundation
import HealthKit
import SwiftUI
import Testing
@testable import GymMaxx

/// Onboarding's rules: the program its answers pick (ProgramChoice), what
/// R1's strip shows after each answer, the Days step's sentence, the Apple
/// Steps disclosure against the request, the payoff's card against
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
        #expect(p?.id == "waves")
    }

    @Test func experienceChangesThePick() {
        let beginner = ProgramChoice.pick(goal: 0, experience: 0, days: 3, fits: anyKit)
        let veteran = ProgramChoice.pick(goal: 0, experience: 2, days: 4, fits: anyKit)
        #expect(beginner?.id == "novice")
        #expect(veteran?.id == "waves")
    }

    /// Changed on purpose (Phase 0): this used to expect Power Upper Lower,
    /// an intermediate program. A beginner wanting muscle at four days gets
    /// Dumbbell Upper Lower, one of the three beginner programs.
    @Test func muscleBeginnersFourDaysGetDumbbellUpperLower() {
        let p = ProgramChoice.pick(goal: 1, experience: 0, days: 4, fits: anyKit)
        #expect(p?.id == "dbUL")
    }

    @Test func dumbbellsOnlyFourDaysIsDumbbellUpperLower() {
        let p = ProgramChoice.pick(goal: 0, experience: 1, days: 4, fits: dumbbellsOnly)
        #expect(p?.id == "dbUL")
    }

    /// A beginner only ever gets Novice 5×5, Dumbbell Full Body or Dumbbell
    /// Upper Lower: never an intermediate program, never one that needs
    /// more than four days, whatever the goal, days or kit.
    @Test func beginnersOnlyGetTheBeginnerPrograms() {
        for goal in 0...3 {
            for days in 2...6 {
                for fits in [anyKit, dumbbellsOnly] {
                    let p = ProgramChoice.pick(goal: goal, experience: 0, days: days, fits: fits)
                    guard let p else {
                        #expect(days > 4)
                        continue
                    }
                    #expect(days <= 4)
                    #expect(ProgramChoice.beginnerPrograms.contains(p.id), "\(goal) \(days): \(p.name)")
                    #expect(p.level == "Beginner" || p.id == "dbUL", "\(p.name) is \(p.level)")
                    #expect(p.days.lowerBound <= 4, "\(p.name)")
                    #expect(fits(p), "\(p.name)")
                }
            }
        }
    }

    @Test func aBeginnerWithABarbellWhoWantsStrengthGetsNovice() {
        #expect(ProgramChoice.pick(goal: 0, experience: 0, days: 3, fits: anyKit)?.id == "novice")
        #expect(ProgramChoice.pick(goal: 0, experience: 0, days: 5, fits: anyKit) == nil)
        // Any other goal: Full Body at two or three days (build 22; was Dumbbell Full Body).
        #expect(ProgramChoice.pick(goal: 2, experience: 0, days: 3, fits: anyKit)?.id == "fullBody")
        #expect(ProgramChoice.pick(goal: 3, experience: 0, days: 6, fits: anyKit) == nil)
        #expect(ProgramChoice.pick(goal: 0, experience: 0, days: 2, fits: dumbbellsOnly)?.id == "dbFull")
    }

    /// Build 20. Fat loss and "just show up" used to share the strength
    /// list: three years' training, five days and "just show up" gave
    /// High-Volume TM. They get balanced plans by days, never a
    /// training-max or record program. And a barbell kit at six days gets
    /// the barbell push, pull, legs, which the strength lists left out.
    @Test func fatLossAndShowingUpGetBalancedPlans() {
        // Build 22: High-Volume TM, Volume and Intensity Week and Tiered LP are retired.
        let maxPrograms: Set<String> = ["waves"]
        for goal in 2...3 {
            for experience in 1...2 {
                for days in 2...6 {
                    let p = ProgramChoice.pick(goal: goal, experience: experience, days: days, fits: anyKit)
                    #expect(p != nil, "\(goal) \(experience) \(days)")
                    if let p { #expect(!maxPrograms.contains(p.id), "\(goal) \(experience) \(days): \(p.name)") }
                }
                #expect(ProgramChoice.pick(goal: goal, experience: experience, days: 3, fits: anyKit)?.id == "fullBody")
                #expect(ProgramChoice.pick(goal: goal, experience: experience, days: 4, fits: anyKit)?.id == "powerUL")
                #expect(ProgramChoice.pick(goal: goal, experience: experience, days: 5, fits: anyKit)?.id == "meso")
                #expect(ProgramChoice.pick(goal: goal, experience: experience, days: 4, fits: dumbbellsOnly)?.id == "dbUL")
            }
        }
        for goal in [0, 2, 3] {
            for experience in 1...2 {
                #expect(ProgramChoice.pick(goal: goal, experience: experience, days: 6, fits: anyKit)?.id == "ppl")
                #expect(ProgramChoice.pick(goal: goal, experience: experience, days: 6, fits: dumbbellsOnly)?.id == "dbPPL")
            }
        }
        // Strength: the retired programs' picks (build 22). High-Volume TM's
        // becomes Hypertrophy Block; Volume and Intensity Week's and Tiered
        // LP's become Barbell Foundations.
        #expect(ProgramChoice.pick(goal: 0, experience: 2, days: 5, fits: anyKit)?.id == "meso")
        #expect(ProgramChoice.pick(goal: 0, experience: 2, days: 3, fits: anyKit)?.id == "novice")
        #expect(ProgramChoice.pick(goal: 0, experience: 1, days: 3, fits: anyKit)?.id == "novice")
    }

    /// Two-day schedules now rotate through full-body workouts.
    @Test func aTwoDayWeekGetsATwoDaySchedule() {
        for goal in 0...3 {
            for experience in 0...2 {
                for fits in [anyKit, dumbbellsOnly] {
                    let p = ProgramChoice.pick(goal: goal, experience: experience, days: 2, fits: fits)
                    #expect(p?.days.contains(2) == true)
                    #expect(p?.calendar(perWeek: 2).filter { $0 != "-" }.count == 2)
                }
            }
        }
    }

    /// A recommendation is always an exact match.
    @Test func noProgramNeedsMoreDaysThanYouSaid() {
        for goal in 0...3 {
            for experience in 0...2 {
                for days in 2...6 {
                    for fits in [anyKit, dumbbellsOnly] {
                        let p = ProgramChoice.pick(goal: goal, experience: experience, days: days, fits: fits)
                        if let p {
                            #expect(p.days.contains(days))
                            #expect(p.calendar(perWeek: days).filter { $0 != "-" }.count == days)
                        } else {
                            #expect(days >= 5)
                        }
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
        if let p = ProgramChoice.forYou { #expect(ProgramChoice.beginnerPrograms.contains(p.id)) }
    }

    @Test func thePickAlwaysFitsTheKit() {
        for goal in 0...3 {
            for experience in 0...2 {
                for days in 2...6 {
                    let p = ProgramChoice.pick(goal: goal, experience: experience, days: days, fits: dumbbellsOnly)
                    if let p {
                        #expect(p.needs == .dumbbells)
                    } else {
                        #expect(days == 5 || (experience == 0 && days == 6))
                    }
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

    @Test func setupDoesNotAskForHealthOrPromiseReadiness() {
        let s = Self.strip(OnboardingStrip.Answers(name: "Sam", goal: 0))
        let spoken = HomeCardStrip.spoken(s.card, greeting: s.greeting)
        #expect(!spoken.contains("Readiness"))
    }

    @Test func thePayoffNeedsNoHealthConnection() throws {
        // Build 29 (owner): an optional Apple Health step before the payoff,
        // six bars. It reads only, and Not now goes on without it.
        #expect(OnboardingFlow.Step.allCases == [.name, .goal, .experience, .days, .kit, .health, .payoff])
        #expect(ObBars.steps == 6)
        #expect(HealthAsk.save.isEmpty)
        #expect(HealthStepsAsk.rows.map(\.ask) == HealthAsk.read)
        let p = try #require(TrainingProgram.all.first { $0.id == "waves" })
        let day = try #require(OnboardingPayoff.firstDay(p))
        let card = OnboardingPayoff.dayOneCard(p, day: day, now: Self.monday)
        let s = Self.strip(OnboardingStrip.Answers(name: "Sam", goal: 0, experience: 1, days: 4, dayOne: card))
        let spoken = HomeCardStrip.spoken(s.card, greeting: s.greeting)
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
                    #expect(line.barbellRuns == (barbell == nil ? 0 : days))
                    #expect(line.dumbbellRuns == (dumbbells == nil ? 0 : days))
                    for p in [barbell, dumbbells].compactMap({ $0 }) {
                        #expect(line.minutes.contains(p.minutes))
                        #expect(p.days.contains(days))
                    }
                    let text = line.text.lowercased()
                    #expect(text.hasPrefix(OnboardingWords.number(days).lowercased()))
                    if barbell == nil || dumbbells == nil { #expect(text.contains("own plan")) }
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

    @Test func twoDaysOffersTwoDays() {
        let line = OnboardingWords.daysLine(goal: 0, experience: 1, days: 2)
        #expect(line.barbellRuns == 2)
        #expect(line.dumbbellRuns == 2)
        #expect(line.text == "Two days, 45 to 55 minutes each.")
    }

    // MARK: The Apple Health step

    @Test func theHealthListCoversEverythingTheRequestAsks() {
        let rows = StepPermissionCopy.healthRows
        let listed = rows.flatMap(\.asks)
        #expect(Set(listed) == Set(HealthAsk.read + HealthAsk.save))
        // Each kind on one row only.
        #expect(listed.count == Set(listed).count)
    }

    @Test func theHealthListMarksWhatIsSaved() {
        let saved = Set(StepPermissionCopy.healthRows.filter(\.saves).flatMap(\.asks))
        #expect(saved == Set(HealthAsk.save))
        #expect(HealthAsk.save.isEmpty)
        #expect(Set(HealthAsk.read) == [.steps, .distance, .flights])
    }

    @Test func theRequestOmitsUnusedActiveEnergy() {
        let kinds = Set(HealthAsk.read.map { $0.objectType.identifier })
        #expect(kinds.count == 3)
        #expect(!kinds.contains("HKQuantityTypeIdentifierActiveEnergyBurned"))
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
