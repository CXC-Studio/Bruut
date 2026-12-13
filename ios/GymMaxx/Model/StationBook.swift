import Foundation

/// One user-identified physical station and configuration. A different
/// attachment or pulley arrangement needs a separate profile. The optional
/// ratio text is descriptive. It never converts a pin label into resistance.
nonisolated struct MachineStation: Codable, Hashable, Identifiable, Sendable {
    let id: UUID
    let name: String
    let ratio: String
    let kit: String
    let gymKind: Int
}

/// A local registry. Selecting the same profile for another exercise never
/// merges exercises. Clearing a selection preserves profiles and raw history.
nonisolated enum StationBook {
    static let key = "machineStationsV1"

    private struct Choice: Codable, Equatable {
        let station: UUID
        let exercise: String
    }

    private struct State: Codable, Equatable {
        var version = 1
        var profiles: [MachineStation] = []
        var selections: [Choice] = []
    }

    static func requires(_ kit: String) -> Bool {
        // Match legacy equipment aliases conservatively. Only the three
        // canonical labels below can create new station profiles.
        let text = kit.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return text.hasPrefix("cable") || text.hasPrefix("machine") ||
            text.hasPrefix("smith") || text.hasPrefix("assisted")
    }

    private static func supported(_ kit: String) -> Bool {
        kit == "Cable" || kit == "Machine" || kit == "Assisted"
    }

    private static func gym(_ db: UserDefaults) -> Int? {
        guard let value = db.object(forKey: "gymKind") else { return 0 }
        guard let kind = value as? Int, (0...2).contains(kind) else { return nil }
        return kind
    }

    private static func valid(_ text: String, max: Int) -> Bool {
        !text.isEmpty && text.count <= max && text.utf8.count <= 8 * max &&
            text == text.trimmingCharacters(in: .whitespacesAndNewlines) &&
            text.rangeOfCharacter(from: .controlCharacters.union(.newlines)) == nil
    }

    private static func label(_ text: String) -> String {
        text.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                     locale: Locale(identifier: "en_US_POSIX"))
    }

    private static func load(_ db: UserDefaults) -> State? {
        guard db.object(forKey: key) != nil else { return State() }
        guard let bytes = db.data(forKey: key),
              let state = try? JSONDecoder().decode(State.self, from: bytes),
              state.version == 1 else { return nil }
        var profiles: [UUID: MachineStation] = [:]
        var labels = Set<String>(), selected = Set<String>()
        for item in state.profiles {
            guard supported(item.kit), (0...2).contains(item.gymKind),
                  valid(item.name, max: 40), item.ratio.isEmpty || valid(item.ratio, max: 24),
                  profiles[item.id] == nil,
                  labels.insert("\(item.gymKind)|\(item.kit)|\(label(item.name))").inserted else { return nil }
            profiles[item.id] = item
        }
        for choice in state.selections {
            guard let item = profiles[choice.station], valid(choice.exercise, max: 256),
                  selected.insert("\(item.gymKind)|\(item.kit)|\(choice.exercise)").inserted else { return nil }
        }
        return state
    }

    static func profiles(kit: String, defaults: UserDefaults = .standard) -> [MachineStation] {
        guard requires(kit), let scope = gym(defaults), let state = load(defaults) else { return [] }
        return state.profiles.filter { $0.gymKind == scope && $0.kit == kit }
    }

    static func currentID(kit: String, exerciseID: String?, defaults: UserDefaults = .standard) -> UUID? {
        guard requires(kit), let exerciseID, let scope = gym(defaults),
              let state = load(defaults) else { return nil }
        let choices = Set(state.selections.filter { $0.exercise == exerciseID }.map(\.station))
        return state.profiles.first { $0.gymKind == scope && $0.kit == kit && choices.contains($0.id) }?.id
    }

    /// One app-process writer. Do not replace a malformed or newer registry.
    @MainActor private static func commit(_ state: State, replacing before: State, in db: UserDefaults) -> Bool {
        guard let bytes = try? JSONEncoder().encode(state),
              (try? JSONDecoder().decode(State.self, from: bytes)) == state, load(db) == before else { return false }
        db.set(bytes, forKey: key)
        return load(db) == state
    }

    private static func bind(_ station: UUID?, exercise: String, kit: String, scope: Int, in state: inout State) {
        let ids = Set(state.profiles.filter { $0.gymKind == scope && $0.kit == kit }.map(\.id))
        state.selections.removeAll { $0.exercise == exercise && ids.contains($0.station) }
        if let station { state.selections.append(Choice(station: station, exercise: exercise)) }
    }

    @discardableResult
    @MainActor static func create(name: String, ratio: String, kit: String, exerciseID: String?,
                                  defaults: UserDefaults = .standard) -> Bool {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let ratio = ratio.trimmingCharacters(in: .whitespacesAndNewlines)
        guard supported(kit), let exerciseID, valid(exerciseID, max: 256), valid(name, max: 40),
              ratio.isEmpty || valid(ratio, max: 24), let scope = gym(defaults),
              let before = load(defaults),
              !before.profiles.contains(where: {
                  $0.gymKind == scope && $0.kit == kit && label($0.name) == label(name)
              }) else { return false }
        let item = MachineStation(id: UUID(), name: name, ratio: ratio, kit: kit, gymKind: scope)
        var state = before
        state.profiles.append(item)
        bind(item.id, exercise: exerciseID, kit: kit, scope: scope, in: &state)
        return commit(state, replacing: before, in: defaults)
    }

    @discardableResult
    @MainActor static func select(_ id: UUID?, kit: String, exerciseID: String?,
                                  defaults: UserDefaults = .standard) -> Bool {
        guard requires(kit), let exerciseID, valid(exerciseID, max: 256), let scope = gym(defaults),
              let before = load(defaults) else { return false }
        if let id, !before.profiles.contains(where: {
            $0.id == id && $0.kit == kit && $0.gymKind == scope
        }) { return false }
        var state = before
        bind(id, exercise: exerciseID, kit: kit, scope: scope, in: &state)
        return commit(state, replacing: before, in: defaults)
    }
}
