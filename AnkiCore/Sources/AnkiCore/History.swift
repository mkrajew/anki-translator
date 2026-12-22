import Foundation

/// One translation as the history shows it (value type; the app stores it with SwiftData).
public struct HistoryEntry: Equatable, Sendable {
    public var input: String
    public var baseCode: String
    public var foreignCode: String
    /// `false`: base → foreign, `true`: foreign → base.
    public var reversed: Bool
    public var translation: Translation
    public var addedToAnki: Bool
    public var date: Date

    public init(
        input: String,
        baseCode: String,
        foreignCode: String,
        reversed: Bool,
        translation: Translation,
        addedToAnki: Bool = false,
        date: Date = .now
    ) {
        self.input = input
        self.baseCode = baseCode
        self.foreignCode = foreignCode
        self.reversed = reversed
        self.translation = translation
        self.addedToAnki = addedToAnki
        self.date = date
    }

    /// Same input in the same languages and direction is the same entry.
    /// The title in the history list: for foreign input the model's correct spelling (`priwiet` → `привет`).
    public var displayedSource: String {
        reversed && !translation.sourceNormalized.isEmpty ? translation.sourceNormalized : input
    }

    /// The input as typed, when it differs from `displayedSource` (shown small under it); otherwise `nil`.
    public var typedInputIfDifferent: String? {
        let typed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        return typed.caseInsensitiveCompare(displayedSource) == .orderedSame ? nil : typed
    }

    public var key: String { Self.key(input: input, baseCode: baseCode, foreignCode: foreignCode, reversed: reversed) }

    public static func key(input: String, baseCode: String, foreignCode: String, reversed: Bool) -> String {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return "\(baseCode)|\(foreignCode)|\(reversed ? "r" : "f")|\(text)"
    }

    /// Search over the input and every way of saying it (case and diacritics ignored, also `ł`, `đ`, `ø`).
    public func matches(_ query: String) -> Bool {
        let query = Self.folded(query.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !query.isEmpty else { return true }
        let haystack = [input, translation.sourceNormalized] + translation.options.map(\.text)
        return haystack.contains { Self.folded($0).contains(query) }
    }

    /// Lowercase, no accents; the letters that do not decompose into base + accent are mapped by hand.
    static func folded(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .replacingOccurrences(of: "ł", with: "l")
            .replacingOccurrences(of: "đ", with: "d")
            .replacingOccurrences(of: "ø", with: "o")
    }
}
