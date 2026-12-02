#if DEBUG
import Testing
import UIKit
@testable import GymMaxx

/// The demonstration seam: every library lift has a key for How to, and any
/// demonstration added to the catalog points at a real lift and real frames.
@MainActor
@Suite("Demonstrations")
struct DemonstrationTests {
    @Test func everyLibraryLiftHasADemonstrationKey() {
        for e in ExerciseLibrary.all {
            #expect(ExerciseArt.slug(for: e.name) == e.id, "\(e.name) has no demonstration key")
        }
    }

    @Test func aLiftOutsideTheLibraryHasNone() {
        #expect(ExerciseArt.slug(for: "Made-Up Lift") == nil)
    }

    @Test func thePlaceholderDrawsTheLiftsOwnGlyph() {
        for e in ExerciseLibrary.all {
            #expect(ExerciseArt.glyph(for: e.id) == e.glyph, "\(e.name) draws the wrong glyph")
        }
    }

    @Test func everyCatalogEntryIsARealLiftWithRealFrames() {
        let ids = Set(ExerciseLibrary.all.map { $0.id })
        for (id, demo) in DemonstrationProvider.catalog {
            #expect(ids.contains(id), "\(id) is not an Exercise.id in the library")
            #expect(!demo.frames.isEmpty, "\(id) has no frames")
            for frame in demo.frames {
                #expect(UIImage(named: frame) != nil, "\(frame) for \(id) is missing from the app's assets")
            }
        }
    }

    @Test func thePosterIsTheMiddleFrame() {
        #expect(ExerciseDemonstration(frames: ["a", "b", "c"]).poster == "b")
        #expect(ExerciseDemonstration(frames: ["a"]).poster == "a")
        #expect(ExerciseDemonstration(frames: []).poster == nil)
    }
}
#endif
