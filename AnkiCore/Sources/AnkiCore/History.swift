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
    /// The option last chosen on screen; `nil`: the first one.
    public var selectedOption: Alternative?
    /// The option last added to Anki; `nil`: nothing added, or added before options were recorded.
    public var addedOption: Alternative?
    public var date: Date

    public init(
        input: String,
        baseCode: String,
        foreignCode: String,
        reversed: Bool,
        translation: Translation,
        addedToAnki: Bool = false,
        selectedOption: Alternative? = nil,
        addedOption: Alternative? = nil,
        date: Date = .now
    ) {
        self.input = input
        self.baseCode = baseCode
        self.foreignCode = foreignCode
        self.reversed = reversed
        self.translation = translation
        self.addedToAnki = addedToAnki || addedOption != nil
        self.selectedOption = selectedOption
        self.addedOption = addedOption
        self.date = date
    }

    /// The option the history shows: the last added one, or with nothing added the last chosen one.
    /// An added entry without a recorded option (older app) keeps showing the first one, never a mere choice.
    public var shownOption: Alternative {
        (addedToAnki ? addedOption : selectedOption) ?? translation.options[0]
    }

    /// The translation as opened from the history, with the index of `shownOption` among its options.
    /// A newer answer for the same input may no longer list that option: it is then put at the end.
    public var opened: (translation: Translation, selectedIndex: Int) {
        let shown = shownOption
        let options = translation.options
        if let index = options.firstIndex(where: { $0.text == shown.text && $0.source == shown.source })
            ?? options.firstIndex(where: { $0.text == shown.text }) {
            return (translation, index)
        }
        var extended = translation
        extended.alternatives.append(shown)
        return (extended, options.count)
    }

    /// The title in the history list: for foreign input the model's correct spelling (`priwiet` → `привет`).
    public var displayedSource: String {
        reversed && !translation.sourceNormalized.isEmpty ? translation.sourceNormalized : input
    }

    /// The input as typed, when it differs from `displayedSource` (shown small under it); otherwise `nil`.
    public var typedInputIfDifferent: String? {
        let typed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        return typed.caseInsensitiveCompare(displayedSource) == .orderedSame ? nil : typed
    }

    /// Same input in the same languages and direction is the same entry.
    public var key: String { Self.key(input: input, baseCode: baseCode, foreignCode: foreignCode, reversed: reversed) }

    public static func key(input: String, baseCode: String, foreignCode: String, reversed: Bool) -> String {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return "\(baseCode)|\(foreignCode)|\(reversed ? "r" : "f")|\(text)"
    }

    /// Search over the input and every way of saying it (case and diacritics ignored, also `ł`, `đ`, `ø`).
    public func matches(_ query: String) -> Bool {
        let query = Self.folded(query.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !query.isEmpty else { return true }
        let haystack = [input, translation.sourceNormalized, shownOption.text] + translation.options.map(\.text)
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
