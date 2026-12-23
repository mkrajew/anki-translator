import AnkiCore
import SwiftUI

/// Variant A 2, "Zakreślacz 2": the highlighter of variant A, but the three parts are clearly apart: the query lies on
/// the ground, the answer is a block, and the card is another block with its deck. While typing, the whole screen is
/// the text field, with one text size.
struct Marker2Translator: View {
    @Bindable var viewModel: TranslatorViewModel
    let context: TranslatorScreenContext
    let inputFocused: FocusState<Bool>.Binding
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .title) private var inputSize: CGFloat = 33

    private var showsResult: Bool { viewModel.result != nil }

    var body: some View {
        ScrollView {
            ZStack(alignment: .top) {
                if showsResult {
                    Marker2Result(viewModel: viewModel, context: context)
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
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollEdgeEffectStyle(.soft, for: .top)
        // White page while typing; the grey ground comes with the blocks of the result.
        .background {
            (showsResult ? Marker2Palette.ground : MarkerPalette.ground)
                .ignoresSafeArea()
                .animation(ResultMotion.screen(showingResult: showsResult), value: showsResult)
        }
        .foregroundStyle(MarkerPalette.text)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 10) {
                if !showsResult {
                    Text("\(viewModel.input.count) / \(TranslatorViewModel.maxInputLength)")
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(MarkerPalette.secondary)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.horizontal, 4)
                }
                TranslatorActionButton(
                    viewModel: viewModel,
                    onTranslate: context.translate,
                    onNewTranslation: context.startNew,
                    onAdd: context.add,
                    palette: AppLook.marker2.actionPalette
                )
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
    }

    // MARK: Input

    /// The whole page is the field.
    private var input: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
                .containerRelativeFrame(.vertical) { height, _ in max(height - 24, 0) }
                .contentShape(Rectangle())
                .onTapGesture { inputFocused.wrappedValue = true }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                directionRow
                Separator().padding(.top, 6).padding(.bottom, 20)
                HStack(alignment: .top, spacing: 4) {
                    // One size for the placeholder, the cursor and any length of text: longer text takes more lines.
                    TextField(
                        "Wpisz słowo, zwrot lub zdanie…",
                        text: $viewModel.input,
                        prompt: Text(verbatim: ""),
                        axis: .vertical
                    )
                    .font(.system(size: inputSize, weight: .semibold))
                    .focused(inputFocused)
                    .frame(minHeight: 80, alignment: .topLeading)
                    .overlay(alignment: .topLeading) {
                        InputPlaceholder(
                            isShown: viewModel.input.isEmpty,
                            color: MarkerPalette.secondary,
                            font: .system(size: inputSize, weight: .semibold)
                        )
                    }
                    // Always takes its place, so the text does not wrap anew with the first letter.
                    PlainIconButton("Wyczyść tekst", systemImage: "xmark.circle.fill") {
                        viewModel.input = ""
                        inputFocused.wrappedValue = true
                    }
                    .foregroundStyle(MarkerPalette.secondary)
                    .opacity(viewModel.input.isEmpty ? 0 : 1)
                    .disabled(viewModel.input.isEmpty)
                    .accessibilityHidden(viewModel.input.isEmpty)
                    .padding(.top, -2)
                    .padding(.trailing, -12)
                }
                if viewModel.reversed {
                    Label("Słyszysz słowo, ale nie wiesz jak się pisze? Wpisz je fonetycznie w swoim języku, a aplikacja odtworzy zapis.", systemImage: "lightbulb")
                        .font(.subheadline)
                        .foregroundStyle(MarkerPalette.secondary)
                        .padding(.top, 24)
                }
                if let message = viewModel.errorMessage {
                    ErrorLine(message: message).padding(.top, 24)
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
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

private struct Marker2Result: View {
    @Bindable var viewModel: TranslatorViewModel
    let context: TranslatorScreenContext
    @FocusState private var focusedField: String?
    @State private var revealStart = Date.now
    /// Width of the answer block's content and of the buttons beside the chosen word: what is left is the word's.
    @State private var answerWidth: CGFloat = 0
    @State private var buttonsWidth: CGFloat = 88
    @ScaledMetric(relativeTo: .title2) private var querySize: CGFloat = 25
    @Environment(SpeechController.self) private var speech

    /// Between the query, the answer, the card and the description.
    private static let partSpacing: CGFloat = 30
    /// How far icon buttons reach into the block's padding, so that the icons line up with its content.
    private static let buttonOverhang: CGFloat = 12

    var body: some View {
        if let result = viewModel.result {
            VStack(alignment: .leading, spacing: Self.partSpacing) {
                VStack(alignment: .leading, spacing: 18) {
                    // The text just typed stays at the top; everything else slides in under it.
                    query(result).fixedHeight().revealsInSequence(0)
                    answer(result).fixedHeight().slidesIn(1)
                }
                card(result).fixedHeight().slidesIn(2)
                if !result.translation.examples.isEmpty { examples(result).slidesIn(3) }
                if !result.translation.notes.isEmpty { remarks(result.translation.notes).slidesIn(4) }
                if let message = viewModel.errorMessage { ErrorLine(message: message).padding(.horizontal, 8) }
            }
            .padding(.top, 4)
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

    // MARK: Query

    private func query(_ result: TranslatorViewModel.Result) -> some View {
        let source = result.reversed ? result.foreign : viewModel.baseLanguage
        let target = result.reversed ? viewModel.baseLanguage : result.foreign
        return HStack(spacing: 0) {
            Button { viewModel.editInput() } label: {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(source.localizedName()) → \(target.localizedName())")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(MarkerPalette.secondary)
                        Text(result.displayedSource)
                            .font(.system(size: result.displayedSource.count > 80 ? querySize * 0.8 : querySize, weight: .semibold))
                            .multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "pencil")
                        .foregroundStyle(MarkerPalette.secondary)
                        .opacity(viewModel.hasAdded ? 0 : 1)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            // Not `.disabled`: it would fade the text out right after adding.
            .allowsHitTesting(!viewModel.hasAdded)
            .accessibilityHint(viewModel.hasAdded ? "" : "Edytuj tekst")
            if result.reversed {
                PlainSpeakButton(text: result.displayedSource, languageCode: result.foreign.code, id: "source")
                    .foregroundStyle(MarkerPalette.accent)
            }
            PlainIconButton("Nowe tłumaczenie", systemImage: "xmark.circle.fill", action: context.startNew)
                .foregroundStyle(MarkerPalette.secondary)
                .padding(.trailing, -Self.buttonOverhang)
                .disabled(viewModel.isAdding)
        }
        .padding(.leading, 8)
        .padding(.trailing, 18)
    }

    // MARK: Answer

    /// All options in the model's order; the chosen one is highlighted and expanded in place.
    private func answer(_ result: TranslatorViewModel.Result) -> some View {
        let options = result.translation.options
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(options.enumerated()), id: \.offset) { index, option in
                if index > 0 { Separator().revealsWhenStreamed() }
                optionRow(option, index: index, result: result, isOnly: options.count == 1)
                    .revealsWhenStreamed()
            }
            if viewModel.isTranslating {
                ProgressView().controlSize(.small).accessibilityLabel("Pobieram opis").padding(.vertical, 10)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { answerWidth = $0 }
        .background(alignment: .topTrailing) {
            // Never seen: only its width counts (it depends on the text size and on the voices installed).
            chosenButtons(text: "", index: -1, result: result)
                .fixedSize()
                .hidden()
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { buttonsWidth = $0 }
        }
        .modifier(Marker2Block(vertical: 6))
    }

    private func chosenButtons(text: String, index: Int, result: TranslatorViewModel.Result) -> some View {
        HStack(spacing: 0) {
            if !result.reversed {
                PlainSpeakButton(text: text, languageCode: result.foreign.code, id: "option-\(index)", isProminent: true)
            }
            CopyButton(text: text)
        }
    }

    private func optionRow(_ option: Alternative, index: Int, result: TranslatorViewModel.Result, isOnly: Bool) -> some View {
        let isSelected = index == result.selectedIndex
        return HStack(spacing: 0) {
            Button {
                Task { await viewModel.selectOption(at: index) }
            } label: {
                VStack(alignment: .leading, spacing: isSelected ? 8 : 1) {
                    MarkedText(option.text, isMarked: isSelected)
                        .modifier(FittingFont(
                            text: option.text,
                            isSelected: isSelected,
                            width: answerWidth == 0 ? 0 : answerWidth - buttonsWidth + Self.buttonOverhang - 8
                        ))
                        .fixedSize(horizontal: false, vertical: true)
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
            Group {
                if isSelected {
                    chosenButtons(text: option.text, index: index, result: result)
                } else if !result.reversed {
                    PlainSpeakButton(text: option.text, languageCode: result.foreign.code, id: "option-\(index)")
                }
            }
            .foregroundStyle(MarkerPalette.accent)
            .padding(.trailing, -Self.buttonOverhang)
        }
        .padding(.vertical, isSelected ? 14 : 9)
    }

    // MARK: Card

    /// The note and the deck it goes to; without a profile, the way to one.
    private func card(_ result: TranslatorViewModel.Result) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Heading("Fiszka")
                if let profile = result.profile {
                    Text(profile.notetypeName)
                        .font(.subheadline)
                        .foregroundStyle(MarkerPalette.secondary)
                        .lineLimit(1)
                        .layoutPriority(-1)
                }
                Spacer(minLength: 8)
                if let profile = context.profile { deckMenu(profile) }
            }
            .padding(.horizontal, 8)
            if let profile = result.profile {
                fields(profile).modifier(Marker2Block(vertical: 4))
                if let status = CardStatus(viewModel) {
                    CardStatusLine(status: status, success: MarkerPalette.success, warning: MarkerPalette.warning, secondary: MarkerPalette.secondary)
                        .padding(.horizontal, 8)
                        .padding(.top, 4)
                }
            } else {
                noProfile(result.foreign).modifier(Marker2Block())
            }
        }
    }

    private func deckMenu(_ profile: LanguageProfile) -> some View {
        DeckPickerMenu(current: profile, profiles: context.profiles, onSelect: context.selectProfile) {
            HStack(spacing: 6) {
                Image(systemName: "rectangle.stack")
                Text(profile.deckName).fontWeight(.semibold).lineLimit(1)
                Image(systemName: "chevron.down").font(.caption2.weight(.semibold))
            }
            .font(.callout)
            .foregroundStyle(MarkerPalette.accent)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .disabled(viewModel.isTranslating || viewModel.isAdding)
        .accessibilityLabel("Talia \(profile.deckName)")
    }

    private func fields(_ profile: LanguageProfile) -> some View {
        let mapping = profile.mapping
        let rows: [(name: String, value: Binding<String>, isForeign: Bool)] = mapping.fieldNames.compactMap { name in
            if name == mapping.foreignField { return (name, $viewModel.foreignText, true) }
            if name == mapping.translationField { return (name, $viewModel.baseText, false) }
            return nil
        }
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.element.name) { index, row in
                if index > 0 { Separator() }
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
                .padding(.vertical, 13)
            }
        }
        .onChange(of: focusedField) { old, _ in
            if old != nil { Task { await viewModel.commitEdits() } }
        }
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
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Description

    private func examples(_ result: TranslatorViewModel.Result) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Heading("Przykłady").padding(.bottom, 4)
            ForEach(Array(result.translation.examples.enumerated()), id: \.offset) { index, example in
                if index > 0 { Separator(color: Marker2Palette.groundSeparator).revealsWhenStreamed() }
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
                        .padding(.trailing, -Self.buttonOverhang)
                }
                .padding(.vertical, 8)
                .revealsWhenStreamed()
            }
        }
        .padding(.leading, 8)
        .padding(.trailing, 18)
    }

    private func remarks(_ notes: [TranslationNote]) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            ForEach(Array(notes.enumerated()), id: \.offset) { _, note in
                VStack(alignment: .leading, spacing: 6) {
                    if !note.label.isEmpty { Heading(verbatim: note.label) }
                    Text(note.text).textSelection(.enabled)
                }
                .revealsWhenStreamed()
            }
        }
        .padding(.horizontal, 8)
    }
}

// MARK: - Pieces

private extension View {
    /// Always as tall as the content. Without it a query of several lines made the stack squeeze the answer (its rows
    /// have only a minimum height), and the texts ran over each other.
    func fixedHeight() -> some View { fixedSize(horizontal: false, vertical: true) }

    /// A part of the result driving in from below, `order` steps after the result appeared (at once when it comes
    /// later, e.g. examples arriving while the answer streams).
    func slidesIn(_ order: Int) -> some View { modifier(SlideIn(order: order)) }
}

/// Like `revealsInSequence`, but with a long way up. In the current look the shrinking input card pulls the tiles up;
/// here nothing shrinks, so the parts travel themselves. With Reduce Motion they only fade in.
private struct SlideIn: ViewModifier {
    let order: Int
    @Environment(\.revealSequenceStart) private var sequenceStart
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Fades in at the start of the way, so that the travel itself is seen.
    @State private var isVisible = false
    @State private var isInPlace = false
    @State private var appearedAt = Date.now

    private static let distance: CGFloat = 260
    private static let stagger = 0.11

    func body(content: Content) -> some View {
        content
            // Moves as one piece: the lines inside do not run ahead when a part above grows.
            .geometryGroup()
            .environment(\.revealTileStart, appearedAt)
            .opacity(isVisible ? 1 : 0)
            .offset(y: isInPlace || reduceMotion ? 0 : Self.distance)
            .onAppear {
                guard !isVisible else { return }
                let elapsed = sequenceStart.map { Date.now.timeIntervalSince($0) } ?? .infinity
                let delay = max(0, Double(order - 1) * Self.stagger - elapsed)
                withAnimation(.easeOut(duration: reduceMotion ? 0.35 : 0.2).delay(delay)) { isVisible = true }
                withAnimation(.spring(duration: 0.65, bounce: 0.1).delay(delay)) { isInPlace = true }
            }
    }
}

/// White (dark mode: raised) block on the grey ground.
private struct Marker2Block: ViewModifier {
    var vertical: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 18)
            .padding(.vertical, vertical)
            .background(Marker2Palette.block, in: .rect(cornerRadius: 22))
    }
}

/// The largest size (up to the usual one) at which the longest word still fits in one line: words are never broken
/// into letters. Longer texts wrap between words.
private struct FittingFont: ViewModifier {
    let text: String
    let isSelected: Bool
    /// Room for the word; 0: not measured yet.
    let width: CGFloat
    @ScaledMetric(relativeTo: .largeTitle) private var heroScale: CGFloat = 1
    @ScaledMetric(relativeTo: .title3) private var optionSize: CGFloat = 20

    private static let smallest: CGFloat = 14

    func body(content: Content) -> some View {
        let preferred = isSelected ? max(52 * DisplaySize.factor(for: text), 24) * min(heroScale, 1.35) : optionSize
        content.font(.system(size: fitting(preferred), weight: isSelected ? .bold : .medium))
    }

    private func fitting(_ preferred: CGFloat) -> CGFloat {
        guard width > 0 else { return preferred }
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        var size = preferred
        while size > Self.smallest {
            let font = UIFont.systemFont(ofSize: size, weight: isSelected ? .bold : .medium)
            if words.allSatisfy({ ($0 as NSString).size(withAttributes: [.font: font]).width <= width }) { break }
            size -= 1
        }
        return size
    }
}

private struct Separator: View {
    var color = Marker2Palette.separator

    var body: some View {
        Rectangle().fill(color).frame(height: 1).accessibilityHidden(true)
    }
}

private struct Heading: View {
    let text: Text

    init(_ key: LocalizedStringKey) { text = Text(key) }
    init(verbatim: String) { text = Text(verbatim: verbatim) }

    var body: some View {
        text.font(.title3.bold()).accessibilityAddTraits(.isHeader)
    }
}

private struct ErrorLine: View {
    let message: String

    var body: some View {
        Label(message, systemImage: "exclamationmark.triangle.fill")
            .font(.subheadline)
            .foregroundStyle(MarkerPalette.warning)
    }
}
