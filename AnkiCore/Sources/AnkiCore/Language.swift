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

    public static let all: [Language] = [
        ("pl", "Polish"), ("en", "English"), ("ru", "Russian"), ("uk", "Ukrainian"), ("de", "German"),
        ("es", "Spanish"), ("fr", "French"), ("it", "Italian"), ("pt", "Portuguese"), ("nl", "Dutch"),
        ("cs", "Czech"), ("sk", "Slovak"), ("sv", "Swedish"), ("no", "Norwegian"), ("da", "Danish"),
        ("fi", "Finnish"), ("hu", "Hungarian"), ("ro", "Romanian"), ("bg", "Bulgarian"), ("hr", "Croatian"),
        ("sr", "Serbian"), ("el", "Greek"), ("tr", "Turkish"), ("ar", "Arabic"), ("he", "Hebrew"),
        ("hi", "Hindi"), ("ja", "Japanese"), ("ko", "Korean"), ("zh", "Chinese"), ("vi", "Vietnamese"),
        ("th", "Thai"), ("id", "Indonesian"), ("la", "Latin"),
    ].map { Language(code: $0.0, englishName: $0.1) }

    /// Language for a code; an unknown code gets the code as its name.
    public static func with(code: String) -> Language {
        all.first { $0.code == code } ?? Language(code: code, englishName: code)
    }
}
