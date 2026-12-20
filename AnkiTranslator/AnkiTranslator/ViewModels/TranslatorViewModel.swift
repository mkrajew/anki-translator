import AnkiCore
import Foundation
import Observation

/// Translator screen: input → translation → duplicate status → add to Anki (all on one screen).
/// The answer streams in: the result appears as soon as the card fields (`source_normalized`, `translation`)
/// are complete and the duplicate check starts then; the description and the rest fill in later.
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
        /// Index into `translation.options`: 0 is the model's first option. The list order never changes.
        var selectedIndex = 0

        /// The option that goes on the card.
        var selected: Alternative {
            let options = translation.options
            return options.indices.contains(selectedIndex) ? options[selectedIndex] : options[0]
        }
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
    /// Bumped by every new request and every reset: older streams stop touching the state.
    private var requestGeneration = 0
    private var streamTask: Task<Void, Never>?
    private var duplicateTask: Task<Void, Never>?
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
        let source = sourceLanguage(for: profile)
        let target = targetLanguage(for: profile)
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        // The direction and the profile are fixed for this request; a reset meanwhile discards the answer.
        let direction = reversed
        requestGeneration += 1
        let generation = requestGeneration
        checkGeneration += 1
        duplicateTask = nil
        defer { if generation == requestGeneration { isTranslating = false } }
        let request = TranslationRequest(
            text: text,
            sourceLanguage: source.englishName,
            targetLanguage: target.englishName,
            baseLanguage: baseLanguage.englishName
        )
        // The stream is read in its own task so a reset can cancel it (and with it the HTTP request) at once.
        let reader = Task {
            await readStream(request, profile: profile, direction: direction, input: text, generation: generation)
        }
        streamTask = reader
        await reader.value
        guard generation == requestGeneration else { return }
        isTranslating = false
        await duplicateTask?.value
    }

    /// Reads the answer stream: the result appears with the card fields and the duplicate check starts then.
    private func readStream(
        _ request: TranslationRequest,
        profile: LanguageProfile,
        direction: Bool,
        input: String,
        generation: Int
    ) async {
        var hasCardFields = false
        var isComplete = false
        do {
            for try await update in try services.makeTranslator().translateStream(request) {
                guard generation == requestGeneration else { return }
                isComplete = update.isComplete
                if hasCardFields {
                    result?.translation = update
                } else if update.cardFieldsReady {
                    hasCardFields = true
                    result = Result(profile: profile, reversed: direction, input: input, translation: update)
                    hasAdded = false
                    applyTranslationToFields()
                    // Do not wait for the description: the check needs only the card fields.
                    duplicateTask = Task { await checkDuplicates() }
                }
            }
            // A cancelled iteration ends silently, and so does a service that stops early.
            guard generation == requestGeneration, !Task.isCancelled else { return }
            if !isComplete { reportFailure(TranslationError.malformedResponse, hasCardFields: hasCardFields) }
        } catch {
            guard generation == requestGeneration, !Task.isCancelled, !(error is CancellationError) else { return }
            reportFailure(error, hasCardFields: hasCardFields)
        }
    }

    /// With the card fields already shown the result stays: only the description is missing.
    private func reportFailure(_ error: any Error, hasCardFields: Bool) {
        errorMessage = hasCardFields
            ? String(localized: "Nie udało się pobrać pełnego opisu.")
            : ErrorMessage.text(for: error)
    }

    /// Selects an option (0 is the first, then the alternatives in the model's order). The list keeps its order;
    /// only the selection and the card fields change. Not while the answer is still streaming: the list is still growing.
    /// After a stream that broke off, the options that did arrive can be chosen.
    func selectOption(at index: Int) async {
        guard var current = result, !hasAdded, !isTranslating,
              current.translation.options.indices.contains(index), index != current.selectedIndex else { return }
        current.selectedIndex = index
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
        requestGeneration += 1
        streamTask?.cancel()
        isTranslating = false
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

    /// The card follows the selected option: its word and, for a base-language input, its own source text
    /// ("kasa, forsa"); an option without one keeps the common source text.
    private func applyTranslationToFields() {
        guard let result else { return }
        let option = result.selected
        let source = option.source.isEmpty ? result.translation.sourceNormalized : option.source
        if result.reversed {
            foreignText = source
            baseText = option.text
        } else {
            foreignText = option.text
            baseText = source
        }
    }
}
