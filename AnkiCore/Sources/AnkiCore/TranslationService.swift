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

/// Alternative translation with a short description (in the base language).
public struct Alternative: Sendable, Equatable, Codable {
    public var text: String
    public var meaning: String

    public init(text: String, meaning: String = "") {
        self.text = text
        self.meaning = meaning
    }
}

/// Example sentence: `text` in the foreign language, `translation` in the base language.
public struct Example: Sendable, Equatable, Codable {
    public var text: String
    public var translation: String

    public init(text: String, translation: String = "") {
        self.text = text
        self.translation = translation
    }
}

/// Free-form remark chosen by the model: a short heading (`label`) and 1–2 sentences.
public struct TranslationNote: Sendable, Equatable, Codable {
    public var label: String
    public var text: String

    public init(label: String, text: String) {
        self.label = label
        self.text = text
    }
}

/// Model answer (contract v2, `docs/PROJECT.md` §6.1). Only `sourceNormalized` and `translation` go on the card.
///
/// While streaming, the same type carries partial answers: a field that has not arrived (or is not closed yet)
/// is `""` / `[]`, and `isComplete` is `false`. Lists hold only fully received items.
public struct Translation: Sendable, Equatable, Codable {
    /// The term in correct source spelling, without context (phonetic spelling converted, typos fixed).
    public var sourceNormalized: String
    public var translation: String
    /// Short meaning in the base language; empty for a sentence.
    public var meaning: String
    /// At most `TranslationPrompt.maxAlternatives`, only for real ambiguity.
    public var alternatives: [Alternative]
    public var examples: [Example]
    public var notes: [TranslationNote]
    /// `true` for the final (validated) answer. Not part of the JSON.
    public var isComplete = false

    public init(
        sourceNormalized: String = "",
        translation: String = "",
        meaning: String = "",
        alternatives: [Alternative] = [],
        examples: [Example] = [],
        notes: [TranslationNote] = [],
        isComplete: Bool = false
    ) {
        self.sourceNormalized = sourceNormalized
        self.translation = translation
        self.meaning = meaning
        self.alternatives = alternatives
        self.examples = examples
        self.notes = notes
        self.isComplete = isComplete
    }

    enum CodingKeys: String, CodingKey {
        case sourceNormalized = "source_normalized"
        case translation, meaning, alternatives, examples, notes
    }

    /// Both card fields have arrived: the duplicate check and the note preview can start.
    public var cardFieldsReady: Bool { !sourceNormalized.isEmpty && !translation.isEmpty }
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
    /// The complete, validated answer.
    func translate(_ request: TranslationRequest) async throws -> Translation
    /// Growing partial answers; the last one has `isComplete == true`. Errors end the stream.
    /// The default yields the result of `translate` once.
    func translateStream(_ request: TranslationRequest) -> AsyncThrowingStream<Translation, any Error>
}

extension TranslationService {
    public func translateStream(_ request: TranslationRequest) -> AsyncThrowingStream<Translation, any Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    var result = try await translate(request)
                    result.isComplete = true
                    continuation.yield(result)
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

/// System prompt and response schema (`docs/PROJECT.md` §6, §6.1).
public enum TranslationPrompt {
    public static let maxAlternatives = 3
    public static let maxExamples = 2
    public static let maxNotes = 3

    public static func system(for request: TranslationRequest) -> String {
        let source = request.sourceLanguage
        let target = request.targetLanguage
        let base = request.baseLanguage
        // Examples are always in the foreign (non-base) language.
        let foreign = source.caseInsensitiveCompare(base) == .orderedSame ? target : source
        var lines = [
            "You are a translation engine for language-learning flashcards. The learner's base language is \(base).",
            "Translate the user's text from \(source) to \(target).",
        ]
        if source.caseInsensitiveCompare(base) != .orderedSame {
            lines.append(
                "The input may be written phonetically in the \(base) alphabet instead of the "
                    + "\(source) script (for example Russian \"привет\" typed in Polish letters as \"priwiet\"). "
                    + "If so, reconstruct the correct \(source) spelling first."
            )
        }
        lines += [
            "Fill the JSON fields in this order:",
            "- source_normalized: the term in correct \(source) spelling (typos fixed, phonetic spelling converted), without any context words.",
            "- translation: " + translationRule(source: source, target: target, base: base),
            "- meaning: a short dictionary-style gloss in \(base), max 15 words, using plain \(base) equivalents or a brief paraphrase of the sense. "
                + "Do not describe the word itself (not \"a colloquial word that…\"). \"\" for a full sentence.",
            "- alternatives: up to \(maxAlternatives) other common \(target) translations of the term (a broader or neighbouring word counts), only when they are genuinely different and useful; never repeating translation. text in \(target); meaning in \(base): how it differs from translation (register, nuance, when to use it). [] when there are none and for a sentence.",
            "- examples: for a single word or phrase give 1–\(maxExamples) short example sentences (text in \(foreign), translation in \(base)). [] only for a list or pair of terms and for a sentence.",
            "- notes: up to \(maxNotes) free-form remarks. You decide what is most interesting or useful for a learner of this particular input; "
                + "for example stress, register, a false friend, origin, collocations, aspect, grammar, a curiosity (suggestions, not a fixed list). "
                + "When there are several variants or registers (neutral, colloquial, slang, vulgar), prefer one note comparing them and saying when to use which. "
                + "label: a short heading in \(base) that you choose. text: 1–2 sentences in \(base). Skip anything that adds nothing; [] is a fine answer.",
            "Rules:",
            "- The input may include context that selects the meaning (e.g. \"lock in a jacket\", \"departures, as in an airport\"). Use it to pick the meaning, but leave it out of source_normalized and translation.",
            "- A list or pair of terms with a separator (\"a / b\"): keep it literally, translate each element, keep the same separator.",
            "- Match the register of the input: colloquial or slang input gets the colloquial or slang \(target) equivalent as translation, never the neutral word; put the neutral word in alternatives and explain the difference. "
                + "Keep the form too (a word stays a word, a phrase a phrase, a sentence a sentence).",
            "- Write every explanation (meaning, alternatives' meaning, example translations, note labels and texts) in \(base) only, never in any other language. Words of other languages appear only as the terms being discussed, in quotes.",
            "- No stress marks except inside notes.",
            "- Never pad notes: if nothing is worth saying, notes is [].",
        ]
        return lines.joined(separator: "\n")
    }

    /// Foreign → base: the card's base-language side may list close equivalents (it is not searched for duplicates).
    private static func translationRule(source: String, target: String, base: String) -> String {
        if target.caseInsensitiveCompare(base) == .orderedSame, source.caseInsensitiveCompare(base) != .orderedSame {
            return "the best \(target) rendering of that term. If no single word covers the sense, give up to 3 close equivalents separated by commas (e.g. \"świetnie, fajnie, super\"); an exact one-to-one match is not required."
        }
        return "the single best \(target) translation of that term."
    }

    /// JSON Schema for Structured Outputs (`strict`: all properties required, no extra properties).
    /// Property order is the generation order, so the card fields come first.
    static var responseSchema: JSONOut {
        func object(_ properties: [(String, JSONOut)]) -> JSONOut {
            .object([
                ("type", .string("object")),
                ("properties", .object(properties)),
                ("required", .array(properties.map { .string($0.0) })),
                ("additionalProperties", .bool(false)),
            ])
        }
        let string = JSONOut.object([("type", .string("string"))])
        func list(_ item: JSONOut) -> JSONOut { .object([("type", .string("array")), ("items", item)]) }
        return object([
            ("source_normalized", string),
            ("translation", string),
            ("meaning", string),
            ("alternatives", list(object([("text", string), ("meaning", string)]))),
            ("examples", list(object([("text", string), ("translation", string)]))),
            ("notes", list(object([("label", string), ("text", string)]))),
        ])
    }
}

/// Minimal ordered JSON value: `JSONSerialization` cannot keep key order, and the order of schema
/// properties decides the order the model writes them (card fields first).
enum JSONOut {
    case string(String)
    case bool(Bool)
    case array([JSONOut])
    case object([(String, JSONOut)])

    func render() -> String {
        switch self {
        case .string(let value): Self.quote(value)
        case .bool(let value): value ? "true" : "false"
        case .array(let items): "[" + items.map { $0.render() }.joined(separator: ",") + "]"
        case .object(let members): "{" + members.map { Self.quote($0.0) + ":" + $0.1.render() }.joined(separator: ",") + "}"
        }
    }

    private static func quote(_ value: String) -> String {
        guard let data = try? JSONEncoder().encode(value) else { return "\"\"" }
        return String(decoding: data, as: UTF8.self)
    }
}
