#if DEBUG
import Foundation
import SwiftUI
import Testing
import UIKit
@testable import GymMaxx

/// Home's header (L4): BRUUT at the top left with the B's foot on the
/// gutter and the avatar at the right; under them one line, the greeting
/// on the left gutter and "Sun, Dec 6" on the right. On the smallest
/// iPhone the longest date in English ("Wed, Sep 30" and every other
/// month and day) and a long name fit on that line at full size, and the
/// date keeps its whole width while the greeting gives.
@MainActor
@Suite("Home header")
struct HomeHeaderTests {
    private let english = Locale(identifier: "en_US")
    /// iPhone SE: 375 pt, the 16 pt gutters.
    private var seLine: CGFloat { 375 - 2 * Space.gutter }
    /// The line's face at the default text size: SF Pro Medium 15, the
    /// subheadline.
    private var lineFont: UIFont { UIFont.systemFont(ofSize: 15, weight: .medium) }

    private func width(_ text: String, font: UIFont) -> CGFloat {
        (text as NSString).size(withAttributes: [.font: font]).width
    }

    private func gregorian() -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }

    @Test func theDateReadsAsTheOtherTabsWriteIt() {
        let c = gregorian()
        let sunday = c.date(from: DateComponents(year: 2026, month: 12, day: 6, hour: 7, minute: 42))!
        #expect(HomeDate.line(sunday, locale: english) == "Sun, Dec 6")
        // The other tabs' "Sun, Dec 6 · Train" in the phone's language.
        #expect(HomeDate.line(sunday) == Day.header(sunday))
    }

    @Test func theLongestDateAndALongNameFitOnTheSmallestPhone() {
        let c = gregorian()
        var widest: CGFloat = 0
        var longest = ""
        for month in 1...12 {
            for d in 1...31 {
                guard let date = c.date(from: DateComponents(year: 2026, month: month, day: d, hour: 12)),
                      c.component(.month, from: date) == month else { continue }
                let text = HomeDate.line(date, locale: english)
                let w = width(text, font: lineFont)
                if w > widest { widest = w; longest = text }
            }
        }
        #expect(widest > 0)
        let room = HomeDate.greetingRoom(lineWidth: seLine, date: widest)
        // The date keeps its width and the gap; the greeting has the rest.
        #expect(abs(room + widest + HomeLook.greetingDateGap - seLine) < 0.001)
        // The longest greeting with a long name fits beside it at full
        // size, so nothing shrinks on an ordinary day.
        let long = HomeView.greeting(c.date(from: DateComponents(year: 2026, month: 9, day: 30, hour: 14))!, name: "Alexandra")
        #expect(long == "Good afternoon, Alexandra")
        #expect(width(long, font: lineFont) < room, "\(long) beside \(longest)")
        // Even a name past that leaves the greeting more than half the line.
        #expect(room > seLine / 2)
    }

    @Test func aNameTooLongForTheLineShrinksTheGreetingNotTheDate() {
        // The greeting gives (to 80%, then it truncates); the date is
        // fixed at its width, so the room is the same with any name.
        let date = width("Wed, Sep 30", font: lineFont)
        let room = HomeDate.greetingRoom(lineWidth: seLine, date: date)
        let huge = width("Good afternoon, Maximiliana-Alexandrina Featherstonehaugh", font: lineFont)
        #expect(huge > room)
        #expect(HomeDate.greetingRoom(lineWidth: seLine, date: date) == room)
        // Nothing left for a date wider than the line: never negative.
        #expect(HomeDate.greetingRoom(lineWidth: 100, date: 200) == 0)
    }

    @Test func theWordmarksFootSitsOnTheGutter() {
        // BrandWordmark's shear puts the B's foot `wordmarkFoot` left of
        // its box, and Home sets the box in from the gutter by that much.
        let h = HomeLook.wordmarkHeight
        let ink = WordmarkPath.path(height: h).boundingRect
        #expect(abs(ink.minX + HomeLook.wordmarkFoot) < 0.001)
        #expect(abs(HomeLook.wordmarkFoot - h * 0.097) < 0.001)
        // The row on an iPhone SE: the mark and the avatar with room between.
        let mark = BrandWordmark.width(height: h)
        #expect(HomeLook.wordmarkFoot + mark + Space.g3 + Space.minHit < seLine)
    }

    @Test func thePayoffsTopIsAsTallAsHomes() {
        // The payoff lays out Home's first screen: its top (Back over the
        // bars, then the greeting's line) must be as tall as Home's
        // (BRUUT and the avatar, then the line), so its card lands on
        // Home's, at either size.
        let c = gregorian()
        let now = c.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 7, minute: 41))!
        let size = CGSize(width: seLine, height: 1000)
        let home = UIHostingController(rootView:
            HomeTopRow(greeting: "Good morning, Sam", date: now) {
                HStack(spacing: 0) {
                    HomeWordmark()
                    Spacer(minLength: Space.g3)
                    ProfileButton(size: 36)
                }
            })
        let homeHeight = home.sizeThatFits(in: size).height
        #expect(homeHeight > Space.minHit)
        for compact in [false, true] {
            let payoff = UIHostingController(rootView:
                HomeTopRow(greeting: "Good morning, Sam", date: now) {
                    ObTop(step: ObBars.steps + 1, compact: compact) {
                        HStack(spacing: 0) {
                            ObBack {}
                            Spacer(minLength: 0)
                        }
                    }
                })
            #expect(abs(payoff.sizeThatFits(in: size).height - homeHeight) < 0.01, "compact \(compact)")
        }
    }
}

/// Onboarding's top (O3): the six bars as one full-width row under the top
/// row, at the same place on every step and on the payoff.
@MainActor
@Suite("Onboarding top")
struct OnboardingTopTests {
    @Test func theBarsSitAtOneHeightOnEveryStep() {
        // Every step and the payoff lay ObTop out at the top of the page,
        // 4 under the status bar, and it is always Home's 44 tall, so the
        // bars, `barTop` into it, are in one place.
        let size = CGSize(width: 343, height: 1000)
        for compact in [false, true] {
            for step in 1...(ObBars.steps + 1) {
                let top = UIHostingController(rootView:
                    ObTop(step: step, compact: compact) {
                        HStack(spacing: 0) {
                            if step == 1 {
                                HomeWordmark()
                                Spacer(minLength: Space.g3)
                                ObWashPill(title: "Skip") {}
                            } else {
                                ObBack {}
                                Spacer(minLength: Space.g3)
                                if step == 6 { ObWashPill(title: "Not now") {} }
                            }
                        }
                    })
                let fit = top.sizeThatFits(in: size)
                #expect(abs(fit.height - Space.minHit) < 0.01, "step \(step), compact \(compact)")
                #expect(abs(fit.width - size.width) < 0.01, "step \(step), compact \(compact): full width")
            }
        }
        // The mockup's places: 39 into the row (42 on an iPhone SE).
        #expect(ObTopLayout.barTop(compact: false) == 39)
        #expect(ObTopLayout.barTop(compact: true) == 42)
    }

    @Test func theBarsClearBackTheStripAndThePayoffsGreeting() {
        for compact in [false, true] {
            let lift = ObTopLayout.lift(compact: compact)
            let barTop = ObTopLayout.barTop(compact: compact)
            let barFoot = barTop + ObTopLayout.barHeight
            // Under Back's circle on the lifted row.
            let backFoot = Space.minHit / 2 - lift + ObBack.size / 2
            #expect(barTop - backFoot == ObTopLayout.barGap)
            // Over the strip: 11 clear, 6 on an iPhone SE.
            let strip = Space.minHit + ObTopLayout.stripGap(compact: compact)
            #expect(strip - barFoot == (compact ? 6 : 11))
            // Over the payoff's greeting line, 8 under the row.
            #expect(Space.minHit + Space.g2 - barFoot >= 6)
        }
    }
}
#endif
