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
    /// Runs once, inside the next duplicate check: what the user does while it is in flight.
    var duringDuplicateCheck: (@Sendable () async -> Void)?

    func login() async throws { if let loginError { throw loginError } }
    func getInfoForAdding() async throws -> AddingInfo { info }
    func notetypeFields(notetypeID: Int64) async throws -> [String] { fields[notetypeID] ?? [] }
    func findDuplicates(of text: String, deck: String, fields: [String]) async throws -> [SearchHit] {
        duplicateQueries.append((text, deck, fields))
        if let during = duringDuplicateCheck {
            duringDuplicateCheck = nil
            await during()
        }
        if let duplicateError { throw duplicateError }
        return duplicates
    }
    func addNote(_ note: NewNote) async throws {
        if let addError { throw addError }
        added.append(note)
    }
    var createDeckError: (any Error)?
    private(set) var createdDecks: [String] = []
    func createDeck(name: String) async throws -> AnkiDeck {
        if let createDeckError { throw createDeckError }
        createdDecks.append(name)
        if let existing = info.decks.first(where: { $0.name == name }) { return existing }
        let deck = AnkiDeck(id: Int64(100 + createdDecks.count), name: name)
        info.decks.append(deck)
        return deck
    }
}

final class FakeTranslator: TranslationService, @unchecked Sendable {
    var response = Translation(
        sourceNormalized: "lotnisko",
        translation: "аэропорт",
        meaning: "Miejsce startów i lądowań samolotów",
        alternatives: [Alternative(text: "аэродром", meaning: "teren do lotów, mniejszy")],
        examples: [Example(text: "Я еду в аэропорт.", translation: "Jadę na lotnisko.")],
        notes: [TranslationNote(label: "Akcent", text: "аэропОрт")]
    )
    var error: (any Error)?
    /// When set, `translateStream` yields these states (the last one gets `isComplete`) instead of `response`.
    var states: [Translation]?
    /// Error thrown by the stream after `states`.
    var streamError: (any Error)?
    /// The stream ends without an `isComplete` update (a misbehaving service).
    var leavesIncomplete = false
    /// `true`: the stream stays open until the test drives `continuation`.
    var isControlled = false
    private(set) var continuation: AsyncThrowingStream<Translation, any Error>.Continuation?
    private(set) var requests: [TranslationRequest] = []

    func translate(_ request: TranslationRequest) async throws -> Translation {
        requests.append(request)
        if let error { throw error }
        return response
    }

    func translateStream(_ request: TranslationRequest) -> AsyncThrowingStream<Translation, any Error> {
        if isControlled {
            requests.append(request)
            return AsyncThrowingStream { continuation = $0 }
        }
        guard states != nil || streamError != nil else {
            return AsyncThrowingStream { continuation in
                let task = Task {
                    do {
                        var result = try await translate(request)
                        result.isComplete = true
                        continuation.yield(result)
                        continuation.finish()
                    } catch {
                        continuation.finish(throwing: error)
                    }
                }
                continuation.onTermination = { _ in task.cancel() }
            }
        }
        requests.append(request)
        let states = states ?? [], streamError = streamError
        return AsyncThrowingStream { continuation in
            for (index, state) in states.enumerated() {
                var state = state
                state.isComplete = streamError == nil && !leavesIncomplete && index == states.count - 1
                continuation.yield(state)
            }
            continuation.finish(throwing: streamError)
        }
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

@MainActor
final class FakeHistory: HistoryRecording {
    private(set) var saved: [HistoryEntry] = []
    private(set) var added: [(key: String, option: String)] = []
    private(set) var selected: [(key: String, option: String)] = []
    func save(_ entry: HistoryEntry) { saved.append(entry) }
    func markSelected(key: String, option: Alternative) { selected.append((key, option.text)) }
    func markAdded(key: String, option: Alternative) { added.append((key, option.text)) }
}

@MainActor
final class FakeSynthesizer: SpeechSynthesizing {
    var onFinish: (@MainActor () -> Void)?
    var languagesWithVoice: Set<String> = ["ru"]
    private(set) var spoken: [(text: String, language: String)] = []
    private(set) var stopCount = 0
    func hasVoice(for languageCode: String) -> Bool { languagesWithVoice.contains(languageCode) }
    func speak(_ text: String, languageCode: String) { spoken.append((text, languageCode)) }
    func stop() { stopCount += 1 }
    /// The engine reaching the end of the utterance.
    func finish() { onFinish?() }
}
