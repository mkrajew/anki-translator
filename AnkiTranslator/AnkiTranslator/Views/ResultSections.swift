import AnkiCore
import SwiftUI

/// Result on the translator screen: source, translation (+ meaning, alternatives), duplicate status,
/// note preview, then the description from the model (examples, free-form notes). Empty sections are hidden;
/// the card fields appear first, the rest fills in while the answer streams.
struct ResultSections: View {
    @Bindable var viewModel: TranslatorViewModel
    /// ✕ on the source card: clears input and result and focuses the input field (done by the parent).
    var onNewTranslation: () -> Void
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
            .animation(.default, value: result.translation)
        }
    }

    private func sourceCard(_ result: TranslatorViewModel.Result) -> some View {
        let source = result.reversed ? result.profile.language : viewModel.baseLanguage
        let target = result.reversed ? viewModel.baseLanguage : result.profile.language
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

    private func translationCard(_ result: TranslatorViewModel.Result) -> some View {
        let target = result.reversed ? viewModel.baseLanguage : result.profile.language
        let translation = result.translation
        return Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    CardLabel(verbatim: target.localizedName(), tint: .accentColor)
                    Spacer()
                    Button("Kopiuj tłumaczenie", systemImage: "doc.on.doc") {
                        UIPasteboard.general.string = translation.translation
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.circle)
                    .controlSize(.small)
                }
                Text(translation.translation)
                    .font(.system(size: 32, weight: .semibold))
                    .textSelection(.enabled)
                if !translation.meaning.isEmpty {
                    Text(translation.meaning)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                if viewModel.isTranslating {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityLabel("Pobieram opis")
                }
                if !translation.alternatives.isEmpty {
                    alternativesList(translation.alternatives)
                }
            }
        }
    }

    /// Tapping a row swaps it with the main translation (and its meaning).
    private func alternativesList(_ alternatives: [Alternative]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Inne znaczenia — dotknij, aby wybrać")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.bottom, 4)
            ForEach(Array(alternatives.enumerated()), id: \.offset) { index, alternative in
                Divider()
                Button {
                    Task { await viewModel.selectAlternative(at: index) }
                } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(alternative.text)
                                .font(.title3)
                                .foregroundStyle(.primary)
                            if !alternative.meaning.isEmpty {
                                Text(alternative.meaning)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        Image(systemName: "arrow.up.arrow.down")
                            .font(.footnote)
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(viewModel.hasAdded || viewModel.isTranslating)
            }
        }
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
        let deck = result.profile.deckName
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

    private func noteCard(_ result: TranslatorViewModel.Result) -> some View {
        let mapping = result.profile.mapping
        let rows: [(name: String, value: Binding<String>)] = mapping.fieldNames.compactMap { name in
            if name == mapping.foreignField { return (name, $viewModel.foreignText) }
            if name == mapping.translationField { return (name, $viewModel.baseText) }
            return nil
        }
        return Card {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    CardLabel(verbatim: String(localized: "Notatka") + " · " + result.profile.notetypeName)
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
