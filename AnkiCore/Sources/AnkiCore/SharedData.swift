import Foundation

/// Where the app and the Share Extension share data: one App Group container (settings, SwiftData store)
/// and one Keychain access group (secrets). Migration moves what the pre-0.6 app kept in its private places.
public enum SharedData {
    public static let appGroupIdentifier = "group.com.mkrajew.AnkiTranslator"
    /// Suffix of the shared Keychain group (`<team prefix>.com.mkrajew.AnkiTranslator.shared`).
    public static let keychainGroupSuffix = "com.mkrajew.AnkiTranslator.shared"
    /// Group of the app's own items before 0.6 (the app ID: `<team prefix>.<bundle id>`).
    public static let legacyKeychainGroupSuffix = "com.mkrajew.AnkiTranslator"

    /// Settings shared with the extension; `.standard` when the App Group is unavailable.
    public static func defaults() -> UserDefaults {
        UserDefaults(suiteName: appGroupIdentifier) ?? .standard
    }

    /// App Group container; `nil` without the entitlement.
    public static func containerURL() -> URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier)
    }

    /// Location of the SwiftData store (`nil` without the App Group).
    public static func storeURL() -> URL? {
        containerURL()?.appending(path: "Library/Application Support/AnkiTranslator.store")
    }

    /// Where SwiftData kept the store before 0.6 (`.modelContainer(for:)` default).
    public static func legacyStoreURL() -> URL {
        URL.applicationSupportDirectory.appending(path: "default.store")
    }

    /// The probe writes a throwaway Keychain item, so it runs once per process.
    private static let defaultGroup = KeychainStore.defaultAccessGroup()

    /// Keychain stores for the shared and the legacy group. The prefix of the team comes from the group the
    /// process writes to by default; without it (no entitlement) there is a single default store and nothing to migrate.
    public static func keychainStores() -> (shared: KeychainStore, legacy: KeychainStore?) {
        guard let group = defaultGroup, group.hasSuffix("." + keychainGroupSuffix) else {
            return (KeychainStore(), nil)
        }
        let prefix = group.dropLast(keychainGroupSuffix.count)
        return (KeychainStore(accessGroup: group), KeychainStore(accessGroup: String(prefix) + legacyKeychainGroupSuffix))
    }
}

/// One-time moves of the app's data into the shared places. Each step is idempotent and never deletes data
/// before the copy succeeded.
public enum SharedDataMigration {
    static let defaultsFlag = "sharedDefaultsMigrated"

    /// Copies `keys` that exist in `old` and not yet in `new`; runs once (flag in `new`). Returns the keys copied.
    @discardableResult
    public static func migrateDefaults(from old: UserDefaults, to new: UserDefaults, keys: [String]) -> [String] {
        guard new !== old, !new.bool(forKey: defaultsFlag) else { return [] }
        var copied: [String] = []
        for key in keys {
            guard new.object(forKey: key) == nil, let value = old.object(forKey: key) else { continue }
            new.set(value, forKey: key)
            copied.append(key)
        }
        new.set(true, forKey: defaultsFlag)
        return copied
    }

    /// Copies the SQLite store (`.store`, `-wal`, `-shm`) to `new` when `new` does not exist yet. The copy goes
    /// to a temporary name first, so an interrupted run leaves no half store. The old store stays as a backup.
    /// Returns `true` when a copy was made.
    @discardableResult
    public static func migrateStore(from old: URL, to new: URL, fileManager: FileManager = .default) throws -> Bool {
        guard old != new, !fileManager.fileExists(atPath: new.path), fileManager.fileExists(atPath: old.path) else { return false }
        try fileManager.createDirectory(at: new.deletingLastPathComponent(), withIntermediateDirectories: true)
        // Leftovers of an interrupted run (journal files without the main file) must not meet a new store.
        for suffix in ["-wal", "-shm"] { try? fileManager.removeItem(atPath: new.path + suffix) }
        let temporary = new.deletingLastPathComponent().appending(path: ".migrating-\(UUID().uuidString)")
        try fileManager.createDirectory(at: temporary, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: temporary) }
        let suffixes = ["", "-wal", "-shm"]
        for suffix in suffixes {
            let source = URL(fileURLWithPath: old.path + suffix)
            guard fileManager.fileExists(atPath: source.path) else { continue }
            try fileManager.copyItem(at: source, to: temporary.appending(path: new.lastPathComponent + suffix))
        }
        // The main file last: its presence at `new` marks the migration as done.
        for suffix in suffixes.dropFirst() {
            let staged = temporary.appending(path: new.lastPathComponent + suffix)
            if fileManager.fileExists(atPath: staged.path) {
                try fileManager.moveItem(at: staged, to: URL(fileURLWithPath: new.path + suffix))
            }
        }
        try fileManager.moveItem(at: temporary.appending(path: new.lastPathComponent), to: new)
        return true
    }

    /// Moves `accounts` from `old` to `new` (copy first, then remove from `old`). An account already in `new`
    /// wins and is just removed from `old`. Returns the accounts moved or cleaned up.
    @discardableResult
    public static func migrateSecrets(_ accounts: [String], from old: any SecretStore, to new: any SecretStore) -> [String] {
        var moved: [String] = []
        for account in accounts {
            // A read error is not "no value": leave both stores alone and retry on the next launch.
            guard let value = try? old.string(for: account) else { continue }
            let existing: String?
            do { existing = try new.string(for: account) } catch { continue }
            if existing == nil {
                guard (try? new.setString(value, for: account)) != nil else { continue }
            }
            try? old.remove(account)
            moved.append(account)
        }
        return moved
    }
}
