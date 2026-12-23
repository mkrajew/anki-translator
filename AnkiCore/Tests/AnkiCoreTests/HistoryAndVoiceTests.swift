import Foundation
import Testing
@testable import AnkiCore

struct HistoryEntryTests {
    private func entry(_ input: String, translation: String = "аэропорт", foreign: String = "ru", reversed: Bool = false) -> HistoryEntry {
        HistoryEntry(
            input: input, baseCode: "pl", foreignCode: foreign, reversed: reversed,
            translation: Translation(sourceNormalized: input, translation: translation, isComplete: true)
        )
    }

    @Test func keyIgnoresCaseAndSurroundingSpace() {
        #expect(entry(" Lotnisko ").key == entry("lotnisko").key)
    }

    @Test func keyDiffersByLanguageAndDirection() {
        let keys = [entry("dom"), entry("dom", foreign: "en"), entry("dom", reversed: true)].map(\.key)
        #expect(Set(keys).count == 3)
    }

    @Test func foreignInputShowsCorrectSpellingAndTypedText() {
        var saved = entry("priwiet", translation: "cześć", reversed: true)
        saved.translation.sourceNormalized = "привет"
        #expect(saved.displayedSource == "привет")
        #expect(saved.typedInputIfDifferent == "priwiet")
    }

    @Test func typedTextHiddenWhenSameOrBaseInput() {
        var same = entry("Привет ", translation: "cześć", reversed: true)
        same.translation.sourceNormalized = "привет"
        #expect(same.typedInputIfDifferent == nil)
        var base = entry("zamek w bluzie")
        base.translation.sourceNormalized = "zamek, w ubraniu"
        #expect(base.displayedSource == "zamek w bluzie")
        #expect(base.typedInputIfDifferent == nil)
    }

    @Test func searchMatchesInputAndEveryOption() {
        var saved = entry("lotnisko")
        saved.translation.alternatives = [Alternative(text: "Аэродром")]
        #expect(saved.matches(""))
        #expect(saved.matches("LOTN"))
        #expect(saved.matches("аэропорт"))
        #expect(saved.matches("аэродром"))
        #expect(!saved.matches("kasa"))
    }

    @Test func searchIgnoresDiacritics() {
        #expect(entry("gęś", translation: "гусь").matches("ges"))
        #expect(entry("żółć", translation: "желчь").matches("ZOLC"))
        #expect(entry("Łódź", translation: "Лодзь").matches("lodz"))
        #expect(entry("lodz", translation: "Лодзь").matches("łódź"))
    }

    private let cashDesk = Alternative(text: "касса", source: "kasa, w sklepie")
    private let money = Alternative(text: "бабки", source: "kasa, pieniądze", meaning: "potocznie")

    private func kasa(added: Alternative? = nil, selected: Alternative? = nil, flagged: Bool = false) -> HistoryEntry {
        HistoryEntry(
            input: "kasa", baseCode: "pl", foreignCode: "ru", reversed: false,
            translation: Translation(
                sourceNormalized: cashDesk.source, translation: cashDesk.text, alternatives: [money], isComplete: true
            ),
            addedToAnki: flagged, selectedOption: selected, addedOption: added
        )
    }

    @Test func showsTheFirstOptionWithNothingChosen() {
        #expect(kasa().shownOption.text == "касса")
        #expect(kasa().opened.selectedIndex == 0)
    }

    @Test func showsTheChosenOptionWithoutCountingItAsAdded() {
        let entry = kasa(selected: money)
        #expect(entry.shownOption == money)
        #expect(!entry.addedToAnki)
        #expect(entry.opened.selectedIndex == 1)
    }

    @Test func theAddedOptionWinsOverTheChosenOne() {
        let entry = kasa(added: money, selected: cashDesk)
        #expect(entry.addedToAnki)
        #expect(entry.shownOption == money)
        #expect(entry.opened.selectedIndex == 1)
    }

    /// An entry flagged by an older version: which option went to Anki is unknown, so it looks as it did.
    @Test func anOldAddedEntryKeepsShowingTheFirstOption() {
        let entry = kasa(selected: money, flagged: true)
        #expect(entry.shownOption.text == "касса")
        #expect(entry.opened.selectedIndex == 0)
    }

    @Test func anAddedOptionMissingFromANewerAnswerIsKept() {
        let slang = Alternative(text: "бабло", source: "kasa, szmal")
        let entry = kasa(added: slang)
        #expect(entry.shownOption == slang)
        let opened = entry.opened
        #expect(opened.translation.options.map(\.text) == ["касса", "бабки", "бабло"])
        #expect(opened.selectedIndex == 2)
        #expect(entry.matches("бабло"))
    }

    @Test func anOptionRewordedByANewerAnswerIsFoundByItsText() {
        let entry = kasa(added: Alternative(text: "бабки", source: "kasa, forsa"))
        #expect(entry.opened.selectedIndex == 1)
        #expect(entry.opened.translation == entry.translation)
    }
}

struct VoiceChooserTests {
    @Test func choosesTheBestVoiceForTheLanguage() {
        let voices = [
            VoiceInfo(identifier: "a", language: "ru-RU", quality: 1),
            VoiceInfo(identifier: "b", language: "ru-RU", quality: 3),
            VoiceInfo(identifier: "c", language: "en-US", quality: 3),
            VoiceInfo(identifier: "d", language: "rue-UA", quality: 3),
        ]
        #expect(VoiceChooser.best(for: "ru", in: voices)?.identifier == "b")
        #expect(VoiceChooser.best(for: "RU", in: voices)?.identifier == "b")
        #expect(VoiceChooser.best(for: "de", in: voices) == nil)
    }
}
