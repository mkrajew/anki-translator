import Foundation
import Testing
@testable import AnkiCore

struct SharedDataMigrationTests {
    private func suite() -> UserDefaults {
        UserDefaults(suiteName: "SharedDataMigrationTests-\(UUID())")!
    }

    @Test func defaultsAreCopiedOnceAndNewValuesWin() {
        let old = suite(), new = suite()
        old.set("de", forKey: "foreignLanguageCode")
        old.set("gpt", forKey: "openAIModel")
        old.set(true, forKey: "onboardingCompleted")
        new.set("terra", forKey: "openAIModel")

        let copied = SharedDataMigration.migrateDefaults(
            from: old, to: new, keys: ["foreignLanguageCode", "openAIModel", "onboardingCompleted", "missing"]
        )
        #expect(Set(copied) == ["foreignLanguageCode", "onboardingCompleted"])
        #expect(new.string(forKey: "foreignLanguageCode") == "de")
        #expect(new.string(forKey: "openAIModel") == "terra")
        #expect(new.bool(forKey: "onboardingCompleted"))

        // The second run changes nothing, even when the old values change.
        old.set("fr", forKey: "foreignLanguageCode")
        new.removeObject(forKey: "foreignLanguageCode")
        #expect(SharedDataMigration.migrateDefaults(from: old, to: new, keys: ["foreignLanguageCode"]).isEmpty)
        #expect(new.string(forKey: "foreignLanguageCode") == nil)
    }

    private func tempDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "store-\(UUID())")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func storeFilesAreCopiedAndTheOldOnesStay() throws {
        let directory = try tempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let old = directory.appending(path: "default.store")
        let new = directory.appending(path: "group/Library/Application Support/AnkiTranslator.store")
        try Data("main".utf8).write(to: old)
        try Data("wal".utf8).write(to: URL(fileURLWithPath: old.path + "-wal"))

        #expect(try SharedDataMigration.migrateStore(from: old, to: new))
        #expect(try Data(contentsOf: new) == Data("main".utf8))
        #expect(try Data(contentsOf: URL(fileURLWithPath: new.path + "-wal")) == Data("wal".utf8))
        #expect(!FileManager.default.fileExists(atPath: new.path + "-shm"))
        #expect(FileManager.default.fileExists(atPath: old.path))
        // No leftovers of the staging directory.
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: new.deletingLastPathComponent().path)
        #expect(leftovers.allSatisfy { !$0.hasPrefix(".migrating") })
    }

    @Test func existingNewStoreIsNeverOverwritten() throws {
        let directory = try tempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let old = directory.appending(path: "default.store")
        let new = directory.appending(path: "new.store")
        try Data("old".utf8).write(to: old)
        try Data("new".utf8).write(to: new)

        #expect(try !SharedDataMigration.migrateStore(from: old, to: new))
        #expect(try Data(contentsOf: new) == Data("new".utf8))
    }

    @Test func missingOldStoreIsNoError() throws {
        let directory = try tempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        #expect(try !SharedDataMigration.migrateStore(from: directory.appending(path: "none"), to: directory.appending(path: "new")))
        #expect(!FileManager.default.fileExists(atPath: directory.appending(path: "new").path))
    }

    @Test func secretsMoveAndTheOldCopyIsRemoved() {
        let old = MemorySecretStore(["a": "1", "b": "2", "c": "3"]), new = MemorySecretStore(["b": "new"])
        let moved = SharedDataMigration.migrateSecrets(["a", "b", "x"], from: old, to: new)
        #expect(Set(moved) == ["a", "b"])
        #expect(new.values == ["a": "1", "b": "new"])
        #expect(old.values == ["c": "3"])
    }

    @Test func secretsAreUntouchedWhenTheNewStoreCannotBeRead() {
        let old = MemorySecretStore(["a": "1"]), new = MemorySecretStore(["a": "newer"])
        new.failsOnRead = true
        #expect(SharedDataMigration.migrateSecrets(["a"], from: old, to: new).isEmpty)
        #expect(old.values == ["a": "1"])
        #expect(new.values == ["a": "newer"])
    }

    @Test func orphanJournalFilesDoNotBlockMigration() throws {
        let directory = try tempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let old = directory.appending(path: "default.store")
        let new = directory.appending(path: "new.store")
        try Data("main".utf8).write(to: old)
        try Data("stale".utf8).write(to: URL(fileURLWithPath: new.path + "-wal"))
        #expect(try SharedDataMigration.migrateStore(from: old, to: new))
        #expect(try Data(contentsOf: new) == Data("main".utf8))
        #expect(!FileManager.default.fileExists(atPath: new.path + "-wal"))
    }

    @Test func secretsStayInTheOldStoreWhenWritingFails() {
        let old = MemorySecretStore(["a": "1"]), new = MemorySecretStore([:])
        new.failsOnWrite = true
        #expect(SharedDataMigration.migrateSecrets(["a"], from: old, to: new).isEmpty)
        #expect(old.values == ["a": "1"])
    }
}

final class MemorySecretStore: SecretStore, @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String: String]
    var failsOnWrite = false
    var failsOnRead = false
    struct WriteFailed: Error {}

    init(_ values: [String: String]) { storage = values }
    var values: [String: String] { lock.withLock { storage } }
    func setString(_ value: String, for account: String) throws {
        if failsOnWrite { throw WriteFailed() }
        lock.withLock { storage[account] = value }
    }
    func string(for account: String) throws -> String? {
        if failsOnRead { throw WriteFailed() }
        return lock.withLock { storage[account] }
    }
    func remove(_ account: String) throws { lock.withLock { storage[account] = nil } }
}
