import AnkiCore
import Foundation
import SwiftData
import Testing
@testable import AnkiTranslator

/// The history model of v0.7 and older, without the recorded options. The class name must stay `HistoryRecord`:
/// it is the name of the entity in the store.
private enum SchemaV07 {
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

        init(entry: HistoryEntry) throws {
            key = entry.key
            input = entry.input
            baseCode = entry.baseCode
            foreignCode = entry.foreignCode
            reversed = entry.reversed
            translationData = try JSONEncoder().encode(entry.translation)
            addedToAnki = entry.addedToAnki
            date = entry.date
        }
    }
}

@MainActor
struct HistoryMigrationTests {
    @Test func entriesOfAnOlderStoreSurviveAndLookAsBefore() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "history.store")
        let money = Alternative(text: "бабки", source: "kasa, pieniądze", meaning: "potocznie")
        let translation = Translation(
            sourceNormalized: "kasa, w sklepie", translation: "касса", alternatives: [money], isComplete: true
        )
        let added = HistoryEntry(
            input: "kasa", baseCode: "pl", foreignCode: "ru", reversed: false, translation: translation,
            addedToAnki: true, date: Date(timeIntervalSince1970: 200)
        )
        var plain = added
        plain.input = "hajs"
        plain.addedToAnki = false
        plain.date = Date(timeIntervalSince1970: 100)

        do {
            let schema = Schema([SchemaV07.HistoryRecord.self, ProfileRecord.self])
            let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, url: url)])
            let context = ModelContext(container)
            for entry in [added, plain] { context.insert(try SchemaV07.HistoryRecord(entry: entry)) }
            try context.save()
        }

        let schema = Schema(SharedStorage.modelTypes)
        let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, url: url)])
        let context = ModelContext(container)
        let records = try context.fetch(FetchDescriptor<HistoryRecord>(sortBy: [SortDescriptor(\.date, order: .reverse)]))
        #expect(records.compactMap(\.entry) == [added, plain])
        #expect(records.compactMap(\.entry).map(\.shownOption.text) == ["касса", "касса"])

        // The migrated entry takes new records like any other.
        HistoryStore(context: context).markAdded(key: added.key, option: money)
        #expect(records[0].entry?.shownOption == money)
    }
}
