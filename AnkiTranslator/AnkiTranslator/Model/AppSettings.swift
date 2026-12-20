import AnkiCore
import Foundation
import Observation

/// Non-secret settings (UserDefaults). Secrets live in the Keychain (`AppEnvironment`).
@Observable
final class AppSettings {
    private let defaults: UserDefaults

    var baseLanguageCode: String {
        didSet { defaults.set(baseLanguageCode, forKey: Keys.baseLanguage) }
    }
    var model: String {
        didSet { defaults.set(model, forKey: Keys.model) }
    }
    /// Reasoning effort preferred by the user; the model may not accept it (`OpenAIModels.effort`).
    var reasoningEffort: String {
        didSet { defaults.set(reasoningEffort, forKey: Keys.reasoningEffort) }
    }
    var selectedProfileID: String {
        didSet { defaults.set(selectedProfileID, forKey: Keys.selectedProfile) }
    }
    var onboardingCompleted: Bool {
        didSet { defaults.set(onboardingCompleted, forKey: Keys.onboardingCompleted) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        baseLanguageCode = defaults.string(forKey: Keys.baseLanguage) ?? Language.polish.code
        model = defaults.string(forKey: Keys.model) ?? OpenAITranslationService.defaultModel
        reasoningEffort = defaults.string(forKey: Keys.reasoningEffort) ?? OpenAIModels.noReasoning
        selectedProfileID = defaults.string(forKey: Keys.selectedProfile) ?? ""
        onboardingCompleted = defaults.bool(forKey: Keys.onboardingCompleted)
    }

    var baseLanguage: Language { .with(code: baseLanguageCode) }

    private enum Keys {
        static let baseLanguage = "baseLanguage"
        static let model = "openAIModel"
        static let reasoningEffort = "openAIReasoningEffort"
        static let selectedProfile = "selectedProfileID"
        static let onboardingCompleted = "onboardingCompleted"
    }
}
