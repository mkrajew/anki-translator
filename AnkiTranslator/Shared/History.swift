import AnkiCore
import Foundation
import SwiftData

@Model
final class HistoryRecord {
    @Attribute(.unique) var key: String
    var input: String
    var baseCode: String
    var foreignCode: String
    var reversed: Bool
    var translationData: Data
    var addedToAnki: Bool
    /// `HistoryEntry.selectedOption` and `addedOption` as JSON. Optional: stores made before them migrate as they are.
    var selectedOptionData: Data?
    var addedOptionData: Data?
    var date: Date

    init?(_ entry: HistoryEntry) {
        guard let data = try? JSONEncoder().encode(entry.translation) else { return nil }
        key = entry.key
        input = entry.input
        baseCode = entry.baseCode
        foreignCode = entry.foreignCode
        reversed = entry.reversed
        translationData = data
        addedToAnki = entry.addedToAnki
        selectedOptionData = Self.data(entry.selectedOption)
        addedOptionData = Self.data(entry.addedOption)
        date = entry.date
    }

    /// `nil` when the stored translation is unreadable (it is then skipped, never shown half-broken).
    var entry: HistoryEntry? {
        guard var translation = try? JSONDecoder().decode(Translation.self, from: translationData) else { return nil }
        translation.isComplete = true
        return HistoryEntry(
            input: input,
            baseCode: baseCode,
            foreignCode: foreignCode,
            reversed: reversed,
            translation: translation,
            addedToAnki: addedToAnki,
            selectedOption: Self.option(selectedOptionData),
            addedOption: Self.option(addedOptionData),
            date: date
        )
    }

    static func data(_ option: Alternative?) -> Data? {
        option.flatMap { try? JSONEncoder().encode($0) }
    }

    private static func option(_ data: Data?) -> Alternative? {
        data.flatMap { try? JSONDecoder().decode(Alternative.self, from: $0) }
    }
}

/// What the translator needs from the history; `HistoryStore` is the SwiftData implementation, tests use a fake.
@MainActor
protocol HistoryRecording: AnyObject {
    /// Saves a finished translation; the same key updates the existing entry (new result and date).
    func save(_ entry: HistoryEntry)
    /// Another option was chosen on screen.
    func markSelected(key: String, option: Alternative)
    /// A card with this option was added to Anki.
    func markAdded(key: String, option: Alternative)
}

@MainActor
final class HistoryStore: HistoryRecording {
    static let limit = 500
    private let context: ModelContext
    private let limit: Int

    init(context: ModelContext, limit: Int = HistoryStore.limit) {
        self.context = context
        self.limit = limit
    }

    func save(_ entry: HistoryEntry) {
        if let existing = record(key: entry.key), let data = try? JSONEncoder().encode(entry.translation) {
            existing.input = entry.input
            existing.translationData = data
            existing.date = entry.date
            // A choice belongs to the answer it was made in; an added card stays in Anki, so it stays here.
            existing.selectedOptionData = HistoryRecord.data(entry.selectedOption)
            if entry.addedToAnki {
                existing.addedToAnki = true
                existing.addedOptionData = HistoryRecord.data(entry.addedOption) ?? existing.addedOptionData
            }
        } else if let record = HistoryRecord(entry) {
            context.insert(record)
        }
        try? context.save()
        trim()
        try? context.save()
    }

    func markSelected(key: String, option: Alternative) {
        record(key: key)?.selectedOptionData = HistoryRecord.data(option)
        try? context.save()
    }

    func markAdded(key: String, option: Alternative) {
        guard let record = record(key: key) else { return }
        record.addedToAnki = true
        record.addedOptionData = HistoryRecord.data(option)
        try? context.save()
    }

    func delete(_ record: HistoryRecord) {
        context.delete(record)
        try? context.save()
    }

    func clear() {
        try? context.delete(model: HistoryRecord.self)
        try? context.save()
    }

    private func record(key: String) -> HistoryRecord? {
        var descriptor = FetchDescriptor<HistoryRecord>(predicate: #Predicate { $0.key == key })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    /// Oldest entries beyond the limit go.
    private func trim() {
        guard let count = try? context.fetchCount(FetchDescriptor<HistoryRecord>()), count > limit else { return }
        var oldest = FetchDescriptor<HistoryRecord>(sortBy: [SortDescriptor(\.date)])
        oldest.fetchLimit = count - limit
        for record in (try? context.fetch(oldest)) ?? [] { context.delete(record) }
    }
}
