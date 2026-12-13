import Foundation
import os

/// What a history store keeps under its key: the list with the version of
/// its shape. Builds before 3 Dec 2026 wrote the bare list, which still reads.
nonisolated struct StoredList<Item: Codable>: Codable {
    var version: Int
    var items: [Item]
}

/// One list of history kept in UserDefaults as JSON, written so that a read
/// that fails can never wipe what was there.
///
/// - `key` holds `{"version": n, "items": [...]}`, or a bare array from
///   older builds. Both read.
/// - Bytes that don't read (a bad byte, a shape this build doesn't know, a
///   newer version) are copied to "<key>-unreadable-<time>" first. The list
///   then reads as empty, and nothing is written under `key` until that copy
///   is kept.
/// - Each save copies the payload it replaces to "<key>-backup" when that
///   payload read fine: one previous good copy.
nonisolated struct HistoryStore<Item: Codable> {
    let key: String
    let version: Int
    let defaults: UserDefaults
    let log: Logger

    var backupKey: String { key + "-backup" }
    /// Names of the unreadable copies kept so far.
    var unreadableListKey: String { key + "-unreadable" }

    nonisolated enum Read {
        case missing
        case items([Item])
        case unreadable(Data)
    }

    /// The list in some bytes, or nil when they don't read as this store's list.
    func decode(_ data: Data) -> [Item]? {
        let decoder = JSONDecoder()
        do {
            let stored = try decoder.decode(StoredList<Item>.self, from: data)
            guard stored.version >= 1, stored.version <= version else {
                log.error("\(key, privacy: .public) has unsupported version \(stored.version), expected 1 through \(version)")
                return nil
            }
            return stored.items
        } catch {
            // Builds before the version marker saved the bare list.
            if let items = try? decoder.decode([Item].self, from: data) { return items }
            log.error("Couldn't read \(key, privacy: .public): \(String(describing: error), privacy: .private)")
            return nil
        }
    }

    /// What's stored, without writing anything.
    func read() -> Read {
        guard let data = defaults.data(forKey: key) else { return .missing }
        if let items = decode(data) { return .items(items) }
        return .unreadable(data)
    }

    /// The stored list without side effects: empty when it doesn't read.
    func peek() -> [Item] {
        if case .items(let items) = read() { return items }
        return []
    }

    /// The stored list. Unreadable bytes are kept aside and the list reads
    /// as empty; nothing alarming is shown, it's in the log.
    func load() -> [Item] {
        load(snapshot: defaults.data(forKey: key))
    }

    /// A cache must decode exactly the bytes it compared. A second read
    /// could retain another writer's rows under the pre-write cache key.
    func load(snapshot data: Data?) -> [Item] {
        guard let data else { return [] }
        if let items = decode(data) { return items }
        preserve(data)
        return []
    }

    /// Never replace a non-Data preference or a future schema. Preserve
    /// malformed bytes before replacing them. Verify the backup and reject
    /// a competing update before installing this copy.
    @discardableResult
    func save(_ items: [Item]) -> Bool {
        save(items, replacing: defaults.data(forKey: key))
    }

    /// A migration must not rewrite a list another writer has just deleted.
    @discardableResult
    func save(_ items: [Item], replacing old: Data?) -> Bool {
        guard defaults.data(forKey: key) == old,
              old != nil || defaults.object(forKey: key) == nil else { return false }
        do {
            let data = try JSONEncoder().encode(StoredList(version: version, items: items))
            if let old {
                if decode(old) != nil {
                    defaults.set(old, forKey: backupKey)
                    guard defaults.data(forKey: backupKey) == old else { return false }
                } else {
                    guard preserve(old) else { return false }
                    if let header = try? JSONDecoder().decode(Header.self, from: old),
                       header.version > version { return false }
                }
            }
            guard defaults.data(forKey: key) == old,
                  old != nil || defaults.object(forKey: key) == nil else { return false }
            defaults.set(data, forKey: key)
            return defaults.data(forKey: key) == data
        } catch {
            log.error("Couldn't save \(key, privacy: .public): \(String(describing: error), privacy: .private)")
            return false
        }
    }

    private nonisolated struct Header: Decodable { let version: Int }

    /// Removes the list, keeping what was there as the backup.
    func remove() {
        if let old = defaults.data(forKey: key) {
            if decode(old) != nil {
                defaults.set(old, forKey: backupKey)
            } else {
                preserve(old)
            }
        }
        defaults.removeObject(forKey: key)
    }

    /// Keeps bytes that couldn't be read under a key of their own, once.
    /// True when they're kept (now or before).
    @discardableResult
    func preserve(_ raw: Data, now: Date = .now) -> Bool {
        var names = defaults.stringArray(forKey: unreadableListKey) ?? []
        if names.contains(where: { defaults.data(forKey: $0) == raw }) { return true }
        let stamp = Int(now.timeIntervalSince1970)
        var name = "\(key)-unreadable-\(stamp)"
        var n = 2
        while defaults.object(forKey: name) != nil {
            name = "\(key)-unreadable-\(stamp)-\(n)"
            n += 1
        }
        defaults.set(raw, forKey: name)
        guard defaults.data(forKey: name) == raw else {
            log.fault("Couldn't keep unreadable \(key, privacy: .public)")
            return false
        }
        names.append(name)
        defaults.set(names, forKey: unreadableListKey)
        log.error("Kept unreadable \(key, privacy: .public) (\(raw.count) bytes) as \(name, privacy: .public)")
        return true
    }
}
