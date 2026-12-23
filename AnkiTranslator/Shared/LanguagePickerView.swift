import AnkiCore
import SwiftUI

/// Foreign language chooser: recently used on top, then every language by name; searchable.
/// Independent of profiles (a language without a profile only translates).
struct LanguagePickerView: View {
    @Environment(\.locale) private var locale
    let selected: Language
    let base: Language
    let recent: [String]
    /// Codes of languages that have a profile (marked in the list).
    let withProfile: Set<String>
    let onSelect: (Language) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    var body: some View {
        let groups = Language.picker(recent: recent, excluding: base.code, query: query, locale: locale)
        NavigationStack {
            List {
                if !groups.recent.isEmpty {
                    Section("Ostatnie") {
                        ForEach(groups.recent) { row($0) }
                    }
                }
                Section {
                    ForEach(groups.others) { row($0) }
                } header: {
                    if !groups.recent.isEmpty { Text("Wszystkie języki") }
                }
                if groups.recent.isEmpty && groups.others.isEmpty {
                    ContentUnavailableView.search(text: query)
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Szukaj języka")
            .navigationTitle("Język")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Anuluj") { dismiss() }
                }
            }
        }
    }

    private func row(_ language: Language) -> some View {
        Button {
            onSelect(language)
            dismiss()
        } label: {
            HStack {
                Text(language.localizedName(in: locale)).foregroundStyle(.primary)
                Spacer()
                if language == selected {
                    Image(systemName: "checkmark").foregroundStyle(Color.accentColor)
                }
                // The deck icon keeps one column at the right edge: rows without a profile hold an empty slot.
                if !withProfile.isEmpty {
                    Image(systemName: "rectangle.stack").foregroundStyle(.secondary)
                        .opacity(withProfile.contains(language.code) ? 1 : 0)
                        .accessibilityLabel("Ma profil")
                        .accessibilityHidden(!withProfile.contains(language.code))
                }
            }
        }
    }
}
