import Foundation
import Testing
@testable import AnkiCore

struct KeychainStoreTests {
    /// Unique service per test so runs never touch the app's items.
    let store = KeychainStore(service: "AnkiCoreTests.\(UUID().uuidString)")

    @Test func setReadUpdateRemove() throws {
        let account = KeychainStore.Account.openAIAPIKey
        defer { try? store.remove(account) }

        #expect(try store.string(for: account) == nil)
        try store.setString("sk-first", for: account)
        #expect(try store.string(for: account) == "sk-first")
        try store.setString("sk-second", for: account)
        #expect(try store.string(for: account) == "sk-second")
        try store.remove(account)
        #expect(try store.string(for: account) == nil)
    }

    @Test func removingMissingItemIsNoError() throws {
        try store.remove("missing")
    }

    @Test func accountsAreIndependentAndSessionRoundTrips() throws {
        defer {
            try? store.remove(KeychainStore.Account.ankiWebPassword)
            try? store.remove(KeychainStore.Account.ankiWebSession)
        }
        var session = AnkiWebSession()
        session.store([HTTPCookieValue(name: "ankiweb", value: "jwt", domain: ".ankiweb.net")], from: URL(string: "https://ankiweb.net")!)

        try store.setString("hasło-ąę", for: KeychainStore.Account.ankiWebPassword)
        try store.setData(try JSONEncoder().encode(session), for: KeychainStore.Account.ankiWebSession)

        #expect(try store.string(for: KeychainStore.Account.ankiWebPassword) == "hasło-ąę")
        let data = try #require(try store.data(for: KeychainStore.Account.ankiWebSession))
        #expect(try JSONDecoder().decode(AnkiWebSession.self, from: data) == session)
    }
}
