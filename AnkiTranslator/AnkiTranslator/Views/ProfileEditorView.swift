import AnkiCore
import SwiftData
import SwiftUI

/// Profile form (Settings: add/edit; onboarding step 3).
struct ProfileEditorView: View {
    @Environment(\.locale) private var locale
    enum Mode {
        case new
        case onboarding
        case editing(ProfileRecord)
    }

    let mode: Mode
    @Environment(AppEnvironment.self) private var env
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: ProfileEditorViewModel
    @State private var confirmDelete = false
    @State private var showNewDeck = false
    @State private var newDeckName = ""

    /// `language` presets the language of a new profile (shortcut from the translator).
    init(mode: Mode, services: any AppServices, language: Language? = nil) {
        self.mode = mode
        var editing: LanguageProfile?
        if case .editing(let record) = mode { editing = record.profile }
        _viewModel = State(initialValue: ProfileEditorViewModel(services: services, editing: editing, language: language))
    }

    private var isOnboarding: Bool {
        if case .onboarding = mode { true } else { false }
    }

    var body: some View {
        LookForm {
            if isOnboarding {
                Section {
                    OnboardingHeader(step: 3, title: "Pierwszy profil", message: "Wybierz język i talię, do której mają trafiać fiszki. Zmienisz to później w Ustawieniach.")
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
            Section("Język") {
                Picker("Język obcy", selection: $viewModel.language) {
                    ForEach(Language.all.filter { $0.code != env.baseLanguage.code || $0 == viewModel.language }) { language in
                        Text(language.localizedName(in: locale)).tag(language)
                    }
                }
            }
            Section {
                if viewModel.isLoading {
                    HStack { ProgressView(); Text("Pobieram talie i typy notatek…").foregroundStyle(.secondary) }
                }
                Picker("Talia", selection: $viewModel.selectedDeckID) {
                    Text("Wybierz…").tag(Int64?.none)
                    ForEach(viewModel.decks) { deck in Text(deck.name).tag(Int64?.some(deck.id)) }
                }
                Button {
                    newDeckName = ""
                    showNewDeck = true
                } label: {
                    HStack {
                        Label("Nowa talia…", systemImage: "plus.rectangle.on.folder")
                        if viewModel.isCreatingDeck { Spacer(); ProgressView() }
                    }
                }
                .disabled(viewModel.isLoading || viewModel.isCreatingDeck)
                Picker("Typ notatki", selection: Binding(
                    get: { viewModel.selectedNotetypeID },
                    set: { id in Task { await viewModel.selectNotetype(id) } }
                )) {
                    Text("Wybierz…").tag(Int64?.none)
                    ForEach(viewModel.notetypes) { type in Text(type.name).tag(Int64?.some(type.id)) }
                }
            } header: {
                Text("Anki")
            } footer: {
                if isOnboarding {
                    Text("Typ notatki to szablon fiszki w Anki. Jeśli nie masz własnego, wybierz najprostszy: „Basic”.")
                }
            }
            fieldsSection
            if let message = viewModel.errorMessage {
                Section {
                    Label(message, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
                    Button("Spróbuj ponownie") { Task { await viewModel.load() } }
                }
            }
            if case .editing(let record) = mode {
                Section {
                    Button("Usuń profil", role: .destructive) { confirmDelete = true }
                }
                .confirmationDialog("Usunąć profil?", isPresented: $confirmDelete, titleVisibility: .visible) {
                    Button("Usuń profil", role: .destructive) {
                        modelContext.delete(record)
                        dismiss()
                    }
                }
            }
            if isOnboarding {
                Section {
                    Button(action: save) {
                        Text("Zapisz i zacznij").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!viewModel.canSave)
                }
                .listRowBackground(Color.clear)
            }
        }
        .navigationTitle(isOnboarding ? Text(verbatim: "") : Text("Profil"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !isOnboarding {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Zapisz", action: save).disabled(!viewModel.canSave)
                }
            }
        }
        .task { await viewModel.load() }
        .alert("Nowa talia", isPresented: $showNewDeck) {
            TextField("Nazwa talii", text: $newDeckName)
            Button("Anuluj", role: .cancel) {}
            Button("Utwórz") {
                let name = newDeckName
                Task { await viewModel.createDeck(named: name) }
            }
        } message: {
            Text("Talia powstanie na AnkiWeb. „::” tworzy podtalię, np. Języki::Niemiecki.")
        }
    }

    @ViewBuilder
    private var fieldsSection: some View {
        Section {
            if viewModel.isCloze {
                Label("Typy cloze nie są obsługiwane. Wybierz inny typ notatki.", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            } else if viewModel.isLoadingFields {
                HStack { ProgressView(); Text("Pobieram pola…").foregroundStyle(.secondary) }
            } else if !viewModel.mapping.fieldNames.isEmpty {
                Picker("Tekst obcy", selection: Binding(
                    get: { viewModel.mapping.foreignField },
                    set: viewModel.setForeignField
                )) {
                    Text("Wybierz…").tag(String?.none)
                    ForEach(viewModel.mapping.fieldNames, id: \.self) { Text($0).tag(String?.some($0)) }
                }
                Picker("Tłumaczenie", selection: Binding(
                    get: { viewModel.mapping.translationField },
                    set: viewModel.setTranslationField
                )) {
                    Text("Wybierz…").tag(String?.none)
                    ForEach(viewModel.mapping.fieldNames, id: \.self) { Text($0).tag(String?.some($0)) }
                }
            }
        } header: {
            HStack {
                Text("Pola notatki")
                Spacer()
                if viewModel.isAutoMatched {
                    Label("Dopasowano automatycznie", systemImage: "checkmark")
                        .font(.caption)
                        .textCase(nil)
                        .foregroundStyle(.green)
                }
            }
        } footer: {
            Text("Pozostałe pola typu notatki zostaną puste. Karty (np. w obu kierunkach) tworzy Anki według szablonu typu.")
        }
    }

    private func save() {
        guard let profile = viewModel.makeProfile() else { return }
        if case .editing(let record) = mode {
            record.update(from: profile)
        } else {
            modelContext.insert(ProfileRecord(profile))
            env.settings.selectedProfileID = profile.id.uuidString
        }
        try? modelContext.save()
        env.settings.onboardingCompleted = true
        if !isOnboarding { dismiss() }
    }
}
