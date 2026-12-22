import Testing
@testable import AnkiCore

struct DisplaySizeTests {
    @Test func shortWordIsLargest() {
        #expect(DisplaySize.factor(for: "молния") == 1)
        #expect(DisplaySize.factor(for: "") == 1)
    }

    @Test func longerTextIsSmaller() {
        let texts = ["молния", "zamek w bluzie", "Gdzie jest najbliższa apteka?", String(repeating: "słowo ", count: 15), String(repeating: "słowo ", count: 50)]
        let factors = texts.map(DisplaySize.factor)
        #expect(factors == factors.sorted(by: >))
        #expect(Set(factors).count == factors.count)
    }

    @Test func longWordShrinksEvenInShortText() {
        #expect(DisplaySize.factor(for: "Geschwindigkeits") < 0.75)
        #expect(DisplaySize.factor(for: "Rechtsschutzversicherungs") == 0.4)
    }
}
