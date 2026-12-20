import AnkiCore
import SwiftData
import SwiftUI

struct TranslatorView: View {
    @Environment(AppEnvironment.self) private var env
    @Query(sort: \ProfileRecord.createdAt) private var records: [ProfileRecord]
    @State private var viewModel: TranslatorViewModel
    @State private var showSettings = false
    @FocusState private var inputFocused: Bool

    init(services: any AppServices) {
        _viewModel = State(initialValue: TranslatorViewModel(services: services))
    }

    private var profile: LanguageProfile? {
        let selected = records.first { $0.id.uuidString == env.settings.selectedProfileID } ?? records.first
        return selected?.profile
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if let profile {
                        deckMenu(current: profile)
                    }
                    if viewModel.result != nil {
                        ResultSections(viewModel: viewModel, onNewTranslation: startNewTranslation)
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
            .overlay {
                if profile == nil { noProfiles }
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
        .onChange(of: profile) {
            viewModel.resetResult()
        }
        .sensoryFeedback(.success, trigger: viewModel.hasAdded) { _, added in added }
    }

    // MARK: Input

    private var inputSections: some View {
        VStack(spacing: 14) {
            directionCard
            Card {
                VStack(alignment: .leading, spacing: 10) {
                    CardLabel(verbatim: viewModel.sourceLanguage(for: profile).localizedName())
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

    private var directionCard: some View {
        let source = viewModel.sourceLanguage(for: profile)
        let target = viewModel.targetLanguage(for: profile)
        return Card {
            HStack {
                VStack(spacing: 2) {
                    Text("z").font(.caption).foregroundStyle(.secondary)
                    Text(source.localizedName()).font(.headline)
                }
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
                VStack(spacing: 2) {
                    Text("na").font(.caption).foregroundStyle(.secondary)
                    Text(target.localizedName()).font(.headline)
                }
                .frame(maxWidth: .infinity)
            }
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
            Picker("Profil", selection: Binding(
                get: { current.id },
                set: { env.settings.selectedProfileID = $0.uuidString }
            )) {
                ForEach(records) { record in
                    Text("\(record.profile.language.localizedName()) · \(record.deckName)").tag(record.id)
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

    private var noProfiles: some View {
        ContentUnavailableView {
            Label("Brak profili", systemImage: "rectangle.stack.badge.plus")
        } description: {
            Text("Dodaj profil w Ustawieniach: język, talię i pola notatki.")
        } actions: {
            Button("Otwórz ustawienia") { showSettings = true }
                .buttonStyle(.borderedProminent)
        }
        .background(Color(.systemGroupedBackground))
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
            .disabled(!viewModel.canTranslate(with: profile))
        } else if viewModel.hasAdded {
            Button(action: startNewTranslation) {
                Text("Nowe tłumaczenie").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
        } else if case .duplicate = viewModel.duplicateStatus {
            Button(action: add) { addLabel("Dodaj mimo to") }
                .buttonStyle(.bordered)
                .disabled(!viewModel.canAdd)
        } else {
            Button(action: add) { addLabel("Dodaj do Anki", systemImage: "plus") }
                .buttonStyle(.borderedProminent)
                .disabled(!viewModel.canAdd)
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
