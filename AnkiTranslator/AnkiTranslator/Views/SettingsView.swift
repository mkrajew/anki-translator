import AnkiCore
import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(\.locale) private var locale
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \ProfileRecord.createdAt) private var records: [ProfileRecord]
    @Environment(\.modelContext) private var modelContext
    @Environment(\.look) private var look

    var body: some View {
        @Bindable var settings = env.settings
        NavigationStack {
            LookForm {
                Section {
                    NavigationLink {
                        AnkiAccountView()
                    } label: {
                        LabeledContent {
                            if let username = env.ankiUsername { Text(username) } else { Text("Niezalogowano") }
                        } label: {
                            Label { Text("AnkiWeb") } icon: { LookIcon(systemImage: "rectangle.stack", color: .accentColor) }
                        }
                    }
                    NavigationLink {
                        OpenAIKeyView()
                    } label: {
                        LabeledContent {
                            if let key = env.maskedAPIKey { Text(key) } else { Text("Brak") }
                        } label: {
                            Label { Text("Klucz OpenAI") } icon: { LookIcon(systemImage: "key", color: Color(.darkGray)) }
                        }
                    }
                } header: {
                    LookHeader("Konta")
                }
                Section {
                    Picker(selection: $settings.baseLanguageCode) {
                        ForEach(Language.all) { Text($0.localizedName(in: locale)).tag($0.code) }
                    } label: {
                        Label { Text("Język bazowy") } icon: { LookIcon(systemImage: "globe", color: .teal) }
                    }
                    NavigationLink {
                        ModelSettingsView(settings: settings)
                    } label: {
                        LabeledContent {
                            ModelSummary(settings: settings)
                        } label: {
                            Label { Text("Model") } icon: { LookIcon(systemImage: "cpu", color: .purple) }
                        }
                    }
                } header: {
                    LookHeader("Tłumaczenie")
                }
                .tint(look.pickerValue)
                Section {
                    Picker(selection: $settings.appearance) {
                        ForEach(Appearance.allCases) { Text($0.title).tag($0) }
                    } label: {
                        Label { Text("Motyw") } icon: { LookIcon(systemImage: "circle.lefthalf.filled", color: .gray) }
                    }
                    Picker(selection: $settings.look) {
                        ForEach(AppLook.allCases) { Text($0.title).tag($0) }
                    } label: {
                        Label { Text("Styl") } icon: { LookIcon(systemImage: "paintbrush", color: .orange) }
                    }
                } header: {
                    LookHeader("Wygląd")
                }
                .tint(look.pickerValue)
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
                    LookHeader("Profile")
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
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Gotowe") { dismiss() }
                }
            }
        }
    }
}

private struct ProfileRow: View {
    @Environment(\.locale) private var locale
    let profile: LanguageProfile
    @Environment(\.look) private var look

    var body: some View {
        HStack(spacing: 12) {
            badge
            VStack(alignment: .leading, spacing: 2) {
                Text(profile.language.localizedName(in: locale))
                Text("Talia \(profile.deckName) · \(profile.notetypeName)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private var badge: some View {
        let code = Text(profile.languageCode.uppercased())
        switch look {
        case .basic:
            code
                .font(.caption.bold())
                .foregroundStyle(Color.accentColor)
                .frame(width: 30, height: 30)
                .background(Color.accentColor.opacity(0.12), in: Circle())
        case .modern:
            code.font(.subheadline.bold()).foregroundStyle(ModernPalette.accent).frame(minWidth: 30)
        }
    }
}

struct AnkiAccountView: View {
    @Environment(AppEnvironment.self) private var env
    @State private var confirmSignOut = false
    @State private var signOutError = false
    @Environment(\.modelContext) private var modelContext
    @Query private var profiles: [ProfileRecord]
    @Query private var history: [HistoryRecord]

    var body: some View {
        LookForm {
            Section("Konto AnkiWeb") {
                LabeledContent("E-mail", value: env.ankiUsername ?? "—")
            }
            Section {
                Button("Wyloguj", role: .destructive) { confirmSignOut = true }
                if signOutError {
                    Label("Nie wylogowano, bo nie udało się usunąć profili i historii. Spróbuj ponownie.", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }
            }
        }
        .navigationTitle("AnkiWeb")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $confirmSignOut) {
            SignOutConfirmation(profileCount: profiles.count, historyCount: history.count) {
                // Sign out only after the profiles are gone: otherwise the old account's IDs would stay active.
                do {
                    try modelContext.delete(model: ProfileRecord.self)
                    try modelContext.delete(model: HistoryRecord.self)
                    try modelContext.save()
                    env.signOutOfAnki()
                } catch {
                    modelContext.rollback()
                    signOutError = true
                }
            }
            .presentationDetents([.medium, .large])
        }
    }
}

/// Before signing out: what will be deleted from this iPhone (profiles, history) and what stays.
private struct SignOutConfirmation: View {
    let profileCount: Int
    let historyCount: Int
    let onConfirm: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            LookForm {
                Section {
                    row("Profile", detail: "Język, talia i pola notatki", count: profileCount)
                    row("Historia tłumaczeń", detail: "Zapisana tylko na tym iPhonie", count: historyCount)
                } header: {
                    LookHeader("Zostaną usunięte")
                } footer: {
                    Text("Fiszki w AnkiWeb i klucz OpenAI zostają. Po ponownym zalogowaniu utworzysz profile od nowa.")
                }
                Section {
                    Button("Wyloguj i usuń dane", role: .destructive) {
                        dismiss()
                        onConfirm()
                    }
                    Button("Anuluj", role: .cancel) { dismiss() }
                }
            }
            .navigationTitle("Wylogować?")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func row(_ title: LocalizedStringKey, detail: LocalizedStringKey, count: Int) -> some View {
        LabeledContent {
            Text(count, format: .number)
        } label: {
            Text(title)
            Text(detail)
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
        LookForm {
            Section {
                LabeledContent {
                    if let key = env.maskedAPIKey { Text(key) } else { Text("Brak") }
                } label: {
                    Text("Obecny klucz")
                }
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
