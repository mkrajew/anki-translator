import Foundation

/// Assignment of the foreign text and its translation to fields of an Anki note type
/// (`docs/PROJECT.md` F2). Other fields stay empty.
public struct FieldMapping: Sendable, Hashable, Codable {
    /// All fields of the note type, in order.
    public var fieldNames: [String]
    public var foreignField: String?
    public var translationField: String?

    public init(fieldNames: [String], foreignField: String? = nil, translationField: String? = nil) {
        self.fieldNames = fieldNames
        self.foreignField = foreignField
        self.translationField = translationField
    }

    /// Both fields chosen, existing and different.
    public var isComplete: Bool {
        guard let foreignField, let translationField, foreignField != translationField else { return false }
        return fieldNames.contains(foreignField) && fieldNames.contains(translationField)
    }

    /// Suggests the assignment from field names (`Front/Back`, `Foreign/Polish`, `Przód/Tył`,
    /// `Word/Translation`, …). No name match → field stays `nil` (the user chooses).
    public static func suggested(for fieldNames: [String]) -> FieldMapping {
        var mapping = FieldMapping(fieldNames: fieldNames)
        mapping.foreignField = fieldNames.first { foreignNames.contains(fold($0)) }
        mapping.translationField = fieldNames.first {
            translationNames.contains(fold($0)) && $0 != mapping.foreignField
        }
        return mapping
    }

    /// Field values in note type order: `foreign` and `translation` in their fields, others empty.
    public func values(foreign: String, translation: String) -> [String] {
        fieldNames.map { name in
            if name == foreignField { return foreign }
            if name == translationField { return translation }
            return ""
        }
    }

    /// Cloze types are unsupported (`docs/PROJECT.md` §9). AnkiWeb does not tell the kind of a type,
    /// so this is a heuristic on the name (the default cloze type is called `Cloze`).
    public static func isCloze(notetypeName: String) -> Bool {
        fold(notetypeName).contains("cloze")
    }

    private static let foreignNames: Set<String> = [
        "foreign", "front", "przod", "word", "slowo", "term", "target",
    ]
    private static let translationNames: Set<String> = [
        "polish", "translation", "back", "tyl", "tlumaczenie", "meaning", "native",
    ]

    /// Lowercase, no diacritics (`Tył` → `tyl`), no spaces or punctuation.
    private static func fold(_ name: String) -> String {
        name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .replacingOccurrences(of: "ł", with: "l")
            .filter { $0.isLetter || $0.isNumber }
    }
}
