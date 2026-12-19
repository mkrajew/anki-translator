import Foundation
import Testing
@testable import AnkiCore

struct TranslationServiceTests {
    let ruToPl = TranslationRequest(text: " priwiet ", sourceLanguage: "Russian", targetLanguage: "Polish", baseLanguage: "Polish")
    let plToRu = TranslationRequest(text: "cześć", sourceLanguage: "Polish", targetLanguage: "Russian", baseLanguage: "Polish")

    static func responseJSON(_ text: String, status: String = "completed") -> Data {
        let output: [String: Any] = [
            "status": status,
            "output": [
                ["type": "reasoning", "summary": []],
                ["type": "message", "role": "assistant", "content": [["type": "output_text", "text": text, "annotations": []]]],
            ],
        ]
        return try! JSONSerialization.data(withJSONObject: output)
    }

    static func jsonBody(_ request: HTTPRequest) throws -> [String: Any] {
        let data = try #require(request.body)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test func requestUsesResponsesAPIWithStrictSchema() throws {
        let service = OpenAITranslationService(apiKey: "sk-test", transport: FakeTransport { _, _ in .ok() })
        let request = try service.makeRequest(ruToPl)

        #expect(request.method == "POST")
        #expect(request.url.absoluteString == "https://api.openai.com/v1/responses")
        #expect(request.headers["Authorization"] == "Bearer sk-test")
        #expect(request.headers["Content-Type"] == "application/json")

        let body = try Self.jsonBody(request)
        #expect(body["model"] as? String == "gpt-6-luna")
        #expect(body["store"] as? Bool == false)
        #expect((body["reasoning"] as? [String: Any])?["effort"] as? String == "none")
        #expect(body["temperature"] == nil)

        let input = try #require(body["input"] as? [[String: String]])
        #expect(input.map { $0["role"] } == ["system", "user"])
        #expect(input[1]["content"] == "priwiet")

        let format = try #require((body["text"] as? [String: Any])?["format"] as? [String: Any])
        #expect(format["type"] as? String == "json_schema")
        #expect(format["strict"] as? Bool == true)
        let schema = try #require(format["schema"] as? [String: Any])
        #expect(schema["additionalProperties"] as? Bool == false)
        let required = try #require(schema["required"] as? [String])
        let properties = try #require(schema["properties"] as? [String: Any])
        #expect(Set(required) == ["source_normalized", "translation", "alternatives"])
        #expect(Set(properties.keys) == ["source_normalized", "translation", "alternatives"])
    }

    @Test func modelAndReasoningAreConfigurable() throws {
        let service = OpenAITranslationService(apiKey: "k", model: "gpt-6.2-sol", reasoningEffort: nil, transport: FakeTransport { _, _ in .ok() })
        let body = try Self.jsonBody(try service.makeRequest(plToRu))
        #expect(body["model"] as? String == "gpt-6.2-sol")
        #expect(body["reasoning"] == nil)
    }

    @Test func systemPromptStatesDirectionAndPhoneticRule() {
        let foreignToBase = TranslationPrompt.system(for: ruToPl)
        #expect(foreignToBase.contains("from Russian to Polish"))
        #expect(foreignToBase.contains("phonetically in the Polish alphabet"))
        #expect(foreignToBase.contains("Output only the translation"))

        let baseToForeign = TranslationPrompt.system(for: plToRu)
        #expect(baseToForeign.contains("from Polish to Russian"))
        #expect(!baseToForeign.contains("phonetically"))
    }

    @Test func rejectsEmptyInputAndMissingKey() {
        let service = OpenAITranslationService(apiKey: " ", transport: FakeTransport { _, _ in .ok() })
        #expect(throws: TranslationError.missingAPIKey) { try service.makeRequest(plToRu) }
        var empty = plToRu
        empty.text = "  \n"
        #expect(throws: TranslationError.emptyInput) { try service.makeRequest(empty) }
    }

    @Test func translateParsesStructuredOutput() async throws {
        let json = #"{"source_normalized":"привет","translation":" cześć ","alternatives":["hej","Cześć","","siema","elo","witaj"]}"#
        let transport = FakeTransport { _, _ in .ok(Self.responseJSON(json)) }
        let service = OpenAITranslationService(apiKey: "k", transport: transport)
        let result = try await service.translate(ruToPl)
        #expect(result == Translation(sourceNormalized: "привет", translation: "cześć", alternatives: ["hej", "siema", "elo"]))
        #expect(await transport.requests.count == 1)
    }

    @Test func refusalIsReported() async {
        let body = try! JSONSerialization.data(withJSONObject: [
            "status": "completed",
            "output": [["type": "message", "content": [["type": "refusal", "refusal": "I can't help with that."]]]],
        ])
        let service = OpenAITranslationService(apiKey: "k", transport: FakeTransport { _, _ in .ok(body) })
        await #expect(throws: TranslationError.refused("I can't help with that.")) { try await service.translate(plToRu) }
    }

    @Test func incompleteIsReported() async {
        var object = try! JSONSerialization.jsonObject(with: Self.responseJSON("{\"source")) as! [String: Any]
        object["status"] = "incomplete"
        object["incomplete_details"] = ["reason": "max_output_tokens"]
        let body = try! JSONSerialization.data(withJSONObject: object)
        let service = OpenAITranslationService(apiKey: "k", transport: FakeTransport { _, _ in .ok(body) })
        await #expect(throws: TranslationError.incomplete("max_output_tokens")) { try await service.translate(plToRu) }
    }

    @Test(arguments: [
        (401, TranslationError.invalidAPIKey),
        (429, TranslationError.rateLimited),
        (500, TranslationError.api(status: 500, message: "boom")),
    ])
    func httpErrors(status: Int, expected: TranslationError) async {
        let body = Data(#"{"error":{"message":"boom","type":"server_error"}}"#.utf8)
        let service = OpenAITranslationService(apiKey: "k", transport: FakeTransport { _, _ in HTTPResponse(statusCode: status, body: body) })
        await #expect(throws: expected) { try await service.translate(plToRu) }
    }

    @Test func malformedOutputIsReported() async {
        let service = OpenAITranslationService(apiKey: "k", transport: FakeTransport { _, _ in .ok(Self.responseJSON("not json")) })
        await #expect(throws: TranslationError.malformedResponse) { try await service.translate(plToRu) }
    }
}
