#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// A saved set with its record flag.
private func set(_ lift: String, _ date: Date, _ position: Int, _ weight: Int, _ reps: Int,
                 record: Bool = false, right: Int? = nil) -> LoggedSet {
    LoggedSet(lift: lift, date: date, position: position, weight: weight, reps: reps,
              repsRight: right, rpe: nil, record: record)
}

/// The Plate Wall's records, from saved sets only. Pure: nothing is read
/// from or saved to the phone, except where a test checks the wall agrees
/// with LiftHistory's own best (in a suite of its own).
@MainActor
@Suite("Plate Wall", .serialized)
struct PlateWallTests {
    @Test func noHistoryHangsNoPlates() {
        #expect(PlateWall.plates(from: [], lift: PlateWall.resolve).isEmpty)
        #expect(PlateWall.racks([]).isEmpty)
    }

    /// A lift's first workout is its baseline: nothing in it is a record,
    /// however heavy, the same as in the logger.
    @Test func aFirstWorkoutHasNoRecords() {
        let sets = [set("Bench Press", TestDay.one, 0, 135, 5), set("Bench Press", TestDay.one, 1, 185, 5)]
        let flagged = PlateWall.flagged(sets, lift: PlateWall.resolve)
        #expect(flagged.count == 2)
        #expect(flagged.allSatisfy { !$0.record })
        #expect(PlateWall.plates(from: flagged, lift: PlateWall.resolve).isEmpty)
    }

    /// The replayed rule: against the best from earlier workouts, raised
    /// by each set ticked before it that day.
    @Test func recordsFollowTheLoggersRule() {
        let sets = [
            set("Bench Press", TestDay.one, 0, 225, 5),
            set("Bench Press", TestDay.one, 1, 225, 5),
            set("Bench Press", TestDay.two, 0, 230, 5),   // heavier: record
            set("Bench Press", TestDay.two, 1, 230, 5),   // same again: not
            set("Bench Press", TestDay.two, 2, 230, 6),   // more reps at 230: record
            set("Bench Press", TestDay.three, 0, 225, 5), // lighter: not
        ]
        let flagged = PlateWall.flagged(sets, lift: PlateWall.resolve)
        let flags = flagged.map(\.record)
        #expect(flags == [false, false, true, false, true, false])
    }

    /// One plate per lift per workout: the top record set, the same one
    /// the Done screen names, against the best from before that workout.
    @Test func onePlatePerWorkoutWithWhatItBeat() throws {
        let sets = PlateWall.flagged([
            set("Bench Press", TestDay.one, 0, 225, 5),
            set("Bench Press", TestDay.two, 0, 230, 5),
            set("Bench Press", TestDay.two, 1, 235, 3),
        ], lift: PlateWall.resolve)
        let plates = PlateWall.plates(from: sets, lift: PlateWall.resolve)
        #expect(plates.count == 1)
        let plate = try #require(plates.first)
        #expect(plate.lift == "Bench Press")
        #expect(plate.date == TestDay.two)
        #expect(plate.weight == 235)
        #expect(plate.reps == 3)
        #expect(plate.setText == "235 × 3")
        #expect(plate.fullText == "235 lb × 3")
        #expect(plate.kindTitle == RecordWording.Kind.heaviest.title)
        #expect(plate.gain == "+10")
        #expect(plate.before == "225 × 5")
        #expect(plate.previousBest.weight == 225)
        #expect(plate.previousDate == TestDay.one)
    }

    /// The best a plate beat is the best LiftHistory itself works out from
    /// the earlier workouts: the one the logger seeded the session with.
    @Test func whatAPlateBeatIsLiftHistorysOwnBest() throws {
        try withLiftHistory { _ in
            let day1 = [set("Bench Press", TestDay.one, 0, 225, 5), set("Bench Press", TestDay.one, 1, 215, 8)]
            LiftHistory.add(day1)
            let seed = LiftHistory.seed(LiftHistory.apply(newBench()))

            let day2 = PlateWall.flagged(day1 + [set("Bench Press", TestDay.two, 0, 230, 4)], lift: PlateWall.resolve)
            let plate = try #require(PlateWall.plates(from: day2, lift: PlateWall.resolve).first)
            #expect(plate.previousBest.weight == seed.weight)
            #expect(plate.previousBest.reps == seed.reps)
            #expect(plate.previousBest.e1rm == seed.e1rm)
            // And the saved set agrees with the logger's check against it.
            let lift = LiftHistory.apply(newBench())
            #expect(LiftHistory.beats(entry(230, 4), lift: lift, best: seed))
        }
    }

    /// The wall shows what the app celebrated and saved: a set saved
    /// without the record flag hangs no plate, even if it looks heavier.
    @Test func theSavedFlagIsTheRecord() {
        let sets = [
            set("Bench Press", TestDay.one, 0, 225, 5),
            set("Bench Press", TestDay.two, 0, 240, 5, record: false),
            set("Bench Press", TestDay.three, 0, 245, 5, record: true),
        ]
        let plates = PlateWall.plates(from: sets, lift: PlateWall.resolve)
        #expect(plates.map(\.weight) == [245])
        // What it beat folds in every earlier set, flagged or not.
        #expect(plates.first?.previousBest.weight == 240)
    }

    @Test func volumeSetsNeverCountRecords() {
        #expect(PlateWall.resolve("Bench Press, volume")?.keepsRecords == false)
        #expect(PlateWall.resolve("Bench Press")?.keepsRecords == true)
        let sets = PlateWall.flagged([
            set("Bench Press, volume", TestDay.one, 0, 185, 8),
            set("Bench Press, volume", TestDay.two, 0, 195, 8),
        ], lift: PlateWall.resolve)
        #expect(sets.allSatisfy { !$0.record })
        #expect(PlateWall.plates(from: sets, lift: PlateWall.resolve).isEmpty)
    }

    @Test func bodyweightCountsReps() throws {
        let sets = PlateWall.flagged([
            set("Pull-Up", TestDay.one, 0, 0, 8),
            set("Pull-Up", TestDay.two, 0, 0, 10),
        ], lift: PlateWall.resolve)
        let plate = try #require(PlateWall.plates(from: sets, lift: PlateWall.resolve).first)
        #expect(plate.setText == "10 reps")
        #expect(plate.gain == "+2")
        #expect(plate.kindTitle == RecordWording.Kind.mostReps.title)
    }

    @Test func aDumbbellPairIsPerHand() throws {
        let sets = PlateWall.flagged([
            set("DB Bench Press", TestDay.one, 0, 65, 10),
            set("DB Bench Press", TestDay.two, 0, 70, 9),
        ], lift: PlateWall.resolve)
        let plate = try #require(PlateWall.plates(from: sets, lift: PlateWall.resolve).first)
        #expect(plate.setText == "70 × 9")
        #expect(plate.fullText == "70 lb each hand × 9")
    }

    @Test func aLiftTheLibraryDoesntKnowUsesTheLoadRule() throws {
        let sets = PlateWall.flagged([
            set("Garage Sled Push", TestDay.one, 0, 200, 3),
            set("Garage Sled Push", TestDay.two, 0, 220, 3),
        ], lift: PlateWall.resolve)
        let plate = try #require(PlateWall.plates(from: sets, lift: PlateWall.resolve).first)
        #expect(plate.weight == 220)
        #expect(plate.gain == "+20")
    }

    /// Bars by lift, the bar with the newest plate first; plates newest first.
    @Test func racksAreByLiftNewestFirst() {
        let sets = PlateWall.flagged([
            set("Bench Press", TestDay.one, 0, 200, 5),
            set("Back Squat", TestDay.one, 1, 250, 5),
            set("Bench Press", TestDay.two, 0, 205, 5),
            set("Back Squat", TestDay.two, 1, 255, 5),
            set("Bench Press", TestDay.three, 0, 210, 5),
        ], lift: PlateWall.resolve)
        let plates = PlateWall.plates(from: sets, lift: PlateWall.resolve)
        #expect(plates.count == 3)
        #expect(plates.first?.date == TestDay.three)

        let racks = PlateWall.racks(plates)
        #expect(racks.map(\.lift) == ["Bench Press", "Back Squat"])
        #expect(racks.first?.plates.map(\.weight) == [210, 205])
        #expect(racks.last?.plates.map(\.weight) == [255])
        // Every plate has its own id, so the wall can page through them.
        #expect(Set(plates.map(\.id)).count == plates.count)
    }

    /// The screenshot walk's demo history follows the same rule and hangs
    /// plates on more than one bar.
    @Test func theDemoHistoryIsFlaggedByTheRule() {
        let dates = (0..<12).map { TestDay.one.addingTimeInterval(Double($0) * 86_400 * 2) }
        let sets = PlateWall.demo(dates: dates)
        // Every demo day (Leg, Pull, Push, Upper) holds 13 working sets.
        #expect(sets.count == 12 * 13)
        #expect(Set(sets.map(\.date)) == Set(dates))
        // The bench's drop set rides apart, once per Push Day, never a record.
        let drops = DemoLog.build(dates: dates).drops
        #expect(drops.count == 3)
        #expect(drops.allSatisfy { $0.dropOf != nil && !$0.record })
        // The newest workout is Push Day, with its record in the log.
        let newest = DemoLog.build(dates: dates).logs.last
        #expect(newest?.name == "Push Day")
        #expect(newest?.records.contains("Seated OHP") == true)
        #expect(sets.map(\.record) == PlateWall.flagged(sets, lift: PlateWall.resolve).map(\.record))
        let racks = PlateWall.racks(PlateWall.plates(from: sets, lift: PlateWall.resolve))
        #expect(racks.count >= 2)
    }
}
#endif
