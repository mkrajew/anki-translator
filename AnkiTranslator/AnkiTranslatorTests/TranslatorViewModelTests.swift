import AnkiCore
import Foundation
import Testing
@testable import AnkiTranslator

@MainActor
struct TranslatorViewModelTests {
    let services = FakeServices()
    var viewModel: TranslatorViewModel

    init() {
        viewModel = TranslatorViewModel(services: services)
    }

    @Test func translatesBaseToForeignAndMarksNew() async {
        viewModel.input = "  lotnisko "
        await viewModel.translate(using: .russian)
        let request = services.translator.requests.first
        #expect(request?.text == "lotnisko")
        #expect(request?.sourceLanguage == "Polish")
        #expect(request?.targetLanguage == "Russian")
        #expect(request?.baseLanguage == "Polish")
        #expect(viewModel.foreignText == "аэропорт")
        #expect(viewModel.baseText == "lotnisko")
        #expect(viewModel.duplicateStatus == .new)
        #expect(services.anki.duplicateQueries.first?.text == "аэропорт")
        #expect(services.anki.duplicateQueries.first?.deck == "Русский")
        #expect(services.anki.duplicateQueries.first?.fields == ["Foreign"])
        #expect(viewModel.errorMessage == nil)
    }

    @Test func reversedDirectionPutsNormalizedSourceInForeignField() async {
        services.translator.response = Translation(sourceNormalized: "привет", translation: "cześć")
        viewModel.input = "priwiet"
        viewModel.swapDirection()
        await viewModel.translate(using: .russian)
        let request = services.translator.requests.first
        #expect(request?.sourceLanguage == "Russian")
        #expect(request?.targetLanguage == "Polish")
        #expect(viewModel.foreignText == "привет")
        #expect(viewModel.baseText == "cześć")
    }

    @Test func emptyInputDoesNothing() async {
        viewModel.input = "   "
        await viewModel.translate(using: .russian)
        #expect(services.translator.requests.isEmpty)
        #expect(viewModel.result == nil)
    }

    @Test func inputIsLimited() {
        viewModel.input = String(repeating: "a", count: 500)
        #expect(viewModel.input.count == TranslatorViewModel.maxInputLength)
    }

    @Test func reportsExistingNoteAsDuplicate() async {
        let hit = SearchHit(id: 5, joinedFields: "аэропорт / lotnisko")
        services.anki.duplicates = [hit]
        viewModel.input = "lotnisko"
        await viewModel.translate(using: .russian)
        #expect(viewModel.duplicateStatus == .duplicate([hit]))
        #expect(viewModel.canAdd)
    }

    @Test func selectingAlternativeSwapsTranslationAndRechecks() async {
        viewModel.input = "lotnisko"
        await viewModel.translate(using: .russian)
        await viewModel.selectAlternative(at: 0)
        #expect(viewModel.result?.translation.translation == "аэродром")
        #expect(viewModel.result?.translation.alternatives == ["аэропорт"])
        #expect(viewModel.foreignText == "аэродром")
        #expect(services.anki.duplicateQueries.map(\.text) == ["аэропорт", "аэродром"])
    }

    @Test func editedFieldsAreRecheckedOnlyWhenForeignTextChanged() async {
        viewModel.input = "lotnisko"
        await viewModel.translate(using: .russian)
        viewModel.baseText = "port lotniczy"
        await viewModel.commitEdits()
        #expect(services.anki.duplicateQueries.count == 1)
        viewModel.foreignText = "аэропорты"
        await viewModel.commitEdits()
        #expect(services.anki.duplicateQueries.count == 2)
    }

    @Test func addsNoteWithMappedFieldsInNotetypeOrder() async {
        var profile = LanguageProfile.russian
        profile.mapping = FieldMapping(fieldNames: ["Notes", "Polish", "Foreign"], foreignField: "Foreign", translationField: "Polish")
        viewModel.input = "lotnisko"
        await viewModel.translate(using: profile)
        viewModel.baseText = "lotnisko (edytowane)"
        await viewModel.add()
        let note = services.anki.added.first
        #expect(note?.fields == ["", "lotnisko (edytowane)", "аэропорт"])
        #expect(note?.deckID == 10)
        #expect(note?.notetypeID == 1)
        #expect(viewModel.hasAdded)
        #expect(!viewModel.canAdd)
    }

    @Test func addingAnyway_afterDuplicate() async {
        services.anki.duplicates = [SearchHit(id: 5, joinedFields: "аэропорт / lotnisko")]
        viewModel.input = "lotnisko"
        await viewModel.translate(using: .russian)
        await viewModel.add()
        #expect(services.anki.added.count == 1)
        await viewModel.add()
        #expect(services.anki.added.count == 1)
    }

    @Test func newTranslationAfterAddingClearsState() async {
        viewModel.input = "lotnisko"
        await viewModel.translate(using: .russian)
        await viewModel.add()
        viewModel.startNewTranslation()
        #expect(viewModel.result == nil)
        #expect(viewModel.input.isEmpty)
        #expect(!viewModel.hasAdded)
    }

    @Test func duplicateCheckFailureStillAllowsAdding() async {
        services.anki.duplicateError = AnkiWebError.rateLimited
        viewModel.input = "lotnisko"
        await viewModel.translate(using: .russian)
        #expect(viewModel.duplicateStatus == .unavailable("AnkiWeb ogranicza liczbę zapytań. Spróbuj za chwilę."))
        #expect(viewModel.canAdd)
    }

    @Test func addFailureShowsErrorAndAllowsRetry() async {
        services.anki.addError = URLError(.notConnectedToInternet)
        viewModel.input = "lotnisko"
        await viewModel.translate(using: .russian)
        await viewModel.add()
        #expect(viewModel.errorMessage == "Brak połączenia z internetem.")
        #expect(!viewModel.hasAdded)
        #expect(viewModel.canAdd)
    }

    @Test func translationErrorsAreShownInPolish() async {
        services.translator.error = TranslationError.invalidAPIKey
        viewModel.input = "lotnisko"
        await viewModel.translate(using: .russian)
        #expect(viewModel.errorMessage == "Nieprawidłowy klucz OpenAI. Sprawdź go w Ustawieniach.")
        #expect(viewModel.result == nil)
        #expect(!viewModel.isTranslating)
    }

    @Test func missingKeyIsReported() async {
        services.translatorError = TranslationError.missingAPIKey
        viewModel.input = "lotnisko"
        await viewModel.translate(using: .russian)
        #expect(viewModel.errorMessage == "Brak klucza OpenAI. Dodaj go w Ustawieniach.")
    }

    @Test func startNewTranslationWorksBeforeAdding() async {
        viewModel.input = "lotnisko"
        await viewModel.translate(using: .russian)
        #expect(viewModel.result != nil)
        viewModel.startNewTranslation()
        #expect(viewModel.result == nil)
        #expect(viewModel.input.isEmpty)
        #expect(!viewModel.hasAdded)
        #expect(viewModel.errorMessage == nil)
        #expect(services.anki.added.isEmpty)
    }

    @Test func staleDuplicateCheckIsDiscardedAfterReset() async {
        viewModel.input = "lotnisko"
        await viewModel.translate(using: .russian)
        viewModel.editInput()
        #expect(viewModel.result == nil)
        #expect(viewModel.input == "lotnisko")
    }

    @Test func addAfterEditingForeignTextRechecksDuplicates() async {
        viewModel.input = "lotnisko"
        await viewModel.translate(using: .russian)
        services.anki.duplicates = [SearchHit(id: 7, joinedFields: "аэропорты / lotniska")]
        viewModel.foreignText = "аэропорты"
        await viewModel.add()
        #expect(services.anki.added.isEmpty)
        #expect(viewModel.duplicateStatus == .duplicate(services.anki.duplicates))
        await viewModel.add()
        #expect(services.anki.added.count == 1)
    }

    @Test func emptyFieldsCannotBeAdded() async {
        viewModel.input = "lotnisko"
        await viewModel.translate(using: .russian)
        viewModel.baseText = "  "
        #expect(!viewModel.canAdd)
    }

    @Test func resultKeepsRequestDirection() async {
        // Direction is captured at the start of the request, so the result keeps it.
        viewModel.input = "lotnisko"
        await viewModel.translate(using: .russian)
        #expect(viewModel.result?.reversed == false)
    }
}
