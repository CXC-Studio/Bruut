#if DEBUG
import Testing
@testable import GymMaxx

/// Health's Supplements card (build 27): a finished time of day folds, at
/// most four rows open in order, and a tapped header stays open.
@Suite("Supplements by time of day")
@MainActor
struct SupplementFoldTests {
    private typealias Item = (slot: SupplementSlot, taken: Bool)

    /// The board's eight: three morning, two before training, two at night, one any time.
    private func eight(morning: Bool) -> [Item] {
        [(.morning, morning), (.morning, morning), (.morning, morning), (.training, false), (.training, false),
         (.night, false), (.night, false), (.anytime, false)]
    }

    private func open(_ groups: [SupplementFold.Group]) -> [SupplementSlot] {
        groups.filter(\.open).map(\.slot)
    }

    @Test func firstThingOnlyMorningOpens() {
        let groups = SupplementFold.groups(eight(morning: false))
        #expect(groups.map(\.slot) == [.morning, .training, .night, .anytime])
        #expect(open(groups) == [.morning])
        #expect(groups.map(\.taken) == [0, 0, 0, 0])
        #expect(groups.map(\.total) == [3, 2, 2, 1])
    }

    @Test func morningTakenFoldsAndTheNextFourRowsOpen() {
        let groups = SupplementFold.groups(eight(morning: true))
        #expect(groups[0].done && !groups[0].open)
        #expect(open(groups) == [.training, .night])
        // Any time waits: it would be the fifth row.
        #expect(groups[3].open == false)
    }

    @Test func neverSkipsAhead() {
        // Morning 3 open; training (2) would pass four, so it waits, and
        // night's single row waits behind it though it would fit.
        let items: [Item] = [(.morning, false), (.morning, false), (.morning, false), (.training, false),
                             (.training, false), (.night, false)]
        #expect(open(SupplementFold.groups(items)) == [.morning])
    }

    @Test func theFirstUnfinishedTimeOpensHoweverLong() {
        let items: [Item] = Array(repeating: (.night, false), count: 6) + [(.anytime, false)]
        #expect(open(SupplementFold.groups(items)) == [.night])
    }

    @Test func allTakenFoldsEverything() {
        let items: [Item] = [(.morning, true), (.morning, true), (.training, true), (.night, true)]
        let groups = SupplementFold.groups(items)
        #expect(groups.allSatisfy { $0.done && !$0.open })
    }

    @Test func partWayNothingFoldsUntilAllOfATimeIsTaken() {
        let items: [Item] = [(.morning, true), (.morning, true), (.morning, false), (.training, false), (.night, false)]
        let groups = SupplementFold.groups(items)
        #expect(open(groups) == [.morning, .training])
        #expect(groups[0].taken == 2 && !groups[0].done)
        #expect(groups[2].open == false)
    }

    @Test func aTappedHeaderOpensAndAJustFinishedTimeHoldsItsRows() {
        let items = eight(morning: true)
        #expect(SupplementFold.groups(items, opened: [.morning]).first?.open == true)
        #expect(SupplementFold.groups(items, opened: [.anytime]).last?.open == true)
        // Just finished: its rows stay (and count) until it folds.
        let held = SupplementFold.groups(items, holding: [.morning])
        #expect(open(held) == [.morning])
        // Empty times of day never show.
        #expect(SupplementFold.groups([]).isEmpty)
        #expect(SupplementFold.groups([(.anytime, false)]).map(\.slot) == [.anytime])
    }
}
#endif
