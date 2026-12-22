import AnkiCore
import Foundation
import SwiftData
import SwiftUI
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

    @Test func savesKeyAndRejectsEmpty() async {
        let viewModel = AccountViewModel(services: services)
        viewModel.apiKey = "  "
        #expect(!viewModel.canSaveKey)
        #expect(await !viewModel.saveKey())
        viewModel.apiKey = "sk-123"
        #expect(await viewModel.saveKey())
        #expect(services.savedKeys == ["sk-123"])
        #expect(viewModel.apiKey.isEmpty)
        #expect(viewModel.errorMessage == nil)
        #expect(viewModel.noticeMessage == nil)
    }

    @Test func invalidKeyShowsErrorAndKeepsInput() async {
        services.saveKeyError = TranslationError.invalidAPIKey
        let viewModel = AccountViewModel(services: services)
        viewModel.apiKey = "sk-bad"
        #expect(await !viewModel.saveKey())
        #expect(viewModel.errorMessage == "Nieprawidłowy klucz. Sprawdź, czy został wklejony w całości.")
        #expect(viewModel.apiKey == "sk-bad")
        #expect(services.savedKeys.isEmpty)
    }

    @Test func unverifiedKeyIsSavedWithNotice() async {
        services.keyCheck = .notChecked
        let viewModel = AccountViewModel(services: services)
        viewModel.apiKey = "sk-123"
        #expect(await viewModel.saveKey())
        #expect(viewModel.errorMessage == nil)
        #expect(viewModel.noticeMessage == "Klucz zapisany, ale nie udało się go sprawdzić. Pierwsze tłumaczenie pokaże, czy działa.")
    }

    @Test func rejectedModelIsSavedWithNotice() async {
        services.keyCheck = .modelRejected("gpt-x")
        let viewModel = AccountViewModel(services: services)
        viewModel.apiKey = "sk-123"
        #expect(await viewModel.saveKey())
        #expect(viewModel.noticeMessage?.contains("gpt-x") == true)
    }

    @Test func otherSaveErrorsUseGenericMessages() async {
        services.saveKeyError = KeychainError.unexpectedStatus(-1)
        let viewModel = AccountViewModel(services: services)
        viewModel.apiKey = "sk-123"
        #expect(await !viewModel.saveKey())
        #expect(viewModel.errorMessage == "Nie udało się zapisać danych w pęku kluczy.")
    }
}

@MainActor
struct ProfileEditorViewModelTests {
    let services = FakeServices()

    @Test func newProfileStartsFromCurrentDeckAndSuggestsMapping() async {
        let viewModel = ProfileEditorViewModel(services: services, language: .with(code: "ru"))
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

    @Test func newDeckIsCreatedSortedAndSelected() async {
        let services = FakeServices()
        let viewModel = ProfileEditorViewModel(services: services)
        await viewModel.load()
        let created = await viewModel.createDeck(named: "Niemiecki")
        #expect(created)
        #expect(services.anki.createdDecks == ["Niemiecki"])
        let deck = viewModel.decks.first { $0.name == "Niemiecki" }
        #expect(deck != nil)
        #expect(viewModel.selectedDeckID == deck?.id)
        #expect(viewModel.decks.map(\.name) == ["English", "Niemiecki", "Русский"])
        #expect(viewModel.errorMessage == nil)
    }

    @Test func existingDeckNameJustSelectsIt() async {
        let services = FakeServices()
        let viewModel = ProfileEditorViewModel(services: services)
        await viewModel.load()
        await viewModel.createDeck(named: "English")
        #expect(viewModel.decks.count == 2)
        #expect(viewModel.selectedDeckID == 11)
    }

    @Test func deckCreationFailureShowsMessageAndKeepsSelection() async {
        let services = FakeServices()
        services.anki.createDeckError = AnkiWebError.invalidDeckName
        let viewModel = ProfileEditorViewModel(services: services)
        await viewModel.load()
        let before = viewModel.selectedDeckID
        let created = await viewModel.createDeck(named: "  ")
        #expect(!created)
        #expect(viewModel.errorMessage == "Wpisz nazwę talii.")
        #expect(viewModel.selectedDeckID == before)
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
    func saveAPIKey(_ key: String) async throws -> APIKeyCheck { .verified }
}

@MainActor
struct AppEnvironmentTests {
    /// Records what the environment hands to the AnkiWeb service factory.
    final class AnkiFactory: @unchecked Sendable {
        private let lock = NSLock()
        private var _sessions: [AnkiWebSession?] = []
        private var _callbacks: [@Sendable (AnkiWebSession) -> Void] = []
        var sessions: [AnkiWebSession?] { lock.withLock { _sessions } }
        var lastCallback: (@Sendable (AnkiWebSession) -> Void)? { lock.withLock { _callbacks.last } }
        func record(_ session: AnkiWebSession?, _ callback: @escaping @Sendable (AnkiWebSession) -> Void) {
            lock.withLock { _sessions.append(session); _callbacks.append(callback) }
        }
    }

    func makeEnvironment(
        secrets: InMemorySecrets = InMemorySecrets(),
        anki: FakeAnki = FakeAnki(),
        translator: FakeTranslator = FakeTranslator(),
        factory: AnkiFactory = AnkiFactory()
    ) -> AppEnvironment {
        AppEnvironment(
            settings: AppSettings(defaults: UserDefaults(suiteName: "AppEnvironmentTests-\(UUID())")!),
            secrets: secrets,
            makeAnkiService: { _, session, callback in
                factory.record(session, callback)
                return anki
            },
            makeTranslationService: { _, _, _ in translator }
        )
    }

    /// `AnkiWebSession.store` is internal to AnkiCore, so tests build sessions from JSON.
    static let sessionJSON = #"{"cookies":{"ankiweb.net":{"ankiweb":"web"}}}"#

    static func decodedSession() throws -> AnkiWebSession {
        try JSONDecoder().decode(AnkiWebSession.self, from: Data(sessionJSON.utf8))
    }

    func signedInSecrets(session: String? = nil) throws -> InMemorySecrets {
        let secrets = InMemorySecrets()
        try secrets.setString("a@b.pl", for: KeychainStore.Account.ankiWebUsername)
        try secrets.setString("pw", for: KeychainStore.Account.ankiWebPassword)
        if let session { try secrets.setString(session, for: KeychainStore.Account.ankiWebSession) }
        return secrets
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

    @Test func signOutForgetsProfileChoiceSoOnboardingStartsAgain() async throws {
        let env = makeEnvironment(secrets: try signedInSecrets())
        env.settings.selectedProfileID = UUID().uuidString
        env.settings.onboardingCompleted = true
        env.signOutOfAnki()
        #expect(env.settings.selectedProfileID.isEmpty)
        #expect(!env.settings.onboardingCompleted)
        #expect(!env.isSignedInToAnki)
    }

    @Test func deletingAllProfileRecordsEmptiesTheStore() throws {
        let container = try ModelContainer(for: ProfileRecord.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = ModelContext(container)
        context.insert(ProfileRecord(.russian))
        var other = LanguageProfile.russian
        other.id = UUID()
        context.insert(ProfileRecord(other))
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<ProfileRecord>()) == 2)
        try context.delete(model: ProfileRecord.self)
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<ProfileRecord>()) == 0)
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

    @Test func apiKeyIsTrimmedMaskedAndRemovable() async throws {
        let env = makeEnvironment()
        #expect(throws: TranslationError.missingAPIKey) { try env.makeTranslator() }
        try await env.saveAPIKey("  sk-abc3f9a \n")
        #expect(env.maskedAPIKey == "•••• 3f9a")
        _ = try env.makeTranslator()
        env.removeAPIKey()
        #expect(!env.hasAPIKey)
    }

    // MARK: AnkiWeb session

    @Test func savedSessionIsPassedToTheService() throws {
        let factory = AnkiFactory()
        let env = makeEnvironment(secrets: try signedInSecrets(session: Self.sessionJSON), factory: factory)
        _ = try env.ankiService()
        #expect(factory.sessions.count == 1)
        #expect(factory.sessions[0] == (try Self.decodedSession()))
    }

    @Test func missingOrUnreadableSessionIsIgnored() throws {
        let factory = AnkiFactory()
        _ = try makeEnvironment(secrets: try signedInSecrets(), factory: factory).ankiService()
        _ = try makeEnvironment(secrets: try signedInSecrets(session: "{not json"), factory: factory).ankiService()
        #expect(factory.sessions.count == 2)
        #expect(factory.sessions.allSatisfy { $0 == nil })
    }

    @Test func sessionChangesArePersistedAndRemovedOnSignOut() async throws {
        let secrets = try signedInSecrets()
        let factory = AnkiFactory()
        let env = makeEnvironment(secrets: secrets, factory: factory)
        _ = try env.ankiService()
        let callback = try #require(factory.lastCallback)
        callback(try Self.decodedSession())
        let stored = try #require(try secrets.string(for: KeychainStore.Account.ankiWebSession))
        #expect(try JSONDecoder().decode(AnkiWebSession.self, from: Data(stored.utf8)) == Self.decodedSession())
        env.signOutOfAnki()
        #expect(try secrets.string(for: KeychainStore.Account.ankiWebSession) == nil)
        // A late callback of the signed-out client must not bring the session back.
        callback(try Self.decodedSession())
        #expect(try secrets.string(for: KeychainStore.Account.ankiWebSession) == nil)
    }

    @Test func signInServiceStartsWithoutSessionAndStoresItsCookies() async throws {
        let secrets = InMemorySecrets()
        let factory = AnkiFactory()
        let env = makeEnvironment(secrets: secrets, factory: factory)
        try await env.signIn(AnkiWebCredentials(username: "a@b.pl", password: "pw"))
        #expect(factory.sessions == [nil])
        let callback = try #require(factory.lastCallback)
        callback(AnkiWebSession())
        #expect(try secrets.string(for: KeychainStore.Account.ankiWebSession) != nil)
        // The service created by signIn is reused: no second factory call.
        _ = try env.ankiService()
        #expect(factory.sessions.count == 1)
    }

    // MARK: OpenAI key validation

    @Test func verifiedKeyIsStored() async throws {
        let translator = FakeTranslator()
        let env = makeEnvironment(translator: translator)
        let check = try await env.saveAPIKey(" sk-abc3f9a ")
        #expect(check == .verified)
        #expect(env.maskedAPIKey == "•••• 3f9a")
        #expect(translator.requests.count == 1)
        #expect(["dom", "kot", "woda", "chleb"].contains(translator.requests[0].text))
    }

    @Test func invalidKeyIsNotStored() async throws {
        let translator = FakeTranslator()
        translator.error = TranslationError.invalidAPIKey
        let env = makeEnvironment(translator: translator)
        await #expect(throws: TranslationError.invalidAPIKey) { try await env.saveAPIKey("sk-bad") }
        #expect(!env.hasAPIKey)
    }

    @Test func emptyKeyIsRejectedWithoutRequest() async {
        let translator = FakeTranslator()
        let env = makeEnvironment(translator: translator)
        await #expect(throws: TranslationError.missingAPIKey) { try await env.saveAPIKey("  ") }
        #expect(translator.requests.isEmpty)
    }

    @Test(arguments: [
        TranslationError.rateLimited,
        TranslationError.api(status: 500, message: nil),
        TranslationError.malformedResponse,
    ])
    func transientTranslationErrorsStoreKeyUnchecked(error: TranslationError) async throws {
        let translator = FakeTranslator()
        translator.error = error
        let env = makeEnvironment(translator: translator)
        #expect(try await env.saveAPIKey("sk-123") == .notChecked)
        #expect(env.hasAPIKey)
    }

    @Test func noNetworkStoresKeyUnchecked() async throws {
        let translator = FakeTranslator()
        translator.error = URLError(.notConnectedToInternet)
        let env = makeEnvironment(translator: translator)
        #expect(try await env.saveAPIKey("sk-123") == .notChecked)
        #expect(env.hasAPIKey)
    }

    /// Records the model and effort the environment passes to the translation factory.
    final class TranslatorFactory: @unchecked Sendable {
        private let lock = NSLock()
        private var calls: [(model: String, effort: String?)] = []
        var last: (model: String, effort: String?)? { lock.withLock { calls.last } }
        func record(_ model: String, _ effort: String?) { lock.withLock { calls.append((model, effort)) } }
    }

    private func environmentRecordingTranslatorSettings(_ factory: TranslatorFactory) -> AppEnvironment {
        let secrets = InMemorySecrets()
        try? secrets.setString("sk-123", for: KeychainStore.Account.openAIAPIKey)
        return AppEnvironment(
            settings: AppSettings(defaults: UserDefaults(suiteName: "AppEnvironmentTests-\(UUID())")!),
            secrets: secrets,
            makeAnkiService: { _, _, _ in FakeAnki() },
            makeTranslationService: { _, model, effort in
                factory.record(model, effort)
                return FakeTranslator()
            }
        )
    }

    @Test func defaultsToTheCheapestModelWithoutReasoning() throws {
        let factory = TranslatorFactory()
        let env = environmentRecordingTranslatorSettings(factory)
        _ = try env.makeTranslator()
        #expect(factory.last?.model == OpenAITranslationService.defaultModel)
        #expect(factory.last?.effort == "none")
    }

    @Test func chosenModelAndEffortAreUsed() throws {
        let factory = TranslatorFactory()
        let env = environmentRecordingTranslatorSettings(factory)
        env.settings.model = "gpt-6.1-terra"
        env.settings.reasoningEffort = "medium"
        _ = try env.makeTranslator()
        #expect(factory.last?.model == "gpt-6.1-terra")
        #expect(factory.last?.effort == "medium")
    }

    @Test func modelsWithoutNoneGetTheLowestAcceptedEffort() throws {
        let factory = TranslatorFactory()
        let env = environmentRecordingTranslatorSettings(factory)
        env.settings.model = "gpt-6.2-sol"
        env.settings.reasoningEffort = "none"
        _ = try env.makeTranslator()
        #expect(factory.last?.effort == "low")
        // The preference is kept: back on Luna "none" applies again.
        env.settings.model = "gpt-6-luna"
        _ = try env.makeTranslator()
        #expect(factory.last?.effort == "none")
    }

    @Test func aModelTypedByHandGetsNoEffort() throws {
        let factory = TranslatorFactory()
        let env = environmentRecordingTranslatorSettings(factory)
        env.settings.model = "my-custom-model"
        _ = try env.makeTranslator()
        #expect(factory.last?.model == "my-custom-model")
        #expect(factory.last?.effort == nil)
    }

    @Test(arguments: [400, 404])
    func rejectedModelStoresKeyAndReportsModel(status: Int) async throws {
        let translator = FakeTranslator()
        translator.error = TranslationError.api(status: status, message: "model_not_found")
        let env = makeEnvironment(translator: translator)
        let check = try await env.saveAPIKey("sk-123")
        #expect(check == .modelRejected(OpenAITranslationService.defaultModel))
        #expect(env.hasAPIKey)
    }
}

@MainActor
struct AppSettingsTests {
    @Test func appearanceDefaultsToSystemAndPersists() {
        let defaults = UserDefaults(suiteName: "AppSettingsTests-\(UUID())")!
        let settings = AppSettings(defaults: defaults)
        #expect(settings.appearance == .system)
        #expect(settings.appearance.colorScheme == nil)
        settings.appearance = .dark
        #expect(AppSettings(defaults: defaults).appearance == .dark)
        #expect(AppSettings(defaults: defaults).appearance.colorScheme == .dark)
    }

    @Test func lookDefaultsToCurrentAndPersists() {
        let defaults = UserDefaults(suiteName: "AppSettingsTests-\(UUID())")!
        let settings = AppSettings(defaults: defaults)
        #expect(settings.look == .current)
        settings.look = .deck
        #expect(AppSettings(defaults: defaults).look == .deck)
        defaults.set("removed-look", forKey: "look")
        #expect(AppSettings(defaults: defaults).look == .current)
    }
}
