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

    /// The prompt is phrased by role (base-language side, foreign side): the rules that differ by direction are
    /// picked here, so each request carries only its own (short prompt for `reasoning: none`).
    public static func system(for request: TranslationRequest) -> String {
        let source = request.sourceLanguage
        let target = request.targetLanguage
        let base = request.baseLanguage
        let baseInput = source.caseInsensitiveCompare(base) == .orderedSame
        // Examples are always in the foreign (non-base) language.
        let foreign = baseInput ? target : source
        var lines = [
            "You are a tutor for a \(base)-speaking learner. The user asks how to say a word, phrase or sentence in \(target); the input is \(source). "
                + "Answer like a good tutor in a chat: the ways to say it, each with a short \(base) explanation, then examples.",
        ]
        if !baseInput {
            lines.append("The input may be typed phonetically in \(base) letters (\"priwiet\" for \"привет\"): read it as \(source).")
        }
        lines += [
            "Input types:",
            "- Words that name a sense (\"kasa w sensie pieniądze\", \"zamek w bluzie\"): only that sense; the context words stay out of source_normalized and translation.",
            "- Sentence: translation is the translated sentence; meaning \"\", alternatives [], examples [].",
            "- List or pair (\"a / b\"): keep it with its separator, translate each element; alternatives [], examples [].",
            "Options (translation first, then alternatives):",
            "1. Several senses, none named: every common sense, the most likely first" + (baseInput ? " (\"kasa\": the shop cash desk, then money)" : "") + ".",
            "2. Within each sense: the neutral word, then the colloquial and slang words people really use today, then formal ones. Colloquial or slang input starts with its colloquial match"
                + (baseInput ? " (\"hajs\": бабки first)." : " (\"бабки\": \"kasa, forsa\" first)."),
            "3. Every option translates the input itself, as the same part of speech: no paraphrases, longer forms of the same word, related words or false friends (those go to notes).",
            "Fields:",
            "- source_normalized: " + sourceRule(source: source, baseInput: baseInput),
            "- translation: the first option: " + translationRule(target: target, baseInput: baseInput),
            "- meaning: a few \(base) words: equivalents, the sense, the register if not neutral (\"potocznie: kasa, forsa\").",
            "- alternatives: up to \(maxAlternatives) further options {text in \(target), meaning as above, source: " + alternativeSourceRule(baseInput: baseInput) + "}.",
            "- examples: usually 2–4 {text: a short \(foreign) sentence, translation: its \(base) translation}, using different options.",
            "- notes: at most \(maxNotes), only if really useful (a false friend, grammar, usage); label: a short \(base) heading, text: 1–2 \(base) sentences. Usually [].",
            "All explanations in \(base); other languages only for the terms discussed. No stress marks, pronunciation or transcription.",
        ]
        return lines.joined(separator: "\n")
    }

    /// The card text of a base-language term may be ambiguous ("kasa"), so it carries a short sense gloss;
    /// the foreign term is searched for duplicates, so it stays clean.
    private static func sourceRule(source: String, baseInput: Bool) -> String {
        if baseInput {
            return "the \(source) term, spelling fixed, without context words. If it has several senses or near-synonyms, add a comma and a 1–3 word \(source) gloss "
                + "(the closest \(source) equivalent or the sense) of this option (\"zamek, w ubraniu\", \"kasa, w sklepie\"); no parentheses, no gloss for a sentence or list."
        }
        return "the \(source) term in \(source) script, spelling fixed, without context words or gloss."
    }

    /// Base side of the card: a few equivalents are fine (not searched); foreign side: one term.
    private static func translationRule(target: String, baseInput: Bool) -> String {
        baseInput
            ? "one \(target) word or phrase, not a list of synonyms."
            : "1–3 close \(target) equivalents separated by commas (\"świetnie, fajnie, super\"); later options must not repeat them."
    }

    /// For base-language input each option carries its own card text with its own gloss.
    private static func alternativeSourceRule(baseInput: Bool) -> String {
        baseInput ? "the term with this option's own gloss (\"kasa, forsa\" for бабки), different for each option" : "\"\""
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
