import AnkiCore
import SwiftUI

/// Motion between the input and the translation result, shared by the app and the Share Extension.
/// One language of motion: what appears rises a little, sharpens from a blur and grows from 96 % while it fades in;
/// what goes away blurs and fades. With Reduce Motion only the fades stay.
enum ResultMotion {
    /// Input → result: the input card shrinks into the source card, the rest of the screen follows.
    static let forward = Animation.smooth(duration: 0.45)
    /// Result → input: shorter, the user wants to type.
    static let back = Animation.smooth(duration: 0.3)
    /// One tile or row appearing.
    static let reveal = Animation.smooth(duration: 0.5)
    /// Delay between consecutive tiles of the result.
    static let stagger = 0.06
    /// A row appearing within this time after its tile is part of the tile and does not animate on its own.
    static let sameMomentWindow = 0.3

    static func screen(showingResult: Bool) -> Animation {
        showingResult ? forward : back
    }
}

extension View {
    /// The hidden state of the reveal (see `ResultMotion`). `rises`: comes from slightly below.
    func revealEffect(hidden: Bool, rises: Bool = true, reduceMotion: Bool) -> some View {
        let moves = hidden && !reduceMotion
        return opacity(hidden ? 0 : 1)
            .blur(radius: moves ? 8 : 0)
            .scaleEffect(moves ? 0.96 : 1)
            .offset(y: moves && rises ? 14 : 0)
    }

    /// A tile of the result: appears `order` × `ResultMotion.stagger` after the result did (or at once, if it comes
    /// later, e.g. examples arriving while the answer streams).
    func revealsInSequence(_ order: Int) -> some View {
        modifier(RevealOnAppear(order: order))
    }

    /// A row added to a tile while the answer streams (another option, example, remark): appears the same way.
    /// Rows that come together with their tile appear with it.
    func revealsWhenStreamed() -> some View {
        modifier(RevealOnAppear(order: nil))
    }
}

/// Transition for views that come and go with the result (the direction card, the input contents, the hint).
struct BlurReveal: Transition {
    var rises = true
    var reduceMotion: Bool

    func body(content: Content, phase: TransitionPhase) -> some View {
        content.revealEffect(hidden: !phase.isIdentity, rises: rises, reduceMotion: reduceMotion)
    }
}

extension EnvironmentValues {
    /// When the result appeared: the start of the tile sequence.
    @Entry var revealSequenceStart: Date?
    /// When the enclosing tile appeared (rows coming with it do not animate on their own).
    @Entry var revealTileStart: Date?
}

/// Reveal driven by `onAppear`, not by a transition: it works for views inserted as part of a larger view
/// (a transition runs only on the outermost inserted view) and for rows that appear while the answer streams.
private struct RevealOnAppear: ViewModifier {
    /// Position in the tile sequence; `nil`: a row inside a tile.
    let order: Int?
    @Environment(\.revealSequenceStart) private var sequenceStart
    @Environment(\.revealTileStart) private var tileStart
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isShown = false
    /// Set when the view is inserted; passed to the rows inside a tile.
    @State private var appearedAt = Date.now

    func body(content: Content) -> some View {
        content
            .environment(\.revealTileStart, order == nil ? tileStart : appearedAt)
            .revealEffect(hidden: !isShown, reduceMotion: reduceMotion)
            .onAppear(perform: show)
    }

    private func show() {
        guard !isShown else { return }
        if let order {
            let elapsed = sequenceStart.map { Date.now.timeIntervalSince($0) } ?? .infinity
            let delay = max(0, Double(order) * ResultMotion.stagger - elapsed)
            withAnimation(ResultMotion.reveal.delay(delay)) { isShown = true }
        } else if let tileStart, Date.now.timeIntervalSince(tileStart) < ResultMotion.sameMomentWindow {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { isShown = true }
        } else {
            withAnimation(ResultMotion.reveal) { isShown = true }
        }
    }
}

/// The card at the top of the screen: the input before translating, the compact source once the result is there.
/// One card for both, so translating shrinks the input card into the source card (its frame animates) while the
/// contents cross-fade; going back grows it again.
struct SourceCard<Input: View>: View {
    let viewModel: TranslatorViewModel
    /// ✕: clears input and result and focuses the input field (done by the parent).
    var onNewTranslation: () -> Void
    @ViewBuilder var input: Input
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Card {
            ZStack(alignment: .topLeading) {
                if let result = viewModel.result {
                    SourceRow(viewModel: viewModel, result: result, onNewTranslation: onNewTranslation)
                        .transition(AsymmetricTransition(
                            insertion: BlurReveal(rises: false, reduceMotion: reduceMotion).animation(ResultMotion.reveal),
                            removal: OpacityTransition()
                        ))
                } else {
                    input
                        .transition(BlurReveal(rises: false, reduceMotion: reduceMotion))
                }
            }
        }
        // The outgoing input is taller than the shrinking card for a moment.
        .clipShape(.rect(cornerRadius: 20))
    }
}

/// Contents of the source card: direction, the source text (tap: edit it), speaker for foreign input, ✕.
private struct SourceRow: View {
    @Environment(\.locale) private var locale
    let viewModel: TranslatorViewModel
    let result: TranslatorViewModel.Result
    var onNewTranslation: () -> Void

    var body: some View {
        let source = result.reversed ? result.foreign : viewModel.baseLanguage
        let target = result.reversed ? viewModel.baseLanguage : result.foreign
        HStack(spacing: 12) {
            Button {
                viewModel.editInput()
            } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        CardLabel(verbatim: "\(source.localizedName(in: locale)) → \(target.localizedName(in: locale))")
                        Text(result.displayedSource)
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
            if result.reversed {
                // The input is in the foreign language: the cleaned-up term is what gets read.
                SpeakButton(
                    text: result.displayedSource,
                    languageCode: result.foreign.code,
                    id: "source"
                )
            }
            Button("Nowe tłumaczenie", systemImage: "xmark.circle.fill", action: onNewTranslation)
                .labelStyle(.iconOnly)
                .font(.title3)
                .foregroundStyle(.secondary)
                .buttonStyle(.plain)
                .disabled(viewModel.isAdding)
        }
    }
}
