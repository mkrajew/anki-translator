import AnkiCore
import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \ProfileRecord.createdAt) private var records: [ProfileRecord]
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        @Bindable var settings = env.settings
        NavigationStack {
            Form {
                Section("Konta") {
                    NavigationLink {
                        AnkiAccountView()
                    } label: {
                        LabeledContent {
                            Text(env.ankiUsername ?? String(localized: "Niezalogowano"))
                        } label: {
                            Label { Text("AnkiWeb") } icon: { SettingsIcon(systemImage: "rectangle.stack", color: .accentColor) }
                        }
                    }
                    NavigationLink {
                        OpenAIKeyView()
                    } label: {
                        LabeledContent {
                            Text(env.maskedAPIKey ?? String(localized: "Brak"))
                        } label: {
                            Label { Text("Klucz OpenAI") } icon: { SettingsIcon(systemImage: "key", color: Color(.darkGray)) }
                        }
                    }
                }
                Section("Tłumaczenie") {
                    Picker(selection: $settings.baseLanguageCode) {
                        ForEach(Language.all) { Text($0.localizedName()).tag($0.code) }
                    } label: {
                        Label { Text("Język bazowy") } icon: { SettingsIcon(systemImage: "globe", color: .teal) }
                    }
                    LabeledContent {
                        TextField("Model", text: $settings.model)
                            .multilineTextAlignment(.trailing)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    } label: {
                        Label { Text("Model") } icon: { SettingsIcon(systemImage: "cpu", color: .purple) }
                    }
                }
                Section {
                    ForEach(records) { record in
                        NavigationLink {
                            ProfileEditorView(mode: .editing(record), services: env)
                        } label: {
                            ProfileRow(profile: record.profile)
                        }
                    }
                    .onDelete { offsets in
                        for index in offsets { modelContext.delete(records[index]) }
                    }
                    NavigationLink {
                        ProfileEditorView(mode: .new, services: env)
                    } label: {
                        Label("Dodaj profil", systemImage: "plus")
                    }
                } header: {
                    Text("Profile")
                } footer: {
                    Text("Profil łączy język z talią Anki i polami Twojego typu notatki.")
                }
                Section {
                } footer: {
                    Text("Anki Translator \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
                        .frame(maxWidth: .infinity)
                }
            }
            .navigationTitle("Ustawienia")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Gotowe") { dismiss() }
                }
            }
        }
    }
}

private struct ProfileRow: View {
    let profile: LanguageProfile

    var body: some View {
        HStack(spacing: 12) {
            Text(profile.languageCode.uppercased())
                .font(.caption.bold())
                .foregroundStyle(Color.accentColor)
                .frame(width: 30, height: 30)
                .background(Color.accentColor.opacity(0.12), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(profile.language.localizedName())
                Text("Talia \(profile.deckName) · \(profile.notetypeName)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct AnkiAccountView: View {
    @Environment(AppEnvironment.self) private var env
    @State private var confirmSignOut = false

    var body: some View {
        Form {
            Section("Konto AnkiWeb") {
                LabeledContent("E-mail", value: env.ankiUsername ?? "—")
            }
            Section {
                Button("Wyloguj", role: .destructive) { confirmSignOut = true }
            } footer: {
                Text("Wylogowanie usuwa dane logowania z pęku kluczy. Profile zostają.")
            }
        }
        .navigationTitle("AnkiWeb")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Wylogować z AnkiWeb?", isPresented: $confirmSignOut, titleVisibility: .visible) {
            Button("Wyloguj", role: .destructive) { env.signOutOfAnki() }
        }
    }
}

struct OpenAIKeyView: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        OpenAIKeyForm(env: env)
    }
}

private struct OpenAIKeyForm: View {
    let env: AppEnvironment
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: AccountViewModel
    @State private var confirmRemove = false

    init(env: AppEnvironment) {
        self.env = env
        _viewModel = State(initialValue: AccountViewModel(services: env))
    }

    var body: some View {
        Form {
            Section {
                LabeledContent("Obecny klucz", value: env.maskedAPIKey ?? String(localized: "Brak"))
                SecureField("Nowy klucz (sk-…)", text: $viewModel.apiKey)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            } footer: {
                Text("Klucz zostaje w pęku kluczy (Keychain) na tym iPhonie i jest wysyłany tylko do OpenAI.")
            }
            if let message = viewModel.errorMessage {
                Section { Label(message, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red) }
            }
            if let notice = viewModel.noticeMessage {
                Section { Label(notice, systemImage: "exclamationmark.circle.fill").foregroundStyle(.orange) }
            }
            Section {
                Button {
                    Task {
                        // A notice ("not verified") stays visible instead of closing the screen.
                        if await viewModel.saveKey(), viewModel.noticeMessage == nil { dismiss() }
                    }
                } label: {
                    if viewModel.isBusy {
                        ProgressView().frame(maxWidth: .infinity)
                    } else {
                        Text("Zapisz klucz")
                    }
                }
                .disabled(!viewModel.canSaveKey)
            }
            if env.hasAPIKey {
                Section {
                    Button("Usuń klucz", role: .destructive) { confirmRemove = true }
                }
            }
        }
        .navigationTitle("Klucz OpenAI")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Usunąć klucz OpenAI?", isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("Usuń klucz", role: .destructive) { env.removeAPIKey() }
        }
    }
}
