import Testing
@testable import AnkiCore

struct FieldMappingTests {
    @Test(arguments: [
        (["Foreign", "Polish"], "Foreign", "Polish"),
        (["Front", "Back"], "Front", "Back"),
        (["Przód", "Tył"], "Przód", "Tył"),
        (["Word", "Translation"], "Word", "Translation"),
        (["Back", "Front"], "Front", "Back"),
        (["Word", "Translation", "Notes", "Audio"], "Word", "Translation"),
    ])
    func suggestsByNames(fields: [String], foreign: String, translation: String) {
        let mapping = FieldMapping.suggested(for: fields)
        #expect(mapping.foreignField == foreign)
        #expect(mapping.translationField == translation)
        #expect(mapping.isComplete)
    }

    @Test func unknownNamesStayEmpty() {
        let mapping = FieldMapping.suggested(for: ["Alpha", "Beta"])
        #expect(mapping.foreignField == nil)
        #expect(mapping.translationField == nil)
        #expect(!mapping.isComplete)
    }

    @Test func valuesFollowFieldOrderAndLeaveOthersEmpty() {
        let mapping = FieldMapping(fieldNames: ["Notes", "Polish", "Foreign"], foreignField: "Foreign", translationField: "Polish")
        #expect(mapping.values(foreign: "аэропорт", translation: "lotnisko") == ["", "lotnisko", "аэропорт"])
    }

    @Test func incompleteWhenSameOrMissingField() {
        #expect(!FieldMapping(fieldNames: ["A", "B"], foreignField: "A", translationField: "A").isComplete)
        #expect(!FieldMapping(fieldNames: ["A", "B"], foreignField: "A", translationField: "C").isComplete)
    }

    @Test func detectsCloze() {
        #expect(FieldMapping.isCloze(notetypeName: "Cloze"))
        #expect(FieldMapping.isCloze(notetypeName: "Cloze (moje)"))
        #expect(!FieldMapping.isCloze(notetypeName: "Language"))
    }

    @Test func languageLookup() {
        #expect(Language.with(code: "ru").englishName == "Russian")
        #expect(Language.with(code: "xx").englishName == "xx")
        #expect(Language.polish.localizedName(in: .init(identifier: "pl")) == "Polski")
    }
}
