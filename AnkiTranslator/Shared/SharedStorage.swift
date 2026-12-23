import AnkiCore
import Foundation
import SwiftData

/// Storage shared by the app and the Share Extension: SwiftData store in the App Group container,
/// settings in the group's `UserDefaults`, secrets in the shared Keychain group.
enum SharedStorage {
    enum StoreError: Error { case missing }

    static let modelTypes: [any PersistentModel.Type] = [ProfileRecord.self, HistoryRecord.self]

    /// The store could not be moved to the shared place: this run keeps using the old one (retry next launch).
    static var usesLegacyStore = false

    /// Moves what the pre-0.6 app kept privately (settings, store, Keychain items) to the shared places.
    /// Only the app calls it: the extension cannot see the old locations. Safe to call on every launch.
    static func migrateLegacyData() {
        SharedDataMigration.migrateDefaults(from: .standard, to: SharedData.defaults(), keys: AppSettings.storedKeys)
        if let storeURL = SharedData.storeURL() {
            // Sources: the app container (0.5 and older) and, for development builds since step 0 of 0.6,
            // the group container (SwiftData's default location once the App Group exists).
            let sources = [SharedData.legacyStoreURL(), storeURL.deletingLastPathComponent().appending(path: "default.store")]
            do {
                for source in sources where try SharedDataMigration.migrateStore(from: source, to: storeURL) { break }
            } catch {
                usesLegacyStore = true
            }
        }
        let stores = SharedData.keychainStores()
        if let legacy = stores.legacy {
            SharedDataMigration.migrateSecrets(
                [
                    KeychainStore.Account.ankiWebUsername,
                    KeychainStore.Account.ankiWebPassword,
                    KeychainStore.Account.ankiWebSession,
                    KeychainStore.Account.openAIAPIKey,
                ],
                from: legacy,
                to: stores.shared
            )
        }
    }

    /// A database is already there, in the current or an older place: the app has been launched before.
    static var hasStore: Bool {
        let shared = SharedData.storeURL()
        let urls = [shared, shared?.deletingLastPathComponent().appending(path: "default.store"), SharedData.legacyStoreURL()]
        return urls.compactMap(\.self).contains { FileManager.default.fileExists(atPath: $0.path) }
    }

    /// The shared store; without the App Group (unsigned build) the default location.
    /// `createIfMissing: false` (the extension): never creates the store, so it cannot hide the old one from the
    /// app's migration; throws `StoreError.missing` until the app has created it.
    static func makeModelContainer(inMemory: Bool = false, createIfMissing: Bool = true) throws -> ModelContainer {
        let schema = Schema(modelTypes)
        let configuration: ModelConfiguration
        if inMemory {
            configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        } else if usesLegacyStore {
            configuration = ModelConfiguration(schema: schema, url: SharedData.legacyStoreURL())
        } else if let url = SharedData.storeURL() {
            if !createIfMissing, !FileManager.default.fileExists(atPath: url.path) { throw StoreError.missing }
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            configuration = ModelConfiguration(schema: schema, url: url)
        } else {
            configuration = ModelConfiguration(schema: schema)
        }
        return try ModelContainer(for: schema, configurations: [configuration])
    }
}
