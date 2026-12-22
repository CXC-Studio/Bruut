import Observation
import SwiftUI

// Edit Home (mockups/app-v1 pg-edit.js): which tiles Home shows and in what
// order, kept under a key of its own. Nothing saved before is read or
// changed: a phone that never opens Edit Home sees every tile in the
// default order, and Steps' and Water's looks stay where they always were
// (`HomeTileStyles`, picked here or in Steps and Water).

/// One of Home's tiles.
nonisolated enum HomeTileKind: String, CaseIterable, Sendable, Identifiable {
    case steps, water, supplements, bodyweight, volume, week, bench, last5

    var id: String { rawValue }

    var title: String {
        switch self {
        case .steps: "Steps"
        case .water: "Water"
        case .supplements: "Supplements"
        case .volume: "Volume"
        case .week: "This week"
        case .bench: "Bench · est. max"
        case .bodyweight: "Body weight"
        case .last5: "Last 5 weeks"
        }
    }

    /// Steps, Water, Supplements and Body weight sit under the day's card,
    /// two by two (build 27); the rest under This week.
    var daily: Bool { self == .steps || self == .water || self == .supplements || self == .bodyweight }
}

/// The tiles' order and which are hidden.
nonisolated struct HomeLayout: Equatable, Sendable {
    static let key = "home.layout.v1"
    static let standard = HomeLayout(order: HomeTileKind.allCases, hidden: [])

    var order: [HomeTileKind]
    var hidden: Set<HomeTileKind>

    /// The tiles on Home, in order.
    var shown: [HomeTileKind] { order.filter { !hidden.contains($0) } }

    func isShown(_ kind: HomeTileKind) -> Bool { !hidden.contains(kind) }

    nonisolated private struct Saved: Codable {
        var order: [String]
        var hidden: [String]
    }

    /// Reads what was saved: names this build doesn't know are dropped,
    /// tiles added since go at the end, shown, and anything unreadable
    /// gives the default. Never throws, never loses a tile.
    static func decode(_ data: Data?) -> HomeLayout {
        guard let data, let saved = try? JSONDecoder().decode(Saved.self, from: data) else { return .standard }
        var order: [HomeTileKind] = []
        for name in saved.order {
            if let kind = HomeTileKind(rawValue: name), !order.contains(kind) { order.append(kind) }
        }
        for kind in HomeTileKind.allCases where !order.contains(kind) { order.append(kind) }
        let hidden = Set(saved.hidden.compactMap { HomeTileKind(rawValue: $0) })
        return HomeLayout(order: order, hidden: hidden)
    }

    func encoded() -> Data? {
        try? JSONEncoder().encode(Saved(order: order.map(\.rawValue), hidden: hidden.map(\.rawValue).sorted()))
    }

    mutating func move(from source: IndexSet, to destination: Int) {
        order.move(fromOffsets: source, toOffset: destination)
    }

    mutating func set(_ kind: HomeTileKind, shown: Bool) {
        if shown { hidden.remove(kind) } else { hidden.insert(kind) }
    }
}

/// Home's layout, saved on this phone. UI tests never save it.
@Observable
final class HomeLayoutStore {
    static let shared = HomeLayoutStore()

    private(set) var layout: HomeLayout
    private let defaults: UserDefaults?

    init(defaults: UserDefaults? = Motion.uiTesting ? nil : UserDefaults.standard) {
        self.defaults = defaults
        layout = HomeLayout.decode(defaults?.data(forKey: HomeLayout.key))
    }

    func update(_ change: (inout HomeLayout) -> Void) {
        var next = layout
        change(&next)
        guard next != layout else { return }
        layout = next
        defaults?.set(next.encoded(), forKey: HomeLayout.key)
    }

    func reset() {
        layout = .standard
        defaults?.removeObject(forKey: HomeLayout.key)
    }
}

/// The Edit Home sheet: show or hide each tile, drag to reorder, and the
/// looks of Steps and Water.
struct HomeEditSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var store = HomeLayoutStore.shared
    @State private var styles = HomeTileStyles.shared

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(store.layout.order) { kind in
                        Toggle(kind.title, isOn: Binding(
                            get: { store.layout.isShown(kind) },
                            set: { on in
                                Feel.selection()
                                store.update { $0.set(kind, shown: on) }
                            }))
                        .tint(BruutToggleStyle.on)
                        .accessibilityIdentifier("homeEdit.\(kind.rawValue)")
                    }
                    .onMove { from, to in
                        Feel.selection()
                        store.update { $0.move(from: from, to: to) }
                    }
                } header: {
                    Text("On Home")
                } footer: {
                    Text("Drag to reorder.")
                }
                Section {
                    Picker("Steps", selection: Binding(get: { styles.steps }, set: { styles.setSteps($0) })) {
                        ForEach(StepsTileStyle.allCases) { Text($0.title).tag($0) }
                    }
                    Picker("Water", selection: Binding(get: { styles.water }, set: { styles.setWater($0) })) {
                        ForEach(WaterTileStyle.allCases) { Text($0.title).tag($0) }
                    }
                } header: {
                    Text("Tile looks")
                }
                Section {
                    Button("Reset Home") {
                        Feel.selection()
                        store.reset()
                    }
                    .foregroundStyle(BruutColor.text)
                    .accessibilityIdentifier("homeEditReset")
                }
            }
            .environment(\.editMode, .constant(.active))
            .scrollContentBackground(.hidden)
            .background(BruutColor.page)
            .navigationTitle("Edit Home")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("homeEditDone")
                }
            }
        }
        .presentationDetents([.large])
    }
}
