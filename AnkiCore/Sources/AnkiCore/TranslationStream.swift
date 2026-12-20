import Foundation

extension Translation {
    /// Everything that has fully arrived in a (possibly unfinished) JSON answer; `isComplete` stays `false`.
    init(partialJSON text: String) {
        guard let root = PartialJSON.parse(text) else {
            self.init()
            return
        }
        self.init(
            sourceNormalized: root["source_normalized"]?.string ?? "",
            translation: root["translation"]?.string ?? "",
            meaning: root["meaning"]?.string ?? "",
            // `source` is the last member: an option shows once it is there, so its card text is never missing.
            alternatives: (root["alternatives"]?.items ?? []).compactMap { item in
                guard let text = item["text"]?.string, let meaning = item["meaning"]?.string,
                      let source = item["source"]?.string else { return nil }
                return Alternative(text: text, source: source, meaning: meaning)
            },
            examples: (root["examples"]?.items ?? []).compactMap { item in
                guard let text = item["text"]?.string, let translation = item["translation"]?.string else { return nil }
                return Example(text: text, translation: translation)
            },
            notes: (root["notes"]?.items ?? []).compactMap { item in
                guard let label = item["label"]?.string, let text = item["text"]?.string else { return nil }
                return TranslationNote(label: label, text: text)
            }
        )
        self = cleaned()
    }

    /// Trims values, strips stress marks, drops empty items and repeats of the translation, caps the lists
    /// (`TranslationPrompt.maxAlternatives`, `maxExamples`, `maxNotes`).
    func cleaned() -> Translation {
        /// Stress marks (combining acute) are not wanted anywhere. Composed first, so "ś", "ć" or "ó" typed as
        /// letter + combining mark are not stripped to plain letters.
        func clean(_ value: String) -> String {
            let composed = value.precomposedStringWithCanonicalMapping
            return String(String.UnicodeScalarView(composed.unicodeScalars.filter { $0.value != 0x0301 }))
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let translation = clean(translation)
        // A base-language translation may list equivalents ("świetnie, fajnie, super"): none of them is repeated.
        var seen = Set([translation.lowercased()] + translation.lowercased().split(separator: ",").map {
            $0.trimmingCharacters(in: .whitespaces)
        })
        var alternatives: [Alternative] = []
        for alternative in self.alternatives {
            let text = clean(alternative.text)
            // Also drops a part of the listed equivalents ("fajnie, super").
            let parts = text.lowercased().split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            guard !text.isEmpty, !parts.allSatisfy(seen.contains), seen.insert(text.lowercased()).inserted else { continue }
            alternatives.append(Alternative(text: text, source: clean(alternative.source), meaning: clean(alternative.meaning)))
        }
        let examples = self.examples.compactMap { example -> Example? in
            let text = clean(example.text)
            return text.isEmpty ? nil : Example(text: text, translation: clean(example.translation))
        }
        let notes = self.notes.compactMap { note -> TranslationNote? in
            let text = clean(note.text)
            return text.isEmpty ? nil : TranslationNote(label: clean(note.label), text: text)
        }
        return Translation(
            sourceNormalized: clean(sourceNormalized),
            translation: translation,
            meaning: clean(meaning),
            alternatives: Array(alternatives.prefix(TranslationPrompt.maxAlternatives)),
            examples: Array(examples.prefix(TranslationPrompt.maxExamples)),
            notes: Array(notes.prefix(TranslationPrompt.maxNotes)),
            isComplete: isComplete
        )
    }
}

/// Turns the lines of a Responses API event stream (SSE) into growing `Translation`s.
/// Pure state machine: no I/O, so tests feed it recorded lines.
///
/// Only `data:` lines are read (each carries a JSON event with its own `type`); blank lines and
/// `event:` lines are ignored, so it works whether or not the line source keeps empty lines.
struct TranslationStreamDecoder {
    private var text = ""
    private var refusal = ""
    private var last = Translation()
    private(set) var isFinished = false

    /// Feeds one line; returns the new state when the visible result changed.
    /// Throws the `TranslationError` for refusal, `incomplete`, `failed` and `error` events.
    mutating func consume(line: String) throws -> Translation? {
        guard !isFinished, line.hasPrefix("data:") else { return nil }
        var payload = line.dropFirst(5)
        if payload.first == " " { payload = payload.dropFirst() }
        guard payload != "[DONE]" else { return nil }
        let data = Data(payload.utf8)
        guard let event = try? JSONDecoder().decode(Event.self, from: data) else {
            // An event whose details changed shape: the terminal ones still end the stream.
            return try consumeUndecodable(type: (try? JSONDecoder().decode(EventType.self, from: data))?.type, payload: payload)
        }
        switch event.type {
        case "response.output_text.delta":
            text += event.delta ?? ""
            return publish(Translation(partialJSON: text))
        case "response.refusal.delta":
            refusal += event.delta ?? ""
        case "response.refusal.done":
            isFinished = true
            throw TranslationError.refused(event.refusal ?? refusal)
        case "response.completed":
            isFinished = true
            return publish(try finalAnswer(event.response))
        case "response.incomplete":
            isFinished = true
            throw TranslationError.incomplete(event.response?.incompleteDetails?.reason)
        case "response.failed":
            isFinished = true
            throw Self.error(code: event.response?.error?.code, message: event.response?.error?.message)
        case "error":
            isFinished = true
            throw Self.error(code: event.code ?? event.error?.code, message: event.message ?? event.error?.message)
        default:
            break
        }
        return nil
    }

    /// Fallback for an event that does not decode: `response.completed` uses the deltas received so far.
    private mutating func consumeUndecodable(type: String?, payload: Substring) throws -> Translation? {
        switch type {
        case "response.completed":
            isFinished = true
            return publish(try finalAnswer(nil))
        case "response.incomplete":
            isFinished = true
            throw TranslationError.incomplete(nil)
        case "response.failed", "error":
            isFinished = true
            // The known codes still get their own message.
            let code = ["insufficient_quota", "rate_limit_exceeded", "invalid_api_key"].first { payload.contains("\"\($0)\"") }
            throw Self.error(code: code, message: nil)
        default:
            return nil
        }
    }

    /// The stream ended: without a terminal event the answer is truncated.
    func finish() throws {
        if !isFinished { throw TranslationError.malformedResponse }
    }

    private mutating func publish(_ next: Translation) -> Translation? {
        guard next != last else { return nil }
        last = next
        return next
    }

    private func finalAnswer(_ response: Event.Response?) throws -> Translation {
        let parts = (response?.output ?? []).filter { $0.type == "message" }.flatMap { $0.content ?? [] }
        if let part = parts.first(where: { $0.type == "refusal" }) {
            throw TranslationError.refused(part.refusal ?? refusal)
        }
        if response?.status == "incomplete" {
            throw TranslationError.incomplete(response?.incompleteDetails?.reason)
        }
        let fromResponse = parts.filter { $0.type == "output_text" }.compactMap(\.text).joined()
        let json = fromResponse.isEmpty ? text : fromResponse
        guard var answer = try? JSONDecoder().decode(Translation.self, from: Data(json.utf8)) else {
            throw TranslationError.malformedResponse
        }
        answer = answer.cleaned()
        guard answer.cardFieldsReady else { throw TranslationError.malformedResponse }
        answer.isComplete = true
        return answer
    }

    private static func error(code: String?, message: String?) -> TranslationError {
        switch code {
        case "rate_limit_exceeded": .rateLimited
        case "insufficient_quota": .quotaExceeded
        case "invalid_api_key": .invalidAPIKey
        default: .api(status: 500, message: message)
        }
    }

    private struct Event: Decodable {
        struct Response: Decodable {
            struct Item: Decodable {
                var type: String
                var content: [Part]?
            }

            struct Part: Decodable {
                var type: String
                var text: String?
                var refusal: String?
            }

            struct IncompleteDetails: Decodable {
                var reason: String?
            }

            struct Failure: Decodable {
                var code: String?
                var message: String?
            }

            var status: String?
            var output: [Item]?
            var incompleteDetails: IncompleteDetails?
            var error: Failure?

            enum CodingKeys: String, CodingKey {
                case status, output, error
                case incompleteDetails = "incomplete_details"
            }
        }

        var type: String
        var delta: String?
        var refusal: String?
        var response: Response?
        /// `error` event: flat, or nested in `error`.
        var code: String?
        var message: String?
        var error: Response.Failure?
    }

    private struct EventType: Decodable {
        var type: String
    }
}
