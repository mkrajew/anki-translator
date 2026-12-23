import AnkiCore
import Foundation
import Observation

/// Non-secret settings (UserDefaults in the App Group, shared with the Share Extension). Secrets live in the Keychain (`AppEnvironment`).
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
    /// The foreign language chosen on the translator screen; empty until chosen (then derived from the profile).
    var foreignLanguageCode: String {
        didSet { defaults.set(foreignLanguageCode, forKey: Keys.foreignLanguage) }
    }
    /// Recently chosen foreign languages, newest first.
    var recentLanguageCodes: [String] {
        didSet { defaults.set(recentLanguageCodes, forKey: Keys.recentLanguages) }
    }
    var selectedProfileID: String {
        didSet { defaults.set(selectedProfileID, forKey: Keys.selectedProfile) }
    }
    var onboardingCompleted: Bool {
        didSet { defaults.set(onboardingCompleted, forKey: Keys.onboardingCompleted) }
    }
    /// Light / dark / follow the system; applied in the app and in the Share Extension.
    var appearance: Appearance {
        didSet { defaults.set(appearance.rawValue, forKey: Keys.appearance) }
    }
    /// Basic or Modern; the Share Extension is always Basic.
    var look: AppLook {
        didSet { defaults.set(look.rawValue, forKey: Keys.look) }
    }

    init(defaults: UserDefaults = SharedData.defaults()) {
        self.defaults = defaults
        baseLanguageCode = defaults.string(forKey: Keys.baseLanguage) ?? Language.polish.code
        model = defaults.string(forKey: Keys.model) ?? OpenAITranslationService.defaultModel
        reasoningEffort = defaults.string(forKey: Keys.reasoningEffort) ?? OpenAIModels.noReasoning
        selectedProfileID = defaults.string(forKey: Keys.selectedProfile) ?? ""
        foreignLanguageCode = defaults.string(forKey: Keys.foreignLanguage) ?? ""
        recentLanguageCodes = defaults.stringArray(forKey: Keys.recentLanguages) ?? []
        onboardingCompleted = defaults.bool(forKey: Keys.onboardingCompleted)
        appearance = defaults.string(forKey: Keys.appearance).flatMap(Appearance.init(rawValue:)) ?? .system
        look = defaults.string(forKey: Keys.look).flatMap(AppLook.init(rawValue:)) ?? .basic
    }

    var baseLanguage: Language { .with(code: baseLanguageCode) }

    /// Called by the app at launch: a new installation gets the iPhone's language as the base one, and keeps it
    /// until it is changed in Settings. An installation from before this keeps Polish, the old default, which
    /// was not written down unless changed.
    static func chooseInitialBaseLanguage(
        defaults: UserDefaults = SharedData.defaults(),
        isNewInstallation: Bool,
        preferredLanguages: [String] = Locale.preferredLanguages
    ) {
        guard defaults.object(forKey: Keys.baseLanguage) == nil else { return }
        let language = isNewInstallation ? Language.phoneDefault(preferredLanguages: preferredLanguages) : .polish
        defaults.set(language.code, forKey: Keys.baseLanguage)
    }

    /// Remembers a chosen foreign language and moves it to the top of the recent ones.
    func chooseForeignLanguage(_ language: Language) {
        foreignLanguageCode = language.code
        recentLanguageCodes = Language.recording(language.code, in: recentLanguageCodes)
    }

    /// Every key the app stores (for migration from `UserDefaults.standard`).
    static let storedKeys = [
        Keys.baseLanguage, Keys.model, Keys.reasoningEffort, Keys.foreignLanguage,
        Keys.recentLanguages, Keys.selectedProfile, Keys.onboardingCompleted,
    ]

    private enum Keys {
        static let baseLanguage = "baseLanguage"
        static let model = "openAIModel"
        static let reasoningEffort = "openAIReasoningEffort"
        static let foreignLanguage = "foreignLanguageCode"
        static let recentLanguages = "recentLanguageCodes"
        static let selectedProfile = "selectedProfileID"
        static let onboardingCompleted = "onboardingCompleted"
        static let appearance = "appearance"
        static let look = "look"
    }
}
