#if DEBUG
import Foundation
import SwiftUI
import Testing
@testable import GymMaxx

/// Build 32, audit fix 5: Year in Iron was drawn for a red page. Its bars,
/// its rest days and the share card's wordmark read on the app's own page.
@MainActor
@Suite("Build 32 audit: Year in Iron's colours")
struct Build32AuditFix5Tests {
    @Test func everyBarCanBeSeen() {
        #expect(YearInk.bar(best: true) == Sprint.primary)
        #expect(YearInk.bar(best: false) == BruutColor.key)
        #expect(ProgressLook.missed == BruutColor.track)
    }

    @Test func aRestDayIsGreyAndADayOutsideTheYearIsNothing() {
        #expect(YearInk.dot(.trained, early: false) == Sprint.green)
        #expect(YearInk.dot(.record, early: false) == Sprint.gold)
        #expect(YearInk.dot(.rest, early: false) == BruutColor.track)
        #expect(YearInk.dot(.rest, early: false) == YearInk.rest)
        // Before the first workout, and still to come.
        #expect(YearInk.dot(.rest, early: true) == nil)
        #expect(YearInk.dot(.future, early: false) == nil)
        #expect(YearInk.dot(.future, early: true) == nil)
    }

    /// Black on the page is a shadow or a mistake, and so is the ink that was
    /// for a red one.
    @Test func nothingIsDrawnForTheRedPageAnyMore() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("GymMaxx/Features/Profile/YearInIron.swift")
        let lines = try String(contentsOf: file, encoding: .utf8).components(separatedBy: "\n")
        #expect(lines.filter { $0.contains("Color.black") && !$0.contains(".shadow(") }.isEmpty)
        #expect(lines.filter { $0.contains("onWash") || $0.contains("onRed") }.isEmpty)
        // The share card's mark is there, in its own red.
        #expect(lines.contains { $0.contains("BrandWordmark(height: 26)") })
    }
}
#endif
