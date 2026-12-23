import AnkiCore
import SwiftData
import SwiftUI

/// Root of the extension sheet: without the shared store nothing works (history and profiles live there).
struct ShareRootView: View {
    let environment: AppEnvironment
    let model: ShareModel
    let container: ModelContainer?
    let loadText: () async -> String?
    let close: () -> Void

    var body: some View {
        Group {
            if let container {
                ShareView(environment: environment, model: model, loadText: loadText, close: close)
                    .modelContainer(container)
            } else {
                NavigationStack {
                    ShareProblemView(problem: .storageUnavailable)
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Zamknij", action: close) } }
                }
            }
        }
        .interfaceLanguage(environment.interfaceLanguage)
        .preferredColorScheme(environment.settings.appearance.colorScheme)
    }
}

/// The translator in the share sheet: the shared text is translated at once (streaming), the card can be added.
struct ShareView: View {
    @Environment(\.locale) private var locale
    let environment: AppEnvironment
    let model: ShareModel
    let loadText: () async -> String?
    let close: () -> Void

    @Query(sort: \ProfileRecord.createdAt) private var records: [ProfileRecord]
    @Environment(\.modelContext) private var modelContext
    @State private var showLanguagePicker = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var translator: TranslatorViewModel { model.translator }

    private var profiles: [LanguageProfile] {
        records.map(\.profile).filter { $0.languageCode == translator.foreignLanguage.code }
    }

    private var profile: LanguageProfile? {
        LanguageProfile.choose(
            for: translator.foreignLanguage.code,
            from: records.map(\.profile),
            selectedID: environment.settings.selectedProfileID
        )
    }

    var body: some View {
        NavigationStack {
            Group {
                switch model.state {
                case .loading:
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                case .problem(let problem):
                    ShareProblemView(problem: problem, diagnostics: model.diagnostics)
                case .ready:
                    readyContent
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Anki Translator")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Zamknij", action: close) }
            }
        }
        .sheet(isPresented: $showLanguagePicker) {
            LanguagePickerView(
                selected: translator.foreignLanguage,
                base: translator.baseLanguage,
                recent: environment.settings.recentLanguageCodes,
                withProfile: Set(records.map(\.languageCode)),
                onSelect: chooseLanguage
            )
        }
        .task {
            translator.history = HistoryStore(context: modelContext)
            let text = await loadText()
            guard model.receive(text) else { return }
            prepareLanguage()
            await translator.translate(using: profile)
        }
        .onChange(of: profile) { _, new in
            // A language chosen on the sheet changes the profile: the old result belongs to the previous one.
            if let result = translator.result, result.profile == new { return }
            translator.resetResult()
        }
        .sensoryFeedback(.success, trigger: translator.hasAdded) { _, added in added }
        // A light tap when the result appears.
        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.6), trigger: translator.result != nil) { _, shown in shown }
    }

    // MARK: Content

    private var readyContent: some View {
        ScrollView {
            VStack(spacing: 14) {
                if let profile {
                    DeckMenu(
                        current: profile,
                        profiles: profiles,
                        onSelect: { environment.settings.selectedProfileID = $0.uuidString },
                        isDisabled: translator.isTranslating || translator.isAdding
                    )
                } else {
                    NoProfileChip(language: translator.foreignLanguage, isDisabled: translator.isTranslating)
                }
                if translator.result == nil {
                    DirectionCard(viewModel: translator) { showLanguagePicker = true }
                        .transition(BlurReveal(rises: false, reduceMotion: reduceMotion))
                }
                // The input card becomes the source card of the result, and back.
                SourceCard(viewModel: translator, onNewTranslation: translator.startNewTranslation) {
                    inputContent
                }
                .environment(environment.speech)
                if translator.result != nil {
                    ResultSections(viewModel: translator)
                        .environment(environment.speech)
                        .onDisappear { environment.speech.stop() }
                        // The tiles reveal themselves one by one; going back they blur away together.
                        .transition(AsymmetricTransition(
                            insertion: IdentityTransition(),
                            removal: BlurReveal(rises: false, reduceMotion: reduceMotion)
                        ))
                }
                if let message = translator.errorMessage {
                    Banner(systemImage: "exclamationmark.triangle.fill", tint: .red) { Text(message) }
                }
                #if DEBUG
                Text(verbatim: model.diagnostics).font(.caption2).foregroundStyle(.tertiary)
                #endif
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 12)
            .animation(ResultMotion.screen(showingResult: translator.result != nil), value: translator.result != nil)
        }
        .scrollDismissesKeyboard(.interactively)
        // No bar backdrop behind the buttons: they float over the content.
        .safeAreaInset(edge: .bottom) {
            TranslatorActionButton(
                viewModel: translator,
                onTranslate: translate,
                onNewTranslation: translator.startNewTranslation,
                onAdd: { Task { await translator.add() } }
            )
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 12)
        }
    }

    /// Contents of the source card while the text is being translated and after the source card was tapped
    /// (change the text or direction).
    private var inputContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            CardLabel(verbatim: translator.sourceLanguage.localizedName(in: locale))
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                TextField("Wpisz słowo, zwrot lub zdanie…", text: Bindable(translator).input, axis: .vertical)
                    .font(.title2)
                    .lineLimit(3...8)
                ClearInputButton(text: Bindable(translator).input)
            }
            Text("\(translator.input.count) / \(TranslatorViewModel.maxInputLength)")
                .font(.footnote)
                .foregroundStyle(.tertiary)
                .frame(maxWidth: .infinity, alignment: .trailing)
            if model.wasShortened {
                Text("Udostępniony tekst był dłuższy niż \(TranslatorViewModel.maxInputLength) znaków i został skrócony.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Actions

    /// Language of the last use, or of the first profile when none was chosen yet; never equal to the base language.
    private func prepareLanguage() {
        if environment.settings.foreignLanguageCode.isEmpty, let first = records.first {
            chooseLanguage(first.profile.language)
        }
        if translator.foreignLanguage.code == translator.baseLanguage.code {
            chooseLanguage(.defaultForeign(base: translator.baseLanguage))
        }
    }

    private func chooseLanguage(_ language: Language) {
        if translator.selectLanguage(language) { environment.settings.chooseForeignLanguage(language) }
    }

    private func translate() {
        Task { await translator.translate(using: profile) }
    }
}

/// Why the sheet cannot translate; the cure is always in the app.
struct ShareProblemView: View {
    let problem: ShareModel.Problem
    var diagnostics = ""

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon).font(.largeTitle).foregroundStyle(.secondary)
            Text(title).font(.headline)
            Text(detail).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            if problem == .noText, !diagnostics.isEmpty {
                Text(verbatim: diagnostics).font(.caption2).foregroundStyle(.tertiary).multilineTextAlignment(.center)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var icon: String {
        switch problem {
        case .needsApp, .storageUnavailable: "person.crop.circle.badge.exclamationmark"
        case .noText: "text.badge.xmark"
        case .link: "link"
        }
    }

    private var title: LocalizedStringKey {
        switch problem {
        case .needsApp: "Otwórz aplikację, aby się zalogować"
        case .storageUnavailable: "Brak dostępu do danych aplikacji"
        case .noText: "Brak tekstu do przetłumaczenia"
        case .link: "To jest link, nie tekst"
        }
    }

    private var detail: LocalizedStringKey {
        switch problem {
        case .needsApp: "Zaloguj się do AnkiWeb i podaj klucz OpenAI w aplikacji Anki Translator, potem udostępnij tekst ponownie."
        case .storageUnavailable: "Otwórz aplikację Anki Translator i spróbuj ponownie."
        case .noText: "Zaznacz fragment tekstu i wybierz Udostępnij."
        case .link: "Zaznacz słowo, zwrot lub zdanie na stronie i wybierz Udostępnij."
        }
    }
}
