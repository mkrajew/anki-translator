import AnkiCore
import Foundation
import SwiftData

/// One translation as the history shows it (value type for view models; `HistoryRecord` is its storage).
nonisolated struct HistoryEntry: Equatable, Sendable {
    var input: String
    var baseCode: String
    var foreignCode: String
    /// `false`: base → foreign, `true`: foreign → base.
    var reversed: Bool
    var translation: Translation
    var addedToAnki = false
    var date: Date = .now

    /// Same input in the same languages and direction is the same entry.
    var key: String { Self.key(input: input, baseCode: baseCode, foreignCode: foreignCode, reversed: reversed) }

    static func key(input: String, baseCode: String, foreignCode: String, reversed: Bool) -> String {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return "\(baseCode)|\(foreignCode)|\(reversed ? "r" : "f")|\(text)"
    }

    /// Search over the input and every way of saying it.
    func matches(_ query: String) -> Bool {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return true }
        let haystack = ([input, translation.sourceNormalized] + translation.options.map(\.text))
        return haystack.contains { $0.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }
}

@Model
final class HistoryRecord {
    @Attribute(.unique) var key: String
    var input: String
    var baseCode: String
    var foreignCode: String
    var reversed: Bool
    var translationData: Data
    var addedToAnki: Bool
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
            date: date
        )
    }
}

/// What the translator needs from the history; `HistoryStore` is the SwiftData implementation, tests use a fake.
@MainActor
protocol HistoryRecording: AnyObject {
    /// Saves a finished translation; the same key updates the existing entry (new result and date).
    func save(_ entry: HistoryEntry)
    func markAdded(key: String)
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
            if entry.addedToAnki { existing.addedToAnki = true }
        } else if let record = HistoryRecord(entry) {
            context.insert(record)
        }
        try? context.save()
        trim()
        try? context.save()
    }

    func markAdded(key: String) {
        record(key: key)?.addedToAnki = true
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
