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
        /// The profile the card goes to; `nil` when there is none for `foreign` (translation only).
        var profile: LanguageProfile?
        var foreign: Language
        /// `false`: base → foreign, `true`: foreign → base.
        var reversed: Bool
        var input: String
        var translation: Translation
        /// Index into `translation.options`: 0 is the model's first option. The list order never changes.
        var selectedIndex = 0
        /// Key of the history entry this result belongs to (to flag it when the card is added).
        var historyKey = ""
        /// The option last added to Anki from this result (or recorded in its history entry).
        var addedOption: Alternative?

        /// What the source card shows: for foreign input the model's correct spelling (`priwiet` → `привет`)
        /// once it has arrived, otherwise the input as typed.
        var displayedSource: String {
            reversed && !translation.sourceNormalized.isEmpty ? translation.sourceNormalized : input
        }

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
    /// The foreign language of the translation, chosen independently of profiles.
    private(set) var foreignLanguage: Language
    private(set) var result: Result?
    /// Note fields (editable before adding): the foreign text and its translation.
    var foreignText = ""
    var baseText = ""
    private(set) var duplicateStatus: DuplicateStatus = .checking
    /// A check is running. When the card changes (another option, edited text) the previous status stays on the
    /// screen meanwhile, so the banner and the button do not flicker; adding waits for the check.
    private(set) var isCheckingDuplicates = false
    private(set) var isTranslating = false
    private(set) var isAdding = false
    /// The selected option was just added: its fields are locked and the button offers a new translation.
    /// Choosing another option clears it, so that option can be added too.
    private(set) var hasAdded = false
    var errorMessage: String?
    /// Where finished translations are saved; `nil` (tests, previews) saves nothing.
    var history: (any HistoryRecording)?

    private let services: any AppServices
    /// Bumped by every new request and every reset: older streams stop touching the state.
    private var requestGeneration = 0
    private var streamTask: Task<Void, Never>?
    private var duplicateTask: Task<Void, Never>?
    private var checkGeneration = 0
    private var checkedForeignText = ""

    init(services: any AppServices, foreignLanguage: Language? = nil) {
        self.services = services
        self.foreignLanguage = foreignLanguage ?? .defaultForeign(base: services.baseLanguage)
    }

    var baseLanguage: Language { services.baseLanguage }

    var sourceLanguage: Language { reversed ? foreignLanguage : baseLanguage }
    var targetLanguage: Language { reversed ? baseLanguage : foreignLanguage }

    /// Translating needs only the text and a language: a profile is needed for adding, not for translating.
    var canTranslate: Bool {
        !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isTranslating
    }

    /// Chooses the foreign language: drops the current result (it belongs to the previous language), keeps the input.
    /// Returns `false` when ignored (a translation is running).
    @discardableResult
    func selectLanguage(_ language: Language) -> Bool {
        guard !isTranslating else { return false }
        if language != foreignLanguage {
            foreignLanguage = language
            resetResult()
        }
        return true
    }

    var canAdd: Bool {
        guard let result, result.profile != nil, !isAdding, !hasAdded else { return false }
        guard !foreignText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !baseText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        if isCheckingDuplicates { return false }
        if case .checking = duplicateStatus { return false }
        return true
    }

    func swapDirection() {
        guard !isTranslating else { return }
        reversed.toggle()
    }

    // MARK: Translating

    /// `profile`: the one for `foreignLanguage` (or `nil`: translation only, no duplicate check, no adding).
    func translate(using profile: LanguageProfile?) async {
        guard canTranslate else { return }
        isTranslating = true
        errorMessage = nil
        let source = sourceLanguage
        let target = targetLanguage
        let foreign = foreignLanguage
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
            await readStream(request, profile: profile, foreign: foreign, direction: direction, input: text, generation: generation)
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
        profile: LanguageProfile?,
        foreign: Language,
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
                    result = Result(
                        profile: profile,
                        foreign: foreign,
                        reversed: direction,
                        input: input,
                        translation: update,
                        historyKey: HistoryEntry.key(input: input, baseCode: baseLanguage.code, foreignCode: foreign.code, reversed: direction)
                    )
                    hasAdded = false
                    applyTranslationToFields()
                    // Do not wait for the description: the check needs only the card fields. Without a profile
                    // there is no deck to check.
                    if profile != nil { duplicateTask = Task { await checkDuplicates() } }
                }
            }
            // A cancelled iteration ends silently, and so does a service that stops early.
            guard generation == requestGeneration, !Task.isCancelled else { return }
            if !isComplete {
                reportFailure(TranslationError.malformedResponse, hasCardFields: hasCardFields)
            } else if let result {
                // Only a finished answer is worth keeping: a broken-off or failed one is not saved.
                history?.save(HistoryEntry(
                    input: result.input,
                    baseCode: baseLanguage.code,
                    foreignCode: result.foreign.code,
                    reversed: result.reversed,
                    translation: result.translation,
                    addedOption: result.addedOption
                ))
            }
        } catch {
            guard generation == requestGeneration, !Task.isCancelled, !(error is CancellationError) else { return }
            reportFailure(error, hasCardFields: hasCardFields)
        }
    }

    /// With the card fields already shown the result stays: only the description is missing.
    private func reportFailure(_ error: any Error, hasCardFields: Bool) {
        errorMessage = hasCardFields
            ? services.interfaceLanguage.text("Nie udało się pobrać pełnego opisu.")
            : ErrorMessage.text(for: error, in: services.interfaceLanguage)
    }

    /// Selects an option (0 is the first, then the alternatives in the model's order). The list keeps its order;
    /// only the selection and the card fields change. Not while the answer is still streaming: the list is still growing.
    /// After a stream that broke off, the options that did arrive can be chosen.
    /// After adding, another option can be chosen and added as one more card; the duplicate check then finds
    /// the cards already added (no separate list of added options).
    func selectOption(at index: Int) async {
        guard var current = result, !isTranslating,
              current.translation.options.indices.contains(index), index != current.selectedIndex else { return }
        let wasAdded = hasAdded
        hasAdded = false
        current.selectedIndex = index
        result = current
        applyTranslationToFields()
        // A broken-off answer has no history entry of its own: an older one of the same input keeps its choice.
        if current.translation.isComplete { history?.markSelected(key: current.historyKey, option: current.selected) }
        // Right after adding, the last status belongs to the added card: show "checking" instead of keeping it.
        if current.profile != nil { await checkDuplicates(keepingStatus: !wasAdded) }
    }

    /// Shows a translation from the history: no request to OpenAI, the duplicate check and the profile work as usual.
    /// Ignored for an entry of another base language (the screen shows the current base language).
    func open(_ entry: HistoryEntry, using profile: LanguageProfile?) async {
        guard entry.baseCode == baseLanguage.code else { return }
        resetResult()
        foreignLanguage = .with(code: entry.foreignCode)
        reversed = entry.reversed
        input = entry.input
        let opened = entry.opened
        result = Result(
            profile: profile,
            foreign: foreignLanguage,
            reversed: entry.reversed,
            input: entry.input,
            translation: opened.translation,
            selectedIndex: opened.selectedIndex,
            historyKey: entry.key,
            addedOption: entry.addedOption
        )
        applyTranslationToFields()
        if profile != nil { await checkDuplicates() }
    }

    /// A profile for the language appeared while its translation is on screen: the card can now be added.
    func attachProfile(_ profile: LanguageProfile) async {
        guard var current = result, current.profile == nil, !hasAdded,
              current.foreign.code == profile.languageCode else { return }
        current.profile = profile
        result = current
        await checkDuplicates()
    }

    /// Another deck (or note type) for the translation on screen: the translation, the chosen option and the edited
    /// fields stay, only the duplicate check runs again. A card just added can then go to the other deck too.
    func changeProfile(to profile: LanguageProfile) async {
        guard var current = result, !isAdding, current.profile != profile,
              current.foreign.code == profile.languageCode else { return }
        current.profile = profile
        result = current
        hasAdded = false
        await checkDuplicates()
    }

    /// After editing the note fields: recheck when the foreign text changed.
    func commitEdits() async {
        guard result?.profile != nil, !hasAdded, foreignText != checkedForeignText else { return }
        await checkDuplicates(keepingStatus: true)
    }

    /// Back to editing the source text: keeps the input, with foreign input replaced by its correct spelling.
    func editInput() {
        if let result { input = result.displayedSource }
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
        isCheckingDuplicates = false
        result = nil
        hasAdded = false
        errorMessage = nil
    }

    /// Messages on the screen are in the previous language: the error goes, a failed duplicate check runs again.
    func interfaceLanguageChanged() async {
        errorMessage = nil
        if case .unavailable = duplicateStatus { await checkDuplicates() }
    }

    // MARK: Duplicates and adding

    func checkDuplicates(keepingStatus: Bool = false) async {
        guard let result, let profile = result.profile else { return }
        checkGeneration += 1
        let generation = checkGeneration
        isCheckingDuplicates = true
        if !keepingStatus { duplicateStatus = .checking }
        checkedForeignText = foreignText
        do {
            let hits: [SearchHit]
            if let field = profile.mapping.foreignField {
                hits = try await services.ankiService().findDuplicates(
                    of: foreignText,
                    deck: profile.deckName,
                    fields: [field]
                )
            } else {
                hits = []
            }
            guard generation == checkGeneration else { return }
            isCheckingDuplicates = false
            duplicateStatus = hits.isEmpty ? .new : .duplicate(hits)
        } catch {
            guard generation == checkGeneration else { return }
            isCheckingDuplicates = false
            duplicateStatus = .unavailable(ErrorMessage.text(for: error, in: services.interfaceLanguage))
        }
    }

    func add() async {
        guard let result, let profile = result.profile, canAdd else { return }
        if foreignText != checkedForeignText {
            await checkDuplicates()
            // Edited text turned out to be a duplicate: let the user confirm with "Dodaj mimo to".
            if case .duplicate = duplicateStatus { return }
        }
        // The check takes a while: another history entry may be on the screen now, with its own card.
        guard canAdd, let current = self.result,
              current.historyKey == result.historyKey, current.profile == profile else { return }
        let option = current.selected
        isAdding = true
        errorMessage = nil
        defer { isAdding = false }
        let note = NewNote(
            notetypeID: profile.notetypeID,
            deckID: profile.deckID,
            fields: profile.mapping.values(foreign: foreignText, translation: baseText)
        )
        do {
            try await services.ankiService().addNote(note)
            hasAdded = true
            if self.result?.historyKey == result.historyKey { self.result?.addedOption = option }
            history?.markAdded(key: result.historyKey, option: option)
        } catch {
            errorMessage = ErrorMessage.text(for: error, in: services.interfaceLanguage)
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
