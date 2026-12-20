import Foundation
import Testing
@testable import AnkiCore

struct TranslationServiceTests {
    let ruToPl = TranslationRequest(text: " priwiet ", sourceLanguage: "Russian", targetLanguage: "Polish", baseLanguage: "Polish")
    let plToRu = TranslationRequest(text: "zamek w bluzie", sourceLanguage: "Polish", targetLanguage: "Russian", baseLanguage: "Polish")

    static let zamekJSON = """
    {"source_normalized":"zamek","translation":"молния","meaning":"Zamek błyskawiczny (w ubraniu, torbie)",\
    "alternatives":[{"text":"застёжка","meaning":"ogólnie: zapięcie (guziki, rzepy, zamek)","source":"zamek, zapięcie"}],\
    "examples":[{"text":"Застегни молнию.","translation":"Zapnij zamek."},{"text":"Молния сломалась.","translation":"Zamek się zepsuł."}],\
    "notes":[{"label":"Uwaga","text":"„Zamek” do drzwi i budowla to po rosyjsku inne słowo: замок"}]}
    """

    static let zamek = Translation(
        sourceNormalized: "zamek",
        translation: "молния",
        meaning: "Zamek błyskawiczny (w ubraniu, torbie)",
        alternatives: [Alternative(text: "застёжка", source: "zamek, zapięcie", meaning: "ogólnie: zapięcie (guziki, rzepy, zamek)")],
        examples: [
            Example(text: "Застегни молнию.", translation: "Zapnij zamek."),
            Example(text: "Молния сломалась.", translation: "Zamek się zepsuł."),
        ],
        notes: [TranslationNote(label: "Uwaga", text: "„Zamek” do drzwi i budowla to po rosyjsku inne słowo: замок")],
        isComplete: true
    )

    static func jsonBody(_ request: HTTPRequest) throws -> [String: Any] {
        let data = try #require(request.body)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    func service(_ lines: [String], status: Int = 200) -> OpenAITranslationService {
        OpenAITranslationService(apiKey: "k", transport: FakeTransport { _, _ in HTTPResponse(statusCode: status, body: SSE.body(lines)) })
    }

    // MARK: Request

    @Test func requestUsesStreamingResponsesAPIWithStrictSchema() throws {
        let request = try OpenAITranslationService(apiKey: "sk-test", transport: FakeTransport { _, _ in .ok() }).makeRequest(plToRu)

        #expect(request.method == "POST")
        #expect(request.url.absoluteString == "https://api.openai.com/v1/responses")
        #expect(request.headers["Authorization"] == "Bearer sk-test")
        #expect(request.headers["Content-Type"] == "application/json")

        let body = try Self.jsonBody(request)
        #expect(body["model"] as? String == "gpt-6-luna")
        #expect(body["store"] as? Bool == false)
        #expect(body["stream"] as? Bool == true)
        #expect((body["reasoning"] as? [String: Any])?["effort"] as? String == "none")
        // With `none`: the server's default temperature (variety wanted); a cap stops a runaway answer.
        #expect(body["temperature"] == nil)
        #expect(body["max_output_tokens"] as? Int == 1500)

        let input = try #require(body["input"] as? [[String: String]])
        #expect(input.map { $0["role"] } == ["system", "user"])
        #expect(input[1]["content"] == "zamek w bluzie")

        let format = try #require((body["text"] as? [String: Any])?["format"] as? [String: Any])
        #expect(format["type"] as? String == "json_schema")
        #expect(format["strict"] as? Bool == true)
        let schema = try #require(format["schema"] as? [String: Any])
        #expect(schema["additionalProperties"] as? Bool == false)
        let fields = ["source_normalized", "translation", "meaning", "alternatives", "examples", "notes"]
        #expect(schema["required"] as? [String] == fields)
        let properties = try #require(schema["properties"] as? [String: Any])
        #expect(Set(properties.keys) == Set(fields))

        // Nested objects are strict too.
        for (name, keys) in [("alternatives", ["text", "meaning", "source"]), ("examples", ["text", "translation"]), ("notes", ["label", "text"])] {
            let items = try #require((properties[name] as? [String: Any])?["items"] as? [String: Any])
            #expect(items["additionalProperties"] as? Bool == false)
            #expect(items["required"] as? [String] == keys)
            #expect(Set(try #require(items["properties"] as? [String: Any]).keys) == Set(keys))
        }
    }

    @Test func schemaPropertiesKeepGenerationOrderInTheBody() throws {
        let request = try OpenAITranslationService(apiKey: "k", transport: FakeTransport { _, _ in .ok() }).makeRequest(plToRu)
        let text = String(decoding: try #require(request.body), as: UTF8.self)
        let positions = ["source_normalized", "translation", "meaning", "alternatives", "examples", "notes"].map { name in
            text.range(of: "\"\(name)\":{")!.lowerBound
        }
        #expect(positions == positions.sorted())
    }

    @Test func optionCardTextIsWrittenAfterItsExplanation() throws {
        let request = try OpenAITranslationService(apiKey: "k", transport: FakeTransport { _, _ in .ok() }).makeRequest(plToRu)
        let text = String(decoding: try #require(request.body), as: UTF8.self)
        #expect(text.contains(#""properties":{"text":{"type":"string"},"meaning":{"type":"string"},"source":{"type":"string"}}"#))
    }

    @Test func modelAndReasoningAreConfigurable() throws {
        let service = OpenAITranslationService(apiKey: "k", model: "gpt-6.2-sol", reasoningEffort: nil, transport: FakeTransport { _, _ in .ok() })
        let body = try Self.jsonBody(try service.makeRequest(plToRu))
        #expect(body["model"] as? String == "gpt-6.2-sol")
        #expect(body["reasoning"] == nil)
        #expect(body["temperature"] == nil && body["max_output_tokens"] == nil)
    }

    @Test func temperatureAndCapAreSentOnlyWithoutReasoning() throws {
        // Reasoning efforts reject `temperature`, and the cap would include the reasoning tokens.
        let low = OpenAITranslationService(apiKey: "k", model: "gpt-6.2-sol", reasoningEffort: "low", transport: FakeTransport { _, _ in .ok() })
        let body = try Self.jsonBody(try low.makeRequest(plToRu))
        #expect(body["temperature"] == nil && body["max_output_tokens"] == nil)
        // A temperature set by hand goes with `none` only.
        let fixed = OpenAITranslationService(apiKey: "k", temperature: 0, transport: FakeTransport { _, _ in .ok() })
        let fixedBody = try Self.jsonBody(try fixed.makeRequest(plToRu))
        #expect(fixedBody["temperature"] as? Double == 0)
        #expect(fixedBody["max_output_tokens"] as? Int == 1500)
        let lowFixed = OpenAITranslationService(apiKey: "k", model: "gpt-6.2-sol", reasoningEffort: "low", temperature: 0, transport: FakeTransport { _, _ in .ok() })
        #expect(try Self.jsonBody(try lowFixed.makeRequest(plToRu))["temperature"] == nil)
    }

    @Test func rejectsEmptyInputAndMissingKey() {
        let service = OpenAITranslationService(apiKey: " ", transport: FakeTransport { _, _ in .ok() })
        #expect(throws: TranslationError.missingAPIKey) { try service.makeRequest(plToRu) }
        var empty = plToRu
        empty.text = "  \n"
        #expect(throws: TranslationError.emptyInput) { try service.makeRequest(empty) }
    }

    // MARK: Prompt

    @Test func promptStatesDirectionAndPhoneticRule() {
        let foreignToBase = TranslationPrompt.system(for: ruToPl)
        #expect(foreignToBase.contains("how to say a word, phrase or sentence in Polish; the input is Russian"))
        #expect(foreignToBase.contains("phonetically in Polish letters"))
        // Examples are in the foreign language in both directions, explanations in the base language.
        #expect(foreignToBase.contains("text in Russian, translation in Polish"))

        let baseToForeign = TranslationPrompt.system(for: plToRu)
        #expect(baseToForeign.contains("in Russian; the input is Polish"))
        #expect(!baseToForeign.contains("phonetically"))
        #expect(baseToForeign.contains("text in Russian, translation in Polish"))
    }

    @Test func promptForAnotherLanguageLabelsRussianExamplesAsExamples() {
        let request = TranslationRequest(text: "Feierabend", sourceLanguage: "German", targetLanguage: "Polish", baseLanguage: "Polish")
        let prompt = TranslationPrompt.system(for: request)
        #expect(prompt.contains("in Polish; the input is German"))
        #expect(prompt.contains("phonetically in Polish letters instead of the German script"))
        #expect(prompt.contains("text in German, translation in Polish"))
        // Every Russian word in the prompt sits in an example marked "e.g. Polish → Russian".
        #expect(prompt.contains("(e.g. Polish → Russian: \"привет\" typed as \"priwiet\")"))
        #expect(prompt.components(separatedBy: "e.g. Polish → Russian").count - 1 == 3)
        #expect(!prompt.contains("in Russian"))
    }

    @Test func promptOrdersSensesLikeAChatAnswer() {
        let prompt = TranslationPrompt.system(for: plToRu)
        // Bare ambiguous input: senses from the most to the least likely; a named sense gives only that sense.
        #expect(prompt.contains("start with the most likely sense, then the other senses"))
        #expect(prompt.contains("the cash desk in a shop first, then money"))
        #expect(prompt.contains("only that sense; leave the context words out of source_normalized and translation"))
        // Then registers; colloquial input starts with the colloquial word.
        #expect(prompt.contains("neutral, colloquial, slang, formal"))
        #expect(prompt.contains("the first option is the matching colloquial or slang word, never the neutral one"))
        // One test word, one first option: the colloquial rule uses "hajs", not "kasa".
        #expect(prompt.contains("(e.g. Polish → Russian, \"hajs\": first бабки)"))
        #expect(!prompt.contains("colloquial \"kasa\""))
        #expect(prompt.contains("no false friends"))
        #expect(prompt.contains("List every common colloquial or slang word people really use"))
        // Options carry a plain explanation; examples use different options.
        #expect(prompt.contains("up to 6 further options"))
        #expect(prompt.contains("as many short example sentences as are useful"))
        #expect(prompt.contains("use different options from the list"))
    }

    @Test func promptCarriesContractRules() {
        let prompt = TranslationPrompt.system(for: plToRu)
        #expect(prompt.contains("keep it literally, translate each element, keep the same separator"))
        #expect(prompt.contains("Every explanation is in Polish only"))
        #expect(prompt.contains("No stress marks"))
        // Notes stay free-form and rare.
        #expect(prompt.contains("remarks (at most 5), only when really useful"))
        #expect(prompt.contains("Usually []"))
    }

    @Test func baseLanguageTermsGetASenseGlossOnTheCardOnly() {
        // Base → foreign: the card's base-language side is ambiguous ("kasa"), so a gloss is allowed.
        let toForeign = TranslationPrompt.system(for: plToRu)
        #expect(toForeign.contains("\"zamek, w ubraniu\""))
        #expect(!toForeign.contains("without any context words and without glosses"))
        // Foreign → base: source_normalized is the searched field, so it stays a clean term.
        let toBase = TranslationPrompt.system(for: ruToPl)
        #expect(toBase.contains("without any context words and without glosses"))
        #expect(!toBase.contains("zamek, w ubraniu"))
    }

    @Test func closeEquivalentsAreAllowedOnlyTowardTheBaseLanguage() {
        // Foreign → base: the base-side field may list equivalents ("świetnie, fajnie, super").
        #expect(TranslationPrompt.system(for: ruToPl).contains("2–3 close Polish equivalents separated by commas"))
        // Base → foreign: the translation goes into the searched field, so it stays a single term.
        let toForeign = TranslationPrompt.system(for: plToRu)
        #expect(!toForeign.contains("separated by commas"))
        #expect(toForeign.contains("A single Russian word or phrase (a sentence or a list: translated as a whole)"))
    }

    // MARK: Final answer

    @Test func translateReturnsValidatedAnswer() async throws {
        let transport = FakeTransport { _, _ in .ok(SSE.body(SSE.stream(Self.zamekJSON))) }
        let result = try await OpenAITranslationService(apiKey: "k", transport: transport).translate(plToRu)
        #expect(result == Self.zamek)
        #expect(await transport.requests.count == 1)
    }

    @Test func answerIsTrimmedDedupedAndCapped() async throws {
        let json = """
        {"source_normalized":" привет ","translation":" cześć ","meaning":" Powitanie ",\
        "alternatives":[{"text":"hej","meaning":"a"},{"text":"Cześć","meaning":"b"},{"text":"","meaning":"c"},\
        {"text":"HEJ","meaning":"d"},{"text":"siema","meaning":"e"},{"text":"elo","meaning":"f"},{"text":"witaj","meaning":"g"},{"text":"yo","meaning":"h"},{"text":"ahoj","meaning":"i"}],\
        "examples":[{"text":"","translation":"x"},{"text":"Привет!","translation":"Cześć!"},{"text":"Привет, Анна!","translation":"Cześć, Anno!"},{"text":"Третий","translation":"Trzeci"},{"text":"Четвёртый","translation":"Czwarty"}],\
        "notes":[{"label":"A","text":"1"},{"label":"B","text":""},{"label":"C","text":"3"},{"label":"D","text":"4"},{"label":"E","text":"5"}]}
        """
        let result = try await service(SSE.stream(json)).translate(ruToPl)
        #expect(result.sourceNormalized == "привет")
        #expect(result.translation == "cześć")
        #expect(result.meaning == "Powitanie")
        #expect(result.alternatives.map(\.text) == ["hej", "siema", "elo", "witaj", "yo", "ahoj"])
        #expect(result.examples.map(\.text) == ["Привет!", "Привет, Анна!", "Третий", "Четвёртый"])
        #expect(result.notes.map(\.label) == ["A", "C", "D", "E"])
    }

    @Test func sentenceWithEmptySectionsIsAccepted() async throws {
        let json = #"{"source_normalized":"Gdzie jest apteka?","translation":"Где аптека?","meaning":"","alternatives":[],"examples":[],"notes":[]}"#
        let result = try await service(SSE.stream(json)).translate(plToRu)
        #expect(result == Translation(sourceNormalized: "Gdzie jest apteka?", translation: "Где аптека?", isComplete: true))
    }

    // MARK: Streaming

    @Test func streamYieldsGrowingStatesWithCardFieldsFirst() async throws {
        var states: [Translation] = []
        for try await state in service(SSE.stream(Self.zamekJSON, chunk: 5)).translateStream(plToRu) {
            states.append(state)
        }
        let first = try #require(states.first { $0.cardFieldsReady })
        // The card fields are there while meaning, alternatives, examples and notes have not arrived.
        #expect(first.sourceNormalized == "zamek")
        #expect(first.translation == "молния")
        #expect(first.meaning.isEmpty)
        #expect(first.alternatives.isEmpty && first.examples.isEmpty && first.notes.isEmpty)
        #expect(!first.isComplete)
        #expect(states.count > 5)
        // Lists only grow, and nothing changes once it was shown.
        for (previous, next) in zip(states, states.dropFirst()) {
            #expect(previous != next)
            #expect(next.alternatives.starts(with: previous.alternatives))
            #expect(next.examples.starts(with: previous.examples))
            if !previous.sourceNormalized.isEmpty { #expect(next.sourceNormalized == previous.sourceNormalized) }
            if !previous.meaning.isEmpty { #expect(next.meaning == previous.meaning) }
        }
        #expect(states.dropLast().allSatisfy { !$0.isComplete })
        #expect(states.last == Self.zamek)
    }

    @Test func streamAcceptsEventsWithoutBlankSeparatorLines() async throws {
        // URLSession's `lines` drops empty lines: only `data:` lines may matter.
        let lines = SSE.stream(Self.zamekJSON).filter { !$0.isEmpty && !$0.hasPrefix("event:") }
        let result = try await service(lines).translate(plToRu)
        #expect(result == Self.zamek)
    }

    @Test func streamFallsBackToDeltasWhenCompletedEventHasNoOutput() async throws {
        var lines = SSE.stream(Self.zamekJSON)
        lines.removeLast(3)
        lines += SSE.event("response.completed", ["response": ["status": "completed"]])
        #expect(try await service(lines).translate(plToRu) == Self.zamek)
    }

    @Test func refusalIsReported() async {
        let lines = SSE.event("response.refusal.delta", ["delta": "I can't "])
            + SSE.event("response.refusal.done", ["refusal": "I can't help with that."])
        await #expect(throws: TranslationError.refused("I can't help with that.")) { try await service(lines).translate(plToRu) }
    }

    @Test func refusalInCompletedResponseIsReported() async {
        let lines = SSE.event("response.completed", ["response": [
            "status": "completed",
            "output": [["type": "message", "content": [["type": "refusal", "refusal": "No."]]]],
        ]])
        await #expect(throws: TranslationError.refused("No.")) { try await service(lines).translate(plToRu) }
    }

    @Test func incompleteIsReportedAfterPartialAnswer() async throws {
        let lines = SSE.delta(#"{"source_normalized":"zamek","translation":"молния","meaning":"Zam"#)
            + SSE.event("response.incomplete", ["response": ["status": "incomplete", "incomplete_details": ["reason": "max_output_tokens"]]])
        var states: [Translation] = []
        do {
            for try await state in service(lines).translateStream(plToRu) { states.append(state) }
            Issue.record("expected an error")
        } catch {
            #expect(error as? TranslationError == .incomplete("max_output_tokens"))
        }
        // What had arrived before the failure was delivered.
        #expect(states.last?.translation == "молния")
        #expect(states.last?.meaning == "")
    }

    @Test(arguments: [
        ("rate_limit_exceeded", TranslationError.rateLimited),
        ("invalid_api_key", TranslationError.invalidAPIKey),
        ("server_error", TranslationError.api(status: 500, message: "boom")),
    ])
    func errorEventsAreMapped(code: String, expected: TranslationError) async {
        let lines = SSE.delta(#"{"source_normalized":"za"#)
            + SSE.event("error", ["code": code, "message": "boom"])
        await #expect(throws: expected) { try await service(lines).translate(plToRu) }
    }

    @Test func failedResponseIsReported() async {
        let lines = SSE.event("response.failed", ["response": ["status": "failed", "error": ["code": "server_error", "message": "boom"]]])
        await #expect(throws: TranslationError.api(status: 500, message: "boom")) { try await service(lines).translate(plToRu) }
    }

    @Test func connectionLostMidStreamKeepsEarlierStatesAndThrows() async {
        let lines = SSE.delta(#"{"source_normalized":"zamek","translation":"молния","meaning":"Zamek"#)
        let service = OpenAITranslationService(apiKey: "k", transport: DroppingTransport(lines: lines, error: URLError(.networkConnectionLost)))
        var states: [Translation] = []
        do {
            for try await state in service.translateStream(plToRu) { states.append(state) }
            Issue.record("expected an error")
        } catch {
            #expect((error as? URLError)?.code == .networkConnectionLost)
        }
        #expect(states.last?.cardFieldsReady == true)
    }

    @Test func streamEndingWithoutTerminalEventIsMalformed() async {
        let lines = SSE.delta(Self.zamekJSON)
        await #expect(throws: TranslationError.malformedResponse) { try await service(lines).translate(plToRu) }
    }

    @Test func malformedFinalJSONIsReported() async {
        await #expect(throws: TranslationError.malformedResponse) { try await service(SSE.stream("not json")).translate(plToRu) }
        // Valid JSON without the card fields is not an answer either.
        let empty = #"{"source_normalized":"","translation":"","meaning":"","alternatives":[],"examples":[],"notes":[]}"#
        await #expect(throws: TranslationError.malformedResponse) { try await service(SSE.stream(empty)).translate(plToRu) }
    }

    @Test(arguments: [
        (401, TranslationError.invalidAPIKey),
        (429, TranslationError.rateLimited),
        (500, TranslationError.api(status: 500, message: "boom")),
    ])
    func httpErrors(status: Int, expected: TranslationError) async {
        let body = Data("{\n  \"error\": {\n    \"message\": \"boom\",\n    \"type\": \"server_error\"\n  }\n}".utf8)
        let service = OpenAITranslationService(apiKey: "k", transport: FakeTransport { _, _ in HTTPResponse(statusCode: status, body: body) })
        await #expect(throws: expected) { try await service.translate(plToRu) }
    }

    @Test func droppingTheStreamCancelsTheRequest() async throws {
        let lines = SSE.stream(Self.zamekJSON)
        var count = 0
        for try await _ in service(lines).translateStream(plToRu) {
            count += 1
            if count == 2 { break }
        }
        #expect(count == 2)
    }

    @Test func droppingTheStreamTerminatesTheConnection() async throws {
        let transport = HangingTransport(lines: SSE.delta(#"{"source_normalized":"zamek","translation":"молния","#))
        let service = OpenAITranslationService(apiKey: "k", transport: transport)
        for try await state in service.translateStream(plToRu) where state.cardFieldsReady { break }
        // The HTTP line stream is torn down shortly after the reader leaves.
        for _ in 0..<100 where !transport.wasTerminated { try await Task.sleep(for: .milliseconds(10)) }
        #expect(transport.wasTerminated)
    }

    @Test func cancelledTranslateReportsCancellationNotABrokenAnswer() async throws {
        let transport = HangingTransport(lines: SSE.delta(#"{"source_normalized":"za"#))
        let service = OpenAITranslationService(apiKey: "k", transport: transport)
        let task = Task { try await service.translate(plToRu) }
        try await Task.sleep(for: .milliseconds(50))
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    @Test(arguments: [
        (#"{"error":{"message":"You exceeded your current quota","type":"insufficient_quota","code":"insufficient_quota"}}"#, TranslationError.quotaExceeded),
        (#"{"error":{"message":"Rate limit reached","type":"requests","code":"rate_limit_exceeded"}}"#, TranslationError.rateLimited),
    ])
    func http429TellsNoCreditFromRateLimit(body: String, expected: TranslationError) async {
        let service = OpenAITranslationService(apiKey: "k", transport: FakeTransport { _, _ in HTTPResponse(statusCode: 429, body: Data(body.utf8)) })
        await #expect(throws: expected) { try await service.translate(plToRu) }
    }

    @Test func quotaErrorEventIsReported() async {
        let lines = SSE.event("error", ["code": "insufficient_quota", "message": "quota"])
        await #expect(throws: TranslationError.quotaExceeded) { try await service(lines).translate(plToRu) }
    }

    @Test func nestedErrorEventIsReported() async {
        let lines = SSE.event("error", ["error": ["code": "rate_limit_exceeded", "message": "slow down"]])
        await #expect(throws: TranslationError.rateLimited) { try await service(lines).translate(plToRu) }
    }

    @Test func completedEventWithAnUnexpectedShapeFallsBackToTheDeltas() async throws {
        // `output` is not a list: the details do not decode, the deltas carry the answer.
        let lines = SSE.delta(Self.zamekJSON) + SSE.event("response.completed", ["response": ["status": "completed", "output": "?"]])
        #expect(try await service(lines).translate(plToRu) == Self.zamek)
    }

    @Test func undecodableErrorEventKeepsAKnownCode() async {
        let lines = SSE.event("error", ["error": "insufficient_quota", "code": 7])
        await #expect(throws: TranslationError.quotaExceeded) { try await service(lines).translate(plToRu) }
    }

    @Test func reasoningItemBeforeTheMessageIsSkipped() async throws {
        // Sol and Astra: a reasoning item comes first, the message second.
        var lines = SSE.event("response.output_item.added", ["output_index": 0, "item": ["type": "reasoning", "id": "rs_x"]])
        lines += SSE.event("response.output_item.done", ["output_index": 0, "item": ["type": "reasoning", "id": "rs_x", "summary": []]])
        lines += SSE.delta(Self.zamekJSON)
        lines += SSE.event("response.completed", ["response": [
            "status": "completed",
            "output": [
                ["type": "reasoning", "id": "rs_x", "summary": []],
                ["type": "message", "content": [["type": "output_text", "text": Self.zamekJSON]]],
            ],
        ]])
        #expect(try await service(lines).translate(plToRu) == Self.zamek)
    }

    @Test func alternativesDoNotRepeatAnyOfTheListedEquivalents() async throws {
        let json = #"{"source_normalized":"круто","translation":"świetnie, fajnie, super","meaning":"potocznie","alternatives":[{"text":"Fajnie","meaning":"a","source":""},{"text":"fajnie, super","meaning":"a","source":""},{"text":"ekstra","meaning":"b","source":""}],"examples":[],"notes":[]}"#
        let result = try await service(SSE.stream(json)).translate(ruToPl)
        #expect(result.alternatives.map(\.text) == ["ekstra"])
    }

    @Test func stressMarksAreStrippedFromExplanationsToo() {
        let cleaned = Translation(
            sourceNormalized: "замок", translation: "zamek", meaning: "за\u{301}мок",
            examples: [Example(text: "Ста\u{301}рый за\u{301}мок.", translation: "Stary zamek.")],
            notes: [TranslationNote(label: "Uwaga", text: "замо\u{301}к to zamek do drzwi.")]
        ).cleaned()
        #expect(cleaned.meaning == "замок")
        #expect(cleaned.examples.first?.text == "Старый замок.")
        #expect(cleaned.notes.first?.text == "замок to zamek do drzwi.")
    }

    @Test func aStreamedOptionAppearsOnlyWithItsCardText() {
        let partial = Translation(partialJSON: #"{"source_normalized":"kasa, w sklepie","translation":"касса","meaning":"m","alternatives":[{"text":"бабки","meaning":"potocznie","source":"kasa, fo"#)
        #expect(partial.alternatives.isEmpty)
        let closed = Translation(partialJSON: #"{"source_normalized":"kasa, w sklepie","translation":"касса","meaning":"m","alternatives":[{"text":"бабки","meaning":"potocznie","source":"kasa, forsa""#)
        #expect(closed.alternatives == [Alternative(text: "бабки", source: "kasa, forsa", meaning: "potocznie")])
    }

    @Test func defaultStreamOfAServiceWithoutStreamingYieldsOneCompleteState() async throws {
        struct Plain: TranslationService {
            func translate(_ request: TranslationRequest) async throws -> Translation {
                Translation(sourceNormalized: "a", translation: "b")
            }
        }
        var states: [Translation] = []
        for try await state in Plain().translateStream(plToRu) { states.append(state) }
        #expect(states == [Translation(sourceNormalized: "a", translation: "b", isComplete: true)])
    }

    // MARK: Recorded API responses (`RecordSSEFixture`)

    @Test(arguments: [
        ("sse-zamek-w-bluzie", "zamek", "молния"),
        ("sse-priwiet", "привет", "cześć"),
    ])
    func recordedStreamYieldsCardFieldsBeforeTheRest(file: String, source: String, translation: String) async throws {
        let lines = try Fixture.sseLines(file)
        let request = file == "sse-priwiet" ? ruToPl : plToRu
        var states: [Translation] = []
        for try await state in service(lines).translateStream(request) { states.append(state) }

        let first = try #require(states.first { $0.cardFieldsReady })
        #expect(first.sourceNormalized == source)
        #expect(first.translation == translation)
        #expect(first.meaning.isEmpty && first.notes.isEmpty)
        #expect(!first.isComplete)
        let last = try #require(states.last)
        #expect(last.isComplete)
        #expect(last.sourceNormalized == source && last.translation == translation)
        #expect(!last.meaning.isEmpty)
        #expect(!last.notes.isEmpty)
        #expect(states.count >= 4)
    }

    @Test func recordedStreamCutOffBeforeCompletionIsMalformed() async throws {
        let lines = try Fixture.sseLines("sse-zamek-w-bluzie").filter { !$0.contains("response.completed") }
        await #expect(throws: TranslationError.malformedResponse) { try await service(lines).translate(plToRu) }
    }

    @Test func safetyCapsOnlyCutVeryLongLists() {
        let long = Translation(
            sourceNormalized: "a", translation: "b",
            alternatives: (1...9).map { Alternative(text: "alt\($0)") },
            examples: (1...9).map { Example(text: "ex\($0)") },
            notes: (1...9).map { TranslationNote(label: "l", text: "n\($0)") }
        ).cleaned()
        #expect(long.alternatives.count == 6)
        #expect(long.examples.count == 6)
        #expect(long.notes.count == 5)
    }

    @Test func stressMarksAreStrippedFromTerms() {
        let cleaned = Translation(
            sourceNormalized: "замо\u{301}к", translation: "замо\u{301}к",
            alternatives: [
                Alternative(text: "замо\u{301}к", meaning: "duplicate with a stress mark"),
                Alternative(text: "бабло", meaning: "kasa"),
            ]
        ).cleaned()
        #expect(cleaned.sourceNormalized == "замок")
        #expect(cleaned.translation == "замок")
        #expect(cleaned.alternatives == [Alternative(text: "бабло", meaning: "kasa")])
    }

    @Test func decomposedPolishLettersSurviveStressStripping() {
        // "cześć" typed as letters + combining acute (NFD) must stay "cześć", not become "czesc".
        let decomposed = "cze\u{0073}\u{0301}c\u{0301}"
        let cleaned = Translation(sourceNormalized: "привет", translation: decomposed,
                                  alternatives: [Alternative(text: decomposed, meaning: "x")]).cleaned()
        #expect(cleaned.translation == "cześć")
        // Same word as the translation, so it is not repeated as an alternative.
        #expect(cleaned.alternatives.isEmpty)
    }

    @Test func optionsCarryTheirOwnCardSourceText() async throws {
        let json = """
        {"source_normalized":"kasa, w sklepie","translation":"касса","meaning":"kasa sklepowa",\
        "alternatives":[{"text":"бабки","source":"kasa, pieniądze","meaning":"potocznie: kasa"},\
        {"text":"деньги","source":" kasa, pieniądze ","meaning":"neutralnie: pieniądze"}],\
        "examples":[],"notes":[]}
        """
        let result = try await service(SSE.stream(json, chunk: 5)).translate(plToRu)
        #expect(result.sourceNormalized == "kasa, w sklepie")
        #expect(result.alternatives.map(\.source) == ["kasa, pieniądze", "kasa, pieniądze"])
    }

    @Test func promptAsksForPerOptionSourceOnlyForBaseLanguageInput() {
        #expect(TranslationPrompt.system(for: plToRu).contains("source: what source_normalized would be if this option were the translation"))
        #expect(TranslationPrompt.system(for: ruToPl).contains("source: always \"\""))
    }

    @Test func optionsListTheTranslationFirstThenTheAlternatives() {
        let translation = Translation(
            sourceNormalized: "kasa, w sklepie", translation: "касса", meaning: "kasa sklepowa",
            alternatives: [Alternative(text: "бабки", source: "kasa, forsa", meaning: "potocznie")]
        )
        #expect(translation.options == [
            Alternative(text: "касса", source: "kasa, w sklepie", meaning: "kasa sklepowa"),
            Alternative(text: "бабки", source: "kasa, forsa", meaning: "potocznie"),
        ])
    }
}
