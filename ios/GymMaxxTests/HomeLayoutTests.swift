#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Edit Home's saved layout (key "home.layout.v1"): nothing saved before
/// it is read, a layout from another build never loses a tile, and a
/// damaged value gives the default.
@MainActor
@Suite("Home layout")
struct HomeLayoutTests {
    @Test func nothingSavedIsEveryTileInOrder() {
        let layout = HomeLayout.decode(nil)
        #expect(layout == HomeLayout.standard)
        #expect(layout.shown == HomeTileKind.allCases)
    }

    @Test func damagedDataGivesTheDefault() {
        #expect(HomeLayout.decode(Data("not json".utf8)) == HomeLayout.standard)
        #expect(HomeLayout.decode(Data()) == HomeLayout.standard)
    }

    @Test func aSavedLayoutReadsBack() throws {
        var layout = HomeLayout.standard
        // Last 5 weeks is the last of the eight tiles (build 27 adds Supplements).
        layout.move(from: IndexSet(integer: 7), to: 0)
        layout.set(.bench, shown: false)
        let data = try #require(layout.encoded())
        let back = HomeLayout.decode(data)
        #expect(back == layout)
        #expect(back.order.first == .last5)
        #expect(!back.shown.contains(.bench))
    }

    @Test func unknownTilesAreDroppedAndNewOnesAdded() {
        let json = #"{"order":["water","someday","steps","water"],"hidden":["volume","gone"]}"#
        let layout = HomeLayout.decode(Data(json.utf8))
        #expect(layout.order.prefix(2) == [.water, .steps])
        #expect(Set(layout.order) == Set(HomeTileKind.allCases))
        #expect(layout.order.count == HomeTileKind.allCases.count)
        #expect(layout.hidden == [.volume])
    }

    @Test func theStoreSavesNothingWithoutDefaults() {
        let store = HomeLayoutStore(defaults: nil)
        store.update { $0.set(.water, shown: false) }
        #expect(!store.layout.isShown(.water))
        store.reset()
        #expect(store.layout == HomeLayout.standard)
    }

    @Test func theStoreKeepsItsChoiceAcrossLaunches() throws {
        let suite = "HomeLayoutTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let first = HomeLayoutStore(defaults: defaults)
        first.update { $0.set(.last5, shown: false) }
        let second = HomeLayoutStore(defaults: defaults)
        #expect(!second.layout.isShown(.last5))
        second.reset()
        #expect(defaults.data(forKey: HomeLayout.key) == nil)
    }
}

/// The named haptics' rules (motion spec section 3).
@MainActor
@Suite("Named haptics")
struct NamedHapticTests {
    private let now = Date(timeIntervalSince1970: 1_000_000)

    @Test func aPatternPlaysAsWritten() throws {
        let list = try #require(Feel.events(.medal, ownTap: true, gym: false, celebrations: true, lowPower: false,
                                            now: now, last: nil))
        #expect(list.count == 2)
        #expect(list[1].ms == 80)
    }

    @Test func onePatternInTwoSecondsUnlessItsYourTap() {
        let last = now.addingTimeInterval(-1)
        #expect(Feel.events(.raise, ownTap: false, gym: false, celebrations: true, lowPower: false, now: now, last: last) == nil)
        #expect(Feel.events(.raise, ownTap: true, gym: false, celebrations: true, lowPower: false, now: now, last: last) != nil)
        let earlier = now.addingTimeInterval(-3)
        #expect(Feel.events(.raise, ownTap: false, gym: false, celebrations: true, lowPower: false, now: now, last: earlier) != nil)
    }

    @Test func gymModeIsStrongerButNeverOverFull() throws {
        let list = try #require(Feel.events(.streak, ownTap: true, gym: true, celebrations: true, lowPower: false,
                                            now: now, last: nil))
        #expect(list.allSatisfy { $0.intensity <= 1 })
        let start = try #require(Feel.events(.start, ownTap: true, gym: true, celebrations: true, lowPower: false,
                                             now: now, last: nil))
        #expect(abs(Double(start[0].intensity) - 0.84) < 0.001)
    }

    @Test func lowPowerPlaysOnlyTheStrongestEvent() throws {
        let list = try #require(Feel.events(.medal, ownTap: true, gym: false, celebrations: true, lowPower: true,
                                            now: now, last: nil))
        #expect(list.count == 1)
        #expect(list[0].intensity == 1)
    }

    @Test func celebrationsOffPlayAsSet() throws {
        let list = try #require(Feel.events(.medal, ownTap: true, gym: false, celebrations: false, lowPower: false,
                                            now: now, last: nil))
        #expect(list.count == 1)
        #expect(abs(Double(list[0].intensity) - 0.6) < 0.001)
    }
}
#endif
