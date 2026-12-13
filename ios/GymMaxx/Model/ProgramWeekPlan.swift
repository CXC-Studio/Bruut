import Foundation

/// A snapshot of the next scheduled workouts, using today's equipment and
/// current progression. No hypothetical successes or automatic volume goals.
struct ProgramWeekPlan {
    struct Exposure {
        let muscle: Muscle
        var direct = 0
        var secondary = 0
    }

    private(set) var days: [(name: String, sets: Int)] = []
    private(set) var total = 0
    private var counts: [Muscle: Exposure] = [:]
    var exposures: [Exposure] { Muscle.allCases.compactMap { counts[$0] } }

    private mutating func add(_ name: String, sets: Int) {
        total += sets
        guard let roles = MuscleTargets.of(lift: name) else { return }
        for muscle in Set(roles.primary) {
            counts[muscle, default: Exposure(muscle: muscle)].direct += sets
        }
        for muscle in Set(roles.secondary).subtracting(roles.primary) {
            counts[muscle, default: Exposure(muscle: muscle)].secondary += sets
        }
    }

    /// Apply a one-day adjustment only to today's actual session.
    init(program: TrainingProgram, run: ProgramProgress, inputs: ProgramEngine.Inputs) {
        guard run.program == program.id else { return }
        var cursor = run
        var kit = inputs
        let frequency = min(program.days.upperBound, max(program.days.lowerBound, run.perWeek))
        guard run.done >= 0, run.done <= Int.max - frequency else { return }
        for i in 0..<frequency {
            let start = total
            if program.kind == .waves {
                let place = TodayWorkout.wavesAhead(week: ProgramState.week, day: ProgramState.day, by: i)
                let lift = MainLift.allCases[place.day]
                let volume = ProgramMath.bigVolume(tm: lift.trainingMax, readiness: kit.readiness,
                                                   bar: Loading.barPounds, comeback: kit.comeback, plates: Loading.plates)
                let n = ProgramMath.waveWeek(place.week).count + volume.sets
                add(lift.exercise, sets: n)
                days.append(("\(lift.rawValue) day", n))
            } else if let plan = ProgramCatalog.plan(program.id),
                      let day = ProgramEngine.day(plan, run: cursor, inputs: kit) {
                for item in day.items { add(item.lift.name, sets: item.sets.count) }
                days.append((day.name, total - start))
            }
            cursor.done += 1
            kit.readiness = .green
            kit.comeback = 0
        }
    }
}
