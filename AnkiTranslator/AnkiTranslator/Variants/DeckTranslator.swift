import AnkiCore
import SwiftUI

/// Variant C, "Talia": the text is written on a flashcard lying on the deck; translating flips the card, the other
/// options stick out from under it, and adding drops a copy of the card into the deck.
struct DeckTranslator: View {
    @Bindable var viewModel: TranslatorViewModel
    let context: TranslatorScreenContext
    let inputFocused: FocusState<Bool>.Binding
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Bumped when the copy of the card reaches the deck: the deck gives way and the phone taps.
    @State private var landings = 0

    private var showsResult: Bool { viewModel.result != nil }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                if let result = viewModel.result {
                    DeckSourceRow(viewModel: viewModel, result: result, context: context)
                        .padding(.bottom, 10)
                        .transition(.opacity)
                }
                ZStack(alignment: .top) {
                    if let result = viewModel.result {
                        DeckStack(viewModel: viewModel, result: result, onLanding: { landings += 1 })
                            .id(result.historyKey)
                            .transition(.asymmetric(insertion: .identity, removal: .opacity))
                    } else {
                        inputCard.transition(CardFlip(reduceMotion: reduceMotion))
                    }
                }
                .zIndex(1)
                DeckEdge(viewModel: viewModel, context: context, landings: landings)
                if let message = viewModel.errorMessage {
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(DeckPalette.onGround)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 18)
                }
                if let result = viewModel.result {
                    DeckDescription(result: result, isStreaming: viewModel.isTranslating)
                        .id(result.historyKey)
                        .transition(.opacity)
                } else if viewModel.reversed {
                    Label("Słyszysz słowo, ale nie wiesz jak się pisze? Wpisz je fonetycznie w swoim języku, a aplikacja odtworzy zapis.", systemImage: "lightbulb")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(DeckPalette.onGroundSecondary)
                        .padding(.top, 18)
                        .transition(.opacity)
                }
            }
            .animation(ResultMotion.screen(showingResult: showsResult), value: showsResult)
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 16)
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .background(DeckPalette.ground)
        .foregroundStyle(DeckPalette.onGround)
        .safeAreaInset(edge: .bottom) {
            TranslatorActionButton(
                viewModel: viewModel,
                onTranslate: context.translate,
                onNewTranslation: context.startNew,
                onAdd: context.add,
                palette: AppLook.deck.actionPalette
            )
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .sensoryFeedback(.success, trigger: landings)
    }

    // MARK: Input card

    private var inputCard: some View {
        VStack(spacing: 0) {
            directionRow
            Spacer(minLength: 16)
            TextField(
                "Wpisz słowo, zwrot lub zdanie…",
                text: $viewModel.input,
                prompt: Text(verbatim: ""),
                axis: .vertical
            )
            .heroFont(for: viewModel.input, size: 50, weight: .heavy)
            .multilineTextAlignment(.center)
            .frame(minHeight: viewModel.input.isEmpty ? 100 : nil)
            .focused(inputFocused)
            .overlay { InputPlaceholder(isShown: viewModel.input.isEmpty, color: DeckPalette.secondary).multilineTextAlignment(.center) }
            .padding(.horizontal, 20)
            Spacer(minLength: 16)
            HStack {
                Text("\(viewModel.input.count) / \(TranslatorViewModel.maxInputLength)")
                    .font(.footnote.weight(.semibold).monospacedDigit())
                    .foregroundStyle(DeckPalette.secondary)
                Spacer()
                if !viewModel.input.isEmpty {
                    PlainIconButton("Wyczyść tekst", systemImage: "xmark.circle.fill") {
                        viewModel.input = ""
                        inputFocused.wrappedValue = true
                    }
                    .foregroundStyle(DeckPalette.secondary)
                }
            }
            .frame(minHeight: 44)
            .padding(.leading, 20)
            .padding(.trailing, 6)
        }
        .padding(.vertical, 8)
        .foregroundStyle(DeckPalette.text)
        .frame(maxWidth: .infinity, minHeight: inputFocused.wrappedValue ? 230 : 360)
        .modifier(CardSurface(color: DeckPalette.card))
        .animation(.snappy, value: inputFocused.wrappedValue)
        // The whole card is the field.
        .onTapGesture { inputFocused.wrappedValue = true }
    }

    private var directionRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) { directionItems }
            VStack(spacing: 0) { directionItems }
        }
        .font(.headline)
        .foregroundStyle(DeckPalette.text)
        .disabled(viewModel.isTranslating)
    }

    @ViewBuilder
    private var directionItems: some View {
        languageSlot(viewModel.sourceLanguage, isForeign: viewModel.reversed)
        PlainIconButton("Zamień kierunek tłumaczenia", systemImage: "arrow.left.arrow.right") {
            withAnimation(.snappy) { viewModel.swapDirection() }
        }
        .foregroundStyle(DeckPalette.accent)
        .sensoryFeedback(.selection, trigger: viewModel.reversed)
        languageSlot(viewModel.targetLanguage, isForeign: !viewModel.reversed)
    }

    @ViewBuilder
    private func languageSlot(_ language: Language, isForeign: Bool) -> some View {
        if isForeign {
            Button(action: context.pickLanguage) {
                HStack(spacing: 5) {
                    Text(language.localizedName())
                    Image(systemName: "chevron.down").font(.caption).foregroundStyle(DeckPalette.secondary)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Wybierz język: \(language.localizedName())")
        } else {
            Text(language.localizedName()).foregroundStyle(DeckPalette.secondary)
        }
    }
}

// MARK: - Source

private struct DeckSourceRow: View {
    let viewModel: TranslatorViewModel
    let result: TranslatorViewModel.Result
    let context: TranslatorScreenContext

    var body: some View {
        let source = result.reversed ? result.foreign : viewModel.baseLanguage
        let target = result.reversed ? viewModel.baseLanguage : result.foreign
        HStack(spacing: 0) {
            Button { viewModel.editInput() } label: {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(source.localizedName()) → \(target.localizedName())")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(DeckPalette.onGroundSecondary)
                        Text(result.displayedSource).font(.title3.bold()).multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "pencil")
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(viewModel.hasAdded)
            .accessibilityHint("Edytuj tekst")
            if result.reversed {
                PlainSpeakButton(text: result.displayedSource, languageCode: result.foreign.code, id: "source")
            }
            PlainIconButton("Nowe tłumaczenie", systemImage: "xmark.circle.fill", action: context.startNew)
                .padding(.trailing, -8)
                .disabled(viewModel.isAdding)
        }
        .padding(.leading, 4)
    }
}

// MARK: - Stack of options

/// The chosen option is the card on top (it is the note: both sides can be edited); the others stick out below it.
private struct DeckStack: View {
    @Bindable var viewModel: TranslatorViewModel
    let result: TranslatorViewModel.Result
    let onLanding: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(SpeechController.self) private var speech
    @FocusState private var focusedSide: Side?
    @State private var isShown = false
    @State private var showsAll = false
    @State private var flights = 0
    @State private var stackHeight: CGFloat = 0
    @State private var topCardHeight: CGFloat = 0

    private enum Side { case top, bottom }

    private static let visibleBelow = 3

    /// The chosen option first, then the rest in the model's order.
    private var order: [Int] {
        let indices = Array(result.translation.options.indices)
        return [result.selectedIndex] + indices.filter { $0 != result.selectedIndex }
    }

    var body: some View {
        let options = result.translation.options
        let below = order.dropFirst()
        // One hidden card would save nothing: the button takes its place.
        let hiddenCount = showsAll || below.count <= Self.visibleBelow + 1 ? 0 : below.count - Self.visibleBelow
        let visible = Array(order.prefix(order.count - hiddenCount))
        VStack(spacing: 0) {
            ForEach(Array(visible.enumerated()), id: \.element) { position, index in
                if options.indices.contains(index) {
                    card(options[index], index: index, position: position, count: visible.count)
                        .zIndex(Double(visible.count - position))
                }
            }
            if hiddenCount > 0 { moreButton(hiddenCount) }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { stackHeight = $0 }
        .overlay(alignment: .top) { flyingCopy }
        .animation(reduceMotion ? .default : .spring(duration: 0.5, bounce: 0.18), value: result.selectedIndex)
        .animation(.snappy, value: result.translation)
        .animation(.snappy, value: showsAll)
        .animation(.snappy, value: CardStatus(viewModel))
        .sensoryFeedback(.selection, trigger: result.selectedIndex)
        .onAppear {
            guard !isShown else { return }
            withAnimation(reduceMotion ? .default : .spring(duration: 0.55, bounce: 0.25).delay(0.16)) { isShown = true }
        }
        .onDisappear { speech.stop() }
        .onChange(of: focusedSide) { old, _ in
            if old != nil { Task { await viewModel.commitEdits() } }
        }
        .onChange(of: viewModel.hasAdded) { _, added in
            guard added else { return }
            if reduceMotion {
                onLanding()
            } else {
                flights += 1
                Task {
                    try? await Task.sleep(for: .seconds(0.5))
                    onLanding()
                }
            }
        }
    }

    private func card(_ option: Alternative, index: Int, position: Int, count: Int) -> some View {
        let isTop = position == 0
        return ZStack(alignment: .top) {
            if isTop {
                topFace(option, index: index)
                    .transition(.opacity)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { topCardHeight = $0 }
            } else {
                peek(option, index: index)
                    .padding(.top, CardSurface.radius)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity)
        .modifier(CardSurface(color: isTop ? DeckPalette.card : DeckPalette.cardBelow.mix(with: DeckPalette.cardLowest, by: Double(position - 1) / Double(max(count - 2, 1)))))
        // The top card turns over; the others slide out from under it, one after another.
        .rotation3DEffect(.degrees(isTop && !isShown && !reduceMotion ? -90 : 0), axis: (1, 0, 0), perspective: 0.4)
        .offset(y: isTop || isShown || reduceMotion ? 0 : -44 * CGFloat(position))
        .opacity(isShown || (isTop && !reduceMotion) ? 1 : 0)
        .padding(.top, isTop ? 0 : -CardSurface.radius)
        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
    }

    // MARK: Top card

    private func topFace(_ option: Alternative, index: Int) -> some View {
        let mapping = result.profile?.mapping
        let target = result.reversed ? viewModel.baseLanguage : result.foreign
        let topField = result.reversed ? mapping?.translationField : mapping?.foreignField
        let bottomField = result.reversed ? mapping?.foreignField : mapping?.translationField
        // The word can be corrected on the card: copying and speaking use what the card says.
        let cardText = result.profile == nil ? option.text : (result.reversed ? viewModel.baseText : viewModel.foreignText)
        return VStack(spacing: 0) {
            HStack {
                CopyButton(text: cardText, isProminent: true)
                Spacer()
                if !result.reversed {
                    PlainSpeakButton(text: cardText, languageCode: result.foreign.code, id: "option-\(index)", isProminent: true)
                }
            }
            .overlay {
                Text(verbatim: topField ?? target.localizedName())
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(DeckPalette.secondary)
            }
            .foregroundStyle(DeckPalette.accent)
            side(.top, name: topField, text: result.reversed ? $viewModel.baseText : $viewModel.foreignText, fallback: option.text)
                .heroFont(for: option.text, size: 52, weight: .heavy)
                .padding(.horizontal, 14)
            if !option.meaning.isEmpty {
                Text(option.meaning)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(DeckPalette.secondary)
                    .padding(.horizontal, 14)
                    .padding(.top, 4)
            }
            if result.profile != nil {
                CardFold().padding(.vertical, 16)
                if let bottomField {
                    Text(verbatim: bottomField)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(DeckPalette.secondary)
                }
                side(.bottom, name: bottomField, text: result.reversed ? $viewModel.foreignText : $viewModel.baseText, fallback: result.displayedSource)
                    .font(.title2.bold())
                    .padding(.horizontal, 14)
                    .padding(.top, 2)
                if let status = CardStatus(viewModel) {
                    CardStatusLine(status: status, success: DeckPalette.success, warning: DeckPalette.warning, secondary: DeckPalette.secondary)
                        .fontWeight(.medium)
                        .multilineTextAlignment(.leading)
                        .padding(.horizontal, 16)
                        .padding(.top, 14)
                }
            }
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(DeckPalette.text)
        .padding(.horizontal, 6)
        .padding(.top, 6)
        .padding(.bottom, 20)
    }

    /// One side of the card: an editable note field, or plain text without a profile and after adding.
    @ViewBuilder
    private func side(_ side: Side, name: String?, text: Binding<String>, fallback: String) -> some View {
        if result.profile == nil {
            Text(fallback).textSelection(.enabled)
        } else if viewModel.hasAdded || name == nil {
            Text(text.wrappedValue)
        } else {
            TextField(name ?? "", text: text, axis: .vertical)
                .focused($focusedSide, equals: side)
        }
    }

    // MARK: Cards below

    private func peek(_ option: Alternative, index: Int) -> some View {
        HStack(spacing: 4) {
            Button {
                focusedSide = nil
                Task { await viewModel.selectOption(at: index) }
            } label: {
                VStack(alignment: .leading, spacing: 1) {
                    Text(option.text).font(.title3.bold()).foregroundStyle(DeckPalette.text)
                    if !option.meaning.isEmpty {
                        Text(option.meaning).font(.footnote.weight(.medium)).foregroundStyle(DeckPalette.secondary).lineLimit(2)
                    }
                }
                .multilineTextAlignment(.leading)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .allowsHitTesting(!viewModel.isTranslating && !viewModel.isAdding)
            .accessibilityHint("Wybierz tę opcję")
            if !result.reversed {
                PlainSpeakButton(text: option.text, languageCode: result.foreign.code, id: "option-\(index)")
                    .foregroundStyle(DeckPalette.accent)
            }
        }
        .padding(.leading, 20)
        .padding(.trailing, 6)
    }

    private func moreButton(_ count: Int) -> some View {
        Button { showsAll = true } label: {
            Label("Więcej opcji: \(count)", systemImage: "chevron.down")
                .font(.subheadline.bold())
                .foregroundStyle(DeckPalette.accent)
                .frame(maxWidth: .infinity, minHeight: 46)
                .padding(.top, CardSurface.radius)
                .modifier(CardSurface(color: DeckPalette.cardLowest))
        }
        .buttonStyle(.plain)
        .padding(.top, -CardSurface.radius)
        .opacity(isShown ? 1 : 0)
    }

    // MARK: Adding

    private struct Flight {
        var travel: CGFloat = 0
        var scale: CGFloat = 1
        var opacity: Double = 0
    }

    /// A copy of the card that lifts and drops into the deck under the stack.
    private var flyingCopy: some View {
        let distance = max(stackHeight - topCardHeight / 2 + 10, 0)
        return VStack(spacing: 6) {
            Text(verbatim: result.reversed ? viewModel.baseText : viewModel.foreignText).font(.largeTitle.weight(.heavy))
            Text(verbatim: result.reversed ? viewModel.foreignText : viewModel.baseText).font(.title3.bold())
        }
        .lineLimit(1)
        .minimumScaleFactor(0.4)
        .padding(.horizontal, 20)
        .foregroundStyle(DeckPalette.text)
        .frame(maxWidth: .infinity)
        .frame(height: max(topCardHeight, 1))
        .modifier(CardSurface(color: DeckPalette.card))
        .keyframeAnimator(initialValue: Flight(), trigger: flights) { view, flight in
            view
                .scaleEffect(flight.scale)
                .offset(y: flight.travel * distance)
                .opacity(flight.opacity)
        } keyframes: { _ in
            KeyframeTrack(\.opacity) {
                MoveKeyframe(1)
                LinearKeyframe(1, duration: 0.44)
                LinearKeyframe(0, duration: 0.08)
            }
            KeyframeTrack(\.scale) {
                CubicKeyframe(0.9, duration: 0.16)
                CubicKeyframe(0.24, duration: 0.36)
            }
            KeyframeTrack(\.travel) {
                CubicKeyframe(-0.05, duration: 0.16)
                CubicKeyframe(1, duration: 0.36)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Deck

/// The lemon deck under the cards: shows which deck the card goes to and lets the user choose another one.
private struct DeckEdge: View {
    let viewModel: TranslatorViewModel
    let context: TranslatorScreenContext
    let landings: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if let profile = context.profile {
                DeckPickerMenu(current: profile, profiles: context.profiles, onSelect: context.selectProfile) {
                    label("rectangle.stack", chevron: true) { Text("Talia \(profile.deckName)") }
                }
                // Not `.disabled`: the deck would fade out and back during every translation.
                .allowsHitTesting(!viewModel.isTranslating && !viewModel.isAdding)
            } else {
                Button { context.createProfile(viewModel.foreignLanguage) } label: {
                    label("rectangle.stack.badge.plus", chevron: false) {
                        VStack(spacing: 2) {
                            Text("Brak profilu dla języka: \(viewModel.foreignLanguage.localizedName()). Utwórz profil")
                            if viewModel.result != nil {
                                Text("Tłumaczenie działa bez profilu. Aby dodawać fiszki do Anki, utwórz profil z talią i polami notatki.")
                                    .font(.footnote.weight(.medium))
                            }
                        }
                    }
                }
                .disabled(viewModel.isTranslating)
            }
        }
        .buttonStyle(.plain)
        .padding(.top, CardSurface.radius)
        .modifier(CardSurface(color: DeckPalette.lemon))
        .padding(.top, -CardSurface.radius)
        .phaseAnimator(reduceMotion ? [0] : [0, 1, 0], trigger: landings) { view, phase in
            view.scaleEffect(1 + 0.03 * phase, anchor: .top).offset(y: 5 * phase)
        } animation: { phase in
            phase == 1 ? .spring(duration: 0.12) : .spring(duration: 0.35, bounce: 0.5)
        }
    }

    private func label(_ systemImage: String, chevron: Bool, @ViewBuilder text: () -> some View) -> some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage)
            text().multilineTextAlignment(.center)
            if chevron { Image(systemName: "chevron.down").font(.caption2.bold()) }
        }
        .font(.callout.bold())
        .foregroundStyle(DeckPalette.onLemon)
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: 46)
        .contentShape(Rectangle())
    }
}

// MARK: - Examples and remarks

/// Written straight on the ground: only cards are cards.
private struct DeckDescription: View {
    let result: TranslatorViewModel.Result
    let isStreaming: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !result.translation.examples.isEmpty {
                heading(Text("Przykłady"))
                ForEach(Array(result.translation.examples.enumerated()), id: \.offset) { index, example in
                    if index > 0 { Rectangle().fill(.white.opacity(0.28)).frame(height: 1) }
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(example.text).fontWeight(.bold).textSelection(.enabled)
                            if !example.translation.isEmpty {
                                Text(example.translation).font(.callout.weight(.medium)).foregroundStyle(DeckPalette.onGroundSecondary)
                            }
                        }
                        Spacer(minLength: 0)
                        PlainSpeakButton(text: example.text, languageCode: result.foreign.code, id: "example-\(index)")
                            .padding(.trailing, -8)
                    }
                    .padding(.vertical, 8)
                    .revealsWhenStreamed()
                }
            }
            ForEach(Array(result.translation.notes.enumerated()), id: \.offset) { _, note in
                VStack(alignment: .leading, spacing: 0) {
                    if !note.label.isEmpty { heading(Text(verbatim: note.label)) }
                    Text(note.text).fontWeight(.medium).textSelection(.enabled)
                }
                .revealsWhenStreamed()
            }
            if isStreaming {
                ProgressView().tint(.white).accessibilityLabel("Pobieram opis").frame(maxWidth: .infinity).padding(.top, 20)
            }
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.snappy, value: result.translation)
    }

    private func heading(_ text: Text) -> some View {
        text.font(.title3.weight(.heavy))
            .accessibilityAddTraits(.isHeader)
            .padding(.top, 24)
            .padding(.bottom, 4)
    }
}

// MARK: - Pieces

struct CardSurface: ViewModifier {
    static let radius: CGFloat = 28
    let color: Color

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: Self.radius)
                    .fill(color)
                    .shadow(color: Color(red: 0.02, green: 0.08, blue: 0.24).opacity(0.2), radius: 9, y: 5)
            }
            .contentShape(.rect(cornerRadius: Self.radius))
    }
}

/// The dashed line between the two sides of the card.
private struct CardFold: View {
    var body: some View {
        Line()
            .stroke(DeckPalette.separator, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [5, 6]))
            .frame(height: 2)
            .padding(.horizontal, 14)
            .accessibilityHidden(true)
    }

    nonisolated private struct Line: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                path.move(to: CGPoint(x: rect.minX, y: rect.midY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            }
        }
    }
}

/// The input card turning away (the result card turns in, see `DeckStack`) and turning back.
private struct CardFlip: Transition {
    let reduceMotion: Bool

    func body(content: Content, phase: TransitionPhase) -> some View {
        content
            .rotation3DEffect(.degrees(phase.isIdentity || reduceMotion ? 0 : 90), axis: (1, 0, 0), perspective: 0.4)
            .opacity(phase.isIdentity ? 1 : 0)
    }
}
