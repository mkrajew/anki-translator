import SwiftUI

/// White card on the grouped background (option A of the mockup).
struct Card<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))
    }
}

/// Small uppercase section label inside a card.
struct CardLabel: View {
    let text: Text
    var tint: Color = .secondary

    init(_ key: LocalizedStringKey, tint: Color = .secondary) {
        text = Text(key)
        self.tint = tint
    }

    init(verbatim: String, tint: Color = .secondary) {
        text = Text(verbatim)
        self.tint = tint
    }

    var body: some View {
        text
            .font(.footnote.weight(.semibold))
            .textCase(.uppercase)
            .foregroundStyle(tint)
    }
}

/// Banner with an icon and tinted background (status, errors).
struct Banner<Content: View>: View {
    let systemImage: String
    let tint: Color
    @ViewBuilder var content: Content

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 4) {
                content
            }
            .font(.subheadline)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 16))
    }
}

/// Colored rounded-square icon as in iOS Settings.
struct SettingsIcon: View {
    let systemImage: String
    let color: Color

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 30, height: 30)
            .background(color, in: RoundedRectangle(cornerRadius: 8))
    }
}

/// Small ✕ next to the input field: clears the whole text at once; hidden while the field is empty.
struct ClearInputButton: View {
    @Binding var text: String
    var onClear: () -> Void = {}

    var body: some View {
        if !text.isEmpty {
            Button("Wyczyść tekst", systemImage: "xmark.circle.fill") {
                text = ""
                onClear()
            }
            .labelStyle(.iconOnly)
            .font(.body)
            .foregroundStyle(.tertiary)
            .buttonStyle(.plain)
        }
    }
}
