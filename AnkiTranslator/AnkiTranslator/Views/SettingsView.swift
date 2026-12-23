import AnkiCore
import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \ProfileRecord.createdAt) private var records: [ProfileRecord]
    @Environment(\.modelContext) private var modelContext
    @Environment(\.look) private var look

    /// The known models, plus a model typed by hand in an older version so it is not silently replaced.
    private var modelIDs: [String] {
        let known = OpenAIModels.all.map(\.id)
        return known.contains(env.settings.model) ? known : known + [env.settings.model]
    }

    /// Shows the effort the model will actually get (Sol and Astra have no "none"); the stored preference is kept,
    /// so going back to a model that accepts "none" restores it.
    private func effortSelection(for option: OpenAIModelOption) -> Binding<String> {
        Binding(
            get: { OpenAIModels.effort(preferred: env.settings.reasoningEffort, for: option.id) ?? env.settings.reasoningEffort },
            set: { env.settings.reasoningEffort = $0 }
        )
    }

    private static func modelTitle(_ id: String) -> String {
        switch id {
        case "gpt-6-luna": "Luna · najtańszy i najszybszy"
        case "gpt-6.1-terra": "Terra · bogatsze odpowiedzi"
        case "gpt-6.2-sol": "Sol · wolniejszy"
        case "gpt-6.3-astra": "Astra · flagowy, najdroższy"
        default: id
        }
    }

    private static func effortTitle(_ effort: String) -> String {
        switch effort {
        case "none": "Brak (najszybciej)"
        case "low": "Niskie"
        case "medium": "Średnie"
        case "high": "Wysokie"
        case "xhigh": "Bardzo wysokie"
        case "max": "Maksymalne"
        default: effort
        }
    }

    var body: some View {
        @Bindable var settings = env.settings
        NavigationStack {
            LookForm {
                Section {
                    NavigationLink {
                        AnkiAccountView()
                    } label: {
                        LabeledContent {
                            Text(env.ankiUsername ?? String(localized: "Niezalogowano"))
                        } label: {
                            Label { Text("AnkiWeb") } icon: { LookIcon(systemImage: "rectangle.stack", color: .accentColor) }
                        }
                    }
                    NavigationLink {
                        OpenAIKeyView()
                    } label: {
                        LabeledContent {
                            Text(env.maskedAPIKey ?? String(localized: "Brak"))
                        } label: {
                            Label { Text("Klucz OpenAI") } icon: { LookIcon(systemImage: "key", color: Color(.darkGray)) }
                        }
                    }
                } header: {
                    LookHeader("Konta")
                }
                Section {
                    Picker(selection: $settings.baseLanguageCode) {
                        ForEach(Language.all) { Text($0.localizedName()).tag($0.code) }
                    } label: {
                        Label { Text("Język bazowy") } icon: { LookIcon(systemImage: "globe", color: .teal) }
                    }
                    Picker(selection: $settings.model) {
                        ForEach(modelIDs, id: \.self) { Text(Self.modelTitle($0)).tag($0) }
                    } label: {
                        Label { Text("Model") } icon: { LookIcon(systemImage: "cpu", color: .purple) }
                    }
                    if let option = OpenAIModels.option(for: settings.model) {
                        Picker(selection: effortSelection(for: option)) {
                            ForEach(option.efforts, id: \.self) { Text(Self.effortTitle($0)).tag($0) }
                        } label: {
                            Label { Text("Rozumowanie") } icon: { LookIcon(systemImage: "brain", color: .indigo) }
                        }
                    }
                } header: {
                    LookHeader("Tłumaczenie")
                } footer: {
                    Text("Luna jest najszybsza i najtańsza (ułamek grosza za tłumaczenie). Terra daje bogatsze odpowiedzi, ale kosztuje ok. 1 gr i trwa kilka sekund. Sol i Astra są wolniejsze i droższe oraz wymagają co najmniej niskiego rozumowania. Wyższe rozumowanie to wolniej i drożej; do tłumaczeń wystarcza „Brak”. Koszty orientacyjne.")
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
                        Label { Text("Wersja") } icon: { LookIcon(systemImage: "paintbrush", color: .orange) }
                    }
                } header: {
                    LookHeader("Wygląd")
                } footer: {
                    Text("Wersja testowa: zmiana wyglądu działa od razu, dane są wspólne.")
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
    let profile: LanguageProfile
    @Environment(\.look) private var look

    var body: some View {
        HStack(spacing: 12) {
            badge
            VStack(alignment: .leading, spacing: 2) {
                Text(profile.language.localizedName())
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
        case .current:
            code
                .font(.caption.bold())
                .foregroundStyle(Color.accentColor)
                .frame(width: 30, height: 30)
                .background(Color.accentColor.opacity(0.12), in: Circle())
        case .marker, .marker2:
            code.font(.subheadline.bold()).foregroundStyle(MarkerPalette.accent).frame(minWidth: 30)
        case .deck:
            // A small card on the lemon deck.
            code
                .font(.caption.weight(.heavy))
                .foregroundStyle(.white)
                .frame(width: 36, height: 28)
                .background(DeckPalette.button, in: .rect(cornerRadius: 7))
                .padding(.bottom, 6)
                .background(DeckPalette.lemon, in: .rect(cornerRadius: 7))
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
                    Label("Nie udało się usunąć profili i historii, więc nie wylogowano. Spróbuj ponownie.", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }
            } footer: {
                Text("Wylogowanie usuwa dane logowania z pęku kluczy.")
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

/// "Are you sure?" before signing out: profiles are deleted with the sign-out; an expandable note says what they are.
private struct SignOutConfirmation: View {
    let profileCount: Int
    let historyCount: Int
    let onConfirm: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            LookForm {
                Section {
                    Text("Czy na pewno chcesz się wylogować? Twoje profile (\(profileCount)) i historia tłumaczeń (\(historyCount)) zostaną usunięte.")
                        .font(.headline)
                    DisclosureGroup("Co to są profile?") {
                        Text("Profil to tylko Twoje ustawienie zapisane na tym iPhonie: język, wybrana talia, typ notatki i pola. Nie zawiera fiszek ani innych danych z AnkiWeb — te zostają na koncie. Talie i typy notatek mają numery przypisane do konkretnego konta, dlatego po wylogowaniu profile są usuwane. Po zalogowaniu (też na to samo konto) utworzysz profil od nowa, to kilka dotknięć.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    DisclosureGroup("Co z historią tłumaczeń?") {
                        Text("Historia jest zapisana tylko na tym iPhonie i usuwana razem z profilami, żeby po zmianie konta nie zostały po poprzednim. Dodane fiszki zostają w AnkiWeb.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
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
