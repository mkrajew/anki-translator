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
        let forLanguage = records.map(\.profile).filter { $0.languageCode == code }
        return forLanguage.first { $0.id.uuidString == env.settings.selectedProfileID } ?? forLanguage.first
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if let profile {
                        deckMenu(current: profile)
                    } else {
                        noProfileChip
                    }
                    if viewModel.result != nil {
                        ResultSections(
                            viewModel: viewModel,
                            onNewTranslation: startNewTranslation,
                            onCreateProfile: { profileLanguage = $0 }
                        )
                        .environment(env.speech)
                        .onDisappear { env.speech.stop() }
                    } else {
                        inputSections
                    }
                    if let message = viewModel.errorMessage {
                        Banner(systemImage: "exclamationmark.triangle.fill", tint: .red) {
                            Text(message)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 4)
                .padding(.bottom, 12)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color(.systemGroupedBackground))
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
            .safeAreaInset(edge: .bottom) {
                actionButton
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(.bar)
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
        .sheet(isPresented: $showLanguagePicker) {
            LanguagePickerView(
                selected: viewModel.foreignLanguage,
                base: viewModel.baseLanguage,
                recent: env.settings.recentLanguageCodes,
                withProfile: Set(records.map(\.languageCode)),
                onSelect: chooseLanguage
            )
        }
        .sheet(isPresented: $showHistory) {
            HistoryView(baseLanguage: viewModel.baseLanguage, onSelect: openFromHistory)
        }
        .sheet(item: $profileLanguage) { language in
            NewProfileSheet(language: language)
        }
        .task {
            viewModel.history = HistoryStore(context: modelContext)
            // Update from v0.3: the language follows the profile that was selected before.
            if env.settings.foreignLanguageCode.isEmpty {
                let selected = records.first { $0.id.uuidString == env.settings.selectedProfileID } ?? records.first
                if let selected { chooseLanguage(selected.profile.language) }
            }
            fixForeignLanguageIfEqualToBase()
        }
        .onChange(of: env.settings.baseLanguageCode) { fixForeignLanguageIfEqualToBase() }
        .onChange(of: profile) { _, new in
            // Opening a history entry switches the language, and with it the profile: the result is already right.
            if let result = viewModel.result, result.profile == new { return }
            // A profile created from the "no profile" banner joins the translation that is already on screen.
            if let new, let result = viewModel.result, result.profile == nil {
                Task { await viewModel.attachProfile(new) }
            } else {
                viewModel.resetResult()
            }
        }
        .sensoryFeedback(.success, trigger: viewModel.hasAdded) { _, added in added }
    }

    // MARK: Input

    private var inputSections: some View {
        VStack(spacing: 14) {
            directionCard
            Card {
                VStack(alignment: .leading, spacing: 10) {
                    CardLabel(verbatim: viewModel.sourceLanguage.localizedName())
                    TextField("Wpisz słowo, zwrot lub zdanie…", text: $viewModel.input, axis: .vertical)
                        .font(.title2)
                        .lineLimit(3...8)
                        .focused($inputFocused)
                        .submitLabel(.go)
                        .onSubmit(translate)
                    Text("\(viewModel.input.count) / \(TranslatorViewModel.maxInputLength)")
                        .font(.footnote)
                        .foregroundStyle(.tertiary)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            if viewModel.reversed {
                hint
            }
        }
    }

    /// "PL ⇄ [język]": the base language is fixed, the foreign one is chosen from the list of all languages.
    private var directionCard: some View {
        let source = viewModel.sourceLanguage
        let target = viewModel.targetLanguage
        return Card {
            HStack {
                languageSlot("z", source, isForeign: viewModel.reversed)
                    .frame(maxWidth: .infinity)
                Button {
                    withAnimation { viewModel.swapDirection() }
                } label: {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.body.weight(.semibold))
                        .frame(width: 44, height: 44)
                        .background(Color.accentColor.opacity(0.12), in: Circle())
                }
                .disabled(viewModel.isTranslating)
                .accessibilityLabel("Zamień kierunek tłumaczenia")
                languageSlot("na", target, isForeign: !viewModel.reversed)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    @ViewBuilder
    private func languageSlot(_ caption: LocalizedStringKey, _ language: Language, isForeign: Bool) -> some View {
        let label = VStack(spacing: 2) {
            Text(caption).font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 4) {
                Text(language.localizedName()).font(.headline)
                if isForeign { Image(systemName: "chevron.down").font(.caption2).foregroundStyle(.secondary) }
            }
        }
        if isForeign {
            Button { showLanguagePicker = true } label: { label.contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .disabled(viewModel.isTranslating)
                .accessibilityLabel("Wybierz język: \(language.localizedName())")
        } else {
            label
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

    private func deckMenu(current: LanguageProfile) -> some View {
        Menu {
            // Several profiles for the language: the user chooses; others are not offered.
            Picker("Profil", selection: Binding(
                get: { current.id },
                set: { env.settings.selectedProfileID = $0.uuidString }
            )) {
                ForEach(profiles) { profile in
                    Text("\(profile.deckName) · \(profile.notetypeName)").tag(profile.id)
                }
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "rectangle.stack").foregroundStyle(Color.accentColor)
                Text("Talia **\(current.deckName)**")
                Image(systemName: "chevron.down").font(.caption2).foregroundStyle(.secondary)
            }
            .font(.subheadline)
            .foregroundStyle(.primary)
            .padding(.horizontal, 14)
            .frame(height: 36)
            .background(Color(.secondarySystemGroupedBackground), in: Capsule())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .disabled(viewModel.isTranslating || viewModel.isAdding)
    }

    /// No profile for the chosen language: translating still works; the chip leads to creating one.
    private var noProfileChip: some View {
        Button { profileLanguage = viewModel.foreignLanguage } label: {
            HStack(spacing: 8) {
                Image(systemName: "rectangle.stack.badge.plus").foregroundStyle(Color.accentColor)
                Text("Brak profilu dla języka: \(viewModel.foreignLanguage.localizedName())")
                Text("Utwórz").fontWeight(.semibold).foregroundStyle(Color.accentColor)
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 14)
            .frame(height: 36)
            .background(Color(.secondarySystemGroupedBackground), in: Capsule())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, alignment: .leading)
        .disabled(viewModel.isTranslating)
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
        chooseLanguage(.with(code: viewModel.baseLanguage.code == "en" ? "ru" : "en"))
    }

    // MARK: Bottom button

    @ViewBuilder
    private var actionButton: some View {
        if viewModel.result == nil {
            Button(action: translate) {
                Group {
                    if viewModel.isTranslating {
                        ProgressView()
                    } else {
                        Label("Przetłumacz", systemImage: "character.bubble")
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!viewModel.canTranslate)
        } else if viewModel.result?.profile == nil {
            // No profile for this language: nothing to add; the banner under the translation leads to creating one.
            Button(action: startNewTranslation) {
                Text("Nowe tłumaczenie").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
        } else if viewModel.hasAdded {
            Button(action: startNewTranslation) {
                Text("Nowe tłumaczenie").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
        } else {
            // One button for every status (a different branch would be a new view and blink on every recheck).
            let isDuplicate = if case .duplicate = viewModel.duplicateStatus { true } else { false }
            // While a recheck runs (another option chosen) the button keeps its look and only ignores taps;
            // `.disabled` would dim it on every switch.
            let isRechecking = viewModel.isCheckingDuplicates && viewModel.duplicateStatus != .checking
            Button(action: add) {
                // The same structure for both labels, so a status change swaps text, not views.
                addLabel(isDuplicate ? "Dodaj mimo to" : "Dodaj do Anki", systemImage: isDuplicate ? "exclamationmark.triangle" : "plus")
            }
            .buttonStyle(.borderedProminent)
            .tint(isDuplicate ? .orange : .accentColor)
            .disabled(!viewModel.canAdd && !isRechecking)
            .allowsHitTesting(viewModel.canAdd)
            .transaction { $0.animation = nil }
        }
    }

    @ViewBuilder
    private func addLabel(_ title: LocalizedStringKey, systemImage: String? = nil) -> some View {
        Group {
            if viewModel.isAdding {
                ProgressView()
            } else if let systemImage {
                Label(title, systemImage: systemImage)
            } else {
                Text(title)
            }
        }
        .frame(maxWidth: .infinity)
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
