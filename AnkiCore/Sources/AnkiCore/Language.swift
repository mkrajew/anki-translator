import Foundation

/// A language for profiles and the base-language setting.
public struct Language: Sendable, Hashable, Identifiable {
    /// ISO 639-1 code (`ru`).
    public var code: String
    /// English name — used in the translation prompt.
    public var englishName: String

    public var id: String { code }

    public init(code: String, englishName: String) {
        self.code = code
        self.englishName = englishName
    }

    /// Name in the user's UI language (`Rosyjski`).
    public func localizedName(in locale: Locale = .current) -> String {
        locale.localizedString(forLanguageCode: code)?.localizedCapitalized ?? englishName
    }

    public static let polish = Language(code: "pl", englishName: "Polish")

    /// The languages offered first (the list before v0.4); their order is kept in `all`.
    public static let popular: [Language] = [
        ("pl", "Polish"), ("en", "English"), ("ru", "Russian"), ("uk", "Ukrainian"), ("de", "German"),
        ("es", "Spanish"), ("fr", "French"), ("it", "Italian"), ("pt", "Portuguese"), ("nl", "Dutch"),
        ("cs", "Czech"), ("sk", "Slovak"), ("sv", "Swedish"), ("no", "Norwegian"), ("da", "Danish"),
        ("fi", "Finnish"), ("hu", "Hungarian"), ("ro", "Romanian"), ("bg", "Bulgarian"), ("hr", "Croatian"),
        ("sr", "Serbian"), ("el", "Greek"), ("tr", "Turkish"), ("ar", "Arabic"), ("he", "Hebrew"),
        ("hi", "Hindi"), ("ja", "Japanese"), ("ko", "Korean"), ("zh", "Chinese"), ("vi", "Vietnamese"),
        ("th", "Thai"), ("id", "Indonesian"), ("la", "Latin"),
    ].map { Language(code: $0.0, englishName: $0.1) }

    /// Every ISO 639-1 language (`Locale`): `popular` first, then the rest by English name.
    /// `nb` and `nn` are left out: `no` stands for Norwegian.
    public static let all: [Language] = {
        let english = Locale(identifier: "en")
        let known = Set(popular.map(\.code))
        var names = Set(popular.map(\.englishName))
        let rest = Locale.LanguageCode.isoLanguageCodes
            .map(\.identifier)
            .filter { $0.count == 2 && !known.contains($0) && $0 != "nb" && $0 != "nn" }
            .compactMap { code in english.localizedString(forLanguageCode: code).map { Language(code: code, englishName: $0) } }
            // Deprecated aliases (iw, in, ji…) have the same name as the current code.
            .filter { names.insert($0.englishName).inserted }
            .sorted { $0.englishName.localizedStandardCompare($1.englishName) == .orderedAscending }
        return popular + rest
    }()

    /// Language for a code; an unknown code gets its `Locale` name, or the code itself.
    public static func with(code: String) -> Language {
        if let language = all.first(where: { $0.code == code }) { return language }
        let name = Locale(identifier: "en").localizedString(forLanguageCode: code) ?? code
        return Language(code: code, englishName: name)
    }

    /// The base language of a new installation: the first of the iPhone's languages that the app knows,
    /// otherwise English.
    public static func phoneDefault(preferredLanguages: [String]) -> Language {
        for identifier in preferredLanguages {
            guard var code = Locale.Language(identifier: identifier).languageCode?.identifier else { continue }
            if code == "nb" || code == "nn" { code = "no" }
            if let language = all.first(where: { $0.code == code }) { return language }
        }
        return with(code: "en")
    }

    /// The foreign language preselected before the user chooses one: English, or French when English is the base.
    public static func defaultForeign(base: Language) -> Language {
        with(code: base.code == "en" ? "fr" : "en")
    }

    /// Languages for a picker: `recent` codes first (most recent first), then the rest by name in `locale`;
    /// `excluding` leaves out one code (e.g. the base language). `query` filters by the localized or English name.
    public static func picker(
        recent: [String] = [],
        excluding excluded: String? = nil,
        query: String = "",
        locale: Locale = .current
    ) -> (recent: [Language], others: [Language]) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        func matches(_ language: Language) -> Bool {
            guard language.code != excluded else { return false }
            guard !trimmed.isEmpty else { return true }
            return language.localizedName(in: locale).localizedStandardContains(trimmed)
                || language.englishName.localizedStandardContains(trimmed)
                || language.code.caseInsensitiveCompare(trimmed) == .orderedSame
        }
        var seen = Set<String>()
        let recents = recent.filter { seen.insert($0).inserted }.map(with(code:)).filter(matches)
        let recentCodes = Set(recents.map(\.code))
        let others = all.filter { !recentCodes.contains($0.code) && matches($0) }
            .sorted { $0.localizedName(in: locale).localizedStandardCompare($1.localizedName(in: locale)) == .orderedAscending }
        return (recents, others)
    }

    /// `recent` with `code` moved to the front, at most `limit` long.
    public static func recording(_ code: String, in recent: [String], limit: Int = 5) -> [String] {
        Array(([code] + recent.filter { $0 != code }).prefix(limit))
    }
}

/// The language of the app's own texts (buttons, messages, language names). It follows the base language:
/// Polish for Polish, English for any other.
public enum InterfaceLanguage: String, Sendable, CaseIterable {
    case polish = "pl"
    case english = "en"

    public init(base: Language) {
        self = base.code == Language.polish.code ? .polish : .english
    }

    public var locale: Locale { Locale(identifier: rawValue) }
}
