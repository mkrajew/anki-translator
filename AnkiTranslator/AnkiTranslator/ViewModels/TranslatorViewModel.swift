import AnkiCore
import Foundation
import Observation

/// Translator screen: input → translation → duplicate status → add to Anki (all on one screen).
@Observable
final class TranslatorViewModel {
    static let maxInputLength = 300

    enum DuplicateStatus: Equatable {
        case checking
        case new
        case duplicate([SearchHit])
        /// The check failed (e.g. HTTP 429); adding stays possible.
        case unavailable(String)
    }

    struct Result: Equatable {
        var profile: LanguageProfile
        /// `false`: base → foreign, `true`: foreign → base.
        var reversed: Bool
        var input: String
        var translation: Translation
    }

    var input = "" {
        didSet {
            if input.count > Self.maxInputLength { input = String(input.prefix(Self.maxInputLength)) }
        }
    }
    var reversed = false
    private(set) var result: Result?
    /// Note fields (editable before adding): the foreign text and its translation.
    var foreignText = ""
    var baseText = ""
    private(set) var duplicateStatus: DuplicateStatus = .checking
    private(set) var isTranslating = false
    private(set) var isAdding = false
    private(set) var hasAdded = false
    var errorMessage: String?

    private let services: any AppServices
    private var checkGeneration = 0
    private var checkedForeignText = ""

    init(services: any AppServices) {
        self.services = services
    }

    var baseLanguage: Language { services.baseLanguage }

    func sourceLanguage(for profile: LanguageProfile?) -> Language {
        reversed ? (profile?.language ?? baseLanguage) : baseLanguage
    }

    func targetLanguage(for profile: LanguageProfile?) -> Language {
        reversed ? baseLanguage : (profile?.language ?? baseLanguage)
    }

    func canTranslate(with profile: LanguageProfile?) -> Bool {
        profile != nil && !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isTranslating
    }

    var canAdd: Bool {
        guard result != nil, !isAdding, !hasAdded else { return false }
        guard !foreignText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !baseText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        if case .checking = duplicateStatus { return false }
        return true
    }

    func swapDirection() {
        guard !isTranslating else { return }
        reversed.toggle()
    }

    // MARK: Translating

    func translate(using profile: LanguageProfile?) async {
        guard let profile, canTranslate(with: profile) else { return }
        isTranslating = true
        errorMessage = nil
        defer { isTranslating = false }
        let source = sourceLanguage(for: profile)
        let target = targetLanguage(for: profile)
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        // The direction and the profile are fixed for this request; a reset meanwhile discards the answer.
        let direction = reversed
        checkGeneration += 1
        let generation = checkGeneration
        do {
            let translation = try await services.makeTranslator().translate(TranslationRequest(
                text: text,
                sourceLanguage: source.englishName,
                targetLanguage: target.englishName,
                baseLanguage: baseLanguage.englishName
            ))
            guard generation == checkGeneration else { return }
            result = Result(profile: profile, reversed: direction, input: text, translation: translation)
            hasAdded = false
            applyTranslationToFields()
        } catch {
            errorMessage = ErrorMessage.text(for: error)
            return
        }
        await checkDuplicates()
    }

    /// Makes `alternatives[index]` the translation (the previous one takes its place in the list).
    func selectAlternative(at index: Int) async {
        guard var current = result, !hasAdded, current.translation.alternatives.indices.contains(index) else { return }
        let chosen = current.translation.alternatives[index]
        current.translation.alternatives[index] = current.translation.translation
        current.translation.translation = chosen
        result = current
        applyTranslationToFields()
        await checkDuplicates()
    }

    /// After editing the note fields: recheck when the foreign text changed.
    func commitEdits() async {
        guard result != nil, !hasAdded, foreignText != checkedForeignText else { return }
        await checkDuplicates()
    }

    /// Back to editing the source text (keeps the input).
    func editInput() {
        resetResult()
    }

    func startNewTranslation() {
        input = ""
        resetResult()
    }

    func resetResult() {
        checkGeneration += 1
        result = nil
        hasAdded = false
        errorMessage = nil
    }

    // MARK: Duplicates and adding

    func checkDuplicates() async {
        guard let result else { return }
        checkGeneration += 1
        let generation = checkGeneration
        duplicateStatus = .checking
        checkedForeignText = foreignText
        do {
            let hits: [SearchHit]
            if let field = result.profile.mapping.foreignField {
                hits = try await services.ankiService().findDuplicates(
                    of: foreignText,
                    deck: result.profile.deckName,
                    fields: [field]
                )
            } else {
                hits = []
            }
            guard generation == checkGeneration else { return }
            duplicateStatus = hits.isEmpty ? .new : .duplicate(hits)
        } catch {
            guard generation == checkGeneration else { return }
            duplicateStatus = .unavailable(ErrorMessage.text(for: error))
        }
    }

    func add() async {
        guard let result, canAdd else { return }
        if foreignText != checkedForeignText {
            await checkDuplicates()
            // Edited text turned out to be a duplicate: let the user confirm with "Dodaj mimo to".
            if case .duplicate = duplicateStatus { return }
        }
        guard canAdd else { return }
        isAdding = true
        errorMessage = nil
        defer { isAdding = false }
        let profile = result.profile
        let note = NewNote(
            notetypeID: profile.notetypeID,
            deckID: profile.deckID,
            fields: profile.mapping.values(foreign: foreignText, translation: baseText)
        )
        do {
            try await services.ankiService().addNote(note)
            hasAdded = true
        } catch {
            errorMessage = ErrorMessage.text(for: error)
        }
    }

    private func applyTranslationToFields() {
        guard let result else { return }
        let translation = result.translation
        if result.reversed {
            foreignText = translation.sourceNormalized
            baseText = translation.translation
        } else {
            foreignText = translation.translation
            baseText = translation.sourceNormalized
        }
    }
}
