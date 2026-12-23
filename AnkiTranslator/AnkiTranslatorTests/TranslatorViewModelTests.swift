import AnkiCore
import Foundation
import Testing
@testable import AnkiTranslator

@MainActor
struct TranslatorViewModelTests {
    let services = FakeServices()
    var viewModel: TranslatorViewModel

    init() {
        viewModel = TranslatorViewModel(services: services, foreignLanguage: .with(code: "ru"))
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
        services.translator.response = Translation(sourceNormalized: "привет", translation: "cześć", meaning: "Powitanie")
        viewModel.input = "priwiet"
        viewModel.swapDirection()
        await viewModel.translate(using: .russian)
        let request = services.translator.requests.first
        #expect(request?.sourceLanguage == "Russian")
        #expect(request?.targetLanguage == "Polish")
        #expect(viewModel.foreignText == "привет")
        #expect(viewModel.baseText == "cześć")
    }

    @Test func foreignInputShowsAndEditsCorrectSpelling() async {
        services.translator.response = Translation(sourceNormalized: "привет", translation: "cześć")
        viewModel.input = "priwiet"
        viewModel.swapDirection()
        await viewModel.translate(using: .russian)
        #expect(viewModel.result?.displayedSource == "привет")
        viewModel.editInput()
        #expect(viewModel.input == "привет")
    }

    @Test func baseInputShowsAndEditsTypedText() async {
        services.translator.response = Translation(sourceNormalized: "zamek, w ubraniu", translation: "молния")
        viewModel.input = "zamek w bluzie"
        await viewModel.translate(using: .russian)
        #expect(viewModel.result?.displayedSource == "zamek w bluzie")
        viewModel.editInput()
        #expect(viewModel.input == "zamek w bluzie")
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

    @Test func selectingAnOptionKeepsTheListOrderAndRechecks() async {
        viewModel.input = "lotnisko"
        await viewModel.translate(using: .russian)
        let optionsBefore = viewModel.result?.translation.options
        #expect(viewModel.result?.selected.text == "аэропорт")
        await viewModel.selectOption(at: 1)
        // Only the selection moves; the list itself is untouched.
        #expect(viewModel.result?.translation.options == optionsBefore)
        #expect(viewModel.result?.selectedIndex == 1)
        #expect(viewModel.result?.selected.text == "аэродром")
        #expect(viewModel.foreignText == "аэродром")
        #expect(services.anki.duplicateQueries.map(\.text) == ["аэропорт", "аэродром"])
        // Back to the first option.
        await viewModel.selectOption(at: 0)
        #expect(viewModel.foreignText == "аэропорт")
        #expect(viewModel.result?.translation.options == optionsBefore)
    }

    @Test func selectingTheSelectedOptionOrOutOfRangeDoesNothing() async {
        viewModel.input = "lotnisko"
        await viewModel.translate(using: .russian)
        await viewModel.selectOption(at: 0)
        await viewModel.selectOption(at: 7)
        #expect(viewModel.result?.selectedIndex == 0)
        #expect(services.anki.duplicateQueries.count == 1)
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

    @Test func anotherOptionCanBeAddedAfterAdding() async {
        viewModel.input = "lotnisko"
        await viewModel.translate(using: .russian)
        await viewModel.add()
        #expect(viewModel.hasAdded)
        await viewModel.selectOption(at: 1)
        #expect(!viewModel.hasAdded)
        #expect(viewModel.foreignText == "аэродром")
        #expect(viewModel.canAdd)
        await viewModel.add()
        #expect(services.anki.added.last?.fields.contains("аэродром") == true)
        #expect(services.anki.added.count == 2)
        #expect(viewModel.hasAdded)
    }

    @Test func backToAddedOptionShowsDuplicate() async {
        viewModel.input = "lotnisko"
        await viewModel.translate(using: .russian)
        await viewModel.add()
        await viewModel.selectOption(at: 1)
        services.anki.duplicates = [SearchHit(id: 9, joinedFields: "аэропорт / lotnisko")]
        await viewModel.selectOption(at: 0)
        #expect(viewModel.duplicateStatus == .duplicate(services.anki.duplicates))
        #expect(!viewModel.hasAdded)
        #expect(viewModel.canAdd)
        viewModel.startNewTranslation()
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

    @Test func selectingAnOptionChangesTheCardSourceTextToo() async {
        // PL → RU: the Polish side of the card carries the sense of the chosen Russian option.
        services.translator.response = Translation(
            sourceNormalized: "kasa, w sklepie", translation: "касса", meaning: "kasa sklepowa",
            alternatives: [
                Alternative(text: "бабки", source: "kasa, pieniądze", meaning: "potocznie: kasa"),
                Alternative(text: "деньги", source: "", meaning: "pieniądze"),
            ]
        )
        viewModel.input = "kasa"
        await viewModel.translate(using: .russian)
        #expect(viewModel.baseText == "kasa, w sklepie")
        await viewModel.selectOption(at: 1)
        #expect(viewModel.foreignText == "бабки")
        #expect(viewModel.baseText == "kasa, pieniądze")
        // Back to the first option: its source text returns with it.
        await viewModel.selectOption(at: 0)
        #expect(viewModel.foreignText == "касса")
        #expect(viewModel.baseText == "kasa, w sklepie")
        // An option without its own source text uses the common one.
        await viewModel.selectOption(at: 2)
        #expect(viewModel.foreignText == "деньги")
        #expect(viewModel.baseText == "kasa, w sklepie")
    }

    // MARK: Streaming

    private func waitUntil(_ condition: () -> Bool) async {
        for _ in 0..<200 where !condition() { try? await Task.sleep(for: .milliseconds(10)) }
    }

    @Test func resultHoldsFullDescription() async {
        viewModel.input = "lotnisko"
        await viewModel.translate(using: .russian)
        let translation = viewModel.result?.translation
        #expect(translation?.isComplete == true)
        #expect(translation?.meaning == "Miejsce startów i lądowań samolotów")
        #expect(translation?.examples.first?.text == "Я еду в аэропорт.")
        #expect(translation?.notes.first?.label == "Akcent")
        #expect(!viewModel.isTranslating)
    }

    @Test func cardFieldsAndDuplicateCheckDoNotWaitForTheEndOfTheStream() async throws {
        services.translator.isControlled = true
        viewModel.input = "lotnisko"
        let translation = Task { await viewModel.translate(using: .russian) }
        await waitUntil { services.translator.continuation != nil }
        let stream = try #require(services.translator.continuation)

        // Only the source has arrived: no result yet, no check.
        stream.yield(Translation(sourceNormalized: "lotnisko"))
        await Task.yield()
        #expect(viewModel.result == nil)
        #expect(services.anki.duplicateQueries.isEmpty)
        #expect(viewModel.isTranslating)

        // Card fields complete → result, note fields and the duplicate check, while the stream is still open.
        stream.yield(Translation(sourceNormalized: "lotnisko", translation: "аэропорт"))
        await waitUntil { viewModel.duplicateStatus == .new }
        #expect(viewModel.isTranslating)
        #expect(viewModel.result?.translation.meaning == "")
        #expect(viewModel.foreignText == "аэропорт")
        #expect(viewModel.baseText == "lotnisko")
        #expect(services.anki.duplicateQueries.map(\.text) == ["аэропорт"])
        #expect(viewModel.canAdd)

        // The description fills in; an edit of the note fields made meanwhile is kept.
        viewModel.baseText = "port lotniczy"
        stream.yield(Translation(
            sourceNormalized: "lotnisko", translation: "аэропорт", meaning: "Miejsce startów samolotów",
            alternatives: [Alternative(text: "аэродром", meaning: "teren do lotów")]
        ))
        await waitUntil { viewModel.result?.translation.meaning.isEmpty == false }
        #expect(viewModel.baseText == "port lotniczy")
        #expect(viewModel.isTranslating)
        // Choosing an alternative waits for the end of the stream (the list is still growing).
        await viewModel.selectOption(at: 1)
        #expect(viewModel.result?.selectedIndex == 0)

        var last = viewModel.result?.translation ?? Translation()
        last.isComplete = true
        stream.yield(last)
        stream.finish()
        await translation.value
        #expect(!viewModel.isTranslating)
        #expect(viewModel.result?.translation.isComplete == true)
        #expect(services.anki.duplicateQueries.count == 1)
    }

    @Test func streamedUpdatesGrowTheResult() async {
        let card = Translation(sourceNormalized: "lotnisko", translation: "аэропорт")
        var withMeaning = card
        withMeaning.meaning = "Miejsce startów"
        var withExample = withMeaning
        withExample.examples = [Example(text: "Я еду в аэропорт.", translation: "Jadę na lotnisko.")]
        services.translator.states = [Translation(sourceNormalized: "lotnisko"), card, withMeaning, withExample]
        viewModel.input = "lotnisko"
        await viewModel.translate(using: .russian)
        #expect(viewModel.result?.translation.examples.count == 1)
        #expect(viewModel.result?.translation.isComplete == true)
        #expect(viewModel.duplicateStatus == .new)
        #expect(services.anki.duplicateQueries.count == 1)
    }

    @Test func streamFailureAfterCardFieldsKeepsTheResult() async {
        services.translator.states = [Translation(sourceNormalized: "lotnisko", translation: "аэропорт")]
        services.translator.streamError = URLError(.networkConnectionLost)
        viewModel.input = "lotnisko"
        await viewModel.translate(using: .russian)
        #expect(viewModel.result?.translation.translation == "аэропорт")
        #expect(viewModel.errorMessage == "Nie udało się pobrać pełnego opisu.")
        #expect(viewModel.duplicateStatus == .new)
        #expect(viewModel.canAdd)
        #expect(!viewModel.isTranslating)
    }

    @Test func optionsThatArrivedCanBeChosenAfterTheStreamBrokeOff() async {
        services.translator.states = [Translation(
            sourceNormalized: "kasa, w sklepie", translation: "касса",
            alternatives: [Alternative(text: "бабки", source: "kasa, forsa", meaning: "potocznie")]
        )]
        services.translator.streamError = URLError(.networkConnectionLost)
        viewModel.input = "kasa"
        await viewModel.translate(using: .russian)
        #expect(viewModel.result?.translation.isComplete == false)
        await viewModel.selectOption(at: 1)
        #expect(viewModel.result?.selectedIndex == 1)
        #expect(viewModel.foreignText == "бабки")
        #expect(viewModel.baseText == "kasa, forsa")
    }

    @Test func streamFailureBeforeCardFieldsShowsTheError() async {
        services.translator.states = [Translation(sourceNormalized: "lotnisko")]
        services.translator.streamError = TranslationError.rateLimited
        viewModel.input = "lotnisko"
        await viewModel.translate(using: .russian)
        #expect(viewModel.result == nil)
        #expect(viewModel.errorMessage == "Limit zapytań OpenAI wyczerpany. Spróbuj za chwilę.")
        #expect(services.anki.duplicateQueries.isEmpty)
        #expect(!viewModel.isTranslating)
    }

    @Test func resettingDuringTheStreamDiscardsTheRest() async throws {
        services.translator.isControlled = true
        viewModel.input = "lotnisko"
        let translation = Task { await viewModel.translate(using: .russian) }
        await waitUntil { services.translator.continuation != nil }
        let stream = try #require(services.translator.continuation)
        stream.yield(Translation(sourceNormalized: "lotnisko", translation: "аэропорт"))
        await waitUntil { viewModel.result != nil }

        viewModel.startNewTranslation()
        #expect(viewModel.result == nil)
        #expect(!viewModel.isTranslating)

        // Late updates of the abandoned request change nothing.
        stream.yield(Translation(sourceNormalized: "lotnisko", translation: "аэропорт", meaning: "spóźnione"))
        stream.finish()
        await translation.value
        #expect(viewModel.result == nil)
        #expect(viewModel.errorMessage == nil)
    }

    @Test func streamEndingEarlyKeepsCardFieldsAndReportsMissingDescription() async {
        services.translator.states = [Translation(sourceNormalized: "lotnisko", translation: "аэропорт")]
        services.translator.leavesIncomplete = true
        viewModel.input = "lotnisko"
        await viewModel.translate(using: .russian)
        #expect(viewModel.result?.translation.translation == "аэропорт")
        #expect(viewModel.errorMessage == "Nie udało się pobrać pełnego opisu.")
        // The alternatives list may be truncated: no swapping.
        await viewModel.selectOption(at: 1)
        #expect(viewModel.result?.selectedIndex == 0)
        #expect(!viewModel.isTranslating)
    }

    @Test func streamEndingEarlyBeforeCardFieldsShowsError() async {
        services.translator.states = [Translation(sourceNormalized: "lotnisko")]
        services.translator.leavesIncomplete = true
        viewModel.input = "lotnisko"
        await viewModel.translate(using: .russian)
        #expect(viewModel.result == nil)
        #expect(viewModel.errorMessage == "Nie udało się przetłumaczyć. Spróbuj ponownie.")
    }

    // MARK: Language independent of profiles (v0.4)

    @Test func translatesWithoutProfileAndSkipsDuplicateCheck() async {
        viewModel.selectLanguage(.with(code: "de"))
        viewModel.input = "lotnisko"
        #expect(viewModel.canTranslate)
        await viewModel.translate(using: nil)
        let request = services.translator.requests.first
        #expect(request?.sourceLanguage == "Polish")
        #expect(request?.targetLanguage == "German")
        #expect(viewModel.result?.profile == nil)
        #expect(viewModel.result?.foreign == .with(code: "de"))
        #expect(viewModel.foreignText == "аэропорт")
        // No profile: no deck to check and nothing to add to.
        #expect(services.anki.duplicateQueries.isEmpty)
        #expect(!viewModel.canAdd)
        await viewModel.add()
        #expect(services.anki.added.isEmpty)
        await viewModel.commitEdits()
        #expect(services.anki.duplicateQueries.isEmpty)
    }

    @Test func selectingAnOptionWithoutProfileDoesNotCheckDuplicates() async {
        viewModel.selectLanguage(.with(code: "de"))
        viewModel.input = "lotnisko"
        await viewModel.translate(using: nil)
        await viewModel.selectOption(at: 1)
        #expect(viewModel.foreignText == "аэродром")
        #expect(services.anki.duplicateQueries.isEmpty)
    }

    @Test func reversedDirectionWorksForAnyLanguage() async {
        viewModel.selectLanguage(.with(code: "es"))
        viewModel.swapDirection()
        viewModel.input = "vale"
        await viewModel.translate(using: nil)
        let request = services.translator.requests.first
        #expect(request?.sourceLanguage == "Spanish")
        #expect(request?.targetLanguage == "Polish")
        #expect(viewModel.sourceLanguage.code == "es")
        #expect(viewModel.targetLanguage.code == "pl")
    }

    @Test func profileOfTheLanguageIsUsedForDuplicatesAndAdding() async {
        var second = LanguageProfile.russian
        second.id = UUID()
        second.deckID = 20
        second.deckName = "Rosyjski 2"
        viewModel.input = "lotnisko"
        await viewModel.translate(using: second)
        #expect(services.anki.duplicateQueries.first?.deck == "Rosyjski 2")
        await viewModel.add()
        #expect(services.anki.added.first?.deckID == 20)
    }

    @Test func changingLanguageDropsTheResultButKeepsTheInput() async {
        viewModel.input = "lotnisko"
        await viewModel.translate(using: .russian)
        #expect(viewModel.result != nil)
        viewModel.selectLanguage(.with(code: "en"))
        #expect(viewModel.result == nil)
        #expect(viewModel.input == "lotnisko")
        #expect(viewModel.foreignLanguage.code == "en")
    }

    @Test func profileCreatedAfterTranslatingJoinsTheResult() async {
        viewModel.input = "lotnisko"
        await viewModel.translate(using: nil)
        #expect(!viewModel.canAdd)
        await viewModel.attachProfile(.russian)
        #expect(viewModel.result?.profile == .russian)
        #expect(viewModel.duplicateStatus == .new)
        #expect(viewModel.canAdd)
        // A profile of another language is not attached.
        await viewModel.attachProfile(LanguageProfile(
            id: UUID(), languageCode: "de", deckID: 1, deckName: "D", notetypeID: 1, notetypeName: "N",
            mapping: FieldMapping(fieldNames: [])
        ))
        #expect(viewModel.result?.profile == .russian)
    }

    @Test func changingTheDeckKeepsTheTranslationAndRechecks() async {
        viewModel.input = "lotnisko"
        await viewModel.translate(using: .russian)
        viewModel.baseText = "lotnisko, port"
        await viewModel.add()
        #expect(viewModel.hasAdded)
        var other = LanguageProfile.russian
        other.id = UUID()
        other.deckID = 20
        other.deckName = "Slang"
        await viewModel.changeProfile(to: other)
        #expect(viewModel.result?.profile == other)
        #expect(viewModel.baseText == "lotnisko, port")
        #expect(services.anki.duplicateQueries.last?.deck == "Slang")
        #expect(!viewModel.hasAdded)
        await viewModel.add()
        #expect(services.anki.added.last?.deckID == 20)
        // A profile of another language does not fit this translation.
        var german = other
        german.languageCode = "de"
        await viewModel.changeProfile(to: german)
        #expect(viewModel.result?.profile == other)
    }
}
