import AnkiCore
import SwiftUI

/// Pieces of the translator screen shared by the app and the Share Extension.

/// "PL ⇄ [język]": the base language is fixed, the foreign one is chosen from the list of all languages.
struct DirectionCard: View {
    @Environment(\.locale) private var locale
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
                Text(language.localizedName(in: locale)).font(.headline)
                if isForeign { Image(systemName: "chevron.down").font(.caption2).foregroundStyle(.secondary) }
            }
        }
        if isForeign {
            Button(action: onPickLanguage) { label.contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .disabled(viewModel.isTranslating)
                .accessibilityLabel("Wybierz język: \(language.localizedName(in: locale))")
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
        DeckPickerMenu(current: current, profiles: profiles, onSelect: onSelect) {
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

/// The menu of `DeckMenu` with any label.
struct DeckPickerMenu<Content: View>: View {
    let current: LanguageProfile
    let profiles: [LanguageProfile]
    let onSelect: @MainActor (UUID) -> Void
    @ViewBuilder var label: Content

    var body: some View {
        Menu {
            Picker("Profil", selection: Binding(get: { current.id }, set: onSelect)) {
                ForEach(profiles) { profile in
                    Text("\(profile.deckName) · \(profile.notetypeName)").tag(profile.id)
                }
            }
        } label: {
            label
        }
    }
}

/// No profile for the chosen language: translating still works; the chip leads to creating one
/// (`action` is `nil` where profiles cannot be created, e.g. in the Share Extension).
struct NoProfileChip: View {
    @Environment(\.locale) private var locale
    let language: Language
    let isDisabled: Bool
    var action: (() -> Void)?

    var body: some View {
        Button { action?() } label: {
            HStack(spacing: 8) {
                Image(systemName: "rectangle.stack.badge.plus").foregroundStyle(Color.accentColor)
                Text("Brak profilu dla języka: \(language.localizedName(in: locale))")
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

/// Colours of the bottom button in the Modern look.
struct ActionPalette {
    struct Style {
        var fill: Color
        var text: Color
    }

    var main: Style
    /// The round button next to the add button.
    var beside: Style
}

/// The bottom button: translate → (add | new translation), depending on the state.
/// One button for every state, so a state change swaps its text and colour instead of the whole view
/// (separate branches were new views and jumped on every change).
struct TranslatorActionButton: View {
    let viewModel: TranslatorViewModel
    let onTranslate: () -> Void
    let onNewTranslation: () -> Void
    let onAdd: () -> Void
    /// `nil`: the Basic colours.
    var palette: ActionPalette?

    /// Which job the button has; animated changes happen only when this changes.
    private enum Stage: Equatable {
        case translate, add, newTranslation
    }

    private var stage: Stage {
        guard let result = viewModel.result else { return .translate }
        // No profile for this language: nothing to add; the banner under the translation leads to creating one.
        return result.profile == nil || viewModel.hasAdded ? .newTranslation : .add
    }

    private var isDuplicate: Bool {
        if case .duplicate = viewModel.duplicateStatus { true } else { false }
    }

    private var isBusy: Bool {
        switch stage {
        case .translate: viewModel.isTranslating
        case .add: viewModel.isAdding
        case .newTranslation: false
        }
    }

    private var title: LocalizedStringKey {
        switch stage {
        case .translate: "Przetłumacz"
        case .add: isDuplicate ? "Dodaj mimo to" : "Dodaj do Anki"
        case .newTranslation: "Nowe tłumaczenie"
        }
    }

    private var systemImage: String {
        switch stage {
        case .translate: "character.bubble"
        case .add: isDuplicate ? "exclamationmark.triangle" : "plus"
        case .newTranslation: "square.and.pencil"
        }
    }

    /// Whenever a card can be added, "Nowe tłumaczenie" sits next to the add button (right after adding it is the
    /// only, full-width button).
    private var showsNewTranslationBeside: Bool {
        stage == .add
    }

    var body: some View {
        HStack(spacing: 10) {
            mainButton
            if showsNewTranslationBeside {
                // Round icon button: the add button keeps nearly the whole width and its full label.
                Button("Nowe tłumaczenie", systemImage: "square.and.pencil", action: onNewTranslation)
                    .labelStyle(.iconOnly)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette?.beside.text ?? .primary)
                    .buttonStyle(.glassProminent)
                    .buttonBorderShape(.circle)
                    .controlSize(.large)
                    .tint(palette?.beside.fill ?? Color(.systemGray5))
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: stage)
        .animation(.snappy, value: showsNewTranslationBeside)
    }

    @ViewBuilder
    private var busyIndicator: some View {
        if let color = mainStyle?.text { ProgressView().tint(color) } else { ProgressView() }
    }

    private var mainStyle: ActionPalette.Style? {
        guard let palette else { return nil }
        if stage == .add, isDuplicate { return ActionPalette.Style(fill: .orange, text: .black) }
        return palette.main
    }

    private var mainButton: some View {
        // While a recheck runs (another option chosen) the add button keeps its look and only ignores taps;
        // `.disabled` would dim it on every switch.
        let isRechecking = viewModel.isCheckingDuplicates && viewModel.duplicateStatus != .checking
        let isEnabled = switch stage {
        case .translate: viewModel.canTranslate
        case .add: viewModel.canAdd || isRechecking
        case .newTranslation: true
        }
        let acceptsTaps = stage != .add || viewModel.canAdd
        return Button {
            switch stage {
            case .translate: onTranslate()
            case .add: onAdd()
            case .newTranslation: onNewTranslation()
            }
        } label: {
            // The label keeps its size while the spinner shows, so the button never changes height.
            Label(title, systemImage: systemImage)
                .fontWeight(.semibold)
                .lineLimit(1)
                .minimumScaleFactor(palette == nil ? 1 : 0.6)
                .opacity(isBusy ? 0 : 1)
                .modifier(OptionalForeground(color: mainStyle?.text))
            .overlay { if isBusy { busyIndicator } }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.glassProminent)
        .controlSize(.large)
        .tint(mainStyle?.fill ?? (stage == .add && isDuplicate ? .orange : .accentColor))
        .disabled(!isEnabled)
        .allowsHitTesting(acceptsTaps)
        .animation(.snappy, value: isBusy)
    }
}

/// Sets the text colour only when there is one (`foregroundStyle` would override the button's own colour).
private struct OptionalForeground: ViewModifier {
    let color: Color?

    func body(content: Content) -> some View {
        if let color { content.foregroundStyle(color) } else { content }
    }
}
