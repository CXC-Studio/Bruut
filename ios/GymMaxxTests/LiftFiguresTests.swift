#if DEBUG
import CoreGraphics
import Testing
@testable import GymMaxx

/// The shared figure set (shared rules §2, §8): every lift has a drawn
/// figure, and no two of today's Push Day lifts share one.
@MainActor
struct LiftFiguresTests {
    @Test func everyLibraryLiftHasADrawnFigure() {
        for e in ExerciseLibrary.all {
            let key = LiftFigures.key(for: e.name)
            #expect(LiftFigures.source[key] != nil, "\(e.name) → \(key)")
            #expect(!LiftFigures.ops(key).isEmpty, "\(e.name) → \(key)")
        }
    }

    @Test func pushDayLiftsHaveSixDifferentFigures() {
        let names = ["Bench Press", "Incline DB Press", "Cable Fly", "Standing OHP", "Lateral Raise", "Tricep Pushdown"]
        #expect(Set(names.map { LiftFigures.key(for: $0) }).count == names.count)
    }

    @Test func aWorkoutTakesItsShortNamesEarliestKeyword() {
        #expect(LiftFigures.dayKey(for: "Pull · deadlift") == "@pull")
        #expect(LiftFigures.dayKey(for: "Push Day") == "@push")
        #expect(LiftFigures.dayKey(for: "Leg Day") == "@legs")
        #expect(LiftFigures.dayKey(for: "Upper Body Strength") == "@upper")
        #expect(LiftFigures.dayKey(for: "Today's workout") == "@generic")
    }

    @Test func unknownNamesFallBackByWordsThenArmsOut() {
        #expect(LiftFigures.key(for: "My Hammer Curl Variation") == "hammer")
        #expect(LiftFigures.key(for: "Zzz") == "@generic")
        #expect(LiftFigures.key(for: "bench press") == LiftFigures.key(for: "Bench Press"))
    }

    @Test func figureOpsParseOnTheGrid() {
        let ops = LiftFigures.parse("h 4.4 14.4;l 8.6 17.4 15.6 17.4;g 3.4 21.1 17.4 21.1;p 11 8.6 6.2 3;c 4.2 7.4 2.8")
        #expect(ops.count == 5)
        #expect(ops.first == .head(CGPoint(x: 4.4, y: 14.4)))
        if case .plate(let r) = ops[3] {
            #expect(abs(r.midX - 11) < 0.001 && abs(r.midY - 8.6) < 0.001 && abs(r.width - 6.2) < 0.001)
        } else {
            Issue.record("the fourth op is a plate")
        }
        for key in LiftFigures.source.keys {
            for op in LiftFigures.ops(key) {
                switch op {
                case .limb(let pts), .gear(let pts):
                    #expect(pts.count >= 2, "\(key)")
                    #expect(pts.allSatisfy { (-1...25).contains($0.x) && (-1...25).contains($0.y) }, "\(key)")
                default: break
                }
            }
        }
    }
}
#endif
