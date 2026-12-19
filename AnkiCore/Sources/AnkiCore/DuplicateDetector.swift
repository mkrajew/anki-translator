import Foundation

/// MVP duplicate detection (`docs/PROJECT.md` F3, `docs/ANKIWEB.md` §3):
/// a targeted regex search per field on AnkiWeb, then a local comparison after normalization.
public enum DuplicateDetector {
    /// One OR-ed condition: `field` matches `text`.
    public struct FieldTerm: Sendable, Equatable {
        public var field: String
        public var text: String

        public init(field: String, text: String) {
            self.field = field
            self.text = text
        }
    }

    /// Lowercase, no HTML/`&nbsp;`, punctuation and symbols → space, no combining marks
    /// (e.g. stress marks), `ё` → `е`, single spaces.
    /// Precomposed letters (`й`, `ś`) are kept, so the result can be searched for on the server.
    public static func normalize(_ text: String) -> String {
        let lowered = AnkiFieldText.plainText(fromHTML: text).lowercased().precomposedStringWithCanonicalMapping
        var scalars = String.UnicodeScalarView()
        for scalar in lowered.unicodeScalars {
            switch scalar.properties.generalCategory {
            case .nonspacingMark, .enclosingMark:
                continue
            case .connectorPunctuation, .dashPunctuation, .openPunctuation, .closePunctuation,
                 .initialPunctuation, .finalPunctuation, .otherPunctuation,
                 .mathSymbol, .currencySymbol, .modifierSymbol, .otherSymbol:
                scalars.append(" ")
            default:
                scalars.append(scalar == "ё" ? "е" : scalar)
            }
        }
        return String(scalars).split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Same text after normalization.
    public static func isMatch(_ lhs: String, _ rhs: String) -> Bool {
        let normalized = normalize(lhs)
        return !normalized.isEmpty && normalized == normalize(rhs)
    }

    /// `deck:"<deck>" ("<F1>:re:(?is)<p>" OR "<F2>:re:(?is)<p>")`; nil when the text normalizes to nothing.
    public static func searchQuery(for text: String, deck: String, fields: [String]) -> String? {
        searchQuery(deck: deck, terms: fields.map { FieldTerm(field: $0, text: text) })
    }

    public static func searchQuery(deck: String, terms: [FieldTerm]) -> String? {
        let clauses = terms.compactMap { term -> String? in
            guard let pattern = regexPattern(for: term.text) else { return nil }
            return "\"\(escapeName(term.field, extra: ":")):re:(?is)\(pattern)\""
        }
        guard !clauses.isEmpty else { return nil }
        return "deck:\"\(escapeName(deck))\" (\(clauses.joined(separator: " OR ")))"
    }

    /// Whole words of the normalized text, in order: `\bw1\b.*\bw2\b`, `е` → `[её]`,
    /// optional combining marks after each letter (stored stress marks: `приве́т`).
    /// Loose on purpose (HTML and punctuation between words); `duplicates(of:in:)` decides.
    static func regexPattern(for text: String) -> String? {
        let words = normalize(text).split(separator: " ")
        guard !words.isEmpty else { return nil }
        return words.map { #"\b"# + escapeRegex($0) + #"\b"# }.joined(separator: ".*")
    }

    /// Candidates whose fields equal `text` after normalization.
    public static func duplicates(of text: String, in hits: [SearchHit]) -> [SearchHit] {
        let normalized = normalize(text)
        guard !normalized.isEmpty else { return [] }
        return hits.filter { hit in hit.fields.contains { normalize($0) == normalized } }
    }

    private static func escapeRegex(_ word: Substring) -> String {
        var out = ""
        for character in word {
            switch character {
            case "е": out += "[её]"
            case "\\", ".", "+", "*", "?", "(", ")", "|", "[", "]", "{", "}", "^", "$", "#", "&", "-", "~":
                out += "\\\(character)"
            default:
                out.append(character)
            }
            if character.isLetter { out += #"\p{M}*"# }
        }
        return out
    }

    /// Escapes Anki search syntax inside a quoted deck/field name: `\`, `"`, wildcards `*` `_`.
    private static func escapeName(_ name: String, extra: String = "") -> String {
        let special = Set(#"\"*_"# + extra)
        var out = ""
        for character in name {
            if special.contains(character) { out.append("\\") }
            out.append(character)
        }
        return out
    }
}
