import Foundation
import Testing
@testable import AnkiCore

struct PartialJSONTests {
    typealias Value = PartialJSON.Value

    @Test func parsesCompleteDocument() {
        let value = PartialJSON.parse(#"{"a":"x","b":[{"c":"y"},{"c":"z"}],"d":[],"n":1,"t":true}"#)
        #expect(value?["a"]?.string == "x")
        #expect(value?["b"]?.items.compactMap { $0["c"]?.string } == ["y", "z"])
        #expect(value?["d"]?.items == [])
    }

    @Test func dropsAnUnfinishedString() {
        #expect(PartialJSON.parse(#"{"a":"done","b":"unfini"#)?["a"]?.string == "done")
        #expect(PartialJSON.parse(#"{"a":"done","b":"unfini"#)?["b"] == nil)
        #expect(PartialJSON.parse(#"{"a":"don"#)?["a"] == nil)
        #expect(PartialJSON.parse(#"{"a"#)?["a"] == nil)
        #expect(PartialJSON.parse(#"{"a":"#)?["a"] == nil)
    }

    @Test func dropsAnUnfinishedLiteralButKeepsAFinishedOne() {
        #expect(PartialJSON.parse(#"{"n":12"#)?["n"] == nil)
        #expect(PartialJSON.parse(#"{"n":12,"#)?["n"] == .other)
    }

    @Test func keepsMembersOfUnclosedContainers() {
        let value = PartialJSON.parse(#"{"list":[{"t":"a","m":"b"},{"t":"c","m"#)
        let items = value?["list"]?.items ?? []
        #expect(items.count == 2)
        #expect(items[0]["m"]?.string == "b")
        #expect(items[1]["t"]?.string == "c")
        #expect(items[1]["m"] == nil)
    }

    @Test func decodesEscapes() {
        let value = PartialJSON.parse(#"{"a":"line\nbreak \"q\" \\ \/ tab\t","b":"ąó 😀","c":"„Zamek” замок"}"#)
        #expect(value?["a"]?.string == "line\nbreak \"q\" \\ / tab\t")
        #expect(value?["b"]?.string == "ąó 😀")
        #expect(value?["c"]?.string == "„Zamek” замок")
    }

    @Test func unfinishedEscapesAreNotYetAString() {
        #expect(PartialJSON.parse(#"{"a":"x\"#)?["a"] == nil)
        #expect(PartialJSON.parse(#"{"a":"x\u00"#)?["a"] == nil)
        #expect(PartialJSON.parse(#"{"a":"\ud83d"#)?["a"] == nil)
        #expect(PartialJSON.parse(#"{"a":"\ud83d\ude"#)?["a"] == nil)
    }

    @Test func malformedOrEmptyInputDoesNotCrash() {
        #expect(PartialJSON.parse("") == nil)
        #expect(PartialJSON.parse("   ") == nil)
        _ = PartialJSON.parse(#"{"a" "b"}"#)
        _ = PartialJSON.parse("}}]]")
        _ = PartialJSON.parse(#"["#)
        _ = PartialJSON.parse(#"{"a":"\ud83dx\u12zz"}"#)
    }

    @Test func everyPrefixOfAnAnswerIsSafeAndConsistentWithTheFinalOne() throws {
        let full = TranslationServiceTests.zamekJSON
        var final = try #require(try? JSONDecoder().decode(Translation.self, from: Data(full.utf8))).cleaned()
        final.isComplete = true
        var previous = Translation()
        var characters = ""
        for character in full {
            characters.append(character)
            let partial = Translation(partialJSON: characters)
            // Whatever has arrived is a prefix of the final answer: values never change, lists only grow.
            for (value, expected) in [(partial.sourceNormalized, final.sourceNormalized), (partial.translation, final.translation), (partial.meaning, final.meaning)] {
                #expect(value.isEmpty || value == expected)
            }
            #expect(final.alternatives.starts(with: partial.alternatives))
            #expect(final.examples.starts(with: partial.examples))
            #expect(final.notes.starts(with: partial.notes))
            #expect(partial.alternatives.count >= previous.alternatives.count)
            #expect(partial.examples.count >= previous.examples.count)
            previous = partial
        }
        var done = previous
        done.isComplete = true
        #expect(done == final)
    }
}
