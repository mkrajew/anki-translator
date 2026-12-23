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
    /// Non-fatal outcome of saving the key (stored, but not verified).
    private(set) var noticeMessage: String?

    private let services: any AppServices

    init(services: any AppServices) {
        self.services = services
    }

    var canSignIn: Bool {
        !email.trimmingCharacters(in: .whitespaces).isEmpty && !password.isEmpty && !isBusy
    }

    var canSaveKey: Bool {
        !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isBusy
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
            errorMessage = ErrorMessage.text(for: error, in: services.interfaceLanguage)
            return false
        }
    }

    /// Verifies the key with a trial translation, then stores it. Returns whether it was stored.
    @discardableResult
    func saveKey() async -> Bool {
        guard canSaveKey else { return false }
        isBusy = true
        errorMessage = nil
        noticeMessage = nil
        defer { isBusy = false }
        do {
            let check = try await services.saveAPIKey(apiKey)
            apiKey = ""
            switch check {
            case .verified:
                break
            case .notChecked:
                noticeMessage = services.interfaceLanguage.text("Klucz zapisany, ale nie udało się go sprawdzić. Pierwsze tłumaczenie pokaże, czy działa.")
            case .modelRejected(let model):
                noticeMessage = services.interfaceLanguage.text("Klucz zapisany, ale OpenAI nie przyjęło modelu „\(model)”. Sprawdź nazwę modelu w Ustawieniach.")
            }
            return true
        } catch TranslationError.invalidAPIKey {
            errorMessage = services.interfaceLanguage.text("Nieprawidłowy klucz. Sprawdź, czy został wklejony w całości.")
            return false
        } catch {
            errorMessage = ErrorMessage.text(for: error, in: services.interfaceLanguage)
            return false
        }
    }
}
