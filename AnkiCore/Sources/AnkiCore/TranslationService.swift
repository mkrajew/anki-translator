import Foundation

public struct TranslationRequest: Sendable, Equatable {
    public var text: String
    /// Language names in English, e.g. "Russian", "Polish".
    public var sourceLanguage: String
    public var targetLanguage: String
    /// The user's base language; a foreign input may be typed phonetically in its alphabet.
    public var baseLanguage: String

    public init(text: String, sourceLanguage: String, targetLanguage: String, baseLanguage: String) {
        self.text = text
        self.sourceLanguage = sourceLanguage
        self.targetLanguage = targetLanguage
        self.baseLanguage = baseLanguage
    }
}

public struct Translation: Sendable, Equatable, Codable {
    /// The input in correct source spelling (phonetic spelling converted, typos fixed).
    public var sourceNormalized: String
    public var translation: String
    /// At most 3, only for real ambiguity.
    public var alternatives: [String]

    public init(sourceNormalized: String, translation: String, alternatives: [String] = []) {
        self.sourceNormalized = sourceNormalized
        self.translation = translation
        self.alternatives = alternatives
    }

    enum CodingKeys: String, CodingKey {
        case sourceNormalized = "source_normalized"
        case translation
        case alternatives
    }
}

public enum TranslationError: Error, Equatable, Sendable {
    case emptyInput
    case missingAPIKey
    case invalidAPIKey
    case rateLimited
    case refused(String)
    case incomplete(String?)
    case api(status: Int, message: String?)
    case malformedResponse
}

/// Behind a protocol so a proxy or another provider can replace OpenAI (`docs/PROJECT.md` §5.1).
public protocol TranslationService: Sendable {
    func translate(_ request: TranslationRequest) async throws -> Translation
}

/// System prompt (`docs/PROJECT.md` §6): explicit direction, phonetic-spelling rule, translation only.
public enum TranslationPrompt {
    public static let maxAlternatives = 3

    public static func system(for request: TranslationRequest) -> String {
        let source = request.sourceLanguage
        let target = request.targetLanguage
        var lines = [
            "You are a translation engine for language-learning flashcards.",
            "Translate the user's text from \(source) to \(target).",
        ]
        if source.caseInsensitiveCompare(request.baseLanguage) != .orderedSame {
            lines.append(
                "The input may be written phonetically in the \(request.baseLanguage) alphabet instead of the "
                    + "\(source) script (for example Russian \"привет\" typed in Polish letters as \"priwiet\"). "
                    + "If so, reconstruct the correct \(source) spelling first."
            )
        }
        lines += [
            "Rules:",
            "- Output only the translation: no explanations, comments, transliterations or stress marks.",
            "- Keep the register: slang stays slang, colloquial stays colloquial, formal stays formal.",
            "- Keep the form: a word stays a word, a phrase stays a phrase, a sentence stays a sentence.",
            "- source_normalized: the input in correct \(source) spelling (typos fixed, phonetic spelling converted); do not change its meaning or form.",
            "- translation: the single best translation into \(target).",
            "- alternatives: up to \(maxAlternatives) other common translations only if the input is genuinely ambiguous, otherwise an empty list; never repeat the main translation.",
        ]
        return lines.joined(separator: "\n")
    }

    /// JSON Schema for Structured Outputs (`strict`: all properties required, no extra properties).
    static var responseSchema: [String: Any] { [
        "type": "object",
        "properties": [
            "source_normalized": ["type": "string"],
            "translation": ["type": "string"],
            "alternatives": ["type": "array", "items": ["type": "string"]],
        ],
        "required": ["source_normalized", "translation", "alternatives"],
        "additionalProperties": false,
    ] }
}
