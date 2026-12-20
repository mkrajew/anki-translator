import Foundation

/// OpenAI Responses API (`POST /v1/responses`) with Structured Outputs (`text.format`, JSON Schema, `strict`).
/// Docs checked 2026-12-19: developers.openai.com/api/docs/guides/structured-outputs, /guides/reasoning, /models.
public struct OpenAITranslationService: TranslationService {
    /// Cheapest current model for short, focused tasks; supports `reasoning.effort: "none"`.
    public static let defaultModel = "gpt-6-luna"
    /// No reasoning tokens: fast and deterministic enough for translation. Some models reject `none` — pass nil.
    public static let defaultReasoningEffort = "none"
    public static let endpoint = URL(string: "https://api.openai.com/v1/responses")!
    /// Sampling temperature: `nil` keeps the server default (1.0), whose variety the author prefers; 0 would fix
    /// the option order but also repeat every omission (`docs/PROJECT.md` §6.1). Sent only with `effort: none`.
    public static let defaultTemperature: Double? = nil
    /// Safety cap against a runaway answer, sent only with `reasoning.effort: none`: with reasoning the cap
    /// would include the reasoning tokens. A normal answer takes 40–300 tokens.
    public static let maxOutputTokens = 1500

    public var apiKey: String
    public var model: String
    public var reasoningEffort: String?
    /// `nil`: the server default. Sent only with `reasoning.effort: none`.
    public var temperature: Double?
    private let transport: any HTTPTransport

    public init(
        apiKey: String,
        model: String = OpenAITranslationService.defaultModel,
        reasoningEffort: String? = OpenAITranslationService.defaultReasoningEffort,
        temperature: Double? = OpenAITranslationService.defaultTemperature,
        transport: any HTTPTransport = URLSessionTransport()
    ) {
        self.apiKey = apiKey
        self.model = model
        self.reasoningEffort = reasoningEffort
        self.temperature = temperature
        self.transport = transport
    }

    public func translate(_ request: TranslationRequest) async throws -> Translation {
        var last: Translation?
        for try await update in translateStream(request) { last = update }
        // A cancelled caller sees the stream end early: report the cancellation, not a broken answer.
        try Task.checkCancellation()
        guard let last, last.isComplete else { throw TranslationError.malformedResponse }
        return last
    }

    /// Streams the answer (`stream: true`, SSE): every update holds what has fully arrived so far;
    /// the last one is the validated, complete answer. Dropping the stream cancels the request.
    public func translateStream(_ request: TranslationRequest) -> AsyncThrowingStream<Translation, any Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let response = try await transport.stream(try makeRequest(request))
                    guard (200..<300).contains(response.statusCode) else {
                        var body = ""
                        for try await line in response.lines { body += line + "\n" }
                        throw Self.httpError(status: response.statusCode, body: Data(body.utf8))
                    }
                    var decoder = TranslationStreamDecoder()
                    for try await line in response.lines {
                        if let update = try decoder.consume(line: line) { continuation.yield(update) }
                        if decoder.isFinished { break }
                    }
                    try decoder.finish()
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func makeRequest(_ request: TranslationRequest) throws -> HTTPRequest {
        let text = request.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw TranslationError.emptyInput }
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw TranslationError.missingAPIKey }

        // Built in order: the schema's property order is the order the model writes the fields.
        var members: [(String, JSONOut)] = [
            ("model", .string(model)),
            ("input", .array([
                .object([("role", .string("system")), ("content", .string(TranslationPrompt.system(for: request)))]),
                .object([("role", .string("user")), ("content", .string(text))]),
            ])),
            ("text", .object([("format", .object([
                ("type", .string("json_schema")),
                ("name", .string("translation")),
                ("strict", .bool(true)),
                ("schema", TranslationPrompt.responseSchema),
            ]))])),
            ("store", .bool(false)),
            ("stream", .bool(true)),
        ]
        if let reasoningEffort {
            members.append(("reasoning", .object([("effort", .string(reasoningEffort))])))
        }
        if reasoningEffort == OpenAIModels.noReasoning {
            if let temperature { members.append(("temperature", .number(temperature))) }
            members.append(("max_output_tokens", .number(Double(Self.maxOutputTokens))))
        }
        return HTTPRequest(
            method: "POST",
            url: Self.endpoint,
            headers: [
                "Authorization": "Bearer \(key)",
                "Content-Type": "application/json",
                "Accept": "text/event-stream",
            ],
            body: Data(JSONOut.object(members).render().utf8)
        )
    }

    static func httpError(status: Int, body: Data) -> TranslationError {
        let detail = (try? JSONDecoder().decode(ErrorBody.self, from: body))?.error
        switch status {
        case 401: return .invalidAPIKey
        // 429 also means "no credit left" (`insufficient_quota`): waiting does not help there.
        case 429: return detail?.code == "insufficient_quota" ? .quotaExceeded : .rateLimited
        default: return .api(status: status, message: detail?.message)
        }
    }

    private struct ErrorBody: Decodable {
        struct Detail: Decodable {
            var message: String?
            var code: String?
        }

        var error: Detail
    }
}
