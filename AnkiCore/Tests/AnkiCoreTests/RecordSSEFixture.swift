import Foundation
import Testing
@testable import AnkiCore

/// Records real answers of the Responses API as SSE fixtures (`Fixtures/*.sse`). Off by default.
///
/// Run by hand (two requests with the author's own key, which is read from the environment and never
/// written anywhere):
///
///     read -rs "OPENAI_API_KEY?Klucz OpenAI: " && echo && \
///       RECORD_SSE_FIXTURE=1 swift test --filter RecordSSEFixture; unset OPENAI_API_KEY
///
/// Identifiers are replaced before writing; check the files by eye before committing.
struct RecordSSEFixture {
    static let environment = ProcessInfo.processInfo.environment
    static let isEnabled = environment["RECORD_SSE_FIXTURE"] == "1" && !(environment["OPENAI_API_KEY"] ?? "").isEmpty

    static let cases: [(file: String, request: TranslationRequest)] = [
        ("sse-zamek-w-bluzie", TranslationRequest(text: "zamek w bluzie", sourceLanguage: "Polish", targetLanguage: "Russian", baseLanguage: "Polish")),
        ("sse-priwiet", TranslationRequest(text: "priwiet", sourceLanguage: "Russian", targetLanguage: "Polish", baseLanguage: "Polish")),
    ]

    @Test(.enabled(if: RecordSSEFixture.isEnabled), arguments: RecordSSEFixture.cases.map(\.file))
    func record(file: String) async throws {
        let request = try #require(Self.cases.first { $0.file == file }).request
        let key = try #require(Self.environment["OPENAI_API_KEY"])
        let service = OpenAITranslationService(apiKey: key)
        let response = try await URLSessionTransport().stream(try service.makeRequest(request))
        try #require(response.statusCode == 200, "HTTP \(response.statusCode)")
        var lines: [String] = []
        for try await line in response.lines { lines.append(Self.sanitize(line, key: key)) }
        let directory = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Fixtures")
        try (lines.joined(separator: "\n") + "\n").write(to: directory.appending(path: "\(file).sse"), atomically: true, encoding: .utf8)
    }

    /// Replaces ids and anything that identifies the account or request.
    static func sanitize(_ line: String, key: String) -> String {
        var result = line.replacingOccurrences(of: key, with: "REDACTED")
        let rules: [(pattern: String, template: String)] = [
            // Only ID-like values (long suffix) inside quotes: JSON keys such as `item_id` and prose stay intact.
            (#""(resp|msg|rs|req|item|chatcmpl)_[A-Za-z0-9]{16,}""#, #""$1_fixture""#),
            (#""(org|proj)[-_][A-Za-z0-9]{12,}""#, #""$1_fixture""#),
            (#"\b(sk|pk)-[A-Za-z0-9_-]{8,}"#, "REDACTED"),
            (#""(safety_identifier|prompt_cache_key|user)":"[^"]*""#, #""$1":null"#),
            (#""obfuscation":"[^"]*""#, #""obfuscation":"""#),
            (#""created_at":\d+"#, #""created_at":0"#),
            (#""(completed_at|started_at)":\d+"#, #""$1":0"#),
        ]
        for rule in rules {
            result = result.replacingOccurrences(of: rule.pattern, with: rule.template, options: .regularExpression)
        }
        return result
    }
}
