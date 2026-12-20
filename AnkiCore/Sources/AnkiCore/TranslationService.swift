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

/// Another way to say it: the word, the card's source text for this option and a short gloss
/// (base-language equivalents, sense, register).
public struct Alternative: Sendable, Equatable, Codable {
    public var text: String
    /// What `Translation.sourceNormalized` becomes when this option is chosen: the base-language term with the
    /// gloss of this option's sense ("kasa, pieniądze"). Empty: keep the current one (foreign-language input).
    public var source: String
    public var meaning: String

    public init(text: String, source: String = "", meaning: String = "") {
        self.text = text
        self.source = source
        self.meaning = meaning
    }

    /// `source` was added in v0.3.2: older recorded answers lack it.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        text = try container.decode(String.self, forKey: .text)
        source = try container.decodeIfPresent(String.self, forKey: .source) ?? ""
        meaning = try container.decode(String.self, forKey: .meaning)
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

/// Model answer (contract v2, chat-style refinement, `docs/PROJECT.md` §6.1). Only `sourceNormalized` and `translation` go on the card.
///
/// While streaming, the same type carries partial answers: a field that has not arrived (or is not closed yet)
/// is `""` / `[]`, and `isComplete` is `false`. Lists hold only fully received items.
public struct Translation: Sendable, Equatable, Codable {
    /// The term in correct source spelling, without context (phonetic spelling converted, typos fixed).
    public var sourceNormalized: String
    public var translation: String
    /// Short gloss in the base language (equivalents, sense, register); empty for a sentence.
    public var meaning: String
    /// The other ways to say it, in order (other senses first, then registers); at most `TranslationPrompt.maxAlternatives`.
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

    /// All the ways to say it in the model's order: `translation` first (with `sourceNormalized` as its card
    /// source text), then the alternatives. The screen lists them in this order and only moves the selection.
    public var options: [Alternative] {
        [Alternative(text: translation, source: sourceNormalized, meaning: meaning)] + alternatives
    }

    /// Both card fields have arrived: the duplicate check and the note preview can start.
    public var cardFieldsReady: Bool { !sourceNormalized.isEmpty && !translation.isEmpty }
}

public enum TranslationError: Error, Equatable, Sendable {
    case emptyInput
    case missingAPIKey
    case invalidAPIKey
    case rateLimited
    /// No credit left on the OpenAI account (HTTP 429 `insufficient_quota`).
    case quotaExceeded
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
    public static let maxAlternatives = 6
    /// Safety cap only: the prompt does not fix the number, the model decides.
    public static let maxExamples = 6
    public static let maxNotes = 5

    public static func system(for request: TranslationRequest) -> String {
        let source = request.sourceLanguage
        let target = request.targetLanguage
        let base = request.baseLanguage
        // Examples are always in the foreign (non-base) language.
        let foreign = source.caseInsensitiveCompare(base) == .orderedSame ? target : source
        var lines = [
            "You are a tutor for a \(base)-speaking learner. The user asks how to say a word, phrase or sentence in \(target); the input is \(source).",
            "Answer the way a good tutor would in a chat: list the ways to say it, each with a plain \(base) explanation, then examples.",
        ]
        if source.caseInsensitiveCompare(base) != .orderedSame {
            lines.append(
                "The input may be written phonetically in \(base) letters instead of the \(source) script "
                    + "(e.g. Polish → Russian: \"привет\" typed as \"priwiet\"). If so, reconstruct the correct \(source) spelling first."
            )
        }
        lines += [
            "Options, in this order:",
            "1. Input with several senses and no sense named: start with the most likely sense, then the other senses, each sense with its own words "
                + "(e.g. Polish → Russian, \"kasa\": the cash desk in a shop first, then money). Input that names a sense (\"kasa w sensie pieniądze\", \"zamek w bluzie\"): only that sense; leave the context words out of source_normalized and translation.",
            "2. Within a sense: if the input word is colloquial or slang, the first option is the matching colloquial or slang word, never the neutral one (e.g. Polish → Russian, \"hajs\": first бабки); "
                + "then the neutral word and the other registers (neutral, colloquial, slang, formal). List every common colloquial or slang word people really use, not just one of them.",
            "3. Only real translations of the input, no false friends (mention those in notes).",
            "JSON fields, in this order:",
            "- source_normalized: " + sourceRule(source: source, base: base),
            "- translation: the first option. " + translationRule(source: source, target: target, base: base),
            "- meaning: the \(base) explanation of translation in a few words: \(base) equivalents, the sense, and the register if not neutral (e.g. for Polish: \"kasa sklepowa, fiskalna\", \"potocznie: kasa, hajs\"). \"\" for a full sentence.",
            "- alternatives: up to \(maxAlternatives) further options in the order above, each {text in \(target), source: " + alternativeSourceRule(source: source, base: base) + ", meaning as above}. Never repeat translation. [] for a simple word with no real alternatives and for a sentence.",
            "- examples: for a single word or phrase, as many short example sentences as are useful (usually 2–4; text in \(foreign), translation in \(base)) that use different options from the list. [] for a list or pair of terms and for a sentence.",
            "- notes: remarks (at most \(maxNotes)), only when really useful for this input (a false friend, grammar, a curiosity); label: short heading in \(base), text: 1–2 sentences in \(base). Usually [].",
            "Rules:",
            "- A list or pair of terms with a separator (\"a / b\"): keep it literally, translate each element, keep the same separator.",
            "- Keep the form: a word stays a word, a phrase a phrase, a sentence a sentence.",
            "- Every explanation is in \(base) only; words of other languages appear only as the terms being discussed. No stress marks.",
        ]
        return lines.joined(separator: "\n")
    }

    /// The card text of an option: for base-language input each option carries its own sense gloss.
    private static func alternativeSourceRule(source: String, base: String) -> String {
        if source.caseInsensitiveCompare(base) == .orderedSame {
            return "what source_normalized would be if this option were the translation: always the term itself followed by a comma and a 1–3 word gloss (no parentheses) that pins down this exact option: its closest \(source) equivalent or sense, as in its meaning (\"kasa, w sklepie\" for the cash desk, \"kasa, forsa\" for бабки, \"kasa, szmal\" for бабло); different for each option"
        }
        return "always \"\""
    }

    /// A base-language term may be ambiguous on the card ("kasa"), so it gets a short sense gloss.
    private static func sourceRule(source: String, base: String) -> String {
        if source.caseInsensitiveCompare(base) == .orderedSame {
            return "the term in correct \(source) spelling (typos fixed), without the context words of the input. "
                + "If the term has several senses or near-synonyms in \(source) (or the input gave a context that picked one), append a 1–3 word gloss after a comma (\"term, gloss\", no parentheses) that pins down what this exact translation means: the closest \(source) equivalent or the sense, e.g. \"zamek, w ubraniu\", \"pilot, urządzenie\", \"ogarnąć, zrozumieć\"; no gloss for a sentence, a list, or a term with one clear translation."
        }
        return "the term in correct \(source) spelling (typos fixed, phonetic spelling converted), without any context words and without glosses."
    }

    /// Foreign → base: the card's base-language side may list close equivalents (it is not searched for duplicates).
    private static func translationRule(source: String, target: String, base: String) -> String {
        if target.caseInsensitiveCompare(base) == .orderedSame, source.caseInsensitiveCompare(base) != .orderedSame {
            return "Give 2–3 close \(target) equivalents separated by commas when the term has near-synonyms (e.g. \"świetnie, fajnie, super\"); exact one-to-one is not required, a single word only if there is really just one."
        }
        return "A single \(target) word or phrase (a sentence or a list: translated as a whole)."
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
            // `source` after `meaning`: the gloss on the card follows the explanation of the option.
            ("alternatives", list(object([("text", string), ("meaning", string), ("source", string)]))),
            ("examples", list(object([("text", string), ("translation", string)]))),
            ("notes", list(object([("label", string), ("text", string)]))),
        ])
    }
}

/// Minimal ordered JSON value: `JSONSerialization` cannot keep key order, and the order of schema
/// properties decides the order the model writes them (card fields first).
enum JSONOut {
    case string(String)
    case number(Double)
    case bool(Bool)
    case array([JSONOut])
    case object([(String, JSONOut)])

    func render() -> String {
        switch self {
        case .string(let value): Self.quote(value)
        case .number(let value): value == value.rounded() && abs(value) < 1e15 ? String(Int64(value)) : String(value)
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
