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
    public var key: String { Self.key(input: input, baseCode: baseCode, foreignCode: foreignCode, reversed: reversed) }

    public static func key(input: String, baseCode: String, foreignCode: String, reversed: Bool) -> String {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return "\(baseCode)|\(foreignCode)|\(reversed ? "r" : "f")|\(text)"
    }

    /// Search over the input and every way of saying it (case and diacritics ignored).
    public func matches(_ query: String) -> Bool {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return true }
        let haystack = [input, translation.sourceNormalized] + translation.options.map(\.text)
        return haystack.contains { $0.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }
}
