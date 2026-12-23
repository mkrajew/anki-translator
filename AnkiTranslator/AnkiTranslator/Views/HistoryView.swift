import AnkiCore
import SwiftData
import SwiftUI

/// History of finished translations: newest first, search, swipe to delete, clear all. Tapping an entry shows it
/// on the translator screen without a new request.
struct HistoryView: View {
    let baseLanguage: Language
    var onSelect: (HistoryEntry) -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \HistoryRecord.date, order: .reverse) private var records: [HistoryRecord]
    @State private var query = ""
    @State private var confirmClear = false
    @Environment(\.look) private var look

    /// Entries of the current base language (another base language would not read right on this screen).
    private var hasEntries: Bool { records.contains { $0.baseCode == baseLanguage.code } }

    private var rows: [(record: HistoryRecord, entry: HistoryEntry)] {
        records.compactMap { record in
            guard let entry = record.entry, entry.baseCode == baseLanguage.code, entry.matches(query) else { return nil }
            return (record, entry)
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if !hasEntries {
                    ContentUnavailableView("Brak historii", systemImage: "clock", description: Text("Tu pojawią się Twoje tłumaczenia."))
                        .modifier(HistoryEmptyState())
                } else if rows.isEmpty {
                    ContentUnavailableView.search(text: query)
                        .modifier(HistoryEmptyState())
                } else {
                    list
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .modifier(HistoryBackground())
            .navigationTitle("Historia")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, prompt: "Szukaj w historii")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Zamknij") { dismiss() }
                }
                ToolbarItem(placement: .destructiveAction) {
                    Button("Wyczyść historię", systemImage: "trash") { confirmClear = true }
                        .disabled(!hasEntries)
                }
            }
            .confirmationDialog("Wyczyścić historię?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Wyczyść historię", role: .destructive) { HistoryStore(context: context).clear() }
            } message: {
                Text("Usunie wszystkie wpisy. Karty w Anki zostają.")
            }
        }
    }

    /// The rows look different in every look; searching, opening and deleting work the same.
    @ViewBuilder
    private func rowContent(_ entry: HistoryEntry) -> some View {
        switch look {
        case .current: HistoryRow(entry: entry)
        case .marker, .marker2: MarkerHistoryRow(entry: entry)
        case .deck: DeckHistoryRow(entry: entry)
        }
    }

    @ViewBuilder
    private var list: some View {
        switch look {
        case .current:
            rowList
        case .marker, .marker2:
            rowList
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
        case .deck:
            rowList
                .listStyle(.plain)
                .listRowSpacing(10)
                .scrollContentBackground(.hidden)
        }
    }

    private var rowList: some View {
        List {
            ForEach(rows, id: \.record.key) { row in
                Button {
                    onSelect(row.entry)
                    dismiss()
                } label: {
                    rowContent(row.entry)
                }
                .buttonStyle(.plain)
                .modifier(HistoryRowSurface())
            }
            .onDelete { offsets in
                let store = HistoryStore(context: context)
                let doomed = offsets.map { rows[$0].record }
                for record in doomed { store.delete(record) }
            }
        }
    }
}

private struct HistoryRow: View {
    let entry: HistoryEntry

    var body: some View {
        let foreign = Language.with(code: entry.foreignCode).localizedName()
        let base = Language.with(code: entry.baseCode).localizedName()
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text(entry.displayedSource).font(.headline).lineLimit(2)
                if let typed = entry.typedInputIfDifferent {
                    Text(typed).font(.subheadline).foregroundStyle(.tertiary).lineLimit(1)
                }
                Spacer(minLength: 8)
                if entry.addedToAnki {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color.accentColor)
                        .accessibilityLabel("Dodano do Anki")
                }
            }
            Text(entry.translation.translation).foregroundStyle(.secondary).lineLimit(2)
            HStack(spacing: 6) {
                Text(entry.reversed ? "\(foreign) → \(base)" : "\(base) → \(foreign)")
                Text("·")
                Text(entry.date, format: .relative(presentation: .named))
            }
            .font(.caption)
            .foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
    }
}
