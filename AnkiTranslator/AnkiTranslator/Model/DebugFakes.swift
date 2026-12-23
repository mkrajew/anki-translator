#if DEBUG
import AnkiCore
import Foundation
import SwiftData

/// Offline fakes for walking through the UI in the simulator without real accounts (`-FakeServices`).
enum DebugFakes {
    /// `-FakeReady` (with `-FakeServices`): signed in, with a profile and some history, to get straight to the screens.
    static var isReady: Bool { ProcessInfo.processInfo.arguments.contains("-FakeReady") }

    /// `-FakeInput <text>`: translates the text right after the start.
    static var initialInput: String? {
        AppEnvironment.usesFakeServices ? UserDefaults.standard.string(forKey: "FakeInput") : nil
    }

    static func seed(_ context: ModelContext) {
        guard isReady else { return }
        let mapping = FieldMapping(fieldNames: ["Foreign", "Polish"], foreignField: "Foreign", translationField: "Polish")
        for (index, deck) in [("ru", "Русский"), ("ru", "Slang::Русский"), ("en", "English")].enumerated() {
            let profile = LanguageProfile(
                id: UUID(), languageCode: deck.0, deckID: Int64(10 + index), deckName: deck.1,
                notetypeID: 1, notetypeName: "Language", mapping: mapping
            )
            context.insert(ProfileRecord(profile, createdAt: Date(timeIntervalSince1970: Double(index))))
        }
        let history: [(input: String, answer: String, normalized: String, reversed: Bool, added: Bool)] = [
            ("zamek w bluzie", "молния", "zamek, w ubraniu", false, true),
            ("priwiet", "cześć", "привет", true, false),
            ("Gdzie jest najbliższa apteka?", "Где ближайшая аптека?", "Gdzie jest najbliższa apteka?", false, true),
            ("odloty w sensie lotniska", "вылеты", "odloty, lotnisko", false, false),
            ("hajs", "бабки", "hajs", false, false),
        ]
        for (index, item) in history.enumerated() {
            let entry = HistoryEntry(
                input: item.input, baseCode: "pl", foreignCode: "ru", reversed: item.reversed,
                translation: Translation(sourceNormalized: item.normalized, translation: item.answer),
                addedToAnki: item.added, date: .now.addingTimeInterval(-Double(index * index) * 40_000 - 600)
            )
            if let record = HistoryRecord(entry) { context.insert(record) }
        }
        try? context.save()
    }

    static func makeEnvironment() -> AppEnvironment {
        let defaults = UserDefaults(suiteName: "FakeServices") ?? .standard
        defaults.removePersistentDomain(forName: "FakeServices")
        let secrets = InMemorySecrets()
        if isReady {
            try? secrets.setString("ola@example.com", for: KeychainStore.Account.ankiWebUsername)
            try? secrets.setString("fake", for: KeychainStore.Account.ankiWebPassword)
            try? secrets.setString("sk-fakeQk2A", for: KeychainStore.Account.openAIAPIKey)
        }
        return AppEnvironment(
            settings: AppSettings(defaults: defaults),
            secrets: secrets,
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
            if request.text.lowercased().hasPrefix("kasa") {
                return Translation(
                    sourceNormalized: "kasa, w sklepie",
                    translation: "касса",
                    meaning: "kasa w sklepie, na dworcu",
                    alternatives: [
                        Alternative(text: "деньги", source: "kasa, pieniądze", meaning: "pieniądze, neutralnie"),
                        Alternative(text: "бабки", source: "kasa, pieniądze", meaning: "potocznie: kasa, hajs"),
                        Alternative(text: "бабло", source: "kasa, pieniądze", meaning: "slang: kasa, szmal"),
                        Alternative(text: "сейф", source: "kasa, pancerna", meaning: "kasa pancerna"),
                        Alternative(text: "билетная касса", source: "kasa, biletowa", meaning: "kasa biletowa"),
                    ],
                    examples: [
                        Example(text: "Где находится касса?", translation: "Gdzie jest kasa?"),
                        Example(text: "У меня нет бабок.", translation: "Nie mam kasy."),
                    ]
                )
            }
            if request.text.lowercased().hasPrefix("spoko") {
                return Translation(
                    sourceNormalized: "spoko",
                    translation: "нормально",
                    meaning: "w porządku, spoko",
                    alternatives: [
                        Alternative(text: "здравствуйте", meaning: "długie słowo do testu"),
                        Alternative(text: "достопримечательность", meaning: "bardzo długie słowo do testu"),
                        Alternative(text: "всё в порядке", meaning: "neutralnie: wszystko w porządku"),
                    ],
                    examples: [Example(text: "Всё нормально.", translation: "Wszystko spoko.")],
                    notes: [TranslationNote(label: "Uwaga", text: "«Нормально» to w rosyjskim także odpowiedź na „jak leci?”.")]
                )
            }
            if request.text.count > 25 {
                return Translation(
                    sourceNormalized: request.text,
                    translation: "Извините, вы не подскажете, где здесь находится ближайшая аптека?"
                )
            }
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
