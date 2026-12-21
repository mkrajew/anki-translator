import AnkiCore
import Foundation
import SwiftData

/// Profile = foreign language + deck + note type + field mapping (`docs/PROJECT.md` F2).
/// A value type for view models; `ProfileRecord` is its SwiftData storage.
struct LanguageProfile: Identifiable, Hashable, Sendable {
    var id: UUID
    var languageCode: String
    var deckID: Int64
    var deckName: String
    var notetypeID: Int64
    var notetypeName: String
    var mapping: FieldMapping

    var language: Language { .with(code: languageCode) }
}

@Model
final class ProfileRecord {
    @Attribute(.unique) var id: UUID
    var languageCode: String
    var deckID: Int64
    var deckName: String
    var notetypeID: Int64
    var notetypeName: String
    var fieldNames: [String]
    var foreignField: String?
    var translationField: String?
    var createdAt: Date

    init(_ profile: LanguageProfile, createdAt: Date = .now) {
        id = profile.id
        languageCode = profile.languageCode
        deckID = profile.deckID
        deckName = profile.deckName
        notetypeID = profile.notetypeID
        notetypeName = profile.notetypeName
        fieldNames = profile.mapping.fieldNames
        foreignField = profile.mapping.foreignField
        translationField = profile.mapping.translationField
        self.createdAt = createdAt
    }

    var profile: LanguageProfile {
        LanguageProfile(
            id: id,
            languageCode: languageCode,
            deckID: deckID,
            deckName: deckName,
            notetypeID: notetypeID,
            notetypeName: notetypeName,
            mapping: FieldMapping(fieldNames: fieldNames, foreignField: foreignField, translationField: translationField)
        )
    }

    func update(from profile: LanguageProfile) {
        languageCode = profile.languageCode
        deckID = profile.deckID
        deckName = profile.deckName
        notetypeID = profile.notetypeID
        notetypeName = profile.notetypeName
        fieldNames = profile.mapping.fieldNames
        foreignField = profile.mapping.foreignField
        translationField = profile.mapping.translationField
    }
}

extension LanguageProfile {
    /// The profile for the language: the selected one when it belongs to the language, else the first for the
    /// language (profiles in creation order); `nil` without any.
    static func choose(for languageCode: String, from profiles: [LanguageProfile], selectedID: String) -> LanguageProfile? {
        let forLanguage = profiles.filter { $0.languageCode == languageCode }
        return forLanguage.first { $0.id.uuidString == selectedID } ?? forLanguage.first
    }
}
