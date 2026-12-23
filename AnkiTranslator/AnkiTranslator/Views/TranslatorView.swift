import AnkiCore
import SwiftData
import SwiftUI

struct TranslatorView: View {
    @Environment(AppEnvironment.self) private var env
    @Query(sort: \ProfileRecord.createdAt) private var records: [ProfileRecord]
    @State private var viewModel: TranslatorViewModel
    @State private var showSettings = false
    @State private var showLanguagePicker = false
    @State private var showHistory = false
    @Environment(\.modelContext) private var modelContext
    /// Language for which the new-profile form is open (shortcut from "Brak profilu").
    @State private var profileLanguage: Language?
    @FocusState private var inputFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(services: AppEnvironment) {
        let code = services.settings.foreignLanguageCode
        _viewModel = State(initialValue: TranslatorViewModel(services: services, foreignLanguage: code.isEmpty ? nil : .with(code: code)))
    }

    /// Profiles for the chosen language, in creation order.
    private var profiles: [LanguageProfile] {
        records.map(\.profile).filter { $0.languageCode == viewModel.foreignLanguage.code }
    }

    /// The chosen profile when it belongs to the language, else the first one for the language; `nil` without any.
    private var profile: LanguageProfile? { profile(for: viewModel.foreignLanguage.code) }

    private func profile(for code: String) -> LanguageProfile? {
        LanguageProfile.choose(for: code, from: records.map(\.profile), selectedID: env.settings.selectedProfileID)
    }

    var body: some View {
        NavigationStack {
            screen
            .navigationTitle("Tłumacz")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Historia", systemImage: "clock") {
                        // Drop the keyboard first: otherwise the bottom bar keeps its place while the sheet is open.
                        inputFocused = false
                        showHistory = true
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Ustawienia", systemImage: "gearshape") { showSettings = true }
                }
            }
            // White title and icons on the blue ground.
            .toolbarColorScheme(look == .deck ? .dark : nil, for: .navigationBar)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView().lookTheme(look)
        }
        .sheet(isPresented: $showLanguagePicker) {
            LanguagePickerView(
                selected: viewModel.foreignLanguage,
                base: viewModel.baseLanguage,
                recent: env.settings.recentLanguageCodes,
                withProfile: Set(records.map(\.languageCode)),
                onSelect: chooseLanguage
            )
            .lookTheme(look)
        }
        .sheet(isPresented: $showHistory) {
            HistoryView(baseLanguage: viewModel.baseLanguage, onSelect: openFromHistory).lookTheme(look)
        }
        .sheet(item: $profileLanguage) { language in
            NewProfileSheet(language: language).lookTheme(look)
        }
        .fontDesign(look.fontDesign)
        .environment(env.speech)
        .environment(\.look, look)
        .task {
            viewModel.history = HistoryStore(context: modelContext)
            // Update from v0.3: the language follows the profile that was selected before.
            if env.settings.foreignLanguageCode.isEmpty {
                let selected = records.first { $0.id.uuidString == env.settings.selectedProfileID } ?? records.first
                if let selected { chooseLanguage(selected.profile.language) }
            }
            fixForeignLanguageIfEqualToBase()
            #if DEBUG
            if let text = DebugFakes.initialInput, viewModel.input.isEmpty, viewModel.result == nil {
                viewModel.input = text
                translate()
            }
            #endif
        }
        .onChange(of: env.settings.baseLanguageCode) { fixForeignLanguageIfEqualToBase() }
        .onChange(of: profile) { _, new in
            // Opening a history entry switches the language, and with it the profile: the result is already right.
            if let result = viewModel.result, result.profile == new { return }
            // A profile created from the "no profile" banner joins the translation that is already on screen.
            if let new, let result = viewModel.result, result.profile == nil {
                Task { await viewModel.attachProfile(new) }
            } else if look == .marker2, let new, viewModel.result?.foreign.code == new.languageCode {
                // Here the deck belongs to the card: another deck does not concern the translation.
                Task { await viewModel.changeProfile(to: new) }
            } else {
                viewModel.resetResult()
            }
        }
        // In the deck look the card has to land in the deck first (`DeckTranslator`).
        .sensoryFeedback(.success, trigger: viewModel.hasAdded) { _, added in added && look != .deck }
        // A light tap when the result appears.
        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.6), trigger: viewModel.result != nil) { _, shown in shown }
    }

    // MARK: Looks

    /// The same view model and actions in every look, so switching keeps the translation on screen.
    @ViewBuilder
    private var screen: some View {
        switch look {
        case .current: currentScreen
        case .marker: MarkerTranslator(viewModel: viewModel, context: screenContext, inputFocused: $inputFocused)
        case .marker2: Marker2Translator(viewModel: viewModel, context: screenContext, inputFocused: $inputFocused)
        case .deck: DeckTranslator(viewModel: viewModel, context: screenContext, inputFocused: $inputFocused)
        }
    }

    private var look: AppLook { env.settings.look }

    private var screenContext: TranslatorScreenContext {
        TranslatorScreenContext(
            profile: profile,
            profiles: profiles,
            selectProfile: { env.settings.selectedProfileID = $0.uuidString },
            createProfile: { profileLanguage = $0 },
            pickLanguage: { showLanguagePicker = true },
            translate: translate,
            add: add,
            startNew: startNewTranslation
        )
    }

    private var currentScreen: some View {
        ScrollView {
            VStack(spacing: 14) {
                if let profile {
                    DeckMenu(
                        current: profile,
                        profiles: profiles,
                        onSelect: { env.settings.selectedProfileID = $0.uuidString },
                        isDisabled: viewModel.isTranslating || viewModel.isAdding
                    )
                } else {
                    NoProfileChip(
                        language: viewModel.foreignLanguage,
                        isDisabled: viewModel.isTranslating,
                        action: { profileLanguage = viewModel.foreignLanguage }
                    )
                }
                if viewModel.result == nil {
                    DirectionCard(viewModel: viewModel) { showLanguagePicker = true }
                        .transition(BlurReveal(rises: false, reduceMotion: reduceMotion))
                }
                // The input card becomes the source card of the result, and back.
                SourceCard(viewModel: viewModel, onNewTranslation: startNewTranslation) {
                    inputContent
                }
                .environment(env.speech)
                if viewModel.result != nil {
                    ResultSections(
                        viewModel: viewModel,
                        onCreateProfile: { profileLanguage = $0 }
                    )
                    .environment(env.speech)
                    .onDisappear { env.speech.stop() }
                    // The tiles reveal themselves one by one; going back they blur away together.
                    .transition(AsymmetricTransition(
                        insertion: IdentityTransition(),
                        removal: BlurReveal(rises: false, reduceMotion: reduceMotion)
                    ))
                } else if viewModel.reversed {
                    hint
                        .transition(BlurReveal(rises: false, reduceMotion: reduceMotion))
                }
                if let message = viewModel.errorMessage {
                    Banner(systemImage: "exclamationmark.triangle.fill", tint: .red) {
                        Text(message)
                    }
                }
            }
            .animation(ResultMotion.screen(showingResult: viewModel.result != nil), value: viewModel.result != nil)
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 12)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color(.systemGroupedBackground))
        // No bar backdrop behind the buttons: they float over the content.
        .safeAreaInset(edge: .bottom) {
            TranslatorActionButton(
                viewModel: viewModel,
                onTranslate: translate,
                onNewTranslation: startNewTranslation,
                onAdd: add
            )
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 12)
        }
    }

    // MARK: Input

    /// Contents of the source card before translating.
    private var inputContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            CardLabel(verbatim: viewModel.sourceLanguage.localizedName())
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                TextField("Wpisz słowo, zwrot lub zdanie…", text: $viewModel.input, axis: .vertical)
                    .font(.title2)
                    .lineLimit(3...8)
                    .focused($inputFocused)
                ClearInputButton(text: $viewModel.input) { inputFocused = true }
            }
            Text("\(viewModel.input.count) / \(TranslatorViewModel.maxInputLength)")
                .font(.footnote)
                .foregroundStyle(.tertiary)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private var hint: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "lightbulb")
                .foregroundStyle(.secondary)
            Text("Słyszysz słowo, ale nie wiesz jak się pisze? Wpisz je fonetycznie w swoim języku, a aplikacja odtworzy zapis.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 6)
    }

    private func chooseLanguage(_ language: Language) {
        if viewModel.selectLanguage(language) { env.settings.chooseForeignLanguage(language) }
    }

    /// Shows a history entry on this screen (its language and direction too); no request to OpenAI.
    private func openFromHistory(_ entry: HistoryEntry) {
        guard entry.baseCode == viewModel.baseLanguage.code else { return }
        env.speech.stop()
        env.settings.chooseForeignLanguage(.with(code: entry.foreignCode))
        let target = profile(for: entry.foreignCode)
        Task { await viewModel.open(entry, using: target) }
    }

    /// The base language may have been changed in Settings to the chosen foreign one: pick another.
    private func fixForeignLanguageIfEqualToBase() {
        guard viewModel.foreignLanguage.code == viewModel.baseLanguage.code else { return }
        chooseLanguage(.defaultForeign(base: viewModel.baseLanguage))
    }

    /// Clears input and result, then focuses the input (after the field has appeared).
    private func startNewTranslation() {
        viewModel.startNewTranslation()
        Task { inputFocused = true }
    }

    private func translate() {
        inputFocused = false
        Task { await viewModel.translate(using: profile) }
    }

    private func add() {
        Task { await viewModel.add() }
    }
}

/// New-profile form in a sheet, with the language preset.
private struct NewProfileSheet: View {
    let language: Language
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ProfileEditorView(mode: .new, services: env, language: language)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Anuluj") { dismiss() }
                    }
                }
        }
    }
}
