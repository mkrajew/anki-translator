import AnkiCore
import SwiftUI

// History in the Modern look: what is already in Anki is highlighted, as on the translator screen.

struct ModernHistoryRow: View {
    let entry: HistoryEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(entry.displayedSource)
                .font(.subheadline)
                .foregroundStyle(ModernPalette.secondary)
                .lineLimit(2)
            HStack(alignment: .firstTextBaseline) {
                MarkedText(entry.shownOption.text, isMarked: entry.addedToAnki)
                    .font(.title3.weight(.semibold))
                    .lineLimit(2)
                Spacer(minLength: 8)
                if entry.addedToAnki {
                    Image(systemName: "checkmark")
                        .font(.footnote.bold())
                        .foregroundStyle(ModernPalette.accent)
                        .accessibilityLabel("Dodano do Anki")
                }
            }
            HistoryCaption(entry: entry).foregroundStyle(ModernPalette.secondary)
        }
        .foregroundStyle(ModernPalette.text)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// "Polski → Rosyjski · wczoraj" and the text as typed, when it was corrected.
private struct HistoryCaption: View {
    @Environment(\.locale) private var locale
    let entry: HistoryEntry

    var body: some View {
        let foreign = Language.with(code: entry.foreignCode).localizedName(in: locale)
        let base = Language.with(code: entry.baseCode).localizedName(in: locale)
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
        case .basic:
            content
        case .modern:
            content
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 24, bottom: 4, trailing: 24))
                .listRowSeparatorTint(ModernPalette.groundSeparator)
        }
    }
}

struct HistoryBackground: ViewModifier {
    @Environment(\.look) private var look

    func body(content: Content) -> some View {
        switch look {
        case .basic:
            content
        case .modern:
            content.background(ModernPalette.ground)
        }
    }
}
