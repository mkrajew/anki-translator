import AnkiCore
import Foundation
import Testing
@testable import AnkiTranslator

@MainActor
struct InterfaceLanguageTests {
    /// The iPhone's language does not matter: the text is in the asked language.
    @Test func textsComeInTheAskedLanguage() {
        #expect(InterfaceLanguage.polish.text("Zamknij") == "Zamknij")
        #expect(InterfaceLanguage.english.text("Zamknij") == "Close")
        let count = 2
        #expect(InterfaceLanguage.english.text("Krok \(count) z 3") == "Step 2 of 3")
        #expect(InterfaceLanguage.polish.text("Krok \(count) z 3") == "Krok 2 z 3")
    }

    @Test func messagesOfThePreviousLanguageDoNotStayOnScreen() async {
        let services = FakeServices()
        services.anki.duplicateError = AnkiWebError.rateLimited
        services.translator.streamError = URLError(.networkConnectionLost)
        services.translator.states = [Translation(sourceNormalized: "lotnisko", translation: "аэропорт")]
        let viewModel = TranslatorViewModel(services: services, foreignLanguage: .with(code: "ru"))
        viewModel.input = "lotnisko"
        await viewModel.translate(using: .russian)
        #expect(viewModel.errorMessage != nil)

        services.baseLanguage = .with(code: "en")
        await viewModel.interfaceLanguageChanged()
        #expect(viewModel.errorMessage == nil)
        #expect(viewModel.duplicateStatus == .unavailable("AnkiWeb is limiting requests. Try again in a moment."))
    }

    @Test func baseLanguageComesFromThePhoneOnlyInANewInstallation() throws {
        let suite = "InterfaceLanguageTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        AppSettings.chooseInitialBaseLanguage(defaults: defaults, isNewInstallation: true, preferredLanguages: ["de-DE"])
        #expect(AppSettings(defaults: defaults).baseLanguageCode == "de")
        // Chosen once: another phone language later changes nothing.
        AppSettings.chooseInitialBaseLanguage(defaults: defaults, isNewInstallation: true, preferredLanguages: ["fr-FR"])
        #expect(AppSettings(defaults: defaults).baseLanguageCode == "de")

        defaults.removePersistentDomain(forName: suite)
        AppSettings.chooseInitialBaseLanguage(defaults: defaults, isNewInstallation: false, preferredLanguages: ["de-DE"])
        #expect(AppSettings(defaults: defaults).baseLanguageCode == "pl")
    }

    @Test func errorsFollowTheBaseLanguage() async {
        let services = FakeServices()
        services.baseLanguage = .with(code: "en")
        services.translator.error = TranslationError.invalidAPIKey
        let viewModel = TranslatorViewModel(services: services, foreignLanguage: .with(code: "ru"))
        viewModel.input = "airport"
        await viewModel.translate(using: nil)
        #expect(viewModel.errorMessage == "Invalid OpenAI key. Check it in Settings.")

        services.baseLanguage = .polish
        await viewModel.translate(using: nil)
        #expect(viewModel.errorMessage == "Nieprawidłowy klucz OpenAI. Sprawdź go w Ustawieniach.")
    }
}
