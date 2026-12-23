#if DEBUG
import Foundation
import Testing
import UIKit
@testable import GymMaxx

/// The Stories share cards: what they're built from (only the real
/// workout, no body weight in the volume), which cards a workout gets, the
/// 3D equipment's load, Instagram's pasteboard item and URL, and the size
/// the cards render at.
@MainActor
@Suite("Stories share cards", .serialized)
struct StoryShareTests {
    @Test func sharedRoutineLinksRoundTripOrStayUnavailable() throws {
        let item = SharedRoutine.Item(id: "bench", name: "Bench Press", sets: 3, reps: 10, rest: 120, weight: 185)
        var plan = SharedRoutine(name: "Day A", from: "Sam", items: [item])
        let url = try #require(plan.url)
        #expect(SharedRoutine(url: url) == plan)
        plan.items[0].sets = Int.max
        #expect(plan.url == nil)
        plan.items = Array(repeating: item, count: 41)
        #expect(plan.url == nil)
    }

    @Test func sharedStyleCarriesOnlyTheScheme() throws {
        let selected = RepStyle(kind: .together, low: 8, high: 12, step: 2, revision: UUID(), paused: true, previousReps: 8)
        let row = SharedRoutine.Item(id: "slot-0", name: "Bench Press", sets: 3, reps: 10, rest: 120,
                                     weight: nil, repStyle: selected.shared)
        var plan = SharedRoutine(name: "Upper", from: "Sam", items: [row])
        let url = try #require(plan.url)
        #expect(SharedRoutine(url: url)?.items.first?.repStyle?.rungs == [8, 10, 12])
        plan.items[0].repStyle = selected
        #expect(plan.url == nil)
        plan.items[0].repStyle = selected.shared
        plan.items[0].reps = 20
        #expect(plan.url == nil)
        plan.items = [row, row]
        #expect(plan.url == nil)
    }

    private var bench: Lift { Mock.lifts[0] }      // Barbell
    private var incline: Lift { Mock.lifts[1] }    // Dumbbell pair
    private var fly: Lift { Mock.lifts[2] }        // Cable

    private func story(records: [StoryWorkout.Record] = [], muscles: [Muscle: Double] = [:],
                       volume: Int = 12_450, feature: StoryWorkout.Feature? = nil) -> StoryWorkout {
        StoryWorkout(name: "Push Day", date: TestDay.one, duration: 3_120, volume: volume, sets: 9,
                     lifts: [
                        .init(name: "Bench Press", detail: "4 × 6 · 230 lb", sets: 4, record: !records.isEmpty),
                        .init(name: "Incline DB Press", detail: "3 × 10 · 75 lb each hand", sets: 3, record: false),
                        .init(name: "Cable Fly", detail: "2 × 12 · 35 lb", sets: 2, record: false),
                     ],
                     records: records, muscles: muscles, feature: feature)
    }

    // MARK: Canvas

    @Test func cardsAreStorySizedWithInstagramsBandsLeftClear() {
        #expect(StoryCanvas.pixels == CGSize(width: 1080, height: 1920))
        #expect(StoryCanvas.contentTop >= StoryCanvas.size.height * 0.14)
        #expect(StoryCanvas.contentBottom <= StoryCanvas.size.height * 0.80)
    }

    @Test func cardsRenderAt1080By1920AndTheStickerAt1080Wide() throws {
        let s = story(records: [.init(lift: "Bench Press", set: "230 lb × 6", was: "was 225 × 6")],
                      muscles: [.chest: 10, .triceps: 5],
                      feature: .init(gear: .barbell(perSide: [45, 45, 2.5], bar: 45), lift: "Bench Press", set: "230 lb × 6"))
        for style in s.styles where style.isOpaque {
            let r = try #require(StoryRender.make(style, workout: s, showsWeights: true))
            #expect(r.image.size.width * r.image.scale == 1080)
            #expect(r.image.size.height * r.image.scale == 1920)
            #expect(!r.file.png.isEmpty)
        }
        let sticker = try #require(StoryRender.make(.sticker, workout: s, showsWeights: true))
        #expect(sticker.image.size.width * sticker.image.scale == 1080)
        #expect(sticker.image.size.height < StoryCanvas.size.height)
    }

    // MARK: Which cards

    @Test func theRecordCardIsOfferedOnlyWithARealRecord() {
        #expect(!story().styles.contains(.record))
        let withRecord = story(records: [.init(lift: "Bench Press", set: "230 lb × 6", was: nil)])
        #expect(withRecord.styles.contains(.record))
        #expect(withRecord.styles.first == .summary)
        #expect(withRecord.styles.last == .sticker)
    }

    @Test func theMusclesCardNeedsAMuscleTheLibraryKnows() {
        #expect(!story().styles.contains(.muscles))
        #expect(story(muscles: [.chest: 0.1]).styles == [.summary, .minimal, .sticker])
        #expect(story(muscles: [.chest: 4, .triceps: 6]).styles.contains(.muscles))
        #expect(story(muscles: [.chest: 4, .triceps: 6]).trainedMuscles.map(\.muscle) == [.triceps, .chest])
    }

    @Test func theMinimalNumberIsTheVolumeOrTheSetsWithNoWeight() {
        #expect(story(volume: 12_450).headline.unit == "lb lifted")
        let none = story(volume: 0).headline
        #expect(none.value == "9")
        #expect(none.unit == "sets")
    }

    // MARK: Building

    @Test func aFinishedWorkoutKeepsItsTickedLiftsRecordAndTopSetOnTheBar() throws {
        var top = entry(230, 6)
        top.isRecord = true
        let sets: [String: [SetEntry]] = [
            bench.id: [entry(225, 6), top, SetEntry(weight: 235, reps: 6, prevWeight: 0, prevReps: 0)],
            incline.id: [entry(75, 10), entry(75, 10)],
        ]
        let row = CompletionReport.RecordRow(lift: bench.name, set: "230 lb × 6", was: "was 225 × 6",
                                             line: "", kind: .heavier, gain: 0.02, order: 0)
        let report = CompletionReport(rows: [], records: [row], next: [])
        let summary = WorkoutSummary(name: "Push Day", finished: TestDay.one, duration: 3_120, sets: 4, volume: 5_730,
                                     liftsDone: 2, liftsPlanned: 3, records: [], lines: [], muscles: "")
        let s = StoryWorkout.finished(summary: summary, report: report, lifts: [bench, incline, fly], sets: sets,
                                      bar: 45, plates: Plates.standard)

        // The cable fly had no set ticked; the unticked 235 isn't counted.
        #expect(s.lifts.map(\.name) == [bench.name, incline.name])
        #expect(s.lifts[0].sets == 2)
        #expect(s.lifts[0].record)
        #expect(!s.lifts[1].record)
        #expect(s.volume == 225 * 6 + 230 * 6 + 75 * 2 * 10 * 2)
        #expect(s.record == StoryWorkout.Record(lift: bench.name, set: "230 lb × 6", was: "was 225 × 6"))

        let feature = try #require(s.feature)
        #expect(feature.lift == bench.name)
        #expect(feature.set == "230 lb × 6")
        guard case let .barbell(perSide, bar, _) = feature.gear else {
            Issue.record("Expected the bar")
            return
        }
        #expect(bar == 45)
        #expect(perSide.reduce(0, +) == 92.5)
    }

    @Test func aPastWorkoutReadsFromTheLog() {
        var record = logged("Bench Press", TestDay.one, 2, 190, 5)
        record.record = true
        let sets = [logged("Bench Press", TestDay.one, 0, 185, 5), logged("Bench Press", TestDay.one, 1, 185, 5), record]
        let w = CalendarWorkout(start: TestDay.one, finished: TestDay.one.addingTimeInterval(2_700), volume: 99_999,
                                records: ["Bench Press"], liftSets: LiftSets.group(sets), sets: 3, name: "Push Day")
        let s = StoryWorkout.past(w, bar: 45, plates: Plates.standard)
        #expect(s.title == "Push Day")
        #expect(s.duration == 2_700)
        #expect(s.volume == 185 * 5 * 2 + 190 * 5)
        #expect(s.lifts.count == 1)
        #expect(s.record?.lift == "Bench Press")
        #expect(s.record?.set == "190 lb × 5")
        #expect(s.record?.was == nil)
    }

    @Test func bodyWeightNeverCountsInACardsVolume() {
        #expect(StoryWorkout.externalLoad(.bodyweight, pair: false, weight: 0) == 0)
        #expect(StoryWorkout.externalLoad(.assisted, pair: false, weight: 40) == 0)
        #expect(StoryWorkout.externalLoad(.weighted, pair: false, weight: 25) == 25)
        #expect(StoryWorkout.externalLoad(.dumbbell, pair: true, weight: 50) == 100)
        #expect(StoryWorkout.externalLoad(.dumbbell, pair: false, weight: 50) == 50)
        #expect(StoryWorkout.externalLoad(.barbell, pair: false, weight: 225) == 225)
        #expect(StoryWorkout.externalLoad(nil, pair: false, weight: 100) == 100)
    }

    @Test func theBarIsDrawnOnlyWithALoadThePlatesMakeExactly() {
        func pick(_ e: Equipment, _ w: Int, _ lift: String = "Lift") -> StoryWorkout.GearPick {
            StoryWorkout.GearPick(lift: lift, equipment: e, pair: true, weight: w, set: "\(w) lb × 5")
        }
        #expect(StoryWorkout.gear(pick(.barbell, 45), bar: 45, plates: Plates.standard) == nil)
        #expect(StoryWorkout.gear(pick(.barbell, 226), bar: 45, plates: Plates.standard) == nil)
        #expect(StoryWorkout.gear(pick(.barbell, 135), bar: 45, plates: Plates.standard) == .barbell(perSide: [45], bar: 45))
        #expect(StoryWorkout.gear(pick(.cable, 100), bar: 45, plates: Plates.standard) == nil)
        #expect(StoryWorkout.gear(pick(.dumbbell, 60), bar: 45, plates: Plates.standard) == .dumbbells(weight: 60, pair: true))

        // The record's lift goes first, then the heaviest bar.
        let picks = [pick(.barbell, 135, "Bench"), pick(.barbell, 225, "Squat"), pick(.dumbbell, 60, "Row")]
        #expect(StoryWorkout.feature(picks, prefer: "Row", bar: 45, plates: Plates.standard)?.lift == "Row")
        #expect(StoryWorkout.feature(picks, prefer: nil, bar: 45, plates: Plates.standard)?.lift == "Squat")
        #expect(StoryWorkout.feature([pick(.machine, 200)], prefer: nil, bar: 45, plates: Plates.standard) == nil)
    }

    @Test func musclesCountByTheLibraryAndNeverGuess() {
        let m = StoryWorkout.muscleSets([(lift: "Not a real lift", sets: 3)])
        #expect(m.isEmpty)
        if let t = MuscleTargets.of(lift: "Bench Press") {
            let sets = StoryWorkout.muscleSets([(lift: "Bench Press", sets: 4)])
            for p in t.primary { #expect(sets[p] == 4) }
            for s in t.secondary where !t.primary.contains(s) { #expect(sets[s] == 2) }
        }
    }

    @Test func hiddenWeightsAreNotSpoken() {
        let s = story()
        #expect(s.spoken(.summary, showsWeights: true).contains("230 lb"))
        #expect(!s.spoken(.summary, showsWeights: false).contains("230 lb"))
    }

    // MARK: Instagram

    @Test func instagramGetsTheCardAsBackgroundOrSticker() {
        let png = Data([0x89, 0x50, 0x4E, 0x47])
        let full = InstagramStories.items(png: png, sticker: false)
        #expect(full[InstagramStories.backgroundKey] as? Data == png)
        #expect(full[InstagramStories.stickerKey] == nil)

        let sticker = InstagramStories.items(png: png, sticker: true)
        #expect(sticker[InstagramStories.stickerKey] as? Data == png)
        #expect(sticker[InstagramStories.backgroundKey] == nil)
        #expect(sticker[InstagramStories.topColorKey] as? String == "#000000")

        #expect(InstagramStories.shareURL(source: "com.skyhuddle.bruut")?.absoluteString
                == "instagram-stories://share?source_application=com.skyhuddle.bruut")
        #expect(InstagramStories.lifetime == 300)
    }
}
#endif
