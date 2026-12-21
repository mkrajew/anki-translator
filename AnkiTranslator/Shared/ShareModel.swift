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

    /// The first plain-text attachment of the shared items (a selection in Safari or another app).
    static func load(from items: [NSExtensionItem]) async -> String? {
        for provider in items.flatMap({ $0.attachments ?? [] }) where provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) && provider.canLoadObject(ofClass: String.self) {
            if let text = await loadString(from: provider) { return text }
        }
        return nil
    }

    private static func loadString(from provider: NSItemProvider) async -> String? {
        await withCheckedContinuation { continuation in
            _ = provider.loadObject(ofClass: String.self) { text, _ in continuation.resume(returning: text) }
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
