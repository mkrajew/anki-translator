import Foundation
import Testing
@testable import AnkiCore

struct LanguageTests {
    @Test func allKeepsPopularFirstAndAddsTheRest() {
        #expect(Array(Language.all.prefix(Language.popular.count)) == Language.popular)
        #expect(Language.all.count > 100)
        let codes = Language.all.map(\.code)
        #expect(Set(codes).count == codes.count)
        #expect(Set(Language.all.map(\.englishName)).count == codes.count)
        #expect(codes.contains("ka"))
        #expect(!codes.contains("nb"))
    }

    @Test func knownCodesKeepTheirPromptNames() {
        #expect(Language.with(code: "ru").englishName == "Russian")
        #expect(Language.with(code: "no").englishName == "Norwegian")
        #expect(Language.with(code: "ka").englishName == "Georgian")
        // Not in `all` but known to Locale; and completely unknown.
        #expect(Language.with(code: "nb").englishName == "Norwegian Bokmål")
        #expect(Language.with(code: "xx-unknown").englishName == "xx-unknown")
    }

    @Test func defaultForeignIsEnglishOrFrenchForEnglishBase() {
        #expect(Language.defaultForeign(base: .polish).code == "en")
        #expect(Language.defaultForeign(base: .with(code: "ru")).code == "en")
        #expect(Language.defaultForeign(base: .with(code: "en")).code == "fr")
    }

    @Test func pickerPutsRecentFirstAndExcludesBase() {
        let pl = Locale(identifier: "pl")
        let result = Language.picker(recent: ["de", "ru", "de", "pl"], excluding: "pl", locale: pl)
        #expect(result.recent.map(\.code) == ["de", "ru"])
        #expect(!result.others.contains { $0.code == "pl" || $0.code == "de" || $0.code == "ru" })
        #expect(result.others.contains { $0.code == "en" })
    }

    @Test func pickerSearchesLocalizedAndEnglishNames() {
        let pl = Locale(identifier: "pl")
        #expect(Language.picker(query: "niemiec", locale: pl).others.map(\.code) == ["de"])
        #expect(Language.picker(query: "Geor", locale: pl).others.map(\.code) == ["ka"])
        #expect(Language.picker(query: "zzzz", locale: pl).others.isEmpty)
    }

    @Test func interfaceIsPolishForAPolishBaseAndEnglishForAnyOther() {
        #expect(InterfaceLanguage(base: .polish) == .polish)
        for code in ["en", "ru", "de", "ja"] {
            #expect(InterfaceLanguage(base: .with(code: code)) == .english)
        }
        #expect(InterfaceLanguage.english.locale.language.languageCode?.identifier == "en")
    }

    @Test func aNewInstallationTakesThePhoneLanguage() {
        #expect(Language.phoneDefault(preferredLanguages: ["pl-PL", "en-US"]) == .polish)
        #expect(Language.phoneDefault(preferredLanguages: ["de-CH"]).code == "de")
        #expect(Language.phoneDefault(preferredLanguages: ["zh-Hans-CN"]).code == "zh")
        #expect(Language.phoneDefault(preferredLanguages: ["nb-NO"]).code == "no")
        #expect(Language.phoneDefault(preferredLanguages: ["yue-HK", "fr-FR"]).code == "fr")
        #expect(Language.phoneDefault(preferredLanguages: []).code == "en")
    }

    @Test func recordingMovesToFrontAndLimits() {
        #expect(Language.recording("de", in: ["ru", "de", "en"]) == ["de", "ru", "en"])
        #expect(Language.recording("a", in: ["b", "c", "d", "e", "f"], limit: 3) == ["a", "b", "c"])
    }
}
