import SwiftData
import SwiftUI

/// Chooses between onboarding (login → OpenAI key → first profile) and the translator.
struct RootView: View {
    @Environment(AppEnvironment.self) private var env
    @Query private var records: [ProfileRecord]

    var body: some View {
        Group {
            if !env.isSignedInToAnki {
                AnkiLoginStep(services: env)
            } else if !env.hasAPIKey {
                OpenAIKeyStep(services: env)
            } else if records.isEmpty && !env.settings.onboardingCompleted {
                NavigationStack {
                    ProfileEditorView(mode: .onboarding, services: env)
                }
            } else {
                TranslatorView(services: env)
            }
        }
        .interfaceLanguage(env.interfaceLanguage)
        .preferredColorScheme(env.settings.appearance.colorScheme)
        .animation(.default, value: env.isSignedInToAnki)
        .animation(.default, value: env.hasAPIKey)
    }
}
