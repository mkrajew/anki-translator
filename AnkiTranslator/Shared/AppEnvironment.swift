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
    /// Checks the key with a trial translation, then stores it. An invalid key (401) is not stored.
    @discardableResult
    func saveAPIKey(_ key: String) async throws -> APIKeyCheck
}

/// Outcome of saving an OpenAI key (the key is stored in every case; an invalid key throws instead).
enum APIKeyCheck: Equatable {
    /// The trial translation succeeded.
    case verified
    /// No network, rate limit or another transient error — the key may still be fine.
    case notChecked
    /// The key was accepted but the model name was rejected (HTTP 400/404).
    case modelRejected(String)
}

/// Accounts and service wiring. Secrets only in the Keychain.
@Observable
final class AppEnvironment: AppServices {
    /// One session for every translation, so the connection to OpenAI is reused (a new `URLSession` per request
    /// pays DNS, TCP and TLS each time). 120 s between packets: with high reasoning efforts the stream may be
    /// silent while the model thinks.
    nonisolated static let openAITransport = URLSessionTransport(timeout: 120)

    let settings: AppSettings
    /// One speech engine for the whole app (a view would create a new one on every rebuild).
    let speech = SpeechController()
    private let secrets: any SecretStore
    /// (credentials, saved session, session-change callback) → service.
    private let makeAnkiService: @Sendable (AnkiWebCredentials, AnkiWebSession?, @escaping @Sendable (AnkiWebSession) -> Void) -> any AnkiNoteService
    /// (API key, model, reasoning effort or nil) → service.
    private let makeTranslationService: @Sendable (String, String, String?) -> any TranslationService
    private var cachedAnki: (any AnkiNoteService)?
    /// Session writer of the current `cachedAnki`; deactivated when that client is replaced or signed out.
    private var activeSessionSink: SessionSink?

    private(set) var ankiUsername: String?
    private(set) var apiKey: String?

    init(
        settings: AppSettings = AppSettings(),
        secrets: any SecretStore = SharedData.keychainStores().shared,
        makeAnkiService: @escaping @Sendable (AnkiWebCredentials, AnkiWebSession?, @escaping @Sendable (AnkiWebSession) -> Void) -> any AnkiNoteService = {
            AnkiWebClient(credentials: $0, session: $1 ?? AnkiWebSession(), onSessionChange: $2)
        },
        makeTranslationService: @escaping @Sendable (String, String, String?) -> any TranslationService = { key, model, effort in
            OpenAITranslationService(apiKey: key, model: model, reasoningEffort: effort, transport: AppEnvironment.openAITransport)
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
        return makeTranslationService(apiKey, effectiveModel, effectiveEffort)
    }

    /// The chosen effort, adjusted to what the model accepts (Sol and Astra have no `none`).
    private var effectiveEffort: String? {
        OpenAIModels.effort(preferred: settings.reasoningEffort, for: effectiveModel)
    }

    private var effectiveModel: String {
        let model = settings.model.trimmingCharacters(in: .whitespacesAndNewlines)
        return model.isEmpty ? OpenAITranslationService.defaultModel : model
    }

    // MARK: AnkiWeb session

    /// Saved cookies; an unreadable entry is ignored (a normal login follows).
    private func savedSession() -> AnkiWebSession? {
        guard let json = try? secrets.string(for: KeychainStore.Account.ankiWebSession) else { return nil }
        return try? JSONDecoder().decode(AnkiWebSession.self, from: Data(json.utf8))
    }

    private func activate(_ service: any AnkiNoteService, sink: SessionSink) {
        activeSessionSink?.deactivate()
        activeSessionSink = sink
        cachedAnki = service
    }

    func ankiService() throws -> any AnkiNoteService {
        if let cachedAnki { return cachedAnki }
        guard
            let username = try secrets.string(for: KeychainStore.Account.ankiWebUsername),
            let password = try secrets.string(for: KeychainStore.Account.ankiWebPassword)
        else { throw AppError.notSignedIn }
        let sink = SessionSink(secrets: secrets)
        let service = makeAnkiService(
            AnkiWebCredentials(username: username, password: password),
            savedSession(),
            sink.save
        )
        activate(service, sink: sink)
        return service
    }

    func signIn(_ credentials: AnkiWebCredentials) async throws {
        // No saved session: signing in always performs a fresh login (the callback stores its cookies).
        let sink = SessionSink(secrets: secrets)
        let service = makeAnkiService(credentials, nil, sink.save)
        try await service.login()
        // Password first: the username marks the account as signed in.
        try secrets.setString(credentials.password, for: KeychainStore.Account.ankiWebPassword)
        try secrets.setString(credentials.username, for: KeychainStore.Account.ankiWebUsername)
        activate(service, sink: sink)
        ankiUsername = credentials.username
    }

    @discardableResult
    func saveAPIKey(_ key: String) async throws -> APIKeyCheck {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw TranslationError.missingAPIKey }
        let model = effectiveModel
        let check = try await Self.check(makeTranslationService(trimmed, model, effectiveEffort), model: model)
        try secrets.setString(trimmed, for: KeychainStore.Account.openAIAPIKey)
        apiKey = trimmed
        return check
    }

    /// Trial translation of a word from a short list. Throws `invalidAPIKey` on 401; other failures are not fatal.
    private static func check(_ service: any TranslationService, model: String) async throws -> APIKeyCheck {
        let word = ["dom", "kot", "woda", "chleb"].randomElement() ?? "dom"
        do {
            _ = try await service.translate(TranslationRequest(
                text: word, sourceLanguage: "Polish", targetLanguage: "English", baseLanguage: "Polish"
            ))
            return .verified
        } catch TranslationError.invalidAPIKey {
            throw TranslationError.invalidAPIKey
        } catch TranslationError.api(let status, _) where status == 400 || status == 404 {
            return .modelRejected(model)
        } catch {
            return .notChecked
        }
    }

    // MARK: Settings actions

    /// Signing out also forgets the profile choice: profiles hold the account's deck and note type IDs and are
    /// deleted with the sign-out (`AnkiAccountView` removes the records); the next sign-in starts with a new one.
    func signOutOfAnki() {
        settings.selectedProfileID = ""
        settings.onboardingCompleted = false
        for account in [
            KeychainStore.Account.ankiWebUsername,
            KeychainStore.Account.ankiWebPassword,
            KeychainStore.Account.ankiWebSession,
        ] {
            try? secrets.remove(account)
        }
        activeSessionSink?.deactivate()
        activeSessionSink = nil
        cachedAnki = nil
        ankiUsername = nil
    }

    func removeAPIKey() {
        try? secrets.remove(KeychainStore.Account.openAIAPIKey)
        apiKey = nil
    }
}

/// Writes a client's session to the Keychain (never logged) until deactivated, so a late callback
/// of a replaced or signed-out client cannot overwrite the current account's session.
nonisolated private final class SessionSink: @unchecked Sendable {
    private let lock = NSLock()
    private let secrets: any SecretStore
    private var isActive = true

    init(secrets: any SecretStore) {
        self.secrets = secrets
    }

    func deactivate() {
        lock.withLock { isActive = false }
    }

    func save(_ session: AnkiWebSession) {
        guard let data = try? JSONEncoder().encode(session), let json = String(data: data, encoding: .utf8) else { return }
        lock.withLock {
            if isActive { try? secrets.setString(json, for: KeychainStore.Account.ankiWebSession) }
        }
    }
}
