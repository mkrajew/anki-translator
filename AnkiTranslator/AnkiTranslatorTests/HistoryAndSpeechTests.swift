import AnkiCore
import Foundation
import SwiftData
import Testing
@testable import AnkiTranslator

@MainActor
struct HistoryStoreTests {
    let context: ModelContext

    init() throws {
        let container = try ModelContainer(for: HistoryRecord.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        context = ModelContext(container)
    }

    private func entry(_ input: String, translation: String = "аэропорт", foreign: String = "ru", reversed: Bool = false, date: Date = .now) -> HistoryEntry {
        HistoryEntry(
            input: input, baseCode: "pl", foreignCode: foreign, reversed: reversed,
            translation: Translation(sourceNormalized: input, translation: translation, meaning: "znaczenie", isComplete: true),
            date: date
        )
    }

    private func all() throws -> [HistoryRecord] {
        try context.fetch(FetchDescriptor<HistoryRecord>(sortBy: [SortDescriptor(\.date, order: .reverse)]))
    }

    @Test func savesAndReadsBackTheFullResult() throws {
        let store = HistoryStore(context: context)
        var saved = entry("lotnisko")
        saved.translation.alternatives = [Alternative(text: "аэродром", source: "lotnisko", meaning: "mniejszy")]
        saved.translation.examples = [Example(text: "Я еду в аэропорт.", translation: "Jadę na lotnisko.")]
        store.save(saved)
        let read = try #require(all().first?.entry)
        #expect(read.translation == saved.translation)
        #expect(read.translation.isComplete)
        #expect(read.input == "lotnisko")
        #expect(read.foreignCode == "ru")
        #expect(!read.addedToAnki)
    }

    @Test func repeatedInputUpdatesTheEntry() throws {
        let store = HistoryStore(context: context)
        store.save(entry("lotnisko", translation: "аэропорт", date: Date(timeIntervalSince1970: 100)))
        store.save(entry(" Lotnisko ", translation: "аэродром", date: Date(timeIntervalSince1970: 200)))
        let records = try all()
        #expect(records.count == 1)
        #expect(records[0].entry?.translation.translation == "аэродром")
        #expect(records[0].date == Date(timeIntervalSince1970: 200))
    }

    @Test func otherLanguageOrDirectionIsAnotherEntry() throws {
        let store = HistoryStore(context: context)
        store.save(entry("dom", foreign: "ru"))
        store.save(entry("dom", foreign: "en"))
        store.save(entry("dom", foreign: "ru", reversed: true))
        #expect(try all().count == 3)
    }

    @Test func markAddedSetsTheFlagAndSurvivesAnUpdate() throws {
        let store = HistoryStore(context: context)
        let saved = entry("lotnisko")
        store.save(saved)
        store.markAdded(key: saved.key, option: saved.translation.options[0])
        #expect(try all().first?.addedToAnki == true)
        store.save(entry("lotnisko", translation: "аэродром"))
        #expect(try all().first?.addedToAnki == true)
    }

    private func kasa(date: Date = .now) -> HistoryEntry {
        var saved = entry("kasa", translation: "касса", date: date)
        saved.translation.alternatives = [Alternative(text: "бабки", source: "kasa, pieniądze", meaning: "potocznie")]
        return saved
    }

    @Test func recordsTheChosenAndTheAddedOption() throws {
        let store = HistoryStore(context: context)
        let saved = kasa()
        let money = saved.translation.alternatives[0]
        store.save(saved)
        store.markSelected(key: saved.key, option: money)
        var read = try #require(all().first?.entry)
        #expect(read.shownOption == money)
        #expect(!read.addedToAnki)

        store.markAdded(key: saved.key, option: money)
        store.markSelected(key: saved.key, option: saved.translation.options[0])
        read = try #require(all().first?.entry)
        #expect(read.shownOption == money)
        #expect(read.addedToAnki)
    }

    @Test func theLastAddedOptionIsShown() throws {
        let store = HistoryStore(context: context)
        let saved = kasa()
        store.save(saved)
        store.markAdded(key: saved.key, option: saved.translation.alternatives[0])
        store.markAdded(key: saved.key, option: saved.translation.options[0])
        #expect(try all().first?.entry?.shownOption.text == "касса")
    }

    @Test func aNewAnswerDropsTheChoiceButKeepsTheAddedOption() throws {
        let store = HistoryStore(context: context)
        let saved = kasa()
        let money = saved.translation.alternatives[0]
        store.save(saved)
        store.markSelected(key: saved.key, option: money)
        store.save(kasa())
        #expect(try all().first?.entry?.shownOption.text == "касса")

        store.markAdded(key: saved.key, option: money)
        store.save(kasa())
        #expect(try all().first?.entry?.shownOption == money)
    }

    @Test func keepsOnlyTheNewestUpToTheLimit() throws {
        let store = HistoryStore(context: context, limit: 3)
        for index in 0..<5 {
            store.save(entry("słowo \(index)", date: Date(timeIntervalSince1970: Double(index))))
        }
        let inputs = try all().map(\.input)
        #expect(inputs == ["słowo 4", "słowo 3", "słowo 2"])
    }

    @Test func deletesOneAndClearsAll() throws {
        let store = HistoryStore(context: context)
        store.save(entry("a"))
        store.save(entry("b"))
        store.delete(try #require(all().first { $0.input == "a" }))
        #expect(try all().map(\.input) == ["b"])
        store.clear()
        #expect(try all().isEmpty)
    }
}

@MainActor
struct TranslatorHistoryTests {
    let services = FakeServices()
    let history = FakeHistory()
    var viewModel: TranslatorViewModel

    init() {
        viewModel = TranslatorViewModel(services: services, foreignLanguage: .with(code: "ru"))
        viewModel.history = history
    }

    @Test func savesAFinishedTranslation() async {
        viewModel.input = "lotnisko"
        await viewModel.translate(using: .russian)
        #expect(history.saved.count == 1)
        let saved = history.saved[0]
        #expect(saved.input == "lotnisko")
        #expect(saved.baseCode == "pl")
        #expect(saved.foreignCode == "ru")
        #expect(!saved.reversed)
        #expect(saved.translation.translation == "аэропорт")
        #expect(saved.translation.examples.count == 1)
    }

    @Test func savesWithoutAProfileToo() async {
        viewModel.input = "lotnisko"
        await viewModel.translate(using: nil)
        #expect(history.saved.count == 1)
    }

    @Test func savesNothingOnFailure() async {
        services.translator.error = URLError(.notConnectedToInternet)
        viewModel.input = "lotnisko"
        await viewModel.translate(using: .russian)
        #expect(history.saved.isEmpty)
    }

    @Test func savesNothingWhenTheStreamBreaksOffAfterTheCardFields() async {
        services.translator.states = [Translation(sourceNormalized: "lotnisko", translation: "аэропорт")]
        services.translator.streamError = URLError(.networkConnectionLost)
        viewModel.input = "lotnisko"
        await viewModel.translate(using: .russian)
        #expect(viewModel.result != nil)
        #expect(history.saved.isEmpty)
    }

    @Test func savesNothingWhenResetMidStream() async {
        services.translator.isControlled = true
        viewModel.input = "lotnisko"
        let translation = Task { await viewModel.translate(using: .russian) }
        while services.translator.continuation == nil { await Task.yield() }
        let stream = services.translator.continuation!
        stream.yield(Translation(sourceNormalized: "lotnisko", translation: "аэропорт"))
        while viewModel.result == nil { await Task.yield() }
        viewModel.resetResult()
        var done = Translation(sourceNormalized: "lotnisko", translation: "аэропорт")
        done.isComplete = true
        stream.yield(done)
        stream.finish()
        await translation.value
        #expect(history.saved.isEmpty)
    }

    @Test func flagsTheEntryWhenTheCardIsAdded() async {
        viewModel.input = "lotnisko"
        await viewModel.translate(using: .russian)
        await viewModel.add()
        #expect(viewModel.hasAdded)
        #expect(history.added.map(\.key) == [history.saved[0].key])
        #expect(history.added.map(\.option) == ["аэропорт"])
    }

    @Test func recordsTheChosenAndTheAddedOption() async {
        services.translator.response.alternatives = [Alternative(text: "аэродром")]
        viewModel.input = "lotnisko"
        await viewModel.translate(using: .russian)
        await viewModel.selectOption(at: 1)
        #expect(history.selected.map(\.option) == ["аэродром"])
        #expect(history.added.isEmpty)
        await viewModel.add()
        #expect(history.added.map(\.option) == ["аэродром"])
        #expect(viewModel.result?.addedOption?.text == "аэродром")
    }

    /// "Dodaj" on an edited card first checks for duplicates; another entry can be opened meanwhile.
    @Test func addsNothingWhenAnotherEntryIsOpenedDuringTheCheck() async {
        viewModel.input = "lotnisko"
        await viewModel.translate(using: .russian)
        viewModel.foreignText = "аэродром"
        let other = HistoryEntry(
            input: "dom", baseCode: "pl", foreignCode: "ru", reversed: false,
            translation: Translation(sourceNormalized: "dom", translation: "дом", isComplete: true)
        )
        let viewModel = viewModel
        services.anki.duringDuplicateCheck = { await viewModel.open(other, using: .russian) }
        await viewModel.add()
        #expect(viewModel.result?.input == "dom")
        #expect(services.anki.added.isEmpty)
        #expect(history.added.isEmpty)
    }

    /// The card can be added before the description has arrived; the entry is saved only after it.
    @Test func savesTheOptionAddedWhileStillStreaming() async {
        services.translator.isControlled = true
        viewModel.input = "lotnisko"
        let translation = Task { await viewModel.translate(using: .russian) }
        while services.translator.continuation == nil { await Task.yield() }
        let stream = services.translator.continuation!
        stream.yield(Translation(sourceNormalized: "lotnisko", translation: "аэропорт"))
        while !viewModel.canAdd { await Task.yield() }
        await viewModel.add()
        var done = Translation(sourceNormalized: "lotnisko", translation: "аэропорт")
        done.isComplete = true
        stream.yield(done)
        stream.finish()
        await translation.value
        #expect(history.saved.first?.addedToAnki == true)
        #expect(history.saved.first?.addedOption?.text == "аэропорт")
    }

    @Test func recordsNoChoiceFromABrokenOffAnswer() async {
        services.translator.states = [
            Translation(sourceNormalized: "lotnisko", translation: "аэропорт", alternatives: [Alternative(text: "аэродром")])
        ]
        services.translator.streamError = URLError(.networkConnectionLost)
        viewModel.input = "lotnisko"
        await viewModel.translate(using: .russian)
        await viewModel.selectOption(at: 1)
        #expect(viewModel.result?.selectedIndex == 1)
        #expect(history.selected.isEmpty)
    }

    @Test func opensAnEntryAtTheAddedOptionWithItsCardFields() async {
        let money = Alternative(text: "бабки", source: "kasa, pieniądze")
        let entry = HistoryEntry(
            input: "kasa", baseCode: "pl", foreignCode: "ru", reversed: false,
            translation: Translation(
                sourceNormalized: "kasa, w sklepie", translation: "касса", alternatives: [money], isComplete: true
            ),
            addedOption: money
        )
        await viewModel.open(entry, using: .russian)
        #expect(viewModel.result?.selectedIndex == 1)
        #expect(viewModel.foreignText == "бабки")
        #expect(viewModel.baseText == "kasa, pieniądze")
        #expect(services.anki.duplicateQueries.count == 1)
    }

    @Test func opensAnEntryWithoutARequestAndKeepsTheLanguageAndDirection() async {
        var translation = Translation(sourceNormalized: "привет", translation: "cześć", meaning: "Powitanie", isComplete: true)
        translation.alternatives = [Alternative(text: "hej")]
        let entry = HistoryEntry(input: "priwiet", baseCode: "pl", foreignCode: "ru", reversed: true, translation: translation)
        await viewModel.open(entry, using: .russian)
        #expect(services.translator.requests.isEmpty)
        #expect(viewModel.result?.translation == translation)
        #expect(viewModel.input == "priwiet")
        #expect(viewModel.reversed)
        #expect(viewModel.foreignLanguage.code == "ru")
        #expect(viewModel.foreignText == "привет")
        #expect(viewModel.baseText == "cześć")
        #expect(viewModel.duplicateStatus == .new)
        #expect(!viewModel.isTranslating)
        #expect(history.saved.isEmpty)
    }

    @Test func entryOpenedFromHistoryCanBeAdded() async {
        viewModel.input = "lotnisko"
        await viewModel.translate(using: .russian)
        let entry = history.saved[0]
        viewModel.startNewTranslation()
        await viewModel.open(entry, using: .russian)
        #expect(viewModel.canAdd)
        await viewModel.add()
        #expect(services.anki.added.count == 1)
        #expect(history.added.map(\.key) == [entry.key])
    }

    @Test func openedEntryWithoutAProfileHasNoAddingButShowsTheTranslation() async {
        let entry = HistoryEntry(
            input: "dom", baseCode: "pl", foreignCode: "de", reversed: false,
            translation: Translation(sourceNormalized: "dom", translation: "Haus", isComplete: true)
        )
        await viewModel.open(entry, using: nil)
        #expect(viewModel.result?.profile == nil)
        #expect(viewModel.foreignLanguage.code == "de")
        #expect(!viewModel.canAdd)
        #expect(services.anki.duplicateQueries.isEmpty)
    }

    @Test func ignoresAnEntryOfAnotherBaseLanguage() async {
        let entry = HistoryEntry(
            input: "house", baseCode: "en", foreignCode: "ru", reversed: false,
            translation: Translation(sourceNormalized: "house", translation: "дом", isComplete: true)
        )
        await viewModel.open(entry, using: .russian)
        #expect(viewModel.result == nil)
    }
}

@MainActor
struct SpeechTests {
    let synthesizer = FakeSynthesizer()
    let controller: SpeechController

    init() { controller = SpeechController(synthesizer: synthesizer) }

    @Test func speaksAndTracksWhatIsSpoken() {
        controller.toggle("аэропорт", languageCode: "ru", id: "option-0")
        #expect(synthesizer.spoken.map(\.text) == ["аэропорт"])
        #expect(synthesizer.spoken.first?.language == "ru")
        #expect(controller.speakingID == "option-0")
        synthesizer.finish()
        #expect(controller.speakingID == nil)
    }

    @Test func tappingAgainStops() {
        controller.toggle("аэропорт", languageCode: "ru", id: "option-0")
        controller.toggle("аэропорт", languageCode: "ru", id: "option-0")
        #expect(controller.speakingID == nil)
        #expect(synthesizer.spoken.count == 1)
        #expect(synthesizer.stopCount >= 1)
    }

    @Test func anotherTextReplacesTheCurrentOne() {
        controller.toggle("аэропорт", languageCode: "ru", id: "option-0")
        controller.toggle("Я еду в аэропорт.", languageCode: "ru", id: "example-0")
        #expect(synthesizer.spoken.map(\.text) == ["аэропорт", "Я еду в аэропорт."])
        #expect(controller.speakingID == "example-0")
    }

    @Test func noVoiceMeansNoSpeechAndNoButton() {
        #expect(!controller.canSpeak(languageCode: "xx"))
        controller.toggle("text", languageCode: "xx", id: "a")
        #expect(synthesizer.spoken.isEmpty)
        #expect(controller.speakingID == nil)
    }

    @Test func emptyTextIsNotSpoken() {
        controller.toggle("  ", languageCode: "ru", id: "a")
        #expect(synthesizer.spoken.isEmpty)
    }
}
