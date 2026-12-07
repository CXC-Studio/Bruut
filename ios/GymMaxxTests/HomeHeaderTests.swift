#if DEBUG
import Foundation
import Testing
import UIKit
@testable import GymMaxx

/// Home's header (D2): the date on the left of the centred wordmark. The
/// longest date in English ("WED" over "Sep 30" and every other month and
/// day) must fit beside the mark on the smallest iPhone without shrinking,
/// so it never touches the mark.
@MainActor
@Suite("Home header")
struct HomeHeaderTests {
    private let english = Locale(identifier: "en_US")

    private func width(_ text: String, font: UIFont, kern: CGFloat) -> CGFloat {
        (text as NSString).size(withAttributes: [.font: font, .kern: kern]).width
    }

    @Test func dateReadsWeekdayCapsOverMonthAndDay() {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        let sunday = c.date(from: DateComponents(year: 2026, month: 12, day: 6, hour: 7, minute: 42))!
        #expect(HomeDate.weekday(sunday, locale: english) == "SUN")
        #expect(HomeDate.day(sunday, locale: english) == "Dec 6")
    }

    @Test func longestDateFitsBesideTheWordmarkOnTheSmallestPhone() {
        let day = UIFont(name: AheadFont.bold, size: HomeLook.dateSize) ?? .systemFont(ofSize: HomeLook.dateSize, weight: .bold)
        let caps = UIFont.systemFont(ofSize: 11, weight: .bold)
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        var widest: CGFloat = 0
        for month in 1...12 {
            for d in 1...31 {
                guard let date = c.date(from: DateComponents(year: 2026, month: month, day: d, hour: 12)),
                      c.component(.month, from: date) == month else { continue }
                let w = max(width(HomeDate.day(date, locale: english), font: day, kern: -0.035 * HomeLook.dateSize),
                            width(HomeDate.weekday(date, locale: english), font: caps, kern: HomeLook.dateCapsTracking))
                widest = max(widest, w)
            }
        }
        // iPhone SE: 375 pt, the 16 pt gutters.
        let mark = BrandWordmark.width(height: HomeLook.wordmarkHeight)
        let room = HomeDate.room(rowWidth: 375 - 2 * Space.gutter, wordmark: mark)
        #expect(widest > 0)
        #expect(widest < room)
    }
}
#endif
