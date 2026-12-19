import AnkiCore
import Foundation
import Observation

/// What view models need from the app (accounts, services, settings); fakes in tests.
protocol AppServices: AnyObject {
    var baseLanguage: Language { get }
    func makeTranslator() throws -> any TranslationService
    func ankiService() throws -> any AnkiNoteService
    /// Logs in; on success stores the credentials in the Keychain.
    func signIn(_ credentials: AnkiWebCredentials) async throws
    func saveAPIKey(_ key: String) throws
}

/// Accounts and service wiring. Secrets only in the Keychain.
@Observable
final class AppEnvironment: AppServices {
    let settings: AppSettings
    private let secrets: any SecretStore
    private let makeAnkiService: @Sendable (AnkiWebCredentials) -> any AnkiNoteService
    private let makeTranslationService: @Sendable (String, String) -> any TranslationService
    private var cachedAnki: (any AnkiNoteService)?

    private(set) var ankiUsername: String?
    private(set) var apiKey: String?

    init(
        settings: AppSettings = AppSettings(),
        secrets: any SecretStore = KeychainStore(),
        makeAnkiService: @escaping @Sendable (AnkiWebCredentials) -> any AnkiNoteService = { AnkiWebClient(credentials: $0) },
        makeTranslationService: @escaping @Sendable (String, String) -> any TranslationService = { key, model in
            OpenAITranslationService(
                apiKey: key,
                model: model,
                // Other models may reject `reasoning.effort: none`.
                reasoningEffort: model == OpenAITranslationService.defaultModel
                    ? OpenAITranslationService.defaultReasoningEffort : nil
            )
        }
    ) {
        self.settings = settings
        self.secrets = secrets
        self.makeAnkiService = makeAnkiService
        self.makeTranslationService = makeTranslationService
        let hasPassword = (try? secrets.string(for: KeychainStore.Account.ankiWebPassword)) != nil
        ankiUsername = hasPassword ? try? secrets.string(for: KeychainStore.Account.ankiWebUsername) : nil
        apiKey = try? secrets.string(for: KeychainStore.Account.openAIAPIKey)
    }

    var baseLanguage: Language { settings.baseLanguage }
    var isSignedInToAnki: Bool { ankiUsername != nil }
    var hasAPIKey: Bool { apiKey?.isEmpty == false }
    /// `•••• 3f9a`
    var maskedAPIKey: String? {
        guard let apiKey, !apiKey.isEmpty else { return nil }
        return "•••• " + apiKey.suffix(4)
    }

    // MARK: AppServices

    func makeTranslator() throws -> any TranslationService {
        guard let apiKey, !apiKey.isEmpty else { throw TranslationError.missingAPIKey }
        let model = settings.model.trimmingCharacters(in: .whitespacesAndNewlines)
        return makeTranslationService(apiKey, model.isEmpty ? OpenAITranslationService.defaultModel : model)
    }

    func ankiService() throws -> any AnkiNoteService {
        if let cachedAnki { return cachedAnki }
        guard
            let username = try secrets.string(for: KeychainStore.Account.ankiWebUsername),
            let password = try secrets.string(for: KeychainStore.Account.ankiWebPassword)
        else { throw AppError.notSignedIn }
        let service = makeAnkiService(AnkiWebCredentials(username: username, password: password))
        cachedAnki = service
        return service
    }

    func signIn(_ credentials: AnkiWebCredentials) async throws {
        let service = makeAnkiService(credentials)
        try await service.login()
        // Password first: the username marks the account as signed in.
        try secrets.setString(credentials.password, for: KeychainStore.Account.ankiWebPassword)
        try secrets.setString(credentials.username, for: KeychainStore.Account.ankiWebUsername)
        cachedAnki = service
        ankiUsername = credentials.username
    }

    func saveAPIKey(_ key: String) throws {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw TranslationError.missingAPIKey }
        try secrets.setString(trimmed, for: KeychainStore.Account.openAIAPIKey)
        apiKey = trimmed
    }

    // MARK: Settings actions

    func signOutOfAnki() {
        for account in [
            KeychainStore.Account.ankiWebUsername,
            KeychainStore.Account.ankiWebPassword,
            KeychainStore.Account.ankiWebSession,
        ] {
            try? secrets.remove(account)
        }
        cachedAnki = nil
        ankiUsername = nil
    }

    func removeAPIKey() {
        try? secrets.remove(KeychainStore.Account.openAIAPIKey)
        apiKey = nil
    }
}
