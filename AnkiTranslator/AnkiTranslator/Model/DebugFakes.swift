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
            makeTranslationService: { _, _, _ in FakeTranslator() }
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
        func createDeck(name: String) async throws -> AnkiDeck {
            try await Task.sleep(for: .milliseconds(300))
            return AnkiDeck(id: 99, name: name)
        }
    }

    /// Streams the answer in stages (card fields first), like the real service.
    struct FakeTranslator: TranslationService {
        func translate(_ request: TranslationRequest) async throws -> Translation {
            try await Task.sleep(for: .milliseconds(600))
            return answer(for: request)
        }

        func translateStream(_ request: TranslationRequest) -> AsyncThrowingStream<Translation, any Error> {
            let full = answer(for: request)
            return AsyncThrowingStream { continuation in
                let task = Task {
                    do {
                        var state = Translation()
                        try await Task.sleep(for: .milliseconds(500))
                        state.sourceNormalized = full.sourceNormalized
                        state.translation = full.translation
                        continuation.yield(state)
                        try await Task.sleep(for: .milliseconds(350))
                        state.meaning = full.meaning
                        continuation.yield(state)
                        for alternative in full.alternatives {
                            try await Task.sleep(for: .milliseconds(250))
                            state.alternatives.append(alternative)
                            continuation.yield(state)
                        }
                        for example in full.examples {
                            try await Task.sleep(for: .milliseconds(250))
                            state.examples.append(example)
                            continuation.yield(state)
                        }
                        for note in full.notes {
                            try await Task.sleep(for: .milliseconds(250))
                            state.notes.append(note)
                            continuation.yield(state)
                        }
                        state.isComplete = true
                        continuation.yield(state)
                        continuation.finish()
                    } catch {
                        continuation.finish(throwing: error)
                    }
                }
                continuation.onTermination = { _ in task.cancel() }
            }
        }

        private func answer(for request: TranslationRequest) -> Translation {
            if request.sourceLanguage == "Polish" {
                return Translation(
                    sourceNormalized: request.text,
                    translation: "привет",
                    meaning: "potocznie: cześć, hej",
                    alternatives: [
                        Alternative(text: "здравствуйте", meaning: "formalnie: dzień dobry"),
                        Alternative(text: "салют", meaning: "potocznie, z dawnego „salut”: cześć"),
                    ],
                    examples: [Example(text: "Привет, как дела?", translation: "Cześć, jak się masz?")],
                    notes: [TranslationNote(label: "Rejestr", text: "Do osób, z którymi jesteś na „ty”.")]
                )
            }
            return Translation(
                sourceNormalized: "привет",
                translation: "cześć",
                meaning: "Nieformalne powitanie",
                alternatives: [Alternative(text: "witaj", meaning: "nieco uroczyściej")],
                examples: [Example(text: "Привет, Аня!", translation: "Cześć, Aniu!")],
                notes: [TranslationNote(label: "Uwaga", text: "Formalnie: здравствуйте.")]
            )
        }
    }
}
#endif
