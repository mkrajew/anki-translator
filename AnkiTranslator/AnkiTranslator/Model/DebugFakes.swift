#if DEBUG
import AnkiCore
import Foundation

/// Offline fakes for walking through the UI in the simulator without real accounts (`-FakeServices`).
enum DebugFakes {
    static func makeEnvironment() -> AppEnvironment {
        let defaults = UserDefaults(suiteName: "FakeServices") ?? .standard
        defaults.removePersistentDomain(forName: "FakeServices")
        return AppEnvironment(
            settings: AppSettings(defaults: defaults),
            secrets: InMemorySecrets(),
            makeAnkiService: { _, _, _ in FakeAnki() },
            makeTranslationService: { _, _ in FakeTranslator() }
        )
    }

    final class InMemorySecrets: SecretStore, @unchecked Sendable {
        private let lock = NSLock()
        private var values: [String: String] = [:]
        func setString(_ value: String, for account: String) throws { lock.withLock { values[account] = value } }
        func string(for account: String) throws -> String? { lock.withLock { values[account] } }
        func remove(_ account: String) throws { lock.withLock { values[account] = nil } }
    }

    final class FakeAnki: AnkiNoteService, @unchecked Sendable {
        func login() async throws {}
        func getInfoForAdding() async throws -> AddingInfo {
            AddingInfo(
                notetypes: [AnkiNotetype(id: 1, name: "Language"), AnkiNotetype(id: 2, name: "Cloze")],
                decks: [AnkiDeck(id: 10, name: "Русский"), AnkiDeck(id: 11, name: "English"), AnkiDeck(id: 12, name: "_tmp_test")],
                currentDeckID: 10,
                currentNotetypeID: 1
            )
        }
        func notetypeFields(notetypeID: Int64) async throws -> [String] {
            notetypeID == 1 ? ["Foreign", "Polish"] : ["Text", "Back Extra"]
        }
        func findDuplicates(of text: String, deck: String, fields: [String]) async throws -> [SearchHit] {
            try await Task.sleep(for: .milliseconds(400))
            return DuplicateDetector.isMatch(text, "привет") ? [SearchHit(id: 1, joinedFields: "привет / cześć")] : []
        }
        func addNote(_ note: NewNote) async throws {
            try await Task.sleep(for: .milliseconds(400))
        }
    }

    struct FakeTranslator: TranslationService {
        func translate(_ request: TranslationRequest) async throws -> Translation {
            try await Task.sleep(for: .milliseconds(600))
            if request.sourceLanguage == "Polish" {
                return Translation(sourceNormalized: request.text, translation: "привет", alternatives: ["здравствуйте", "салют"])
            }
            return Translation(sourceNormalized: "привет", translation: "cześć", alternatives: ["witaj"])
        }
    }
}
#endif
