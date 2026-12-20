import Foundation

/// What the UI needs from AnkiWeb; `AnkiWebClient` is the production implementation,
/// view-model tests use fakes.
public protocol AnkiNoteService: Sendable {
    func login() async throws
    func getInfoForAdding() async throws -> AddingInfo
    func notetypeFields(notetypeID: Int64) async throws -> [String]
    func findDuplicates(of text: String, deck: String, fields: [String]) async throws -> [SearchHit]
    func addNote(_ note: NewNote) async throws
    /// Creates a deck (an existing name returns that deck).
    func createDeck(name: String) async throws -> AnkiDeck
}

extension AnkiWebClient: AnkiNoteService {}

/// Secret storage (Keychain in the app, in memory in tests).
public protocol SecretStore: Sendable {
    func setString(_ value: String, for account: String) throws
    func string(for account: String) throws -> String?
    func remove(_ account: String) throws
}

extension KeychainStore: SecretStore {}
