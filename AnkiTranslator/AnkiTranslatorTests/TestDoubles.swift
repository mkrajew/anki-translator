import AnkiCore
import Foundation
@testable import AnkiTranslator

final class FakeAnki: AnkiNoteService, @unchecked Sendable {
    var info = AddingInfo(
        notetypes: [AnkiNotetype(id: 1, name: "Language"), AnkiNotetype(id: 2, name: "Cloze"), AnkiNotetype(id: 3, name: "Basic")],
        decks: [AnkiDeck(id: 10, name: "Русский"), AnkiDeck(id: 11, name: "English")],
        currentDeckID: 11,
        currentNotetypeID: 1
    )
    var fields: [Int64: [String]] = [1: ["Foreign", "Polish"], 2: ["Text", "Back Extra"], 3: ["Front", "Back", "Notes"]]
    var duplicates: [SearchHit] = []
    var duplicateError: (any Error)?
    var addError: (any Error)?
    var loginError: (any Error)?
    private(set) var added: [NewNote] = []
    private(set) var duplicateQueries: [(text: String, deck: String, fields: [String])] = []

    func login() async throws { if let loginError { throw loginError } }
    func getInfoForAdding() async throws -> AddingInfo { info }
    func notetypeFields(notetypeID: Int64) async throws -> [String] { fields[notetypeID] ?? [] }
    func findDuplicates(of text: String, deck: String, fields: [String]) async throws -> [SearchHit] {
        duplicateQueries.append((text, deck, fields))
        if let duplicateError { throw duplicateError }
        return duplicates
    }
    func addNote(_ note: NewNote) async throws {
        if let addError { throw addError }
        added.append(note)
    }
}

final class FakeTranslator: TranslationService, @unchecked Sendable {
    var response = Translation(sourceNormalized: "lotnisko", translation: "аэропорт", alternatives: ["аэродром"])
    var error: (any Error)?
    private(set) var requests: [TranslationRequest] = []

    func translate(_ request: TranslationRequest) async throws -> Translation {
        requests.append(request)
        if let error { throw error }
        return response
    }
}

final class InMemorySecrets: SecretStore, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: String] = [:]
    func setString(_ value: String, for account: String) throws { lock.withLock { values[account] = value } }
    func string(for account: String) throws -> String? { lock.withLock { values[account] } }
    func remove(_ account: String) throws { lock.withLock { values[account] = nil } }
}

@MainActor
final class FakeServices: AppServices {
    var baseLanguage: Language = .polish
    let anki = FakeAnki()
    let translator = FakeTranslator()
    var translatorError: (any Error)?
    private(set) var savedKeys: [String] = []
    private(set) var signedIn: [AnkiWebCredentials] = []

    func makeTranslator() throws -> any TranslationService {
        if let translatorError { throw translatorError }
        return translator
    }
    func ankiService() throws -> any AnkiNoteService { anki }
    func signIn(_ credentials: AnkiWebCredentials) async throws {
        try await anki.login()
        signedIn.append(credentials)
    }
    var keyCheck: APIKeyCheck = .verified
    var saveKeyError: (any Error)?
    func saveAPIKey(_ key: String) async throws -> APIKeyCheck {
        guard !key.trimmingCharacters(in: .whitespaces).isEmpty else { throw TranslationError.missingAPIKey }
        if let saveKeyError { throw saveKeyError }
        savedKeys.append(key)
        return keyCheck
    }
}

extension LanguageProfile {
    static let russian = LanguageProfile(
        id: UUID(),
        languageCode: "ru",
        deckID: 10,
        deckName: "Русский",
        notetypeID: 1,
        notetypeName: "Language",
        mapping: FieldMapping(fieldNames: ["Foreign", "Polish"], foreignField: "Foreign", translationField: "Polish")
    )
}
