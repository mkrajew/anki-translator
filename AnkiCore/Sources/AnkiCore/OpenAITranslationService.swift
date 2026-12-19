import Foundation

/// OpenAI Responses API (`POST /v1/responses`) with Structured Outputs (`text.format`, JSON Schema, `strict`).
/// Docs checked 2026-12-19: developers.openai.com/api/docs/guides/structured-outputs, /guides/reasoning, /models.
public struct OpenAITranslationService: TranslationService {
    /// Cheapest current model for short, focused tasks; supports `reasoning.effort: "none"`.
    public static let defaultModel = "gpt-6-luna"
    /// No reasoning tokens: fast and deterministic enough for translation. Some models reject `none` — pass nil.
    public static let defaultReasoningEffort = "none"
    public static let endpoint = URL(string: "https://api.openai.com/v1/responses")!

    public var apiKey: String
    public var model: String
    public var reasoningEffort: String?
    private let transport: any HTTPTransport

    public init(
        apiKey: String,
        model: String = OpenAITranslationService.defaultModel,
        reasoningEffort: String? = OpenAITranslationService.defaultReasoningEffort,
        transport: any HTTPTransport = URLSessionTransport()
    ) {
        self.apiKey = apiKey
        self.model = model
        self.reasoningEffort = reasoningEffort
        self.transport = transport
    }

    public func translate(_ request: TranslationRequest) async throws -> Translation {
        let response = try await transport.send(try makeRequest(request))
        return try Self.parse(response)
    }

    func makeRequest(_ request: TranslationRequest) throws -> HTTPRequest {
        let text = request.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw TranslationError.emptyInput }
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw TranslationError.missingAPIKey }

        var body: [String: Any] = [
            "model": model,
            "input": [
                ["role": "system", "content": TranslationPrompt.system(for: request)],
                ["role": "user", "content": text],
            ],
            "text": [
                "format": [
                    "type": "json_schema",
                    "name": "translation",
                    "strict": true,
                    "schema": TranslationPrompt.responseSchema,
                ],
            ],
            "store": false,
        ]
        if let reasoningEffort {
            body["reasoning"] = ["effort": reasoningEffort]
        }
        return HTTPRequest(
            method: "POST",
            url: Self.endpoint,
            headers: [
                "Authorization": "Bearer \(key)",
                "Content-Type": "application/json",
            ],
            body: try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])
        )
    }

    static func parse(_ response: HTTPResponse) throws -> Translation {
        guard (200..<300).contains(response.statusCode) else {
            let message = (try? JSONDecoder().decode(ErrorBody.self, from: response.body))?.error.message
            switch response.statusCode {
            case 401: throw TranslationError.invalidAPIKey
            case 429: throw TranslationError.rateLimited
            default: throw TranslationError.api(status: response.statusCode, message: message)
            }
        }
        guard let body = try? JSONDecoder().decode(ResponseBody.self, from: response.body) else {
            throw TranslationError.malformedResponse
        }
        let parts = (body.output ?? []).filter { $0.type == "message" }.flatMap { $0.content ?? [] }
        if let refusal = parts.first(where: { $0.type == "refusal" }) {
            throw TranslationError.refused(refusal.refusal ?? "")
        }
        if body.status == "incomplete" {
            throw TranslationError.incomplete(body.incompleteDetails?.reason)
        }
        let text = parts.filter { $0.type == "output_text" }.compactMap(\.text).joined()
        guard let json = text.data(using: .utf8),
              let raw = try? JSONDecoder().decode(Translation.self, from: json) else {
            throw TranslationError.malformedResponse
        }
        return clean(raw)
    }

    /// Trims values, drops empty/duplicate alternatives, caps them at `TranslationPrompt.maxAlternatives`.
    static func clean(_ raw: Translation) -> Translation {
        let translation = raw.translation.trimmingCharacters(in: .whitespacesAndNewlines)
        var seen: Set<String> = [translation.lowercased()]
        var alternatives: [String] = []
        for alternative in raw.alternatives {
            let value = alternative.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty, seen.insert(value.lowercased()).inserted else { continue }
            alternatives.append(value)
        }
        return Translation(
            sourceNormalized: raw.sourceNormalized.trimmingCharacters(in: .whitespacesAndNewlines),
            translation: translation,
            alternatives: Array(alternatives.prefix(TranslationPrompt.maxAlternatives))
        )
    }

    private struct ResponseBody: Decodable {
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

        var status: String?
        var output: [Item]?
        var incompleteDetails: IncompleteDetails?

        enum CodingKeys: String, CodingKey {
            case status, output
            case incompleteDetails = "incomplete_details"
        }
    }

    private struct ErrorBody: Decodable {
        struct Detail: Decodable {
            var message: String?
        }

        var error: Detail
    }
}
