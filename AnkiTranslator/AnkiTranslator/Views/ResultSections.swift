import AnkiCore
import SwiftUI

/// Result on the translator screen: source, translation (+ meaning, alternatives), duplicate status,
/// note preview, then the description from the model (examples, free-form notes). Empty sections are hidden;
/// the card fields appear first, the rest fills in while the answer streams.
struct ResultSections: View {
    @Bindable var viewModel: TranslatorViewModel
    /// ✕ on the source card: clears input and result and focuses the input field (done by the parent).
    var onNewTranslation: () -> Void
    /// "Utwórz profil" in the no-profile banner (the parent opens the profile form for that language).
    var onCreateProfile: (Language) -> Void = { _ in }
    @State private var isEditing = false

    var body: some View {
        if let result = viewModel.result {
            VStack(spacing: 14) {
                sourceCard(result)
                translationCard(result)
                statusBanner(result)
                noteCard(result)
                examplesCard(result.translation.examples)
                remarksCard(result.translation.notes)
            }
            .animation(.snappy, value: result.translation)
            .animation(.snappy, value: result.selectedIndex)
        }
    }

    private func sourceCard(_ result: TranslatorViewModel.Result) -> some View {
        let source = result.reversed ? result.foreign : viewModel.baseLanguage
        let target = result.reversed ? viewModel.baseLanguage : result.foreign
        return Card {
            HStack(spacing: 12) {
                Button {
                    viewModel.editInput()
                } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            CardLabel(verbatim: "\(source.localizedName()) → \(target.localizedName())")
                            Text(result.input)
                                .font(.title3)
                                .foregroundStyle(.primary)
                                .multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "pencil").foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(viewModel.hasAdded)
                Button("Nowe tłumaczenie", systemImage: "xmark.circle.fill", action: onNewTranslation)
                    .labelStyle(.iconOnly)
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .buttonStyle(.plain)
                    .disabled(viewModel.isAdding)
            }
        }
    }

    /// One list of all options in the model's order. The selected option is expanded (large word, full
    /// description) and goes on the card; the others stay compact where they are.
    private func translationCard(_ result: TranslatorViewModel.Result) -> some View {
        let target = result.reversed ? viewModel.baseLanguage : result.foreign
        let options = result.translation.options
        return Card {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    CardLabel(verbatim: target.localizedName(), tint: .accentColor)
                    Spacer()
                    Button("Kopiuj tłumaczenie", systemImage: "doc.on.doc") {
                        UIPasteboard.general.string = result.selected.text
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.circle)
                    .controlSize(.small)
                }
                .padding(.bottom, 8)
                ForEach(Array(options.enumerated()), id: \.offset) { index, option in
                    if index > 0 { Divider() }
                    optionRow(option, isSelected: index == result.selectedIndex, isOnly: options.count == 1) {
                        Task { await viewModel.selectOption(at: index) }
                    }
                }
                if viewModel.isTranslating {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityLabel("Pobieram opis")
                        .padding(.top, 10)
                }
            }
        }
    }

    private func optionRow(
        _ option: Alternative,
        isSelected: Bool,
        isOnly: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: isSelected ? 6 : 2) {
                    Text(option.text)
                        .font(isSelected ? .system(size: 32, weight: .semibold) : .title3)
                        .foregroundStyle(isSelected ? .primary : .secondary)
                    if !option.meaning.isEmpty {
                        Text(option.meaning)
                            .font(isSelected ? .subheadline : .footnote)
                            .foregroundStyle(.secondary)
                            .lineLimit(isSelected ? nil : 1)
                    }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.vertical, isSelected ? 12 : 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // Not `.disabled`: it dims the text, and a single option (or the list while it streams) looked inactive.
        .allowsHitTesting(!(isOnly || viewModel.hasAdded || viewModel.isTranslating))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private func examplesCard(_ examples: [Example]) -> some View {
        if !examples.isEmpty {
            Card {
                VStack(alignment: .leading, spacing: 0) {
                    CardLabel("Przykłady")
                        .padding(.bottom, 4)
                    ForEach(Array(examples.enumerated()), id: \.offset) { index, example in
                        if index > 0 { Divider() }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(example.text)
                                .textSelection(.enabled)
                            if !example.translation.isEmpty {
                                Text(example.translation)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 8)
                    }
                }
            }
        }
    }

    /// Free-form remarks: the heading and the text both come from the model.
    @ViewBuilder
    private func remarksCard(_ notes: [TranslationNote]) -> some View {
        if !notes.isEmpty {
            Card {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(notes.enumerated()), id: \.offset) { index, note in
                        if index > 0 { Divider() }
                        VStack(alignment: .leading, spacing: 4) {
                            if !note.label.isEmpty { CardLabel(verbatim: note.label) }
                            Text(note.text)
                                .textSelection(.enabled)
                        }
                        .padding(.vertical, index == 0 ? 0 : 10)
                        .padding(.bottom, index == 0 && notes.count > 1 ? 10 : 0)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func statusBanner(_ result: TranslatorViewModel.Result) -> some View {
        if let profile = result.profile {
            statusBanner(result, deck: profile.deckName)
        } else {
            noProfileBanner(result.foreign)
        }
    }

    /// Translation without a profile: nothing to add to, so say so and offer to create one.
    private func noProfileBanner(_ language: Language) -> some View {
        Banner(systemImage: "rectangle.stack.badge.plus", tint: .secondary) {
            Text("Brak profilu dla języka: \(language.localizedName())").fontWeight(.semibold)
            Text("Tłumaczenie działa bez profilu. Aby dodawać fiszki do Anki, utwórz profil z talią i polami notatki.")
                .foregroundStyle(.secondary)
            Button("Utwórz profil") { onCreateProfile(language) }
                .buttonStyle(.bordered)
                .padding(.top, 4)
        }
    }

    @ViewBuilder
    private func statusBanner(_ result: TranslatorViewModel.Result, deck: String) -> some View {
        if viewModel.hasAdded {
            Banner(systemImage: "checkmark.circle.fill", tint: .accentColor) {
                Text("Dodano do talii **\(deck)**. Zsynchronizuj Anki na komputerze, aby zobaczyć nowe karty.")
            }
        } else {
            switch viewModel.duplicateStatus {
            case .checking:
                Banner(systemImage: "magnifyingglass", tint: .secondary) {
                    Text("Sprawdzam, czy jest już w talii **\(deck)**…")
                }
            case .new:
                Banner(systemImage: "checkmark.circle.fill", tint: .green) {
                    Text("Nowe — nie ma tego jeszcze w talii **\(deck)**.")
                }
            case .duplicate(let hits):
                Banner(systemImage: "exclamationmark.triangle.fill", tint: .orange) {
                    Text("Już masz to w talii \(deck)").fontWeight(.semibold)
                    ForEach(hits.prefix(3)) { hit in
                        Text(hit.fields.joined(separator: " — ")).foregroundStyle(.secondary)
                    }
                }
            case .unavailable(let message):
                Banner(systemImage: "questionmark.circle.fill", tint: .orange) {
                    Text("Nie sprawdzono duplikatów").fontWeight(.semibold)
                    Text(message).foregroundStyle(.secondary)
                }
            }
        }
    }

    @ViewBuilder
    private func noteCard(_ result: TranslatorViewModel.Result) -> some View {
        if let profile = result.profile { noteCard(profile) }
    }

    private func noteCard(_ profile: LanguageProfile) -> some View {
        let mapping = profile.mapping
        let rows: [(name: String, value: Binding<String>)] = mapping.fieldNames.compactMap { name in
            if name == mapping.foreignField { return (name, $viewModel.foreignText) }
            if name == mapping.translationField { return (name, $viewModel.baseText) }
            return nil
        }
        return Card {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    CardLabel(verbatim: String(localized: "Notatka") + " · " + profile.notetypeName)
                    Spacer()
                    if !viewModel.hasAdded {
                        Button(isEditing ? "Gotowe" : "Edytuj") {
                            if isEditing {
                                isEditing = false
                                Task { await viewModel.commitEdits() }
                            } else {
                                isEditing = true
                            }
                        }
                        .font(.subheadline)
                    }
                }
                .frame(minHeight: 36)
                ForEach(rows, id: \.name) { row in
                    Divider()
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(row.name)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .frame(width: 80, alignment: .leading)
                        if isEditing && !viewModel.hasAdded {
                            TextField(row.name, text: row.value, axis: .vertical)
                        } else {
                            Text(row.value.wrappedValue)
                        }
                    }
                    .padding(.vertical, 10)
                }
            }
        }
    }
}
