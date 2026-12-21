import AnkiCore
import Foundation
import SwiftData
import Testing
import UniformTypeIdentifiers
@testable import AnkiTranslator

@MainActor
struct ShareExtensionTests {
    let services = FakeServices()

    private func makeModel(signedIn: Bool = true, hasKey: Bool = true) -> ShareModel {
        ShareModel(
            translator: TranslatorViewModel(services: services, foreignLanguage: .with(code: "ru")),
            isSignedIn: signedIn,
            hasAPIKey: hasKey
        )
    }

    // MARK: Receiving text

    @Test func classifiesText() {
        #expect(SharedText.classify("  lotnisko \n") == .text("lotnisko"))
        #expect(SharedText.classify("Jadę na lotnisko.") == .text("Jadę na lotnisko."))
        #expect(SharedText.classify("https://example.com/a?b=c") == .link)
        #expect(SharedText.classify("zobacz https://example.com") == .text("zobacz https://example.com"))
        #expect(SharedText.classify("  \n ") == .empty)
        #expect(SharedText.classify(nil) == .empty)
    }

    @Test func loadsPlainTextFromExtensionItems() async {
        let item = NSExtensionItem()
        item.attachments = [
            NSItemProvider(object: URL(string: "https://example.com")! as NSURL),
            NSItemProvider(object: "аэропорт" as NSString),
        ]
        #expect(await SharedText.load(from: [item]) == "аэропорт")
    }

    @Test func decodesUTF8EvenWhenTheTypeClaimsUTF16() {
        // Safari hands over UTF-8 bytes under a UTF-16 type: they must not turn into CJK characters.
        #expect(SharedText.decode(Data("ожидаемая доставка".utf8)) == "ожидаемая доставка")
        #expect(SharedText.decode("zażółć".data(using: .utf16)!) == "zażółć")
        #expect(SharedText.decode(Data()) == nil)
    }

    @Test func unpacksAnArchivedAttributedString() throws {
        // Notes and Safari hand the selection over as an archived attributed string (a binary plist).
        let archived = try NSKeyedArchiver.archivedData(
            withRootObject: NSAttributedString(string: "Drukarka do etykiet"), requiringSecureCoding: true
        )
        #expect(SharedText.decode(archived) == "Drukarka do etykiet")
        #expect(SharedText.decode(Data("bplist00garbage".utf8)) == nil)
    }

    @Test func rejectsArchivesAndGarbage() {
        #expect(!SharedText.isPlausible("bplist00\u{27}X$version"))
        #expect(!SharedText.isPlausible("a\u{FFFD}b"))
        #expect(!SharedText.isPlausible(""))
        #expect(SharedText.isPlausible("Drukarka do etykiet\nżółć"))
    }

    @Test func loadsAnArchivedAttributedStringProvider() async throws {
        let archived = try NSKeyedArchiver.archivedData(
            withRootObject: NSAttributedString(string: "Drukarka do etykiet"), requiringSecureCoding: true
        )
        let provider = NSItemProvider()
        provider.registerDataRepresentation(forTypeIdentifier: UTType.utf16ExternalPlainText.identifier, visibility: .all) { completion in
            completion(archived, nil)
            return nil
        }
        let item = NSExtensionItem()
        item.attachments = [provider]
        #expect(await SharedText.load(from: [item]) == "Drukarka do etykiet")
    }

    @Test func loadsUTF8DataRegisteredUnderUTF16Type() async {
        let provider = NSItemProvider()
        provider.registerDataRepresentation(forTypeIdentifier: UTType.utf16ExternalPlainText.identifier, visibility: .all) { completion in
            completion(Data("ожидаемая доставка".utf8), nil)
            return nil
        }
        let item = NSExtensionItem()
        item.attachments = [provider]
        #expect(await SharedText.load(from: [item]) == "ожидаемая доставка")
    }

    @Test func fallsBackToTheItemsAttributedContent() async {
        let item = NSExtensionItem()
        item.attributedContentText = NSAttributedString(string: "zaznaczony tekst")
        item.attachments = [NSItemProvider(object: URL(string: "https://example.com")! as NSURL)]
        #expect(await SharedText.load(from: [item]) == "zaznaczony tekst")
        #expect(SharedText.describe([item]).contains("contentText"))
    }

    @Test func loadsNothingWithoutTextAttachment() async {
        let item = NSExtensionItem()
        item.attachments = [NSItemProvider(object: URL(string: "https://example.com")! as NSURL)]
        #expect(await SharedText.load(from: [item]) == nil)
        #expect(await SharedText.load(from: []) == nil)
    }

    // MARK: Sheet state

    @Test func sharedTextGoesToTheTranslator() {
        let model = makeModel()
        #expect(model.state == .loading)
        #expect(model.receive(" lotnisko "))
        #expect(model.state == .ready)
        #expect(model.translator.input == "lotnisko")
        #expect(!model.wasShortened)
    }

    @Test func longTextIsShortenedAndFlagged() {
        let model = makeModel()
        #expect(model.receive(String(repeating: "a", count: 500)))
        #expect(model.translator.input.count == TranslatorViewModel.maxInputLength)
        #expect(model.wasShortened)
    }

    @Test func withoutAccountOrKeyTheSheetAsksToOpenTheApp() {
        #expect(!makeModel(signedIn: false).receive("kot"))
        let noKey = makeModel(hasKey: false)
        #expect(!noKey.receive("kot"))
        #expect(noKey.state == .problem(.needsApp))
        #expect(noKey.translator.input.isEmpty)
        #expect(services.translator.requests.isEmpty)
    }

    @Test func linkAndEmptyTextAreReportedWithoutTranslating() {
        let link = makeModel()
        #expect(!link.receive("https://example.com"))
        #expect(link.state == .problem(.link))
        let empty = makeModel()
        #expect(!empty.receive(nil))
        #expect(empty.state == .problem(.noText))
        #expect(services.translator.requests.isEmpty)
    }

    // MARK: The view model in the extension flow

    @Test func translatesAddsAndSavesToHistory() async throws {
        let model = makeModel()
        let history = FakeHistory()
        model.translator.history = history
        #expect(model.receive("lotnisko"))
        await model.translator.translate(using: .russian)
        #expect(model.translator.foreignText == "аэропорт")
        #expect(model.translator.duplicateStatus == .new)
        #expect(history.saved.map(\.input) == ["lotnisko"])

        await model.translator.add()
        #expect(model.translator.hasAdded)
        #expect(services.anki.added.first?.deckID == 10)
        #expect(history.added.count == 1)
    }

    @Test func translatesWithoutProfileButCannotAdd() async {
        let model = makeModel()
        #expect(model.receive("lotnisko"))
        await model.translator.translate(using: nil)
        #expect(model.translator.result != nil)
        #expect(!model.translator.canAdd)
        #expect(services.anki.duplicateQueries.isEmpty)
    }

    @Test func manualDirectionTranslatesFromTheForeignLanguage() async {
        let model = makeModel()
        #expect(model.receive("аэропорт"))
        model.translator.swapDirection()
        await model.translator.translate(using: .russian)
        #expect(services.translator.requests.first?.sourceLanguage == "Russian")
        #expect(services.translator.requests.first?.targetLanguage == "Polish")
    }

    @Test func historyFromTheExtensionIsVisibleInTheAppStore() throws {
        // The extension and the app open the same store: an entry saved through one container is read through another.
        let url = FileManager.default.temporaryDirectory.appending(path: "share-\(UUID()).store")
        defer { for suffix in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: url.path + suffix) } }
        let schema = Schema(SharedStorage.modelTypes)
        let entry = HistoryEntry(
            input: "lotnisko", baseCode: "pl", foreignCode: "ru", reversed: false,
            translation: FakeTranslator().response, addedToAnki: false
        )
        do {
            let extensionContainer = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, url: url)])
            HistoryStore(context: ModelContext(extensionContainer)).save(entry)
        }
        let appContainer = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, url: url)])
        let records = try ModelContext(appContainer).fetch(FetchDescriptor<HistoryRecord>())
        #expect(records.map(\.input) == ["lotnisko"])
    }

    @Test func profileChoicePrefersTheSelectedOneForTheLanguage() {
        let second = LanguageProfile(
            id: UUID(), languageCode: "ru", deckID: 12, deckName: "Drugi", notetypeID: 1, notetypeName: "Language", mapping: LanguageProfile.russian.mapping
        )
        let all = [LanguageProfile.russian, second]
        #expect(LanguageProfile.choose(for: "ru", from: all, selectedID: second.id.uuidString) == second)
        #expect(LanguageProfile.choose(for: "ru", from: all, selectedID: "") == .russian)
        #expect(LanguageProfile.choose(for: "de", from: all, selectedID: second.id.uuidString) == nil)
    }
}
