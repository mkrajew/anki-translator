import AnkiCore
import Foundation
import Observation

/// AnkiWeb login and OpenAI key entry (onboarding steps 1–2 and Settings).
@Observable
final class AccountViewModel {
    var email = ""
    var password = ""
    var apiKey = ""
    private(set) var isBusy = false
    var errorMessage: String?

    private let services: any AppServices

    init(services: any AppServices) {
        self.services = services
    }

    var canSignIn: Bool {
        !email.trimmingCharacters(in: .whitespaces).isEmpty && !password.isEmpty && !isBusy
    }

    var canSaveKey: Bool {
        !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Returns whether the login succeeded.
    @discardableResult
    func signIn() async -> Bool {
        guard canSignIn else { return false }
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }
        do {
            try await services.signIn(AnkiWebCredentials(
                username: email.trimmingCharacters(in: .whitespaces),
                password: password
            ))
            password = ""
            return true
        } catch {
            errorMessage = ErrorMessage.text(for: error)
            return false
        }
    }

    @discardableResult
    func saveKey() -> Bool {
        errorMessage = nil
        do {
            try services.saveAPIKey(apiKey)
            apiKey = ""
            return true
        } catch {
            errorMessage = ErrorMessage.text(for: error)
            return false
        }
    }
}
