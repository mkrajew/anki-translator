import Foundation
import Testing
@testable import AnkiCore

/// Live evaluation of the translation prompt on ~50 inputs in both directions (PL ⇄ RU, EN, DE, ES). Off by default: every run
/// sends about 65 requests with the author's own key (read from the environment, never written anywhere).
///
///     read -rs "OPENAI_API_KEY?Klucz OpenAI: " && echo && \
///       RUN_PROMPT_EVAL=1 swift test --filter PromptEval; unset OPENAI_API_KEY
///
/// Optional: `PROMPT_EVAL_MODEL`, `PROMPT_EVAL_EFFORT`, `PROMPT_EVAL_TEMPERATURE`, `PROMPT_EVAL_OUT` (report folder, default: temp).
/// Checks are structural (form, script, empty sections, context words, stability of the option order);
/// the report lists every answer for a read-through. Quality checks do not fail the test: the model is
/// not deterministic, so the report gives the counts.
struct PromptEval {
    static let environment = ProcessInfo.processInfo.environment
    static let isEnabled = environment["RUN_PROMPT_EVAL"] == "1" && !(environment["OPENAI_API_KEY"] ?? "").isEmpty

    enum Kind { case term, sentence, pair }

    /// The foreign language of a case; the base language is always Polish.
    enum Foreign: Sendable {
        case russian, english, german, spanish
        var name: String {
            switch self {
            case .russian: "Russian"
            case .english: "English"
            case .german: "German"
            case .spanish: "Spanish"
            }
        }
        var short: String {
            switch self {
            case .russian: "RU"
            case .english: "EN"
            case .german: "DE"
            case .spanish: "ES"
            }
        }
    }

    struct Case: Sendable {
        var text: String
        var language = Foreign.russian
        /// `true`: foreign language → Polish.
        var foreignInput = false
        var kind = Kind.term
        /// Allowed `source_normalized` values (before the gloss comma for base input).
        var source: Set<String> = []
        /// Allowed first options.
        var first: Set<String> = []
        /// Context words that must not reach the card fields.
        var forbidden: [String] = []
        /// Runs for the order-stability check.
        var repeats = 1
        /// Senses that must be offered: each set needs one of its words among the options.
        var senses: [Set<String>] = []
        /// Fewest options (translation + alternatives) a rich answer has.
        var minOptions = 1
    }

    static let cases: [Case] = [
        // Polish → Russian: ambiguous bare words (order stability).
        Case(text: "kasa", source: ["kasa"], first: ["касса"], repeats: 3,
             senses: [["касса"], ["деньги"], ["бабки", "бабло", "лавэ", "капуста"]], minOptions: 4),
        Case(text: "zamek", source: ["zamek"], repeats: 3, senses: [["замок"], ["молния"]], minOptions: 2),
        Case(text: "korek", source: ["korek"], repeats: 3, senses: [["пробка"]]),
        Case(text: "babka", source: ["babka"], repeats: 3, senses: [["бабушка", "бабка"], ["кекс", "баба", "кулич"]], minOptions: 2),
        Case(text: "pilot", source: ["pilot"], repeats: 3, senses: [["пульт"], ["пилот", "лётчик", "летчик"]], minOptions: 2),
        Case(text: "wyjście", source: ["wyjście"]),
        // A sense named in the input.
        Case(text: "zamek w bluzie", source: ["zamek"], first: ["молния"], forbidden: ["bluz"]),
        Case(text: "kasa w sensie pieniądze", source: ["kasa"], first: ["бабки", "бабло", "деньги"], forbidden: ["sensie"],
             senses: [["деньги"], ["бабки"], ["бабло"]], minOptions: 4),
        Case(text: "korek na drodze", source: ["korek"], first: ["пробка"], forbidden: ["drodze"]),
        Case(text: "odloty w sensie lotniska", source: ["odloty"], first: ["вылеты", "вылет"], forbidden: ["lotnisk", "sensie"]),
        // Colloquial and slang input starts with a colloquial word.
        Case(text: "hajs", source: ["hajs"], first: ["бабки", "бабло", "лавэ", "капуста"], minOptions: 3),
        Case(text: "zajebiście", source: ["zajebiście"]),
        Case(text: "spoko", source: ["spoko"]),
        Case(text: "ogarnąć", source: ["ogarnąć"]),
        // Plain words, a typo.
        Case(text: "dom", source: ["dom"], first: ["дом"]),
        Case(text: "kawa", source: ["kawa"], first: ["кофе"]),
        Case(text: "dzięki", source: ["dzięki"]),
        Case(text: "przepraszm", source: ["przepraszam"]),
        // Pairs and sentences.
        Case(text: "przyloty / odloty", kind: .pair, source: ["przyloty / odloty"]),
        Case(text: "Gdzie jest najbliższa apteka?", kind: .sentence),
        Case(text: "Zapnij pasy.", kind: .sentence),
        // Russian → Polish: phonetic spelling, slang, ambiguity, pairs, sentences.
        Case(text: "priwiet", foreignInput: true, source: ["привет"], first: ["cześć", "hej"]),
        Case(text: "zdrastwujtie", foreignInput: true, source: ["здравствуйте"]),
        Case(text: "spasiba", foreignInput: true, source: ["спасибо"]),
        Case(text: "kak dieła", foreignInput: true, source: ["как дела", "как дела?"]),
        Case(text: "круто", foreignInput: true, source: ["круто"]),
        Case(text: "тачка", foreignInput: true, source: ["тачка"]),
        Case(text: "бабки", foreignInput: true, source: ["бабки"]),
        Case(text: "пробка", foreignInput: true, source: ["пробка"], repeats: 2),
        Case(text: "замок", foreignInput: true, source: ["замок"], repeats: 2),
        Case(text: "прилёты / вылеты", foreignInput: true, kind: .pair, source: ["прилёты / вылеты", "прилеты / вылеты"]),
        Case(text: "Где здесь метро?", foreignInput: true, kind: .sentence),
        // Other languages (words that do not occur in the prompt). PL ⇄ EN:
        Case(text: "ząb", language: .english, source: ["ząb"], first: ["tooth"]),
        Case(text: "pogoda", language: .english, source: ["pogoda"], first: ["weather"]),
        Case(text: "ciastko", language: .english, source: ["ciastko"], first: ["cookie", "cake", "biscuit", "pastry"], minOptions: 2),
        Case(text: "luzik", language: .english, source: ["luzik"], minOptions: 2),
        Case(text: "Którędy do dworca?", language: .english, kind: .sentence),
        Case(text: "cheers", language: .english, foreignInput: true, source: ["cheers"], minOptions: 3),
        Case(text: "awesome", language: .english, foreignInput: true, source: ["awesome"]),
        Case(text: "bank", language: .english, foreignInput: true, source: ["bank"], senses: [["bank"], ["brzeg", "skarpa", "nasyp"]], minOptions: 2),
        Case(text: "Where is the station?", language: .english, foreignInput: true, kind: .sentence),
        // PL ⇄ DE:
        Case(text: "ogórek", language: .german, source: ["ogórek"], first: ["gurke"]),
        Case(text: "zakupy", language: .german, source: ["zakupy"], minOptions: 2),
        Case(text: "Poproszę rachunek.", language: .german, kind: .sentence),
        Case(text: "Feierabend", language: .german, foreignInput: true, source: ["feierabend"], minOptions: 2),
        Case(text: "Bahnhof", language: .german, foreignInput: true, source: ["bahnhof"], first: ["dworzec"]),
        Case(text: "Ich habe Hunger.", language: .german, foreignInput: true, kind: .sentence),
        // PL ⇄ ES:
        Case(text: "mieszkanie", language: .spanish, source: ["mieszkanie"], minOptions: 2),
        Case(text: "sobota", language: .spanish, source: ["sobota"], first: ["sábado"]),
        Case(text: "Gdzie jest łazienka?", language: .spanish, kind: .sentence),
        Case(text: "vale", language: .spanish, foreignInput: true, source: ["vale"], minOptions: 3),
        Case(text: "guay", language: .spanish, foreignInput: true, source: ["guay"]),
        Case(text: "¿Cuánto cuesta?", language: .spanish, foreignInput: true, kind: .sentence),
    ]

    struct Run: Sendable {
        var caseIndex: Int
        var translation: Translation?
        var error: String?
        var inputTokens = 0
        var outputTokens = 0
        var cardSeconds: Double?
        var totalSeconds = 0.0
        var problems: [String] = []
    }

    @Test(.enabled(if: PromptEval.isEnabled), .timeLimit(.minutes(10)))
    func evaluate() async throws {
        let key = try #require(Self.environment["OPENAI_API_KEY"])
        let model = Self.environment["PROMPT_EVAL_MODEL"] ?? OpenAITranslationService.defaultModel
        let effort = Self.environment["PROMPT_EVAL_EFFORT"] ?? OpenAIModels.effort(preferred: OpenAIModels.noReasoning, for: model)
        let temperature = Self.environment["PROMPT_EVAL_TEMPERATURE"].flatMap(Double.init) ?? OpenAITranslationService.defaultTemperature
        let jobs = Self.cases.indices.flatMap { index in Array(repeating: index, count: Self.cases[index].repeats) }
        let shared = URLSessionTransport(timeout: 120)

        var runs: [Run] = []
        try await withThrowingTaskGroup(of: Run.self) { group in
            var next = 0
            func start() {
                guard next < jobs.count else { return }
                let index = jobs[next]
                next += 1
                group.addTask {
                    await Self.run(Self.cases[index], index: index, key: key, model: model, effort: effort, temperature: temperature, transport: shared)
                }
            }
            for _ in 0..<6 { start() }
            while let run = try await group.next() {
                runs.append(run)
                start()
            }
        }
        runs.sort { $0.caseIndex < $1.caseIndex }

        let report = Self.report(runs, model: model, effort: effort, temperature: temperature)
        let folder = Self.environment["PROMPT_EVAL_OUT"].map { URL(filePath: $0) } ?? FileManager.default.temporaryDirectory
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let stamp = Date.now.formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false)).replacingOccurrences(of: ":", with: "")
        let file = folder.appending(path: "prompt-eval-\(stamp).md")
        try report.write(to: file, atomically: true, encoding: .utf8)
        print("Prompt eval report: \(file.path())")
        #expect(runs.allSatisfy { $0.error == nil }, "API errors: \(runs.compactMap(\.error))")
    }

    static func run(_ testCase: Case, index: Int, key: String, model: String, effort: String?, temperature: Double?, transport: URLSessionTransport) async -> Run {
        let recorder = UsageRecorder(base: transport)
        let service = OpenAITranslationService(apiKey: key, model: model, reasoningEffort: effort, temperature: temperature, transport: recorder)
        let foreign = testCase.language.name
        let request = testCase.foreignInput
            ? TranslationRequest(text: testCase.text, sourceLanguage: foreign, targetLanguage: "Polish", baseLanguage: "Polish")
            : TranslationRequest(text: testCase.text, sourceLanguage: "Polish", targetLanguage: foreign, baseLanguage: "Polish")
        var run = Run(caseIndex: index)
        let clock = ContinuousClock()
        let start = clock.now
        func seconds() -> Double {
            let duration = clock.now - start
            return Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
        }
        do {
            for try await state in service.translateStream(request) {
                if run.cardSeconds == nil, state.cardFieldsReady { run.cardSeconds = seconds() }
                run.translation = state
            }
        } catch {
            run.error = "\(error)"
        }
        run.totalSeconds = seconds()
        (run.inputTokens, run.outputTokens) = await recorder.usage
        if let translation = run.translation, run.error == nil {
            run.problems = problems(translation, testCase)
        }
        return run
    }

    // MARK: Checks

    static func isCyrillic(_ scalar: Unicode.Scalar) -> Bool { (0x0400...0x04FF).contains(scalar.value) }
    static func isLatinLetter(_ scalar: Unicode.Scalar) -> Bool {
        scalar.properties.isAlphabetic && !isCyrillic(scalar)
    }
    static func onlyCyrillicLetters(_ text: String) -> Bool {
        text.unicodeScalars.allSatisfy { !$0.properties.isAlphabetic || isCyrillic($0) }
    }
    static func onlyLatinLetters(_ text: String) -> Bool {
        text.unicodeScalars.allSatisfy { !$0.properties.isAlphabetic || isLatinLetter($0) }
    }
    /// "kasa, w sklepie" → "kasa".
    static func head(_ text: String) -> String {
        String(text.split(separator: ",", maxSplits: 1).first ?? "").trimmingCharacters(in: .whitespaces).lowercased()
    }

    static func problems(_ t: Translation, _ c: Case) -> [String] {
        var problems: [String] = []
        let foreignTexts = c.foreignInput ? [t.sourceNormalized] : t.options.map(\.text)
        let baseTexts = c.foreignInput ? t.options.map(\.text) : [t.sourceNormalized] + t.alternatives.map(\.source)
        let everything = [t.sourceNormalized, t.translation, t.meaning]
            + t.alternatives.flatMap { [$0.text, $0.source, $0.meaning] }
            + t.examples.flatMap { [$0.text, $0.translation] } + t.notes.flatMap { [$0.label, $0.text] }

        if !t.isComplete { problems.append("niekompletna") }
        if everything.contains(where: { $0.unicodeScalars.contains { $0.value == 0x0301 } }) { problems.append("akcent U+0301") }
        let cyrillic = c.language == .russian
        let foreignScript = cyrillic ? onlyCyrillicLetters : onlyLatinLetters
        if !foreignTexts.allSatisfy(foreignScript) { problems.append(cyrillic ? "obce pole nie cyrylicą" : "obce pole nie łacinką") }
        if !baseTexts.allSatisfy(onlyLatinLetters) { problems.append("polskie pole nie łacinką") }
        if baseTexts.contains(where: { $0.contains("(") }) { problems.append("nawias na karcie") }
        if !c.source.isEmpty {
            let source = c.foreignInput || c.kind != .term ? t.sourceNormalized.lowercased() : head(t.sourceNormalized)
            if !c.source.contains(source) { problems.append("source_normalized: \(t.sourceNormalized)") }
        }
        if !c.first.isEmpty, !c.first.contains(t.translation.lowercased()) { problems.append("pierwsza opcja: \(t.translation)") }
        // Part of a word counts ("замок-молния" offers молния).
        let offered = t.options.map { $0.text.lowercased() }
        for sense in c.senses where !sense.contains(where: { word in offered.contains { $0.contains(word) } }) {
            problems.append("brak sensu: \(sense.sorted().joined(separator: "/"))")
        }
        if t.options.count < c.minOptions { problems.append("mało opcji: \(t.options.count) < \(c.minOptions)") }
        for word in c.forbidden {
            // The gloss may name the sense ("kasa, pieniądze"); the term and the translation may not.
            if (head(t.sourceNormalized) + " " + t.translation).lowercased().contains(word) { problems.append("kontekst na karcie: \(word)") }
        }
        if c.foreignInput {
            if t.alternatives.contains(where: { !$0.source.isEmpty }) { problems.append("alternatives.source niepuste") }
            let words = Set(t.translation.lowercased().split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) })
            if t.alternatives.contains(where: { words.contains($0.text.lowercased()) }) { problems.append("alternatywa powtarza translation") }
        } else if c.kind == .term {
            let term = head(t.sourceNormalized)
            if t.alternatives.contains(where: { head($0.source) != term }) { problems.append("alternatives.source bez terminu") }
            let sources = t.alternatives.map { $0.source.lowercased() }
            if Set(sources).count != sources.count { problems.append("powtórzone alternatives.source") }
        }
        switch c.kind {
        case .sentence:
            if !t.alternatives.isEmpty { problems.append("zdanie: alternatives") }
            if !t.examples.isEmpty { problems.append("zdanie: examples") }
            if !t.meaning.isEmpty { problems.append("zdanie: meaning") }
        case .pair:
            if !t.translation.contains(" / ") || !t.sourceNormalized.contains(" / ") { problems.append("para bez \" / \"") }
            if !t.examples.isEmpty { problems.append("para: examples") }
        case .term:
            if t.examples.isEmpty { problems.append("brak przykładów") }
            if t.examples.contains(where: { !foreignScript($0.text) || !onlyLatinLetters($0.translation) }) {
                problems.append("przykład w złym języku")
            }
        }
        return problems
    }

    // MARK: Report

    static func report(_ runs: [Run], model: String, effort: String?, temperature: Double?) -> String {
        let ok = runs.filter { $0.error == nil }
        func average(_ values: [Double]) -> String {
            values.isEmpty ? "–" : String(format: "%.2f", values.reduce(0, +) / Double(values.count))
        }
        let promptPL = TranslationPrompt.system(for: TranslationRequest(text: "", sourceLanguage: "Polish", targetLanguage: "Russian", baseLanguage: "Polish"))
        let promptRU = TranslationPrompt.system(for: TranslationRequest(text: "", sourceLanguage: "Russian", targetLanguage: "Polish", baseLanguage: "Polish"))
        func words(_ text: String) -> Int { text.split(whereSeparator: \.isWhitespace).count }
        let inputPL = ok.filter { cases[$0.caseIndex].language == .russian && !cases[$0.caseIndex].foreignInput }.map { Double($0.inputTokens) }
        let inputRU = ok.filter { cases[$0.caseIndex].language == .russian && cases[$0.caseIndex].foreignInput }.map { Double($0.inputTokens) }

        var lines = [
            "# Prompt eval — \(model), effort \(effort ?? "–"), temperature \(temperature.map { "\($0)" } ?? "domyślna (1)")",
            "",
            "| | |", "|---|---|",
            "| Zapytania | \(runs.count) (błędy API: \(runs.count - ok.count)) |",
            "| Odpowiedzi bez uwag | \(ok.filter(\.problems.isEmpty).count) / \(ok.count) |",
            "| Prompt PL→RU | \(words(promptPL)) słów, \(promptPL.count) znaków |",
            "| Prompt RU→PL | \(words(promptRU)) słów, \(promptRU.count) znaków |",
            "| Tokeny wejścia (śr.) PL→RU / RU→PL | \(average(inputPL)) / \(average(inputRU)) |",
            "| Tokeny wyjścia (śr.) | \(average(ok.map { Double($0.outputTokens) })) |",
            "| Opcje na słowo (śr., bez zdań i par) | \(average(ok.filter { cases[$0.caseIndex].kind == .term }.compactMap { $0.translation.map { Double($0.options.count) } })) |",
            "| Karta po (śr., s) | \(average(ok.compactMap(\.cardSeconds))) |",
            "| Całość (śr., s) | \(average(ok.map(\.totalSeconds))) |",
        ]
        // Stability: the same first option and the same first three options across the repeats.
        var stable = 0, stableTop3 = 0, stableCard = 0, repeated = 0
        var stabilityRows: [String] = []
        for (index, testCase) in cases.enumerated() where testCase.repeats > 1 {
            let answers = ok.filter { $0.caseIndex == index }.compactMap(\.translation)
            guard answers.count > 1 else { continue }
            repeated += 1
            let firsts = answers.map(\.translation)
            let tops = answers.map { $0.options.prefix(3).map(\.text).joined(separator: ", ") }
            if Set(firsts).count == 1 { stable += 1 }
            if Set(tops).count == 1 { stableTop3 += 1 }
            if Set(answers.map { $0.sourceNormalized + " · " + $0.translation }).count == 1 { stableCard += 1 }
            stabilityRows.append("| \(testCase.text) | \(tops.joined(separator: " ‖ ")) |")
        }
        lines += [
            "| Stabilna 1. opcja | \(stable) / \(repeated) |",
            "| Stabilne 3 pierwsze opcje | \(stableTop3) / \(repeated) |",
            "| Stabilna karta (termin · tłumaczenie) | \(stableCard) / \(repeated) |",
            "",
            "## Stabilność (3 pierwsze opcje w kolejnych powtórzeniach)",
            "", "| Wejście | Opcje |", "|---|---|",
        ] + stabilityRows
        // Per language: answers without remarks and options per word.
        lines += ["", "## Języki", "", "| Język | Odpowiedzi bez uwag | Opcje na słowo (śr.) |", "|---|---|---|"]
        for language in [Foreign.russian, .english, .german, .spanish] {
            let rows = ok.filter { cases[$0.caseIndex].language == language }
            guard !rows.isEmpty else { continue }
            let options = rows.filter { cases[$0.caseIndex].kind == .term }.compactMap { $0.translation.map { Double($0.options.count) } }
            lines.append("| PL ⇄ \(language.short) | \(rows.filter(\.problems.isEmpty).count) / \(rows.count) | \(average(options)) |")
        }
        var counts: [String: Int] = [:]
        for problem in ok.flatMap(\.problems) {
            counts[problem.split(separator: ":").first.map(String.init) ?? problem, default: 0] += 1
        }
        lines += ["", "## Uwagi (liczba)", ""] + counts.sorted { $0.value > $1.value }.map { "- \($0.key): \($0.value)" }
        lines += ["", "## Odpowiedzi", ""]
        for run in runs {
            let testCase = cases[run.caseIndex]
            lines.append("### \(testCase.text) (\(testCase.foreignInput ? "\(testCase.language.short)→PL" : "PL→\(testCase.language.short)"))" + (run.problems.isEmpty ? "" : " ⚠️ " + run.problems.joined(separator: "; ")))
            if let error = run.error { lines.append("Błąd: \(error)") }
            guard let t = run.translation else { continue }
            lines.append("- karta: `\(t.sourceNormalized)` · `\(t.translation)` — \(t.meaning) (wejście \(run.inputTokens) / wyjście \(run.outputTokens) tok., karta \(run.cardSeconds.map { String(format: "%.2f", $0) } ?? "–") s)")
            for alternative in t.alternatives {
                lines.append("  - `\(alternative.text)` · `\(alternative.source)` — \(alternative.meaning)")
            }
            for example in t.examples { lines.append("  - przykład: \(example.text) — \(example.translation)") }
            for note in t.notes { lines.append("  - **\(note.label)**: \(note.text)") }
        }
        return lines.joined(separator: "\n") + "\n"
    }
}

/// Passes requests to the real transport and reads the token usage from `response.completed`.
actor UsageRecorder: HTTPTransport {
    let base: URLSessionTransport
    private(set) var usage = (input: 0, output: 0)

    init(base: URLSessionTransport) {
        self.base = base
    }

    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        try await base.send(request)
    }

    func stream(_ request: HTTPRequest) async throws -> HTTPStreamResponse {
        let response = try await base.stream(request)
        let lines = AsyncThrowingStream<String, any Error> { continuation in
            let task = Task {
                do {
                    for try await line in response.lines {
                        if line.contains("\"response.completed\"") { self.record(line) }
                        continuation.yield(line)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
        return HTTPStreamResponse(statusCode: response.statusCode, headers: response.headers, lines: lines)
    }

    private func record(_ line: String) {
        struct Event: Decodable {
            struct Response: Decodable {
                struct Usage: Decodable {
                    var input_tokens: Int
                    var output_tokens: Int
                }
                var usage: Usage?
            }
            var response: Response
        }
        let payload = line.drop { $0 != "{" }
        if let usage = (try? JSONDecoder().decode(Event.self, from: Data(payload.utf8)))?.response.usage {
            self.usage = (usage.input_tokens, usage.output_tokens)
        }
    }
}
