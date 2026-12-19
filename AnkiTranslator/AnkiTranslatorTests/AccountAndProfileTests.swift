import AnkiCore
import Foundation
import Testing
@testable import AnkiTranslator

@MainActor
struct AccountViewModelTests {
    let services = FakeServices()

    @Test func signInPassesTrimmedEmailAndClearsPassword() async {
        let viewModel = AccountViewModel(services: services)
        viewModel.email = " a@b.pl "
        viewModel.password = "secret"
        let ok = await viewModel.signIn()
        #expect(ok)
        #expect(services.signedIn == [AnkiWebCredentials(username: "a@b.pl", password: "secret")])
        #expect(viewModel.password.isEmpty)
        #expect(viewModel.errorMessage == nil)
    }

    @Test func wrongPasswordShowsMessage() async {
        services.anki.loginError = AnkiWebError.invalidCredentials
        let viewModel = AccountViewModel(services: services)
        viewModel.email = "a@b.pl"
        viewModel.password = "bad"
        let ok = await viewModel.signIn()
        #expect(!ok)
        #expect(viewModel.errorMessage == "Nieprawidłowy e-mail lub hasło AnkiWeb.")
        #expect(viewModel.password == "bad")
    }

    @Test func cannotSignInWithEmptyFields() {
        let viewModel = AccountViewModel(services: services)
        #expect(!viewModel.canSignIn)
        viewModel.email = "a@b.pl"
        #expect(!viewModel.canSignIn)
    }

    @Test func savesKeyAndRejectsEmpty() {
        let viewModel = AccountViewModel(services: services)
        viewModel.apiKey = "  "
        #expect(!viewModel.canSaveKey)
        #expect(!viewModel.saveKey())
        #expect(viewModel.errorMessage == "Brak klucza OpenAI. Dodaj go w Ustawieniach.")
        viewModel.apiKey = "sk-123"
        #expect(viewModel.saveKey())
        #expect(services.savedKeys == ["sk-123"])
    }
}

@MainActor
struct ProfileEditorViewModelTests {
    let services = FakeServices()

    @Test func newProfileStartsFromCurrentDeckAndSuggestsMapping() async {
        let viewModel = ProfileEditorViewModel(services: services)
        await viewModel.load()
        #expect(viewModel.selectedDeckID == 11)
        #expect(viewModel.selectedNotetypeID == 1)
        #expect(viewModel.mapping.foreignField == "Foreign")
        #expect(viewModel.mapping.translationField == "Polish")
        #expect(viewModel.isAutoMatched)
        #expect(viewModel.canSave)
        let profile = viewModel.makeProfile()
        #expect(profile?.deckName == "English")
        #expect(profile?.notetypeName == "Language")
        #expect(profile?.languageCode == "ru")
    }

    @Test func clozeTypeBlocksSaving() async {
        let viewModel = ProfileEditorViewModel(services: services)
        await viewModel.load()
        await viewModel.selectNotetype(2)
        #expect(viewModel.isCloze)
        #expect(!viewModel.canSave)
        #expect(viewModel.makeProfile() == nil)
    }

    @Test func switchingNotetypeResuggestsMapping() async {
        let viewModel = ProfileEditorViewModel(services: services)
        await viewModel.load()
        await viewModel.selectNotetype(3)
        #expect(viewModel.mapping.fieldNames == ["Front", "Back", "Notes"])
        #expect(viewModel.mapping.foreignField == "Front")
        #expect(viewModel.mapping.translationField == "Back")
    }

    @Test func manualChangeClearsAutoMatchFlag() async {
        let viewModel = ProfileEditorViewModel(services: services)
        await viewModel.load()
        viewModel.setTranslationField(nil)
        #expect(!viewModel.isAutoMatched)
        #expect(!viewModel.canSave)
    }

    @Test func unknownFieldNamesNeedManualChoice() async {
        services.anki.fields[1] = ["Alpha", "Beta"]
        let viewModel = ProfileEditorViewModel(services: services)
        await viewModel.load()
        #expect(!viewModel.canSave)
        viewModel.setForeignField("Alpha")
        viewModel.setTranslationField("Beta")
        #expect(viewModel.canSave)
    }

    @Test func editingKeepsSavedMappingAndId() async {
        var saved = LanguageProfile.russian
        saved.mapping = FieldMapping(fieldNames: ["Foreign", "Polish"], foreignField: "Polish", translationField: "Foreign")
        let viewModel = ProfileEditorViewModel(services: services, editing: saved)
        await viewModel.load()
        let profile = viewModel.makeProfile()
        #expect(profile?.id == saved.id)
        #expect(profile?.mapping.foreignField == "Polish")
        #expect(profile?.deckID == 10)
    }

    @Test func editingDropsMappingToFieldsThatNoLongerExist() async {
        services.anki.fields[1] = ["Foreign", "Meaning"]
        let viewModel = ProfileEditorViewModel(services: services, editing: .russian)
        await viewModel.load()
        #expect(viewModel.mapping.fieldNames == ["Foreign", "Meaning"])
        #expect(viewModel.mapping.foreignField == "Foreign")
        #expect(viewModel.mapping.translationField == nil)
        #expect(!viewModel.canSave)
    }

    @Test func loadingFailureShowsMessage() async {
        services.anki.loginError = nil
        let failing = FailingServices()
        let viewModel = ProfileEditorViewModel(services: failing)
        await viewModel.load()
        #expect(viewModel.errorMessage == "Zaloguj się do AnkiWeb w Ustawieniach.")
    }
}

@MainActor
final class FailingServices: AppServices {
    var baseLanguage: Language = .polish
    func makeTranslator() throws -> any TranslationService { throw TranslationError.missingAPIKey }
    func ankiService() throws -> any AnkiNoteService { throw AppError.notSignedIn }
    func signIn(_ credentials: AnkiWebCredentials) async throws {}
    func saveAPIKey(_ key: String) throws {}
}

@MainActor
struct AppEnvironmentTests {
    func makeEnvironment(secrets: InMemorySecrets = InMemorySecrets(), anki: FakeAnki = FakeAnki()) -> AppEnvironment {
        AppEnvironment(
            settings: AppSettings(defaults: UserDefaults(suiteName: "AppEnvironmentTests-\(UUID())")!),
            secrets: secrets,
            makeAnkiService: { _ in anki },
            makeTranslationService: { _, _ in FakeTranslator() }
        )
    }

    @Test func signInStoresCredentialsAndSignOutRemovesThem() async throws {
        let secrets = InMemorySecrets()
        let env = makeEnvironment(secrets: secrets)
        #expect(!env.isSignedInToAnki)
        try await env.signIn(AnkiWebCredentials(username: "a@b.pl", password: "pw"))
        #expect(env.isSignedInToAnki)
        #expect(try secrets.string(for: "ankiweb.password") == "pw")
        // A new environment (app restart) restores the account from the Keychain.
        #expect(makeEnvironment(secrets: secrets).ankiUsername == "a@b.pl")
        env.signOutOfAnki()
        #expect(!env.isSignedInToAnki)
        #expect(try secrets.string(for: "ankiweb.password") == nil)
        #expect(throws: AppError.notSignedIn) { try env.ankiService() }
    }

    @Test func failedLoginStoresNothing() async {
        let anki = FakeAnki()
        anki.loginError = AnkiWebError.invalidCredentials
        let secrets = InMemorySecrets()
        let env = makeEnvironment(secrets: secrets, anki: anki)
        await #expect(throws: AnkiWebError.invalidCredentials) {
            try await env.signIn(AnkiWebCredentials(username: "a", password: "b"))
        }
        #expect(!env.isSignedInToAnki)
        #expect((try? secrets.string(for: "ankiweb.username")) == nil)
    }

    @Test func apiKeyIsTrimmedMaskedAndRemovable() throws {
        let env = makeEnvironment()
        #expect(throws: TranslationError.missingAPIKey) { try env.makeTranslator() }
        try env.saveAPIKey("  sk-abc3f9a \n")
        #expect(env.maskedAPIKey == "•••• 3f9a")
        _ = try env.makeTranslator()
        env.removeAPIKey()
        #expect(!env.hasAPIKey)
    }
}
