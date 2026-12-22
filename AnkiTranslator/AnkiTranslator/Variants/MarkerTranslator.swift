import AnkiCore
import SwiftUI

/// Variant A, "Zakreślacz": one page without tiles. The lemon highlighter always means "this goes on the card":
/// on the chosen option, in the note and in the history.
struct MarkerTranslator: View {
    @Bindable var viewModel: TranslatorViewModel
    let context: TranslatorScreenContext
    let inputFocused: FocusState<Bool>.Binding
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var showsResult: Bool { viewModel.result != nil }

    var body: some View {
        ScrollView {
            ZStack(alignment: .top) {
                if showsResult {
                    MarkerResult(viewModel: viewModel, context: context)
                        .transition(AsymmetricTransition(
                            insertion: IdentityTransition(),
                            removal: BlurReveal(rises: false, reduceMotion: reduceMotion)
                        ))
                } else {
                    input
                        .transition(BlurReveal(rises: false, reduceMotion: reduceMotion))
                }
            }
            .animation(ResultMotion.screen(showingResult: showsResult), value: showsResult)
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .background(MarkerPalette.ground)
        .foregroundStyle(MarkerPalette.text)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 4) {
                if !showsResult {
                    HStack {
                        MarkerDeckRow(viewModel: viewModel, context: context)
                        Spacer(minLength: 12)
                        Text("\(viewModel.input.count) / \(TranslatorViewModel.maxInputLength)")
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(MarkerPalette.secondary)
                    }
                    .padding(.horizontal, 4)
                }
                TranslatorActionButton(
                    viewModel: viewModel,
                    onTranslate: context.translate,
                    onNewTranslation: context.startNew,
                    onAdd: context.add,
                    palette: AppLook.marker.actionPalette
                )
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
    }

    // MARK: Input

    private var input: some View {
        VStack(alignment: .leading, spacing: 0) {
            directionRow
            MarkerDivider().padding(.top, 6).padding(.bottom, 20)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                TextField(
                    "Wpisz słowo, zwrot lub zdanie…",
                    text: $viewModel.input,
                    prompt: Text(verbatim: ""),
                    axis: .vertical
                )
                .heroFont(for: viewModel.input, size: 48, weight: .bold)
                .tracking(-0.6)
                .frame(minHeight: viewModel.input.isEmpty ? 90 : nil, alignment: .top)
                .focused(inputFocused)
                .overlay(alignment: .topLeading) { InputPlaceholder(isShown: viewModel.input.isEmpty, color: MarkerPalette.secondary) }
                if !viewModel.input.isEmpty {
                    PlainIconButton("Wyczyść tekst", systemImage: "xmark.circle.fill") {
                        viewModel.input = ""
                        inputFocused.wrappedValue = true
                    }
                    .foregroundStyle(MarkerPalette.secondary)
                    .padding(.trailing, -12)
                }
            }
            if viewModel.reversed {
                Label("Słyszysz słowo, ale nie wiesz jak się pisze? Wpisz je fonetycznie w swoim języku, a aplikacja odtworzy zapis.", systemImage: "lightbulb")
                    .font(.subheadline)
                    .foregroundStyle(MarkerPalette.secondary)
                    .padding(.top, 24)
            }
            if let message = viewModel.errorMessage {
                MarkerError(message: message).padding(.top, 24)
            }
        }
        .padding(.top, 6)
        .frame(maxWidth: .infinity, minHeight: 420, alignment: .topLeading)
        // The empty part of the page is a part of the field.
        .contentShape(Rectangle())
        .onTapGesture { inputFocused.wrappedValue = true }
    }

    private var directionRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) { directionItems }
            VStack(alignment: .leading, spacing: 0) { directionItems }
        }
        .font(.title3.weight(.semibold))
        .disabled(viewModel.isTranslating)
    }

    @ViewBuilder
    private var directionItems: some View {
        languageSlot(viewModel.sourceLanguage, isForeign: viewModel.reversed)
        PlainIconButton("Zamień kierunek tłumaczenia", systemImage: "arrow.left.arrow.right") {
            withAnimation(.snappy) { viewModel.swapDirection() }
        }
        .foregroundStyle(MarkerPalette.accent)
        .sensoryFeedback(.selection, trigger: viewModel.reversed)
        languageSlot(viewModel.targetLanguage, isForeign: !viewModel.reversed)
    }

    @ViewBuilder
    private func languageSlot(_ language: Language, isForeign: Bool) -> some View {
        if isForeign {
            Button(action: context.pickLanguage) {
                HStack(spacing: 5) {
                    Text(language.localizedName())
                    Image(systemName: "chevron.down").font(.caption).foregroundStyle(MarkerPalette.secondary)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Wybierz język: \(language.localizedName())")
        } else {
            Text(language.localizedName()).foregroundStyle(MarkerPalette.secondary)
        }
    }
}

// MARK: - Result

private struct MarkerResult: View {
    @Bindable var viewModel: TranslatorViewModel
    let context: TranslatorScreenContext
    @FocusState private var focusedField: String?
    @State private var revealStart = Date.now
    @Environment(SpeechController.self) private var speech

    var body: some View {
        if let result = viewModel.result {
            VStack(alignment: .leading, spacing: 0) {
                MarkerDeckRow(viewModel: viewModel, context: context)
                MarkerDivider()
                sourceRow(result).revealsInSequence(0)
                options(result).revealsInSequence(1)
                if let profile = result.profile { note(profile).revealsInSequence(2) }
                examples(result).revealsInSequence(3)
                remarks(result.translation.notes).revealsInSequence(4)
                if let message = viewModel.errorMessage { MarkerError(message: message).padding(.top, 20) }
            }
            .id(result.historyKey)
            .environment(\.revealSequenceStart, revealStart)
            .onChange(of: result.historyKey) { revealStart = .now }
            .animation(.snappy, value: result.translation)
            .animation(.snappy, value: result.selectedIndex)
            .animation(.snappy, value: CardStatus(viewModel))
            .sensoryFeedback(.selection, trigger: result.selectedIndex)
            .onDisappear { speech.stop() }
        }
    }

    private func sourceRow(_ result: TranslatorViewModel.Result) -> some View {
        let source = result.reversed ? result.foreign : viewModel.baseLanguage
        let target = result.reversed ? viewModel.baseLanguage : result.foreign
        return HStack(spacing: 0) {
            Button { viewModel.editInput() } label: {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(source.localizedName()) → \(target.localizedName())")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(MarkerPalette.secondary)
                        Text(result.displayedSource).font(.title3.weight(.medium)).multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "pencil").foregroundStyle(MarkerPalette.secondary)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(viewModel.hasAdded)
            .accessibilityHint("Edytuj tekst")
            if result.reversed {
                PlainSpeakButton(text: result.displayedSource, languageCode: result.foreign.code, id: "source")
                    .foregroundStyle(MarkerPalette.accent)
            }
            PlainIconButton("Nowe tłumaczenie", systemImage: "xmark.circle.fill", action: context.startNew)
                .foregroundStyle(MarkerPalette.secondary)
                .padding(.trailing, -12)
                .disabled(viewModel.isAdding)
        }
        .padding(.vertical, 12)
    }

    /// All options in the model's order; the chosen one is highlighted and expanded in place.
    private func options(_ result: TranslatorViewModel.Result) -> some View {
        let options = result.translation.options
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(options.enumerated()), id: \.offset) { index, option in
                if index > 0 { MarkerDivider().revealsWhenStreamed() }
                optionRow(option, index: index, result: result, isOnly: options.count == 1)
                    .revealsWhenStreamed()
            }
            if viewModel.isTranslating {
                ProgressView().controlSize(.small).accessibilityLabel("Pobieram opis").padding(.vertical, 10)
            }
        }
    }

    private func optionRow(_ option: Alternative, index: Int, result: TranslatorViewModel.Result, isOnly: Bool) -> some View {
        let isSelected = index == result.selectedIndex
        return VStack(alignment: .leading, spacing: isSelected ? 10 : 0) {
            HStack(spacing: 0) {
                Button {
                    Task { await viewModel.selectOption(at: index) }
                } label: {
                    VStack(alignment: .leading, spacing: isSelected ? 8 : 1) {
                        MarkedText(option.text, isMarked: isSelected)
                            .modifier(OptionFont(text: option.text, isSelected: isSelected))
                            .tracking(isSelected ? -0.8 : 0)
                        if !option.meaning.isEmpty {
                            Text(option.meaning)
                                .font(isSelected ? .body : .subheadline)
                                .foregroundStyle(isSelected ? MarkerPalette.text : MarkerPalette.secondary)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .allowsHitTesting(!(isOnly || viewModel.isTranslating))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                HStack(spacing: 0) {
                    if !result.reversed {
                        PlainSpeakButton(text: option.text, languageCode: result.foreign.code, id: "option-\(index)", isProminent: isSelected)
                    }
                    if isSelected { CopyButton(text: option.text) }
                }
                .foregroundStyle(MarkerPalette.accent)
                .padding(.trailing, -12)
            }
            if isSelected {
                if let status = CardStatus(viewModel) {
                    CardStatusLine(status: status, success: MarkerPalette.success, warning: MarkerPalette.warning, secondary: MarkerPalette.secondary)
                } else {
                    noProfile(result.foreign)
                }
            }
        }
        .padding(.vertical, isSelected ? 16 : 9)
    }

    private func noProfile(_ language: Language) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Brak profilu dla języka: \(language.localizedName())").fontWeight(.semibold)
            Text("Tłumaczenie działa bez profilu. Aby dodawać fiszki do Anki, utwórz profil z talią i polami notatki.")
                .foregroundStyle(MarkerPalette.secondary)
            Button("Utwórz profil") { context.createProfile(language) }
                .buttonStyle(.bordered)
                .tint(MarkerPalette.accent)
                .padding(.top, 4)
        }
        .font(.subheadline)
    }

    private func note(_ profile: LanguageProfile) -> some View {
        let mapping = profile.mapping
        let rows: [(name: String, value: Binding<String>, isForeign: Bool)] = mapping.fieldNames.compactMap { name in
            if name == mapping.foreignField { return (name, $viewModel.foreignText, true) }
            if name == mapping.translationField { return (name, $viewModel.baseText, false) }
            return nil
        }
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                MarkerHeading("Notatka")
                Spacer()
                Text(profile.notetypeName).font(.subheadline).foregroundStyle(MarkerPalette.secondary)
            }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.name) { index, row in
                    if index > 0 { MarkerDivider().padding(.horizontal, 16) }
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(row.name)
                            .font(.subheadline)
                            .foregroundStyle(MarkerPalette.secondary)
                            .frame(width: 72, alignment: .leading)
                        // The highlight sits under the text; while editing the field is plain.
                        ZStack(alignment: .leading) {
                            if focusedField != row.name {
                                MarkedText(row.value.wrappedValue, isMarked: row.isForeign).accessibilityHidden(!viewModel.hasAdded)
                            }
                            if !viewModel.hasAdded {
                                TextField(row.name, text: row.value, axis: .vertical)
                                    .focused($focusedField, equals: row.name)
                                    .foregroundStyle(focusedField == row.name ? MarkerPalette.text : .clear)
                            }
                        }
                        .fontWeight(.medium)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 13)
                }
            }
            .background(MarkerPalette.surface, in: .rect(cornerRadius: 18))
        }
        .padding(.top, 22)
        .onChange(of: focusedField) { old, _ in
            if old != nil { Task { await viewModel.commitEdits() } }
        }
    }

    @ViewBuilder
    private func examples(_ result: TranslatorViewModel.Result) -> some View {
        if !result.translation.examples.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                MarkerHeading("Przykłady").padding(.bottom, 4)
                ForEach(Array(result.translation.examples.enumerated()), id: \.offset) { index, example in
                    if index > 0 { MarkerDivider().revealsWhenStreamed() }
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(example.text).fontWeight(.medium).textSelection(.enabled)
                            if !example.translation.isEmpty {
                                Text(example.translation).font(.subheadline).foregroundStyle(MarkerPalette.secondary)
                            }
                        }
                        Spacer(minLength: 0)
                        PlainSpeakButton(text: example.text, languageCode: result.foreign.code, id: "example-\(index)")
                            .foregroundStyle(MarkerPalette.accent)
                            .padding(.trailing, -12)
                    }
                    .padding(.vertical, 8)
                    .revealsWhenStreamed()
                }
            }
            .padding(.top, 26)
        }
    }

    private func remarks(_ notes: [TranslationNote]) -> some View {
        ForEach(Array(notes.enumerated()), id: \.offset) { _, note in
            VStack(alignment: .leading, spacing: 6) {
                if !note.label.isEmpty { MarkerHeading(verbatim: note.label) }
                Text(note.text).textSelection(.enabled)
            }
            .padding(.top, 24)
        }
    }
}

// MARK: - Pieces

/// The chosen option is the hero of the page; the others follow Dynamic Type like any text. One modifier for both,
/// so the row keeps its identity and the word grows instead of being replaced.
private struct OptionFont: ViewModifier {
    let text: String
    let isSelected: Bool
    @ScaledMetric(relativeTo: .largeTitle) private var scale: CGFloat = 1

    func body(content: Content) -> some View {
        content.font(isSelected ? HeroFont.font(for: text, size: 52, weight: .bold, scale: scale) : .title3.weight(.medium))
    }
}

/// Text with a highlighter stroke behind it, drawn from the left, line after line.
struct MarkedText: View {
    let text: String
    let isMarked: Bool
    @State private var hasAppeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(_ text: String, isMarked: Bool) {
        self.text = text
        self.isMarked = isMarked
    }

    var body: some View {
        Text(text)
            .foregroundStyle(isMarked ? MarkerPalette.markedText : MarkerPalette.text)
            .textRenderer(MarkerRenderer(progress: isMarked && hasAppeared ? 1 : 0, color: MarkerPalette.marker))
            .animation(reduceMotion ? nil : .smooth(duration: 0.45), value: isMarked)
            .onAppear {
                guard !hasAppeared else { return }
                if reduceMotion {
                    hasAppeared = true
                } else {
                    withAnimation(.smooth(duration: 0.5).delay(0.25)) { hasAppeared = true }
                }
            }
    }
}

nonisolated private struct MarkerRenderer: TextRenderer {
    var progress: Double
    let color: Color

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var displayPadding: EdgeInsets { EdgeInsets(top: 4, leading: 10, bottom: 4, trailing: 10) }

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        let lineCount = Double(layout.count)
        for (index, line) in layout.enumerated() {
            let part = min(max(progress * lineCount - Double(index), 0), 1)
            if part > 0 {
                let bounds = line.typographicBounds.rect
                let overhang = min(bounds.height * 0.12, 8)
                var stroke = bounds.insetBy(dx: -overhang, dy: bounds.height * 0.05)
                stroke.size.width *= part
                context.fill(Path(roundedRect: stroke, cornerRadius: bounds.height * 0.12), with: .color(color))
            }
            context.draw(line)
        }
    }
}

struct MarkerDivider: View {
    var body: some View {
        Rectangle().fill(MarkerPalette.separator).frame(height: 1).accessibilityHidden(true)
    }
}

private struct MarkerHeading: View {
    let text: Text

    init(_ key: LocalizedStringKey) { text = Text(key) }
    init(verbatim: String) { text = Text(verbatim: verbatim) }

    var body: some View {
        text.font(.title3.bold()).accessibilityAddTraits(.isHeader)
    }
}

private struct MarkerError: View {
    let message: String

    var body: some View {
        Label(message, systemImage: "exclamationmark.triangle.fill")
            .font(.subheadline)
            .foregroundStyle(MarkerPalette.warning)
    }
}

/// "Talia Русский ⌄", or the way to a profile when there is none.
private struct MarkerDeckRow: View {
    let viewModel: TranslatorViewModel
    let context: TranslatorScreenContext

    var body: some View {
        if let profile = context.profile {
            DeckPickerMenu(current: profile, profiles: context.profiles, onSelect: context.selectProfile) {
                HStack(spacing: 8) {
                    Image(systemName: "rectangle.stack").foregroundStyle(MarkerPalette.accent)
                    Text("Talia **\(profile.deckName)**").foregroundStyle(MarkerPalette.text)
                    Image(systemName: "chevron.down").font(.caption2).foregroundStyle(MarkerPalette.secondary)
                }
                .font(.callout)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .disabled(viewModel.isTranslating || viewModel.isAdding)
        } else {
            Button { context.createProfile(viewModel.foreignLanguage) } label: {
                HStack(spacing: 8) {
                    Image(systemName: "rectangle.stack.badge.plus").foregroundStyle(MarkerPalette.accent)
                    Text("Brak profilu").foregroundStyle(MarkerPalette.secondary)
                    Text("Utwórz").fontWeight(.semibold).foregroundStyle(MarkerPalette.accent)
                }
                .font(.callout)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(viewModel.isTranslating)
        }
    }
}
