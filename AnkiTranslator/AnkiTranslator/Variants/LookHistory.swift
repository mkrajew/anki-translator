import AnkiCore
import SwiftUI

// History in the test looks. The same sign as on the translator screen shows what is already in Anki:
// the highlighter in variant A, the lemon deck in variant C.

struct MarkerHistoryRow: View {
    let entry: HistoryEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(entry.displayedSource)
                .font(.subheadline)
                .foregroundStyle(MarkerPalette.secondary)
                .lineLimit(2)
            HStack(alignment: .firstTextBaseline) {
                MarkedText(entry.translation.translation, isMarked: entry.addedToAnki)
                    .font(.title3.weight(.semibold))
                    .lineLimit(2)
                Spacer(minLength: 8)
                if entry.addedToAnki {
                    Image(systemName: "checkmark")
                        .font(.footnote.bold())
                        .foregroundStyle(MarkerPalette.accent)
                        .accessibilityLabel("Dodano do Anki")
                }
            }
            HistoryCaption(entry: entry).foregroundStyle(MarkerPalette.secondary)
        }
        .foregroundStyle(MarkerPalette.text)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

struct DeckHistoryRow: View {
    let entry: HistoryEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(entry.translation.translation).font(.title3.weight(.heavy)).lineLimit(2)
                Spacer(minLength: 8)
                if entry.addedToAnki {
                    Image(systemName: "rectangle.stack.fill")
                        .font(.footnote)
                        .foregroundStyle(DeckPalette.accent)
                        .accessibilityLabel("Dodano do Anki")
                }
            }
            Text(entry.displayedSource)
                .font(.callout.weight(.semibold))
                .foregroundStyle(DeckPalette.secondary)
                .lineLimit(2)
            HistoryCaption(entry: entry)
                .foregroundStyle(DeckPalette.secondary)
                .padding(.top, 2)
        }
        .foregroundStyle(DeckPalette.text)
        .padding(.horizontal, 18)
        .padding(.vertical, 13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DeckPalette.card, in: .rect(cornerRadius: 20))
        // A card that is already in the deck lies on it.
        .padding(.bottom, entry.addedToAnki ? 8 : 0)
        .background(entry.addedToAnki ? DeckPalette.lemon : .clear, in: .rect(cornerRadius: 20))
        .contentShape(.rect(cornerRadius: 20))
    }
}

/// "Polski → Rosyjski · wczoraj" and the text as typed, when it was corrected.
private struct HistoryCaption: View {
    let entry: HistoryEntry

    var body: some View {
        let foreign = Language.with(code: entry.foreignCode).localizedName()
        let base = Language.with(code: entry.baseCode).localizedName()
        HStack(spacing: 5) {
            Text(entry.reversed ? "\(foreign) → \(base)" : "\(base) → \(foreign)")
            Text(verbatim: "·")
            Text(entry.date, format: .relative(presentation: .named))
            if let typed = entry.typedInputIfDifferent {
                Text(verbatim: "·")
                Text(verbatim: typed).italic()
            }
        }
        .font(.caption.weight(.medium))
        .lineLimit(1)
    }
}

struct HistoryRowSurface: ViewModifier {
    @Environment(\.look) private var look

    func body(content: Content) -> some View {
        switch look {
        case .current:
            content
        case .marker, .marker2:
            content
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 24, bottom: 4, trailing: 24))
                .listRowSeparatorTint(MarkerPalette.separator)
        case .deck:
            content
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20))
                .listRowSeparator(.hidden)
        }
    }
}

struct HistoryBackground: ViewModifier {
    @Environment(\.look) private var look

    func body(content: Content) -> some View {
        switch look {
        case .current:
            content
        case .marker:
            content.background(MarkerPalette.ground)
        case .marker2:
            content.background(Marker2Palette.ground)
        case .deck:
            // White title, icons and search field on the blue ground; the cards keep their own colours.
            content
                .background(DeckPalette.ground)
                .toolbarColorScheme(.dark, for: .navigationBar)
                .tint(.white)
        }
    }
}

/// Light text for "no history" and "no results" on the blue ground, also in light mode.
struct HistoryEmptyState: ViewModifier {
    @Environment(\.look) private var look
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content.environment(\.colorScheme, look == .deck ? .dark : colorScheme)
    }
}
