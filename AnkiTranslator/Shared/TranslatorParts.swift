import AnkiCore
import SwiftUI

/// Pieces of the translator screen shared by the app and the Share Extension.

/// "PL ⇄ [język]": the base language is fixed, the foreign one is chosen from the list of all languages.
struct DirectionCard: View {
    let viewModel: TranslatorViewModel
    let onPickLanguage: () -> Void

    var body: some View {
        let source = viewModel.sourceLanguage
        let target = viewModel.targetLanguage
        Card {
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
            Button(action: onPickLanguage) { label.contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .disabled(viewModel.isTranslating)
                .accessibilityLabel("Wybierz język: \(language.localizedName())")
        } else {
            label
        }
    }
}

/// The deck the card goes to; several profiles for the language: the user chooses.
struct DeckMenu: View {
    let current: LanguageProfile
    let profiles: [LanguageProfile]
    let onSelect: @MainActor (UUID) -> Void
    let isDisabled: Bool

    var body: some View {
        Menu {
            Picker("Profil", selection: Binding(get: { current.id }, set: onSelect)) {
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
        .disabled(isDisabled)
    }
}

/// No profile for the chosen language: translating still works; the chip leads to creating one
/// (`action` is `nil` where profiles cannot be created, e.g. in the Share Extension).
struct NoProfileChip: View {
    let language: Language
    let isDisabled: Bool
    var action: (() -> Void)?

    var body: some View {
        Button { action?() } label: {
            HStack(spacing: 8) {
                Image(systemName: "rectangle.stack.badge.plus").foregroundStyle(Color.accentColor)
                Text("Brak profilu dla języka: \(language.localizedName())")
                if action != nil {
                    Text("Utwórz").fontWeight(.semibold).foregroundStyle(Color.accentColor)
                } else {
                    Text("Utwórz go w aplikacji").foregroundStyle(.tertiary)
                }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 14)
            .frame(height: 36)
            .background(Color(.secondarySystemGroupedBackground), in: Capsule())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, alignment: .leading)
        .disabled(isDisabled || action == nil)
    }
}

/// The bottom button: translate → (add | new translation), depending on the state.
struct TranslatorActionButton: View {
    let viewModel: TranslatorViewModel
    let onTranslate: () -> Void
    let onNewTranslation: () -> Void
    let onAdd: () -> Void

    var body: some View {
        if viewModel.result == nil {
            Button(action: onTranslate) {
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
            Button(action: onNewTranslation) {
                Text("Nowe tłumaczenie").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
        } else if viewModel.hasAdded {
            Button(action: onNewTranslation) {
                Text("Nowe tłumaczenie").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
        } else {
            // One button for every status (a different branch would be a new view and blink on every recheck).
            let isDuplicate = if case .duplicate = viewModel.duplicateStatus { true } else { false }
            // While a recheck runs (another option chosen) the button keeps its look and only ignores taps;
            // `.disabled` would dim it on every switch.
            let isRechecking = viewModel.isCheckingDuplicates && viewModel.duplicateStatus != .checking
            Button(action: onAdd) {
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
}
