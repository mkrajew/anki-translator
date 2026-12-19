import Foundation
import Testing
@testable import AnkiCore

/// Query tests compare without the `\p{M}*` inserted after every letter, for readability.
private func withoutMarks(_ pattern: String) -> String {
    pattern.replacing(#"\p{M}*"#, with: "")
}

struct DuplicateDetectorTests {
    @Test(arguments: [
        ("Ёлка", "елка"),
        ("<div>Привет,&nbsp;как дела?</div>", "привет как дела"),
        ("  KIBICOWAĆ!!  ", "kibicować"),
        ("приве\u{301}т", "привет"), // stress mark removed
        ("кто-то", "кто то"),
        ("don't", "don t"),
        ("<b>zamek</b><br>(castle)", "zamek castle"),
        ("rock &amp; roll", "rock roll"),
        ("...", ""),
    ])
    func normalize(input: String, expected: String) {
        #expect(DuplicateDetector.normalize(input) == expected)
    }

    @Test func keepsPrecomposedLetters() {
        // Must stay searchable on the server: й ≠ и, ś ≠ s.
        #expect(DuplicateDetector.normalize("Йогурт ŚWIAT") == "йогурт świat")
    }

    @Test func isMatch() {
        #expect(DuplicateDetector.isMatch("<div>Ёлка</div>", "елка"))
        #expect(!DuplicateDetector.isMatch("елка", "ёлочка"))
        #expect(!DuplicateDetector.isMatch("!", "?"))
    }

    @Test func queryPerFieldWithCaseInsensitiveRegex() {
        let query = DuplicateDetector.searchQuery(for: "Ёлка", deck: "Русский", fields: ["Foreign", "Polish"])
        #expect(query.map(withoutMarks) == #"deck:"Русский" ("Foreign:re:(?is)\b[её]лка\b" OR "Polish:re:(?is)\b[её]лка\b")"#)
    }

    @Test func multiWordPatternAllowsAnythingBetweenWords() {
        #expect(DuplicateDetector.regexPattern(for: "Как дела?").map(withoutMarks) == #"\bкак\b.*\bд[её]ла\b"#)
    }

    @Test func patternAllowsStoredCombiningMarks() {
        // A field stored as "приве́т" (stress mark) must still match the search for "привет".
        #expect(DuplicateDetector.regexPattern(for: "Ёж 1") == #"\b[её]\p{M}*ж\p{M}*\b.*\b1\b"#)
    }

    @Test func escapesNames() {
        let query = DuplicateDetector.searchQuery(for: "a", deck: #"My "deck"_1*"#, fields: [#"F:i\eld"#])
        #expect(query.map(withoutMarks) == #"deck:"My \"deck\"\_1\*" ("F\:i\\eld:re:(?is)\ba\b")"#)
    }

    @Test func separateTermsPerField() {
        let query = DuplicateDetector.searchQuery(deck: "English", terms: [
            .init(field: "Foreign", text: "castle"),
            .init(field: "Polish", text: "zamek"),
            .init(field: "Notes", text: "?!"), // normalizes to nothing → skipped
        ])
        #expect(query.map(withoutMarks) == #"deck:"English" ("Foreign:re:(?is)\bcastle\b" OR "Polish:re:(?is)\bzamek\b")"#)
    }

    @Test func emptyTextHasNoQuery() {
        #expect(DuplicateDetector.searchQuery(for: " … ", deck: "D", fields: ["F"]) == nil)
        #expect(DuplicateDetector.searchQuery(for: "x", deck: "D", fields: []) == nil)
    }

    @Test func duplicatesComparesFieldsOfCandidates() {
        let hits = [
            SearchHit(id: 1, joinedFields: "Привет, как дела? / Cześć, co słychać?"),
            SearchHit(id: 2, joinedFields: "ёлка / choinka"),
            SearchHit(id: 3, joinedFields: "ёлочка / choinka (zdrobn.)"),
        ]
        #expect(DuplicateDetector.duplicates(of: "елка", in: hits).map(\.id) == [2])
        #expect(DuplicateDetector.duplicates(of: "cześć co słychać", in: hits).map(\.id) == [1])
        #expect(DuplicateDetector.duplicates(of: "CHOINKA", in: hits).map(\.id) == [2])
        #expect(DuplicateDetector.duplicates(of: "", in: hits).isEmpty)
    }
}

struct AnkiFieldTextTests {
    @Test func escapeHTML() {
        #expect(AnkiFieldText.escapeHTML("a < b && c > d") == "a &lt; b &amp;&amp; c &gt; d")
        #expect(AnkiFieldText.escapeHTML("&lt;") == "&amp;lt;")
        #expect(AnkiFieldText.escapeHTML("привет") == "привет")
    }

    @Test func fieldHTMLConvertsLineBreaks() {
        #expect(AnkiFieldText.fieldHTML(fromPlainText: "a<b\nc\r\nd") == "a&lt;b<br>c<br>d")
    }

    @Test func plainTextFromHTML() {
        #expect(AnkiFieldText.plainText(fromHTML: "<div>a&nbsp;b</div>") == " a b ")
        #expect(AnkiFieldText.plainText(fromHTML: "&lt;b&gt; &amp; &quot;x&quot; &#39;y&#x27;") == "<b> & \"x\" 'y'")
        #expect(AnkiFieldText.plainText(fromHTML: "&unknown; &") == "&unknown; &")
    }

    @Test func escapeThenDecodeRoundTrips() {
        let text = "a < b & c > d"
        #expect(AnkiFieldText.plainText(fromHTML: AnkiFieldText.escapeHTML(text)) == text)
    }
}
