import AnkiCore
import Foundation
import Observation
import UniformTypeIdentifiers

/// Text handed over by the Share Extension: plain text only; a lone link is not a thing to translate.
enum SharedText {
    enum Classification: Equatable {
        case text(String)
        case empty
        case link
    }

    static func classify(_ raw: String?) -> Classification {
        let text = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return .empty }
        if !text.contains(where: \.isWhitespace), let url = URL(string: text),
           let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme), url.host() != nil {
            return .link
        }
        return .text(text)
    }

    /// The shared text. Apps hand it over differently: as a plain-text attachment (Messages), as a text
    /// representation that is not a `String` object, as rich text, or only in the item's attributed content
    /// (Safari, Notes), so every way is tried in turn.
    static func load(from items: [NSExtensionItem]) async -> String? {
        await loadDetailed(from: items)?.text
    }

    /// Like `load`, with the way the text was obtained (for the debug line). Every candidate is checked:
    /// an archive or a wrongly decoded blob is skipped in favour of the next way.
    static func loadDetailed(from items: [NSExtensionItem]) async -> (text: String, source: String)? {
        let providers = items.flatMap { $0.attachments ?? [] }
        for provider in providers where provider.canLoadObject(ofClass: NSAttributedString.self) {
            if let text = await loadAttributed(from: provider), isPlausible(text) { return (text, "attributed") }
        }
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
            // Raw bytes, UTF-8 before the rest: the `String` object of a provider whose type claims UTF-16
            // reads UTF-8 bytes as UTF-16 and returns CJK garbage (seen with Safari).
            let types = provider.registeredTypeIdentifiers
                .filter { UTType($0)?.conforms(to: .plainText) == true }
                .sorted { rank($0) < rank($1) }
            for type in types {
                if let data = await loadData(from: provider, type: type), let text = decode(data), isPlausible(text) {
                    return (text, "data:\(type)")
                }
            }
            if provider.canLoadObject(ofClass: String.self), let text = await loadString(from: provider), isPlausible(text) {
                return (text, "string")
            }
        }
        for item in items {
            if let text = item.attributedContentText?.string, isPlausible(text) { return (text, "contentText") }
        }
        return nil
    }

    /// Text, not an archive or a mis-decoded blob: no property-list header, no replacement or control characters.
    static func isPlausible(_ text: String) -> Bool {
        guard !text.isEmpty, !text.hasPrefix("bplist00"), !text.contains("NSKeyedArchiver") else { return false }
        return !text.unicodeScalars.contains { scalar in
            scalar == "\u{FFFD}" || (scalar.value < 0x20 && scalar != "\n" && scalar != "\t" && scalar != "\r")
        }
    }

    /// Type identifiers of what was shared (no content), for the "nothing to translate" message.
    static func describe(_ items: [NSExtensionItem]) -> String {
        let types = items.flatMap { $0.attachments ?? [] }.flatMap(\.registeredTypeIdentifiers)
        let hasContent = items.contains { ($0.attributedContentText?.length ?? 0) > 0 }
        return (types + (hasContent ? ["contentText"] : [])).joined(separator: ", ")
    }

    private static func rank(_ type: String) -> Int {
        switch type {
        case UTType.utf8PlainText.identifier: 0
        case UTType.plainText.identifier: 1
        default: 2
        }
    }

    /// UTF-16 only with a byte order mark; otherwise UTF-8 (the usual case, also for types that claim UTF-16).
    /// A binary property list is an archived `NSAttributedString` (Notes, Safari): its text is unpacked.
    static func decode(_ data: Data) -> String? {
        if data.starts(with: Array("bplist00".utf8)) {
            let text = (try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSAttributedString.self, from: data))?.string
            return text?.isEmpty == false ? text : nil
        }
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]) {
            return String(data: data, encoding: .utf16)
        }
        let text = String(data: data, encoding: .utf8)
        return text?.isEmpty == false ? text : nil
    }

    private static func loadString(from provider: NSItemProvider) async -> String? {
        await withCheckedContinuation { continuation in
            _ = provider.loadObject(ofClass: String.self) { text, _ in continuation.resume(returning: text) }
        }
    }

    private static func loadAttributed(from provider: NSItemProvider) async -> String? {
        await withCheckedContinuation { continuation in
            _ = provider.loadObject(ofClass: NSAttributedString.self) { text, _ in continuation.resume(returning: (text as? NSAttributedString)?.string) }
        }
    }

    private static func loadData(from provider: NSItemProvider, type: String) async -> Data? {
        await withCheckedContinuation { continuation in
            _ = provider.loadDataRepresentation(forTypeIdentifier: type) { data, _ in continuation.resume(returning: data) }
        }
    }
}

/// State of the Share Extension sheet: decides what to show before anything is sent to OpenAI.
@Observable
final class ShareModel {
    enum Problem: Equatable {
        /// No AnkiWeb account or no OpenAI key (the user has to sign in in the app).
        case needsApp
        case noText
        case link
        case storageUnavailable
    }

    enum State: Equatable {
        case loading
        case ready
        case problem(Problem)
    }

    let translator: TranslatorViewModel
    private(set) var state = State.loading
    /// The shared text was longer than the translator accepts and was cut.
    private(set) var wasShortened = false
    /// Types of what was shared, shown with "no text" (helps when an app hands text over in an unexpected way).
    var diagnostics = ""
    private let isSignedIn: Bool
    private let hasAPIKey: Bool

    init(translator: TranslatorViewModel, isSignedIn: Bool, hasAPIKey: Bool) {
        self.translator = translator
        self.isSignedIn = isSignedIn
        self.hasAPIKey = hasAPIKey
    }

    /// Puts the shared text into the translator. Returns `true` when the translation can start right away.
    @discardableResult
    func receive(_ raw: String?) -> Bool {
        guard isSignedIn, hasAPIKey else {
            state = .problem(.needsApp)
            return false
        }
        switch SharedText.classify(raw) {
        case .empty:
            state = .problem(.noText)
            return false
        case .link:
            state = .problem(.link)
            return false
        case .text(let text):
            translator.input = text
            wasShortened = text.count > TranslatorViewModel.maxInputLength
            state = .ready
            return true
        }
    }

    func fail(_ problem: Problem) {
        state = .problem(problem)
    }
}
