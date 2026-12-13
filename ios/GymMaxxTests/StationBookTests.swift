#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

@MainActor
@Suite("Station identity")
struct StationBookTests {
    @Test func selectionsStayLocalToTheProfileScope() throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let kit = "Cable", fly = "c-fly"
        func selected() -> UUID? {
            StationBook.currentID(kit: kit, exerciseID: fly, defaults: defaults)
        }
        #expect(selected() == nil)
        #expect(StationBook.create(name: "Left", ratio: "2:1", kit: kit, exerciseID: fly, defaults: defaults))
        let first = try #require(selected())
        #expect(!StationBook.create(name: " LEFT ", ratio: "1:1", kit: kit, exerciseID: fly, defaults: defaults))
        #expect(StationBook.create(name: "Right", ratio: "2:1", kit: kit, exerciseID: fly, defaults: defaults))
        let second = try #require(selected())
        #expect(second != first)
        #expect(StationBook.currentID(kit: kit, exerciseID: "c-row", defaults: defaults) == nil)
        #expect(!StationBook.select(first, kit: "Assisted", exerciseID: fly, defaults: defaults))
        defaults.set(1, forKey: "gymKind")
        #expect(selected() == nil)
        #expect(!StationBook.select(first, kit: kit, exerciseID: fly, defaults: defaults))
        #expect(StationBook.create(name: "Left", ratio: "", kit: kit, exerciseID: fly, defaults: defaults))
        #expect(selected() != first)
        defaults.set(0, forKey: "gymKind")
        #expect(selected() == second)
        #expect(StationBook.select(first, kit: kit, exerciseID: fly, defaults: defaults))
        #expect(selected() == first)
        #expect(StationBook.select(nil, kit: kit, exerciseID: fly, defaults: defaults))
        #expect(selected() == nil)
        #expect(StationBook.profiles(kit: kit, defaults: defaults).count == 2)
    }

    @Test func neverReplaceMalformedOrFutureStationData() throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        for bytes in [Data("{".utf8), Data(#"{"version":2,"profiles":[],"selections":[]}"#.utf8)] {
            defaults.set(bytes, forKey: StationBook.key)
            #expect(!StationBook.create(name: "A", ratio: "", kit: "Machine", exerciseID: "row", defaults: defaults))
            #expect(!StationBook.select(nil, kit: "Machine", exerciseID: "row", defaults: defaults))
            #expect(defaults.data(forKey: StationBook.key) == bytes)
        }
    }
}
#endif
