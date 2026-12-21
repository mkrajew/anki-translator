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
        let providers = items.flatMap { $0.attachments ?? [] }
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
            if provider.canLoadObject(ofClass: String.self), let text = await loadString(from: provider) { return text }
            if let data = await loadData(from: provider, type: UTType.plainText.identifier), let text = decode(data) { return text }
        }
        for provider in providers where provider.canLoadObject(ofClass: NSAttributedString.self) {
            if let text = await loadAttributed(from: provider), !text.isEmpty { return text }
        }
        for item in items {
            if let text = item.attributedContentText?.string, !text.isEmpty { return text }
        }
        return nil
    }

    /// Type identifiers of what was shared (no content), for the "nothing to translate" message.
    static func describe(_ items: [NSExtensionItem]) -> String {
        let types = items.flatMap { $0.attachments ?? [] }.flatMap(\.registeredTypeIdentifiers)
        let hasContent = items.contains { ($0.attributedContentText?.length ?? 0) > 0 }
        return (types + (hasContent ? ["contentText"] : [])).joined(separator: ", ")
    }

    private static func decode(_ data: Data) -> String? {
        String(data: data, encoding: .utf8) ?? String(data: data, encoding: .utf16)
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
