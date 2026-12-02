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
            guard stored.version <= version else {
                log.error("\(key, privacy: .public) is version \(stored.version), newer than \(version)")
                return nil
            }
            return stored.items
        } catch {
            // Builds before the version marker saved the bare list.
            if let items = try? decoder.decode([Item].self, from: data) { return items }
            log.error("Couldn't read \(key, privacy: .public): \(String(describing: error), privacy: .public)")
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
        switch read() {
        case .missing:
            return []
        case .items(let items):
            return items
        case .unreadable(let raw):
            preserve(raw)
            return []
        }
    }

    /// Replaces the list. Returns false, writing nothing under `key`, when
    /// what's there couldn't be read and couldn't be kept aside.
    @discardableResult
    func save(_ items: [Item]) -> Bool {
        if let old = defaults.data(forKey: key) {
            if decode(old) != nil {
                defaults.set(old, forKey: backupKey)
            } else if !preserve(old) {
                log.error("Didn't save \(key, privacy: .public): the unreadable copy couldn't be kept")
                return false
            }
        }
        do {
            let data = try JSONEncoder().encode(StoredList(version: version, items: items))
            defaults.set(data, forKey: key)
            return true
        } catch {
            log.error("Couldn't save \(key, privacy: .public): \(String(describing: error), privacy: .public)")
            return false
        }
    }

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
